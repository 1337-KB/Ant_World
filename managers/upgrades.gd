class_name Upgrades
extends Node

# Your ant grows stronger by serving the colony. Four paths, each a list of tasks done in order; every task
# done raises that path one level:
#
#   carry   how much of each resource you carry: 30, up 5 a level, to 80. Feeding, building, hunting, gifts.
#   speed   walking and sprinting speed, and sprint energy. Exploring and bringing the queen rare finds.
#   acid    spray damage, spray range and how much acid you hold. Fighting.
#   health  most health, and how fast the queen heals you. Looking after the colony.
#
# A new ant starts weaker than an ant used to be; a fully grown one is stronger. The values multiply each
# class's own stats (ant.gd ROLES), so a soldier stays tougher than a worker at the same level.
#
# The queen gets hungry every MEAL_EVERY seconds (up to MEALS_MAX meals waiting). Press Q beside her with
# MEAL_SUGAR sugar to give her a meal. While a task asks for resources, Q beside her hands them over.
# Progress shows on the HUD and on the goals sheet (Tab).

const CAP_START := 30
const CAP_STEP := 5
const CAP_MAX := 80
const MEAL_SUGAR := 5         # sugar in one meal for the queen
const MEAL_EVERY := 90.0      # seconds until she is hungry for another meal
const MEALS_MAX := 3          # meals that can be waiting for her
const BUILD_TYPES := ["box", "barrel", "garden_bed", "nest_chamber"]   # what counts as building up the colony
const ACID_KILL_WINDOW := 1500   # ms: a creature that dies this soon after your acid touched it is an acid kill
const RAFT_GOAL := 20.0       # seconds on a leaf raft that count as riding one down a river
const BOSS_COUNT := 5

# Values by level (index 0 is where a new ant starts).
const SPEED_K := [0.85, 0.9, 0.95, 1.0, 1.05, 1.1, 1.15]
const ENERGY := [80.0, 90.0, 100.0, 110.0, 120.0, 130.0, 140.0]
const ACID_DMG := [0.7, 0.8, 0.9, 1.0, 1.1, 1.2, 1.3]
const ACID_RANGE := [0.85, 0.9, 0.95, 1.0, 1.05, 1.1, 1.15]
const ACID_TANK := [70.0, 80.0, 90.0, 100.0, 110.0, 120.0, 130.0]
const HEALTH_K := [0.75, 0.85, 0.95, 1.05, 1.15, 1.25, 1.35]
const REGEN := [0.5, 0.6, 0.7, 0.8, 0.85, 0.9, 1.0]

