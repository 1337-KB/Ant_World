class_name Crafting
extends CanvasLayer

# The craft menu (press C) and the hotbar. You craft items from the resources you
# are carrying. Crafted items go into the hotbar, and you place them from there.

signal crafted(type: String)
signal took_up(type: String)   # the wheel settled on an item, so it is in your hands now

const SLOT_COUNT := 9
const SOLDIER_RECIPES := ["queen", "campfire", "umbrella", "leaf_boat"]   # all a soldier can make; workers make everything

# Costs are paid from what you carry, not from storage. Change the numbers to tune.
const RECIPES := {
	"box": {
		"label": "Wooden box",
		"desc": "Stores resources and soil. Place it in a storage chamber.",
		"cost": {"fiber": 20},
		"size": Vector3(1.6, 1.2, 1.6),
		"color": Color(0.55, 0.36, 0.18),
		"caps": {"sugar": 100, "pebble": 100, "fiber": 100, "glow": 100, "silk": 100, "resin": 100, "crystal": 100, "relic": 20, "shell": 100, "soil": 150,
			"berry": 100, "petal": 100, "ochre": 100, "woad": 100, "chalk": 100, "charcoal": 100, "henna": 100, "ash": 100, "scent": 100},   # most one box holds of each
	},
	"barrel": {
		"label": "Water barrel",
		"desc": "Stores water for the whole colony.",
		"cost": {"fiber": 15, "pebble": 5},
		"size": Vector3(1.4, 1.8, 1.4),
		"color": Color(0.45, 0.30, 0.16),
		"caps": {"water": 300},
	},
	"lamp": {
		"label": "Glow lamp",
		"desc": "A bead of firefly glow in a lace lantern husk, hung from a twig. Attach it to floors, walls or ceilings for soft light.",
		"cost": {"glow": 3},
		"size": Vector3(0.7, 1.0, 0.7),
		"color": Color(0.85, 1.0, 0.3),
	},
	"crystal_lamp": {
		"label": "Crystal lamp",
		"desc": "Violet quartz points in a stone cup. Attach it to floors, walls or ceilings for a far-reaching cool light.",
		"cost": {"crystal": 2},
		"size": Vector3(0.7, 1.0, 0.7),
		"color": Color(0.55, 0.5, 1.0),
	},
	"campfire": {
		"label": "Campfire",
		"desc": "A ring of pebbles round a tent of twigs, lit with resin. Lights the night, keeps creatures away and sends up hot air you can glide on. Press E beside it to feed it leaf fiber.",
		"cost": {"resin": 2, "fiber": 6},
		"size": Vector3(2.4, 0.6, 2.4),
		"color": Color(0.9, 0.45, 0.15),
	},
	"garden_bed": {
		"label": "Garden bed",
		"desc": "Grow food mushrooms, fiber moss and crystal bloom. Press E beside it to plant, water and harvest. [,] picks the seed.",
		"cost": {"fiber": 12, "pebble": 4},
		"size": Vector3(2.4, 0.9, 2.4),
		"color": Color(0.45, 0.3, 0.16),
	},
	"queen": {
		"label": "Queen",
		"desc": "Your colony's heart. You respawn here. Only one at a time.",
		"cost": {"sugar": 30, "fiber": 20, "pebble": 10},
		"size": Vector3(2.6, 1.8, 3.2),
		"color": Color(0.86, 0.76, 0.6),
	},
	"outpost": {
		"label": "Outpost nest",
		"desc": "A small nest out in the world, at least 120 units from your queen. You respawn at whichever is closer, rest beside it to heal, and keep a small store. Up to 4. Needs a queen.",
		"cost": {"fiber": 12, "pebble": 8, "sugar": 5},
		"size": Vector3(2.6, 1.5, 2.6),
		"color": Color(0.42, 0.3, 0.19),
		"caps": {"sugar": 30, "pebble": 30, "fiber": 30, "glow": 30, "silk": 30, "resin": 30, "crystal": 30, "shell": 30, "water": 60},
	},
	"trap": {
		"label": "Silk trap",
		"desc": "A sticky web. Spiders that walk into it are slowed to a crawl. Catches 3 spiders, then wears out.",
		"cost": {"silk": 5},
		"size": Vector3(2.6, 0.3, 2.6),
		"color": Color(0.92, 0.95, 1.0),
	},
	"resin_trap": {
		"label": "Resin trap",
		"desc": "A sticky pool of resin. Any creature that steps in is held for 8 seconds. Catches 4, then hardens.",
		"cost": {"resin": 6},
		"size": Vector3(2.6, 0.3, 2.6),
		"color": Color(0.95, 0.6, 0.12),
	},
	"pit_trap": {
		"label": "Pit trap",
		"desc": "A hole covered with fiber. Whatever falls in is stuck for 6 seconds and takes 25 damage. Three uses.",
		"cost": {"fiber": 10, "pebble": 4},
		"size": Vector3(2.4, 0.3, 2.4),
		"color": Color(0.3, 0.22, 0.14),
	},
	"acid_trap": {
		"label": "Acid trap",
		"desc": "Bursts when stepped on and burns every creature nearby for 60 damage. Two uses.",
		"cost": {"resin": 4, "glow": 2},
		"size": Vector3(2.4, 0.3, 2.4),
		"color": Color(0.45, 0.9, 0.2),
	},
	"shell_armor": {
		"label": "Shell plate",
		"desc": "A pearl plate that you wear at once (not placed). Each plate cuts the damage you take by 12%, and cracks off after taking 60 damage. Up to 3 plates.",
		"cost": {"shell": 6},
		"size": Vector3(0.5, 0.2, 0.5),
		"color": Color(0.96, 0.78, 0.84),
	},
	"shell_lamp": {
		"label": "Shell lamp",
		"desc": "An open scallop with a glowing pearl inside. Attach it to floors, walls or ceilings for soft pink light.",
		"cost": {"shell": 3},
		"size": Vector3(0.9, 0.6, 0.9),
		"color": Color(0.96, 0.78, 0.84),
	},
	"shell_cluster": {
		"label": "Shell cluster",
		"desc": "A pile of pearly shells. Decoration for your tunnels.",
		"cost": {"shell": 2},
		"size": Vector3(1.1, 0.5, 1.1),
		"color": Color(0.96, 0.78, 0.84),
	},
	"umbrella": {
		"label": "Leaf umbrella",
		"desc": "A broad clover leaf on its stalk, stiffened with resin and bound with silk. Pick its slot to hold it over your head: rain can't hurt you, but you walk slowly and can't sprint, dig or fight. Only one at a time. It lasts about 2 minutes of rain (six or seven showers), longer if you only carry it in dry weather, and wilts 3 days after you make it.",
		"cost": {"fiber": 30, "silk": 10, "resin": 6},
		"size": Vector3(2.0, 1.6, 2.0),
		"color": Color(0.32, 0.56, 0.2),
		"time": 3.0,
		"tool": true,
	},
	"leaf_boat": {
		"label": "Leaf boat",
		"desc": "A broad leaf with its edges curled up, stiffened with silk. The swamp is all water: this is how you cross it. Stand at the water's edge (or swim) and press E to launch it and climb on, W to paddle, A/D to steer. E near land pulls it ashore and you carry it again. Leeches can't reach you on it. Ramming trunks and rocks tears it: after 5 hard knocks it falls apart. Only one at a time.",
		"cost": {"fiber": 24, "silk": 4},
		"size": Vector3(2.0, 0.4, 1.2),
		"color": Color(0.36, 0.6, 0.22),
		"time": 3.0,
		"tool": true,
	},
	"nest_chamber": {
		"label": "Nest chamber",
		"desc": "A dome of chewed soil with a bed of dry grass. Press E beside it to make it your respawn point. At dusk or at night, E lies you down to sleep: the night passes quickly and you heal. You can't sleep with enemies nearby.",
		"cost": {"fiber": 10, "pebble": 6},
		"size": Vector3(3.0, 1.4, 3.0),
		"color": Color(0.4, 0.29, 0.19),
	},
	"collapse_trap": {
		"label": "Collapse trap",
		"desc": "Seals a tunnel. When something steps on it, soil drops from the ceiling and buries the spot, hurting nearby creatures for 40. One use. You can dig through it later.",
		"cost": {"pebble": 8, "fiber": 6},
		"size": Vector3(2.4, 0.3, 2.4),
		"color": Color(0.55, 0.52, 0.5),
	},
}
const ORDER := ["box", "barrel", "garden_bed", "campfire", "lamp", "crystal_lamp", "queen", "outpost", "nest_chamber", "umbrella", "leaf_boat", "trap", "resin_trap", "pit_trap", "acid_trap", "collapse_trap", "shell_armor", "shell_lamp", "shell_cluster"]

