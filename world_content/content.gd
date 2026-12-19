class_name Content
extends Node3D

const LogMaker := preload("res://world_content/structures/log_maker.gd")
const MeshCollision := preload("res://world_content/structures/static_mesh_collision.gd")

# Everything that decorates the ground: trees, boulders, grass, flowers, resources, creatures,
# and what lives in the caves. It is built one 32 x 32 region at a time as the ground appears.
# main.gd owns the world and the streaming; this script asks it for what it needs.

var m: Main
var world: World
var terrain: Terrain
var water: Water

func setup(main: Main) -> void:
	m = main
	world = main.world
	terrain = main.terrain
	water = main.water

var region_job := {}
var region_sites := {}    # region -> its resource site numbers, so they come back the same
var bark_mat: StandardMaterial3D
var grass_mat_shared: ShaderMaterial
var blade_mesh_shared: ArrayMesh
var pebble_mesh_shared: SphereMesh
var landmark_mat: StandardMaterial3D
var flora_mats := {}   # species id -> shared material
var pebble_mat_shared: ShaderMaterial
var grass_density_noise: FastNoiseLite
var meadow_flora_noise: FastNoiseLite
var pickup_sites := []   # each: {pos, kind}
var lake_sites_made := {}   # regions whose lake-bed shells already have sites
# ---------- Cave contents ----------
# Once a column's deep ground exists, look for cave floors in it and furnish them:
# glowing mushroom patches (which also drop Glow) and crystal clusters (more of them the deeper you go).
const RELIC_CHANCE := 0.002   # chance a region holds a relic (never in the forest)
var relics_taken := {}        # region key -> true once its relic was collected, so it never comes back
var guardians_beaten := {}    # region key -> true once the boss guarding its relic was beaten (it never comes back)
var guarded_relics := {}      # region key -> the relic Pickup still sealed by its guardian, while it is loaded

var cave_decor: Array = []   # mushroom patches stuck to cave surfaces, so they can drop away when the ground is dug

func spawn_cave_contents(col: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(col) ^ 90210
	var x0 := col.x * Chunk.SIZE
	var z0 := col.y * Chunk.SIZE
	var top_guess := int(terrain.base_height(float(x0 + 8), float(z0 + 8))) - 10
	var bottom := int(World.BEDROCK_Y) + 3
	if top_guess <= bottom + 4:
		return
	var placed := 0
	for attempt in 14:
		if placed >= 6:
			break
		var x := x0 + rng.randi_range(1, Chunk.SIZE - 2)
		var z := z0 + rng.randi_range(1, Chunk.SIZE - 2)
		var top := int(terrain.ground_height(float(x), float(z))) - 8
		var y := top
		var spot := -9999
		var air_run := 0
		while y > bottom:
			if world.get_density(x, y, z) <= 0.0:
				air_run += 1
			else:
				if air_run >= 3:
					spot = y + 1
					break
				air_run = 0
			y -= 1
		if spot == -9999:
			continue
		var cy := floori(float(spot) / float(Chunk.SIZE))
		var cpos := Vector3i(col.x, cy, col.y)
		if not terrain.pockets_near_chunk(cpos).is_empty():
			continue   # an underground pool is here
		var mound := terrain.mounds_near_chunk(cpos)
		if not (mound.get("cones", []) as Array).is_empty() or not (mound.get("prims", []) as Array).is_empty():
			continue   # keep the termite mounds as they are
		# Pick a surface of the cave: the floor, a wall or the ceiling.
		var origin := Vector3(float(x) + 0.5, float(spot) + 1.5, float(z) + 0.5)
		var dir := Vector3.DOWN
		var kind_roll := rng.randf()
		if kind_roll < 0.45:
			var ang := rng.randf() * TAU
			dir = Vector3(cos(ang), 0.0, sin(ang))
		elif kind_roll < 0.58:
			dir = Vector3.UP
		var hit := cave_surface_hit(origin, dir)
		if not hit["ok"] and dir != Vector3.DOWN:
			dir = Vector3.DOWN
			hit = cave_surface_hit(origin, dir)
		if not hit["ok"]:
			continue
		var pos: Vector3 = hit["pos"]
		if not roofed(pos):
			continue   # open to the sky (a cave mouth, a ravine): crystals and glow mushrooms are for the dark only
		var nrm := cave_surface_normal(pos)
		var surf_basis := basis_from_up(nrm)
		var depth_t := clampf(float(top - spot) / 60.0, 0.0, 1.0)
		var roll := rng.randf()
		if roll < 0.28 + 0.3 * depth_t:
			var p := Pickup.new()
			p.kind = "crystal"
			p.amount = rng.randi_range(3, 8)
			p.home = pos + nrm * 0.3
			p.freeze = true
			m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(p)
			p.global_transform = Transform3D(surf_basis, pos + nrm * 0.05)
			placed += 1
		elif roll < 0.85:
			add_glow_shrooms(pos, nrm, surf_basis, rng)
			placed += 1

# Rock or earth overhead (within ROOF_REACH, straight up from just off the surface): somewhere underground, not out
# under the sky where a cave opens up.
const ROOF_REACH := 40
func roofed(pos: Vector3) -> bool:
	if pos.y > terrain.ground_height(pos.x, pos.z) - 3.0:
		return false
	var x := floori(pos.x)
	var z := floori(pos.z)
	var y0 := floori(pos.y) + 2
	for dy in ROOF_REACH:
		if world.get_density(x, y0 + dy, z) > 0.0:
			return true
	return false

# Walks from open air in a direction until it meets solid ground, then pins down the exact surface.
func cave_surface_hit(origin: Vector3, dir: Vector3) -> Dictionary:
	var prev := origin
	var t := 0.5
	while t <= 12.0:
		var p := origin + dir * t
		if world.sample_density(p) > 0.0:
			var lo := prev
			var hi := p
			for i in 6:
				var mid := (lo + hi) * 0.5
				if world.sample_density(mid) > 0.0:
					hi = mid
				else:
					lo = mid
			return {"ok": true, "pos": lo}
		prev = p
		t += 0.5
	return {"ok": false}

# Which way the surface faces: away from the solid ground.
func cave_surface_normal(p: Vector3) -> Vector3:
	var e := 0.6
	var g := Vector3(
		world.sample_density(p + Vector3(e, 0, 0)) - world.sample_density(p - Vector3(e, 0, 0)),
		world.sample_density(p + Vector3(0, e, 0)) - world.sample_density(p - Vector3(0, e, 0)),
		world.sample_density(p + Vector3(0, 0, e)) - world.sample_density(p - Vector3(0, 0, e)))
	if g.length() < 0.001:
		return Vector3.UP
	return (-g).normalized()

# A rotation whose up direction is the given surface normal.
func basis_from_up(n: Vector3) -> Basis:
	var x := Vector3.RIGHT if absf(n.dot(Vector3.UP)) > 0.99 else Vector3.UP.cross(n).normalized()
	var z := x.cross(n).normalized()
	return Basis(x, n, z)

const CAVE_SEE := 45.0
func add_glow_shrooms(pos: Vector3, nrm: Vector3, surf_basis: Basis, rng: RandomNumberGenerator) -> void:
	var node := Node3D.new()
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(node)
	node.global_transform = Transform3D(surf_basis, pos + nrm * 0.03)
	cave_decor.append(node)
	GlowShrooms.cluster(node, surf_basis.inverse() * Vector3.UP, rng)   # a clump of glowing mushrooms: see glow_shrooms.gd
	# Two dozen caps and stems as a couple of meshes (mesh_merge.gd), and not drawn past CAVE_SEE: they are in caves,
	# out of sight behind the rock from farther than that (the graphics card would draw them anyway).
	MeshMerge.flatten(node)
	for ch in node.get_children():
		if ch is GeometryInstance3D:
			(ch as GeometryInstance3D).visibility_range_end = CAVE_SEE
			(ch as GeometryInstance3D).visibility_range_end_margin = 5.0
	if rng.randf() < 0.5:
		var light := OmniLight3D.new()
		light.light_color = GlowShrooms.LIGHT
		light.light_energy = 0.25
		light.omni_range = 5.0
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 35.0
		light.distance_fade_length = 15.0
		light.position = Vector3(0, 0.5, 0)
		node.add_child(light)
	# Glow to gather, sitting among the mushrooms.
	var g := Pickup.new()
	g.kind = "glow"
	g.amount = rng.randi_range(2, 5)
	g.home = pos + nrm * 0.4
	g.freeze = true
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(g)   # not a child of the mushrooms, so it survives if they are dug away
	g.global_position = node.global_transform * Vector3(0.5, 0.3, 0.4)

# ---------- Trees and boulders ----------
# Trees are enormous at ant scale: towering trunks you can climb, with a canopy far overhead.
# Boulders are solid rock. The ground around both is too hard to dig, so nothing is left floating.

const FOG_CLEAR_UNTIL := 40.0   # distance fog: nothing is hazy up to here...
const FOG_FULL_AT := 600.0      # ...and everything is fully hazy here, at the far edge of the distant land
const FOG_DENSITY := 0.007   # lower = clearer view, but the edge of the loaded world shows more (0.016 was the old value)

var grain_albedo: NoiseTexture2D
var grain_normal: NoiseTexture2D

func add_obstacle(o: Dictionary) -> void:
	var pos: Vector3 = o["pos"]
	var key := m.stream.region_key(pos.x, pos.z)
	if not m.stream.obstacles_by_region.has(key):
		m.stream.obstacles_by_region[key] = []
	m.stream.obstacles_by_region[key].append(o)
	# Run ahead fast and the land can be built round you: a tree can grow up right where you stand. If this one has,
	# the ant is moved out to the nearest clear spot (main.gd free_ant), once its collision is in place.
	if not m.loading and is_instance_valid(m.ant):
		var a := m.ant.global_position
		if Vector2(a.x - pos.x, a.z - pos.z).length() < float(o["radius"]) + 0.4 and a.y < pos.y + 6.0 and a.y > pos.y - 1.5:
			m.free_ant()

# The trees and boulders in this region and the eight around it.
func obstacles_near(x: float, z: float) -> Array:
	var key := m.stream.region_key(x, z)
	var out := []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := key + Vector2i(dx, dz)
			if m.stream.obstacles_by_region.has(k):
				out.append_array(m.stream.obstacles_by_region[k])
	return out

func near_obstacle(x: float, z: float, margin: float = 1.5) -> bool:
	if terrain.near_mound(x, z, margin) or terrain.cabin_near(x, z, margin) or terrain.farm_near(x, z, margin):
		return true
	var key := m.stream.region_key(x, z)
	for sx in range(-1, 2):   # a relic's shrine (shrine_at) keeps its ground clear
		for sz in range(-1, 2):
			var sh = shrine_at(key + Vector2i(sx, sz))
			if sh != null and Vector2(x - sh.x, z - sh.y).length() < sh.z + margin:
				return true
	var candidate := terrain.antlion_candidate(key)
	if candidate != Vector2.INF and candidate.distance_to(Vector2(x, z)) < Terrain.ANTLION_RADIUS + margin and terrain.antlion_site(key) != Vector2.INF:
		return true
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var nearby := key + Vector2i(dx, dz)
			if not m.stream.obstacles_by_region.has(nearby):
				continue
			for o in m.stream.obstacles_by_region[nearby]:
				var op: Vector3 = o["pos"]
				if Vector2(x - op.x, z - op.z).length() < float(o["radius"]) + margin:
					return true
	return false

# A rough, grainy material projected from all sides. uv_scale stretches the grain along an axis.
func make_grain_material(color: Color, uv_scale: Vector3, bump: float) -> StandardMaterial3D:
	color = Look.mute(color)
	if grain_albedo == null:
		var grain := FastNoiseLite.new()
		grain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		grain.frequency = 0.08
		grain.fractal_octaves = 4
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.6, 0.6, 0.6))
		ramp.set_color(1, Color(1, 1, 1))
		grain_albedo = NoiseTexture2D.new()
		grain_albedo.noise = grain
		grain_albedo.seamless = true
		grain_albedo.width = 256
		grain_albedo.height = 256
		grain_albedo.color_ramp = ramp
		grain_normal = NoiseTexture2D.new()
		grain_normal.noise = grain
		grain_normal.seamless = true
		grain_normal.as_normal_map = true
		grain_normal.bump_strength = 6.0
		grain_normal.width = 256
		grain_normal.height = 256
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = grain_albedo
	mat.normal_enabled = true
	mat.normal_texture = grain_normal
	mat.normal_scale = bump
	mat.roughness = 1.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = uv_scale
	return mat

# (Trees and boulders are placed per region. See the region content section.)

# What grows at a site depends on the biome: forest trees, willows in the swamp, flat-topped
# acacias on the savanna, cacti in the desert, bare dead trees and pines in the cold and the hills.
func add_plant(x: float, z: float, rng: RandomNumberGenerator, biome: int, bark: StandardMaterial3D) -> void:
	if Woodlands.plant(self, x, z, rng, biome):
		return   # this patch is a different kind of woodland: birch, maple, cypress, baobab... (woodlands.gd)
	match biome:
		Main.SWAMP:
			Woodlands.swamp_tree(self, x, z, rng, "cypress")   # bald cypress, willows on the banks (woodlands.gd)
		Main.SAVANNA:
			add_acacia(x, z, rng)
		Main.DESERT:
			add_cactus(x, z, rng)
		Main.TUNDRA:
			if rng.randf() < 0.92:
				add_dead_tree(x, z, rng)   # bare winter trees
			else:
				add_pine(x, z, rng, Color(0.60, 0.76, 0.74))   # the odd frosted pine
		Main.HIGHLANDS:
			add_pine(x, z, rng, Color(0.08, 0.28, 0.14))
		Main.PLAINS:
			# Open grassland: a lone tree now and then, otherwise a few low bushes.
			if rng.randf() < 0.12:
				add_round_tree(x, z, rng, bark)
			else:
				add_shrub(x, z, rng)
				if rng.randf() < 0.5:
					add_shrub(x + rng.randf_range(-3.0, 3.0), z + rng.randf_range(-3.0, 3.0), rng)
		_:
			if rng.randf() < 0.65:
				add_spruce(x, z, rng)
			else:
				add_round_tree(x, z, rng, bark)

# A static body for a plant, sunk slightly so it never floats.
func new_plant_body(x: float, z: float, burns: bool = true, burn_r: float = 2.5) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	m.stream.region_node(m.stream.region_key(x, z)).add_child(body)
	body.global_position = Vector3(x, terrain.ground_height(x, z) - 1.0, z)
	body.set_meta("climbable", true)   # beetles, spiders and termites can climb it
	if burns:
		body.set_meta("burn_r", burn_r)
		Registry.add(body, "plants")   # fire can catch it
	m.cover.check_plant(body, x, z)   # burnt or pulled up earlier? (ground_cover.gd)
	return body

func plant_mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat

# Scenery fades out smoothly toward the edge of the drawn world instead of appearing suddenly.
func fade_far(mi: MeshInstance3D) -> void:
	mi.visibility_range_end = Main.tree_fade_end
	mi.visibility_range_end_margin = 12.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

# sway > 0 makes the part move in the wind (leaves, needles, bushes); 0 keeps it rigid (trunks, branches).
func plant_part(body: Node3D, mesh: Mesh, color: Color, pos: Vector3, orient: Basis = Basis.IDENTITY, sway: float = 0.0) -> MeshInstance3D:
	color = Look.mute(color)   # natural, earthy tones (look.gd)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = PlantSway.leaf_material(color, mesh, sway) if sway > 0.0 else plant_mat(color)
	mi.transform = Transform3D(orient, pos)
	fade_far(mi)
	body.add_child(mi)
	return mi

func cylinder_mesh(top: float, bottom: float, height: float, segments: int = 10) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 1
	return cm

func sphere_mesh() -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 12
	sm.rings = 6
	return sm

func trunk_collision(body: Node3D, mesh: CylinderMesh, pos: Vector3) -> void:
	var col := CollisionShape3D.new()
	col.shape = mesh.create_convex_shape(true, true)
	col.position = pos
	body.add_child(col)

