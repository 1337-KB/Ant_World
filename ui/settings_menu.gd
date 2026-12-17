extends CanvasLayer

# The pause menu (Esc): a parchment sheet lashed on a rope, like the craft and goals menus. Four pages,
# picked along the top: Picture, Sound, Controls and Game. Each row is a label in ink and a control drawn
# in the same ink: a slider with a leaf for its handle, a choice you step through with the arrows on
# either side, a checkbox, or (on the Controls page) the key you press, in a small inked box you click to
# change. Along the bottom: back to the game, your journal of creatures and plants, save, and quit.
#
# The menu only shows and changes values; settings.gd owns them, applies them and saves them to disk.

const Art := preload("res://ui/parchment_art.gd")
const SHEET_W := 720
const ROW_H := 40
const LABEL_W := 230
const PAGES := ["Picture", "Sound", "Controls", "Game"]

var settings                 # managers/settings.gd
var parts: Dictionary
var holder: Control
var col: VBoxContainer
var tab_row: HBoxContainer
var body: VBoxContainer
var page := 0
var is_open := false
var waiting_for: String = ""   # the action whose key is being changed, or ""
var on_resume: Callable
var on_save: Callable
var on_journal: Callable
var on_quit: Callable

func setup(s) -> void:
	settings = s
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()   # the game dims behind the sheet
	shade.color = Color(0.02, 0.015, 0.01, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	parts = Art.sheet_parts(SHEET_W)
	holder = parts["holder"]
	add_child(holder)
	var sheet: PanelContainer = parts["sheet"]
	col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	sheet.add_child(col)
	var title := Art.ink_label("Settings", Art.CAVEAT, 700, 44, Art.INK)
	col.add_child(title)
	tab_row = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 26)
	col.add_child(tab_row)
	col.add_child(Art.rule_rect(51))
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 2)
	body.custom_minimum_size = Vector2(0, 8 * ROW_H)
	col.add_child(body)
	col.add_child(Art.rule_rect(52))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 34)
	col.add_child(foot)
	foot.add_child(ink_button("Back to the game", func(): if on_resume.is_valid(): on_resume.call()))
	foot.add_child(ink_button("Journal", func(): if on_journal.is_valid(): on_journal.call()))
	foot.add_child(ink_button("Save", func(): if on_save.is_valid(): on_save.call()))
	foot.add_child(ink_button("Save and quit", func(): if on_quit.is_valid(): on_quit.call()))
	show_page(0)
	visible = false

func open() -> void:
	is_open = true
	visible = true
	waiting_for = ""
	show_page(page)

func close() -> void:
	is_open = false
	visible = false
	waiting_for = ""

# ---------- Pages ----------

func show_page(i: int) -> void:
	page = i
	for c in tab_row.get_children():
		c.queue_free()
	for k in PAGES.size():
		var on := k == page
		var t := ink_button(PAGES[k], show_page.bind(k), 26, on)
		t.add_theme_color_override("font_color", Art.INK if on else Art.INK_SOFT)
		tab_row.add_child(t)
	for c in body.get_children():
		c.queue_free()
	match PAGES[page]:
		"Picture":
			choice_row("Quality", "quality", ["Low", "Medium", "High"])
			slider_row("Draw distance", "draw_distance", ["Near", "Far"])
			slider_row("Sharpness", "render_scale", ["Soft", "Sharp"])
			slider_row("Field of view", "fov", ["Narrow", "Wide"])
			check_row("Floating dust and pollen", "dust")
			slider_row("Grass density", "grass_density", ["Off", "Thick"])
			check_row("Grass shadows", "grass_shadows")
			check_row("Full screen", "fullscreen")
			check_row("Steady frame rate (VSync)", "vsync")
		"Sound":
			slider_row("Everything", "vol_master", ["Off", "Full"])
			slider_row("World around you", "vol_ambience", ["Off", "Full"])
			slider_row("Wind and footsteps", "vol_effects", ["Off", "Full"])
		"Controls":
			slider_row("Mouse speed", "mouse_speed", ["Slow", "Fast"])
			check_row("Turn the camera up and down the other way", "invert_y")
			key_grid()
		"Game":
			check_row("Show hints the first time something matters", "hints")
			check_row("Show the key list at the top (F1)", "help_line")
			var again := ink_button("Show all the hints again", func(): settings.reset_hints(), 20)
			body.add_child(again)

