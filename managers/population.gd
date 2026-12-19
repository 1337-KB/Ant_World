class_name Population
extends RefCounted

# Everything that lives in the world and the termite colonies: spawning fireflies, spiders,
# beetles and centipedes (and bringing them back after they die), and the termite colonies
# (the queen, soldiers and workers, what happens when a queen dies, and turning a dead mound grey).
# Also remembers each living colony's wounded queen and stockpile so they can be saved.
# main.gd calls process_grey() every frame; content.gd calls the spawn_ functions as regions are built.

var m: Main

func setup(main: Main) -> void:
	m = main

# What a save needs to remember about colonies that are still alive.
func live_colony_state() -> Array:
	var out: Array = []
	for cell in m.terrain.mound_cells:
		var col: Dictionary = m.terrain.mound_cells[cell]
		if col.is_empty() or col.get("dead", false):
			continue
		for c in Registry.of("creatures"):
			if c is TermiteQueen and (c as TermiteQueen).colony == col:
				col["saved_qhp"] = (c as Creature).health
		var stock: Dictionary = col["stock"]
		var stocked := int(stock.get("sugar", 0)) + int(stock.get("pebble", 0)) + int(stock.get("fiber", 0)) > 0
		var max_hp := 1500.0 if col.get("great", false) else 400.0
		var hurt: bool = col.has("saved_qhp") and float(col["saved_qhp"]) < max_hp - 0.5
		var spoiled := MoundDefense.spoiled_list(col)
		if stocked or hurt or not spoiled.is_empty():
			out.append({"cell": cell, "stock": stock.duplicate(), "qhp": float(col.get("saved_qhp", max_hp)), "spoiled": spoiled})
	return out

# When a queen is unloaded (you walked away), remember how hurt she was.
func remember_queen(q: TermiteQueen, col: Dictionary) -> void:
	if not col["dead"]:
		col["saved_qhp"] = q.health

func restore_live_state(list: Array) -> void:
	for e in list:
		var col: Dictionary = m.terrain.mound_at_cell(e["cell"])
		if col.is_empty() or col.get("dead", false):
			continue
		var stock: Dictionary = col["stock"]
		for k in e["stock"]:
			stock[k] = int(e["stock"][k])
		col["saved_qhp"] = float(e["qhp"])
		for i in e.get("spoiled", []):
			MoundDefense.spoil(col, int(i))

# ---------- Dens ----------
# Each creature home gets one den a few steps away (den.gd), kept while its land is loaded, so a
# creature that comes back after dying uses the same one. Fliers just settle into the grass there.
var dens := {}   # home (rounded) -> Den or a Vector3 for fliers

func den_for(home: Vector3, kind: String, size: float) -> Vector3:
	var key := Vector3i(roundi(home.x), roundi(home.y), roundi(home.z))
	var have = dens.get(key)
	# A den is freed with its land (moving far away, or a test teleport), but stays listed here: check it
	# still exists before asking what it is, which errors on a freed object.
	if typeof(have) == TYPE_VECTOR3:
		return have
	if typeof(have) == TYPE_OBJECT and is_instance_valid(have) and have is Den:
		return (have as Den).global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var p := home
	for i in 6:
		var a := rng.randf() * TAU
		var r := rng.randf_range(2.0, 5.0)
		var q := home + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if not m.terrain.near_pool(q.x, q.z, 1.4) and not m.content.near_obstacle(q.x, q.z, 1.2):
			p = q
			break
	p.y = m.terrain.ground_height(p.x, p.z)
	if kind == "":
		dens[key] = p
		return p
	var d := Den.new()
	d.kind = kind
	d.size = size
	d.seed_v = hash(key)
	d.rotation.y = rng.randf() * TAU
	m.stream.region_node(m.stream.region_key(p.x, p.z)).add_child(d)
	d.global_position = p + Vector3(0, 0.02, 0)
	dens[key] = d
	return p

