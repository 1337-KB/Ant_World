class_name Rival
extends RefCounted

# One nest of the rival red wood ants, the Rufa Thatch, who rule the forest (dominion.gd places seven of them: six
# outlying nests and their capital). The first stands a few minutes' walk from your start, in its own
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
#   - Its queen (creatures/red_queen.gd) lies inside the nest. Kill her and the nest is yours: its ants
#     fade away, and its store chamber fills slowly with sugar, resin and fiber for you to take (HOARD).
#     You can rest at it and wake there when you die, like an outpost (outposts.gd).
#   - The capital's queen cannot be hurt while any of the outlying nests still stands, or while her
#     champion, the Rufa Warden, lives (dominion.gd).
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
const WARDEN_NAME := "Rufa Warden"   # the forest colony's champion; each colony names its own (ant_species.gd, champion())
# Balance: each queen is tougher than the last, so the campaign builds toward the capital instead of seven equal
# fights. An outlying queen has QUEEN_HP plus QUEEN_HP_STEP for every nest you have already taken (450 for the first,
# 950 for the last); the capital's queen, the end of it all, has CAPITAL_QUEEN_HP and bites harder.
const QUEEN_HP := 450.0
const QUEEN_HP_STEP := 100.0
const CAPITAL_QUEEN_HP := 1800.0
const CAPITAL_QUEEN_BITE := 18.0
# A nest you have not found yet grows on its own more slowly, so the far nests are not all at full strength
# before you have even reached them (seen nests: INCOME_TIME).
const UNSEEN_INCOME_TIME := 120.0
# A taken nest's store chamber fills with these over time, up to the cap: [kind, every this many seconds, cap].
const HOARD := [["sugar", 30.0, 40], ["resin", 90.0, 10], ["fiber", 60.0, 20]]

var m: Main
var dominion: Dominion:        # the colony this nest belongs to (dominion.gd); null for a nest on its own
	get:
		return _dominion.get_ref() if _dominion != null else null
	set(value):
		_dominion = weakref(value) if value != null else null   # weak: the dominion holds its nests, not the other way
var _dominion: WeakRef
var capital := false           # the capital: its queen is guarded until the outlying nests are taken
var site := Vector3.ZERO       # the middle of the nest, on the ground
var door := 0.0
var seed_v := 0
var dead := false              # its queen is dead: the nest is yours
var stock := START_STOCK
var grown := 0
var saved_qhp := -1.0
var seen := false
var thief_timer := THIEF_FIRST
var income := 0.0
var msg_cd := 0.0
var pile_check := 0.0
var sends_thieves := true      # dominion.gd lets only the nest nearest your queen send thieves
var prims: Array = []          # its tunnels and chambers, for the terrain to carve (build_layout)
var hoard := {}                # kind -> amount in a taken nest's store chamber
var hoard_clock := {}          # kind -> seconds toward the next one
var hoard_piles := {}          # kind -> the Pickup showing it, while its land is loaded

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

## Which colony this nest belongs to, its name, colours and champion (ant_species.gd).
func sp() -> Dictionary:
	return dominion.species if dominion != null else AntSpecies.forest()

func short() -> String:
	return String(sp()["short"])

func champion() -> String:
	return String(sp()["champion"])

func setup(main: Main) -> void:
	m = main
	find_site()
	build_layout()

## A nest the dominion has chosen the spot for (dominion.gd).
func place(main: Main, at: Vector3, door_angle: float, seed_value: int) -> void:
	m = main
	site = at
	door = door_angle
	seed_v = seed_value
	build_layout()

func floor_of(c: Vector3, r: Vector3) -> Vector3:
	return c - Vector3(0, r.y - 0.4, 0)

func build_layout() -> void:
	var t := m.terrain
	var g := site.y
	prims = []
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
	if dominion == null:
		t.rival_prims = prims   # on its own; otherwise dominion.gd gives the terrain every nest's tunnels at once
		t.rival_sites = [Vector2(site.x, site.z)]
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