var ant: Ant
var progression: Progression   # decides which recipes are unlocked
var outposts: Outposts         # counts the outposts you own (at most Outposts.MAX)
var items := {}              # item type -> how many you own
var slots: Array = []        # hotbar: the item type in each slot, or ""
var held_slot := -1          # the hotbar slot you are holding, or -1
var is_open := false
# Making something takes a moment: the cost is paid at once, then a thin bar fills (on its row in the
# menu, or under the crosshair if you close the menu) and the item is yours when it is full.
const CRAFT_TIME := 1.2        # seconds for most things; a recipe's "time" overrides it
var making := ""               # what is being made right now, or ""
var make_t := 0.0
var make_dur := 1.0
var craft_bar: ProgressBar     # the one under the crosshair

var menu: Control
var rows := {}               # recipe type -> {"cost": Label, "button": Button}
var slot_panels: Array = []
var slot_labels: Array = []      # the slot number, top left
var slot_counts: Array = []      # how many you have, bottom right
var slot_pics: Array = []        # the item's picture
var icons := ItemIcons.new()     # pictures of the items, from their 3D models (item_icons.gd)
var menu_pics := {}              # recipe type -> its picture in the craft menu

func _ready() -> void:
	for i in SLOT_COUNT:
		slots.append("")
	add_child(icons)
	icons.changed.connect(func():
		refresh_hotbar()
		refresh_menu_pics())
	build_menu()
	build_hotbar()
	refresh_hotbar()

