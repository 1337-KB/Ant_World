class_name Upgrades
extends Node

# Your ant's level. Everything you do for the colony earns experience (XP) and fills one bar; when it is full your
# ant goes up a level on the spot, from level 1 to level 5. Levelling up is the only way your ant's own stats grow:
#
#   level        1     2     3     4     5
#   health       75   100   125   150   175   (a worker; a soldier keeps its tougher build: 120 to 280)
#   speed        90%  100%  110%  120%  130%  (and sprint energy 80 to 120)
#   acid tank    70    85   100   115   130   (and spray damage and reach)
#   soil         +0%  +20%  +40%  +60%  +80%
#   rocks        workers 3 to 7, soldiers 12 to 20
#   carrying     30    40    50    60    70   of each resource
#
# XP comes from (XP below): kills, feeding the queen, building, sleeping in a nest chamber, surviving every 100 days,
# rafting, finding biomes and relics, beating raids, bosses and termite mounds, and above all from the rival ant
# colonies (dominion.gd): every nest taken, every champion beaten and every colony conquered. Conquering one colony
# is always worth at least one whole level (LEVEL_XP).
#
# Most XP is counted from totals other parts of the game keep (count()), so it is never given twice, survives saving,
# and a save from before levels existed gets its earlier progress credited once, the first time it loads.
#
# The queen gets hungry every MEAL_EVERY seconds (up to MEALS_MAX meals waiting). Press Q beside her with
# MEAL_SUGAR sugar to give her a meal.

const MAX_LEVEL := 5
# XP needed to go from each level to the next (level 1 to 2 first). A conquered colony gives more than the largest.
const LEVEL_XP := [600, 900, 1300, 1800]
const MEAL_SUGAR := 5         # sugar in one meal for the queen
const MEAL_EVERY := 90.0      # seconds until she is hungry for another meal
const MEALS_MAX := 3          # meals that can be waiting for her
const BUILD_TYPES := ["box", "barrel", "garden_bed", "nest_chamber"]   # what counts as building up the colony
const ACID_KILL_WINDOW := 1500   # ms: a creature that dies this soon after your acid touched it is an acid kill
const RAFT_GOAL := 20.0       # seconds on a leaf raft that count as riding one down a river
const DAYS_STEP := 100        # every this many days survived earns XP["days"]

# Values by level (index 0 is level 1).
const HEALTH_K := [0.75, 1.0, 1.25, 1.5, 1.75]   # of the class's health: a worker's 100 makes 75 to 175
const SPEED_K := [0.9, 1.0, 1.1, 1.2, 1.3]
const ENERGY := [80.0, 90.0, 100.0, 110.0, 120.0]
const ACID_TANK := [70.0, 85.0, 100.0, 115.0, 130.0]
const ACID_DMG := [0.8, 0.9, 1.0, 1.1, 1.2]
const ACID_RANGE := [0.9, 0.95, 1.0, 1.05, 1.1]
const SOIL_K := [1.0, 1.2, 1.4, 1.6, 1.8]
const CARRY := [30, 40, 50, 60, 70]
const REGEN := [0.5, 0.6, 0.7, 0.8, 0.9]

# XP for each thing done, counted from totals (count()).
const XP := {
	"nests": 150,       # a rival ant nest taken (its queen killed)
	"wardens": 250,     # a rival colony's champion beaten (as well as her boss kill)
	"conquered": 500,   # a rival ant colony conquered
	"mounds": 150,      # a termite mound conquered
	"raids": 75,        # a night raid fought off
	"relics": 100,      # a biome relic found
	"biomes": 75,       # a biome stood in for the first time
	"days": 80,         # every DAYS_STEP days survived (time alone should barely grow your ant)
	"meals": 10,        # a meal fed to the queen
	"builds": 15,       # a storage box, barrel, garden bed or nest chamber built
	"nights": 10,       # a night slept in a nest chamber
	"rafted": 50,       # riding a leaf raft down a river (once)
}
const NAMES := {"nests": "nest taken", "wardens": "champion beaten", "conquered": "colony conquered", "mounds": "termite mound conquered",
	"raids": "raid fought off", "relics": "relic found", "biomes": "new biome", "days": "%d days survived" % DAYS_STEP, "meals": "queen fed",
	"builds": "built for the colony", "nights": "night in a nest chamber", "rafted": "river rafted"}
