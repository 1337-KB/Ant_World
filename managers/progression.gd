class_name Progression
extends CanvasLayer

# The colony's long-term goal. Your colony climbs tiers. Each tier has a few objectives; finishing them
# all unlocks the next tier and new recipes. Press Tab to see the goals.
# Part 2 will add biome relics and stronghold queens as the late objectives.

signal tier_changed(tier: int)

const FINAL_TIER := 4          # tier 4 is the last one. Finishing it wins the campaign.
const TIER_NAMES := {1: "Founding", 2: "Settlement", 3: "Stronghold", 4: "Dominion"}

# Which tier a recipe is unlocked at. Anything not listed is open from the start.
const RECIPE_TIERS := {
	"resin_trap": 2, "pit_trap": 2, "crystal_lamp": 2,
	"acid_trap": 3, "collapse_trap": 3,
}

# Each objective: id, text, goal. How far along you are is worked out in value().
const OBJECTIVES := {
	1: [
		{"id": "queen", "text": "Place your queen", "goal": 1},
		{"id": "box", "text": "Build a wooden box", "goal": 1},
		{"id": "sugar", "text": "Store sugar in your boxes", "goal": 40},
	],
	2: [
		{"id": "fiber", "text": "Store leaf fiber", "goal": 60},
		{"id": "water", "text": "Store water in a barrel", "goal": 100},
		{"id": "crystal", "text": "Store cave crystals (dig down to the caves)", "goal": 5},
	],
	3: [
		{"id": "resin", "text": "Store resin", "goal": 40},
		{"id": "traps", "text": "Place traps (any kind) around your colony", "goal": 2},
		{"id": "colony", "text": "Destroy a termite colony", "goal": 1},
	],
	4: [
		{"id": "relics", "text": "Store biome relics (golden beams in the far biomes). They break the Great Mound's ward", "goal": 3},
		{"id": "great", "text": "Destroy the Great Mound and its queen", "goal": 1},
	],
}

var m: Main
var tier := 1                 # the tier you are working on. FINAL_TIER + 1 once the campaign is won.
var done := {}                # objective id -> true, once reached (it stays done even if you spend the resources)
var colonies_destroyed := 0
# Mounds conquered: every MOUND_MILESTONE termite colonies you destroy (the Great Mound counts too) your ant grows
# tougher by MOUND_HEALTH maximum health, for good (Ant.health_bonus). The count is saved, and the bonus follows from it.
const MOUND_MILESTONE := 10
const MOUND_HEALTH := 20.0
var great_destroyed := false   # true once the Great Mound's queen is dead
const FARM_YIELD_GOAL := 3
const FARM_WATER_GOAL := 3
var farm_harvests := 0
var fungus_harvests := 0
var hint_timer := 0.0
var tracking := false         # the termite tracker (U) is on
var track_search := 0.0       # time until the nearest colony is looked up again
var track_target := {}        # {"pos": Vector2, "dist": float} of the nearest living colony
var relic_target := {}        # {"pos": Vector2, "dist": float} of the nearest relic, looked up while tier 4 needs relics
var relic_search := 0.0
var relic_hint := ""
var check_timer := 0.0
# The goals sheet (Tab): leaf paper on a rope, like the craft menu (ui/parchment_art.gd).
const Art := preload("res://ui/parchment_art.gd")
const SHEET_W := 430
const GROWTH_W := 400
var sheet_parts: Dictionary
var panel: Control            # the whole sheet with its rope
var col: VBoxContainer
var title_label: Label
var sub_label: Label
var obj_list: VBoxContainer
var obj_rows: Array = []      # per objective: {"box": TextureRect, "text": Label, "bar": ProgressBar, "count": Label}
var notes_label: Label
# Your ant's four upgrade paths, each with its level, what it gives now and the task that raises it next (upgrades.gd).
var growth_parts: Dictionary   # its own sheet of paper, hanging beside the colony goals
var growth_panel: Control
var growth_col: VBoxContainer
var growth_title: Label
var path_rows := {}   # path -> {"head", "value", "task", "bar", "count", "line"}
var growth_note: Label
var built_tier := -1
var open := false

