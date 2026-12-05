class_name Rival
extends RefCounted

# The rival red ant colony. One nest stands a few minutes' walk from your start, in its own
# clearing. Like a real wood ant nest, the thatch dome (world_content/red_nest.gd) is only the roof:
# inside it a hole in the floor opens onto a spiral tunnel that winds down through the soil, with a
# store chamber (the colony's sugar, piled up), a brood chamber (eggs and larvae), and the royal
# chamber at the bottom where the queen lives. The tunnels are carved into the ground as it is
# generated (terrain.gd's rival_prims), like a termite mound's, so they are real earth you can dig. Its ants (creatures/red_ant.gd) compete with you for sugar:
#   - Workers gather the sugar lying around their nest and carry it home. They bite if you come close.
#   - Soldiers guard the nest and come running when a red ant is hurt.
#   - The colony grows on the sugar it brings in (and slowly on its own): LEVELS. A bigger colony
#     keeps more ants. From level 2, by day, thieves come for the sugar in your boxes and barrels,
#     and at night raids on your queen can be red ants (raids.gd asks raid_ready()).
#   - Its queen (creatures/red_queen.gd) lies inside the nest. Kill her and the colony is finished:
#     the nest dries out grey, the ants left fade away, and the stores spill out.
# main.gd calls update() every frame; content.gd builds the nest with region() when its land loads.

const DIST_MIN := 380.0        # the nest's distance from your start
const DIST_MAX := 500.0
const LEVELS := [0, 20, 50, 100]   # sugar the colony has gathered in all, for levels 1 to 4
const START_STOCK := 10
const INCOME_TIME := 50.0      # it also gathers one sugar this often on its own, seen or not
const WORKER_COST := 3
const SOLDIER_COST := 5
const THIEF_FIRST := 240.0     # seconds before the first thieves can come (from level 2)
const THIEF_GAP := Vector2(300.0, 540.0)
const HOME_RANGE := 100.0      # thieves only come while you are this close to your queen
const SPOT_RANGE := 60.0       # come this close and the nest goes on your map

var m: Main
var site := Vector3.ZERO       # the middle of the nest, on the ground
var door := 0.0
var seed_v := 0
var dead := false
var stock := START_STOCK
var grown := 0
var saved_qhp := -1.0
var seen := false
var thief_timer := THIEF_FIRST
var income := 0.0
var msg_cd := 0.0
var pile_check := 0.0

# The layout underground, worked out once from the nest's spot (build_layout).
const TUNNEL_R := 2.2
const SPIRAL_R := 8.0
const SPIRAL_TURNS := 1.5
const SPIRAL_POINTS := 30
const DEPTH := 17.0               # the royal chamber's middle, below the ground at the nest
const STORE_AT := 10              # spiral points where the side chambers branch off
const BROOD_AT := 20
const STORE_R := Vector3(6.0, 3.0, 6.0)
const BROOD_R := Vector3(5.0, 2.6, 5.0)
const ROYAL_R := Vector3(8.5, 3.8, 8.5)
var spiral: Array = []            # tunnel middles, from the hole in the dome floor down
var store_c := Vector3.ZERO
var brood_c := Vector3.ZERO
var royal_c := Vector3.ZERO
var store_in: Array = []          # walking routes (tunnel middles)
var store_out: Array = []
var royal_in: Array = []
var royal_out: Array = []

var nest: RedNest
var pile: Pickup                  # the sugar in the store chamber, which you can take
var pile_amount := 0
var queen: RedQueen
var workers := 0
var soldiers := 0
var thieves: Array = []

func setup(main: Main) -> void:
	m = main
	find_site()
	build_layout()

func floor_of(c: Vector3, r: Vector3) -> Vector3:
	return c - Vector3(0, r.y - 0.4, 0)