func _process(delta: float) -> void:
	follow_arc()
	if making != "":
		make_t += delta
		if make_t >= make_dur:
			var done := making
			making = ""
			finish_craft(done)
	update_bars()
	if is_open:
		refresh_menu()

# ---------- Items ----------

func is_unlocked(type: String) -> bool:
	return progression == null or progression.unlocked(type)

func soldier_can(type: String) -> bool:
	return ant == null or ant.role != 1 or SOLDIER_RECIPES.has(type)

func can_craft(type: String) -> bool:
	if not is_unlocked(type):
		return false
	if not soldier_can(type):
		return false
	if type == "shell_armor" and ant.armor >= Ant.ARMOR_MAX:
		return false
	if type == "outpost" and outposts != null and outposts.owned() >= Outposts.MAX:
		return false   # you already have as many as you can
	if (type == "umbrella" or type == "leaf_boat") and int(items.get(type, 0)) > 0:
		return false   # only one at a time
	if making != "":
		return false   # one thing at a time
	if wheel_full_for(type):
		return false   # all 9 slots hold other things: nowhere to put a new kind
	var cost: Dictionary = RECIPES[type]["cost"]
	for k in cost:
		if ant.inventory[k] < cost[k]:
			return false
	return true

## True when making this would need a new slot and all of them are taken. More of something you
## already have just adds to its slot; worn shell plates never take one.
func wheel_full_for(type: String) -> bool:
	if type == "shell_armor" or slots.has(type):
		return false
	return not slots.has("")

func craft(type: String) -> void:
	if not can_craft(type):
		return
	var cost: Dictionary = RECIPES[type]["cost"]
	for k in cost:
		ant.inventory[k] -= cost[k]
	making = type
	make_t = 0.0
	make_dur = float(RECIPES[type].get("time", CRAFT_TIME))
	refresh_menu()

func finish_craft(type: String) -> void:
	if type == "shell_armor":
		ant.add_armor()   # worn straight away, never goes in the hotbar
	else:
		add_item(type)
	crafted.emit(type)
	refresh_menu()

# Takes every one of an item away (a worn-out umbrella).
func remove_item(type: String) -> void:
	items.erase(type)
	var i := slots.find(type)
	if i >= 0:
		slots[i] = ""
		if held_slot == i:
			held_slot = -1
		fill_free_slots()
	refresh_hotbar()

# The thin bars that fill while something is being made: on its row in the menu, and under the crosshair.
func update_bars() -> void:
	var k := clampf(make_t / maxf(make_dur, 0.01), 0.0, 1.0)
	for type in rows:
		var bar: ProgressBar = rows[type]["bar"]
		bar.visible = making == type
		if bar.visible:
			bar.value = k
	if craft_bar != null:
		craft_bar.visible = making != "" and not is_open
		craft_bar.value = k