# Desert: a saguaro with deep ribs, curved arms, spine tufts and flowers. A few are built once (cactus_maker.gd)
# and every cactus reuses one, turned a random way.
func add_cactus(x: float, z: float, rng: RandomNumberGenerator) -> void:
	var v: Dictionary
	if CactusMaker.cache.size() < CactusMaker.VARIANTS:
		v = CactusMaker.make(rng)
		CactusMaker.cache.append(v)
	else:
		v = CactusMaker.cache[rng.randi() % CactusMaker.cache.size()]
	var body := new_plant_body(x, z, false)   # a cactus is too wet to burn
	body.rotation.y = rng.randf() * TAU
	var mi := MeshInstance3D.new()
	mi.mesh = v["body"]
	mi.material_override = CactusMaker.body_material()
	fade_far(mi)
	body.add_child(mi)
	var sp := MeshInstance3D.new()
	sp.mesh = v["spines"]
	sp.material_override = CactusMaker.spine_material()
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fade_far(sp)
	body.add_child(sp)
	MeshCollision.add(body, mi.mesh, mi.transform)
	add_obstacle({"pos": Vector3(x, terrain.ground_height(x, z), z), "radius": float(v["reach"])})

# Savanna: an acacia with a thin, curving trunk and a wide, layered, flat-topped canopy.
func add_acacia(x: float, z: float, rng: RandomNumberGenerator) -> void:
	Trees.place(self, x, z, rng, "acacia")
	# Shrubs often grow in the tree's shade.
	if rng.randf() < 0.35:
		for i in rng.randi_range(1, 2):
			var ang := rng.randf() * TAU
			var d := rng.randf_range(4.0, 9.0)
			add_shrub(x + cos(ang) * d, z + sin(ang) * d, rng)

# A low, dark green bush made of a few overlapping lumps. Decoration only: you walk through it.
func add_shrub(x: float, z: float, rng: RandomNumberGenerator, planted: bool = false) -> Node3D:
	if not planted and (terrain.near_pool(x, z, 1.6) or near_obstacle(x, z, 1.5)):
		return null
	var root := Node3D.new()
	m.stream.region_node(m.stream.region_key(x, z)).add_child(root)
	root.global_position = Vector3(x, terrain.ground_height(x, z) - 0.3, z)
	root.set_meta("burn_r", 2.2)
	Registry.add(root, "plants")
	m.cover.check_plant(root, x, z)
	# The same leaf-card bush as the hedge bush in flora.gd, a little bigger or smaller and turned a random way.
	var mi := MeshInstance3D.new()
	mi.mesh = Flora.get_mesh(27)
	mi.material_override = shrub_material()
	var shrub_scale := rng.randf_range(0.9, 1.35)
	mi.scale = Vector3.ONE * shrub_scale
	root.set_meta("bush_r", 1.7 * shrub_scale)   # you can hide inside it (hiding.gd)
	Registry.add(root, "bushes")
	mi.rotation.y = rng.randf() * TAU
	mi.set_meta("leafy", true)   # fire hides it when it burns (plant_burn.gd)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fade_far(mi)
	root.add_child(mi)
	root.set_meta("seed_kind", "shrub")   # pulled up, it gives a bush seed (planting.gd)
	return root

static var shrub_mat: ShaderMaterial
func shrub_material() -> ShaderMaterial:
	if shrub_mat == null:
		shrub_mat = FoliageCards.bush_material(0.0, 0.0)
	return shrub_mat

# Swamp: a short, dark, drooping willow with hanging vines.
func add_willow(x: float, z: float, rng: RandomNumberGenerator) -> void:
	Trees.place(self, x, z, rng, "willow")

# Tundra: a bare, dead tree with crooked branches and no leaves.
func add_dead_tree(x: float, z: float, rng: RandomNumberGenerator) -> void:
	Trees.place(self, x, z, rng, "dead")

# Highlands and tundra: a tall pine made of stacked cones.
func add_pine(x: float, z: float, rng: RandomNumberGenerator, leaf: Color) -> void:
	Trees.place(self, x, z, rng, "pine", leaf)   # see trees.gd

# A tall forest spruce: a thin trunk and many stacked, narrowing skirts of needles that droop at the tips.
func add_spruce(x: float, z: float, rng: RandomNumberGenerator, age := 1.0) -> void:
	Trees.place(self, x, z, rng, "spruce", Color.WHITE, age)

# Oaks have a wide crown, so each one keeps this far from the next oak. Otherwise the branches run into each other.
const OAK_SPACING := 34.0
var oak_grid := {}   # 40-unit squares -> the oak positions inside them

func oak_too_close(x: float, z: float) -> bool:
	var cx := floori(x / 40.0)
	var cz := floori(z / 40.0)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Array = oak_grid.get(Vector2i(cx + dx, cz + dz), [])
			for q: Vector2 in list:
				var d := q.distance_to(Vector2(x, z))
				if d > 0.5 and d < OAK_SPACING:   # (an oak at the very same spot is this tree being rebuilt)
					return true
	return false

func add_round_tree(x: float, z: float, rng: RandomNumberGenerator, _bark: StandardMaterial3D, age := 1.0) -> void:
	if age < 0.8:
		Trees.place(self, x, z, rng, "oak", Color.WHITE, age)   # a young oak: its small crown fits between the big ones
		return
	if oak_too_close(x, z):
		return
	var key := Vector2i(floori(x / 40.0), floori(z / 40.0))
	if not oak_grid.has(key):
		oak_grid[key] = []
	var known: Array = oak_grid[key]
	if not known.has(Vector2(x, z)):
		known.append(Vector2(x, z))
	Trees.place(self, x, z, rng, "oak")   # see trees.gd and oak_tree.gd

func add_rock(x: float, z: float, r: float, rng: RandomNumberGenerator, biome: int = 0) -> void:
	var rock := RockMaker.pick(r, rng)   # an angular chunk of broken stone; see rock_maker.gd
	var g := rng.randf_range(0.6, 0.8)   # light enough to read as stone, not as black glass
	var tint := Color(g, g * rng.randf_range(0.95, 1.0), g * rng.randf_range(0.88, 0.98))
	var bt: Color = Main.ROCK_TINT[biome]
	tint = Color(minf(tint.r * bt.r, 1.0), minf(tint.g * bt.g, 1.0), minf(tint.b * bt.b, 1.0))
	var mat := make_rock_material(tint, biome, rng)   # stone, weathered the way this biome weathers it: see ROCK_SHADER

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("sun_rock", true)   # stone holds the sun's warmth (cold.gd)
	m.stream.region_node(m.stream.region_key(x, z)).add_child(body)
	body.global_position = Vector3(x, terrain.ground_height(x, z) + r * 0.05, z)
	body.rotation = Vector3(rng.randf_range(-0.1, 0.1), rng.randf_range(0.0, TAU), rng.randf_range(-0.1, 0.1))

	var mi := MeshInstance3D.new()
	mi.mesh = rock["mesh"]
	mi.material_override = mat
	fade_far(mi)
	body.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = rock["shape"]
	body.add_child(col)

	add_obstacle({"pos": Vector3(x, terrain.ground_height(x, z), z), "radius": r * 1.1, "kind": "rock"})

# Rock, drawn per pixel, the same stone everywhere but weathered by where it lies:
#   the stone   its own grain of light and dark mineral specks (granite-like in some, fine and even in others),
#               layered bands running through it at the rock's own tilt (strong in desert sandstone, faint in
#               others), fine dark cracks and the odd pale quartz vein, and the rock mesh's own shading
#   the wear    edges and tops bleached paler by sun and rain, a grimy band low down where it meets the ground
#               (sand-scoured in the desert, damp and dark in the swamp)
#   the life    moss on the top and the shady side in the woods, the swamp and the plains, thick and fuzzy-edged;
#               crusts of lichen in round patches (grey-green, and orange and yellow on high ground)
#   the climate snow on every upward face in the tundra; in the desert, on some rocks, desert varnish: a dark
#               brown-black crust on the faces turned to the sky and the sun, chipped in places
const ROCK_SHADER := """
shader_type spatial;
#include "res://visuals/appear.gdshaderinc"
uniform vec3 tint = vec3(0.7);
uniform float speck = 0.5;      // how strongly it is speckled with mineral grains
uniform float strata = 0.3;     // how strongly layered
uniform vec3 strata_axis = vec3(0.1, 1.0, 0.2);
uniform float moss = 0.0;
uniform vec3 moss_col = vec3(0.16, 0.24, 0.07);
uniform float lichen = 0.3;
uniform vec3 lichen_col = vec3(0.62, 0.66, 0.52);
uniform vec3 lichen_col2 = vec3(0.72, 0.5, 0.18);
uniform float snow = 0.0;
uniform float varnish = 0.0;
uniform vec3 foot_col = vec3(0.35, 0.3, 0.24);   // the grime round its foot
uniform float wet_foot = 0.0;
uniform vec3 sun_dir = vec3(0.35, 0.8, -0.45);
varying vec3 lp;
varying vec3 wp;
varying vec3 wn;
varying float base_y;
varying float size;

float h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm(vec3 p) {
	return vn(p) * 0.5 + vn(p * 2.03 + 7.1) * 0.3 + vn(p * 4.1 + 3.3) * 0.2;
}
// Distance to the nearest of a scatter of points: round patches (lichen) and cracks between cells.
vec3 cell(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 9.0;
	float d2 = 9.0;
	float id = 0.0;
	for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 o = vec3(h31(i + g), h31(i + g + 11.0), h31(i + g + 23.0));
		float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; id = h31(i + g + 5.0); } else if (d < d2) { d2 = d; }
	}
	return vec3(d1, d2 - d1, id);
}

void vertex() {
	vec3 radial = normalize(VERTEX + vec3(0.0, 0.2, 0.0));
	NORMAL = normalize(mix(NORMAL, radial, 0.35));
	lp = VERTEX;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	base_y = MODEL_MATRIX[3].y;
	size = length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	appear_dither(FRAGCOORD.xy);
	vec3 p = lp;
	// The stone: the mesh's own shading, the rock's colour, mineral specks and broad mottling.
	float mott = fbm(p * 0.9);
	float fine = vn(p * 5.0) * 0.7 + vn(p * 12.0) * 0.3;
	vec3 stone = COLOR.rgb * tint * (0.84 + 0.32 * mott);
	// Irregular mineral grains fade when they are too small to resolve.
	float mineral = vn(p * 9.0 + 13.0);
	float grain_fade = 1.0 - smoothstep(0.12, 0.45, max(length(dFdx(p * 9.0)), length(dFdy(p * 9.0))));
	float light_grain = smoothstep(0.65, 0.8, mineral);
	float dark_grain = 1.0 - smoothstep(0.2, 0.35, mineral);
	stone *= 1.0 + speck * grain_fade * (0.18 * light_grain - 0.2 * dark_grain) + 0.2 * (fine - 0.5);
	// Layers, at this rock's own tilt, wavering a little.
	float layer_pos = dot(p, normalize(strata_axis)) * 2.2 + fbm(p * 0.6) * 1.4;
	float band = sin(layer_pos * 3.1416) * 0.5 + 0.5;
	float band2 = sin(layer_pos * 7.3) * 0.5 + 0.5;
	stone *= 1.0 + strata * (0.22 * (band - 0.5) + 0.08 * (band2 - 0.5));
	stone = mix(stone, stone * vec3(1.06, 0.98, 0.9), strata * smoothstep(0.6, 0.9, band) * 0.5);
	float groove = strata * smoothstep(0.92, 0.995, band2) * 0.3;
	// Cracks, and now and then a pale vein.
	vec3 c = cell(p * 0.9 + 2.0);
	// Only a few cracks, here and there, not a net all over it.
	float crack = (1.0 - smoothstep(0.0, 0.03, c.y)) * smoothstep(0.62, 0.78, fbm(p * 0.45 + 4.0));
	vec3 c2 = cell(p * 0.5 + 9.0);
	float vein = (1.0 - smoothstep(0.0, 0.025, c2.y)) * step(0.7, c2.z);
	stone = mix(stone, vec3(0.86, 0.84, 0.8) * tint * 1.2, vein * 0.4);
	stone *= 1.0 - crack * 0.28 - groove * 0.18;
	// Weathering: bleached on top and on the edges, grimy round the foot.
	float up = wn.y;
	stone = mix(stone, stone * 1.15 + vec3(0.03), smoothstep(0.4, 0.95, up) * 0.35);
	float foot_line = base_y + 0.25 * size + (fbm(wp * 0.8) - 0.5) * 0.4 * size;
	float foot = 1.0 - smoothstep(foot_line - 0.1 * size, foot_line + 0.35 * size, wp.y);
	stone = mix(stone, stone * 0.55 + foot_col * 0.45, foot * mix(0.45, 0.8, wet_foot));
	vec3 col = stone;
	float h = mott * 0.35 + fine * 0.22 - crack * 0.55 - groove * 0.3;
	float rough = mix(0.9, 0.55, wet_foot * foot);
	// Lichen: round crusty patches, growing on the sides and tops, not down in the grime.
	vec3 lc = cell(p * 1.6 + 31.0);
	float lpatch = 1.0 - smoothstep(0.3, 0.42, lc.x + (vn(p * 9.0) - 0.5) * 0.18);
	float which = lc.z;
	float lich = lpatch * step(1.0 - lichen, which * 0.9 + 0.05) * (1.0 - foot) * smoothstep(-0.4, 0.2, up);
	vec3 lcol = mix(lichen_col, lichen_col2, step(0.6, h31(vec3(which * 91.0))));
	lcol *= 0.85 + 0.3 * vn(p * 22.0);
	col = mix(col, lcol, lich * 0.55);
	h += lich * 0.12;
	// Moss: on the tops and the shady side, deep and fuzzy-edged.
	float shade_side = clamp(-dot(wn, normalize(vec3(sun_dir.x, 0.0, sun_dir.z))) * 0.5 + 0.5, 0.0, 1.0);
	float mreach = moss * (smoothstep(-0.1, 0.7, up) * 0.75 + shade_side * 0.45);
	float mnoise = fbm(wp * 1.1) * 0.8 + fbm(wp * 4.5) * 0.2;
	float m = smoothstep(0.6, 0.8, mreach + (mnoise - 0.5) * 0.8);
	float tufts = fbm(wp * 11.0);
	vec3 mcol = mix(moss_col * 0.75, moss_col * 1.35, tufts) * (0.88 + 0.25 * mnoise);
	col = mix(col, mcol, m * 0.8);
	h = mix(h, 0.5 + tufts * 0.5, m);
	rough = mix(rough, 1.0, m);
	// Desert varnish: dark, faintly glossy, on the faces to the sky and the sun, scoured off low down, chipped.
	if (varnish > 0.0) {
		float face = clamp(dot(wn, normalize(sun_dir)) * 0.5 + up * 0.4 + 0.15, 0.0, 1.0);
		float patch = smoothstep(0.3, 0.7, fbm(wp * 0.25) + (mott - 0.5) * 0.5);
		float cr = clamp(face * (1.0 - foot) * (0.45 + 0.9 * patch), 0.0, 1.0) * varnish;
		cr *= 1.0 - smoothstep(0.74, 0.84, vn(p * 6.0)) * 0.85;
		vec3 thin = stone * vec3(0.72, 0.5, 0.34);
		vec3 thick = mix(vec3(0.2, 0.11, 0.06), vec3(0.08, 0.055, 0.045), fine) * (0.85 + 0.3 * mott);
		col = mix(col, mix(thin, thick, smoothstep(0.3, 0.7, cr)), smoothstep(0.15, 0.45, cr));
		rough = mix(rough, 0.6, smoothstep(0.5, 0.9, cr));
	}
	// Snow on every face that points up, its edge ragged.
	if (snow > 0.0) {
		float s = smoothstep(0.18, 0.42, up + (mott - 0.5) * 0.55 + (fine - 0.5) * 0.2) * snow;
		col = mix(col, vec3(0.78, 0.82, 0.86) * (0.9 + 0.1 * fine), s);
		rough = mix(rough, 0.65, s);
		h = mix(h, 0.4 + fine * 0.1, s);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	AO = 1.0 - crack * 0.3 - foot * 0.2;
	AO_LIGHT_AFFECT = 0.4;
	float bump = 0.13 * (1.0 - smoothstep(12.0, 45.0, length(VERTEX)));
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(abs(det) * NORMAL - bump * grad);
	}
}
"""
var rock_shader: Shader
const DESERT_VARNISH_SHARE := 0.45