# The first of each sculpted animal to appear loads its body and makes its materials: 60 to 650 ms (the grasshopper,
# the pseudoscorpion and the dung beetle are the slowest), a hard stutter the first time you meet one. So one of each
# is made and thrown away while the game opens, far below the world; after that each new one costs a few ms.
func warm_creatures() -> void:
	var holder := Node3D.new()
	holder.position = Vector3(0, -5000, 0)
	m.add_child(holder)
	var mantis := BiomeHunter.new()
	mantis.kind = BiomeHunter.Kind.MANTIS
	var scorpion := BiomeHunter.new()
	scorpion.kind = BiomeHunter.Kind.PSEUDOSCORPION
	for c: Node in [TermiteWorker.new(), TermiteSoldier.new(), TermiteQueen.new(), Beetle.new(), DungBeetle.new(),
			Grasshopper.new(), Centipede.new(), mantis, scorpion, Scorpion.new()]:
		holder.add_child(c)
		c.free()
	holder.free()

func spawn_firefly(pos: Vector3, vary := true) -> void:
	var f := Firefly.new()
	f.ant = m.ant
	f.ground_at = m.terrain.air_floor
	f.is_loaded = m.stream.ground_ready
	f.home = pos
	f.died.connect(_on_creature_died)
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(f)
	f.global_position = pos
	f.den = den_for(pos, "", 1.0)
	if vary:
		var swapped := CreatureKinds.dress(f, "firefly", CreatureKinds.pick(m, "firefly", pos.x, pos.z))
		f.glow_mat = swapped.get(f.glow_mat, f.glow_mat)   # its glow is now the species' colour
	f.set_active(m.atmos.night_creatures)

func spawn_dragonfly(pos: Vector3, vary := true) -> Creature:
	var d := Dragonfly.new()
	d.ant = m.ant
	d.ground_at = m.terrain.air_floor
	d.is_loaded = m.stream.ground_ready
	d.home = pos
	d.died.connect(_on_creature_died)
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(d)
	d.global_position = pos
	d.den = den_for(pos, "", 1.0)
	if vary:
		CreatureKinds.dress(d, "dragonfly", CreatureKinds.pick(m, "dragonfly", pos.x, pos.z))
	d.set_active(not m.atmos.night_creatures)   # it hunts by day
	return d

func spawn_fish(pos: Vector3, lake: Dictionary, aggressive: bool, species := -1) -> Fish:
	var f := Fish.new()
	f.preset_species = species   # the lake's kind decides which fish live in it (lake_types.gd)
	f.ant = m.ant
	f.terrain = m.terrain
	f.lake = lake
	f.aggressive = aggressive
	f.home = pos
	f.died.connect(_on_creature_died)
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(f)
	f.global_position = pos
	return f

func spawn_spider(pos: Vector3, vary := true, broodmother := false) -> Creature:
	var sp := Spider.new()
	sp.is_boss = broodmother # Choose the correct mesh before _ready builds the spider.
	sp.ant = m.ant
	sp.queen_getter = func(): return m.queen
	sp.ground_at = m.terrain.ground_height
	sp.is_loaded = m.stream.ground_ready
	sp.home = pos
	sp.died.connect(_on_creature_died)
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(sp)
	sp.global_position = pos
	sp.den = den_for(pos, "silk", 1.15)
	if vary:
		CreatureKinds.dress(sp, "spider", CreatureKinds.pick(m, "spider", pos.x, pos.z))   # the local species (creature_kinds.gd)
	sp.set_active(m.atmos.night_creatures)
	return sp

# Brings a creature back, unless its region has been forgotten (a new one appears with the region).
func respawn_creature(home: Vector3, kind: String) -> void:
	if not m.stream.region_done.has(m.stream.region_key(home.x, home.z)):
		return
	match kind:
		"firefly":
			spawn_firefly(home)
		"spider":
			if m.terrain.biome_at(home.x, home.z) != Main.SWAMP:
				spawn_spider(home)   # no spiders in the swamp (an old one there does not come back)
		"beetle":
			if m.terrain.biome_at(home.x, home.z) != Main.SWAMP:
				spawn_beetle(home)   # no beetles in the swamp (an old one there does not come back)
		"centipede":
			spawn_centipede(home)
		"woolly_bear":
			spawn_tundra(WoollyBear.new(), home)
		"grasshopper":
			spawn_tundra(Grasshopper.new(), home)
		"pill_bug":
			spawn_tundra(PillBug.new(), home)
		"pseudoscorpion":
			spawn_biome_hunter(BiomeHunter.Kind.PSEUDOSCORPION, home)
		"mantis":
			spawn_biome_hunter(BiomeHunter.Kind.MANTIS, home)
		"antlion":
			spawn_antlion(home)
		"dung_beetle":
			spawn_tundra(DungBeetle.new(), home)
		"dragonfly":
			spawn_dragonfly(home)
		"fish":
			for lk in m.terrain.pools_at(home.x, home.z):
				if lk.get("lake", false):
					var fm: Array = LakeTypes.of(lk)["fish"]
					spawn_fish(home, lk, randf() < float(fm[0]), LakeTypes.weighted(fm[1], randf()))