# XP for kills, by what died.
const KILL_XP := 3
const RED_KILL_XP := 5
const BIG_KILL_XP := 10       # spiders, centipedes, beetles
const BOSS_KILL_XP := 150
# Which XP rates a save was earned under. A save from older rates is counted again from its totals once it loads.
const RULES := 3
const BIG_GAIN := 100         # a gain this big gets its own message; smaller ones only show on the XP bar

signal gained(amount: int, why: String)
signal levelled(new_level: int)

var m: Main
var xp := 0                   # all XP earned, ever
var counted := {}             # count() key -> how many of it have been paid XP for
var stats := {"meals": 0, "builds": 0, "kills": 0, "big_kills": 0, "bosses": 0, "walked": 0.0, "rafted": 0.0,
	"acid_kills": 0, "beetle_kills": 0, "red_kills": 0, "nights": 0}
var biomes := {}              # biome ids you have stood in
var boss_names := {}          # bosses beaten, by name
var meals_ready := 1.0        # meals the queen is ready for (the fraction is the next one coming)
var check_t := 0.0
var biome_t := 0.0
var last_pos := Vector3.INF
var credit_pending := false   # an older save: count what was already built once it has loaded
var credit_wait := 5.0
var catch_up := false         # a save from before levels (or older XP rates): its progress is credited in one go, quietly
var recount := false          # the save had XP under older rates: it is worked out again from scratch
var applied := false          # a new game: the ant gets its starting values on the first frame

func setup(main: Main) -> void:
	m = main

# ---------- Levels and values ----------

## The ant's level, 1 to MAX_LEVEL, from all the XP earned.
func level() -> int:
	var l := 1
	var need := 0
	for step: int in LEVEL_XP:
		need += step
		if xp < need:
			return l
		l += 1
	return MAX_LEVEL

## Index into the value tables (0 for level 1).
func li() -> int:
	return level() - 1

func maxed() -> bool:
	return level() >= MAX_LEVEL

## XP into the current level, and how much the level needs: [have, need]. [1, 1] at the top level.
func bar() -> Array:
	if maxed():
		return [1, 1]
	var start := 0
	for i in li():
		start += int(LEVEL_XP[i])
	return [xp - start, int(LEVEL_XP[li()])]

func cap() -> int:
	return int(CARRY[li()])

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

## How many of each XP source there are so far, from the totals the rest of the game keeps.
func count(key: String) -> int:
	match key:
		"nests":
			var k := 0
			for d: Dominion in m.ant_colonies.list:
				k += d.taken_count() + (1 if d.conquered else 0)
			return k
		"wardens":
			var k := 0
			for d: Dominion in m.ant_colonies.list:
				k += 1 if d.warden_dead or d.conquered else 0
			return k
		"conquered": return m.ant_colonies.conquered_count()
		"mounds": return m.progression.colonies_destroyed
		"days": return int(stat("days")) / DAYS_STEP
	return int(stat(key))

## One line of what the ant has at its level, for the stats page.
func value_text() -> String:
	var a: Ant = m.ant
	return "Health %d, speed %d%%, acid %d, soil %d, rocks %d, carry %d" % [roundi(a.stat("health")), roundi(SPEED_K[li()] * 100.0),
		int(ACID_TANK[li()]), roundi(a.soil_cap()), a.rock_cap(), cap()]

# ---------- Earning XP ----------

