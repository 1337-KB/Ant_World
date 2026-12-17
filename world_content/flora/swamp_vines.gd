class_name SwampVines
extends RefCounted

# Vine bridges through the swamp: thick, twisted lianas strung from tree to tree, high over the water. They are the
# swamp's best way through: the water below is slow to swim and full of leeches (ant.gd), while up here you can run
# from tree to tree. Each region links each of its swamp trees to its nearest neighbours (in it or in a region already
# built beside it); a pair is linked once, by whichever of the two regions is built second, so the network is the same
# whichever way you walk in.
#   the bridge   three lianas twisted round one another, sagging between the two trunks, hung with leaves and
#                strands of moss. Its top is flat to walk on (its collision is a chain of flat boxes along it)
#   gaps         some bridges have broken in the middle: a short gap to jump, each end drooping a little
#   drops        some have a vine hanging from them to the ground or the water: a way up (or down) in between trees
#   resin        now and then a bead of resin has welled up on a bridge: swamp resin is only found up here
# Everything about a bridge (its sag, its gap, its drop, its resin) comes from its two trees, never from the order
# things were built in.

const MIN_SPAN := 6.0          # trees closer than this need no bridge
const MAX_SPAN := 22.0
const LINKS := 2               # bridges from each tree to its nearest neighbours
const WIDTH := 1.1             # how wide the walkable top is
const THICK := 0.4
const SEG := 1.1               # length of each collision box along it
const GAP_CHANCE := 0.3
const GAP := Vector2(2.0, 3.0)
const DROP_CHANCE := 0.45
const RESIN_CHANCE := 0.25
const STRAND_R := 0.2
const TWIST := 1.4             # turns of the twist per unit of length

static var built := {}         # pair key -> the bridge's node (gone with its region, then built again)
static var resin_taken := {}   # pair key -> true once its resin was collected (it never comes back)
static var mat: StandardMaterial3D
static var leaf_mat: StandardMaterial3D

static func region(c: Content, key: Vector2i) -> void:
	var mid := c.m.stream.region_rect(key).get_center()
	if c.terrain.biome_weights(mid.x, mid.y)[3] < 0.3:
		return
	var here := swamp_trees(c, [key])
	if here.is_empty():
		return
	var around: Array[Vector2i] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			around.append(key + Vector2i(dx, dz))
	var all := swamp_trees(c, around)
	for t: Dictionary in here:
		var tp: Vector3 = t["pos"]
		var near: Array = []
		for o: Dictionary in all:
			var op: Vector3 = o["pos"]
			var d := Vector2(tp.x - op.x, tp.z - op.z).length()
			if d >= MIN_SPAN and d <= MAX_SPAN:
				near.append([d, o])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for k in mini(LINKS, near.size()):
			var o: Dictionary = near[k][1]
			var pk := pair_key(tp, o["pos"])
			if built.has(pk) and is_instance_valid(built[pk]):
				continue
			built[pk] = bridge(c, key, t, o, pk)

static func swamp_trees(c: Content, keys: Array) -> Array:
	var out: Array = []
	for k: Vector2i in keys:
		for o: Dictionary in c.m.stream.obstacles_by_region.get(k, []):
			if not o.get("tree", false):
				continue
			var p: Vector3 = o["pos"]
			if c.terrain.biome_weights(p.x, p.z)[3] >= 0.4:
				out.append(o)
	return out

static func pair_key(a: Vector3, b: Vector3) -> Vector4i:
	var ia := Vector2i(roundi(a.x * 4.0), roundi(a.z * 4.0))
	var ib := Vector2i(roundi(b.x * 4.0), roundi(b.z * 4.0))
	if ib.x < ia.x or (ib.x == ia.x and ib.y < ia.y):
		var t := ia
		ia = ib
		ib = t
	return Vector4i(ia.x, ia.y, ib.x, ib.y)

