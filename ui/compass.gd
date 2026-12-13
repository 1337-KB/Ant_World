class_name Compass
extends CanvasLayer

# A compass strip across the top of the screen. It shows which way you are facing (N, E, S, W)
# and little markers for what you are tracking: termite colonies, the queen, the Great Mound, relics.
# A marker that is off to the side sits at the edge of the strip with an arrow. Turn toward it until it is in the middle.
# North is the direction of -Z on the map. East is +X.

const WIDTH := 600.0
const HEIGHT := 54.0
const SPAN := PI   # the strip shows 90 degrees either side of where you face
# The strip's shade, with no border: deepest in the middle, behind where you face, and lighter toward its two ends.
const SHADE_MIDDLE := Color(0.02, 0.02, 0.02, 0.72)
const SHADE_ENDS := Color(0.12, 0.12, 0.12, 0.14)

var m: Main
var strip: Control
var shade: GradientTexture1D
var depth_ui: Control     # the depth gauge on the left, shown only when you are underground
var pitch_ui: Control     # the up/down indicator beside the crosshair, shown only when you are underground
var depth := 0.0          # how far below the surface you are
var depth_rate := 0.0     # smoothed change of depth in units per second (positive = going down)
var last_depth := 0.0
var shown := 0.0          # fades the two underground displays in and out
const UNDERGROUND_DEPTH := 1.5
const GAUGE_H := 190.0

func setup(main: Main) -> void:
	m = main
	layer = 4
	shade = shade_texture()
	strip = Control.new()
	strip.anchor_left = 0.5
	strip.anchor_right = 0.5
	strip.offset_left = -WIDTH * 0.5
	strip.offset_right = WIDTH * 0.5
	strip.offset_top = 8.0
	strip.offset_bottom = 8.0 + HEIGHT
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.draw.connect(_draw_strip)
	add_child(strip)

	depth_ui = Control.new()
	# Bottom right, under the resource panel, where nothing else is drawn.
	depth_ui.anchor_left = 1.0
	depth_ui.anchor_right = 1.0
	depth_ui.anchor_top = 1.0
	depth_ui.anchor_bottom = 1.0
	depth_ui.offset_left = -190.0
	depth_ui.offset_right = -30.0
	depth_ui.offset_top = -GAUGE_H - 70.0
	depth_ui.offset_bottom = -20.0
	depth_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	depth_ui.draw.connect(_draw_depth)
	add_child(depth_ui)

	pitch_ui = Control.new()
	pitch_ui.anchor_left = 0.5
	pitch_ui.anchor_right = 0.5
	pitch_ui.anchor_top = 0.5
	pitch_ui.anchor_bottom = 0.5
	pitch_ui.offset_left = 70.0
	pitch_ui.offset_right = 190.0
	pitch_ui.offset_top = -60.0
	pitch_ui.offset_bottom = 60.0
	pitch_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pitch_ui.draw.connect(_draw_pitch)
	add_child(pitch_ui)

func _process(delta: float) -> void:
	if m == null or m.ant == null or m.crafting == null or m.storage_ui == null:
		return
	strip.visible = not (m.crafting.is_open or m.storage_ui.is_open)
	if strip.visible:
		strip.queue_redraw()
	# Depth below the ground surface straight above you (always measured along world up, so it is right
	# even when you are walking on a tunnel wall or ceiling).
	var p := m.ant.global_position
	depth = m.terrain.ground_height(p.x, p.z) - p.y
	if delta > 0.0:
		depth_rate = lerpf(depth_rate, (depth - last_depth) / delta, minf(1.0, 3.0 * delta))
	last_depth = depth
	var under := depth > UNDERGROUND_DEPTH and strip.visible
	shown = move_toward(shown, 1.0 if under else 0.0, delta * 3.0)
	depth_ui.visible = shown > 0.01
	pitch_ui.visible = shown > 0.01
	depth_ui.modulate.a = shown
	pitch_ui.modulate.a = shown
	if depth_ui.visible:
		depth_ui.queue_redraw()
		pitch_ui.queue_redraw()

# How far you are looking up (+) or down (-), in degrees, measured against the real horizon.
func look_pitch() -> float:
	var f: Vector3 = -m.ant.camera.global_transform.basis.z
	return rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))