func setup(main: Main) -> void:
	m = main
	layer = 5
	sheet_parts = Art.sheet_parts(SHEET_W)
	panel = sheet_parts["holder"]
	panel.visible = false
	var sheet: PanelContainer = sheet_parts["sheet"]
	col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(col)
	title_label = Art.ink_label("", Art.CAVEAT, 700, 40, Art.INK)
	col.add_child(title_label)
	sub_label = Art.ink_label("", Art.CAVEAT, 500, 21, Art.INK_SOFT)
	col.add_child(sub_label)
	col.add_child(Art.rule_rect(41))
	obj_list = VBoxContainer.new()
	obj_list.add_theme_constant_override("separation", 10)
	obj_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(obj_list)
	col.add_child(pad)
	col.add_child(Art.rule_rect(42))
	notes_label = Art.ink_label("", Art.LORA_ITALIC, 400, 14, Art.INK_SOFT)
	notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes_label.custom_minimum_size = Vector2(SHEET_W - 76, 0)
	col.add_child(notes_label)
	growth_parts = Art.sheet_parts(GROWTH_W)
	growth_panel = growth_parts["holder"]
	growth_panel.visible = false
	growth_col = VBoxContainer.new()
	growth_col.add_theme_constant_override("separation", 3)
	growth_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(growth_parts["sheet"] as PanelContainer).add_child(growth_col)
	growth_title = Art.ink_label("Your ant", Art.CAVEAT, 700, 36, Art.INK)
	growth_col.add_child(growth_title)
	growth_col.add_child(Art.ink_label("Serve the colony to grow stronger.", Art.CAVEAT, 500, 20, Art.INK_SOFT))
	growth_col.add_child(Art.rule_rect(42))
	for path in Upgrades.ORDER:
		if path != Upgrades.ORDER[0]:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 4)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			growth_col.add_child(gap)
		# One line: the path and its level, then what it gives now. Under it the next task, then its bar.
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		growth_col.add_child(top)
		var head := Art.ink_label("", Art.CAVEAT, 600, 24, Art.INK)
		top.add_child(head)
		var value := Art.ink_label("", Art.LORA_ITALIC, 400, 12, Art.INK_SOFT)
		value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(value)
		var task_l := Art.ink_label("", Art.LORA, 400, 14, Art.INK)
		task_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		task_l.custom_minimum_size = Vector2(GROWTH_W - 76, 0)
		growth_col.add_child(task_l)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		growth_col.add_child(line)
		var bar := Art.progress_bar()
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(bar)
		var count := Art.ink_label("", Art.LORA_ITALIC, 500, 13, Art.INK_SOFT)
		line.add_child(count)
		path_rows[path] = {"head": head, "value": value, "task": task_l, "bar": bar, "count": count, "line": line}
	growth_note = Art.ink_label("", Art.LORA_ITALIC, 400, 13, Art.INK_SOFT)
	growth_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	growth_note.custom_minimum_size = Vector2(GROWTH_W - 76, 0)
	growth_col.add_child(growth_note)
	add_child(growth_panel)
	add_child(panel)
	Art.fit_sheet(sheet_parts, 300)

# One row per objective of the tier you are on.
func build_rows() -> void:
	built_tier = tier
	for c in obj_list.get_children():
		c.queue_free()
	obj_rows.clear()
	if tier > FINAL_TIER:
		return
	var i := 0
	for obj in OBJECTIVES[tier]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		obj_list.add_child(row)
		var box := TextureRect.new()
		box.custom_minimum_size = Vector2(30, 30)
		box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(box)
		var text_col := VBoxContainer.new()
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_col.add_theme_constant_override("separation", 3)
		text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(text_col)
		var text := Art.ink_label(obj["text"], Art.LORA, 400, 15, Art.INK)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(SHEET_W - 116, 0)
		text_col.add_child(text)
		var bar: ProgressBar = null
		var count: Label = null
		if int(obj["goal"]) > 1:
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 10)
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			text_col.add_child(line)
			bar = Art.progress_bar()
			bar.max_value = int(obj["goal"])
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(bar)
			count = Art.ink_label("", Art.LORA_ITALIC, 500, 13, Art.INK_SOFT)
			line.add_child(count)
		obj_rows.append({"box": box, "text": text, "bar": bar, "count": count, "seed": i})
		i += 1

