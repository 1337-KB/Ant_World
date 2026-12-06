class_name StorageUI
extends CanvasLayer

# The panel for a wooden box or water barrel. Press E near one to open it, E again to close.
# It is a parchment sheet on a rope, like the settings and craft menus. Each line is one thing the box
# can hold: how much is in the box, how much you carry, and Put / Take in ink. The list scrolls (mouse
# wheel or drag the ink bar) when it is longer than the screen. Things you have, or the box has, come
# first. Along the top you pick how much one click moves: 1, 10, 50 or all.

const Art := preload("res://ui/parchment_art.gd")
const NAMES := {"soil": "Soil", "water": "Water"}
const SHEET_W := 680
const ROW_H := 38
const NAME_W := 210
const NUM_W := 120
const MARGIN := 40          # space kept free above and below the sheet

var ant: Ant
var is_open := false
var container: Placeable = null

var parts: Dictionary
var holder: Control
var col: VBoxContainer
var title: Label
var amount_row: HBoxContainer
var scroll: ScrollContainer
var rows_box: VBoxContainer
var rows := {}   # kind -> {"stored": Label, "carry": Label, "put": Button, "take": Button}
var amount := -1   # how much one click of Put or Take moves. -1 means as much as will fit.

func _ready() -> void:
	layer = 15
	parts = Art.sheet_parts(SHEET_W)
	holder = parts["holder"]
	add_child(holder)
	var sheet: PanelContainer = parts["sheet"]
	col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	sheet.add_child(col)

	var top := HBoxContainer.new()
	col.add_child(top)
	title = Art.ink_label("Wooden box", Art.CAVEAT, 700, 42, Art.INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var hint := Art.ink_label("E to close", Art.LORA_ITALIC, 400, 14, Art.INK_SOFT)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(hint)

	amount_row = HBoxContainer.new()
	amount_row.add_theme_constant_override("separation", 18)
	col.add_child(amount_row)
	show_amounts()

	col.add_child(Art.rule_rect(61))
	# Column heads.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(cell("", NAME_W, Art.LORA_ITALIC, 14, Art.INK_SOFT))
	head.add_child(cell("in the box", NUM_W, Art.LORA_ITALIC, 14, Art.INK_SOFT))
	head.add_child(cell("on you", NUM_W, Art.LORA_ITALIC, 14, Art.INK_SOFT))
	col.add_child(head)

	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	style_scrollbar(scroll.get_v_scroll_bar())
	col.add_child(scroll)
	rows_box = VBoxContainer.new()
	rows_box.add_theme_constant_override("separation", 0)
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var room_for_bar := MarginContainer.new()   # keeps Take clear of the scroll bar
	room_for_bar.add_theme_constant_override("margin_right", 18)
	room_for_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_for_bar.add_child(rows_box)
	scroll.add_child(room_for_bar)
	col.add_child(Art.rule_rect(62))
	holder.visible = false

# 1 / 10 / 50 / All, the chosen one underlined.
func show_amounts() -> void:
	for c in amount_row.get_children():
		c.queue_free()
	var l := Art.ink_label("Each click moves", Art.LORA, 400, 16, Art.INK_SOFT)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount_row.add_child(l)
	for opt in [[1, "1"], [10, "10"], [50, "50"], [-1, "all"]]:
		var on: bool = opt[0] == amount
		var b := ink_button(opt[1], func():
			amount = opt[0]
			show_amounts(), 24, on)
		b.add_theme_color_override("font_color", Art.INK if on else Art.INK_SOFT)
		amount_row.add_child(b)

func open(c: Placeable) -> void:
	container = c
	is_open = true
	title.text = Crafting.RECIPES[c.type]["label"]
	for child in rows_box.get_children():
		child.queue_free()
	rows.clear()
	# What you or the box actually have comes first; the rest keeps its usual order.
	var caps: Dictionary = Crafting.RECIPES[c.type]["caps"]
	var have: Array = []
	var empty: Array = []
	for kind in caps:
		if float(c.stock.get(kind, 0.0)) > 0.0 or ant.carried(kind) > 0.0:
			have.append(kind)
		else:
			empty.append(kind)
	var i := 0
	for kind in have + empty:
		add_row(kind, i)
		i += 1
	scroll.scroll_vertical = 0
	holder.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()
	fit()

func add_row(kind: String, i: int) -> void:
	var r := HBoxContainer.new()
	r.custom_minimum_size = Vector2(0, ROW_H)
	r.add_theme_constant_override("separation", 10)
	r.add_child(cell(kind_name(kind), NAME_W, Art.LORA, 18, Art.INK))
	var stored := cell("", NUM_W, Art.CAVEAT, 24, Art.INK)
	r.add_child(stored)
	var carry := cell("", NUM_W, Art.CAVEAT, 24, Art.INK)
	r.add_child(carry)
	var put := ink_button("Put", move_in.bind(kind), 24)
	put.custom_minimum_size = Vector2(56, 0)
	r.add_child(put)
	var take := ink_button("Take", move_out.bind(kind), 24)
	take.custom_minimum_size = Vector2(56, 0)
	r.add_child(take)
	# A faint wash on every other line, so the eye can follow a line across.
	if i % 2 == 1:
		r.draw.connect(func(): r.draw_rect(Rect2(Vector2(-6, 2), r.size + Vector2(6, -4)), Color(Art.INK_SOFT, 0.07)))
	rows_box.add_child(r)
	rows[kind] = {"stored": stored, "carry": carry, "put": put, "take": take}

func cell(text: String, w: int, font: String, size: int, color: Color) -> Label:
	var l := Art.ink_label(text, font, 700 if font == Art.CAVEAT else 400, size, color)
	l.custom_minimum_size = Vector2(w, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	return l

func close() -> void:
	is_open = false
	container = null
	holder.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_delta: float) -> void:
	if not is_open:
		return
	# Walked away, or the container is gone.
	if not is_instance_valid(container) or container.global_position.distance_to(ant.global_position) > 8.0:
		close()
		return
	refresh()
	fit()

# The sheet grows with the list until it would leave the screen; past that the list scrolls.
func fit() -> void:
	var view := get_viewport().get_visible_rect().size
	scroll.custom_minimum_size.y = 0
	var rest := col.get_combined_minimum_size().y + 52.0   # everything but the list, with the paper's margins
	var room := maxf(ROW_H * 3.0, view.y - 2.0 * MARGIN - rest)
	var want := rows_box.get_combined_minimum_size().y
	scroll.custom_minimum_size.y = minf(want, room)
	Art.fit_sheet(parts, int(rest + scroll.custom_minimum_size.y))
	holder.position = ((view - holder.size) * 0.5).round()

func kind_name(kind: String) -> String:
	if NAMES.has(kind):
		return NAMES[kind]
	return Pickup.KINDS[kind]["label"]

func refresh() -> void:
	for kind in rows:
		var r: Dictionary = rows[kind]
		var s := int(container.stock.get(kind, 0.0))
		var c := int(ant.carried(kind))
		var sl: Label = r["stored"]
		sl.text = "%d / %d" % [s, int(container.cap(kind))]
		sl.add_theme_color_override("font_color", Art.INK if s > 0 else Art.INK_SOFT)
		var cl: Label = r["carry"]
		cl.text = "%d / %d" % [c, int(ant.carry_cap(kind))]
		cl.add_theme_color_override("font_color", Art.INK if c > 0 else Art.INK_SOFT)
		# Put and Take fade when there is nothing to move.
		set_live(r["put"], c > 0 and s < int(container.cap(kind)))
		set_live(r["take"], s > 0 and c < int(ant.carry_cap(kind)))

func set_live(b: Button, live: bool) -> void:
	b.modulate.a = 1.0 if live else 0.3
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if live else Control.CURSOR_ARROW

# Text you click, in ink, red when the mouse is over it and underlined when it is the one chosen.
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
	var none := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, none)
	if underlined:
		b.draw.connect(func():
			var y := b.size.y - 4.0
			b.draw_line(Vector2(2, y), Vector2(b.size.x - 2, y - 1.5), Art.INK_BAD, 2.2, true))
	b.pressed.connect(action)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b