func spawn_beetle(pos: Vector3, vary := true) -> Creature:
	var b := Beetle.new()
	b.ant = m.ant
	b.queen_getter = func(): return m.queen
	b.ground_at = m.terrain.ground_height
	b.is_loaded = m.stream.ground_ready
	b.home = pos
	b.died.connect(_on_creature_died)
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(b)
	b.global_position = pos
	b.den = den_for(pos, "burrow", 1.35)
	if vary:
		CreatureKinds.dress(b, "beetle", CreatureKinds.pick(m, "beetle", pos.x, pos.z))
	b.set_active(not m.atmos.night_creatures)
	return b

func spawn_centipede(pos: Vector3, vary := true) -> Creature:
	var c := Centipede.new()
	c.ant = m.ant
	c.queen_getter = func(): return m.queen
	c.ground_at = m.terrain.ground_height
	c.is_loaded = m.stream.ground_ready
	c.home = pos
	c.died.connect(_on_creature_died)
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(c)
	c.global_position = pos
	c.resize(Centipede.NORMAL_SIZE)
	c.den = den_for(pos, "stone", 1.1)
	if vary:
		CreatureKinds.dress(c, "centipede", CreatureKinds.pick(m, "centipede", pos.x, pos.z))
	c.set_active(m.atmos.night_creatures)
	return c

# Animals that keep to one biome: the tundra's woolly bear caterpillar (woolly_bear.gd) and the savanna's
# dung beetle (dung_beetle.gd).
func spawn_tundra(c: Crawler, pos: Vector3) -> Crawler:
	c.ant = m.ant
	c.queen_getter = func(): return m.queen
	c.ground_at = m.terrain.ground_height
	c.is_loaded = m.stream.ground_ready
	c.home = pos
	c.died.connect(_on_creature_died)
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(c)
	c.global_position = pos
	if c.diurnal:
		c.set_active(not m.atmos.night_creatures)
	return c

func spawn_scorpion(pos: Vector3) -> Crawler:
	return spawn_tundra(Scorpion.new(), pos)

func spawn_biome_hunter(kind: BiomeHunter.Kind, pos: Vector3) -> void:
	var hunter := BiomeHunter.new()
	hunter.kind = kind
	spawn_tundra(hunter, pos)

func spawn_antlion(pos: Vector3) -> void:
	var antlion := Antlion.new()
	antlion.ant = m.ant
	antlion.ground_at = m.terrain.ground_height
	antlion.is_loaded = m.stream.ground_ready
	antlion.home = pos
	antlion.died.connect(_on_creature_died)
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(antlion)
	antlion.global_position = pos