func fit_panel() -> void:
	var h := int(col.get_combined_minimum_size().y) + 52
	Art.fit_sheet(sheet_parts, h)
	var view := panel.get_viewport_rect().size
	panel.position = Vector2(view.x - panel.size.x - 16.0, 150.0)
	Art.fit_sheet(growth_parts, int(growth_col.get_combined_minimum_size().y) + 52)
	growth_panel.position = Vector2(panel.position.x - growth_panel.size.x - 12.0, 150.0)

func toggle() -> void:
	open = not open
	panel.visible = open
	growth_panel.visible = open
	if open:
		refresh()

# ---------- Progress ----------

# How far along an objective is.
func value(id: String) -> int:
	match id:
		"queen":
			return 1 if is_instance_valid(m.queen) else 0
		"box":
			return Registry.of("containers").size()
		"sugar", "fiber", "water", "crystal", "resin":
			return m.building.stored(id if id != "crystal" else "crystal")
		"traps":
			var n := 0
			for p in Registry.of("placeables"):
				if is_instance_valid(p) and (p.type == "trap" or Placeable.DEFENSE.has(p.type)):
					n += 1
			return n
		"colony":
			return mini(colonies_destroyed, 1)
		"relics":
			return m.building.stored("relic")
		"great":
			return 1 if great_destroyed else 0
	return 0

func is_done(obj: Dictionary) -> bool:
	return done.has(obj["id"])

func unlocked(recipe: String) -> bool:
	return tier >= int(RECIPE_TIERS.get(recipe, 1))

func locked_text(recipe: String) -> String:
	var t := int(RECIPE_TIERS.get(recipe, 1))
	return "Locked. Reach tier %d (%s)." % [t, TIER_NAMES[t]]

func farm_yield(amount: int) -> int:
	return roundi(float(amount) * 1.25) if farm_harvests >= FARM_YIELD_GOAL else amount

func farm_water_rate() -> float:
	return 0.75 if fungus_harvests >= FARM_WATER_GOAL else 1.0

func farm_harvested(crop: String) -> String:
	var rewards: Array[String] = []
	if farm_harvests < FARM_YIELD_GOAL:
		farm_harvests += 1
		if farm_harvests == FARM_YIELD_GOAL:
			rewards.append("Farming reward: 25% larger harvests")
	if crop == "fungus" and fungus_harvests < FARM_WATER_GOAL:
		fungus_harvests += 1
		if fungus_harvests == FARM_WATER_GOAL:
			rewards.append("Fungus reward: beds use 25% less water")
	return ". ".join(rewards)

func farm_progress_text() -> String:
	var harvest := "unlocked" if farm_harvests >= FARM_YIELD_GOAL else "%d/%d harvests" % [farm_harvests, FARM_YIELD_GOAL]
	var fungus := "unlocked" if fungus_harvests >= FARM_WATER_GOAL else "%d/%d fungus harvests" % [fungus_harvests, FARM_WATER_GOAL]
	return "Optional farming: +25%% harvest yield (%s); 25%% less bed water use (%s). Grow fungus underground." % [harvest, fungus]

func colony_destroyed(colony: Dictionary) -> void:
	colonies_destroyed += 1
	var left := MOUND_MILESTONE - colonies_destroyed % MOUND_MILESTONE
	if colonies_destroyed % MOUND_MILESTONE == 0:
		apply_mound_bonus(true)
		m.show_message("%d mounds conquered! Your ant grows tougher: +%d maximum health (now %d)." \
				% [colonies_destroyed, int(MOUND_HEALTH), roundi(m.ant.max_health)])
	else:
		m.show_message("Mounds conquered: %d. %d more for +%d maximum health." % [colonies_destroyed, left, int(MOUND_HEALTH)])
	print("[progress] colony destroyed on day %d (great mound: %s)" % [m.atmos.day_count, str(colony.get("great", false))])
	if colony.get("great", false):
		great_destroyed = true