# A vertical gauge: the surface at the top, deeper going down, with a marker where you are.
func _draw_depth() -> void:
	var font := ThemeDB.fallback_font
	var top := 24.0
	var bar_w := 22.0
	var max_d := maxf(40.0, ceilf(depth * 1.25 / 20.0) * 20.0)
	# Bar: grass-green at the surface darkening to deep brown.
	var steps := 28
	for i in steps:
		var t := float(i) / float(steps - 1)
		var c := Color(0.35, 0.55, 0.2).lerp(Color(0.32, 0.2, 0.1), clampf(t * 3.0, 0.0, 1.0)).lerp(Color(0.1, 0.06, 0.04), clampf((t - 0.3) / 0.7, 0.0, 1.0))
		depth_ui.draw_rect(Rect2(0, top + GAUGE_H * t, bar_w, GAUGE_H / float(steps) + 1.0), Color(c.r, c.g, c.b, 0.9))
	depth_ui.draw_rect(Rect2(0, top, bar_w, GAUGE_H), Color(1, 1, 1, 0.8), false, 2.0)
	# Surface label and sky arrow.
	depth_ui.draw_string(font, Vector2(0, 14), "SURFACE", HORIZONTAL_ALIGNMENT_LEFT, 120.0, 15, Color(0.6, 1.0, 0.5))
	# Scale marks.
	var mark := 10.0 if max_d <= 60.0 else 20.0
	var v := mark
	while v < max_d:
		var y := top + GAUGE_H * v / max_d
		depth_ui.draw_line(Vector2(bar_w, y), Vector2(bar_w + 6.0, y), Color(1, 1, 1, 0.7), 1.5)
		depth_ui.draw_string(font, Vector2(bar_w + 9.0, y + 5.0), str(int(v)), HORIZONTAL_ALIGNMENT_LEFT, 40.0, 13, Color(1, 1, 1, 0.7))
		v += mark
	# Where you are.
	var my := top + GAUGE_H * clampf(depth / max_d, 0.0, 1.0)
	depth_ui.draw_colored_polygon(PackedVector2Array([Vector2(bar_w + 2.0, my), Vector2(bar_w + 16.0, my - 8.0), Vector2(bar_w + 16.0, my + 8.0)]), Color(1.0, 0.85, 0.3))
	depth_ui.draw_line(Vector2(0, my), Vector2(bar_w, my), Color(1.0, 0.85, 0.3), 3.0)
	depth_ui.draw_string(font, Vector2(bar_w + 20.0, my + 6.0), "%d" % int(round(depth)), HORIZONTAL_ALIGNMENT_LEFT, 50.0, 20, Color(1.0, 0.9, 0.4))
	# Are you going up or down right now?
	var tx := bar_w + 62.0
	if depth_rate > 0.25:
		depth_ui.draw_colored_polygon(PackedVector2Array([Vector2(tx - 8, my - 5), Vector2(tx + 8, my - 5), Vector2(tx, my + 8)]), Color(1.0, 0.45, 0.35))
	elif depth_rate < -0.25:
		depth_ui.draw_colored_polygon(PackedVector2Array([Vector2(tx - 8, my + 5), Vector2(tx + 8, my + 5), Vector2(tx, my - 8)]), Color(0.5, 1.0, 0.5))
	depth_ui.draw_string(font, Vector2(0, top + GAUGE_H + 20.0), "DEPTH", HORIZONTAL_ALIGNMENT_LEFT, 120.0, 14, Color(1, 1, 1, 0.8))

# Beside the crosshair: how far you are looking up or down, so you know which way a dig would go.
func _draw_pitch() -> void:
	var font := ThemeDB.fallback_font
	var h := 100.0
	var cx := 14.0
	var cy := 60.0
	pitch_ui.draw_line(Vector2(cx, cy - h * 0.5), Vector2(cx, cy + h * 0.5), Color(1, 1, 1, 0.6), 2.0)
	for deg in [-60, -30, 0, 30, 60]:
		var y := cy - float(deg) / 90.0 * h * 0.5
		var tick_len := 12.0 if deg == 0 else 6.0
		pitch_ui.draw_line(Vector2(cx - tick_len * 0.5, y), Vector2(cx + tick_len * 0.5, y), Color(1, 1, 1, 0.8 if deg == 0 else 0.5), 2.0 if deg == 0 else 1.5)
	var pitch := clampf(look_pitch(), -90.0, 90.0)
	var py := cy - pitch / 90.0 * h * 0.5
	var col := Color(0.5, 1.0, 0.5) if pitch > 8.0 else (Color(1.0, 0.5, 0.4) if pitch < -8.0 else Color(1.0, 0.9, 0.5))
	pitch_ui.draw_colored_polygon(PackedVector2Array([Vector2(cx + 5, py), Vector2(cx + 17, py - 7), Vector2(cx + 17, py + 7)]), col)
	pitch_ui.draw_string(font, Vector2(cx - 12, cy - h * 0.5 - 6.0), "UP", HORIZONTAL_ALIGNMENT_LEFT, 40.0, 14, Color(0.6, 1.0, 0.5, 0.9))
	pitch_ui.draw_string(font, Vector2(cx - 22, cy + h * 0.5 + 16.0), "DOWN", HORIZONTAL_ALIGNMENT_LEFT, 50.0, 14, Color(1.0, 0.55, 0.45, 0.9))
	var word := "up" if pitch > 8.0 else ("down" if pitch < -8.0 else "level")
	pitch_ui.draw_string(font, Vector2(cx + 22, cy + 5.0), "%s %d°" % [word, int(absf(round(pitch)))] if word != "level" else "level", HORIZONTAL_ALIGNMENT_LEFT, 80.0, 15, col)