# A thin ink scroll bar on the paper instead of the grey default one.
func style_scrollbar(bar: VScrollBar) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(Art.INK_SOFT, 0.12)
	track.set_corner_radius_all(3)
	track.content_margin_left = 3
	track.content_margin_right = 3
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(Art.INK_SOFT, 0.7)
	grab.set_corner_radius_all(3)
	var grab_hi := grab.duplicate() as StyleBoxFlat
	grab_hi.bg_color = Color(Art.INK, 0.9)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab_hi)
	bar.add_theme_stylebox_override("grabber_pressed", grab_hi)
	bar.custom_minimum_size = Vector2(8, 0)

# The chosen amount of what you carry of this kind, as much as fits.
func move_in(kind: String) -> void:
	var have := ant.carried(kind)
	var room := container.cap(kind) - float(container.stock.get(kind, 0.0))
	var n := minf(have, room)
	if amount > 0:
		n = minf(n, float(amount))
	if kind != "soil" and kind != "water":
		n = floorf(n)
	if n <= 0.0:
		return
	ant.set_carried(kind, have - n)
	container.stock[kind] = float(container.stock.get(kind, 0.0)) + n
	refresh()

# The chosen amount of what it holds, as much as you have room to carry.
func move_out(kind: String) -> void:
	var stored := float(container.stock.get(kind, 0.0))
	var room := ant.carry_cap(kind) - ant.carried(kind)
	var n := minf(stored, room)
	if amount > 0:
		n = minf(n, float(amount))
	if kind != "soil" and kind != "water":
		n = floorf(n)
	if n <= 0.0:
		return
	ant.set_carried(kind, ant.carried(kind) + n)
	container.stock[kind] = stored - n
	refresh()
