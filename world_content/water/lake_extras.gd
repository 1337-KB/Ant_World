class_name LakeExtras
extends RefCounted

# What only some kinds of lake have (lake_types.gd), made one region at a time with the rest of the lake:
#   reed lake    cattail beds reaching out into the shallows, and dead trees standing drowned in the water
#   bog lake     cattails and floating mats of bog moss along the edge
#   weedy pond   cattails, and drifts of duckweed covering the still water near the banks
#   clear lake   rocks along the shore
#   mountain lake  rocks along the shore, more of them
#   frozen lake  plates of ice along the edge
#   oasis        palms round the water
#   waterhole    a few acacias and dead trees standing back from the mud

static var float_mat: StandardMaterial3D
static var ice_mat: StandardMaterial3D

static func region(c: Content, job: Dictionary, lake: Dictionary, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var kind := str(lake.get("type", "clear"))
	var r: float = lake["radius"]
	var level: float = lake["level0"]
	var node := c.m.stream.region_node(job["key"])
	var depth_at := func(x: float, z: float) -> float: return level - c.terrain.ground_height(x, z)
	var share := func(x: float, z: float) -> float: return c.terrain.pool_dist(lake, x, z) / r
	match kind:
		"reed":
			cattails(c, node, rect, rng, depth_at, share, 26, 1.4)
			drowned_trees(c, rect, rng, depth_at, share)
		"bog":
			cattails(c, node, rect, rng, depth_at, share, 14, 0.9)
			floating(c, node, rect, rng, depth_at, share, level, "moss")
		"green":
			cattails(c, node, rect, rng, depth_at, share, 10, 0.9)
			floating(c, node, rect, rng, depth_at, share, level, "duckweed")
		"clear":
			shore_rocks(c, rect, rng, lake, 3)
		"tarn":
			shore_rocks(c, rect, rng, lake, 7)
		"icy":
			shore_rocks(c, rect, rng, lake, 3)
			ice(c, node, rect, rng, depth_at, share, level)
		"oasis":
			bank_trees(c, rect, rng, lake, "palm", 7)
		"waterhole":
			bank_trees(c, rect, rng, lake, "acacia", 2)
			bank_trees(c, rect, rng, lake, "dead", 1)

static func spot(rect: Rect2, rng: RandomNumberGenerator) -> Vector2:
	return Vector2(rect.position.x + rng.randf_range(1.0, rect.size.x - 1.0), rect.position.y + rng.randf_range(1.0, rect.size.y - 1.0))

# Beds of cattails standing in the shallows (up to max_depth of water), drawn like the other plants.
static func cattails(c: Content, node: Node3D, rect: Rect2, rng: RandomNumberGenerator, depth_at: Callable, share: Callable, tries: int, max_depth: float) -> void:
	var xforms: Array = []
	for t in tries:
		var sp := spot(rect, rng)
		var d: float = depth_at.call(sp.x, sp.y)
		if d < -0.3 or d > max_depth or float(share.call(sp.x, sp.y)) > 1.0:
			continue
		for i in rng.randi_range(5, 12):
			var x := sp.x + rng.randf_range(-1.8, 1.8)
			var z := sp.y + rng.randf_range(-1.8, 1.8)
			var dd: float = depth_at.call(x, z)
			if dd < -0.3 or dd > max_depth:
				continue
			var gy := c.terrain.ground_height(x, z) - 0.08
			var sc := rng.randf_range(0.8, 1.35) * (1.0 + maxf(dd, 0.0) * 0.4)   # taller where the water is deeper
			var bs := Basis.from_euler(Vector3(rng.randf_range(-0.06, 0.06), rng.randf() * TAU, rng.randf_range(-0.06, 0.06))) * Basis.from_scale(Vector3.ONE * sc)
			xforms.append(Transform3D(bs, Vector3(x, gy, z)))
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Flora.get_mesh(6)
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if not c.flora_mats.has(6):
		c.flora_mats[6] = Flora.make_material(6, Main.GRASS_FADE_START, Main.GRASS_FADE_END)
	mmi.material_override = c.flora_mats[6]
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mmi)

static func drowned_trees(c: Content, rect: Rect2, rng: RandomNumberGenerator, depth_at: Callable, share: Callable) -> void:
	for t in 5:
		if rng.randf() > 0.45:
			continue
		var sp := spot(rect, rng)
		var d: float = depth_at.call(sp.x, sp.y)
		if d < 0.3 or d > 2.2 or c.near_obstacle(sp.x, sp.y, 4.0):
			continue
		Trees.place(c, sp.x, sp.y, rng, "dead")

static func shore_rocks(c: Content, rect: Rect2, rng: RandomNumberGenerator, lake: Dictionary, tries: int) -> void:
	var r: float = lake["radius"]
	var biome := c.terrain.biome_at(rect.get_center().x, rect.get_center().y)
	for t in tries:
		var sp := spot(rect, rng)
		var f := c.terrain.pool_dist(lake, sp.x, sp.y) / r
		if f < 0.74 or f > 0.98 or c.near_obstacle(sp.x, sp.y, 2.0):
			continue
		c.add_rock(sp.x, sp.y, rng.randf_range(0.6, 1.8), rng, biome)