# A creature died: drop its loot, and for fireflies, bring a new one back later.
func _on_creature_died(c: Creature) -> void:
	if not (c is Crawler or c is Spider):   # bugs with legs fall over instead (death_anim.gd), with their own bump of dust
		Effects.death_puff(m, c.global_position + Vector3(0, 0.3, 0), 2.5 if c.is_boss else 1.0)
	var kind := c.loot_kind()
	m.upgrades.on_kill(c)
	if c.is_minion:
		return   # a boss's helper: no loot, no respawn
	if c.is_boss:
		drop_boss_loot(c, kind)
		return   # bosses do not come back
	if kind != "":
		var p := Pickup.new()
		p.kind = kind
		p.amount = randi_range(1, 3)
		m.add_child(p)
		p.global_position = c.global_position
	if c is TermiteWorker and not (c as TermiteWorker).colony.get("dead", false):
		# Its scent stays on what is left of it: wear it to pass for one of the colony (mound_raid.gd).
		var sc := Pickup.new()
		sc.kind = "scent"
		sc.amount = 1
		m.add_child(sc)
		sc.global_position = c.global_position + Vector3(0.5, 0.2, 0.3)
	if not c.respawns:
		return
	var home := c.home
	if c is TermiteQueen:
		colony_destroyed((c as TermiteQueen).colony)
		return
	elif c is TermiteWorker:
		var wc: Dictionary = (c as TermiteWorker).colony
		wc["workers"] = maxi(0, int(wc["workers"]) - 1)
		return
	elif c is TermiteSoldier:
		var sc: Dictionary = (c as TermiteSoldier).colony
		sc["soldiers"] = maxi(0, int(sc["soldiers"]) - 1)
		return
	if c is Firefly:
		m.get_tree().create_timer(Main.FIREFLY_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "firefly"))
	elif c is Spider:
		m.get_tree().create_timer(Main.SPIDER_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "spider"))
	elif c is Beetle:
		m.get_tree().create_timer(Main.BEETLE_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "beetle"))
	elif c is Centipede:
		m.get_tree().create_timer(Main.CENTIPEDE_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "centipede"))
	elif c is DungBeetle:
		m.get_tree().create_timer(Main.TUNDRA_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "dung_beetle"))
	elif c is WoollyBear:
		m.get_tree().create_timer(Main.TUNDRA_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "woolly_bear"))
	elif c is Grasshopper:
		m.get_tree().create_timer(Main.TUNDRA_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "grasshopper"))
	elif c is PillBug:
		m.get_tree().create_timer(Main.TUNDRA_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "pill_bug"))
	elif c is BiomeHunter:
		var hunter_kind := "mantis" if (c as BiomeHunter).kind == BiomeHunter.Kind.MANTIS else "pseudoscorpion"
		m.get_tree().create_timer(Main.CENTIPEDE_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, hunter_kind))
	elif c is Antlion:
		m.get_tree().create_timer(Main.CENTIPEDE_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "antlion"))
	elif c is Dragonfly:
		m.get_tree().create_timer(Main.DRAGONFLY_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "dragonfly"))
	elif c is Fish:
		m.get_tree().create_timer(Main.FISH_RESPAWN_SECONDS).timeout.connect(respawn_creature.bind(home, "fish"))

# ---------- Termite colonies ----------
# When the region holding a mound is built, its colony moves in: the queen in her cell, a few
# soldiers at the guard posts, and workers. The queen keeps laying more (up to a limit). When
# she dies the colony is finished: nothing more spawns, what is left fades, and the mound
# turns grey.

const GREY_CHUNKS_PER_FRAME := 2

var grey_jobs: Array = []   # chunks of a dead mound waiting to turn grey

func region_colony(job: Dictionary) -> void:
	var rect := m.stream.region_rect(job["key"])
	var seen := {}
	for corner in [rect.position, rect.position + Vector2(rect.size.x, 0), rect.position + Vector2(0, rect.size.y), rect.end]:
		var cell := Vector2i(floori(corner.x / Main.MOUND_CELL), floori(corner.y / Main.MOUND_CELL))
		if seen.has(cell):
			continue
		seen[cell] = true
		var col := m.terrain.mound_at_cell(cell)
		if col.is_empty():
			continue
		if rect.has_point(Vector2(float(col["x"]), float(col["z"]))):
			spawn_colony(col, job)