# The maximum health the conquered mounds have earned, given to the ant. healed: the new health is added to what
# you have now (a milestone reached in play), rather than only raising the cap (a game loaded).
func mound_bonus() -> float:
	return MOUND_HEALTH * float(colonies_destroyed / MOUND_MILESTONE)

func apply_mound_bonus(healed: bool) -> void:
	var a: Ant = m.ant
	var before := a.max_health
	a.health_bonus = mound_bonus()
	a.max_health = a.stat("health")
	if healed:
		a.health = minf(a.max_health, a.health + (a.max_health - before))

func conquest_text() -> String:
	var n := colonies_destroyed
	var line := "Mounds conquered: %d." % n
	if mound_bonus() > 0.0:
		line += " Health earned from them: +%d." % int(mound_bonus())
	return line + " Next +%d maximum health at %d." % [int(MOUND_HEALTH), (n / MOUND_MILESTONE + 1) * MOUND_MILESTONE]

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	check_timer -= delta
	if check_timer > 0.0:
		return
	check_timer = 0.5
	if tier == FINAL_TIER and not done.has("relics"):
		relic_search -= 0.5
		if relic_search <= 0.0:
			relic_search = 3.0
			relic_target = m.content.nearest_relic(Vector2(m.ant.global_position.x, m.ant.global_position.z))
	if tracking:
		track_search -= 0.5
		if track_search <= 0.0:
			track_search = 3.0
			track_target = nearest_colony()
	TermiteQueen.ward_up = not done.has("relics")   # the Great Mound queen is shielded until the relics are gathered
	if tier > FINAL_TIER:
		return
	var all_done := true
	for obj in OBJECTIVES[tier]:
		if is_done(obj):
			continue
		if value(obj["id"]) >= int(obj["goal"]):
			done[obj["id"]] = true
			announce("Goal reached: %s" % obj["text"])
		else:
			all_done = false
	if all_done:
		advance()
	hint_timer -= 0.5
	if open:
		refresh()

func advance() -> void:
	tier += 1
	print("[progress] tier %d reached on day %d. Done: %s. Colonies destroyed: %d, great mound: %s" % [tier, m.atmos.day_count, str(done.keys()), colonies_destroyed, str(great_destroyed)])
	if tier > FINAL_TIER:
		announce("Your colony rules the land. You have won! You can keep playing.")
	else:
		var opened: Array[String] = []
		for r in RECIPE_TIERS:
			if int(RECIPE_TIERS[r]) == tier:
				opened.append(Crafting.RECIPES[r]["label"])
		var extra := ("  New recipes: " + ", ".join(opened)) if not opened.is_empty() else ""
		announce("Tier %d reached: %s!%s" % [tier, TIER_NAMES[tier], extra])
	tier_changed.emit(tier)
	if open:
		refresh()

func announce(text: String) -> void:
	m.show_message(text)
	m.ui.message_time = 6.0

# ---------- Termite tracker ----------

func toggle_tracker() -> bool:
	tracking = not tracking
	track_search = 0.0
	return tracking

# The nearest termite colony that is still alive, within about 2,200 units. The Great Mound is left out. It has its own hint.
func nearest_colony() -> Dictionary:
	var me := Vector2(m.ant.global_position.x, m.ant.global_position.z)
	var home := Vector2i(floori(me.x / Main.MOUND_CELL), floori(me.y / Main.MOUND_CELL))
	var best := {}
	var best_d := 1.0e9
	for dx in range(-7, 8):
		for dz in range(-7, 8):
			var cell := home + Vector2i(dx, dz)
			if cell == Main.GREAT_CELL:
				continue
			var site: Dictionary = m.terrain.mound_site(cell)
			if site.is_empty():
				continue
			var cached: Dictionary = m.terrain.mound_cells.get(cell, {})
			if not cached.is_empty() and cached.get("dead", false):
				continue
			var p := Vector2(float(site["x"]), float(site["z"]))
			var d := me.distance_to(p)
			if d < best_d:
				best_d = d
				best = {"pos": p, "dist": d, "cell": cell}
	return best

