class_name Hints
extends CanvasLayer

# First-time hints: a small parchment tag near the bottom of the screen that shows a key and what it does,
# the first time it is useful (the first steps, the first water you stand in, the first night...). It
# shows the key you actually use, even if you have changed it (settings.gd), and goes away once you do the
# thing, or after a while if you do not. Each hint shows once, ever; "Show all the hints again" in the Esc
# menu brings them back, and they can be switched off there too.

const Art := preload("res://ui/parchment_art.gd")
const KeyCap := preload("res://ui/settings_menu.gd").KeyCap
const SHOW_MAX := 14.0     # seconds a hint stays if you do not do the thing
const GAP := 2.5           # seconds between one hint going and the next coming
const CHECK_EVERY := 0.5

var m: Main
var tag: PanelContainer
var row: HBoxContainer
var current := ""          # the hint on screen, or ""
var shown_for := 0.0
var gap := 4.0             # a few seconds of quiet when the game starts
var check_timer := 0.0
var play_time := 0.0
var start_pos := Vector3.ZERO
var fade := 0.0

# name: [the actions whose keys to show (settings.gd), what it says]
const HINTS := {
	"walk": [["forward", "left", "back", "right"], "Walk. The mouse looks around."],
	"jump": [["jump"], "Jump"],
	"sprint": [["sprint"], "Hold to sprint"],
	"dig": [[], "Hold left click to dig. Hold X and click to fill."],
	"drink": [["drink"], "Hold to drink"],
	"craft": [["craft"], "You have enough to craft something"],
	"ring": [["ring"], "Hold for your wheel: your hotbar, and a paint tab"],
	"map": [["map"], "Your map"],
	"journal": [["=Esc"], "Your journal of creatures and plants is in this menu"],
	"night": [[], "Night is falling. Creatures get bolder; head underground."],
	"rain": [[], "Each drop hits like a rock. Get under a bush, a roof or into a tunnel."],
	"lightning": [[], "Lightning! A leaf umbrella will not stop it. Get under real cover."],
	"hungry": [["eat"], "You are hungry: your queen cannot heal you. Eat sugar before you starve."],
	"mound": [[], "Guards see only ahead. Kill a drumming guard in 3 s or the alarm sounds."],
	"scent": [["=Shift+Z"], "Wear termite scent: termites take you for one of them for 30 s"],
}
# Pressing one of these keys means you did what the hint says.
const DONE_BY := {"walk": ["forward", "left", "back", "right"], "jump": ["jump"], "sprint": ["sprint"], "drink": ["drink"],
		"craft": ["craft"], "ring": ["ring"], "map": ["map"], "hungry": ["eat"]}

func setup(main: Main) -> void:
	m = main
	layer = 6
	tag = PanelContainer.new()
	var st := StyleBoxTexture.new()
	st.texture = Art.paper(520, 72)
	st.content_margin_left = 22
	st.content_margin_right = 26
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	tag.add_theme_stylebox_override("panel", st)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(row)
	add_child(tag)
	tag.visible = false

func _process(delta: float) -> void:
	if m == null or m.ant == null or m.settings == null:
		return
	play_time += delta
	if start_pos == Vector3.ZERO:
		start_pos = m.ant.global_position
	if current != "":
		shown_for += delta
		if wheel_open():
			fade = maxf(0.0, fade - delta * 6.0)   # it steps aside: the wheel names what you point at just here
		else:
			fade = minf(1.0, fade + delta * 3.0)
		if shown_for > SHOW_MAX or not bool(m.settings.get_value("hints")):
			finish()
	else:
		fade = maxf(0.0, fade - delta * 3.0)
		gap -= delta
		check_timer -= delta
		if gap <= 0.0 and check_timer <= 0.0 and bool(m.settings.get_value("hints")) and not menus_open():
			check_timer = CHECK_EVERY
			var due := next_due()
			if due != "":
				show_hint(due)
	tag.visible = fade > 0.01
	tag.modulate.a = fade
	var view := get_viewport().get_visible_rect().size
	tag.position = Vector2((view.x - tag.size.x) * 0.5, view.y - tag.size.y - 70.0).round()

func menus_open() -> bool:
	return m.crafting.is_open or m.journal.is_open or m.storage_ui.is_open or m.settings_menu.is_open or wheel_open()

# The Alt wheel (ui/hotbar_arc.gd) is held open.
func wheel_open() -> bool:
	return m.crafting != null and m.crafting.arc != null and bool(m.crafting.arc.get("open"))

# The first hint not yet seen whose moment has come.
func next_due() -> String:
	var ant := m.ant
	var open: float = m.atmos.openness
	for name in HINTS:
		if m.settings.hint_seen(name):
			continue
		var due := false
		match name:
			"walk": due = play_time > 3.0
			"jump": due = m.settings.hint_seen("walk")
			"sprint": due = m.settings.hint_seen("jump") and ant.global_position.distance_to(start_pos) > 15.0
			"dig": due = play_time > 45.0
			"drink": due = not m.water.water_source.is_empty()
			"craft": due = can_craft_any()
			"ring": due = has_item()
			"map": due = ant.global_position.distance_to(start_pos) > 150.0
			"journal": due = play_time > 300.0
			"night": due = sin(m.atmos.day_time * TAU) < -0.05 and open > 0.6
			"rain": due = m.travel.rain_time > 0.0 and open > 0.6
			"lightning": due = m.weather.kind == "storm" and open > 0.6
			"hungry": due = ant.hungry()
			"mound": due = m.mound_raid != null and not m.mound_raid.col.is_empty()
			"scent": due = int(ant.inventory.get("scent", 0)) > 0
		if due:
			return name
	return ""

func can_craft_any() -> bool:
	for t in Crafting.RECIPES:
		if m.crafting.can_craft(t):
			return true
	return false

func has_item() -> bool:
	for s in m.crafting.slots:
		if s != "":
			return true
	return false

func show_hint(name: String) -> void:
	current = name
	shown_for = 0.0
	for c in row.get_children():
		c.queue_free()
	var leaf := TextureRect.new()
	leaf.texture = Art.leaf(34, name.length())
	leaf.custom_minimum_size = Vector2(34, 34)
	leaf.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(leaf)
	for action in HINTS[name][0]:
		var k := KeyCap.new()
		k.text = action.substr(1) if action.begins_with("=") else m.settings.key_name(action)   # "=Esc": a key shown as it is
		k.custom_minimum_size = Vector2(maxf(44.0, 14.0 * k.text.length() + 18.0), 34)
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(k)
	var l := Art.ink_label(m.settings.relabel(HINTS[name][1]), Art.CAVEAT, 700, 26, Art.INK)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	row.add_child(l)
	tag.reset_size()

func finish() -> void:
	if current != "":
		m.settings.mark_hint(current)
	current = ""
	gap = GAP

# main.gd passes every key press here: pressing the key a hint is about counts as doing it.
func key_pressed(code: int) -> void:
	if current == "" or not DONE_BY.has(current):
		return
	for action in DONE_BY[current]:
		if m.settings.default_key(action) == code:
			finish()
			return

# A dig with the mouse counts for the dig hint.
func dug() -> void:
	if current == "dig":
		finish()