## How much health this nest's queen has (see QUEEN_HP).
func queen_hp() -> float:
	if capital:
		return CAPITAL_QUEEN_HP
	var taken := dominion.taken_count() if dominion != null else 0
	return QUEEN_HP + QUEEN_HP_STEP * float(taken)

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
# termite mounds, and well inside the Rufa's own biome (Dominion.BIOME): all of a colony's nests are in one biome,
# never on its border. If there is no such spot that near, it looks farther out. The same world always puts it in the
# same place.
const FAR_TRIES := [Vector2(DIST_MIN, DIST_MAX), Vector2(300.0, 800.0), Vector2(300.0, 1400.0)]
func find_site() -> void:
	var t := m.terrain
	seed_v = int(t.noise.seed) * 7 + 1301
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var start := Main.STORAGE_XZ
	for pass_i in FAR_TRIES.size() + 1:
		var span: Vector2 = FAR_TRIES[mini(pass_i, FAR_TRIES.size() - 1)]
		for k in 160:
			var a := rng.randf() * TAU
			var d := rng.randf_range(span.x, span.y)
			var x := start.x + cos(a) * d
			var z := start.y + sin(a) * d
			if ok_site(x, z, pass_i < FAR_TRIES.size(), Dominion.BIOME, INSIDE_MARGIN if pass_i < FAR_TRIES.size() else INSIDE_MARGIN * 0.4):
				site = Vector3(x, t.ground_height(x, z), z)
				door = a + PI + rng.randf_range(-0.8, 0.8)   # the doorway faces roughly toward your start
				return
	site = Vector3(start.x + DIST_MIN, t.ground_height(start.x + DIST_MIN, start.y), start.y)
	door = PI

const INSIDE_MARGIN := 55.0   # a nest's biome must reach at least this far round it on every side

func ok_site(x: float, z: float, picky: bool, biome := -1, inside := 0.0, flat := 5.0) -> bool:
	var t := m.terrain
	if t.edge_dist(x, z) < 300.0 or t.near_pool(x, z, 4.0):
		return false
	if biome >= 0 and inside > 0.0 and not well_inside(x, z, biome, inside):
		return false
	if t.streams != null and t.streams.near(x, z, 45.0):
		return false
	if picky and biome >= 0 and t.biome_at(x, z) != biome:
		return false
	if picky and biome < 0 and not [Main.FOREST, Main.PLAINS, Main.SAVANNA, Main.HIGHLANDS].has(t.biome_at(x, z)):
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
	return hi - lo < flat

## True when the biome at (x, z), and all round it out to `margin`, is `biome`.
func well_inside(x: float, z: float, biome: int, margin: float) -> bool:
	var t := m.terrain
	if t.biome_at(x, z) != biome:
		return false
	for ring: float in [margin * 0.5, margin]:
		for i in 12:
			var a := TAU * float(i) / 12.0
			if t.biome_at(x + cos(a) * ring, z + sin(a) * ring) != biome:
				return false
	return true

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
	nest.tint = sp()["nest"]   # each kind of ant builds with what its land has
	rn.add_child(nest)
	nest.build(site, door, m.terrain.ground_height, seed_v)
	if dead:
		nest.set_ours()
		hoard_piles.clear()   # piles from an earlier visit went with their land
		furnish(rn)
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
	queen.max_health = queen_hp()
	queen.health = queen.max_health
	if capital:
		queen.bite = CAPITAL_QUEEN_BITE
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
	if capital and dominion != null and not dominion.warden_dead:
		spawn("warden", false)  # her champion
	for i in mini(soldier_cap() - 2, 1 + level()):
		spawn("soldier", false)
	for i in mini(worker_cap(), 3 + level()):
		spawn("worker", false)

# Lights in the chambers, eggs and larvae in the brood chamber, the sugar pile in the store. A taken nest has no brood,
# and its store holds your hoard instead.
func furnish(rn: Node3D) -> void:
	for c in [store_c, brood_c, royal_c]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.42)
		l.light_energy = 0.8
		l.omni_range = 11.0
		l.shadow_enabled = false
		rn.add_child(l)
		l.global_position = c + Vector3(0, 1.0, 0)
	if dead:
		sync_hoard()
		return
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

# ---------- A taken nest's hoard ----------