# A rock's material: its colour, and how its biome has weathered it (see ROCK_SHADER).
func make_rock_material(tint: Color, biome: int, rng: RandomNumberGenerator) -> ShaderMaterial:
	if rock_shader == null:
		rock_shader = Shader.new()
		rock_shader.code = ROCK_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = rock_shader
	var t := Look.mute(tint)
	var axis := Vector3(rng.randf_range(-0.5, 0.5), 1.0, rng.randf_range(-0.5, 0.5)).normalized()
	var speck := rng.randf_range(0.2, 0.9)
	var strata := rng.randf_range(0.1, 0.5)
	var moss := 0.0
	var lichen := rng.randf_range(0.15, 0.45)
	var lichen2 := Color(0.72, 0.52, 0.2)          # orange-yellow crust
	var moss_c := Color(0.16, 0.24, 0.07)
	var foot := Color(0.33, 0.27, 0.2)
	var wet := 0.0
	match biome:
		Main.FOREST:
			moss = rng.randf_range(0.35, 0.75)
			foot = Color(0.22, 0.17, 0.12)
		Main.DESERT:
			strata = rng.randf_range(0.45, 0.9)    # sandstone: strongly layered
			speck = rng.randf_range(0.1, 0.4)
			lichen = rng.randf_range(0.0, 0.1)
			foot = Color(0.75, 0.6, 0.4)           # sand-scoured, pale
			if rng.randf() < DESERT_VARNISH_SHARE:
				mat.set_shader_parameter("varnish", 1.0)
		Main.HIGHLANDS:
			speck = rng.randf_range(0.5, 1.0)      # granite
			lichen = rng.randf_range(0.4, 0.7)
			moss = rng.randf_range(0.0, 0.3)
		Main.TUNDRA:
			var tg := rng.randf_range(0.85, 1.0)
			t = Color(0.6 * tg, 0.64 * tg, 0.7 * tg)   # one cool grey for every tundra rock
			mat.set_shader_parameter("snow", 1.0)
			lichen = rng.randf_range(0.3, 0.55)
			lichen2 = Color(0.66, 0.7, 0.22)        # yellow-green map lichen
		Main.SWAMP:
			moss = rng.randf_range(0.6, 0.95)
			moss_c = Color(0.12, 0.2, 0.06)
			foot = Color(0.12, 0.1, 0.07)
			wet = 1.0
			lichen = rng.randf_range(0.05, 0.25)
		Main.SAVANNA:
			lichen = rng.randf_range(0.05, 0.25)
			foot = Color(0.6, 0.42, 0.28)           # red dust
		Main.PLAINS:
			moss = rng.randf_range(0.15, 0.45)
	# The shader works in linear colour; these are picked as they look on screen.
	t = t.srgb_to_linear()
	moss_c = moss_c.srgb_to_linear()
	lichen2 = lichen2.srgb_to_linear()
	foot = foot.srgb_to_linear()
	var l1 := Color(0.62, 0.66, 0.52).srgb_to_linear()
	mat.set_shader_parameter("lichen_col", Vector3(l1.r, l1.g, l1.b))
	mat.set_shader_parameter("tint", Vector3(t.r, t.g, t.b))
	mat.set_shader_parameter("speck", speck)
	mat.set_shader_parameter("strata", strata)
	mat.set_shader_parameter("strata_axis", axis)
	mat.set_shader_parameter("moss", moss)
	mat.set_shader_parameter("moss_col", Vector3(moss_c.r, moss_c.g, moss_c.b))
	mat.set_shader_parameter("lichen", lichen)
	mat.set_shader_parameter("lichen_col2", Vector3(lichen2.r, lichen2.g, lichen2.b))
	mat.set_shader_parameter("foot_col", Vector3(foot.r, foot.g, foot.b))
	mat.set_shader_parameter("wet_foot", wet)
	return mat

# A lumpy boulder: a sphere with its surface pushed in and out by noise, flat on the bottom.
func make_rock_mesh(rng: RandomNumberGenerator, r: float) -> ArrayMesh:
	var rock_noise := FastNoiseLite.new()
	rock_noise.seed = rng.randi()
	rock_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var stretch := Vector3(rng.randf_range(0.85, 1.3), rng.randf_range(0.7, 1.0), rng.randf_range(0.85, 1.3))
	var rings := 10
	var segs := 14

	var verts := PackedVector3Array()
	for i in range(rings + 1):
		var phi := PI * float(i) / rings
		for j in segs:
			var theta := TAU * float(j) / segs
			var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			var d := 1.0 + rock_noise.get_noise_3d(dir.x * 1.6, dir.y * 1.6, dir.z * 1.6) * 0.4
			var p := dir * d * r * stretch
			p.y = maxf(p.y, -r * 0.5)
			verts.append(p)

	var idx := PackedInt32Array()
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	for i in rings:
		for j in segs:
			var a := i * segs + j
			var b := i * segs + (j + 1) % segs
			var c := (i + 1) * segs + j
			var e := (i + 1) * segs + (j + 1) % segs
			idx.append_array([a, c, b, b, c, e])
			var n1 := (verts[b] - verts[a]).cross(verts[c] - verts[a])
			var n2 := (verts[e] - verts[b]).cross(verts[c] - verts[b])
			for v in [a, b, c]:
				norms[v] += n1
			for v in [b, e, c]:
				norms[v] += n2
	for k in norms.size():
		norms[k] = norms[k].normalized() if norms[k].length() > 0.0001 else Vector3.UP

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# ---------- Scenery ----------

func make_blade_mesh() -> ArrayMesh:
	# A slim blade that tapers to a point and arcs forward, in four rows. UV.y is the height up the blade.
	var w := 0.065
	var ys := [0.0, 0.33, 0.66]
	var ws := [1.0, 0.82, 0.5]
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	for r in 3:
		var y: float = ys[r]
		var z := 0.3 * y * y
		verts.append(Vector3(-w * ws[r], y, z))
		verts.append(Vector3(w * ws[r], y, z))
		uvs.append(Vector2(0, y))
		uvs.append(Vector2(1, y))
		# Normals lean outward to each side, so the blade shades like a gently folded strip, not a flat card.
		norms.append(Vector3(-0.5, 0.0, 0.87).normalized())
		norms.append(Vector3(0.5, 0.0, 0.87).normalized())
	verts.append(Vector3(0.0, 1.0, 0.3))
	uvs.append(Vector2(0.5, 1.0))
	norms.append(Vector3(0, 0.0, 1.0))
	var idx := PackedInt32Array([0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4, 4, 5, 6])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# Only if its region is still around. If not, the site comes back with the region.
func respawn_pickup(i: int) -> void:
	var sp: Vector3 = pickup_sites[i]["pos"]
	if m.stream.region_done.has(m.stream.region_key(sp.x, sp.z)):
		spawn_pickup(i)

func spawn_pickup(i: int) -> void:
	var site: Dictionary = pickup_sites[i]
	var pos: Vector3 = site["pos"]
	if site["kind"] in ["resin", "sugar"] and terrain.biome_at(pos.x, pos.z) == Main.SWAMP:
		return   # also blocks cached sites and already scheduled respawns
	if site["kind"] != "shell" and terrain.swamp_flooded(pos.x, pos.z):
		return   # under the swamp's open water now (sites remembered from before it flooded, too)
	var p := Pickup.new()
	p.kind = site["kind"]
	p.amount = randi_range(4, 10)
	p.home = pos
	# Held still where it sits, so it never drops from the sky or slides about.
	# It is released only if the ground under it gets dug away.
	p.freeze = world.sample_density(pos - Vector3(0, 0.6, 0)) > 0.0
	p.depleted.connect(func(): get_tree().create_timer(Main.PICKUP_RESPAWN_SECONDS).timeout.connect(respawn_pickup.bind(i)))
	m.stream.region_node(m.stream.region_key(pos.x, pos.z)).add_child(p)
	p.global_position = pos

# ---------- Keeping things on top of ground that rises ----------
# Smoothing or filling raises the ground (the rim and floor of a hole go up as it is evened out).
# Before the stroke, surface_snapshot notes the ground height under everything nearby; after it,
# lift_from moves each thing up by however much its ground rose, so nothing ends up buried.

## The ground's height under a spot, searching down from `top`. NAN if there is none close.
func surface_y(x: float, top: float, z: float) -> float:
	var hit = world.raycast(Vector3(x, top, z), Vector3.DOWN, 8.0, 0.2)
	if hit == null:
		return NAN
	# Pin the surface down exactly (where the ground's density crosses zero), so a reading taken
	# before a stroke and one after it agree to well under a hair when the ground did not move.
	var hi := (hit as Vector3).y + 0.25
	var lo := (hit as Vector3).y - 0.05
	if world.sample_density(Vector3(x, hi, z)) > 0.0:
		return (hit as Vector3).y   # started inside the ground: the rough reading will do
	for k in 10:
		var mid := (hi + lo) * 0.5
		if world.sample_density(Vector3(x, mid, z)) > 0.0:
			lo = mid
		else:
			hi = mid
	return (hi + lo) * 0.5

func surface_snapshot(point: Vector3, radius: float) -> Array:
	var out: Array = []
	var r2 := radius + 1.0
	for decor in m.stream.decor_sets:
		var rect: Rect2 = decor["rect"]
		if not rect.grow(r2).has_point(Vector2(point.x, point.z)):
			continue
		var pos: Array = decor["pos"]
		var hidden: Array = decor["hidden"]
		for i in pos.size():
			var p: Vector3 = pos[i]
			if hidden[i] == 1 or Vector2(p.x - point.x, p.z - point.z).length() > r2:
				continue
			out.append(["decor", decor, i, surface_y(p.x, p.y + 1.5, p.z)])
	var nodes: Array = []
	for kind in ["pickups", "finds", "plants", "bushes"]:
		for n in Registry.of(kind):
			if is_instance_valid(n) and not nodes.has(n):
				nodes.append(n)
	if m.planting != null:
		for id in m.planting.nodes:
			var pn = m.planting.nodes[id]
			if is_instance_valid(pn) and not nodes.has(pn):
				nodes.append(pn)
	for n in nodes:
		var n3 := n as Node3D
		if n3 == null:
			continue
		var q := n3.global_position
		if Vector2(q.x - point.x, q.z - point.z).length() > r2:
			continue
		out.append(["node", n3, 0, surface_y(q.x, q.y + 1.5, q.z)])
	return out

func lift_from(snap: Array) -> void:
	for e in snap:
		var y0: float = e[3]
		if is_nan(y0):
			continue
		if e[0] == "decor":
			var decor: Dictionary = e[1]
			var i: int = e[2]
			if decor["hidden"][i] == 1:
				continue
			var p: Vector3 = decor["pos"][i]
			var y1 := surface_y(p.x, y0 + 4.0, p.z)
			if is_nan(y1) or y1 - y0 < 0.06:
				continue
			var lift := Vector3(0, y1 - y0, 0)
			decor["pos"][i] = p + lift
			var mm: MultiMesh = decor["mm"]
			var xf := mm.get_instance_transform(i)
			xf.origin += lift
			mm.set_instance_transform(i, xf)
			if decor.has("bodies") and decor["bodies"][i] != null and is_instance_valid(decor["bodies"][i]):
				(decor["bodies"][i] as Node3D).global_position += lift
		else:
			var n3 = e[1]
			if not is_instance_valid(n3):
				continue
			var q: Vector3 = (n3 as Node3D).global_position
			var y2 := surface_y(q.x, y0 + 4.0, q.z)
			if is_nan(y2) or y2 - y0 < 0.06:
				continue
			(n3 as Node3D).global_position = q + Vector3(0, y2 - y0, 0)
			if n3 is Pickup:
				(n3 as Pickup).home = (n3 as Node3D).global_position
			if m.planting != null and (n3 as Node).has_meta("planted"):
				m.planting.moved(int((n3 as Node).get_meta("planted")), (n3 as Node3D).global_position)

# After a dig, let nearby resources fall into the new hole instead of hovering.
func wake_pickups(point: Vector3, radius: float) -> void:
	# Mushrooms whose surface was dug away are removed instead of floating.
	for node in cave_decor.duplicate():
		if not is_instance_valid(node):
			cave_decor.erase(node)
			continue
		var n3 := node as Node3D
		if n3.global_position.distance_to(point) > radius + 5.0:
			continue
		var probe := n3.global_position - n3.global_transform.basis.y * 0.35
		if world.sample_density(probe) <= 0.0:
			n3.queue_free()
			cave_decor.erase(node)
	for p in Registry.of("pickups"):
		if (p as Pickup).global_position.distance_to(point) < radius + 2.0:
			(p as Pickup).freeze = false
			(p as Pickup).set_physics_process(true)
	# Dew drops, crumbs and aphids whose ground was dug away drop down onto the ground below (or are gone if
	# there is none close), instead of hanging in the air.
	for f in Registry.of("finds"):
		var fn := f as Node3D
		if fn == null or not is_instance_valid(fn) or fn.global_position.distance_to(point) > radius + 2.5:
			continue
		var fp := fn.global_position
		if world.sample_density(fp - Vector3(0, 0.25, 0)) > 0.0:
			continue   # still on the ground
		var hit = world.raycast(fp + Vector3(0, 0.1, 0), Vector3.DOWN, 30.0, 0.2)
		if hit == null:
			Registry.remove(fn, "finds")
			fn.queue_free()
			continue
		var tw := fn.create_tween()
		tw.tween_property(fn, "global_position", hit as Vector3, clampf(sqrt(fp.y - (hit as Vector3).y) * 0.18, 0.1, 0.8)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# Plants you sowed (planting.gd) come loose the same way, and you get the seed back.
	if m.planting != null:
		m.planting.uproot_unsupported(point, radius)

# ---------- Biome relics ----------
# Rare glowing relics lie in the far biomes. Each one marks a tall beam of light. Collect them to break
# the ward on the Great Mound's queen.

# Where a region's relic is, or null when it has none (or it was taken). The same answer every time.
func relic_site(key: Vector2i) -> Variant:
	if relics_taken.has(key):
		return null
	return relic_spot(key)

# Where a region's relic lies (or lay: its shrine stays after it is taken), or null when it has none.
func relic_spot(key: Vector2i) -> Variant:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) ^ 77041
	if rng.randf() > RELIC_CHANCE:
		return null
	var rect: Rect2 = m.stream.region_rect(key)
	var x := rng.randf_range(rect.position.x + 6.0, rect.end.x - 6.0)
	var z := rng.randf_range(rect.position.y + 6.0, rect.end.y - 6.0)
	var rb := terrain.biome_at(x, z)
	if not inland(x, z) or rb == Main.FOREST or rb == Main.PLAINS:   # relics lie only in the far biomes
		return null
	if terrain.near_pool(x, z, 1.8) or terrain.near_mound(x, z, 12.0):
		return null
	if rb == Main.HIGHLANDS and terrain.arena_at(key) == Vector3.INF:
		return null   # a stone circle needs its flat fighting ground round it (terrain.gd arena_at)
	return Vector2(x, z)

# Relics are not left lying in the open: each stands in a shrine of its own, by biome.
#   highlands   a ring of standing stones, the relic on the altar stone in the middle (stone_circle.gd)
func shrine_radius(biome: int) -> float:
	match biome:
		Main.HIGHLANDS: return StoneCircle.RADIUS
	return 0.0

# The shrine round a region's relic spot, as Vector3(x, z, radius), or null. Cached: near_obstacle asks often.
var shrine_cache := {}
func shrine_at(key: Vector2i) -> Variant:
	if shrine_cache.has(key):
		return shrine_cache[key]
	var out = null
	var spot = relic_spot(key)
	if spot != null:
		var r := shrine_radius(terrain.biome_at(spot.x, spot.y))
		if r > 0.0:
			out = Vector3(spot.x, spot.y, r)
	shrine_cache[key] = out
	return out