# The queen and her lights come in this step; the rooms' contents and then each termite are steps of their own straight
# after (Content.spawn_later), as a whole colony in one frame stalls the game for a quarter second.
func spawn_colony(col: Dictionary, job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	col["workers"] = 0
	col["soldiers"] = 0
	if col["dead"]:
		return
	var rn := m.stream.region_node(key)
	var q := TermiteQueen.new()
	q.colony = col
	q.spawn_cb = spawn_termite
	TermiteQueen.ward_message = func(): m.show_message("A shimmering ward protects the Great Mound queen. Gather biome relics to break it.")
	q.is_loaded = m.stream.ground_ready
	q.ant = m.ant
	q.home = col["queen_pos"]
	q.died.connect(_on_creature_died)
	rn.add_child(q)
	if col.has("saved_qhp"):
		q.health = minf(float(col["saved_qhp"]), q.max_health)   # a wounded queen stays wounded
	q.tree_exiting.connect(remember_queen.bind(q, col))
	q.global_position = col["queen_pos"]
	q.rotation.y = 0.6
	# Dim lights so the royal cell and the great hall are not pitch black.
	for lp in [Vector3(col["royal"]), Vector3(col["hall"])]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.8, 0.5)
		l.light_energy = 1.2
		l.omni_range = 16.0
		rn.add_child(l)
		l.global_position = lp + Vector3(0, 2.0, 0)
	# What is in the rooms: the larder heap, eggs, fungus gardens (mound_life.gd). Before the termites, as nurses
	# go to the larder.
	m.content.spawn_later(job, decorate_mound.bind(col, key))
	col["nurses"] = 0
	for i in (14 if col.get("great", false) else 6):
		m.content.spawn_later(job, spawn_termite.bind(col, "soldier"))
	for i in 6:
		m.content.spawn_later(job, spawn_termite.bind(col, "worker"))

func decorate_mound(col: Dictionary, key: Vector2i) -> void:
	if m.stream.region_nodes.has(key):   # not if the region was unloaded in the meantime
		MoundLife.decorate(col, m.stream.region_nodes[key], m.world)

func spawn_termite(col: Dictionary, kind: String) -> void:
	if col["dead"]:
		return
	var key := m.stream.region_key(float(col["x"]), float(col["z"]))
	if not m.stream.region_nodes.has(key):
		return
	var rn := m.stream.region_node(key)
	var c: Crawler
	var pos: Vector3
	if kind == "soldier":
		var s := TermiteSoldier.new()
		s.colony = col
		var posts: Array = col["posts"]
		# Posts are kept in a fixed order (mound_defense.gd), so the same mound is always guarded the same way.
		var slot := MoundDefense.next_post(col)
		s.post = slot[0]
		s.post_slot = slot[1]
		s.royal = MoundDefense.is_royal_post(col, s.post)
		pos = posts[s.post]
		col["soldiers"] = int(col["soldiers"]) + 1
		c = s
	else:
		var w := TermiteWorker.new()
		w.colony = col
		w.wander_min = float(col["R"]) + 6.0
		w.wander_radius = 45.0
		# About half the workers are nurses who stay inside; the rest forage outside.
		w.nurse = int(col.get("nurses", 0)) * 2 < int(col["workers"]) + 1
		if w.nurse:
			col["nurses"] = int(col.get("nurses", 0)) + 1
			w.tree_exiting.connect(func(): col["nurses"] = maxi(0, int(col.get("nurses", 1)) - 1))
			pos = MoundLife.larder_spot(col)
		else:
			pos = col["entrance_in"]
		col["workers"] = int(col["workers"]) + 1
		c = w
	c.ant = m.ant
	c.queen_getter = func(): return null
	c.ground_at = m.terrain.ground_height
	c.is_loaded = m.stream.ground_ready
	c.home = pos if kind == "soldier" else Vector3(col["center"])
	c.died.connect(_on_creature_died)
	rn.add_child(c)
	c.global_position = pos + Vector3(randf_range(-1.0, 1.0), 0.6, randf_range(-1.0, 1.0))
	if c is TermiteSoldier and not (c as TermiteSoldier).royal and MoundDefense.alarmed(col) \
			and MoundDefense.hunters_alive(col) < MoundDefense.RESPONDERS:
		MoundDefense.enlist(col, c)   # laid during the alarm: it makes up the hunters' numbers

func colony_destroyed(col: Dictionary) -> void:
	if col["dead"]:
		return
	col["alive"] = false
	col["dead"] = true
	m.progression.colony_destroyed(col)
	m.show_message("The termite queen is dead. The colony is finished!")
	# Everything the workers stored spills out of the royal cell, plus a reward of sugar.
	var qp: Vector3 = col["queen_pos"]
	var stock: Dictionary = col["stock"]
	stock["sugar"] = int(stock.get("sugar", 0)) + 6
	for k in stock:
		var left := int(stock[k])
		while left > 0:
			var n := mini(left, 4)
			left -= n
			var p := Pickup.new()
			p.kind = k
			p.amount = n
			m.add_child(p)
			p.global_position = qp + Vector3(randf_range(-2.0, 2.0), 2.0, randf_range(-2.0, 2.0))
		stock[k] = 0
	# Queue every loaded chunk of the mound to turn grey.
	var center: Vector3 = col["center"]
	var reach := float(col["R"]) + 30.0
	var lo := Vector2i(floori((center.x - reach) / Chunk.SIZE), floori((center.z - reach) / Chunk.SIZE))
	var hi := Vector2i(floori((center.x + reach) / Chunk.SIZE), floori((center.z + reach) / Chunk.SIZE))
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			for cy in range(Main.CY_MIN, Main.HEIGHT_CHUNKS):
				var cp := Vector3i(cx, cy, cz)
				if m.world.chunks.has(cp):
					grey_jobs.append(cp)