# Anything you own that has no slot (an older save could have more kinds than slots) moves into a free one.
func fill_free_slots() -> void:
	for t in items:
		if int(items[t]) > 0 and not slots.has(t) and t != "shell_armor":
			var free := slots.find("")
			if free < 0:
				return
			slots[free] = t

func add_item(type: String, n: int = 1) -> void:
	items[type] = int(items.get(type, 0)) + n
	if not slots.has(type):
		var free := slots.find("")
		if free >= 0:
			slots[free] = type
	refresh_hotbar()

# The item type you are holding, or "" when your hands are empty.
func held_type() -> String:
	if held_slot < 0:
		return ""
	return slots[held_slot]

func consume_held() -> void:
	var t := held_type()
	if t == "":
		return
	items[t] = int(items[t]) - 1
	if items[t] <= 0:
		items.erase(t)
		slots[held_slot] = ""
		held_slot = -1
		fill_free_slots()
	refresh_hotbar()

# A number key: turn the wheel to that slot, or, if you are already holding it, to empty hands.
func select_slot(i: int) -> void:
	if i < 0 or i >= SLOT_COUNT or slots[i] == "":
		return
	if arc == null:
		return
	arc.go_to_slot(-1 if held_slot == i else i)
	held_slot = -1

func deselect() -> void:
	if arc != null:
		arc.go_to_slot(-1)
	held_slot = -1

func toggle_menu() -> void:
	is_open = not is_open
	menu.visible = is_open
	if arc != null:
		arc.visible = not is_open   # the sheet sits where the wheel is
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_open else Input.MOUSE_MODE_CAPTURED
	if is_open:
		fit_menu()
		refresh_menu()

# ---------- Craft menu ----------
# A sheet of aged leaf paper tied to a rope (parchment_art.gd draws the paper, rope and leaf frames).

const Art := preload("res://ui/parchment_art.gd")   # paper, rope and leaf art
const SHEET := Vector2(600, 660)
const CAVEAT := "res://ui/fonts/Caveat.ttf"
const LORA := "res://ui/fonts/Lora.ttf"
const LORA_ITALIC := "res://ui/fonts/Lora-Italic.ttf"

const RIM := 22   # room on the left for the rope
var pouch_label: Label
var sheet: PanelContainer
var rope_back: TextureRect
var ties: Array[TextureRect] = []
var sheet_height := 0

# Size the sheet to the screen, keeping clear of the hotbar along the bottom.
func fit_menu() -> void:
	var view := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 820)
	var h := int(clampf(view.y - 130.0, 380.0, SHEET.y))
	if h != sheet_height:
		sheet_height = h
		var paper := StyleBoxTexture.new()
		paper.texture = Art.paper(int(SHEET.x), h)
		paper.content_margin_left = 40
		paper.content_margin_right = 34
		paper.content_margin_top = 26
		paper.content_margin_bottom = 30
		sheet.add_theme_stylebox_override("panel", paper)
		sheet.custom_minimum_size = Vector2(SHEET.x, h)
		sheet.size = Vector2(SHEET.x, h)
		rope_back.size = Vector2(24, h - 20)
		rope_back.position.y = 10
		for i in ties.size():
			ties[i].position = Vector2(-4, 40 + (h - 120) * i / 3.0)
	menu.size = Vector2(SHEET.x + RIM, h)
	menu.position = Vector2((view.x - menu.size.x) * 0.5, maxf(16.0, (view.y - 100.0 - h) * 0.5))