func region_relic(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var spot = relic_spot(key)
	if spot == null:
		return
	var rest := Vector3(spot.x, terrain.ground_height(spot.x, spot.y), spot.y)
	var guard := Vector3.INF
	var guardian := ""
	if shrine_at(key) != null:
		var srng := RandomNumberGenerator.new()
		srng.seed = hash(Vector3i(key.x, key.y, 5113))   # its own dice: the same shrine every time
		match terrain.biome_at(spot.x, spot.y):
			Main.HIGHLANDS:
				var built := StoneCircle.build(self, m.stream.region_node(key), spot, srng)
				rest = built["rest"]
				guard = built["guard"]
				guardian = "beetle"
	if relics_taken.has(key):
		return   # the shrine stands empty
	var site: Vector2 = spot
	var p := Pickup.new()
	p.kind = "relic"
	p.amount = 1
	var pos := Vector3(site.x, rest.y + 0.3, site.y)
	p.home = pos
	p.freeze = true
	p.depleted.connect(func(): relics_taken[key] = true)
	m.stream.region_node(key).add_child(p)
	p.global_position = pos
	if guardian != "" and not guardians_beaten.has(key):
		p.sealed = "The Keeper of the Stones guards this relic. Beat it first."
		guarded_relics[key] = p
		spawn_guardian(key, guardian, guard)

# The boss that guards a relic's shrine. Beat it and the relic is yours (and it never comes back).
func spawn_guardian(key: Vector2i, kind: String, at: Vector3) -> void:
	var c: Creature = null
	match kind:
		"beetle":
			c = m.pop.spawn_beetle(at, false)
			(c as Beetle).become_keeper()   # black, scaled, horned, red-eyed (keeper_design.gd)
			c.make_boss("Keeper of the Stones", 2.6, 6.0, 1.8)
			c.boss_loot = 50
	if c == null:
		return
	c.set_active(true)
	c.died.connect(func(_c: Creature) -> void: guardian_beaten(key))

func guardian_beaten(key: Vector2i) -> void:
	guardians_beaten[key] = true
	var p = guarded_relics.get(key)
	guarded_relics.erase(key)
	if p != null and is_instance_valid(p):
		(p as Pickup).sealed = ""
		Effects.shockwave(m, (p as Pickup).global_position, 4.0, Color(0.85, 0.75, 1.0))   # the seal breaks
	m.show_message("The Keeper of the Stones has fallen. The relic on the altar is yours to take.")

# The closest relic to a spot, as {pos, dist}, or an empty dictionary if none lies within about 800 units.
func nearest_relic(from: Vector2) -> Dictionary:
	var home := m.stream.region_key(from.x, from.y)
	var best := {}
	var best_d := 1.0e9
	for dx in range(-26, 27):
		for dz in range(-26, 27):
			var site = relic_site(home + Vector2i(dx, dz))
			if site == null:
				continue
			var d: float = from.distance_to(site)
			if d < best_d:
				best_d = d
				best = {"pos": site, "dist": d}
	return best

# ---------- Region content ----------
# Everything that decorates the ground (trees, boulders, grass, pebbles, resources, creatures)
# is made one 32 x 32 region at a time, as the ground there appears. Each region is seeded from
# its own position, so it always comes out the same. The work is cut into small steps and done
# a few milliseconds per frame, so walking into new land never stutters.

# wet_ok: it may stand in (or fly over) the swamp's open water: trees, fireflies, dragonflies. Everything else that
# stands on land keeps out of it (terrain.gd swamp_flooded).
func inland(x: float, z: float, wet_ok := false) -> bool:
	if terrain.edge_dist(x, z) < float(Main.HALF - Main.LAND):
		return false
	if not wet_ok and terrain.swamp_flooded(x, z):
		return false
	if m.ant_colonies.blocks(x, z):
		return false   # each red ant nest stands in its own clearing (dominion.gd)
	return terrain.streams == null or not terrain.streams.near(x, z, 1.6)   # keep the river water clear; grass grows to the edge

func region_step(budget_ms: float) -> void:
	var start := Time.get_ticks_usec()
	while true:
		if region_job.is_empty():
			var key = m.stream.next_region()
			if key == null:
				return
			region_job = new_region_job(key)
		var items: Array = region_job["items"]
		if items.is_empty():
			region_job = {}
			continue
		var item: Array = items.pop_front()
		var t_item := m.perf.mark()
		var before_node: Node3D = m.stream.region_nodes.get(region_job["key"])
		var before := before_node.get_child_count() if before_node != null else 0
		run_region_item(region_job, item)
		var shown_node: Node3D = m.stream.region_nodes.get(region_job["key"])
		if shown_node != null:
			# What this step put up says which step made it (the F3 panel's "drawn near you", perf_monitor.gd).
			for k in range(before if shown_node == before_node else 0, shown_node.get_child_count()):
				var made := shown_node.get_child(k)
				if not made.has_meta("made_by"):
					made.set_meta("made_by", str(item[0]))
		if shown_node != null and shown_node.visible:
			m.stream.fade_in_new(shown_node)   # what this step put up fades in, rather than popping (streaming.gd)
		var spawns: Array = region_job.get("spawns", [])
		if not spawns.is_empty():
			region_job.erase("spawns")
			for k in range(spawns.size() - 1, -1, -1):
				items.push_front(["spawn", spawns[k]])
		m.perf.add("r:" + str(item[0]), t_item)
		if (Time.get_ticks_usec() - start) / 1000.0 > budget_ms:
			return

func new_region_job(key: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 31337))
	var items := []
	items.append(["desert"])   # first, so the region's rocks and plants keep clear of it
	items.append(["savanna"])
	items.append(["rare"])   # a hollow log (forest) or a shed antler (tundra): see rare_finds.gd
	for i in int(Main.TREES_PER_REGION + rng.randf()):
		items.append(["tree"])
	for i in int(Main.BOULDERS_PER_REGION + rng.randf()):
		items.append(["boulder"])
	items.append(["landmark"])
	for i in ceili(Main.GRASS_CLUMPS_PER_REGION / 40.0):
		items.append(["grass", 40])
	items.append(["build_grass"])
	for i in ceili(Main.PEBBLES_PER_REGION / 20.0):
		items.append(["pebbles", 20])   # in short steps: 60 at once could take a whole frame's building time
	items.append(["pavement"])
	items.append(["build_pebbles"])
	for i in ceili(Main.FLORA_PATCHES_PER_REGION / 6.0):
		items.append(["flora", 10])   # 6 before woodlands; each try is now kept in proportion to the woodland's undergrowth
	items.append(["shore", 90])
	for part in 3:
		items.append(["glade", 20, part])   # in short steps, like the pebbles
	items.append(["cabin"])
	items.append(["cornfield"])
	items.append(["features"])
	items.append(["build_flora"])
	items.append(["pickups"])
	items.append(["lake"])
	items.append(["relic"])
	items.append(["pigment"])
	items.append(["springs"])
	items.append(["travel"])
	items.append(["river"])
	items.append(["woodland"])
	for part in 6:
		items.append(["creatures", part])   # one kind of creature per step, so no single step is long
	items.append(["biome_wildlife"])
	items.append(["antlion"])
	items.append(["colony"])
	items.append(["rival"])
	items.append(["planted"])
	items.append(["thicket"])
	items.append(["swamp_trees"])
	items.append(["sundews"])
	items.append(["tundra"])
	items.append(["sunflowers"])   # last, on its own dice: nothing placed before it moves
	return {"key": key, "rng": rng, "items": items, "grass": {}, "meadow": {}, "pebbles": {}, "flora": {}}

func run_region_item(job: Dictionary, item: Array) -> void:
	match item[0]:
		"spawn":
			(item[1] as Callable).call()   # one creature chosen by an earlier step (spawn_later)
		"tree":
			region_tree(job)
		"boulder":
			region_boulder(job)
		"grass":
			region_grass(job, item[1])
		"build_grass":
			build_grass(job)
		"pebbles":
			region_pebbles(job, item[1])
		"pavement":
			region_pavement(job)
		"build_pebbles":
			build_pebbles(job)
		"landmark":
			region_landmark(job)
		"flora":
			region_flora(job, item[1])
		"shore":
			region_shore(job, item[1])
		"glade":
			region_glade(job, item[1], item[2] if item.size() > 2 else 0)
		"cabin":
			region_cabin(job)
		"cornfield":
			region_cornfield(job)
		"features":
			WildFeatures.region(self, job)   # boulder fields, fallen trunks, fairy rings and more: see wild_features.gd
		"build_flora":
			build_flora(job)
		"pickups":
			region_pickups(job)
		"lake":
			region_lake(job)
		"relic":
			region_relic(job)
		"pigment":
			Pigments.region(self, job)   # a rare patch of dye pigment: see pigments.gd
		"springs":
			region_springs(job)
		"travel":
			region_travel(job)
		"river":
			RiverLife.region(self, job)   # rocks, waterfalls, leaf rafts: see river_life.gd
		"woodland":
			WoodlandLandmarks.region(self, job)   # a landmark of each forest woodland: see woodland_landmarks.gd
		"creatures":
			region_creatures(job, int(item[1]))
		"biome_wildlife":
			region_biome_wildlife(job)
		"antlion":
			region_antlion(job)
		"pickup":
			spawn_pickup(int(item[1]))
		"colony":
			m.pop.region_colony(job)
		"rival":
			m.ant_colonies.region(job)   # the rival ants' nests that stand here (ant_colonies.gd)
		"planted":
			m.planting.region(job)   # what you planted here (planting.gd)
		"thicket":
			region_thicket(job)   # extra trees where the woods grow dense
		"swamp_trees":
			region_swamp_trees(job)
		"sundews":
			region_sundews(job)
		"tundra":
			region_tundra(job)
		"swamp_vines":
			SwampVines.region(self, job["key"])
		"sunflowers":
			region_sunflowers(job)
		"desert":
			DesertLandmarks.region(self, job)   # a bleached skull or a rusty tin can: see desert_landmarks.gd
		"savanna":
			SavannaLandmarks.region(self, job)   # a weaver tree, a great baobab, dung beetles: see savanna_landmarks.gd
		"rare":
			RareFinds.region(self, job)

func region_biome_wildlife(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 53817))
	if rng.randf() > 0.4:
		return
	var origin := Vector2(key) * Main.REGION_SIZE
	var pos := origin + Vector2(rng.randf_range(4.0, 28.0), rng.randf_range(4.0, 28.0))
	var biome := terrain.biome_at(pos.x, pos.y)
	if biome not in [Main.PLAINS, Main.FOREST, Main.HIGHLANDS, Main.SAVANNA] or not inland(pos.x, pos.y):
		return
	if biome == Main.SAVANNA and rng.randf() > 0.3:
		return
	if biome == Main.HIGHLANDS:
		for obstacle in obstacles_near(pos.x, pos.y):
			if obstacle.get("kind", "") != "rock":
				continue
			var rock: Vector3 = obstacle["pos"]
			var direction := Vector2.RIGHT.rotated(rng.randf_range(0.0, TAU))
			var beside := Vector2(rock.x, rock.z) + direction * (float(obstacle["radius"]) + 2.2)
			if m.stream.region_key(beside.x, beside.y) == key and terrain.biome_at(beside.x, beside.y) == Main.HIGHLANDS and inland(beside.x, beside.y) and not terrain.near_pool(beside.x, beside.y, 2.0) and not near_obstacle(beside.x, beside.y, 2.0):
				pos = beside
				break
	if terrain.near_pool(pos.x, pos.y, 2.0) or near_obstacle(pos.x, pos.y, 2.0):
		return
	var at := Vector3(pos.x, terrain.ground_height(pos.x, pos.y) + 0.5, pos.y)
	if biome == Main.PLAINS:
		m.pop.spawn_tundra(Grasshopper.new(), at)
	elif biome == Main.FOREST:
		m.pop.spawn_tundra(PillBug.new(), at)
	elif biome == Main.HIGHLANDS:
		m.pop.spawn_biome_hunter(BiomeHunter.Kind.PSEUDOSCORPION, at)
	elif biome == Main.SAVANNA:
		m.pop.spawn_biome_hunter(BiomeHunter.Kind.MANTIS, at)
func region_antlion(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var site := terrain.antlion_site(key)
	if site == Vector2.INF or not inland(site.x, site.y):
		return
	m.pop.spawn_antlion(Vector3(site.x, terrain.ground_height(site.x, site.y) + 0.1, site.y))

# Spring grass blades (spring_grass.gd) in the grassy biomes: bent over by a dew drop, they fling the ant.
const SPRING_TRIES := 3
const SPRING_CHANCE := 0.55
const PLAINS_SPRING_KEEP := 0.3   # the share of the plains' spring grass blades kept
const SPRING_BIOMES := [Main.FOREST, Main.HIGHLANDS, Main.SWAMP, Main.SAVANNA, Main.PLAINS]

func region_springs(job: Dictionary) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	for t in SPRING_TRIES:
		var p := region_spot(job, 4.0)
		if rng.randf() > SPRING_CHANCE:
			continue
		var biome := terrain.biome_at(p.x, p.y)
		if not SPRING_BIOMES.has(biome) or not inland(p.x, p.y) or terrain.near_pool(p.x, p.y, 2.5):
			continue
		if biome == Main.PLAINS and spot_roll(p.x, p.y, 4471) > PLAINS_SPRING_KEEP:
			continue   # far fewer on the open plains
		if near_obstacle(p.x, p.y, 3.0) or Vector2(p.x, p.y).distance_to(Main.STORAGE_XZ) < 8.0:
			continue
		var k := terrain.surface_kind(p.x, p.y)
		if k == Blocks.MOUND or k == Blocks.DEAD_MOUND or k == Blocks.STONE or k == Blocks.AIR:
			continue
		var sg := SpringGrass.new()
		sg.biome = biome
		m.stream.region_node(job["key"]).add_child(sg)
		sg.global_position = Vector3(p.x, terrain.ground_height(p.x, p.y) - 0.15, p.y)
		sg.rotation.y = rng.randf() * TAU

# Dandelion seed clocks for gliding (seed_clock.gd) and small finds along the way (find.gd).
const SEED_CLOCK_CHANCE := 0.6
const SEED_BIOMES := [Main.FOREST, Main.HIGHLANDS, Main.SAVANNA, Main.PLAINS]
const FIND_TRIES := 4
const APHID_BIOMES := [Main.FOREST, Main.HIGHLANDS, Main.SWAMP, Main.SAVANNA, Main.PLAINS]
const PLAINS_RESOURCE_DENSITY := 0.35

func region_travel(job: Dictionary) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	var node: Node3D = m.stream.region_node(job["key"])
	for t in FIND_TRIES + 1:
		var p := region_spot(job, 3.0)
		var biome := terrain.biome_at(p.x, p.y)
		if not inland(p.x, p.y) or terrain.near_pool(p.x, p.y, 1.5) or near_obstacle(p.x, p.y, 2.0):
			continue
		var k := terrain.surface_kind(p.x, p.y)
		if k == Blocks.MOUND or k == Blocks.DEAD_MOUND or k == Blocks.AIR:
			continue
		var y := terrain.ground_height(p.x, p.y)
		if t == 0:
			if SEED_BIOMES.has(biome) and rng.randf() < SEED_CLOCK_CHANCE:
				var sc := SeedClock.new()
				node.add_child(sc)
				sc.global_position = Vector3(p.x, y - 0.1, p.y)
				sc.rotation.y = rng.randf() * TAU
			continue
		var kind := "crumb"
		var roll := rng.randf()
		if biome == Main.DESERT or (biome == Main.PLAINS and spot_roll(p.x, p.y, 52) >= PLAINS_RESOURCE_DENSITY):
			continue
		if APHID_BIOMES.has(biome) and roll < 0.3:
			kind = "aphid"
		elif biome != Main.DESERT and biome != Main.TUNDRA and roll < 0.7:
			kind = "dew"   # no dew in the dry desert or the frozen tundra
		var f := Find.new()
		f.kind = kind
		node.add_child(f)
		f.global_position = Vector3(p.x, y - 0.05, p.y)

# A random spot inside the region, kept this far from its edges.
func region_spot(job: Dictionary, margin: float) -> Vector2:
	var rng: RandomNumberGenerator = job["rng"]
	var rect := m.stream.region_rect(job["key"])
	return Vector2(
		rect.position.x + rng.randf_range(margin, Main.REGION_SIZE - margin),
		rect.position.y + rng.randf_range(margin, Main.REGION_SIZE - margin))

func get_bark() -> StandardMaterial3D:
	if bark_mat == null:
		bark_mat = make_grain_material(Color(0.42, 0.29, 0.18), Vector3(0.7, 0.07, 0.7), 1.5)
	return bark_mat

# Trees are well spaced and keep away from pools and the start.
func region_tree(job: Dictionary) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	var p := region_spot(job, 4.0)
	var x := p.x
	var z := p.y
	if not inland(x, z, true):
		return
	if terrain.near_pool(x, z, 2.8) or near_obstacle(x, z, 6.0):
		return
	if terrain.streams != null and terrain.streams.near(x, z, 7.0):
		return   # trees line the river but stand back from the water
	if Vector2(x, z).distance_to(Main.STORAGE_XZ) < 14.0:
		return
	if open_grassland(x, z):
		return
	var biome := terrain.biome_at(x, z)
	if rng.randf() > Main.TREE_CHANCE[biome]:
		return
	var glade := terrain.glade_at(x, z)
	if glade > 0.0 and rng.randf() < glade * 1.25:
		return   # an open meadow: no trees
	# Thin patches inside the woods (terrain.gd stand_density). A hash, not the region's dice, so the
	# layout everywhere else stays the same.
	var dens: float = terrain.stand_density(x, z)
	if dens < 1.0 and spot_roll(x, z, 11) > dens:
		return
	add_plant(x, z, rng, biome, get_bark())

# A fixed random number 0..1 for a spot, the same every time the land is built.
func spot_roll(x: float, z: float, salt: int) -> float:
	return float(hash(Vector3i(roundi(x * 10.0), roundi(z * 10.0), salt)) % 100000) / 100000.0

func open_grassland(x: float, z: float) -> bool:
	return terrain.on_grass_hill(x, z) and Woodlands.index_at(terrain, x, z, Main.PLAINS) == 0

# Dense stands: extra trees where the woods grow thick (terrain.gd stand_density above 1). Its own dice,
# after everything else in the square, so nothing else moves. Nothing changes round the spawn.
func region_thicket(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rect := m.stream.region_rect(key)
	var mid := rect.get_center()
	if terrain.stand_weight(mid.x, mid.y) <= 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 4242))
	for t in int(Main.TREES_PER_REGION * 1.2 + rng.randf()):
		var x := rect.position.x + rng.randf_range(4.0, Main.REGION_SIZE - 4.0)
		var z := rect.position.y + rng.randf_range(4.0, Main.REGION_SIZE - 4.0)
		var extra: float = terrain.stand_density(x, z) - 1.0
		if extra <= 0.0 or rng.randf() > extra:
			continue
		if not inland(x, z, true) or terrain.near_pool(x, z, 2.8) or near_obstacle(x, z, 6.0):
			continue
		if terrain.streams != null and terrain.streams.near(x, z, 7.0):
			continue
		if open_grassland(x, z) or terrain.glade_at(x, z) > 0.2:
			continue
		var biome := terrain.biome_at(x, z)
		if rng.randf() > Main.TREE_CHANCE[biome]:
			continue
		var kind := terrain.surface_kind(x, z)
		if kind == Blocks.MOUND or kind == Blocks.DEAD_MOUND:
			continue
		add_plant(x, z, rng, biome, get_bark())