# 0 = north, 90 = east, clockwise. For a direction on the ground given as (x, z).
func bearing(v: Vector2) -> float:
	return atan2(v.x, -v.y)

func heading() -> float:
	var f: Vector3 = -m.ant.camera.global_transform.basis.z
	return atan2(f.x, -f.z)

func x_for(rel: float) -> float:
	return WIDTH * 0.5 + rel / SPAN * WIDTH

# The strip's shade from end to end: light at the ends, deepening smoothly to the middle.
static func shade_texture() -> GradientTexture1D:
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in 17:
		var u := float(i) / 16.0
		offsets.append(u)
		colors.append(SHADE_ENDS.lerp(SHADE_MIDDLE, 0.5 - 0.5 * cos(TAU * u)))
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = colors
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var tex := GradientTexture1D.new()
	tex.gradient = g
	tex.width = int(WIDTH)
	return tex

func _draw_strip() -> void:
	var font := ThemeDB.fallback_font
	strip.draw_texture_rect(shade, Rect2(0, 0, WIDTH, HEIGHT), false)
	var h := heading()

	# Tick marks every 15 degrees, with the compass points labelled.
	var names := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
	for deg in range(0, 360, 15):
		var rel := wrapf(deg_to_rad(float(deg)) - h, -PI, PI)
		if absf(rel) > SPAN * 0.5:
			continue
		var x := x_for(rel)
		if names.has(deg):
			var big := deg % 90 == 0
			var fs := 22 if big else 16
			var col := Color(1.0, 0.85, 0.4) if deg == 0 else Color(1, 1, 1, 0.95 if big else 0.7)
			strip.draw_line(Vector2(x, 0), Vector2(x, 10), Color(1, 1, 1, 0.9), 2.0)
			# A soft dark edge, so the letters still read toward the ends, where the shade is light.
			strip.draw_string_outline(font, Vector2(x - 20, 29), names[deg], HORIZONTAL_ALIGNMENT_CENTER, 40.0, fs, 4,
					Color(0, 0, 0, 0.45 * col.a))
			strip.draw_string(font, Vector2(x - 20, 29), names[deg], HORIZONTAL_ALIGNMENT_CENTER, 40.0, fs, col)
		else:
			strip.draw_line(Vector2(x, 0), Vector2(x, 6), Color(1, 1, 1, 0.45), 1.0)

	# Where you are facing.
	strip.draw_colored_polygon(PackedVector2Array([Vector2(WIDTH * 0.5 - 6, HEIGHT), Vector2(WIDTH * 0.5 + 6, HEIGHT), Vector2(WIDTH * 0.5, HEIGHT - 9)]), Color(1, 1, 1, 0.95))

	# What you are tracking.
	var me := Vector2(m.ant.global_position.x, m.ant.global_position.z)
	for t in m.progression.compass_targets() + m.raids.compass_targets():
		var dv: Vector2 = (t["pos"] as Vector2) - me
		var rel := wrapf(bearing(dv) - h, -PI, PI)
		var off := absf(rel) > SPAN * 0.5
		var x := x_for(clampf(rel, -SPAN * 0.5, SPAN * 0.5))
		var col: Color = t["color"]
		var y := 36.0
		if off:
			var dir := 1.0 if rel > 0.0 else -1.0
			strip.draw_colored_polygon(PackedVector2Array([Vector2(x, y - 8), Vector2(x, y + 8), Vector2(x + dir * 10, y)]), col)
		else:
			strip.draw_colored_polygon(PackedVector2Array([Vector2(x, y - 9), Vector2(x + 8, y), Vector2(x, y + 9), Vector2(x - 8, y)]), col)
			strip.draw_polyline(PackedVector2Array([Vector2(x, y - 9), Vector2(x + 8, y), Vector2(x, y + 9), Vector2(x - 8, y), Vector2(x, y - 9)]), Color(0, 0, 0, 0.8), 1.5)
		var label := "%s %d" % [t["label"], int(dv.length())]
		var lx := clampf(x - 50, 2.0, WIDTH - 102.0)
		strip.draw_string(font, Vector2(lx, HEIGHT + 16), label, HORIZONTAL_ALIGNMENT_CENTER, 100.0, 14, col)