## Adds XP. The ant goes up a level the moment its bar is full.
func gain(amount: int, why: String) -> void:
	if amount <= 0:
		return
	var before := level()
	xp += amount
	gained.emit(amount, why)
	if catch_up:
		return
	var now := level()
	if now != before:
		apply_stats(false, true)
		levelled.emit(now)
		m.show_message(level_up_text(now))
	elif amount >= BIG_GAIN:
		m.show_message("+%d XP: %s." % [amount, why])

func level_up_text(l: int) -> String:
	var msg := "LEVEL UP! Your ant is level %d. %s." % [l, value_text()]
	if l >= MAX_LEVEL:
		msg += " Your ant is fully grown."
	return msg

# Pays XP for anything new in the totals.
func check() -> void:
	for key: String in XP:
		var have := count(key)
		var paid := int(counted.get(key, 0))
		if have > paid:
			counted[key] = have
			gain(int(XP[key]) * (have - paid), NAMES[key])
		elif have < paid:
			counted[key] = have   # (a total went down: a new world, or a nest lost)

# ---------- Stats ----------

# Sets the ant's multipliers and limits for its level (no clamping).
func set_values() -> void:
	var a: Ant = m.ant
	var l := li()
	a.grow_level = l
	a.carry_max = cap()
	a.speed_k = SPEED_K[l]
	a.energy_max = ENERGY[l]
	a.acid_dmg_k = ACID_DMG[l]
	a.acid_range_k = ACID_RANGE[l]
	a.acid_max = ACID_TANK[l]
	a.soil_k = SOIL_K[l]
	a.health_k = HEALTH_K[l]
	a.health_bonus = 0.0   # (termite mounds used to add health; now they give XP)
	a.regen = REGEN[l]

# Gives the ant the values of its level. With drop, anything over the carrying limit is set down. healed: a level
# just gained, so the new health is added to what you have, and the acid tank and sprint energy are topped up.
func apply_stats(drop: bool = true, healed: bool = false) -> void:
	applied = true
	var a: Ant = m.ant
	var frac := clampf(a.health / maxf(a.max_health, 1.0), 0.0, 1.0)
	var before := a.max_health
	set_values()
	a.energy = a.energy_max if healed else minf(a.energy, a.energy_max)
	a.acid = a.acid_max if healed else minf(a.acid, a.acid_max)
	a.max_health = a.stat("health")
	if healed:
		a.health = minf(a.max_health, a.health + maxf(0.0, a.max_health - before))
	else:
		a.health = minf(a.max_health, frac * a.max_health)   # health keeps its share of the bar
	if m.abilities != null and m.abilities.spray != null:
		m.abilities.apply_spray_role()   # the spray's reach follows the level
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
	if a.rocks > a.rock_cap():
		a.rocks = a.rock_cap()
	if dropped > 0:
		m.show_message("You can carry %d of each resource. You set down %d items." % [cap(), dropped])

# ---------- Each frame ----------

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	if not applied:
		apply_stats(false)
	if bool(m.get("loading")):
		return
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
		if catch_up:
			if credit_wait <= 0.0:
				finish_catch_up()
		else:
			check()

# A save from before levels, or from older XP rates: everything done so far is paid for at once, with one message.
func finish_catch_up() -> void:
	if recount:
		xp = 0
		counted.clear()
	var before := xp
	check()
	gain(kill_xp_from_stats(), "earlier kills")
	catch_up = false
	apply_stats(true)
	if recount:
		m.show_message("XP has been rebalanced so your ant grows more slowly. Counted again, your ant is level %d (%d XP). %s." % [level(), xp, value_text()])
	elif xp > before:
		m.show_message("Your ant now grows by levels. Everything you have done so far earned %d XP: your ant is level %d. %s." % [xp - before, level(), value_text()])
	recount = false