# Plains: now and then a stand of sunflowers (sunflower_maker.gd), 3 to 8 together, standing over the grass and all
# facing east. On its own dice, after everything else in the square.
const SUNFLOWER_CHANCE := 0.09   # of a plains square having a stand (about one stand every 100 units)
const SUNFLOWER_SPREAD := 6.0    # how far a stand reaches from its middle
const SUNFLOWER_GAP := 2.2       # between two stems

func region_sunflowers(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rect := m.stream.region_rect(key)
	var mid := rect.get_center()
	if terrain.biome_at(mid.x, mid.y) != Main.PLAINS:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 7151))
	if rng.randf() > SUNFLOWER_CHANCE:
		return
	var centre := rect.position + Vector2(rng.randf_range(7.0, Main.REGION_SIZE - 7.0), rng.randf_range(7.0, Main.REGION_SIZE - 7.0))
	var placed: Array[Vector2] = []
	for t in rng.randi_range(3, 8) * 3:
		if placed.size() >= 8:
			break
		var a := rng.randf() * TAU
		var p := centre + Vector2(cos(a), sin(a)) * sqrt(rng.randf()) * SUNFLOWER_SPREAD
		if not rect.grow(-1.0).has_point(p) or terrain.biome_at(p.x, p.y) != Main.PLAINS:
			continue
		if not inland(p.x, p.y) or terrain.near_pool(p.x, p.y, 2.0) or near_obstacle(p.x, p.y, 2.0) or m.ant_colonies.blocks(p.x, p.y):
			continue
		if terrain.streams != null and terrain.streams.near(p.x, p.y, 5.0):
			continue
		if placed.any(func(q: Vector2) -> bool: return q.distance_to(p) < SUNFLOWER_GAP):
			continue
		placed.append(p)
		add_sunflower(p.x, p.y, rng)

func add_sunflower(x: float, z: float, rng: RandomNumberGenerator) -> void:
	var v := SunflowerMaker.pick(rng)
	var body := new_plant_body(x, z, true, 1.5)
	body.position.y += 0.9   # (plant bodies sit a unit down; the stem stands on the ground)
	body.rotation.y = rng.randf_range(-0.3, 0.3)   # all roughly facing east, like real sunflowers
	var mi := MeshInstance3D.new()
	mi.mesh = v["mesh"]
	mi.material_override = SunflowerMaker.material()
	fade_far(mi)
	body.add_child(mi)
	# Solid in simple shapes, not the whole mesh (cheap for physics): the stem to climb, and the head to stand on.
	var top: Vector3 = v["top"]
	var stem := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = maxf(float(v["stem_r"]), 0.18)
	cyl.height = top.y
	stem.shape = cyl
	stem.position = Vector3(top.x * 0.4, top.y * 0.5, 0.0)
	body.add_child(stem)
	var head := CollisionShape3D.new()
	var disc := CylinderShape3D.new()
	disc.radius = float(v["head_r"]) * 0.75
	disc.height = 0.25
	head.shape = disc
	head.transform = Transform3D(Basis(Quaternion(Vector3.UP, v["face"])), v["head"])
	body.add_child(head)
	add_obstacle({"pos": Vector3(x, terrain.ground_height(x, z), z), "radius": 0.8})

# Swamps are thick with trees: bald cypress (or mangrove) standing close together, willows along the banks, under a
# heavy, gloomy canopy. Extra trees on their own dice, after everything else in the
# square, so nothing outside the swamp moves.
const SWAMP_EXTRA_TREES := 5.0   # on top of the usual sites: about twice as thick as the forest

## Broad planting density for the atlas, without spawning scenery or generating distant pool/glade cells.
func map_vegetation_density(x: float, z: float) -> float:
	var biome := terrain.biome_at(x, z)
	if biome == Main.PLAINS and open_grassland(x, z):
		return 0.0
	var expected := Main.TREES_PER_REGION * float(Main.TREE_CHANCE[biome]) * terrain.stand_density(x, z)
	if biome == Main.SWAMP:
		expected += SWAMP_EXTRA_TREES
	return sqrt(clampf(expected / (Main.TREES_PER_REGION * 1.8 + SWAMP_EXTRA_TREES), 0.0, 1.0))

func region_swamp_trees(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rect := m.stream.region_rect(key)
	var mid := rect.get_center()
	if terrain.biome_weights(mid.x, mid.y)[3] <= 0.0 and terrain.biome_weights(rect.position.x, rect.position.y)[3] <= 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 5151))
	for t in int(SWAMP_EXTRA_TREES + rng.randf()):
		var x := rect.position.x + rng.randf_range(4.0, Main.REGION_SIZE - 4.0)
		var z := rect.position.y + rng.randf_range(4.0, Main.REGION_SIZE - 4.0)
		var sw: float = terrain.biome_weights(x, z)[3]
		if rng.randf() > sw:
			continue   # thins out toward the swamp's edge
		if not inland(x, z, true) or terrain.near_pool(x, z, 2.8) or near_obstacle(x, z, 4.5):
			continue
		if terrain.streams != null and terrain.streams.near(x, z, 7.0):
			continue
		if Vector2(x, z).distance_to(Main.STORAGE_XZ) < 14.0:
			continue
		var kind := terrain.surface_kind(x, z)
		if kind == Blocks.MOUND or kind == Blocks.DEAD_MOUND:
			continue
		add_plant(x, z, rng, Main.SWAMP, get_bark())

# Sundews (sundew.gd) on the swamp's banks, just above the water line where the ground stays wet. Their own
# dice, so nothing else in the square moves.
const SUNDEW_TRIES := 3

func region_sundews(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rect := m.stream.region_rect(key)
	var mid := rect.get_center()
	if terrain.biome_weights(mid.x, mid.y)[3] < 0.5:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 6161))
	for t in SUNDEW_TRIES:
		var x := rect.position.x + rng.randf_range(2.0, Main.REGION_SIZE - 2.0)
		var z := rect.position.y + rng.randf_range(2.0, Main.REGION_SIZE - 2.0)
		var level := terrain.marsh_level_at(x, z)
		var y := terrain.ground_height(x, z)
		if y < level + 0.15 or y > level + 1.6:
			continue   # only on the damp banks: not under the water, not up on the dry tussocks
		if not inland(x, z) or terrain.near_pool(x, z, 1.5) or near_obstacle(x, z, 2.0):
			continue
		if Vector2(x, z).distance_to(Main.STORAGE_XZ) < 20.0:
			continue
		var sd := Sundew.new()
		sd.ant = m.ant
		m.stream.region_node(key).add_child(sd)   # freed with its square
		sd.global_position = Vector3(x, y - 0.05, z)
		sd.rotation.y = rng.randf() * TAU

# The tundra's own features, on their own dice so nothing else in the square moves:
#   glacial boulders  huge lone rocks dropped by glaciers long gone, standing alone on the open snow;
#   ice caves         where a pingo's cave chamber is (terrain.gd ice_cave_prims), a cold blue light and
#                     clusters of ice crystals on the floor.
const ERRATIC_CHANCE := 0.06

const WOOLLY_BEAR_CHANCE := 0.4   # per tundra region

func region_tundra(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rect := m.stream.region_rect(key)
	var mid := rect.get_center()
	if terrain.biome_weights(mid.x, mid.y)[2] < 0.6:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 8181))
	if rng.randf() < ERRATIC_CHANCE:
		var x := mid.x + rng.randf_range(-8.0, 8.0)
		var z := mid.y + rng.randf_range(-8.0, 8.0)
		var r := rng.randf_range(6.0, 10.0)
		if inland(x, z) and not near_obstacle(x, z, r + 2.0) and terrain.pingo_near(x, z).is_empty() \
				and Vector2(x, z).distance_to(Main.STORAGE_XZ) > 40.0:
			add_rock(x, z, r, rng, Main.TUNDRA)
	# Its animal: woolly bear caterpillars creeping over the snow.
	if rng.randf() < WOOLLY_BEAR_CHANCE:
		var sx := mid.x + rng.randf_range(-20.0, 20.0)
		var sz := mid.y + rng.randf_range(-20.0, 20.0)
		if inland(sx, sz) and not near_obstacle(sx, sz, 4.0) and Vector2(sx, sz).distance_to(Main.STORAGE_XZ) >= 30.0 \
				and terrain.pingo_near(sx, sz).is_empty():
			m.pop.spawn_tundra(WoollyBear.new(), Vector3(sx, terrain.ground_height(sx, sz) + 0.5, sz))
	# An ice cave's chamber in this square: light it and dress its floor.
	var pg := terrain.pingo_near_any(mid.x, mid.y)
	if pg.is_empty() or not pg["cave"]:
		return
	terrain.ice_cave_prims(pg)
	var cm: Vector3 = pg["mid"]
	if not rect.has_point(Vector2(cm.x, cm.z)):
		return
	var node := m.stream.region_node(key)
	var holder := Node3D.new()
	node.add_child(holder)
	holder.global_position = cm
	var R := float(pg["R"])
	var H := float(pg["H"])
	var light := OmniLight3D.new()
	light.light_color = Color(0.55, 0.78, 1.0)
	light.light_energy = 1.6
	light.omni_range = R * 0.5
	light.shadow_enabled = false
	holder.add_child(light)
	var floor_y := -H * 0.24 + 0.3
	for k in 7:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.2, 0.85) * R * 0.3
		ice_crystals(holder, Vector3(cos(a) * d, floor_y, sin(a) * d), rng)

static var ice_mat: StandardMaterial3D

