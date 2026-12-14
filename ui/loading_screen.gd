class_name LoadingScreen
extends CanvasLayer

# The screen shown while the game opens (main.gd run_loading). It covers everything, shows what is being made and
# how far along it is, and a tip. It keeps drawing while the rest of the game is paused, and fades away at the end.
#
#   set_stage("Growing the trees", 0.3)   what is happening now, and how far the whole load has got (0 to 1)
#   finish()                              fills the bar, fades out and frees itself

const TITLE_FONT := preload("res://ui/fonts/Lora.ttf")
const BG_TOP := Color(0.10, 0.08, 0.06)
const BG_BOTTOM := Color(0.05, 0.04, 0.03)
const INK := Color(0.93, 0.89, 0.80)
const TIPS := [
	"Climb walls and ceilings: an ant is never stuck on the floor.",
	"Step onto a bent grass blade's dew drop and press Space to be flung far across the land.",
	"Grab a dandelion seed in the air and you can glide down from any height.",
	"Feed the queen to grow the colony.",
	"Termites follow you up walls now. The roof of a tunnel is no longer safe.",
	"Every ten termite mounds you conquer makes you tougher.",
	"Ride a leaf raft down a river: the arrow keys steer it sideways.",
	"Hide in a bush and keep quiet: hunters lose track of you.",
	"The field journal, in the pause menu, keeps a tally of everything you have beaten.",
]

var shown := 0.0        # the bar as drawn, easing toward `target`
var target := 0.0
var stage := "Waking up"
var tip := ""
var fade := 1.0
var closing := false
var time := 0.0
var canvas: Control

func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS   # the game is paused while it loads
	tip = TIPS[randi() % TIPS.size()]
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(paint)
	add_child(canvas)

func set_stage(text: String, progress: float) -> void:
	stage = text
	target = maxf(target, clampf(progress, 0.0, 1.0))

func finish() -> void:
	target = 1.0
	closing = true

func _process(delta: float) -> void:
	time += delta
	shown = move_toward(shown, target, delta * maxf(0.6, (target - shown) * 4.0))
	if closing and shown >= 0.999:
		fade -= delta * 2.5
		if fade <= 0.0:
			queue_free()
			return
	canvas.modulate.a = clampf(fade, 0.0, 1.0)
	canvas.queue_redraw()

