class_name XpBar
extends CanvasLayer

# The XP bar: a small bar in the bottom-left corner, with your ant's level above it on the left and the XP into this
# level on the right. Each gain floats up beside it ("+150 XP"). When the bar is full the ant goes up a level
# (upgrades.gd): the bar flashes gold, empties and starts again. Hidden while a loading screen is up.

const WIDTH := 200.0
const HEIGHT := 6.0
const LEFT := 24.0            # from the left edge of the screen
const BOTTOM := 30.0          # from the bottom edge, to the bar
const BACK := Color(0.03, 0.03, 0.03, 0.55)
const FILL := Color(0.93, 0.74, 0.27)
const FLASH := Color(1.0, 0.95, 0.7)
const EASE := 4.0             # how quickly the fill catches up with your XP
const FLOAT_TIME := 1.6       # seconds a "+XP" note floats
const FLOAT_RISE := 26.0

var m: Main
var root: Control
var back: Panel
var fill: Panel
var fill_style: StyleBoxFlat
var badge: Label
var amount_l: Label
var notes: Array = []         # {"label", "age"}
var shown := 0.0              # the fill's share, easing towards the real one
var shown_level := 0
var flash := 0.0

func rounded(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(3)
	return sb

func small_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func setup(main: Main) -> void:
	m = main
	layer = 4
	root = Control.new()
	root.anchor_top = 1.0
	root.anchor_bottom = 1.0
	root.offset_left = LEFT
	root.offset_right = LEFT + WIDTH
	root.offset_top = -BOTTOM - HEIGHT
	root.offset_bottom = -BOTTOM
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	back = Panel.new()
	back.add_theme_stylebox_override("panel", rounded(BACK))
	back.size = Vector2(WIDTH, HEIGHT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(back)
	fill = Panel.new()
	fill_style = rounded(FILL)
	fill.add_theme_stylebox_override("panel", fill_style)
	fill.size = Vector2(0, HEIGHT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fill)
	badge = small_label(15)
	badge.position = Vector2(0, -24)
	badge.size = Vector2(80, 20)
	root.add_child(badge)
	amount_l = small_label(12)
	amount_l.position = Vector2(WIDTH - 120, -21)
	amount_l.size = Vector2(120, 18)
	amount_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount_l.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	root.add_child(amount_l)
	m.upgrades.gained.connect(_on_gained)
	m.upgrades.levelled.connect(_on_levelled)

func target() -> float:
	var b: Array = m.upgrades.bar()
	return clampf(float(b[0]) / maxf(float(b[1]), 1.0), 0.0, 1.0)

func _process(delta: float) -> void:
	if m == null or m.upgrades == null:
		return
	root.visible = not bool(m.get("loading"))
	var u: Upgrades = m.upgrades
	if shown_level != u.level():
		if shown_level != 0 and u.level() > shown_level:
			shown = 1.0   # the old level's bar fills up first, then flashes
		shown_level = u.level()
	var t := target()
	if flash > 0.0:
		flash = maxf(0.0, flash - delta)
		if flash <= 0.0:
			shown = 0.0
	else:
		shown = lerpf(shown, t, 1.0 - exp(-EASE * delta))
	fill.size = Vector2(WIDTH * shown, HEIGHT)
	fill.visible = shown > 0.02
	fill_style.bg_color = FILL.lerp(FLASH, clampf(flash / 0.6, 0.0, 1.0))
	badge.text = "LV %d" % u.level()
	var b: Array = u.bar()
	amount_l.text = "MAX" if u.maxed() else "%d / %d XP" % [int(b[0]), int(b[1])]
	badge.add_theme_color_override("font_color", Color.WHITE.lerp(FILL, clampf(flash, 0.0, 1.0)))
	var newer := 0   # each newer note pushes the older ones up, so they never sit on top of each other
	for i in range(notes.size() - 1, -1, -1):
		var n: Dictionary = notes[i]
		n["age"] = float(n["age"]) + delta
		n["lift"] = lerpf(float(n.get("lift", 0.0)), 20.0 * newer, 1.0 - exp(-12.0 * delta))
		newer += 1
	for n: Dictionary in notes.duplicate():
		var l: Label = n["label"]
		var k := float(n["age"]) / FLOAT_TIME
		l.position.y = -14.0 - FLOAT_RISE * k - float(n["lift"])
		l.modulate.a = clampf(1.0 - (k - 0.6) / 0.4, 0.0, 1.0)
		if k >= 1.0:
			l.queue_free()
			notes.erase(n)

func _on_gained(amount: int, _why: String) -> void:
	if m.upgrades.catch_up:
		return
	var l := Label.new()
	l.text = "+%d XP" % amount
	l.position = Vector2(WIDTH + 10.0, -14.0)   # just right of the bar
	l.add_theme_font_size_override("font_size", 14 if amount < Upgrades.BIG_GAIN else 18)
	l.add_theme_color_override("font_color", FILL)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	notes.append({"label": l, "age": 0.0})
	if notes.size() > 4:
		(notes[0]["label"] as Label).queue_free()
		notes.remove_at(0)

func _on_levelled(_l: int) -> void:
	flash = 1.2
	shown = 1.0