# In order, per path. "stat" counts something you have done over the whole game; "gift" is resources handed to
# the queen; "also" adds a second count to the same task.
const PATHS := {
	"carry": [
		{"text": "Feed the queen 5 meals", "stat": "meals", "goal": 5},
		{"text": "Build 3 storage boxes, barrels, garden beds or nest chambers", "stat": "builds", "goal": 3},
		{"text": "Kill 15 creatures", "stat": "kills", "goal": 15},
		{"text": "Bring the queen 20 leaf fiber and 10 resin", "gift": {"fiber": 20, "resin": 10}},
		{"text": "Feed the queen 20 meals in all", "stat": "meals", "goal": 20},
		{"text": "Fight off a termite raid", "stat": "raids", "goal": 1},
		{"text": "Kill 50 creatures in all, 5 of them spiders or centipedes", "stat": "kills", "goal": 50, "also": "big_kills", "also_goal": 5},
		{"text": "Bring the queen 5 cave crystals", "gift": {"crystal": 5}},
		{"text": "Beat a boss", "stat": "bosses", "goal": 1},
		{"text": "Destroy a termite colony", "stat": "colonies", "goal": 1},
	],
	"speed": [
		{"text": "Visit 3 different biomes", "stat": "biomes", "goal": 3},
		{"text": "Bring the queen 10 firefly glow", "gift": {"glow": 10}},
		{"text": "Travel 3,000 steps on foot", "stat": "walked", "goal": 3000},
		{"text": "Ride a leaf raft down a river", "stat": "rafted", "goal": 1},
		{"text": "Find a biome relic", "stat": "relics", "goal": 1},
		{"text": "Visit every biome", "stat": "biomes", "goal": 7},
	],
	"acid": [
		{"text": "Kill 10 creatures with acid", "stat": "acid_kills", "goal": 10},
		{"text": "Kill 3 beetles or centipedes", "stat": "beetle_kills", "goal": 3},
		{"text": "Kill 10 red ants", "stat": "red_kills", "goal": 10},
		{"text": "Kill 30 creatures with acid in all", "stat": "acid_kills", "goal": 30},
		{"text": "Beat 2 different bosses", "stat": "boss_kinds", "goal": 2},
		{"text": "Beat all %d bosses" % BOSS_COUNT, "stat": "boss_kinds", "goal": BOSS_COUNT},
	],
	"health": [
		{"text": "Feed the queen 10 meals in all", "stat": "meals", "goal": 10},
		{"text": "Sleep through 3 nights in a nest chamber", "stat": "nights", "goal": 3},
		{"text": "Fight off 2 termite raids", "stat": "raids", "goal": 2},
		{"text": "Survive 7 days", "stat": "days", "goal": 7},
		{"text": "Feed the queen 40 meals in all", "stat": "meals", "goal": 40},
		{"text": "Fight off 5 termite raids", "stat": "raids", "goal": 5},
	],
}
const ORDER := ["carry", "speed", "acid", "health"]
const NAMES := {"carry": "Carrying", "speed": "Speed", "acid": "Acid", "health": "Health"}

var m: Main
var levels := {"carry": 0, "speed": 0, "acid": 0, "health": 0}
var stats := {"meals": 0, "builds": 0, "kills": 0, "big_kills": 0, "bosses": 0, "walked": 0.0, "rafted": 0.0,
	"acid_kills": 0, "beetle_kills": 0, "red_kills": 0, "nights": 0}
var biomes := {}              # biome ids you have stood in
var boss_names := {}          # bosses beaten, by name
var given := {}               # path -> resources handed over for its current gift task
var meals_ready := 1.0        # meals the queen is ready for (the fraction is the next one coming)
var check_t := 0.0
var biome_t := 0.0
var last_pos := Vector3.INF
var credit_pending := false   # an older save: count what was already built once it has loaded
var credit_wait := 5.0
var applied := false          # a new game: the ant gets its starting values on the first frame

func setup(main: Main) -> void:
	m = main

# ---------- Levels and values ----------

func level(path: String) -> int:
	return int(levels[path])

func max_level(path: String) -> int:
	return (PATHS[path] as Array).size()

func cap() -> int:
	return mini(CAP_MAX, CAP_START + level("carry") * CAP_STEP)

func done_all(path: String = "carry") -> bool:
	return level(path) >= max_level(path)

func task(path: String = "carry") -> Dictionary:
	return PATHS[path][level(path)] if not done_all(path) else {}

func stat(key: String) -> float:
	match key:
		"raids": return float(m.raids.raids_won)
		"colonies": return float(m.progression.colonies_destroyed)
		"biomes": return float(biomes.size())
		"relics": return float(m.content.relics_taken.size())
		"days": return float(maxi(0, m.atmos.day_count - 1))
		"boss_kinds": return float(boss_names.size())
		"rafted": return 1.0 if float(stats["rafted"]) >= RAFT_GOAL else 0.0
	return float(stats.get(key, 0))