## Keeps a taken nest's store piles the same as its hoard, both ways: what you take comes out of the hoard, and what
## the store gathers grows the piles. Only while the nest is loaded; otherwise the hoard just counts up.
func sync_hoard() -> void:
	if nest == null or not is_instance_valid(nest):
		hoard_piles.clear()   # its land is gone, and the piles with it: the hoard is still there
		return
	for i in HOARD.size():
		var kind: String = HOARD[i][0]
		var want := int(hoard.get(kind, 0))
		var p = hoard_piles.get(kind)
		if p != null and not is_instance_valid(p):
			hoard[kind] = 0   # you took the lot
			hoard_piles.erase(kind)
			continue
		if p != null:
			var pk := p as Pickup
			if pk.amount != int(pk.get_meta("shown", pk.amount)):
				want = pk.amount   # you took some
				hoard[kind] = want
			if want != pk.amount:
				pk.amount = want
				pk.update_look()
			pk.set_meta("shown", pk.amount)
			continue
		if want <= 0:
			continue
		var np := Pickup.new()
		np.kind = kind
		np.amount = want
		np.set_meta("rival_store", true)   # the ants and the world's respawning leave it alone
		np.set_meta("shown", want)
		nest.get_parent().add_child(np)
		var a := door + 2.2 * float(i)     # spread round the store floor
		np.global_position = floor_of(store_c, STORE_R) + Vector3(cos(a) * 2.6, 0.6, sin(a) * 2.6)
		np.home = np.global_position
		hoard_piles[kind] = np

## A taken nest's store fills slowly, seen or not.
func gather_hoard(delta: float) -> void:
	for h: Array in HOARD:
		var kind: String = h[0]
		if int(hoard.get(kind, 0)) >= int(h[2]):
			hoard_clock[kind] = 0.0
			continue
		var t := float(hoard_clock.get(kind, 0.0)) + delta
		while t >= float(h[1]) and int(hoard.get(kind, 0)) < int(h[2]):
			t -= float(h[1])
			hoard[kind] = int(hoard.get(kind, 0)) + 1
		hoard_clock[kind] = t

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
	if from_queen or kind == "guard" or kind == "warden":
		var ga := randf() * TAU
		pos = royal_floor + Vector3(cos(ga), 0.0, sin(ga)) * randf_range(3.0, 5.5)
	elif kind == "soldier":
		var ang := door + randf_range(-1.2, 1.2)   # posted round the front of the nest
		pos = site + Vector3(cos(ang), 0, sin(ang)) * (RedNest.R + randf_range(3.0, 8.0))
	else:
		var ang2 := randf() * TAU
		pos = site + Vector3(cos(ang2), 0, sin(ang2)) * (RedNest.R + randf_range(6.0, 30.0))
	if not (from_queen or kind == "guard" or kind == "warden"):
		pos.y = m.terrain.ground_height(pos.x, pos.z)
	a.home = pos
	if kind == "worker":
		a.wander_min = RedNest.R + 4.0
		a.wander_radius = 45.0
		a.home = site
		if from_queen:
			a.start_route = royal_out   # newly laid: walks up out of the nest
	else:
		a.wander_radius = 3.5 if (from_queen or kind == "guard" or kind == "warden") else 5.0
		a.wander_min = 1.0
		if from_queen or kind == "guard" or kind == "warden":
			a.home = royal_floor
	a.died.connect(_on_died)
	nest.get_parent().add_child(a)
	a.global_position = pos + Vector3(0, 0.6, 0)
	if kind == "warden":
		a.make_boss(champion(), 2.3, 9.0, 1.8)   # her champion: not one of the colony's soldiers
		# A wounded Warden stays wounded when you leave and come back (dominion.gd keeps her health), so a fight
		# can be won in several goes but never reset by walking away.
		if dominion != null and dominion.warden_hp > 0.0:
			a.health = minf(dominion.warden_hp, a.max_health)
		a.tree_exiting.connect(func() -> void:
			if dominion != null and not dominion.warden_dead and is_instance_valid(a) and a.health > 0.0:
				dominion.warden_hp = a.health)
		return a
	if kind == "worker":
		workers += 1
	else:
		soldiers += 1
	return a

## The Warden, at half health, calls her guard: soldiers come up out of the royal chamber and go for you.
func call_guards(at: Vector3, n: int) -> void:
	for i in n:
		var g := spawn("guard", false)
		if g != null:
			g.fight()
	say("The %s calls her guard!" % champion())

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
	if level() > before and seen and sends_thieves:   # (only the nest that sends the thieves, not all seven at once)
		if level() == 2:
			say("The %s colony is growing. Expect thieves after your sugar, and its ants in the night raids." % short())
		else:
			say("The %s colony has grown (level %d of 4)." % [short(), level()])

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
		gather_hoard(delta)
		pile_check -= delta
		if pile_check <= 0.0:
			pile_check = 0.5
			sync_hoard()
		return
	income += delta
	if income >= (INCOME_TIME if seen else UNSEEN_INCOME_TIME):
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
		say(dominion.first_sight(self) if dominion != null else "A red ant nest! A rival colony. Its ants will fight you for sugar, and the queen is inside.")
	if seen and dominion == null:
		m.world_map.rival_nests = [map_entry()]   # (dominion.gd shows all its nests)
	# Thieves, by day, from level 2.
	if not sends_thieves or level() < 2 or m.atmos.night_creatures or not thieves.is_empty():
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
	say("%s thieves are coming for your sugar from the %s! Stop them before they carry it off." % [short(), m.progression.compass(Vector2(dir.x, dir.z))])