# The queen of the colony you are at, as a world position, or null when you are not at one.
func queen_position() -> Variant:
	var me3: Vector3 = m.ant.global_position
	var cells: Array = [Main.GREAT_CELL]
	if not track_target.is_empty():
		cells.append(track_target["cell"])
	for cell in cells:
		var mm: Dictionary = m.terrain.mound_cells.get(cell, {})
		if mm.is_empty() or mm.get("dead", false):
			continue
		var center: Vector3 = mm["center"]
		if Vector2(me3.x - center.x, me3.z - center.z).length() > float(mm["R"]) + 70.0:
			continue
		return mm["queen_pos"]
	return null

# Once you are at a colony, the tracker points to its queen: how far across and how far up or down.
func queen_line() -> String:
	var qp = queen_position()
	if qp == null:
		return ""
	var d: Vector3 = (qp as Vector3) - m.ant.global_position
	var across := Vector2(d.x, d.z)
	return "THE QUEEN is %d units %s of you and %d units %s you." % [int(across.length()), compass(across), int(absf(d.y)), "below" if d.y < 0.0 else "above"]

# What the compass at the top of the screen should mark.
func compass_targets() -> Array:
	var out: Array = []
	if tracking:
		var qp = queen_position()
		if qp != null:
			out.append({"pos": Vector2((qp as Vector3).x, (qp as Vector3).z), "label": "Queen", "color": Color(1.0, 0.9, 0.3)})
		elif not track_target.is_empty():
			out.append({"pos": track_target["pos"], "label": "Colony", "color": Color(1.0, 0.4, 0.3)})
	if tier == FINAL_TIER:
		var site: Dictionary = m.terrain.mound_site(Main.GREAT_CELL)
		if not site.is_empty() and not great_destroyed:
			out.append({"pos": Vector2(float(site["x"]), float(site["z"])), "label": "Great Mound", "color": Color(0.75, 0.5, 1.0)})
		if not done.has("relics") and not relic_target.is_empty():
			out.append({"pos": relic_target["pos"], "label": "Relic", "color": Color(1.0, 0.8, 0.3)})
	return out

func tracker_line() -> String:
	if not tracking:
		return ""
	var q := queen_line()
	if q != "":
		return q
	if track_target.is_empty():
		return "Termite tracker: no colony within about 2,200 units. Explore further."
	var me := Vector2(m.ant.global_position.x, m.ant.global_position.z)
	var dv: Vector2 = (track_target["pos"] as Vector2) - me
	return "Termite tracker: nearest colony about %d units %s   [U] off" % [int(dv.length()), compass(dv)]

# ---------- Hints ----------

func compass(v: Vector2) -> String:
	var names := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
	var idx := int(round(fposmod(v.angle(), TAU) / (TAU / 8.0))) % 8
	return names[idx]

func great_mound_hint() -> String:
	var site: Dictionary = m.terrain.mound_site(Main.GREAT_CELL)
	if site.is_empty():
		return ""
	var target := Vector2(float(site["x"]), float(site["z"]))
	var me := Vector2(m.ant.global_position.x, m.ant.global_position.z)
	var d := (target - me)
	return "The Great Mound lies about %d units %s of you." % [int(d.length()), compass(d)]

func relic_hint_text() -> String:
	if done.has("relics"):
		return "You have enough relics. The queen's ward is broken."
	if relic_target.is_empty():
		return "No relic within about 800 units. Explore the far biomes."
	var me := Vector2(m.ant.global_position.x, m.ant.global_position.z)
	var dv: Vector2 = (relic_target["pos"] as Vector2) - me
	return "Nearest relic: about %d units %s." % [int(dv.length()), compass(dv)]

# ---------- Display ----------

func hud_line() -> String:
	if tier > FINAL_TIER:
		return "Campaign won   Mounds conquered: %d   [Tab] goals" % colonies_destroyed
	var objs: Array = OBJECTIVES[tier]
	var n := 0
	for obj in objs:
		if is_done(obj):
			n += 1
	var mounds := "   Mounds conquered: %d" % colonies_destroyed if colonies_destroyed > 0 else ""
	return "Tier %d: %s  (%d/%d)%s   [Tab] goals" % [tier, TIER_NAMES[tier], n, objs.size(), mounds]