func build_layout() -> void:
	var t := m.terrain
	var g := site.y
	var prims: Array = []
	spiral.clear()
	for k in SPIRAL_POINTS + 1:
		var f := float(k) / SPIRAL_POINTS
		var a := door + f * SPIRAL_TURNS * TAU
		var x := site.x + cos(a) * SPIRAL_R
		var z := site.z + sin(a) * SPIRAL_R
		var y := g - 1.0 - (DEPTH - 1.0) * f
		if k == 0:
			y = t.ground_height(x, z) + 0.6   # opens through the floor inside the dome
		spiral.append(Vector3(x, y, z))
	for k in SPIRAL_POINTS:
		prims.append(t.make_tunnel(spiral[k], spiral[k + 1], TUNNEL_R))
	var out_at := func(k: int) -> Vector3:
		var a := door + float(k) / SPIRAL_POINTS * SPIRAL_TURNS * TAU
		return Vector3(cos(a), 0.0, sin(a))
	store_c = spiral[STORE_AT] + (out_at.call(STORE_AT) as Vector3) * (STORE_R.x + 4.5) + Vector3(0, STORE_R.y - TUNNEL_R, 0)
	brood_c = spiral[BROOD_AT] + (out_at.call(BROOD_AT) as Vector3) * (BROOD_R.x + 4.5) + Vector3(0, BROOD_R.y - TUNNEL_R, 0)
	royal_c = Vector3(site.x, (spiral[SPIRAL_POINTS] as Vector3).y + ROYAL_R.y - TUNNEL_R, site.z)
	prims.append(t.make_tunnel(spiral[STORE_AT], store_c - Vector3(0, STORE_R.y - TUNNEL_R, 0), TUNNEL_R))
	prims.append(t.make_chamber(store_c, STORE_R))
	prims.append(t.make_tunnel(spiral[BROOD_AT], brood_c - Vector3(0, BROOD_R.y - TUNNEL_R, 0), TUNNEL_R))
	prims.append(t.make_chamber(brood_c, BROOD_R))
	prims.append(t.make_chamber(royal_c, ROYAL_R))
	t.rival_prims = prims
	t.rival_xz = Vector2(site.x, site.z)
	# Routes for the ants, along the tunnel floors: in at the doorway, round and down the spiral,
	# into a chamber; and back. An ant has to really be down in the tunnel to pass each point.
	var door_out := site + Vector3(cos(door), 0.0, sin(door)) * (RedNest.R + 3.0)
	door_out.y = t.ground_height(door_out.x, door_out.z)
	var fl := func(p: Vector3) -> Vector3: return p - Vector3(0, TUNNEL_R - 0.4, 0)
	var down: Array = []
	for k in SPIRAL_POINTS + 1:
		down.append(fl.call(spiral[k]))
	store_in = [door_out]
	store_in.append_array(down.slice(0, STORE_AT + 1))
	store_in.append(floor_of(store_c, STORE_R) + (spiral[STORE_AT] - store_c).normalized() * 2.5 * Vector3(1, 0, 1))
	store_out = store_in.duplicate()
	store_out.reverse()
	# In the royal chamber the ants stop just inside, by the tunnel, not on the queen.
	var entry: Vector3 = spiral[SPIRAL_POINTS]
	var inward := Vector3(royal_c.x - entry.x, 0.0, royal_c.z - entry.z).normalized()
	var royal_door := floor_of(royal_c, ROYAL_R) - inward * (ROYAL_R.x - 3.0)
	royal_in = [door_out]
	royal_in.append_array(down)
	royal_in.append(royal_door)
	royal_out = royal_in.duplicate()
	royal_out.reverse()

## Where the queen lies, and where she faces (the tunnel coming in).
func queen_spot() -> Vector3:
	var entry: Vector3 = spiral[SPIRAL_POINTS]
	var away := Vector3(royal_c.x - entry.x, 0.0, royal_c.z - entry.z).normalized()
	return floor_of(royal_c, ROYAL_R) + away * 2.0

## Underground: true below the nest's surface.
func underground(p: Vector3) -> bool:
	return p.y < site.y - 3.0 and Vector2(p.x - site.x, p.z - site.z).length() < 30.0

func level() -> int:
	var lv := 1
	for i in range(1, LEVELS.size()):
		if grown >= int(LEVELS[i]):
			lv = i + 1
	return lv

func worker_cap() -> int:
	return 4 + 2 * level()

func soldier_cap() -> int:
	return 2 + 2 * level()

# ---------- Where the nest goes ----------