func build_menu() -> void:
	# The sheet with a rope running down its left side, lashed to it in four places.
	var holder := Control.new()
	holder.visible = false
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu = holder
	rope_back = TextureRect.new()
	rope_back.texture = Art.rope(24, 256)
	rope_back.stretch_mode = TextureRect.STRETCH_TILE
	rope_back.position = Vector2(6, 0)
	holder.add_child(rope_back)

	sheet = PanelContainer.new()
	sheet.position = Vector2(RIM, 0)
	holder.add_child(sheet)

	for i in 4:
		var tie := TextureRect.new()
		tie.texture = Art.tie(64, 26, i)
		tie.size = Vector2(64, 26)
		holder.add_child(tie)
		ties.append(tie)
	fit_menu()

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	sheet.add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	var title := ink_label("Things to make", CAVEAT, 700, 52, Art.INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := ink_label("C to close", CAVEAT, 500, 22, Art.INK_SOFT)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(close)
	pouch_label = ink_label("", LORA_ITALIC, 400, 14, Art.INK_SOFT)
	pouch_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(pouch_label)

	# The list scrolls, so it never grows taller than the sheet however many recipes there are.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	style_scrollbar(scroll.get_v_scroll_bar())
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0)
	scroll.add_child(list)

	var i := 0
	for type in ORDER:
		var info: Dictionary = RECIPES[type]
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_top", 8)
		pad.add_theme_constant_override("margin_bottom", 8)
		pad.add_theme_constant_override("margin_right", 10)
		list.add_child(pad)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		pad.add_child(row)

		var frame := TextureRect.new()   # the leaf the picture sits on
		frame.texture = Art.leaf(96, i)
		frame.custom_minimum_size = Vector2(78, 78)
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(frame)
		var pic := TextureRect.new()
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.offset_left = 8
		pic.offset_top = 8
		pic.offset_right = -8
		pic.offset_bottom = -8
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame.add_child(pic)
		menu_pics[type] = pic

		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_constant_override("separation", 0)
		row.add_child(text)
		text.add_child(ink_label(info["label"], CAVEAT, 700, 30, Art.INK))
		var desc := ink_label(info["desc"], LORA, 400, 13, Art.INK_SOFT)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(desc)
		var cost_label := RichTextLabel.new()
		cost_label.bbcode_enabled = true
		cost_label.fit_content = true
		cost_label.scroll_active = false
		cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_label.add_theme_font_override("normal_font", Art.font(LORA_ITALIC, 500))
		cost_label.add_theme_font_size_override("normal_font_size", 14)
		cost_label.add_theme_color_override("default_color", Art.INK_SOFT)
		text.add_child(cost_label)

		var side := VBoxContainer.new()
		side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		side.add_theme_constant_override("separation", 6)
		row.add_child(side)
		var button := Button.new()
		button.custom_minimum_size = Vector2(108, 46)
		style_button(button)
		button.pressed.connect(craft.bind(type))
		side.add_child(button)
		var bar := thin_bar(108, Art.INK)
		bar.visible = false
		side.add_child(bar)
		rows[type] = {"cost": cost_label, "button": button, "bar": bar}

		if i < ORDER.size() - 1:
			var rule := TextureRect.new()
			rule.texture = Art.rule(520, i + 1)
			rule.stretch_mode = TextureRect.STRETCH_TILE
			rule.custom_minimum_size = Vector2(0, 6)
			list.add_child(rule)
		i += 1
	add_child(menu)
	refresh_menu_pics()
	# The bar under the crosshair, for when you close the menu while something is being made.
	var hud := Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	craft_bar = thin_bar(110, Color(0.62, 0.86, 0.45))
	craft_bar.set_anchors_preset(Control.PRESET_CENTER)
	craft_bar.offset_left = -55.0
	craft_bar.offset_right = 55.0
	craft_bar.offset_top = 134.0
	craft_bar.offset_bottom = 138.0
	var dark := StyleBoxFlat.new()
	dark.bg_color = Color(0, 0, 0, 0.35)   # the same dark track as the eating bar
	dark.set_corner_radius_all(2)
	craft_bar.add_theme_stylebox_override("background", dark)
	craft_bar.visible = false
	hud.add_child(craft_bar)