func refresh() -> void:
	if built_tier != tier:
		build_rows()
	if tier > FINAL_TIER:
		title_label.text = "Campaign won"
		sub_label.text = "Colony goals          Tab to close"
		notes_label.text = "Your colony rules the land. You can keep playing.\n\n" + conquest_text() + "\n\n" + m.ant_colonies.progress_text() + "\n\n" + farm_progress_text()
		refresh_carry()
		fit_panel.call_deferred()
		return
	title_label.text = "Tier %d: %s" % [tier, TIER_NAMES[tier]]
	sub_label.text = "Colony goals, tier %d of %d          Tab to close" % [tier, FINAL_TIER]
	var objs: Array = OBJECTIVES[tier]
	for i in objs.size():
		var obj: Dictionary = objs[i]
		var r: Dictionary = obj_rows[i]
		var ok := is_done(obj)
		var have := mini(value(obj["id"]), int(obj["goal"])) if not ok else int(obj["goal"])
		(r["box"] as TextureRect).texture = Art.checkbox(ok, int(r["seed"]) + tier * 5)
		(r["text"] as Label).add_theme_color_override("font_color", Art.INK_OK if ok else Art.INK)
		if r["bar"] != null:
			(r["bar"] as ProgressBar).value = have
			(r["count"] as Label).text = "%d / %d" % [have, int(obj["goal"])]
	var notes: Array[String] = []
	var next_unlocks: Array[String] = []
	for rec in RECIPE_TIERS:
		if int(RECIPE_TIERS[rec]) == tier + 1:
			next_unlocks.append(Crafting.RECIPES[rec]["label"])
	if tier == 3 and not done.has("colony"):
		notes.append("Press U to switch on the termite tracker. It points to the nearest living colony.")
	if tier == FINAL_TIER:
		notes.append(great_mound_hint())
		notes.append(relic_hint_text())
	if tier < FINAL_TIER:
		var next := "Next tier: %s." % TIER_NAMES[tier + 1]
		if not next_unlocks.is_empty():
			next += " Unlocks " + ", ".join(next_unlocks) + "."
		notes.append(next)
	else:
		notes.append("Finish this to win the campaign.")
	notes.append(conquest_text())
	notes.append(m.ant_colonies.progress_text())
	notes.append(farm_progress_text())
	var shown: Array[String] = []
	for n in notes:
		if n.strip_edges() != "":
			shown.append(n.strip_edges())
	notes_label.text = "\n\n".join(shown)
	refresh_carry()
	fit_panel.call_deferred()

func refresh_carry() -> void:
	var u: Upgrades = m.upgrades
	if u == null:
		return
	var meals_task := false
	var gift_task := false
	for path in Upgrades.ORDER:
		var r: Dictionary = path_rows[path]
		(r["head"] as Label).text = "%s %d/%d" % [Upgrades.NAMES[path], u.level(path), u.max_level(path)]
		(r["value"] as Label).text = u.value_text(path)
		if u.done_all(path):
			(r["task"] as Label).text = "Complete."
			(r["line"] as Control).visible = false
			continue
		var t: Dictionary = u.task(path)
		var p := u.progress(path)
		(r["task"] as Label).text = "Next: " + String(t["text"])
		(r["line"] as Control).visible = true
		var bar: ProgressBar = r["bar"]
		bar.max_value = int(p[1])
		bar.value = int(p[0])
		(r["count"] as Label).text = "%d / %d" % [int(p[0]), int(p[1])]
		meals_task = meals_task or t.get("stat", "") == "meals"
		gift_task = gift_task or t.has("gift")
	var notes: Array[String] = []
	if meals_task:
		notes.append("Feed the queen: press Q beside her when she is hungry. A meal takes %d sugar." % Upgrades.MEAL_SUGAR)
	if gift_task:
		notes.append("Gifts: carry them to the queen and press Q beside her.")
	growth_note.text = "\n".join(PackedStringArray(notes))