## Roughly what the kills so far are worth, from the counts kept (each kind of kill pays differently: on_kill()).
func kill_xp_from_stats() -> int:
	var big := int(stats.get("big_kills", 0)) + int(stats.get("beetle_kills", 0))
	var reds := int(stats.get("red_kills", 0))
	var bosses := int(stats.get("bosses", 0))
	var rest := maxi(0, int(stats["kills"]) - big - reds - bosses)
	return rest * KILL_XP + big * BIG_KILL_XP + reds * RED_KILL_XP + bosses * BOSS_KILL_XP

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

# ---------- Things that count ----------

func on_build(type: String) -> void:
	if BUILD_TYPES.has(type):
		stats["builds"] = int(stats["builds"]) + 1

func on_kill(c: Creature) -> void:
	if c.is_minion:
		return   # a boss's helpers do not count, or a brood would be free progress
	stats["kills"] = int(stats["kills"]) + 1
	var amount := KILL_XP
	if c is Spider or c is Centipede:
		stats["big_kills"] = int(stats["big_kills"]) + 1
		amount = BIG_KILL_XP
	if c is Beetle or c is Centipede:
		stats["beetle_kills"] = int(stats["beetle_kills"]) + 1
		amount = BIG_KILL_XP
	if c is RedAnt:
		stats["red_kills"] = int(stats["red_kills"]) + 1
		amount = RED_KILL_XP
	if Time.get_ticks_msec() - c.acid_hit_ms < ACID_KILL_WINDOW:
		stats["acid_kills"] = int(stats["acid_kills"]) + 1
	if c.is_boss:
		stats["bosses"] = int(stats["bosses"]) + 1
		boss_names[c.boss_name] = true
		amount = BOSS_KILL_XP
	gain(amount, "%s beaten" % c.boss_name if c.is_boss else "kill")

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
	var msg := "The queen eats a meal (+%d XP). Meals fed: %d." % [int(XP["meals"]), int(stats["meals"])]
	if meals_ready >= 1.0:
		msg += " She is still hungry."
	m.show_message(msg)
	check()
	return true

# (Gifts to the queen used to raise the old upgrade paths. Nothing asks for them now.)
func try_gift() -> bool:
	return false

func not_hungry_text() -> String:
	var secs := int(ceilf((1.0 - fmod(meals_ready, 1.0)) * MEAL_EVERY))
	return "The queen is at full health and not hungry. Her next meal in %d:%02d." % [secs / 60, secs % 60]

# ---------- Display ----------

## The level and XP show on their own bar (xp_bar.gd); the HUD only says when the queen is hungry.
func hud_line() -> String:
	if is_instance_valid(m.queen) and meals_ready >= 1.0:
		return "Queen hungry [Q]"
	return ""

# ---------- Saving ----------

func save_state() -> Dictionary:
	return {"xp": xp, "rules": RULES, "counted": counted.duplicate(), "stats": stats.duplicate(), "meals_ready": meals_ready,
		"biomes": biomes.keys(), "boss_names": boss_names.keys()}

func restore_state(d: Dictionary) -> void:
	if d.is_empty():
		credit_pending = true   # a save from before this existed: start at the beginning, with credit for what was built
		catch_up = true
		return
	for k in (d.get("stats", {}) as Dictionary):
		stats[k] = d["stats"][k]
	meals_ready = float(d.get("meals_ready", 1.0))
	for b in d.get("biomes", []):
		biomes[int(b)] = true
	for n in d.get("boss_names", []):
		boss_names[String(n)] = true
	if d.has("xp") and int(d.get("rules", 1)) == RULES:
		xp = maxi(0, int(d["xp"]))
		counted = (d.get("counted", {}) as Dictionary).duplicate()
	elif d.has("xp"):
		catch_up = true   # earned under older XP rates: counted again once everything has loaded
		recount = true
		credit_wait = 2.0
	else:
		catch_up = true   # a save from the upgrade paths: earlier progress becomes XP once everything has loaded
		credit_wait = 2.0