# The points along a bridge from a to b, sagging in the middle.
static func curve(a: Vector3, b: Vector3, sag: float, n: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / float(n)
		pts.append(a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	return pts

static func bridge(c: Content, key: Vector2i, ta: Dictionary, tb: Dictionary, pk: Vector4i) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pk)
	var pa: Vector3 = ta["pos"]
	var pb: Vector3 = tb["pos"]
	var flat := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z).normalized()
	var a := pa + Vector3.UP * (float(ta["anchor"]) - 1.0) + flat * float(ta["trunk_r"]) * 0.7
	var b := pb + Vector3.UP * (float(tb["anchor"]) - 1.0) - flat * float(tb["trunk_r"]) * 0.7
	var length := a.distance_to(b)
	var sag := 0.06 * length + 0.4
	var n := maxi(4, ceili(length / 0.35))
	var pts := curve(a, b, sag, n)
	# The gap, if it has broken: which stretch of it (as shares of its length) is missing.
	var gap := Vector2(2.0, 2.0)
	if rng.randf() < GAP_CHANCE and length > 9.0:
		var g := rng.randf_range(GAP.x, GAP.y) / length
		var at := rng.randf_range(0.4, 0.6)
		gap = Vector2(at - g * 0.5, at + g * 0.5)
		for i in pts.size():   # each broken end droops a little toward the break
			var t := float(i) / float(n)
			var near_cut := 0.0
			if t < gap.x:
				near_cut = 1.0 - clampf((gap.x - t) / 0.15, 0.0, 1.0)
			elif t > gap.y:
				near_cut = 1.0 - clampf((t - gap.y) / 0.15, 0.0, 1.0)
			pts[i] += Vector3.DOWN * 0.35 * near_cut * near_cut
	var node := StaticBody3D.new()
	node.collision_layer = 1
	node.collision_mask = 0
	node.set_meta("climbable", true)
	c.m.stream.region_node(key).add_child(node)
	node.global_position = Vector3.ZERO
	# Collision: a chain of flat boxes along it, so its top is a path to walk.
	var t0 := 0.0
	while t0 < 1.0:
		var t1 := minf(1.0, t0 + SEG / length)
		var gap_here := t1 > gap.x and t0 < gap.y
		if not gap_here:
			var p0 := sample(pts, t0)
			var p1 := sample(pts, t1)
			var seg := p1 - p0
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(WIDTH, THICK, seg.length() + 0.12)
			cs.shape = box
			cs.transform = Transform3D(Basis.looking_at(seg.normalized(), Vector3.UP), (p0 + p1) * 0.5)
			node.add_child(cs)
		t0 = t1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The three lianas, twisted round each other, each with its own shade.
	for strand in 3:
		var base := Color(0.3, 0.24, 0.14).lerp(Color(0.22, 0.27, 0.12), float(strand) / 2.0)
		var phase := TAU * float(strand) / 3.0
		var path := PackedVector3Array()
		var start := 0
		for i in pts.size():
			var t := float(i) / float(n)
			if t > gap.x and t < gap.y:
				if path.size() > 1:
					tube(st, path, STRAND_R * rng.randf_range(0.85, 1.1), base)
				path = PackedVector3Array()
				continue
			var fwd := (pts[mini(i + 1, n)] - pts[maxi(i - 1, 0)]).normalized()
			var side := fwd.cross(Vector3.UP).normalized()
			var up := side.cross(fwd).normalized()
			var ang := phase + t * length * TWIST
			path.append(pts[i] + (side * cos(ang) * 0.3 + up * (sin(ang) * 0.14 - 0.06)))
		if path.size() > 1:
			tube(st, path, STRAND_R * rng.randf_range(0.85, 1.1), base)
	# Leaves along it and strands of moss hanging down.
	var i2 := 1
	while i2 < n:
		var t := float(i2) / float(n)
		if not (t > gap.x - 0.02 and t < gap.y + 0.02):
			var p := pts[i2]
			var fwd := (pts[i2 + 1] - pts[i2 - 1]).normalized()
			var side := fwd.cross(Vector3.UP).normalized()
			for s: float in [-1.0, 1.0]:
				if rng.randf() < 0.55:
					leaf(leaves, p + side * s * 0.4, (side * s + Vector3.DOWN * rng.randf_range(0.2, 0.9) + fwd * rng.randf_range(-0.4, 0.4)).normalized(),
						rng.randf_range(0.35, 0.6), Color(0.16, 0.3, 0.1).lerp(Color(0.3, 0.38, 0.14), rng.randf()))
			if rng.randf() < 0.22:
				var hang := rng.randf_range(0.6, 2.2)
				var top := p + side * rng.randf_range(-0.3, 0.3) + Vector3.DOWN * 0.15
				tube(st, PackedVector3Array([top, top + Vector3(0.05, -hang * 0.5, 0.03), top + Vector3(0.02, -hang, -0.04)]), 0.035,
					Color(0.36, 0.4, 0.26))
		i2 += 2
	# A hanging vine down to the ground or the water: a way up between the trees.
	if rng.randf() < DROP_CHANCE:
		var t := rng.randf_range(0.25, 0.4) if gap.x > 1.0 or rng.randf() < 0.5 else rng.randf_range(0.6, 0.75)
		if t < gap.x or t > gap.y:
			var top := sample(pts, t)
			var g := c.terrain.ground_height(top.x, top.z)
			var drop := PackedVector3Array()
			var steps := maxi(3, ceili((top.y - g) / 0.5))
			for k in steps + 1:
				var u := float(k) / float(steps)
				drop.append(top.lerp(Vector3(top.x, g - 0.3, top.z), u) + Vector3(sin(u * 5.0) * 0.12, 0.0, cos(u * 4.0) * 0.1))
			tube(st, drop, 0.22, Color(0.28, 0.25, 0.14))
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.3
			cyl.height = top.y - g + 0.3
			cs.shape = cyl
			cs.position = Vector3(top.x, (top.y + g - 0.3) * 0.5, top.z)
			node.add_child(cs)
	# Resin welled up on the bridge.
	if rng.randf() < RESIN_CHANCE and not resin_taken.has(pk):
		var t := 0.5 if gap.x > 1.0 else (gap.x * 0.5)
		var at := sample(pts, t) + Vector3.UP * (THICK * 0.5 + 0.25)
		var p := Pickup.new()
		p.kind = "resin"
		p.amount = rng.randi_range(5, 9)
		p.home = at
		p.freeze = true
		p.depleted.connect(func(): resin_taken[pk] = true)
		c.m.stream.region_node(key).add_child(p)
		p.global_position = at
	var mi := MeshInstance3D.new()
	st.generate_normals()
	mi.mesh = st.commit()
	mi.material_override = material()
	c.fade_far(mi)
	node.add_child(mi)
	var lm := MeshInstance3D.new()
	lm.mesh = leaves.commit()
	lm.material_override = leaf_material()
	lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.fade_far(lm)
	node.add_child(lm)
	return node