func process_grey() -> void:
	var n := 0
	while not grey_jobs.is_empty() and n < GREY_CHUNKS_PER_FRAME:
		var cp: Vector3i = grey_jobs.pop_front()
		var ch: Chunk = m.world.get_chunk(cp)
		if ch == null:
			continue
		var changed := false
		for lx in Chunk.SIZE:
			for ly in Chunk.SIZE:
				for lz in Chunk.SIZE:
					if ch.get_material(lx, ly, lz) == Blocks.MOUND:
						ch.set_voxel(lx, ly, lz, ch.get_density(lx, ly, lz), Blocks.DEAD_MOUND)
						changed = true
		n += 1
		if changed:
			m.save.note_edited(cp)   # so the grey colour is kept in your save
			m.stream.queue_remesh([cp], Vector3(cp * Chunk.SIZE))

# ---------- Tunnel worms ----------
# While you dig deep underground, the rock sometimes bursts open and a worm lunges out. At most one
# at a time, with a long rest after each, never near a termite mound, and never near the surface.

const WORM_CHANCE := 0.004          # chance per dig stroke (holding the button digs about 7 strokes a second)
const WORM_COOLDOWN := 90.0         # seconds before another can ambush you
const WORM_MIN_DEPTH := 10.0        # only this far below the surface
const WORM_MAX_ALIVE := 1
const WORM_BOSS_CHANCE := 0.1      # one ambush in ten is the Elder Tunnel Worm
const WORM_GRACE := 60.0            # none in your first minute of play

var next_worm_time := WORM_GRACE

func now_seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

func worms_alive() -> int:
	var n := 0
	for c in Registry.of("creatures"):
		if c is TunnelWorm:
			n += 1
	return n

# Called after every dig stroke with the middle of the new hole.
func maybe_worm(point: Vector3) -> void:
	if now_seconds() < next_worm_time or randf() > WORM_CHANCE:
		return
	if worms_alive() >= WORM_MAX_ALIVE or m.atmos.openness > 0.5:
		return
	if point.y > m.terrain.ground_height(point.x, point.z) - WORM_MIN_DEPTH:
		return
	var mound := m.terrain.mound_near(point.x, point.z)
	if not mound.is_empty() and Vector2(point.x - float(mound["x"]), point.z - float(mound["z"])).length() < float(mound["R"]) + 30.0:
		return
	spawn_worm(point, randf() < WORM_BOSS_CHANCE)

func spawn_worm(pos: Vector3, boss: bool = false) -> void:
	next_worm_time = now_seconds() + WORM_COOLDOWN
	var w := TunnelWorm.new()
	w.ant = m.ant
	w.queen_getter = func(): return m.queen
	w.ground_at = m.terrain.ground_height
	w.is_loaded = m.stream.ground_ready
	w.home = pos
	w.died.connect(_on_creature_died)
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(w)
	w.global_position = pos + Vector3(0, 0.4, 0)
	burst_dust(pos)
	if boss:
		w.make_boss("Elder Tunnel Worm", 1.9, 6.0, 1.6, 0.5)
		w.collapse_requested.connect(_on_worm_collapse)
		m.show_message("The ground shudders. Something huge breaks out of the rock!")
	else:
		m.show_message("The rock bursts open. A tunnel worm lunges out!")

# A puff of rock dust where the worm breaks out.
func burst_dust(pos: Vector3) -> void:
	Effects.impact(m, pos, 2.2, Color(0.5, 0.43, 0.36))