# A dry, fairly level spot DIST_MIN to DIST_MAX from your start, clear of rivers, lakes and
# termite mounds. The same world always puts it in the same place.
func find_site() -> void:
	var t := m.terrain
	seed_v = int(t.noise.seed) * 7 + 1301
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var start := Main.STORAGE_XZ
	for pass_i in 2:
		for k in 120:
			var a := rng.randf() * TAU
			var d := rng.randf_range(DIST_MIN, DIST_MAX)
			var x := start.x + cos(a) * d
			var z := start.y + sin(a) * d
			if ok_site(x, z, pass_i == 0):
				site = Vector3(x, t.ground_height(x, z), z)
				door = a + PI + rng.randf_range(-0.8, 0.8)   # the doorway faces roughly toward your start
				return
	site = Vector3(start.x + DIST_MIN, t.ground_height(start.x + DIST_MIN, start.y), start.y)
	door = PI

func ok_site(x: float, z: float, picky: bool) -> bool:
	var t := m.terrain
	if t.edge_dist(x, z) < 300.0 or t.near_pool(x, z, 4.0):
		return false
	if t.streams != null and t.streams.near(x, z, 45.0):
		return false
	if picky and not [Main.FOREST, Main.PLAINS, Main.SAVANNA, Main.HIGHLANDS].has(t.biome_at(x, z)):
		return false
	var cell := Vector2i(floori(x / Main.MOUND_CELL), floori(z / Main.MOUND_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var col: Dictionary = t.mound_at_cell(cell + Vector2i(dx, dz))
			if not col.is_empty() and Vector2(float(col["x"]) - x, float(col["z"]) - z).length() < 160.0:
				return false
	var lo := INF
	var hi := -INF
	for i in 12:
		var a := TAU * i / 12.0
		var h := t.ground_height(x + cos(a) * 16.0, z + sin(a) * 16.0)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return hi - lo < 5.0

## The nest's clearing: nothing else is built here (content.gd's inland() asks).
func blocks(x: float, z: float) -> bool:
	return Vector2(x - site.x, z - site.z).length() < RedNest.R + 6.0

# ---------- Building it as the land loads ----------

func region(job: Dictionary) -> void:
	var rect := m.stream.region_rect(job["key"])
	if not rect.has_point(Vector2(site.x, site.z)):
		return
	var rn := m.stream.region_node(job["key"])
	nest = RedNest.new()
	rn.add_child(nest)
	nest.build(site, door, m.terrain.ground_height, seed_v)
	if dead:
		nest.set_dead()
		return
	workers = 0
	soldiers = 0
	queen = RedQueen.new()
	queen.rival = self
	queen.ant = m.ant
	queen.is_loaded = m.stream.ground_ready
	queen.home = queen_spot()
	queen.died.connect(_on_died)
	rn.add_child(queen)
	if saved_qhp > 0.0:
		queen.health = minf(saved_qhp, queen.max_health)   # a wounded queen stays wounded
	queen.tree_exiting.connect(func() -> void:
		if not dead and is_instance_valid(queen):
			saved_qhp = queen.health
	)
	queen.global_position = queen_spot() + Vector3(0, 0.2, 0)
	pile = null          # a pile from an earlier visit went with its land
	pile_amount = 0
	var entry: Vector3 = spiral[SPIRAL_POINTS]
	queen.look_at(Vector3(entry.x, queen.global_position.y, entry.z), Vector3.UP)   # her head toward the tunnel
	furnish(rn)
	for i in 2:
		spawn("guard", false)   # two stay with her in the royal chamber
	for i in mini(soldier_cap() - 2, 1 + level()):
		spawn("soldier", false)
	for i in mini(worker_cap(), 3 + level()):
		spawn("worker", false)

# Lights in the chambers, eggs and larvae in the brood chamber, the sugar pile in the store.
func furnish(rn: Node3D) -> void:
	for c in [store_c, brood_c, royal_c]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.42)
		l.light_energy = 0.8
		l.omni_range = 11.0
		l.shadow_enabled = false
		rn.add_child(l)
		l.global_position = c + Vector3(0, 1.0, 0)
	var brood := Node3D.new()
	rn.add_child(brood)
	brood.global_position = floor_of(brood_c, BROOD_R)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v + 99
	var pale := StandardMaterial3D.new()
	pale.albedo_color = Color(0.95, 0.92, 0.84)
	pale.roughness = 0.35
	pale.subsurf_scatter_enabled = true
	pale.subsurf_scatter_strength = 0.4
	for k in 2:
		var larva := k == 1
		var sm := SphereMesh.new()
		sm.radius = 0.16 if not larva else 0.28
		sm.height = 0.42 if not larva else 0.95
		sm.radial_segments = 10
		sm.rings = 6
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = sm
		mm.instance_count = 70 if not larva else 14
		for i in mm.instance_count:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * (BROOD_R.x - 1.5)
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5 if larva else rng.randf_range(1.2, 1.9))
			mm.set_instance_transform(i, Transform3D(b, Vector3(cos(a) * r, sm.radius * 0.8, sin(a) * r)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = pale
		brood.add_child(mmi)
	refresh_pile()

## Keeps the store's sugar pile the same as the colony's stock, both ways: what you take from it
## comes out of their stores, and what they bring in grows it.
func refresh_pile() -> void:
	if nest == null or not is_instance_valid(nest) or dead:
		return
	if is_instance_valid(pile):
		if pile.amount < pile_amount:
			stock = maxi(0, stock - (pile_amount - pile.amount))   # you took some
		pile_amount = pile.amount
		if stock == pile.amount:
			return
		if stock < pile.amount:
			pile.take(pile.amount - stock)
			pile_amount = pile.amount if is_instance_valid(pile) and pile.amount > 0 else 0
			return
		pile.queue_free()
	elif pile_amount > 0:
		stock = 0   # you took the lot
		pile_amount = 0
	pile = null
	if stock <= 0:
		return
	pile = Pickup.new()
	pile.kind = "sugar"
	pile.amount = stock
	pile.set_meta("rival_store", true)
	nest.get_parent().add_child(pile)
	pile.global_position = floor_of(store_c, STORE_R) + Vector3(0, 0.6, 0)
	pile.home = pile.global_position
	pile_amount = stock

func spawn(kind: String, from_queen: bool) -> RedAnt:
	if nest == null or not is_instance_valid(nest):
		return null
	var a := RedAnt.new()
	a.rival = self
	a.role = RedAnt.Role.WORKER if kind == "worker" else RedAnt.Role.SOLDIER
	a.ant = m.ant
	a.queen_getter = func(): return null
	a.ground_at = m.terrain.ground_height
	a.is_loaded = m.stream.ground_ready
	var pos: Vector3
	var royal_floor := floor_of(royal_c, ROYAL_R)
	if from_queen or kind == "guard":
		var ga := randf() * TAU
		pos = royal_floor + Vector3(cos(ga), 0.0, sin(ga)) * randf_range(3.0, 5.5)
	elif kind == "soldier":
		var ang := door + randf_range(-1.2, 1.2)   # posted round the front of the nest
		pos = site + Vector3(cos(ang), 0, sin(ang)) * (RedNest.R + randf_range(3.0, 8.0))
	else:
		var ang2 := randf() * TAU
		pos = site + Vector3(cos(ang2), 0, sin(ang2)) * (RedNest.R + randf_range(6.0, 30.0))
	if not (from_queen or kind == "guard"):
		pos.y = m.terrain.ground_height(pos.x, pos.z)
	a.home = pos
	if kind == "worker":
		a.wander_min = RedNest.R + 4.0
		a.wander_radius = 45.0
		a.home = site
		if from_queen:
			a.start_route = royal_out   # newly laid: walks up out of the nest
	else:
		a.wander_radius = 3.5 if (from_queen or kind == "guard") else 5.0
		a.wander_min = 1.0
		if from_queen or kind == "guard":
			a.home = royal_floor
	a.died.connect(_on_died)
	nest.get_parent().add_child(a)
	a.global_position = pos + Vector3(0, 0.6, 0)
	if kind == "worker":
		workers += 1
	else:
		soldiers += 1
	return a

## The queen lays when the stores allow: workers first, then soldiers.
func lay() -> void:
	if dead:
		return
	if workers < worker_cap() and stock >= WORKER_COST and (workers <= soldiers * 2 or soldiers >= soldier_cap()):
		stock -= WORKER_COST
		spawn("worker", true)
		refresh_pile()
		return
	elif soldiers < soldier_cap() and stock >= SOLDIER_COST:
		stock -= SOLDIER_COST
		spawn("soldier", true)   # stays below, guarding the queen
	refresh_pile()

func deliver(n: int) -> void:
	gain(n)
	refresh_pile()

func gain(n: int) -> void:
	if n <= 0 or dead:
		return
	var before := level()
	stock += n
	grown += n
	if level() > before and seen:
		if level() == 2:
			say("The red ant colony is growing. Expect thieves after your sugar, and red ants in the night raids.")
		else:
			say("The red ant colony has grown (level %d of 4)." % level())

func alarm(pos: Vector3) -> void:
	for c in Registry.of("creatures"):
		var r := c as RedAnt
		if r == null or r.dead or r.thief or r.is_raider():
			continue
		var d := r.global_position.distance_to(pos)
		if (r.role == RedAnt.Role.SOLDIER and d < 45.0) or d < 10.0:
			r.fight()

func say(text: String) -> void:
	m.show_message(text)

# ---------- Every frame ----------

func update(delta: float) -> void:
	msg_cd -= delta
	thieves = thieves.filter(func(t): return is_instance_valid(t))
	if dead:
		return
	income += delta
	if income >= INCOME_TIME:
		income = 0.0
		gain(1)
		refresh_pile()
	pile_check -= delta
	if pile_check <= 0.0:
		pile_check = 0.5
		refresh_pile()
	if not is_instance_valid(m.ant):
		return
	var ap := m.ant.global_position
	if not seen and Vector2(ap.x - site.x, ap.z - site.z).length() < SPOT_RANGE:
		seen = true
		say("A red ant nest! A rival colony. Its ants will fight you for sugar, and the queen is inside.")
	if seen:
		m.world_map.rival_pos = Vector2(site.x, site.z)
		m.world_map.rival_level = level()
	# Thieves, by day, from level 2.
	if level() < 2 or m.atmos.night_creatures or not thieves.is_empty():
		return
	if not is_instance_valid(m.queen) or ap.distance_to(m.queen.global_position) > HOME_RANGE:
		return
	thief_timer -= delta
	if thief_timer > 0.0:
		return
	thief_timer = randf_range(THIEF_GAP.x, THIEF_GAP.y)
	send_thieves()

# Boxes and barrels of yours with sugar in them, near your queen or the start. The nearest to `from`.
func steal_target(from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for n in Registry.of("containers"):
		if not is_instance_valid(n):
			continue
		var c := n as Node3D
		var st = c.get("stock")
		if not (st is Dictionary) or int((st as Dictionary).get("sugar", 0)) <= 0:
			continue
		var near_home := c.global_position.distance_to(m.storage_pos) < 120.0
		if is_instance_valid(m.queen):
			near_home = near_home or c.global_position.distance_to(m.queen.global_position) < 120.0
		if not near_home:
			continue
		var d := c.global_position.distance_to(from)
		if d < best_d:
			best_d = d
			best = c
	return best

func send_thieves() -> void:
	var q: Vector3 = m.queen.global_position
	if steal_target(q) == null:
		thief_timer = 60.0   # nothing to steal yet: look again in a minute
		return
	var dir := Vector3(site.x - q.x, 0.0, site.z - q.z).normalized()
	var start := Vector3.INF
	for d: float in [80.0, 60.0, 45.0, 30.0]:
		for turn: float in [0.0, 0.4, -0.4, 0.8, -0.8]:
			var p := q + dir.rotated(Vector3.UP, turn) * d
			p.y = m.terrain.ground_height(p.x, p.z)
			if m.stream.ground_ready(p) and dry(p):
				start = p
				break
		if start != Vector3.INF:
			break
	if start == Vector3.INF:
		thief_timer = 30.0
		return
	var n := level() + 1
	for i in n:
		var a := RedAnt.new()
		a.rival = self
		a.role = RedAnt.Role.WORKER
		a.thief = true
		a.ant = m.ant
		a.queen_getter = func(): return null
		a.ground_at = m.terrain.ground_height
		a.is_loaded = m.stream.ground_ready
		a.home = start
		a.escape_to = q + dir * 180.0
		a.died.connect(_on_died)
		m.add_child(a)
		var off := Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
		a.global_position = start + off + Vector3(0, 0.6, 0)
		thieves.append(a)
	say("Red ant thieves are coming for your sugar from the %s! Stop them before they carry it off." % m.progression.compass(Vector2(dir.x, dir.z)))

func dry(p: Vector3) -> bool:
	if not m.ant.water_surface.is_valid():
		return true
	var surf: float = m.ant.water_surface.call(Vector3(p.x, p.y + 0.05, p.z))
	return surf < -1.0e8 or surf - p.y < 0.2

func stolen(_n: int) -> void:
	if msg_cd <= 0.0:
		msg_cd = 6.0
		say("Red ants are carrying sugar out of your stores!")

func thief_escaped(a: RedAnt) -> void:
	if a.carrying > 0:
		gain(a.carrying)
		if msg_cd <= 0.0:
			msg_cd = 6.0
			say("A red ant got away with %d sugar." % a.carrying)

# ---------- Deaths ----------

func _on_died(c: Creature) -> void:
	if c is RedQueen:
		destroyed()
		return
	var r := c as RedAnt
	if r == null:
		return
	if not r.thief and not r.is_raider():
		if r.role == RedAnt.Role.SOLDIER:
			soldiers = maxi(0, soldiers - 1)
		else:
			workers = maxi(0, workers - 1)
	if r.carrying > 0:
		drop("sugar", r.carrying, r.global_position)
	elif not r.is_raider() and not dead:
		if r.role == RedAnt.Role.SOLDIER and randf() < 0.5:
			drop("resin", 1, r.global_position)
		elif r.role == RedAnt.Role.WORKER and randf() < 0.3:
			drop("sugar", 1, r.global_position)

func drop(kind: String, amount: int, at: Vector3) -> void:
	var p := Pickup.new()
	p.kind = kind
	p.amount = amount
	m.add_child(p)
	p.global_position = at + Vector3(0, 0.5, 0)

func destroyed() -> void:
	if dead:
		return
	dead = true
	saved_qhp = 0.0
	if nest != null and is_instance_valid(nest):
		nest.set_dead()
	var at: Vector3 = queen.global_position if is_instance_valid(queen) else site
	var in_pile := pile.amount if is_instance_valid(pile) else 0
	var left := maxi(0, mini(stock, 40) - in_pile) + 10   # the store's pile stays where it is, yours to take
	while left > 0:
		var n := mini(left, 4)
		left -= n
		drop("sugar", n, at + Vector3(randf_range(-2.5, 2.5), 1.5, randf_range(-2.5, 2.5)))
	drop("resin", 4, at + Vector3(0, 1.5, 0))
	stock = 0
	m.world_map.rival_dead = true
	say("The red ant queen is dead. The rival colony is finished!")

# ---------- Night raids (raids.gd) ----------

func raid_ready() -> bool:
	return not dead and level() >= 2

func raid_chance() -> float:
	return 0.2 + 0.15 * float(level() - 1)   # 35% at level 2 up to 65% at level 4

# ---------- Saving ----------

func save_state() -> Dictionary:
	var hp := saved_qhp
	if is_instance_valid(queen) and not dead:
		hp = queen.health
	return {"dead": dead, "stock": stock, "grown": grown, "qhp": hp, "seen": seen, "thief_t": thief_timer, "income": income}

func restore_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	dead = bool(d.get("dead", false))
	stock = int(d.get("stock", START_STOCK))
	grown = int(d.get("grown", 0))
	saved_qhp = float(d.get("qhp", -1.0))
	seen = bool(d.get("seen", false))
	thief_timer = float(d.get("thief_t", THIEF_FIRST))
	income = float(d.get("income", 0.0))
	if seen:
		m.world_map.rival_pos = Vector2(site.x, site.z)
		m.world_map.rival_dead = dead