# How far along a path's current task is: [have, goal]. Gift tasks count all their resources together.
func progress(path: String = "carry") -> Array:
	var t := task(path)
	if t.is_empty():
		return [1, 1]
	if t.has("gift"):
		var have := 0
		var goal := 0
		var g: Dictionary = given.get(path, {})
		for k in t["gift"]:
			goal += int(t["gift"][k])
			have += mini(int(g.get(k, 0)), int(t["gift"][k]))
		return [have, goal]
	var h := mini(int(stat(t["stat"])), int(t["goal"]))
	var gl := int(t["goal"])
	if t.has("also"):
		h += mini(int(stat(t["also"])), int(t["also_goal"]))
		gl += int(t["also_goal"])
	return [h, gl]

func task_done(path: String) -> bool:
	var p := progress(path)
	return int(p[0]) >= int(p[1])

# What a path gives at its current level, for the stats page.
func value_text(path: String) -> String:
	var l := level(path)
	match path:
		"carry": return "%d of each resource" % cap()
		"speed": return "speed %d%%, energy %d" % [roundi(SPEED_K[l] * 100.0), int(ENERGY[l])]
		"acid": return "damage %d%%, range %d%%, acid %d" % [roundi(ACID_DMG[l] * 100.0), roundi(ACID_RANGE[l] * 100.0), int(ACID_TANK[l])]
		"health": return "health %d%%, healing %.2f a second" % [roundi(HEALTH_K[l] * 100.0), REGEN[l]]
	return ""

# ---------- Each frame ----------

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	if not applied:
		apply_stats(false)
	if is_instance_valid(m.queen):
		meals_ready = minf(float(MEALS_MAX), meals_ready + delta / MEAL_EVERY)
	credit_wait -= delta
	if credit_pending and credit_wait <= 0.0:
		credit_pending = false
		var n := 0
		for p in Registry.of("placeables"):
			if is_instance_valid(p) and BUILD_TYPES.has((p as Placeable).type):
				n += 1
		stats["builds"] = maxi(int(stats["builds"]), n)
	track_travel(delta)
	check_t -= delta
	if check_t <= 0.0:
		check_t = 0.5
		check()

# Where you have been and how far you have walked.
func track_travel(delta: float) -> void:
	var a: Ant = m.ant
	var p := a.global_position
	if m.rafting != null and m.rafting.riding:
		stats["rafted"] = float(stats["rafted"]) + delta
		last_pos = p
		return
	if last_pos != Vector3.INF and a.riding == null and not a.swimming and not a.controls_locked:
		var step := Vector2(p.x - last_pos.x, p.z - last_pos.z).length()
		if step < 2.0:   # not a respawn or a teleport
			stats["walked"] = float(stats["walked"]) + step
	last_pos = p
	biome_t -= delta
	if biome_t <= 0.0:
		biome_t = 1.0
		biomes[m.terrain.biome_at(p.x, p.z)] = true

# Moves each path on through every task that is now done.
func check() -> void:
	for path in ORDER:
		var before := level(path)
		while not done_all(path) and task_done(path):
			levels[path] = level(path) + 1
			given.erase(path)
		if level(path) != before:
			apply_stats(false)
			m.show_message(level_up_text(path))

func level_up_text(path: String) -> String:
	var msg := ""
	match path:
		"carry": msg = "Carrying capacity up: you can now carry %d of each resource." % cap()
		"speed": msg = "Speed up: %s." % value_text(path)
		"acid": msg = "Acid up: %s." % value_text(path)
		"health": msg = "Health up: %s." % value_text(path)
	if not done_all(path):
		msg += " Next: %s." % task(path)["text"]
	else:
		msg += " That path is complete."
	return msg

# Sets the ant's multipliers and limits for every path's level (no clamping).
func set_values() -> void:
	var a: Ant = m.ant
	a.carry_max = cap()
	a.speed_k = SPEED_K[level("speed")]
	a.energy_max = ENERGY[level("speed")]
	a.acid_dmg_k = ACID_DMG[level("acid")]
	a.acid_range_k = ACID_RANGE[level("acid")]
	a.acid_max = ACID_TANK[level("acid")] * m.dominion.acid_tank_k()
	a.health_k = HEALTH_K[level("health")]
	a.regen = REGEN[level("health")]

