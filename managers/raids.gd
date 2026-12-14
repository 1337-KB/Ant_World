class_name Raids
extends RefCounted

# Colony raids. Once your colony has a queen, enemies may come for her at night.
#
# How a raid goes:
#   1. At nightfall the game rolls whether a raid comes tonight (more likely at higher tiers).
#      Your first night with a queen is always safe.
#   2. Some time into the night, if you are near your queen, a breach starts: a tunnel is dug from the
#      surface toward your queen over WARNING_TIME seconds. You get a message, the compass points to it,
#      and dust bursts where the digging is. The tunnel is real: you can fill it or set traps in it.
#   3. The raiders come out of the tunnel mouth and walk down to the queen. Near you they fight you,
#      otherwise they bite the queen.
#   4. Kill them all and the colony gets a reward at the queen. If dawn comes first they retreat.
#      If the queen dies, they leave.
#
# Raiders are termite soldiers from the nearest living mound, the local creatures of your queen's
# biome, or both at once (from the Stronghold tier). At the Dominion tier a termite raid is led by a
# Termite Champion. main.gd calls update() every frame. F7 forces a raid for testing.

enum State { IDLE, WAITING, WARNING, ACTIVE }

const GRACE_NIGHTS := 1                     # nights after placing a queen before raids can come
const RAID_CHANCE := [0.5, 0.6, 0.7, 0.8]   # chance of a raid each night, by tier
const RAIDERS := [2, 3, 5, 7]               # how many come, by tier
const MIXED_FROM_TIER := 3                  # from this tier a raid can be termites and local creatures together
const MIXED_CHANCE := 0.4
const START_DELAY_MIN := 20.0               # seconds after nightfall before the digging can start
const START_DELAY_MAX := 90.0
const WARNING_TIME := 30.0                  # seconds of digging before the raiders arrive
const HOME_RANGE := 100.0                   # a raid only starts while you are this close to your queen
const TERMITE_RANGE := 2200.0               # a living termite colony this close to your queen can raid it
const TUNNEL_RADIUS := 2.4
const SLOPE := 0.55                         # drop per unit across (about 29 degrees), gentle enough to walk
const MIN_RUN := 28.0                       # the tunnel mouth is at least this far from the queen (across)
const MAX_RUN := 90.0                       # and at most this far; a very deep queen gets a steeper tunnel
const STOP_SHORT := 2.5                     # the tunnel ends this far from the queen
const SURFACE_QUEEN := 4.0                  # a queen less deep than this is on the surface: no tunnel needed
const STEP := 2.0                           # distance between points along the tunnel
const QUEEN_BITE := 3.0                     # damage per raider bite on the queen
const CHAMPION_BITE := 7.0
const REWARD := {"sugar": 6, "pebble": 4, "resin": 2}   # dropped at the queen per tier when you win

# The creatures that raid from each biome (forest, desert, highlands, tundra, swamp, savanna, plains).
const LOCAL := [
	["spider", "beetle"],
	["beetle"],
	["beetle", "centipede"],
	["spider"],
	["centipede"],   # swamp: no spiders (or beetles) live there
	["beetle"],
	["spider", "beetle"],
]
const NAMES := {"termite": "Termites", "spider": "Spiders", "beetle": "Beetles", "centipede": "Centipedes", "redant": "Red ants"}

var m: Main
var state := State.IDLE
var queen_nights := 0          # nights the colony has had a queen (saved)
var raids_won := 0             # saved
var primed := false            # false until the first frame, so loading a game at night does not count as nightfall
var was_night := false
var start_timer := 0.0
var warn_timer := 0.0
var line: Array = []           # the middle of the tunnel, from the mouth to the queen
var walk: Array = []           # where raiders walk: an approach point, then the tunnel floor
var carve := false             # false for a queen on the surface (nothing to dig)
var carved := 0                # how many tunnel segments are dug so far
var dust_timer := 0.0
var mouth := Vector3.ZERO
var kinds: Array = []          # what is coming, e.g. ["termite", "termite", "spider"]
var who := ""                  # "Termites", "Spiders and beetles"...
var from_dir := ""             # compass direction of the tunnel mouth from the queen
var raiders: Array = []

func setup(main: Main) -> void:
	m = main