# ---------- Bosses ----------
# A boss is a big, tough version of a creature that sits where a normal one would. When you get
# close its health bar appears at the bottom of the screen. It drops a lot of loot and never returns.

const BOSS_ENGAGE_RANGE := 40.0
const BOSS_KINDS := ["spider", "beetle", "centipede", "mantis"]
const OrchidEmpress := preload("res://creatures/orchid_empress.gd")
# Creatures only move and think near you (Main.ACTIVE_COLS, about 64 units): farther off, their region sleeps. But a
# boss fights you from farther than that (they give up at 70) and belongs to the region it was born in, so walking
# away mid-fight froze it where it was, even in mid-air, until you came back. A boss now runs on its own while you
# are close enough to be fighting it, and finishes any move it is in the middle of (keep_awake).
const BOSS_AWAKE := 100.0        # a boss keeps going while you are this close...
const BOSS_AWAKE_BUSY := 130.0   # ...and finishes a move it is in the middle of out to here (the ground is solid this far)

var current_boss: Creature = null

# ---------- Nothing else joins a boss fight ----------
# While you fight a boss, every other creature near it (and near you) slips away into shelter, so a beetle or a spider
# cannot wander in and spoil the fight. They come back out once the boss is beaten, or once you leave the fight.
# The boss's own brood, a night raid on your colony and the nest queens stay as they are.
const ARENA_CLEAR := 55.0
var held: Array = []
var hold_timer := 0.0

func hold_arena(delta: float) -> void:
	hold_timer -= delta
	if hold_timer > 0.0:
		return
	hold_timer = 0.5
	var boss := current_boss
	if boss == null or not is_instance_valid(boss) or boss.health <= 0.0 or boss.dying >= 0.0:
		release_arena()
		return
	var near: Array = Registry.nearby("creatures", boss.global_position, ARENA_CLEAR)
	near.append_array(Registry.nearby("creatures", m.ant.global_position, ARENA_CLEAR * 0.6))
	for c in near:
		if not is_instance_valid(c):
			continue
		var cr := c as Creature
		if cr == null or cr.held_for_boss or cr.is_boss or cr.is_minion or cr.ridden \
				or cr.is_raider() or cr is TermiteQueen or cr is RedQueen or cr.health <= 0.0:
			continue
		var was_out := cr.active
		cr.set_active(false, walks_home(cr))   # walks off to shelter and fades away (fish just slip away)
		cr.held_wants = was_out
		cr.held_for_boss = true
		held.append(cr)

# Whether it can walk itself into shelter and back out (the others just vanish and reappear).
func walks_home(cr: Creature) -> bool:
	return cr is Crawler or cr is Spider or cr is Dragonfly or cr is Firefly

func release_arena() -> void:
	for c in held:
		if not is_instance_valid(c):
			continue   # it was freed while sheltering (despawned, eaten): check before the cast, a freed object cannot be cast
		var cr := c as Creature
		if cr == null:
			continue
		cr.held_for_boss = false
		if cr.held_wants:
			cr.set_active(true, walks_home(cr))   # back out of shelter
	held.clear()

# Spawns a boss of the given kind ("spider", "beetle", "centipede", "mantis", "scorpion").
func spawn_boss(kind: String, pos: Vector3) -> void:
	var c: Creature = null
	match kind:
		"spider":
			c = spawn_spider(pos, false, true)
			c.make_boss("Broodmother Spider", 2.6, 7.0, 1.7)
			c.boss_loot = 60
			(c as Spider).summon_requested.connect(_on_brood_summoned)
		"beetle":
			c = spawn_beetle(pos, false)
			c.make_boss("Ironback Beetle", 2.4, 5.0, 1.8, -0.35)
		"centipede":
			c = spawn_centipede(pos, false)
			c.make_boss("Elder Centipede", 2.4, 7.0, 1.7, 0.55)
		"scorpion":
			c = spawn_scorpion(pos)
			c.make_boss("Sand Scorpion", 2.6, 8.0, 1.7)
			c.boss_loot = 60
		"mantis":
			var empress := OrchidEmpress.new()
			empress.molting.connect(_on_empress_molting)
			c = spawn_tundra(empress, pos)
			c.make_boss("Orchid Empress", OrchidEmpress.BOSS_SIZE, 7.0, 1.7)
			c.boss_loot = 60
	if c != null:
		c.set_active(true)   # a boss is always out, day or night