# A cluster of ice crystals: long six-sided prisms leaning out from one root, clear blue and faintly glowing.
func ice_crystals(parent: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	if ice_mat == null:
		ice_mat = StandardMaterial3D.new()
		ice_mat.albedo_color = Color(0.72, 0.88, 1.0, 0.72)
		ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		ice_mat.roughness = 0.08
		ice_mat.metallic_specular = 0.9
		ice_mat.rim_enabled = true
		ice_mat.rim = 0.6
		ice_mat.emission_enabled = true
		ice_mat.emission = Color(0.45, 0.7, 1.0)
		ice_mat.emission_energy_multiplier = 0.35
	var n := rng.randi_range(3, 7)
	for i in n:
		var h := rng.randf_range(0.8, 2.6)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = rng.randf_range(0.12, 0.32)
		cm.height = h
		cm.radial_segments = 6
		cm.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = ice_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tilt := Vector3(rng.randf_range(-0.6, 0.6), 1.0, rng.randf_range(-0.6, 0.6)).normalized()
		var bas := Basis(Quaternion(Vector3.UP, tilt))
		mi.transform = Transform3D(bas, at + tilt * h * 0.5)
		parent.add_child(mi)

# Boulders, some with smaller rocks leaning against them.
func region_boulder(job: Dictionary) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	var p := region_spot(job, 3.0)
	var x := p.x
	var z := p.y
	var r := 1.2 + pow(rng.randf(), 2.0) * 3.6
	if not inland(x, z) or terrain.on_grass_hill(x, z):
		return
	if terrain.near_pool(x, z, 1.8) or near_obstacle(x, z, r + 1.5):
		return
	if Vector2(x, z).distance_to(Main.STORAGE_XZ) < 6.0 + r:
		return
	if terrain.glade_at(x, z) > 0.3:
		return   # no boulders in a meadow
	var biome := terrain.biome_at(x, z)
	var chance: float = Main.ROCK_CHANCE[biome]
	if biome == Main.DESERT:
		# On the dunes hardly any rock; down in the hollows between them, bare rocky ground and more of it.
		chance = lerpf(0.04, 0.9, terrain.dune_hollow(x, z))
	if rng.randf() > chance:
		return
	add_rock(x, z, r, rng, biome)
	if r > 2.5:
		for k in 2:
			var a := rng.randf_range(0.0, TAU)
			var dist := r * rng.randf_range(1.1, 1.6)
			var sx := x + cos(a) * dist
			var sz := z + sin(a) * dist
			var sr := r * rng.randf_range(0.3, 0.5)
			if terrain.near_pool(sx, sz, 1.8) or near_obstacle(sx, sz, sr + 0.5):
				continue
			if biome == Main.DESERT and terrain.dune_hollow(sx, sz) < 0.3:
				continue
			add_rock(sx, sz, sr, rng, terrain.biome_at(sx, sz))

# Grass grows in clumps, thick in some areas and thin or bare in others.
func region_grass(job: Dictionary, count: int) -> void:
	return   # all grass is now drawn by hill_grass.gd (real blades in tiles that follow the ant)
	var rng: RandomNumberGenerator = job["rng"]
	var buckets: Dictionary = job["grass"]
	if grass_density_noise == null:
		grass_density_noise = FastNoiseLite.new()
		grass_density_noise.seed = 555
		grass_density_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		grass_density_noise.frequency = 0.07
	for c in count:
		var sp := region_spot(job, 0.0)
		var cx := sp.x
		var cz := sp.y
		if not inland(cx, cz):
			continue
		var kind0 := terrain.surface_kind(cx, cz)
		if kind0 != Blocks.GRASS and kind0 != Blocks.MEADOW and kind0 != Blocks.DRY_GRASS:
			continue
		if near_obstacle(cx, cz, 2.5):
			continue
		var d := grass_density_noise.get_noise_2d(cx, cz)
		if terrain.on_grass_hill(cx, cz):
			continue   # the hills get no separate grass: the turf shader paints the whole grass surface (terrain_look.gd)
		var glade := terrain.glade_at(cx, cz)
		if glade > 0.0:
			d = lerpf(d, 0.55, glade)   # a meadow is thick, even grass with no bare patches
		if d < -0.45:
			continue   # a bare patch
		var blades := roundi(lerpf(3.0, 14.0, smoothstep(-0.2, 0.5, d)))
		if kind0 == Blocks.DRY_GRASS:
			blades = mini(roundi(blades * 2.4), 20)   # savanna grass: thick, but capped for frame rate (blades are slimmer now)
		if Vector2(cx - m.storage_pos.x, cz - m.storage_pos.z).length() < Main.STORAGE_RADIUS + 1.0:
			continue
		for b in blades:
			var x := cx + rng.randf_range(-1.1, 1.1)
			var z := cz + rng.randf_range(-1.1, 1.1)
			var kind1 := terrain.surface_kind(x, z)
			if kind1 != Blocks.GRASS and kind1 != Blocks.MEADOW and kind1 != Blocks.DRY_GRASS:
				continue
			var base := Vector3(x, terrain.ground_height(x, z) - 0.1, z)
			var height := rng.randf_range(Main.GRASS_MIN_HEIGHT, Main.GRASS_MAX_HEIGHT)
			var is_dry := kind1 == Blocks.DRY_GRASS
			if is_dry:
				height *= 1.7   # tall savanna grass
			var tint := Color(1.0 if is_dry else 0.0, 1.0 if terrain.biome_at(x, z) == Main.SWAMP else 0.0, 0.0)
			var lean := Vector3(
				rng.randf_range(-0.15, 0.15), rng.randf_range(0.0, TAU), rng.randf_range(-0.15, 0.15))
			var bs := Basis.from_euler(lean) * Basis().scaled(Vector3(1.0, height, 1.0))
			var key := m.stream.region_key(x, z)
			if not buckets.has(key):
				buckets[key] = {"xf": [], "pos": [], "tint": []}
			buckets[key]["xf"].append(Transform3D(bs, base))
			buckets[key]["pos"].append(base)
			buckets[key]["tint"].append(tint)

func build_grass(job: Dictionary) -> void:
	MeadowGrass.build(job["meadow"], m)
	var buckets: Dictionary = job["grass"]
	if grass_mat_shared == null:
		grass_mat_shared = ShaderMaterial.new()
		grass_mat_shared.shader = preload("res://visuals/grass_blades.gdshader")
		grass_mat_shared.set_shader_parameter("fade_start", Main.GRASS_FADE_START)
		grass_mat_shared.set_shader_parameter("fade_end", Main.GRASS_FADE_END)
		blade_mesh_shared = make_blade_mesh()
	for key in buckets:
		var xforms: Array = buckets[key]["xf"]
		var positions: Array = buckets[key]["pos"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = blade_mesh_shared
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
			mm.set_instance_color(i, buckets[key]["tint"][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = grass_mat_shared
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.stream.region_node(key).add_child(mmi)
		var hidden := []
		hidden.resize(positions.size())
		hidden.fill(0)
		m.stream.decor_sets.append({"mm": mm, "pos": positions, "hidden": hidden, "rect": m.stream.region_rect(key)})
		recheck_dug_decor(m.stream.decor_sets[m.stream.decor_sets.size() - 1])

# Scenery rebuilt over ground you dug earlier must not float in the air.
func recheck_dug_decor(decor: Dictionary) -> void:
	m.cover.recheck_decor(decor)   # and ground you burnt or cleared stays bare (ground_cover.gd)
	var rect: Rect2 = decor["rect"]
	var c0 := m.stream.col_of(Vector3(rect.position.x, 0, rect.position.y))
	var dug := false
	for dx in 2:
		for dz in 2:
			if m.stream.edited_cols.has(c0 + Vector2i(dx, dz)):
				dug = true
	if not dug:
		return
	var mm: MultiMesh = decor["mm"]
	var pos: Array = decor["pos"]
	var hidden: Array = decor["hidden"]
	for i in pos.size():
		var p: Vector3 = pos[i]
		if hidden[i] == 0 and world.sample_density(p + Vector3(0, 0.35, 0)) > 0.0:
			# The ground here was raised (smoothed or filled) since it was built: stand it on top again.
			var y1 := surface_y(p.x, p.y + 4.0, p.z)
			if not is_nan(y1) and y1 > p.y:
				var lift := Vector3(0, y1 - p.y - 0.08, 0)
				pos[i] = p + lift
				var xf := mm.get_instance_transform(i)
				xf.origin += lift
				mm.set_instance_transform(i, xf)
				if decor.has("bodies") and decor["bodies"][i] != null:
					(decor["bodies"][i] as Node3D).global_position += lift
				continue
		if world.sample_density(p - Vector3(0, 0.3, 0)) < 0.0:
			hidden[i] = 1
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), p))
			if decor.has("bodies") and decor["bodies"][i] != null:
				decor["bodies"][i].queue_free()

func region_pebbles(job: Dictionary, count: int) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	var buckets: Dictionary = job["pebbles"]
	for i in count:
		var sp := region_spot(job, 0.0)
		var x := sp.x
		var z := sp.y
		if not inland(x, z) or terrain.on_grass_hill(x, z):
			continue
		if Vector2(x - m.storage_pos.x, z - m.storage_pos.z).length() < Main.STORAGE_RADIUS + 1.0:
			continue
		if terrain.near_pool(x, z) or near_obstacle(x, z, 1.0):
			continue
		if terrain.biome_weights(x, z)[3] > 0.4:
			continue   # no loose stones in the swamp: everything there is buried in muck
		if terrain.biome_at(x, z) == Main.DESERT and rng.randf() > terrain.dune_hollow(x, z):
			continue   # loose stones lie in the hollows between dunes, not out on the sand
		var size := rng.randf_range(0.25, 1.0)
		if rng.randf() < 0.1:
			size *= 1.8
		var squash := Vector3(size, size * rng.randf_range(0.5, 0.85), size * rng.randf_range(0.7, 1.0))
		var rot := Vector3(
			rng.randf_range(-0.3, 0.3), rng.randf_range(0.0, TAU), rng.randf_range(-0.3, 0.3))
		var bs := Basis.from_euler(rot) * Basis().scaled(squash)
		var base := Vector3(x, terrain.ground_height(x, z), z)
		var pos := base - Vector3(0, size * 0.12, 0)
		var g := rng.randf_range(0.35, 0.6)
		var key := m.stream.region_key(x, z)
		if not buckets.has(key):
			buckets[key] = {"xf": [], "tint": [], "pos": [], "bodies": []}
		var b: Dictionary = buckets[key]
		b["xf"].append(Transform3D(bs, pos))
		var snow_amount := 1.0 if terrain.biome_at(x, z) == 3 else 0.0   # tundra pebbles get snow on top (see PEBBLE_SHADER)
		b["tint"].append(Color(g, g * rng.randf_range(0.92, 1.0), g * rng.randf_range(0.8, 0.95), snow_amount))
		b["pos"].append(pos)

		# Bigger pebbles are solid, so the ant can't walk through them.
		var body: StaticBody3D = null
		if size >= Main.PEBBLE_SOLID_MIN:
			body = StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var ss := SphereShape3D.new()
			ss.radius = size * 0.5 * 0.8
			cs.shape = ss
			body.add_child(cs)
			m.stream.region_node(key).add_child(body)
			body.global_position = pos
		b["bodies"].append(body)

# Pebbles: plain stone, except that each one carries a snow amount in the alpha of its colour (1 in the tundra, 0
# elsewhere), which lays snow on its upward-facing side. They fade out with a dither at a distance, like the grass.
const PEBBLE_SHADER := """
shader_type spatial;
uniform float fade_start = 60.0;
uniform float fade_end = 90.0;
varying vec3 wnrm;
varying float low;   // 0 at the bottom of the stone, 1 at its top (the mesh is a ball of radius 0.5)
varying vec3 wp;
void vertex() {
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	low = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float vis = 1.0 - smoothstep(fade_start, fade_end, length(VERTEX));
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (vis < dither) {
		discard;
	}
	// Snow lies only on the top, in an uneven cap, so the stone shows round the sides; and the stone is darker where
	// it sits in the ground, so it rests in it instead of floating on top.
	float edge = 0.62 + 0.12 * sin(wp.x * 9.0 + wp.z * 7.0) * sin(wp.z * 11.0 - wp.x * 5.0);
	float snow = COLOR.a * smoothstep(edge - 0.08, edge + 0.08, wnrm.y);
	ALBEDO = mix(COLOR.rgb, vec3(0.86, 0.9, 0.97), snow);
	ROUGHNESS = mix(1.0, 0.65, snow);
	AO = mix(0.35, 1.0, smoothstep(0.1, 0.55, low));
	AO_LIGHT_AFFECT = 0.6;
}
"""

# Desert pavement: in some of the flat hollows between dunes, the wind has blown the sand away and left a
# tight layer of small stones, packed edge to edge, dark and polished by the blowing sand.
const PAVEMENT_CHANCE := 0.35   # per desert region
const PAVEMENT_STONES := 1300

static func desert_pavement_profile(woodland: String) -> Dictionary:
	match woodland:
		"Cactus flats":
			return {"chance": 0.12, "min_radius": 4.0, "max_radius": 6.0, "stone_scale": 0.85}
		"Joshua tree desert":
			return {"chance": 0.8, "min_radius": 8.0, "max_radius": 11.0, "stone_scale": 1.6}
	return {"chance": PAVEMENT_CHANCE, "min_radius": 4.0, "max_radius": 7.0, "stone_scale": 1.0}

func region_pavement(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var prng := RandomNumberGenerator.new()
	prng.seed = hash(Vector3i(key.x, key.y, 3307))   # its own dice, so nothing else in the region changes
	var roll := prng.randf()
	if roll > 0.8:
		return
	var rect: Rect2 = m.stream.region_rect(key)
	# Find the lowest, flattest spot of the region's desert.
	var best := Vector2.INF
	var best_h := 0.35
	for k in 10:
		var p := rect.position + Vector2(prng.randf(), prng.randf()) * rect.size
		if terrain.biome_at(p.x, p.y) != Main.DESERT:
			continue
		var hh := terrain.dune_hollow(p.x, p.y)
		if hh > best_h:
			best_h = hh
			best = p
	if best == Vector2.INF or not inland(best.x, best.y) or terrain.near_pool(best.x, best.y, 3.0):
		return
	var profile := desert_pavement_profile(Woodlands.name_at(terrain, best.x, best.y, Main.DESERT))
	if roll > float(profile["chance"]):
		return
	var buckets: Dictionary = job["pebbles"]
	var radius := prng.randf_range(float(profile["min_radius"]), float(profile["max_radius"]))
	var lobe := prng.randf() * TAU
	for i in PAVEMENT_STONES:
		var a := prng.randf() * TAU
		# An uneven patch, denser in the middle, thinning out at a ragged edge.
		var edge := radius * (1.0 + 0.25 * sin(a * 3.0 + lobe) + 0.12 * sin(a * 7.0))
		var d := sqrt(prng.randf()) * edge
		var x := best.x + cos(a) * d
		var z := best.y + sin(a) * d
		if not rect.has_point(Vector2(x, z)) or terrain.biome_at(x, z) != Main.DESERT \
				or not inland(x, z) or terrain.near_pool(x, z, 1.3) \
				or terrain.dune_hollow(x, z) < 0.25 or near_obstacle(x, z, 0.3):
			continue
		var size := prng.randf_range(0.22, 0.5) * float(profile["stone_scale"]) * (1.0 - 0.45 * d / edge)
		var squash := Vector3(size, size * prng.randf_range(0.35, 0.55), size * prng.randf_range(0.75, 1.0))
		var bs := Basis.from_euler(Vector3(prng.randf_range(-0.08, 0.08), prng.randf_range(0.0, TAU), prng.randf_range(-0.08, 0.08))) * Basis().scaled(squash)
		var pos := Vector3(x, terrain.ground_height(x, z) - size * 0.18, z)
		var k2 := m.stream.region_key(x, z)
		if not buckets.has(k2):
			buckets[k2] = {"xf": [], "tint": [], "pos": [], "bodies": []}
		var b: Dictionary = buckets[k2]
		b["xf"].append(Transform3D(bs, pos))
		# Dark, varnished browns and near-blacks, a few paler ones among them.
		# (instance colours go to the shader as they are, so these are already the dark linear values)
		var g := prng.randf_range(0.03, 0.09) if prng.randf() < 0.8 else prng.randf_range(0.16, 0.28)
		b["tint"].append(Color(g * 1.3, g * 0.95, g * 0.65, 0.0))
		b["pos"].append(pos)
		b["bodies"].append(null)

func build_pebbles(job: Dictionary) -> void:
	var buckets: Dictionary = job["pebbles"]
	if pebble_mesh_shared == null:
		pebble_mesh_shared = SphereMesh.new()
		pebble_mesh_shared.radius = 0.5
		pebble_mesh_shared.height = 1.0
		pebble_mesh_shared.radial_segments = 8
		pebble_mesh_shared.rings = 5
		var psh := Shader.new()
		psh.code = PEBBLE_SHADER
		pebble_mat_shared = ShaderMaterial.new()
		pebble_mat_shared.shader = psh
		pebble_mat_shared.set_shader_parameter("fade_start", Main.GRASS_FADE_START)
		pebble_mat_shared.set_shader_parameter("fade_end", Main.GRASS_FADE_END)
	for key in buckets:
		var b: Dictionary = buckets[key]
		var xforms: Array = b["xf"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = pebble_mesh_shared
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
			mm.set_instance_color(i, b["tint"][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = pebble_mat_shared
		m.stream.region_node(key).add_child(mmi)
		var hidden := []
		hidden.resize(xforms.size())
		hidden.fill(0)
		m.stream.decor_sets.append({"mm": mm, "pos": b["pos"], "hidden": hidden, "bodies": b["bodies"], "rect": m.stream.region_rect(key)})
		recheck_dug_decor(m.stream.decor_sets[m.stream.decor_sets.size() - 1])

# A fallen log only lies in the forest, and its whole length too: one lying at the edge of the woods used to reach
# out over the open grass of the plains.
func forest_log_allowed(x: float, z: float, reach := 9.0) -> bool:
	if terrain.biome_at(x, z) != Main.FOREST:
		return false
	for i in 8:
		var a := TAU * float(i) / 8.0
		if terrain.biome_at(x + cos(a) * reach, z + sin(a) * reach) == Main.PLAINS:
			return false
	return true

# Everything that is built once and then shared, built now while the game opens, so none of it is first built the
# moment it comes into view (each took 10 to 500 ms, a stutter as you walked into a new kind of land): every tree
# kind's variants and their merged collision (trees.gd), the fallen logs, the landmarks, and every flower, mushroom and
# bush with its material, and the rare finds.
const PINE_LEAVES := [Color(0.60, 0.76, 0.74), Color(0.08, 0.28, 0.14)]   # add_plant's frosted and highland pines (add_pine)
func warm_caches() -> void:
	for step: Array in warm_steps():
		(step[1] as Callable).call()

# The same work as warm_caches, in steps the loading screen (main.gd) can show between: [what it is, the work].
# The trees come from the bake on disk when there is one (trees.gd), and only the kinds missing from it are built,
# then the bake is saved again.
var trees_built := false
func warm_steps() -> Array:
	var steps: Array = []
	steps.append(["Unpacking the trees", func() -> void:
		Trees.load_bake()
		trees_built = false])
	for kind: String in Trees.VARIANTS:
		steps.append(["Growing the trees: " + kind.replace("_", " "), func() -> void:
			trees_built = Trees.warm([kind]) or trees_built])
	steps.append(["Growing the pines", func() -> void:
		for leaf: Color in PINE_LEAVES:
			trees_built = Trees.warm(["pine"], leaf) or trees_built
		if trees_built:
			Trees.save_bake()])
	steps.append(["Felling logs", func() -> void:
		for variant in 2:
			var bark := Color(0.36, 0.25, 0.16) if variant == 0 else Color(0.46, 0.4, 0.32)
			for look in 15:
				var mesh := LogMaker.get_mesh(7.0, 0.9, bark, 11 + variant * 7 + look % 3, look % 5 < 3)
				if not mesh.has_meta("_static_collision_shape"):
					var shape := mesh.create_trimesh_shape()
					shape.backface_collision = true
					mesh.set_meta("_static_collision_shape", shape)
		for kind in range(1, 4):
			for variant in (3 if kind == 2 else 2):
				var lm := Flora.get_landmark_mesh(kind, variant)
				if not lm.has_meta("_static_collision_shape"):
					var shape := lm.create_trimesh_shape()
					shape.backface_collision = true
					lm.set_meta("_static_collision_shape", shape)
		if landmark_mat == null:
			landmark_mat = Flora.landmark_material()
		CornField.stalk_meshes()
		CornField.material()
		RareFinds.load_log()
		RareFinds.load_antler()])
	steps.append(["Planting flowers", func() -> void:
		for species in Flora.NAMES.size():
			Flora.get_mesh(species)
			if not flora_mats.has(species):
				flora_mats[species] = Flora.make_material(species, Main.GRASS_FADE_START, Main.GRASS_FADE_END)])
	return steps

# One big solid thing now and then: a fallen log, a hollow stump or a half-buried bottle cap. None on the plains
# (flora.gd LANDMARK_WEIGHTS), and no log reaching onto them.
func region_landmark(job: Dictionary) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	if rng.randf() > Main.LANDMARK_CHANCE:
		return
	var sp := region_spot(job, 6.0)
	var x := sp.x
	var z := sp.y
	if not inland(x, z) or terrain.near_pool(x, z, 1.8) or near_obstacle(x, z, 4.5):
		return
	if Vector2(x, z).distance_to(Main.STORAGE_XZ) < 12.0:
		return
	var kind := Flora.pick_landmark(terrain.biome_at(x, z), rng.randf())
	if kind < 0:
		return
	var variant := rng.randi() % (3 if kind == 2 else 2)
	if kind == 0 and not forest_log_allowed(x, z, 5.0):
		return
	var gy := terrain.ground_height(x, z)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	m.stream.region_node(m.stream.region_key(x, z)).add_child(body)
	var sink: float = [0.25, 0.2, 0.3, 0.2][kind]
	body.global_position = Vector3(x, gy - sink, z)
	var tilt_x := rng.randf_range(0.15, 0.35) if kind == 2 else 0.0
	var tilt_z := rng.randf_range(-0.2, 0.2) if kind == 2 else 0.0
	body.rotation = Vector3(tilt_x, rng.randf_range(0.0, TAU), tilt_z)

	var mi := MeshInstance3D.new()
	if kind == 0:
		# A fallen log (log_maker.gd): its middle line is at y = 0, so lift it to where the old one lay.
		var bark := Color(0.36, 0.25, 0.16) if variant == 0 else Color(0.46, 0.4, 0.32)
		var look := absi(int(x * 13.0) + int(z * 7.0))   # which of a few shapes, without using up the region's dice
		mi.mesh = LogMaker.get_mesh(7.0, 0.9, bark, 11 + variant * 7 + look % 3, look % 5 < 3)
		mi.material_override = LogMaker.material()
		mi.position = Vector3(0, 0.9, 0)
	else:
		mi.mesh = Flora.get_landmark_mesh(kind, variant)
		if landmark_mat == null:
			landmark_mat = Flora.landmark_material()
		mi.material_override = landmark_mat
	fade_far(mi)
	body.add_child(mi)

	MeshCollision.add(body, mi.mesh, mi.transform)
	var radius: float = [3.8, 1.5, 1.8, 1.4][kind]
	add_obstacle({"pos": Vector3(x, gy, z), "radius": radius})

# Flowers, mushrooms, cacti and moss. Each patch is one kind, picked from the biome's list (see flora.gd).
# How much of the original number of plants in each patch is kept: 1.0 is the old thickness. Lower it for fewer flowers,
# mushrooms and bushes. Glades (the open meadows with lots of flowers and mushrooms) have their own, lower, number.
const FLORA_DENSITY := 0.7
const GLADE_DENSITY := 0.4     # plants kept in each cluster
const GLADE_PATCH_KEEP := 0.6  # and the share of clusters kept

func meadow_flora_keep(x: float, z: float) -> bool:
	if meadow_flora_noise == null:
		meadow_flora_noise = FastNoiseLite.new()
		meadow_flora_noise.seed = 9237
		meadow_flora_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		meadow_flora_noise.frequency = 0.055
	var density := smoothstep(-0.35, 0.35, meadow_flora_noise.get_noise_2d(x, z))
	return spot_roll(x, z, 9261) < lerpf(0.18, 1.0, density)

func region_flora(job: Dictionary, count: int) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	var buckets: Dictionary = job["flora"]
	for c in count:
		var sp := region_spot(job, 0.0)
		var cx := sp.x
		var cz := sp.y
		if not inland(cx, cz) or terrain.near_pool(cx, cz):
			continue
		var kind0 := terrain.surface_kind(cx, cz)
		if kind0 == Blocks.MOUND or kind0 == Blocks.DEAD_MOUND or kind0 == Blocks.STONE or kind0 == Blocks.AIR:
			continue
		if Vector2(cx - m.storage_pos.x, cz - m.storage_pos.z).length() < Main.STORAGE_RADIUS + 3.0:
			continue
		if open_grassland(cx, cz):
			continue
		var biome := terrain.biome_at(cx, cz)
		# Each woodland has its own undergrowth: thick under spruce and redwood, open in birch woods (woodlands.gd).
		if rng.randf() > Woodlands.undergrowth(terrain, cx, cz, biome) / 1.6:
			continue
		var sd: float = terrain.stand_density(cx, cz)
		if sd < 1.0 and spot_roll(cx, cz, 23) > lerpf(0.45, 1.0, sd):
			continue   # open patches have less undergrowth too (not as bare as the trees)
		var species := Woodlands.pick_flora(terrain, cx, cz, biome, rng.randf())
		if species < 0:
			continue
		var info: Array = Flora.PATCH[species]
		var n := maxi(1, roundi(float(rng.randi_range(int(info[0]), int(info[1]))) * FLORA_DENSITY))
		var spread := float(info[2])
		var keep := true
		if species in GLADE_FLOWERS or species in GLADE_MUSHROOMS:
			if terrain.glade_at(cx, cz) > 0.25:
				keep = meadow_flora_keep(cx, cz)
		var patch_buckets: Dictionary = buckets if keep else {}
		for i in n:
			var x := cx + rng.randf_range(-spread, spread)
			var z := cz + rng.randf_range(-spread, spread)
			add_flora_instance(patch_buckets, species, x, z, rng)

# Plants one flora instance if the spot allows it.
func add_flora_instance(buckets: Dictionary, species: int, x: float, z: float, rng: RandomNumberGenerator, need_dry: bool = true) -> void:
	if not inland(x, z) or terrain.near_pool(x, z) or near_obstacle(x, z, 0.8) or open_grassland(x, z):
		return
	var k := terrain.surface_kind(x, z)
	if k == Blocks.MOUND or k == Blocks.DEAD_MOUND or k == Blocks.STONE or k == Blocks.AIR:
		return
	var sc := rng.randf_range(0.75, 1.3)
	var tilt := Vector3(rng.randf_range(-0.07, 0.07), rng.randf_range(0.0, TAU), rng.randf_range(-0.07, 0.07))
	if terrain.biome_at(x, z) == Main.DESERT:
		if species == 1:
			species = Flora.DESERT_POPPY
		if species == Flora.DESERT_MARIGOLD or species == Flora.DESERT_POPPY:
			var chance := lerpf(0.1, 0.75, terrain.dune_hollow(x, z))
			if terrain.near_pool(x, z, 1.8):
				chance = maxf(chance, 0.9)
			if spot_roll(x, z, 37) >= chance:
				return
	var base := Vector3(x, terrain.ground_height(x, z) - 0.08, z)
	var bs := Basis.from_euler(tilt) * Basis.from_scale(Vector3.ONE * sc)
	var key := m.stream.region_key(x, z)
	if not buckets.has(key):
		buckets[key] = {}
	if not buckets[key].has(species):
		buckets[key][species] = {"xf": [], "pos": []}
	buckets[key][species]["xf"].append(Transform3D(bs, base))
	buckets[key][species]["pos"].append(base)

# Lake banks: a narrow band round the water, made of what suits the kind of lake (lake_types.gd BANKS): cattails at
# the water's edge, then ferns, flowers or moss up the bank, and only the odd bush. Each lake has its own look
# (LakeTypes.bank_look): some bare, some lush, with open stretches of shore between the plants.
func region_shore(job: Dictionary, tries: int) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	var buckets: Dictionary = job["flora"]
	var mid := region_spot(job, Main.REGION_SIZE * 0.5 - 0.01)
	var lakes := []
	for p in terrain.pools_at(mid.x, mid.y):
		if p.get("lake", false):
			lakes.append(p)
	if lakes.is_empty():
		return
	for t in tries:
		var sp := region_spot(job, 0.0)
		for p in lakes:
			var r: float = p["radius"]
			var bank := LakeTypes.bank_of(p)
			var d := terrain.pool_dist(p, sp.x, sp.y)
			if d < r * 0.78 or d > r * float(bank[1]):
				continue
			var gh := terrain.ground_height(sp.x, sp.y)
			var level: float = p["level0"]
			if gh < level - 0.2:
				continue   # underwater
			# How thick the bank is here: the kind's, this lake's own, and its open stretches (a few gaps round it).
			var look := LakeTypes.bank_look(p)
			var ang := atan2(sp.y - float(p["z"]), sp.x - float(p["x"]))
			var patch := 0.5 + 0.5 * sin(ang * float(look[1]) + float(look[2]))
			if rng.randf() > float(bank[0]) * float(look[0]) * lerpf(0.15, 1.3, patch):
				continue
			var mix: Dictionary = (bank[2] as Dictionary).duplicate()
			var edge := gh <= level + 0.8
			if not edge:
				mix.erase(6)   # cattails stand in the wet edge only
			elif mix.has(6):
				mix[6] = float(mix[6]) * 3.0   # and are most of what grows there
			var species := 6
			var total := 0.0
			for k in mix:
				total += float(mix[k])
			var roll := rng.randf() * total
			for k in mix:
				roll -= float(mix[k])
				if roll <= 0.0:
					species = int(k)
					break
			var n := 3 if species == 6 else rng.randi_range(1, 3)
			for i in n:
				add_flora_instance(buckets, species, sp.x + rng.randf_range(-1.6, 1.6), sp.y + rng.randf_range(-1.6, 1.6), rng)

# Meadow flowers and mushrooms: dense patches of wildflowers with clusters of mushrooms among them.
const GLADE_FLOWERS := [0, 0, 1, 2, 3, 3, 4, 19, 22]      # daisy, poppy, lupine, buttercup, pink bloom, clover, dandelion
const GLADE_MUSHROOMS := [12, 13, 14, 15, 16]             # fly agaric, porcini, parasol, cluster, chanterelle

# A log cabin stands in the middle of some forest glades (see cabin.gd).
func region_cabin(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rect := m.stream.region_rect(key)
	var cx := floori((rect.position.x + Main.REGION_SIZE * 0.5) / float(Terrain.GLADE_CELL))
	var cz := floori((rect.position.y + Main.REGION_SIZE * 0.5) / float(Terrain.GLADE_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var site := terrain.glade_site(Vector2i(cx + dx, cz + dz))
			if site.is_empty() or not site.get("cabin", false):
				continue
			if m.stream.region_key(float(site["x"]), float(site["z"])) == key:
				Cabin.build(self, site, job)

# Plants the part of any corn field that falls inside this square (see corn_field.gd).
func region_cornfield(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rect := m.stream.region_rect(key)
	var mid := rect.get_center()
	if not terrain.farm_near(mid.x, mid.y, 40.0):
		return
	var cx := floori(mid.x / float(Terrain.FARM_CELL))
	var cz := floori(mid.y / float(Terrain.FARM_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var site := terrain.farm_site(Vector2i(cx + dx, cz + dz))
			if not site.is_empty():
				CornField.build_region(self, site, key, job)

func region_glade(job: Dictionary, tries: int, part := 0) -> void:
	# The first step looks whether any glade reaches this square; the later steps only carry on its tries, so the
	# square's dice are used exactly as when it was one step.
	if part == 0:
		var mid := region_spot(job, Main.REGION_SIZE * 0.5 - 0.01)
		var near := terrain.glade_at(mid.x, mid.y)
		var half := Main.REGION_SIZE * 0.5
		for o in [Vector2(-half, -half), Vector2(half, -half), Vector2(-half, half), Vector2(half, half)]:
			near = maxf(near, terrain.glade_at(mid.x + o.x, mid.y + o.y))
		job["glade_near"] = near
	if float(job.get("glade_near", 0.0)) <= 0.0:
		return   # no glade anywhere in this square
	var rng: RandomNumberGenerator = job["rng"]
	var buckets: Dictionary = job["flora"]
	for t in tries:
		var sp := region_spot(job, 0.0)
		var g := terrain.glade_at(sp.x, sp.y)
		if g < 0.25 or rng.randf() > g:
			continue
		if not inland(sp.x, sp.y) or terrain.near_pool(sp.x, sp.y):
			continue
		if Vector2(sp.x - m.storage_pos.x, sp.y - m.storage_pos.z).length() < Main.STORAGE_RADIUS + 3.0:
			continue
		if rng.randf() > GLADE_PATCH_KEEP:
			continue   # fewer clusters as well as fewer plants in each
		var mushroom := rng.randf() < 0.28
		var species: int = GLADE_MUSHROOMS[rng.randi() % GLADE_MUSHROOMS.size()] if mushroom else GLADE_FLOWERS[rng.randi() % GLADE_FLOWERS.size()]
		var info: Array = Flora.PATCH[species]
		var n := maxi(1, roundi(float(rng.randi_range(int(info[0]), int(info[1]))) * GLADE_DENSITY))
		var spread := float(info[2])
		var keep := meadow_flora_keep(sp.x, sp.y)
		var patch_buckets: Dictionary = buckets if keep else {}
		for i in n:
			add_flora_instance(patch_buckets, species, sp.x + rng.randf_range(-spread, spread), sp.y + rng.randf_range(-spread, spread), rng)

const SOLID_BARREL := 7    # flora kinds that are solid (see the list of names in flora.gd)
const SOLID_SAGUARO := 8
const SOLID_BARREL_BLOOM := 28

func build_flora(job: Dictionary) -> void:
	var buckets: Dictionary = job["flora"]
	for key in buckets:
		for species in buckets[key]:
			if not flora_mats.has(species):
				flora_mats[species] = Flora.make_material(species, Main.GRASS_FADE_START, Main.GRASS_FADE_END)
			var xforms: Array = buckets[key][species]["xf"]
			var positions: Array = buckets[key][species]["pos"]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = Flora.get_mesh(species)
			mm.instance_count = xforms.size()
			for i in xforms.size():
				mm.set_instance_transform(i, xforms[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = flora_mats[species]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.stream.region_node(key).add_child(mmi)
			var hidden := []
			hidden.resize(positions.size())
			hidden.fill(0)
			var entry := {"mm": mm, "pos": positions, "hidden": hidden, "rect": m.stream.region_rect(key), "species": species}
			# Cacti are solid: the barrel cactus and the small saguaro get a body each (gone again if the ground under them is dug away).
			if species == SOLID_BARREL or species == SOLID_SAGUARO or species == SOLID_BARREL_BLOOM:
				var bodies := []
				for i in xforms.size():
					var xf: Transform3D = xforms[i]
					var sc := xf.basis.get_scale().y
					var body := StaticBody3D.new()
					body.collision_layer = 1
					body.collision_mask = 0
					body.set_meta("climbable", true)
					var cs := CollisionShape3D.new()
					var cap := CapsuleShape3D.new()
					if species != SOLID_SAGUARO:
						cap.radius = 0.5 * sc
						cap.height = 1.0 * sc
						cs.position = Vector3(0, 0.45 * sc, 0)
					else:
						cap.radius = 0.34 * sc
						cap.height = 2.4 * sc
						cs.position = Vector3(0, 1.2 * sc, 0)
					cs.shape = cap
					body.add_child(cs)
					m.stream.region_node(key).add_child(body)
					body.global_position = xf.origin
					bodies.append(body)
				entry["bodies"] = bodies
			m.stream.decor_sets.append(entry)
			recheck_dug_decor(m.stream.decor_sets[m.stream.decor_sets.size() - 1])

# Resources sit at fixed spots. Each spot grows its resource back some time after you take it.
# ---------- Under the lake ----------
# Lake regions get shells on the bed, freshwater plants, stones, branches and litter on the bed, lily pads on the surface and fish. Shells are
# ordinary pickup sites (so they come back after being taken); the rest is rebuilt with the region.

func region_lake(job: Dictionary) -> void:
	var rkey: Vector2i = job["key"]
	var rect := m.stream.region_rect(rkey)
	var cx := rect.position.x + Main.REGION_SIZE * 0.5
	var cz := rect.position.y + Main.REGION_SIZE * 0.5
	var lake: Dictionary = {}
	for p in terrain.pools_at(cx, cz):
		if p.get("lake", false):
			lake = p
	if lake.is_empty():
		return
	var r: float = lake["radius"]
	var mid_d := terrain.pool_dist(lake, cx, cz) / r   # as a share of the lake's radius
	if mid_d > 0.82 + 26.0 / r:
		return   # this region is nowhere near the water
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(rkey.x, rkey.y, 9001))
	var level: float = lake["level0"]
	var node := m.stream.region_node(rkey)
	var lt := LakeTypes.of(lake)   # what kind of lake this is (lake_types.gd)
	var kind := str(lake.get("type", "clear"))

	# Shell sites on the bed (first time only: after that the site list brings them back).
	if not lake_sites_made.has(rkey):
		lake_sites_made[rkey] = true
		if not region_sites.has(rkey):
			region_sites[rkey] = []
		for t in Main.LAKE_SHELL_TRIES:
			var sp := lake_spot(rect, rng)
			var f := terrain.pool_dist(lake, sp.x, sp.y) / r
			if f < 0.22 or f > 0.78:
				continue
			var gh := terrain.ground_height(sp.x, sp.y)
			if gh > level - 2.0:
				continue
			pickup_sites.append({"pos": Vector3(sp.x, gh + 0.3, sp.y), "kind": "shell"})
			region_sites[rkey].append(pickup_sites.size() - 1)
			spawn_pickup(pickup_sites.size() - 1)

	# Water plants: how many, and which, by the kind of lake.
	var plant_mix: Array = lt["plants"][1]
	for t in int(Main.LAKE_PLANT_TRIES * float(lt["plants"][0])):
		var sp := lake_spot(rect, rng)
		var f := terrain.pool_dist(lake, sp.x, sp.y) / r
		if f < 0.12 or f > 0.8:
			continue
		var gh := terrain.ground_height(sp.x, sp.y)
		var water_h := level - gh
		if water_h < 1.6:
			continue
		var pos := Vector3(sp.x, gh - 0.05, sp.y)
		match LakeTypes.weighted(plant_mix, rng.randf()):
			0: LakeLife.kelp(node, pos, water_h - 0.6, rng)       # pondweed
			1: LakeLife.seagrass(node, pos, rng)                  # tape grass
			_: LakeLife.sea_cabbage(node, pos, rng)               # milfoil

	# The bed itself: stones, sunken branches and logs, leaf litter, mussels and snails, stonewort (lake_bed.gd). It is
	# the slow part of a lake (tens of milliseconds), so it is made a few tries per step, and everything after it waits
	# its turn in later steps; spawn_later keeps them in order, so the region's dice are rolled just as before.
	var bed := LakeBed.start(Vector3(cx, 0.0, cz), func() -> Vector2: return lake_spot(rect, rng),
		func(x: float, z: float) -> float: return terrain.ground_height(x, z),
		func(x: float, z: float) -> float: return terrain.pool_dist(lake, x, z) / r,
		level, rng, lt["bed"], forest_log_allowed)
	var lj := {"job": job, "key": rkey, "node": node, "lake": lake, "rect": rect, "rng": rng, "level": level, "r": r,
		"lt": lt, "mid_d": mid_d}
	var left := Main.LAKE_BED_TRIES
	while left > 0:
		spawn_later(job, lake_bed_part.bind(lj, bed, mini(left, LAKE_BED_TRIES_PER_STEP)))
		left -= LAKE_BED_TRIES_PER_STEP
	spawn_later(job, lake_bed_finish.bind(lj, bed))
	spawn_later(job, lake_extras.bind(lj))
	spawn_later(job, lake_lilies.bind(lj))
	spawn_later(job, lake_fish.bind(lj))

const LAKE_BED_TRIES_PER_STEP := 6

# A lake's later steps do nothing if its region was unloaded in the meantime.
func lake_here(lj: Dictionary) -> bool:
	var node: Node = lj["node"]
	return is_instance_valid(node) and m.stream.region_nodes.get(lj["key"]) == node

func lake_bed_part(lj: Dictionary, bed: Dictionary, tries: int) -> void:
	if lake_here(lj):
		LakeBed.part(bed, tries)

func lake_bed_finish(lj: Dictionary, bed: Dictionary) -> void:
	if lake_here(lj):
		LakeBed.finish(bed, lj["node"])

# What only some kinds of lake have: reed beds, drowned trees, duckweed, ice, palms, shore rocks.
func lake_extras(lj: Dictionary) -> void:
	if lake_here(lj):
		LakeExtras.region(self, lj["job"], lj["lake"], lj["rect"], lj["rng"])

# Lily pads: small clusters, so there is usually one to swim to.
func lake_lilies(lj: Dictionary) -> void:
	if not lake_here(lj):
		return
	var lake: Dictionary = lj["lake"]
	var rect: Rect2 = lj["rect"]
	var rng: RandomNumberGenerator = lj["rng"]
	var level: float = lj["level"]
	var r: float = lj["r"]
	var node: Node3D = lj["node"]
	var placed: Array[Vector2] = []
	var clusters := roundi((1.0 + (1.0 if rng.randf() < 0.45 else 0.0)) * float(lj["lt"]["lilies"]))
	for c_i in clusters:
		for t in 12:
			var sp := lake_spot(rect, rng)
			var f := terrain.pool_dist(lake, sp.x, sp.y) / r
			if f < 0.3 or f > 0.8:
				continue
			if level - terrain.ground_height(sp.x, sp.y) < 1.6:
				continue
			var ok := true
			for q in placed:
				if q.distance_to(sp) < 6.0:
					ok = false
			if not ok:
				continue
			var n := rng.randi_range(1, 3)
			for i in n:
				var a := rng.randf() * TAU
				var off := Vector2(cos(a), sin(a)) * (0.0 if i == 0 else rng.randf_range(2.4, 3.6))
				var pp := sp + off
				if terrain.pool_dist(lake, pp.x, pp.y) / r > 0.82 or level - terrain.ground_height(pp.x, pp.y) < 1.2:
					continue
				var pad := LilyPad.new()
				pad.lake = lake
				pad.radius = rng.randf_range(1.7, 2.6)
				pad.flower = rng.randf() < 0.3
				pad.stem_depth = level - terrain.ground_height(pp.x, pp.y)
				node.add_child(pad)
				pad.global_position = Vector3(pp.x, level + 0.02, pp.y)
				placed.append(pp)
			break

# Fish: only where the water is deep, a few aggressive among many passive. Each one is made in a step of its own.
func lake_fish(lj: Dictionary) -> void:
	if not lake_here(lj) or float(lj["mid_d"]) >= 0.72:
		return
	var lake: Dictionary = lj["lake"]
	var rect: Rect2 = lj["rect"]
	var rng: RandomNumberGenerator = lj["rng"]
	var level: float = lj["level"]
	var r: float = lj["r"]
	for i in int(Main.FISH_PER_REGION + rng.randf()):
		var sp := lake_spot(rect, rng)
		if terrain.pool_dist(lake, sp.x, sp.y) / r > 0.7:
			continue
		var gh := terrain.ground_height(sp.x, sp.y)
		if level - gh < 2.5:
			continue
		var y := rng.randf_range(gh + 0.8, level - 0.9)
		var fish_mix: Array = lj["lt"]["fish"]
		var aggressive := rng.randf() < float(fish_mix[0])
		var species := LakeTypes.weighted(fish_mix[1], rng.randf())
		spawn_later(lj["job"], func() -> void: m.pop.spawn_fish(Vector3(sp.x, y, sp.y), lake, aggressive, species))

# A random point inside a region.
func lake_spot(rect: Rect2, rng: RandomNumberGenerator) -> Vector2:
	return Vector2(
		rect.position.x + rng.randf_range(1.0, Main.REGION_SIZE - 1.0),
		rect.position.y + rng.randf_range(1.0, Main.REGION_SIZE - 1.0))

func region_pickups(job: Dictionary) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	var rkey: Vector2i = job["key"]
	if region_sites.has(rkey):
		for i in region_sites[rkey]:
			job["items"].append(["pickup", i])   # each one is made in its own step
		return
	region_sites[rkey] = []
	for i in int(Main.PICKUPS_PER_REGION + rng.randf()):
		var sp := region_spot(job, 2.0)
		var x := sp.x
		var z := sp.y
		if not inland(x, z):
			continue
		if Vector2(x, z).distance_to(Vector2(m.storage_pos.x, m.storage_pos.z)) < 6.0:
			continue
		if terrain.near_pool(x, z) or near_obstacle(x, z, 2.0):
			continue
		var biome := terrain.biome_at(x, z)
		var options: Array = Main.BIOME_RESOURCES[biome]
		var kind: String = options[rng.randi() % options.size()]
		if biome == Main.PLAINS and spot_roll(x, z, 53) >= PLAINS_RESOURCE_DENSITY:
			continue
		pickup_sites.append({
			"pos": Vector3(x, terrain.ground_height(x, z) + 0.3, z),
			"kind": kind,
		})
		region_sites[rkey].append(pickup_sites.size() - 1)
		job["items"].append(["pickup", pickup_sites.size() - 1])

# Each region has a fixed boss roll. A boss only spawns in a region whose roll is the lowest among
# every region within BOSS_SPACING regions that would also hold one, so two bosses are never close.
func boss_roll_of(key: Vector2i) -> float:
	return float(hash(Vector3i(key.x, key.y, 777)) & 0xFFFFF) / float(0x100000)

func boss_allowed(key: Vector2i) -> bool:
	var mine := boss_roll_of(key)
	if mine >= Main.BOSS_CHANCE:
		return false
	for dx in range(-Main.BOSS_SPACING, Main.BOSS_SPACING + 1):
		for dy in range(-Main.BOSS_SPACING, Main.BOSS_SPACING + 1):
			if dx == 0 and dy == 0:
				continue
			var other := boss_roll_of(Vector2i(key.x + dx, key.y + dy))
			if other < Main.BOSS_CHANCE and (other < mine or (other == mine and (dx < 0 or (dx == 0 and dy < 0)))):
				return false
	return true

# part 0 fireflies, 1 spiders, 2 beetles, 3 centipedes, 4 dragonflies, 5 the boss roll. Run in that order, so the region's random
# numbers are used in the same order as before.
const SWAMP_EXTRA_FIREFLIES := 2

# Creatures take a few milliseconds each to make, so a region's are made one per step, straight after the step that
# chose them (region_step). Where they go and every roll of the region's dice are still decided in that step.
func spawn_later(job: Dictionary, spawn: Callable) -> void:
	if not job.has("spawns"):
		job["spawns"] = []
	(job["spawns"] as Array).append(spawn)

func region_creatures(job: Dictionary, part: int) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	var rkey: Vector2i = job["key"]
	if part == 0:
		for i in int(Main.FIREFLIES_PER_REGION + rng.randf()):
			var sp := region_spot(job, 3.0)
			if inland(sp.x, sp.y, true) and rng.randf() <= Main.FIREFLY_CHANCE[terrain.biome_at(sp.x, sp.y)]:
				var fp := Vector3(sp.x, terrain.air_floor(sp.x, sp.y) + 3.0, sp.y)
				spawn_later(job, func() -> void: m.pop.spawn_firefly(fp))
		# The swamp gets more: clouds of them over the still water at night. Their own dice.
		var mid := region_spot(job, Main.REGION_SIZE * 0.5 - 0.01)
		if terrain.biome_weights(mid.x, mid.y)[3] > 0.5:
			var frng := RandomNumberGenerator.new()
			frng.seed = hash(Vector3i(rkey.x, rkey.y, 7171))
			for i in SWAMP_EXTRA_FIREFLIES:
				var fx := mid.x + frng.randf_range(-14.0, 14.0)
				var fz := mid.y + frng.randf_range(-14.0, 14.0)
				if inland(fx, fz, true):
					var fp := Vector3(fx, terrain.air_floor(fx, fz) + frng.randf_range(1.5, 4.0), fz)
					spawn_later(job, func() -> void: m.pop.spawn_firefly(fp))
	if part == 1:
		for i in int(Main.SPIDERS_PER_REGION + rng.randf()):
			var sp := region_spot(job, 4.0)
			if not inland(sp.x, sp.y):
				continue
			if sp.distance_to(Main.STORAGE_XZ) < 14.0 or terrain.near_pool(sp.x, sp.y, 2.0) or near_obstacle(sp.x, sp.y, 2.0):
				continue
			if terrain.biome_at(sp.x, sp.y) == Main.SWAMP:
				continue   # no spiders in the swamp
			var p := Vector3(sp.x, terrain.ground_height(sp.x, sp.y) + 0.5, sp.y)
			spawn_later(job, func() -> void: m.pop.spawn_spider(p))
	if part == 2:
		for i in int(Main.BEETLES_PER_REGION + rng.randf()):
			var sp := region_spot(job, 4.0)
			if not inland(sp.x, sp.y) or rng.randf() > Main.BEETLE_CHANCE[terrain.biome_at(sp.x, sp.y)]:
				continue
			if sp.distance_to(Main.STORAGE_XZ) < 14.0 or terrain.near_pool(sp.x, sp.y, 2.0) or near_obstacle(sp.x, sp.y, 2.0):
				continue
			var p := Vector3(sp.x, terrain.ground_height(sp.x, sp.y) + 0.5, sp.y)
			spawn_later(job, func() -> void: m.pop.spawn_beetle(p))
	if part == 3:
		for i in int(Main.CENTIPEDES_PER_REGION + rng.randf()):
			var sp := region_spot(job, 4.0)
			if not inland(sp.x, sp.y) or rng.randf() > Main.CENTIPEDE_CHANCE[terrain.biome_at(sp.x, sp.y)]:
				continue
			if sp.distance_to(Main.STORAGE_XZ) < 14.0 or terrain.near_pool(sp.x, sp.y, 2.0) or near_obstacle(sp.x, sp.y, 2.0):
				continue
			var p := Vector3(sp.x, terrain.ground_height(sp.x, sp.y) + 0.5, sp.y)
			spawn_later(job, func() -> void: m.pop.spawn_centipede(p))
	if part == 4:
		for i in int(Main.DRAGONFLIES_PER_REGION + rng.randf()):
			var sp := region_spot(job, 4.0)
			if not inland(sp.x, sp.y, true) or rng.randf() > Main.DRAGONFLY_CHANCE[terrain.biome_at(sp.x, sp.y)]:
				continue
			if sp.distance_to(Main.STORAGE_XZ) < 30.0:
				continue   # none right over the start
			var p := Vector3(sp.x, terrain.air_floor(sp.x, sp.y) + randf_range(7.0, 12.0), sp.y)
			spawn_later(job, func() -> void: m.pop.spawn_dragonfly(p))
	if part != 5:
		return
	# Now and then a region holds a boss: one big, tough creature of the same kinds.
	var boss_roll := rng.randf()
	if boss_roll < Main.BOSS_CHANCE and boss_allowed(rkey):
		var bp := region_spot(job, 6.0)
		# Each boss lives in its own biome only (Main.BOSS_HOMES); a biome with no boss gets none.
		var here := terrain.biome_at(bp.x, bp.y)
		var options: Array = []
		for k in Population.BOSS_KINDS:
			if here in Main.BOSS_HOMES[k]:
				options.append(k)
		var kind: String = options[rng.randi() % options.size()] if not options.is_empty() else ""
		if kind != "" and inland(bp.x, bp.y) and bp.distance_to(Main.STORAGE_XZ) > 80.0 and not terrain.near_pool(bp.x, bp.y, 3.0) and not near_obstacle(bp.x, bp.y, 3.0):
			m.pop.spawn_boss(kind, Vector3(bp.x, terrain.ground_height(bp.x, bp.y) + 0.5, bp.y))