func update(delta: float) -> void:
	var night: bool = m.atmos.night_creatures
	if not primed:
		primed = true
		was_night = night
	if night and not was_night:
		on_nightfall()
	elif was_night and not night:
		on_dawn()
	was_night = night
	var has_queen := is_instance_valid(m.queen)

	match state:
		State.WAITING:
			if not has_queen:
				state = State.IDLE
				return
			start_timer -= delta
			if start_timer <= 0.0 and near_home():
				var _started := begin()
		State.WARNING:
			if not has_queen:
				end_raid("")
				return
			warn_timer -= delta
			var want := int(ceil((1.0 - maxf(warn_timer, 0.0) / WARNING_TIME) * float(line.size() - 1)))
			while carved < want:
				carve_segment(carved)
				carved += 1
			dust_timer -= delta
			if dust_timer <= 0.0 and not line.is_empty():
				dust_timer = 1.2
				Effects.dust(m, line[mini(carved, line.size() - 1)], 1.6)
			if warn_timer <= 0.0:
				while carved < line.size() - 1:
					carve_segment(carved)
					carved += 1
				arrive()
		State.ACTIVE:
			raiders = raiders.filter(func(r): return is_instance_valid(r) and not bool(r.get("dead")))
			if not has_queen:
				end_raid("The raiders leave your ruined colony.")
			elif raiders.is_empty():
				win()

func near_home() -> bool:
	return is_instance_valid(m.queen) and m.ant.global_position.distance_to(m.queen.global_position) < HOME_RANGE

func tier() -> int:
	return clampi(m.progression.tier, 1, 4)

# ---------- Night and day ----------

func on_nightfall() -> void:
	if not is_instance_valid(m.queen) or state != State.IDLE:
		return
	queen_nights += 1
	if queen_nights <= GRACE_NIGHTS:
		return
	if randf() < float(RAID_CHANCE[tier() - 1]):
		state = State.WAITING
		start_timer = randf_range(START_DELAY_MIN, START_DELAY_MAX)

func on_dawn() -> void:
	match state:
		State.WAITING:
			state = State.IDLE
		State.WARNING:
			end_raid("Dawn breaks. The digging stops.")
		State.ACTIVE:
			end_raid("Dawn breaks. The raiders retreat.")

# ---------- Starting a raid ----------

# Picks who comes and where they dig in, and starts the digging. False if no tunnel could be planned.
func begin() -> bool:
	if not is_instance_valid(m.queen):
		return false
	var q: Vector3 = m.queen.global_position
	if not plan_path(q):
		state = State.IDLE
		return false
	choose_raiders(q)
	state = State.WARNING
	warn_timer = WARNING_TIME
	carved = 0
	dust_timer = 0.0
	from_dir = m.progression.compass(Vector2(mouth.x - q.x, mouth.z - q.z))
	var verb := "are digging toward" if carve else "are coming for"
	m.show_message("RAID! %s %s your queen from the %s. They arrive in %d seconds." % [who, verb, from_dir, int(WARNING_TIME)])
	return true

func choose_raiders(q: Vector3) -> void:
	var n: int = RAIDERS[tier() - 1]
	var local: Array = LOCAL[clampi(m.terrain.biome_at(q.x, q.z), 0, LOCAL.size() - 1)]
	var termites_near := not nearest_living_mound(Vector2(q.x, q.z)).is_empty()
	var mode := "local"
	if termites_near:
		if tier() >= MIXED_FROM_TIER and randf() < MIXED_CHANCE:
			mode = "mixed"
		elif randf() < 0.5:
			mode = "termite"
	if m.ant_colonies.raid_ready() and randf() < m.ant_colonies.raid_chance():
		mode = "red"   # the nearest rival ant colony comes for your queen (ant_colonies.gd)
	kinds.clear()
	for i in n:
		if mode == "red":
			kinds.append("redant")
			continue
		var use_termite := mode == "termite" or (mode == "mixed" and i % 2 == 0)
		kinds.append("termite" if use_termite else local[randi() % local.size()])
	var names: Array = []
	for k in kinds:
		if not names.has(NAMES[k]):
			names.append(NAMES[k])
	if names.size() == 1:
		who = names[0]
	else:
		who = "%s and %s" % [", ".join(PackedStringArray(names.slice(0, names.size() - 1))), (names[names.size() - 1] as String).to_lower()]