func dry(p: Vector3) -> bool:
	if not m.ant.water_surface.is_valid():
		return true
	var surf: float = m.ant.water_surface.call(Vector3(p.x, p.y + 0.05, p.z))
	return surf < -1.0e8 or surf - p.y < 0.2

func stolen(_n: int) -> void:
	if msg_cd <= 0.0:
		msg_cd = 6.0
		say("%s ants are carrying sugar out of your stores!" % short())

func thief_escaped(a: RedAnt) -> void:
	if a.carrying > 0:
		gain(a.carrying)
		if msg_cd <= 0.0:
			msg_cd = 6.0
			say("A %s ant got away with %d sugar." % [short(), a.carrying])

# ---------- Deaths ----------

func _on_died(c: Creature) -> void:
	if c is RedQueen:
		destroyed()
		return
	var r := c as RedAnt
	if r == null:
		return
	if r.is_boss:
		if dominion != null:
			dominion.warden_beaten(r.global_position)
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

## The capital's queen cannot be hurt yet (dominion.gd).
func guarded() -> bool:
	return capital and dominion != null and dominion.capital_guarded()

## Her queen is dead: the nest is yours. Its ants fade away (red_ant.gd), she leaves a little behind, and what the
## colony had stored becomes the start of your hoard.
func destroyed() -> void:
	if dead:
		return
	dead = true
	seen = true   # a nest you took is on your map
	saved_qhp = 0.0
	var at: Vector3 = queen.global_position if is_instance_valid(queen) else site
	for i in 3:
		drop("sugar", 4, at + Vector3(randf_range(-2.5, 2.5), 1.5, randf_range(-2.5, 2.5)))
	drop("resin", 4, at + Vector3(0, 1.5, 0))
	hoard = {"sugar": mini(stock, 40), "resin": 2, "fiber": 4}
	hoard_clock = {}
	if is_instance_valid(pile):
		pile.set_meta("shown", pile.amount)
		hoard["sugar"] = pile.amount   # the store's pile stays where it is, the first of your hoard
		hoard_piles["sugar"] = pile
	pile = null
	pile_amount = 0
	stock = 0
	if nest != null and is_instance_valid(nest):
		nest.set_ours()
	sync_hoard()
	if dominion != null:
		dominion.nest_taken(self)
	else:
		say("The red ant queen is dead. Her nest is yours!")

## How this nest shows on your map.
func map_entry() -> Dictionary:
	var title := ("%s capital" if capital else "%s nest") % short()
	if dead:
		return {"pos": Vector2(site.x, site.z), "kind": "outpost", "text": "Your nest (taken from the %s)" % short(), "dead": false}
	if capital and guarded():
		title += " (guarded)"
	return {"pos": Vector2(site.x, site.z), "kind": "rival", "text": "%s (level %d)" % [title, level()], "dead": false}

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
	return {"dead": dead, "stock": stock, "grown": grown, "qhp": hp, "seen": seen, "thief_t": thief_timer, "income": income,
		"hoard": hoard.duplicate(), "hoard_t": hoard_clock.duplicate()}

func restore_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	dead = bool(d.get("dead", false))
	stock = int(d.get("stock", START_STOCK))
	grown = int(d.get("grown", grown))
	saved_qhp = float(d.get("qhp", -1.0))
	seen = bool(d.get("seen", false))
	thief_timer = float(d.get("thief_t", THIEF_FIRST))
	income = float(d.get("income", 0.0))
	hoard = (d.get("hoard", {}) as Dictionary).duplicate()
	hoard_clock = (d.get("hoard_t", {}) as Dictionary).duplicate()
	if seen and dominion == null:
		m.world_map.rival_nests = [map_entry()]
