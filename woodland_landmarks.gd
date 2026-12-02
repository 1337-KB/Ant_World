class_name WoodlandLandmarks
extends RefCounted

# One kind of landmark per forest woodland (woodlands.gd), dotted about every few hundred units, so each
# forest has something you would only find there:
#   Oak woodland       a ring of mossy standing boulders
#   Birch grove        a fairy ring of pale mushrooms
#   Autumn maple wood  a fallen maple log, heaped with red and gold leaves
#   Spruce taiga       a scatter of giant fallen spruce cones
#   Ancient grove      a fallen giant redwood, a log so big you can walk along it like a road
# content.gd calls region() for every region as it is made.

const CHANCE := 0.006   # per 32-unit region: about one every 400 units

static func region(c: Content, job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 9133))   # its own dice, so the rest of the region is unchanged
	if rng.randf() > CHANCE:
		return
	var rect: Rect2 = c.m.stream.region_rect(key)
	var x := rect.get_center().x
	var z := rect.get_center().y
	if not c.inland(x, z) or c.terrain.near_pool(x, z, 12.0) or c.near_obstacle(x, z, 8.0):
		return
	if c.terrain.streams != null and c.terrain.streams.near(x, z, 30.0):
		return
	var biome := c.terrain.biome_at(x, z)
	if biome != Main.FOREST:
		return
	match Woodlands.name_at(c.terrain, x, z, biome):
		"Oak woodland": stone_ring(c, x, z, rng)
		"Birch grove": fairy_ring(c, job, x, z, rng)
		"Autumn maple wood": fallen_log(c, job, x, z, rng, rng.randf_range(22.0, 30.0), rng.randf_range(1.8, 2.4), Color(0.3, 0.27, 0.24), "maple")
		"Spruce taiga": cones(c, x, z, rng)
		"Ancient grove": fallen_log(c, job, x, z, rng, rng.randf_range(55.0, 70.0), rng.randf_range(4.2, 5.2), Color(0.5, 0.22, 0.12), "redwood")

static func stone_ring(c: Content, x: float, z: float, rng: RandomNumberGenerator) -> void:
	var n := rng.randi_range(7, 9)
	var R := rng.randf_range(9.0, 12.0)
	var spin := rng.randf() * TAU
	for i in n:
		var a := spin + TAU * float(i) / float(n) + rng.randf_range(-0.1, 0.1)
		c.add_rock(x + cos(a) * R, z + sin(a) * R, rng.randf_range(1.9, 2.8), rng, Main.FOREST)
	c.add_rock(x, z, 1.4, rng, Main.FOREST)   # a low stone in the middle

static func fairy_ring(c: Content, job: Dictionary, x: float, z: float, rng: RandomNumberGenerator) -> void:
	var buckets: Dictionary = job["flora"]
	var R := rng.randf_range(5.5, 8.0)
	var n := rng.randi_range(18, 26)
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf_range(-0.08, 0.08)
		var d := R + rng.randf_range(-0.5, 0.5)
		c.add_flora_instance(buckets, 14 if rng.randf() < 0.7 else 13, x + cos(a) * d, z + sin(a) * d, rng)   # parasols and porcini

# A log lying on the ground: bark on the outside, pale rings on the cut ends, and a heap of leaves (maple)
# or moss and ferns (redwood) along its top. It is solid, so you can climb on and walk along it.
static func fallen_log(c: Content, job: Dictionary, x: float, z: float, rng: RandomNumberGenerator, length: float, radius: float, bark: Color, kind: String) -> void:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var half := length * 0.5
	var a := Vector3(-half, 0, 0)
	var b := Vector3(half, 0, 0)
	OakTree.limb(wb, a, b, radius, radius * 0.9, bark, 16)
	# Cut ends: pale, ringed wood.
	for e in [[a, radius], [b, radius * 0.9]]:
		var cm := CylinderMesh.new()
		cm.top_radius = float(e[1]) * 0.92
		cm.bottom_radius = float(e[1]) * 0.92
		cm.height = 0.3
		cm.radial_segments = 16
		cm.rings = 1
		wb.add(cm, Transform3D(Basis(Vector3.BACK, PI * 0.5), e[0]), Color(0.62, 0.48, 0.32))
	# A broken stub of a branch or two.
	for k in 2:
		var p := Vector3(rng.randf_range(-half * 0.6, half * 0.6), 0, 0)
		var dir := Vector3(rng.randf_range(-0.3, 0.3), 1.0, rng.randf_range(-1.0, 1.0)).normalized()
		OakTree.limb(wb, p + dir * radius * 0.8, p + dir * (radius + rng.randf_range(2.0, 4.0)), radius * 0.25, radius * 0.12, bark, 6)
	if kind == "redwood":
		# A root plate standing up at one end.
		for k in 9:
			var ang := TAU * float(k) / 9.0
			var dir := Vector3(0, sin(ang), cos(ang))
			OakTree.limb(wb, a, a + dir * radius * rng.randf_range(1.6, 2.3) + Vector3(-1.0, 0, 0), radius * 0.35, radius * 0.1, bark.darkened(0.2), 6)
	# The heap on top.
	var steps := int(length / 2.2)
	for i in steps:
		var t := (float(i) + rng.randf_range(0.0, 0.8)) / float(steps)
		var p := Vector3(lerpf(-half, half, t), radius * 0.85, rng.randf_range(-radius * 0.5, radius * 0.5))
		if kind == "maple":
			var pal := [Color(0.5, 0.1, 0.04), Color(0.88, 0.32, 0.06), Color(1.0, 0.7, 0.16)]
			MoreTrees.raw_card(lb, p, rng.randf_range(1.8, 2.6), MoreTrees.vivid(pal[rng.randi() % 3]), Vector3.UP)
		else:
			lb.add_card(p, rng.randf_range(2.4, 3.4), Color(0.12, 0.26, 0.06).lerp(Color(0.26, 0.4, 0.1), rng.randf()), (Vector3.UP + Vector3(0, 0, p.z) * 0.2).normalized())
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	c.m.stream.region_node(c.m.stream.region_key(x, z)).add_child(body)
	var gy := minf(c.terrain.ground_height(x - half * 0.7, z), c.terrain.ground_height(x + half * 0.7, z))
	gy = minf(gy, c.terrain.ground_height(x, z))
	body.global_position = Vector3(x, gy + radius * 0.55, z)
	body.rotation.y = rng.randf() * TAU
	body.set_meta("climbable", true)
	var wood := MeshInstance3D.new()
	wood.mesh = wb.build()
	wood.material_override = OakTree.bark_material()
	c.fade_far(wood)
	body.add_child(wood)
	var leaves := MeshInstance3D.new()
	leaves.mesh = lb.build()
	leaves.material_override = FoliageCards.material()
	c.fade_far(leaves)
	body.add_child(leaves)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = length
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.rotation.z = PI * 0.5
	body.add_child(cs)
	for k in 3:
		var off := (body.global_transform.basis * Vector3(lerpf(-half, half, float(k) / 2.0), 0, 0))
		c.add_obstacle({"pos": Vector3(x + off.x, gy, z + off.z), "radius": radius + half / 3.0})
	if kind == "redwood":
		# Ferns crowd round the fallen giant.
		for k in 10:
			var ang := rng.randf() * TAU
			var d := radius + rng.randf_range(1.0, 5.0)
			var along := rng.randf_range(-half, half)
			var off := body.global_transform.basis * Vector3(along, 0, sin(ang) * d)
			c.add_flora_instance(job["flora"], 18, x + off.x, z + off.z, rng)