# The nearest termite colony that is still alive, within TERMITE_RANGE of a point. Empty if none.
func nearest_living_mound(p: Vector2) -> Dictionary:
	var home := Vector2i(floori(p.x / Main.MOUND_CELL), floori(p.y / Main.MOUND_CELL))
	var reach := int(ceil(TERMITE_RANGE / Main.MOUND_CELL))
	var best := {}
	var best_d := TERMITE_RANGE
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var cell := home + Vector2i(dx, dz)
			var site: Dictionary = m.terrain.mound_site(cell)
			if site.is_empty():
				continue
			var cached: Dictionary = m.terrain.mound_cells.get(cell, {})
			if not cached.is_empty() and cached.get("dead", false):
				continue
			var d := p.distance_to(Vector2(float(site["x"]), float(site["z"])))
			if d < best_d:
				best_d = d
				best = site
	return best

# Plans the breach: a straight, walkable ramp from the surface down to the queen's floor, in a random
# direction that avoids ground that cannot be dug (water, the riverbed, a termite royal cell...).
func plan_path(q: Vector3) -> bool:
	var depth: float = m.terrain.ground_height(q.x, q.z) - q.y
	carve = depth >= SURFACE_QUEEN
	for attempt in 16:
		var a := randf() * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		var run := clampf(depth / SLOPE, MIN_RUN, MAX_RUN) if carve else MIN_RUN
		var start := q + dir * run
		start.y = m.terrain.ground_height(start.x, start.z)
		if m.terrain.edge_dist(start.x, start.z) < Main.RIVER_WIDTH + 10.0:
			continue
		var end := q + dir * STOP_SHORT
		var top := start + Vector3(0, 0.3, 0)
		var bottom := Vector3(end.x, q.y + TUNNEL_RADIUS - 0.4, end.z)
		var count := maxi(2, int(ceil(top.distance_to(bottom) / STEP)) + 1)
		var pts: Array = []
		var ok := true
		for i in count:
			var p := top.lerp(bottom, float(i) / float(count - 1))
			if carve and m.dig.is_protected(p, TUNNEL_RADIUS):
				ok = false
				break
			pts.append(p)
		if not ok:
			continue
		line = pts
		mouth = start
		walk.clear()
		var approach := q + dir * (run + 6.0)
		approach.y = m.terrain.ground_height(approach.x, approach.z)
		walk.append(approach)
		for p: Vector3 in pts:
			var g: float = m.terrain.ground_height(p.x, p.z)
			var floor_y: float = p.y - TUNNEL_RADIUS + 0.5 if carve else g
			walk.append(Vector3(p.x, minf(floor_y, g + 0.3), p.z))
		return true
	return false

# Digs one piece of the tunnel, the same way your own digging does.
func carve_segment(i: int) -> void:
	if not carve or i + 1 >= line.size():
		return
	var a: Vector3 = line[i]
	var b: Vector3 = line[i + 1]
	var dirty := m.world.dig_capsule(a, b, TUNNEL_RADIUS)
	if dirty.is_empty():
		return
	m.stream.mark_edited(dirty)
	m.stream.queue_remesh(dirty, b)
	m.dig.clear_decor_near(b, TUNNEL_RADIUS + 1.0)
	m.content.wake_pickups(b, TUNNEL_RADIUS + 1.0)
	m.water.mark_water_dirty(b, TUNNEL_RADIUS + 1.0)

# ---------- The raiders ----------

func arrive() -> void:
	raiders.clear()
	var champion := tier() >= 4
	for i in kinds.size():
		var kind: String = kinds[i]
		var lead := champion and kind == "termite"
		if lead:
			champion = false   # only one champion
		var spot := mouth + Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))
		spot.y = m.terrain.ground_height(spot.x, spot.z) + 0.6
		var c := spawn_raider(kind, spot, lead)
		if c != null:
			raiders.append(c)
	state = State.ACTIVE
	var lead_note := " A Termite Champion leads them!" if kinds.has("termite") and tier() >= 4 else ""
	m.show_message("The raiders are here! Defend your queen.%s" % lead_note)