# Gives the ant the values of every path's level. With drop, anything over the carrying limit is set down.
func apply_stats(drop: bool = true) -> void:
	applied = true
	var a: Ant = m.ant
	a.carry_max = cap()
	var sl := level("speed")
	a.speed_k = SPEED_K[sl]
	a.energy_max = ENERGY[sl]
	a.energy = minf(a.energy, a.energy_max)
	var al := level("acid")
	a.acid_dmg_k = ACID_DMG[al]
	a.acid_range_k = ACID_RANGE[al]
	a.acid_max = ACID_TANK[al] * m.dominion.acid_tank_k()   # conquering the forest's red wood ants adds to it
	a.acid = minf(a.acid, a.acid_max)
	# Health keeps its share of the bar when the most you can have changes.
	var hl := level("health")
	var frac := clampf(a.health / maxf(a.max_health, 1.0), 0.0, 1.0)
	a.health_k = HEALTH_K[hl]
	a.regen = REGEN[hl]
	a.max_health = a.stat("health")
	a.health = minf(a.max_health, frac * a.max_health)
	if m.abilities != null and m.abilities.spray != null:
		m.abilities.apply_spray_role()   # the spray's reach follows the acid level
	if not drop:
		return
	var dropped := 0
	for k in a.inventory:
		var over := int(a.inventory[k]) - int(a.carry_cap(k))
		if over <= 0:
			continue
		a.inventory[k] = int(a.inventory[k]) - over
		dropped += over
		var pk := Pickup.new()
		pk.kind = k
		pk.amount = over
		m.add_child(pk)
		pk.global_position = a.global_position + Vector3(randf_range(-1.5, 1.5), 0.6, randf_range(-1.5, 1.5))
	if dropped > 0:
		m.show_message("You can carry %d of each resource. You set down %d items." % [cap(), dropped])

# ---------- Things that count ----------

func on_build(type: String) -> void:
	if BUILD_TYPES.has(type):
		stats["builds"] = int(stats["builds"]) + 1

func on_kill(c: Creature) -> void:
	if c.is_minion:
		return   # a boss's helpers do not count, or a brood would be free progress
	stats["kills"] = int(stats["kills"]) + 1
	if c is Spider or c is Centipede:
		stats["big_kills"] = int(stats["big_kills"]) + 1
	if c is Beetle or c is Centipede:
		stats["beetle_kills"] = int(stats["beetle_kills"]) + 1
	if c is RedAnt:
		stats["red_kills"] = int(stats["red_kills"]) + 1
	if Time.get_ticks_msec() - c.acid_hit_ms < ACID_KILL_WINDOW:
		stats["acid_kills"] = int(stats["acid_kills"]) + 1
	if c.is_boss:
		stats["bosses"] = int(stats["bosses"]) + 1
		boss_names[c.boss_name] = true

func on_slept_night() -> void:
	stats["nights"] = int(stats["nights"]) + 1

# ---------- At the queen (Q) ----------

# A meal, if she is hungry. Returns true when it dealt with the key press.
func try_meal() -> bool:
	if meals_ready < 1.0:
		return false
	var sugar := int(m.ant.inventory["sugar"])
	if sugar < MEAL_SUGAR:
		if m.queen.health >= Placeable.QUEEN_MAX_HEALTH or sugar <= 0:
			m.show_message("The queen is hungry. A meal takes %d sugar; you have %d." % [MEAL_SUGAR, sugar])
			return true
		return false   # not enough for a meal, but a little sugar still heals her
	m.ant.inventory["sugar"] = sugar - MEAL_SUGAR
	meals_ready -= 1.0
	m.queen.feed(Placeable.SUGAR_HEAL * float(MEAL_SUGAR))
	stats["meals"] = int(stats["meals"]) + 1
	var msg := "The queen eats a meal. Meals fed: %d." % int(stats["meals"])
	if meals_ready >= 1.0:
		msg += " She is still hungry."
	m.show_message(msg)
	check()
	return true