# Spruce cones the size of a car: a few lying where a giant spruce dropped them.
static func cones(c: Content, x: float, z: float, rng: RandomNumberGenerator) -> void:
	for k in rng.randi_range(3, 5):
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.0, 10.0)
		var px := x + cos(a) * d
		var pz := z + sin(a) * d
		if c.near_obstacle(px, pz, 3.0):
			continue
		var length := rng.randf_range(4.5, 6.5)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		c.m.stream.region_node(c.m.stream.region_key(px, pz)).add_child(body)
		body.global_position = Vector3(px, c.terrain.ground_height(px, pz) + length * 0.22, pz)
		body.rotation = Vector3(0, rng.randf() * TAU, PI * 0.5 + rng.randf_range(-0.25, 0.25))   # lying on its side
		body.set_meta("climbable", true)
		var mi := MeshInstance3D.new()
		mi.mesh = cone_mesh()
		mi.scale = Vector3.ONE * length / 5.5
		mi.position = Vector3(0, -length * 0.5, 0)   # the mesh starts at its base; centre it on the collision capsule
		mi.material_override = cone_mat()
		c.fade_far(mi)
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = length * 0.24
		cap.height = length
		cs.shape = cap
		body.add_child(cs)
		c.add_obstacle({"pos": Vector3(px, c.terrain.ground_height(px, pz), pz), "radius": length * 0.5})

static var cone_cache: ArrayMesh
static var cone_material: StandardMaterial3D

static func cone_mat() -> StandardMaterial3D:
	if cone_material == null:
		cone_material = StandardMaterial3D.new()
		cone_material.vertex_color_use_as_albedo = true
		cone_material.vertex_color_is_srgb = true
		cone_material.roughness = 0.85
	return cone_material

# A spruce cone, 5.5 long: overlapping woody scales in a spiral round a core, widest a third of the way up.
static func cone_mesh() -> ArrayMesh:
	if cone_cache != null:
		return cone_cache
	var b := Flora.Builder.new()
	var core := CylinderMesh.new()
	core.top_radius = 0.2
	core.bottom_radius = 0.45
	core.height = 5.4
	core.radial_segments = 8
	core.rings = 1
	b.add(core, Transform3D(Basis.IDENTITY, Vector3(0, 2.7, 0)), Color(0.32, 0.2, 0.12))
	var n := 64
	for i in n:
		var t := float(i) / float(n)
		var y := 0.2 + t * 5.0
		var ang := float(i) * 2.39996   # the golden angle, as real cones spiral
		var r := 1.25 * sin(PI * clampf(t * 0.9 + 0.08, 0.0, 1.0)) * (1.0 - 0.3 * t) + 0.3
		var dir := Vector3(cos(ang), 0, sin(ang))
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 6
		sm.rings = 3
		var basis := Basis.looking_at(dir, Vector3.UP).rotated(dir.cross(Vector3.UP).normalized(), -0.5) * Basis.from_scale(Vector3(0.55, 0.12, 0.6) * (0.7 + 0.5 * r))
		var col := Color(0.52, 0.32, 0.17).lerp(Color(0.38, 0.22, 0.12), randf_from(i)).lerp(Color(0.62, 0.42, 0.24), 0.3 * (1.0 - t))
		b.add(sm, Transform3D(basis, dir * r * 0.75 + Vector3(0, y, 0)), col)
	cone_cache = b.build()
	return cone_cache

static func randf_from(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