func paint() -> void:
	var size := canvas.size
	# Background: a dark earthy wash, lighter at the top, like looking up out of a tunnel.
	var steps := 24
	for i in steps:
		var t := float(i) / float(steps)
		canvas.draw_rect(Rect2(0, size.y * t, size.x, size.y / float(steps) + 1.0), BG_TOP.lerp(BG_BOTTOM, t))
	var mid := size * 0.5
	var font := TITLE_FONT
	var fallback := ThemeDB.fallback_font

	# The title, and a line of marching ants under it.
	var title := "ANT WORLD"
	var ts := clampi(int(size.y * 0.09), 36, 96)
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
	canvas.draw_string(font, Vector2(mid.x - tw * 0.5, mid.y - size.y * 0.16), title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, INK)
	var march_y := mid.y - size.y * 0.12
	for i in 9:
		var x := mid.x - tw * 0.5 + fposmod(float(i) * tw / 9.0 + time * 40.0, tw)
		draw_ant(Vector2(x, march_y), 5.0, Color(INK, 0.35))

	# The bar: the ant's own five gauges (ui/vital_arcs.gd), large, filling up as the game loads. Each starts a
	# little after the one before, so they fill in a wave round the ring.
	var c := Vector2(mid.x, mid.y + size.y * 0.16)
	var r := clampf(size.y * 0.1, 60.0, 130.0)
	var w := maxf(8.0, r * 0.13)
	var r2 := r * 1.34
	var w2 := w * 0.85
	var gauges := [   # centre radius, width, start angle, direction, span, colour
		[r, w, PI - VitalArcs.SPAN * 0.5, -1.0, VitalArcs.SPAN, VitalArcs.HEALTH],
		[r2, w2, -PI + 0.17, -1.0, VitalArcs.SMALL_SPAN, VitalArcs.ACID],
		[r2, w2, -PI * 0.5 - VitalArcs.TOP_SPAN * 0.5, -1.0, VitalArcs.TOP_SPAN, VitalArcs.FOOD],
		[r2, w2, -0.17, 1.0, VitalArcs.SMALL_SPAN, VitalArcs.SOIL],
		[r, w, VitalArcs.SPAN * 0.5, 1.0, VitalArcs.SPAN, VitalArcs.WATER],
	]
	for i in gauges.size():
		var g: Array = gauges[i]
		var share := clampf(shown * 1.25 - float(i) * 0.0625, 0.0, 1.0)
		gauge(c, g[0], g[1], g[2], g[3], g[4], share, g[5])
	canvas.draw_circle(c, 4.5, Color(0, 0, 0, 0.6))
	canvas.draw_circle(c, 2.8, Color(INK, 0.95))

	# What is being made, and how far along.
	var fs := clampi(int(size.y * 0.024), 15, 26)
	var dots := ".".repeat(int(time * 2.5) % 4)
	var line := stage + dots
	var lw := fallback.get_string_size(stage + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var below := c.y + r * 0.55
	canvas.draw_string(fallback, Vector2(mid.x - lw * 0.5, below + fs * 2.2), line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, 0.85))
	var pct := "%d%%" % int(round(shown * 100.0))
	var pw := fallback.get_string_size(pct, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	canvas.draw_string(fallback, Vector2(mid.x - pw * 0.5, c.y + fs * 0.35 + r * 0.3), pct, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, 0.7))

	# A tip near the bottom.
	var tfs := clampi(int(size.y * 0.02), 13, 22)
	var tip_w := fallback.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x
	canvas.draw_string(fallback, Vector2(mid.x - tip_w * 0.5, size.y * 0.88), tip, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, Color(INK, 0.55))

# One gauge: its dark track, then the coloured fill from its start (as VitalArcs.arc draws it).
func gauge(c: Vector2, r: float, w: float, start: float, dir: float, span: float, share: float, col: Color) -> void:
	var a1 := start - dir * span
	cap_arc(c, r, minf(start, a1), maxf(start, a1), w + 1.5, Color(0, 0, 0, 0.55))
	cap_arc(c, r, minf(start, a1), maxf(start, a1), w, Color(col.darkened(0.65), 0.8))
	if share > 0.002:
		var f1 := start - dir * span * share
		cap_arc(c, r, minf(start, f1), maxf(start, f1), w, col)

func cap_arc(c: Vector2, r: float, lo: float, hi: float, w: float, col: Color) -> void:
	canvas.draw_arc(c, r, lo, hi, maxi(8, int((hi - lo) * 40.0)), col, w, true)
	for end: float in [lo, hi]:
		canvas.draw_circle(c + Vector2(cos(end), sin(end)) * r, w * 0.5, col)

# A tiny ant seen from above, walking right: head, thorax and abdomen, with legs that step.
func draw_ant(p: Vector2, s: float, col: Color) -> void:
	canvas.draw_circle(p + Vector2(s * 1.3, 0), s * 0.45, col)
	canvas.draw_circle(p, s * 0.4, col)
	canvas.draw_circle(p + Vector2(-s * 1.4, 0), s * 0.7, col)
	var step := sin(time * 14.0 + p.x * 0.3) * s * 0.35
	for k in 3:
		var lx := p.x + (float(k) - 1.0) * s * 0.6
		var sway := step if k % 2 == 0 else -step
		canvas.draw_line(Vector2(lx, p.y), Vector2(lx + sway, p.y - s * 1.1), col, 1.0, true)
		canvas.draw_line(Vector2(lx, p.y), Vector2(lx - sway, p.y + s * 1.1), col, 1.0, true)