# The point a share `t` of the way along the points.
static func sample(pts: PackedVector3Array, t: float) -> Vector3:
	var f := clampf(t, 0.0, 1.0) * float(pts.size() - 1)
	var i := mini(int(f), pts.size() - 2)
	return pts[i].lerp(pts[i + 1], f - float(i))

# A round tube along a path, coloured a little lighter on top.
static func tube(st: SurfaceTool, path: PackedVector3Array, r: float, col: Color) -> void:
	const SIDES := 6
	var rings: Array = []
	for i in path.size():
		var fwd := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := fwd.cross(Vector3.UP)
		if side.length() < 0.01:
			side = fwd.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(fwd).normalized()
		var ring := PackedVector3Array()
		var taper := 1.0 - 0.3 * float(i == path.size() - 1)
		for k in SIDES:
			var a := TAU * float(k) / float(SIDES)
			ring.append(path[i] + (side * cos(a) + up * sin(a)) * r * taper)
		rings.append(ring)
	for i in path.size() - 1:
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		for k in SIDES:
			var k2 := (k + 1) % SIDES
			var shade := 0.85 + 0.15 * sin(TAU * float(k) / float(SIDES))
			var c0 := Color(col.r * shade, col.g * shade, col.b * shade)
			for v: Vector3 in [r0[k], r1[k], r1[k2], r0[k], r1[k2], r0[k2]]:
				st.set_color(c0)
				st.add_vertex(v)

# A leaf: a pointed blade, both sides, hanging off the vine.
static func leaf(st: SurfaceTool, at: Vector3, dir: Vector3, size: float, col: Color) -> void:
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized() * size * 0.32
	var tip := at + dir * size
	var midp := at + dir * size * 0.45
	for v: Vector3 in [at, midp + side, tip, at, tip, midp - side, at, tip, midp + side, at, midp - side, tip]:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.add_vertex(v)

static func material() -> StandardMaterial3D:
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.9
	return mat

static func leaf_material() -> StandardMaterial3D:
	if leaf_mat == null:
		leaf_mat = StandardMaterial3D.new()
		leaf_mat.vertex_color_use_as_albedo = true
		leaf_mat.vertex_color_is_srgb = true
		leaf_mat.roughness = 0.8
		leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		leaf_mat.backlight_enabled = true
		leaf_mat.backlight = Color(0.25, 0.35, 0.1)
	return leaf_mat