static func bank_trees(c: Content, rect: Rect2, rng: RandomNumberGenerator, lake: Dictionary, kind: String, tries: int) -> void:
	var r: float = lake["radius"]
	for t in tries:
		var sp := spot(rect, rng)
		var f := c.terrain.pool_dist(lake, sp.x, sp.y) / r
		if f < 0.92 or f > 1.4 or c.near_obstacle(sp.x, sp.y, 5.0) or not c.inland(sp.x, sp.y):
			continue
		if kind == "acacia":
			c.add_acacia(sp.x, sp.y, rng)
		else:
			Trees.place(c, sp.x, sp.y, rng, kind)

static func vc_material(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.6
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1, 1, 1, alpha)
	return m

# Floating plants on still water near the bank: duckweed (a scatter of tiny bright green leaves, crowding
# into drifts) or bog moss (soft, lumpy, yellow-green and rust mats).
static func floating(c: Content, node: Node3D, rect: Rect2, rng: RandomNumberGenerator, depth_at: Callable, share: Callable, level: float, what: String) -> void:
	var b := Flora.Builder.new()
	var centre := Vector3(rect.get_center().x, level, rect.get_center().y)
	for t in 14:
		var sp := spot(rect, rng)
		var d: float = depth_at.call(sp.x, sp.y)
		if d < 0.15 or d > (3.0 if what == "duckweed" else 1.2):
			continue
		var n := rng.randi_range(80, 180) if what == "duckweed" else rng.randi_range(10, 20)
		var spread := rng.randf_range(2.0, 4.0)
		for i in n:
			var a := rng.randf() * TAU
			var rr := sqrt(rng.randf()) * spread
			var x := sp.x + cos(a) * rr
			var z := sp.y + sin(a) * rr
			if float(depth_at.call(x, z)) < 0.1:
				continue
			var p := Vector3(x, level + 0.03, z) - centre
			if what == "duckweed":
				var s := rng.randf_range(0.05, 0.09)
				var col := Color(0.4, 0.56, 0.14).lerp(Color(0.52, 0.62, 0.2), rng.randf())
				FloraModels.blob(b, p, Vector3(s, 0.012, s * 0.8), col, 5, 2, Basis(Vector3.UP, rng.randf() * TAU))
			else:
				var s := rng.randf_range(0.25, 0.6)
				var col := Color(0.45, 0.5, 0.18).lerp(Color(0.55, 0.32, 0.14), rng.randf() * 0.5)
				FloraModels.blob(b, p + Vector3(0, 0.02, 0), Vector3(s, 0.07, s * rng.randf_range(0.7, 1.0)), col, 8, 3, Basis(Vector3.UP, rng.randf() * TAU))
	if b.verts.is_empty():
		return
	if float_mat == null:
		float_mat = vc_material(1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = b.build()
	mi.material_override = float_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	mi.global_position = centre
	c.fade_far(mi)

# Plates of ice along the shallows of a frozen lake: flat, ragged-edged, white over blue-grey, partly clear.
static func ice(c: Content, node: Node3D, rect: Rect2, rng: RandomNumberGenerator, depth_at: Callable, share: Callable, level: float) -> void:
	var b := Flora.Builder.new()
	var centre := Vector3(rect.get_center().x, level, rect.get_center().y)
	for t in 10:
		var sp := spot(rect, rng)
		var d: float = depth_at.call(sp.x, sp.y)
		if d < 0.0 or d > 2.5:
			continue
		var size := rng.randf_range(2.0, 5.0)
		var seed := rng.randf() * 100.0
		var p0 := Vector3(sp.x, level + 0.04, sp.y) - centre
		FloraModels.grid(b, 3, 16, true, true,
			func(u: float, v: float) -> Vector3:
				var a := v * TAU
				var edge := 1.0 + 0.25 * sin(a * 3.0 + seed) + 0.15 * sin(a * 7.0 + seed * 2.0) + 0.08 * sin(a * 13.0 + seed)
				return p0 + Vector3(cos(a) * size * edge * u, 0.02 * (1.0 - u), sin(a) * size * edge * u),
			func(u: float, v: float) -> Color:
				return Color(0.88, 0.92, 0.96).lerp(Color(0.62, 0.72, 0.8), 0.5 + 0.5 * sin(v * 19.0 + seed) * u))
	if b.verts.is_empty():
		return
	if ice_mat == null:
		ice_mat = vc_material(0.82)
		ice_mat.roughness = 0.15
		ice_mat.metallic_specular = 0.8
	var mi := MeshInstance3D.new()
	mi.mesh = b.build()
	mi.material_override = ice_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	mi.global_position = centre
	c.fade_far(mi)