# A thin filling line with no text, like the one that shows while you eat sugar.
func thin_bar(width: float, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(2)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(color.r, color.g, color.b, 0.22)
	back.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	bar.custom_minimum_size = Vector2(width, 4)
	return bar

func ink_label(text: String, path: String, weight: int, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Art.font(path, weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

# A leaf-shaped tab: two round corners, two sharp ones, thick ink outline.
func tab_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(4)
	s.corner_radius_top_left = 22
	s.corner_radius_bottom_right = 22
	s.corner_radius_top_right = 4
	s.corner_radius_bottom_left = 4
	s.content_margin_left = 12
	s.content_margin_right = 12
	return s

func style_button(b: Button) -> void:
	var leaf := Color(0.31, 0.42, 0.14)
	b.add_theme_stylebox_override("normal", tab_style(leaf, Art.INK))
	b.add_theme_stylebox_override("hover", tab_style(leaf.lightened(0.15), Art.INK))
	b.add_theme_stylebox_override("pressed", tab_style(leaf.darkened(0.25), Art.INK))
	b.add_theme_stylebox_override("disabled", tab_style(Color(0, 0, 0, 0), Color(Art.INK_SOFT, 0.6)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", Art.font(CAVEAT, 700))
	b.add_theme_font_size_override("font_size", 25)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, Color(0.96, 0.92, 0.80))
	b.add_theme_color_override("font_disabled_color", Color(Art.INK_SOFT, 0.8))

func style_scrollbar(bar: VScrollBar) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(Art.INK_SOFT, 0.12)
	track.set_corner_radius_all(4)
	track.content_margin_left = 5
	track.content_margin_right = 5
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(Art.OLIVE, 0.8)
	grab.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab)
	bar.add_theme_stylebox_override("grabber_pressed", grab)

func refresh_menu_pics() -> void:
	for type in menu_pics:
		(menu_pics[type] as TextureRect).texture = icons.icon(type)

func refresh_menu() -> void:
	var have: Array[String] = []
	for k in ant.inventory:
		if int(ant.inventory[k]) > 0 and Pickup.KINDS.has(k):
			have.append("%d %s" % [ant.inventory[k], str(Pickup.KINDS[k]["label"]).to_lower()])
	pouch_label.text = "In the pouch: " + (", ".join(have) if not have.is_empty() else "nothing yet")
	for type in ORDER:
		var cost: Dictionary = RECIPES[type]["cost"]
		var ok := can_craft(type)
		var parts: Array[String] = []
		for k in cost:
			var got := int(ant.inventory[k])
			var need := int(cost[k])
			var kind_name := str(Pickup.KINDS[k]["label"]).to_lower()
			if got >= need:
				parts.append("[color=#%s]%d %s[/color]" % [Art.INK_OK.to_html(false), need, kind_name])
			else:
				parts.append("[color=#%s]%d %s (have %d)[/color]" % [Art.INK_BAD.to_html(false), need, kind_name, got])
		var text := " + ".join(parts)
		var button: Button = rows[type]["button"]
		button.text = "make it" if ok else "not yet"
		if making == type:
			button.text = "making…"
		elif (type == "umbrella" or type == "leaf_boat") and int(items.get(type, 0)) > 0:
			text = "[color=#%s]You have one. Make another when it wears out.[/color]" % Art.INK_SOFT.to_html(false)
			button.text = "have one"
		if not is_unlocked(type):
			text = "[color=#%s]%s[/color]" % [Art.INK_BAD.to_html(false), progression.locked_text(type)]
			button.text = "locked"
			ok = false
		elif not soldier_can(type):
			text = "[color=#%s]Workers make this. A soldier makes a queen, a campfire and a leaf umbrella.[/color]" % Art.INK_SOFT.to_html(false)
			button.text = "workers"
			ok = false
		elif making != type and wheel_full_for(type):
			text = "[color=#%s]All 9 slots are full. Use up or place something to free one.[/color]" % Art.INK_BAD.to_html(false)
			button.text = "slots full"
			ok = false
		var cost_label: RichTextLabel = rows[type]["cost"]
		if cost_label.text != text:
			cost_label.text = text
		button.disabled = not ok

# ---------- Hotbar ----------
# A ring that opens round the middle of the screen while you hold Alt (hotbar_arc.gd).

var arc: Control

func build_hotbar() -> void:
	arc = preload("res://ui/hotbar_arc.gd").new()
	arc.crafting = self
	var over_hud := CanvasLayer.new()
	over_hud.layer = 7   # over the compass and the HUD, so they do not cover the wheel or its tab bar
	add_child(over_hud)
	over_hud.add_child(arc)

func refresh_hotbar() -> void:
	if arc != null:
		arc.queue_redraw()

# Shift + mouse wheel: one slot along.
func spin(dir: int) -> void:
	if arc != null:
		arc.spin(dir)

# Holding follows the ring: whatever it is set to is in your hands.
func follow_arc() -> void:
	if arc == null:
		return
	if not arc.settled():
		held_slot = -1   # hands are empty while it turns
		return
	var s: int = arc.slot_of(arc.target)
	var now := s if s >= 0 and slots[s] != "" else -1
	if now != held_slot and now >= 0:
		took_up.emit(slots[now])
	held_slot = now

func box_style(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(6)
	return s