func spawn_raider(kind: String, pos: Vector3, champion: bool) -> Creature:
	var c: Creature
	var q: Vector3 = m.queen.global_position
	match kind:
		"termite":
			var t := TermiteSoldier.new()
			# A stand-in colony, so the soldier guards your queen's area and is always alarmed.
			t.colony = {"center": q, "x": q.x, "z": q.z, "alarm_until": 1.0e12, "dead": false, "R": 0.0}
			t.queen_getter = func(): return null
			c = t
		"spider":
			var s := Spider.new()
			s.queen_getter = func(): return m.queen
			c = s
		"beetle":
			var b := Beetle.new()
			b.queen_getter = func(): return m.queen
			c = b
		"centipede":
			var ce := Centipede.new()
			ce.queen_getter = func(): return m.queen
			c = ce
		"redant":
			var ra := RedAnt.new()
			ra.rival = m.ant_colonies.raid_nest()
			ra.role = RedAnt.Role.SOLDIER
			ra.queen_getter = func(): return m.queen
			c = ra
		_:
			return null
	c.ant = m.ant
	c.ground_at = m.terrain.ground_height
	c.is_loaded = m.stream.ground_ready
	c.home = pos
	c.is_minion = true   # no loot, never respawns: the reward comes when the raid is beaten
	c.raid_path = walk.duplicate()
	c.raid_queen = m.queen
	c.raid_damage = QUEEN_BITE
	c.died.connect(m.pop._on_creature_died)
	m.add_child(c)
	c.global_position = pos
	# Night or day, a raider stays out until the raid is over.
	c.nocturnal = false
	c.diurnal = false
	c.set_active(true)
	if champion:
		c.max_health *= 3.5
		c.health = c.max_health
		c.size = 1.45
		var br = c.get("body_root")
		if br is Node3D:
			(br as Node3D).scale = Vector3.ONE * c.size
		c.bar_height *= c.size
		c.bar_scale = 1.4
		c.raid_damage = CHAMPION_BITE
		c.tint_boss(c, 0.08, {})
	return c

# ---------- Ending a raid ----------

func win() -> void:
	raids_won += 1   # also counts toward the carrying capacity tasks (upgrades.gd)
	state = State.IDLE
	var t := tier()
	var parts: Array = []
	if is_instance_valid(m.queen):
		var qp: Vector3 = m.queen.global_position
		for k in REWARD:
			var amount: int = int(REWARD[k]) * t
			parts.append("%d %s" % [amount, (Pickup.KINDS[k]["label"] as String).to_lower()])
			var left := amount
			while left > 0:
				var n := mini(left, 4)
				left -= n
				var p := Pickup.new()
				p.kind = k
				p.amount = n
				m.add_child(p)
				p.global_position = qp + Vector3(randf_range(-2.5, 2.5), 2.0, randf_range(-2.5, 2.5))
	m.show_message("Raid beaten! The raiders left behind %s at your queen." % ", ".join(PackedStringArray(parts)))

# Sends any raiders left back into the ground and stops the raid. An empty message says nothing.
func end_raid(message: String) -> void:
	for r in raiders:
		if is_instance_valid(r) and not bool(r.get("dead")):
			Effects.dust(m, (r as Node3D).global_position, 1.2)
			(r as Node).queue_free()
	raiders.clear()
	state = State.IDLE
	if message != "":
		m.show_message(message)

# ---------- HUD, compass, saving, testing ----------

func hud_line() -> String:
	match state:
		State.WARNING:
			return "RAID: %s digging in from the %s. Arriving in %d s" % [who, from_dir, ceili(maxf(warn_timer, 0.0))]
		State.ACTIVE:
			var qh := ""
			if is_instance_valid(m.queen):
				qh = "   Queen %d / %d" % [int(m.queen.health), int(Placeable.QUEEN_MAX_HEALTH)]
			return "RAID: %d raider%s left. Defend your queen!%s" % [raiders.size(), "" if raiders.size() == 1 else "s", qh]
	return ""

func compass_targets() -> Array:
	var out: Array = []
	if state == State.WARNING:
		out.append({"pos": Vector2(mouth.x, mouth.z), "label": "Raid", "color": Color(1.0, 0.3, 0.2)})
	elif state == State.ACTIVE and is_instance_valid(m.queen):
		var qp: Vector3 = m.queen.global_position
		out.append({"pos": Vector2(qp.x, qp.z), "label": "Queen", "color": Color(1.0, 0.3, 0.2)})
	return out

func save_state() -> Dictionary:
	return {"nights": queen_nights, "won": raids_won}

func restore_state(d: Dictionary) -> void:
	queen_nights = int(d.get("nights", 0))
	raids_won = int(d.get("won", 0))

func force() -> void:
	if not is_instance_valid(m.queen):
		m.show_message("Place a queen first. Raids go for your queen.")
	elif state == State.WARNING or state == State.ACTIVE:
		m.show_message("A raid is already happening.")
	elif not begin():
		m.show_message("No room to dig a raid tunnel to your queen here.")