func row(label: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.custom_minimum_size = Vector2(0, ROW_H)
	r.add_theme_constant_override("separation", 14)
	var l := Art.ink_label(label, Art.LORA, 400, 18, Art.INK)
	l.custom_minimum_size = Vector2(LABEL_W, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	r.add_child(l)
	body.add_child(r)
	return r

func slider_row(label: String, key: String, ends: Array) -> void:
	var r := row(label)
	r.add_child(end_word(ends[0]))
	var s := InkSlider.new()
	s.value = float(settings.get_value(key))
	s.custom_minimum_size = Vector2(250, ROW_H)
	s.changed.connect(func(v: float): settings.set_value(key, v))
	r.add_child(s)
	r.add_child(end_word(ends[1]))

func end_word(t: String) -> Label:
	var l := Art.ink_label(t, Art.CAVEAT, 500, 19, Art.INK_SOFT)
	l.custom_minimum_size = Vector2(46, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	return l

func choice_row(label: String, key: String, names: Array) -> void:
	var r := row(label)
	var cur := int(settings.get_value(key))
	var word := Art.ink_label(names[cur], Art.CAVEAT, 700, 24, Art.INK)
	word.custom_minimum_size = Vector2(110, 0)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	word.size_flags_vertical = Control.SIZE_FILL
	var step := func(d: int):
		var v := posmod(int(settings.get_value(key)) + d, names.size())
		settings.set_value(key, v)
		word.text = names[v]
	r.add_child(ink_button("‹", step.bind(-1), 30))
	r.add_child(word)
	r.add_child(ink_button("›", step.bind(1), 30))
	if key == "quality":
		var fast := ink_button("Fast preset", apply_fast_preset, 20)
		fast.tooltip_text = "Low quality, near scenery, 50% resolution, half-density grass, no grass shadows or dust. Saves these settings."
		r.add_child(fast)

func apply_fast_preset() -> void:
	settings.apply_fast_preset()
	show_page(page)

func check_row(label: String, key: String) -> void:
	var r := row(label)
	var box := TextureButton.new()
	box.texture_normal = Art.checkbox(bool(settings.get_value(key)), key.length())
	box.custom_minimum_size = Vector2(30, 30)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.pressed.connect(func():
		var v := not bool(settings.get_value(key))
		settings.set_value(key, v)
		box.texture_normal = Art.checkbox(v, key.length()))
	r.add_child(box)
	r.move_child(box, 0)   # the box sits before its words, like a list you tick off
	(r.get_child(1) as Label).custom_minimum_size = Vector2(0, 0)

# The keys, two columns: what it does, and the key for it in a little inked box.
func key_grid() -> void:
	var note := Art.ink_label("Click a key to change it, then press the new one. Esc leaves it as it was.", Art.LORA_ITALIC, 400, 14, Art.INK_SOFT)
	body.add_child(note)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	body.add_child(grid)
	for a in settings.ACTIONS:
		var l := Art.ink_label(a[1], Art.LORA, 400, 14, Art.INK)
		l.custom_minimum_size = Vector2(104, 0)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grid.add_child(l)
		var k := KeyCap.new()
		k.text = "press..." if waiting_for == a[0] else settings.key_name(a[0])
		k.waiting = waiting_for == a[0]
		k.custom_minimum_size = Vector2(84, 28)
		k.pressed.connect(func():
			waiting_for = a[0]
			show_page(page))
		grid.add_child(k)
	body.add_child(ink_button("Put all the keys back as they were", func():
		settings.reset_keys()
		show_page(page), 20))

# While waiting for a new key, the next key press is it (Esc leaves the old one).
func _input(event: InputEvent) -> void:
	if not is_open or waiting_for == "":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode != KEY_ESCAPE:
			settings.rebind(waiting_for, event)
		waiting_for = ""
		show_page(page)
		get_viewport().set_input_as_handled()

# Text you click, in ink, underlined when it is the page you are on or the mouse is over it.
func ink_button(text: String, action: Callable, size: int = 22, underlined: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", Art.font(Art.CAVEAT, 700))
	b.add_theme_font_size_override("font_size", size)
	for st in ["font_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, Art.INK)
	b.add_theme_color_override("font_hover_color", Art.INK_BAD)
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, empty)
	if underlined:
		b.draw.connect(func():
			var y := b.size.y - 4.0
			b.draw_line(Vector2(2, y), Vector2(b.size.x - 2, y - 1.5), Art.INK_BAD, 2.2, true))
	b.pressed.connect(action)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b

func _process(_delta: float) -> void:
	if not visible:
		return
	var view := get_viewport().get_visible_rect().size
	var h := int(col.get_combined_minimum_size().y) + 52
	Art.fit_sheet(parts, h)
	holder.position = ((view - holder.size) * 0.5).round()

# ---------- Ink controls ----------

# A slider drawn as a wobbly ink line, washed green up to the value, with a leaf for its handle.
class InkSlider extends Control:
	signal changed(v: float)
	var value := 0.5
	var dragging := false
	var leaf: Texture2D = preload("res://ui/parchment_art.gd").leaf(30, 3)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			dragging = e.pressed
			if e.pressed:
				set_from(e.position.x)
		elif e is InputEventMouseMotion and dragging:
			set_from(e.position.x)
	func set_from(x: float) -> void:
		value = clampf((x - 10.0) / (size.x - 20.0), 0.0, 1.0)
		changed.emit(value)
		queue_redraw()
	func _draw() -> void:
		var ink := Color(0.30, 0.25, 0.12)
		var y := size.y * 0.5
		var pts := PackedVector2Array()
		for i in 25:
			var t := float(i) / 24.0
			pts.append(Vector2(10.0 + t * (size.x - 20.0), y + sin(t * 9.0 + 1.3) * 0.9))
		var x := 10.0 + value * (size.x - 20.0)
		draw_rect(Rect2(10, y - 4, x - 10, 8), Color(0.36, 0.48, 0.17, 0.45))
		draw_polyline(pts, ink, 2.0, true)
		for t in [0.0, 1.0]:
			var e: float = 10.0 + t * (size.x - 20.0)
			draw_line(Vector2(e, y - 6), Vector2(e, y + 6), ink, 2.0, true)
		draw_texture_rect(leaf, Rect2(Vector2(x - 15, y - 15), Vector2(30, 30)), false)

# A key in a small, slightly crooked inked box.
class KeyCap extends Button:
	var waiting := false
	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		var Art := preload("res://ui/parchment_art.gd")
		add_theme_font_override("font", Art.font(Art.CAVEAT, 700))
		add_theme_font_size_override("font_size", 19)
		for st in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color"]:
			add_theme_color_override(st, Art.INK_BAD if waiting else Art.INK)
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(st, empty)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	func _draw() -> void:
		var ink := Color(0.60, 0.16, 0.08) if waiting else Color(0.30, 0.25, 0.12)
		var r := Rect2(Vector2(3, 3), size - Vector2(6, 6))
		var c := [r.position + Vector2(0.5, 1), Vector2(r.end.x - 1, r.position.y), r.end + Vector2(0, -1), Vector2(r.position.x + 1, r.end.y)]
		for i in 4:
			draw_line(c[i], c[(i + 1) % 4], ink, 1.6, true)
		if is_hovered():
			draw_rect(r.grow(-2), Color(ink, 0.08))