func drop_boss_loot(c: Creature, kind: String) -> void:
	if kind == "":
		kind = "sugar"
	var piles := maxi(1, ceili(float(c.boss_loot) / 10.0))
	for i in piles:
		var p := Pickup.new()
		p.kind = kind
		p.amount = 10
		m.add_child(p)
		p.global_position = c.global_position + Vector3(randf_range(-1.5, 1.5), 1.0, randf_range(-1.5, 1.5))
	m.show_message("BOSS DEFEATED: " + c.boss_name)

# Called every frame: shows the bar of the nearest boss that is close enough, and keeps the bosses you are fighting
# awake.
func update_boss(delta: float) -> void:
	var best: Creature = null
	var best_d := BOSS_ENGAGE_RANGE
	for c in Registry.of("creatures"):
		var cr := c as Creature
		if not cr.is_boss:
			continue
		var d := cr.global_position.distance_to(m.ant.global_position)
		keep_awake(cr, d)
		if not cr.active:
			continue
		if d < best_d:
			best_d = d
			best = cr
	if best != current_boss and best != null:
		m.show_message("BOSS: " + best.boss_name)
		if not best.intro_done:
			best.intro_done = true
			m.ant.focus_on(best, 1.8)   # the camera swings to the boss the first time you come near
	current_boss = best
	m.ui.update_boss_bar(delta, best)
	hold_arena(delta)

# A boss `d` units from you runs even where its region has gone to sleep, while you are close enough to be fighting
# it (BOSS_AWAKE) or it is in the middle of a move: in the air, or with a warning ring on show (BOSS_AWAKE_BUSY).
# Otherwise it sleeps with its region again. Only while its region is showing, so a boss never fights you unseen.
func keep_awake(boss: Creature, d: float) -> void:
	if boss.dying >= 0.0 or boss.get("dead") == true:
		return   # a dying creature already runs on its own until it is gone
	var busy: bool = boss.get("ghost") == true or (boss.ring != null and boss.ring.visible)
	var awake := boss.is_visible_in_tree() and (d < BOSS_AWAKE or (busy and d < BOSS_AWAKE_BUSY))
	var mode := Node.PROCESS_MODE_PAUSABLE if awake else Node.PROCESS_MODE_INHERIT
	if boss.process_mode != mode:
		boss.process_mode = mode

# The Broodmother calls her young: smaller, weaker spiders that attack you at once.
func _on_brood_summoned(boss: Spider, count: int) -> void:
	m.show_message("The Broodmother calls her brood!")
	for i in count:
		var a := TAU * float(i) / float(count) + randf() * 0.4
		var p := boss.global_position + Vector3(cos(a) * 4.5, 0.5, sin(a) * 4.5)
		p.y = m.terrain.ground_height(p.x, p.z) + 0.5
		var s := spawn_spider(p, false) as Spider   # only the Broodmother has a crown
		s.is_minion = true
		s.nocturnal = false
		s.max_health = 40.0
		s.health = 40.0
		s.size = 0.65
		s.body_root.scale = Vector3.ONE * 0.65
		s.set_active(true)
		s.state = Spider.State.CHASE
		boss.brood.append(s)

# The Orchid Empress molts halfway through her fight: the camera turns to watch her come out of her old skin.
func _on_empress_molting(empress: Node3D) -> void:
	m.show_message("The Orchid Empress is molting! Her old skin splits...")
	m.ant.focus_on(empress, 3.0)

# The Elder Tunnel Worm bursts up and shakes the tunnel roof loose near you (underground only).
func _on_worm_collapse(point: Vector3) -> void:
	if m.atmos.openness > 0.5:
		return
	var a := randf() * TAU
	var spot := point + Vector3(cos(a) * 7.0, 3.5, sin(a) * 7.0)   # beside and above you, never on you
	var dirty := m.world.fill_sphere(spot, 3.2)
	if dirty.is_empty():
		return
	m.stream.mark_edited(dirty)
	m.stream.queue_remesh(dirty, spot)
	m.content.wake_pickups(spot, 4.2)
	m.water.mark_water_dirty(spot, 4.2)
	m.show_message("The burst shakes the roof loose. Rock falls nearby!")