# Hands over what any path's current gift task still needs. Returns true when anything was given.
func try_gift() -> bool:
	var gave: Array[String] = []
	for path in ORDER:
		var t := task(path)
		if t.is_empty() or not t.has("gift"):
			continue
		var g: Dictionary = given.get(path, {})
		for k in t["gift"]:
			var need := int(t["gift"][k]) - int(g.get(k, 0))
			var n := mini(need, int(m.ant.inventory.get(k, 0)))
			if n <= 0:
				continue
			m.ant.inventory[k] = int(m.ant.inventory[k]) - n
			g[k] = int(g.get(k, 0)) + n
			gave.append("%d %s" % [n, label(k)])
		given[path] = g
	if gave.is_empty():
		return false
	var msg := "You give the queen %s." % ", ".join(PackedStringArray(gave))
	var left := gifts_left()
	if left != "":
		msg += " Still needed: %s." % left
	m.show_message(msg)
	check()
	return true

func label(kind: String) -> String:
	return (Pickup.KINDS[kind]["label"] as String).to_lower()

func gifts_left() -> String:
	var parts: Array[String] = []
	for path in ORDER:
		var t := task(path)
		if t.is_empty() or not t.has("gift"):
			continue
		var g: Dictionary = given.get(path, {})
		for k in t["gift"]:
			var need := int(t["gift"][k]) - int(g.get(k, 0))
			if need > 0:
				parts.append("%d %s" % [need, label(k)])
	return ", ".join(PackedStringArray(parts))

func not_hungry_text() -> String:
	var secs := int(ceilf((1.0 - fmod(meals_ready, 1.0)) * MEAL_EVERY))
	return "The queen is at full health and not hungry. Her next meal in %d:%02d." % [secs / 60, secs % 60]

# ---------- Display ----------

# The path whose next task is closest to done (by share), for the one line on the HUD.
func closest_path() -> String:
	var best := ""
	var best_k := -1.0
	for path in ORDER:
		if done_all(path):
			continue
		var p := progress(path)
		var k := float(p[0]) / maxf(float(p[1]), 1.0)
		if k > best_k:
			best_k = k
			best = path
	return best

func hud_line() -> String:
	var path := closest_path()
	var line := ""
	if path == "":
		line = "Your ant is fully grown"
	else:
		var p := progress(path)
		line = "%s %d/%d   Next: %s (%d/%d)   [Tab] all" % [NAMES[path], level(path), max_level(path), task(path)["text"], int(p[0]), int(p[1])]
	if is_instance_valid(m.queen) and meals_ready >= 1.0:
		line += "   Queen hungry [Q]"
	return line

# ---------- Saving ----------

func save_state() -> Dictionary:
	return {"levels": levels.duplicate(), "stats": stats.duplicate(), "given": given.duplicate(true), "meals_ready": meals_ready,
		"biomes": biomes.keys(), "boss_names": boss_names.keys()}

func restore_state(d: Dictionary) -> void:
	if d.is_empty():
		credit_pending = true   # a save from before this existed: start at the beginning, with credit for what was built
		return
	if d.has("levels"):
		for k in (d["levels"] as Dictionary):
			if levels.has(k):
				levels[k] = clampi(int(d["levels"][k]), 0, max_level(k))
	else:
		levels["carry"] = clampi(int(d.get("level", 0)), 0, max_level("carry"))   # the first version had one path
	for k in (d.get("stats", {}) as Dictionary):
		stats[k] = d["stats"][k]
	var g = d.get("given", {})
	if d.has("levels"):
		given = (g as Dictionary).duplicate(true)
	elif not (g as Dictionary).is_empty():
		given = {"carry": (g as Dictionary).duplicate()}
	meals_ready = float(d.get("meals_ready", 1.0))
	for b in d.get("biomes", []):
		biomes[int(b)] = true
	for n in d.get("boss_names", []):
		boss_names[String(n)] = true
