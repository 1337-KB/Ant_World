class_name SavannaLandmarks
extends RefCounted

# Rare, big things out on the savanna, worth walking to:
#   Weaver tree   a giant old umbrella-thorn acacia: a short, thick trunk forking low into great spreading
#                 limbs, a broad flat-topped canopy, long white thorns in pairs along the boughs, and a colony
#                 of weaver bird nests hanging from the lower branches: woven grass pouches, some fresh and
#                 green, some old and straw-coloured, each with its entrance tube opening downward. Climb the
#                 tree and the nests: a few still hold something (fibre from the weave, or an egg's worth of
#                 food).
#   Great baobab  an ancient baobab, far bigger than the ordinary ones: a vast, swollen, fluted trunk, folded and
#                 creased like elephant skin, with stubby crooked branches held up like roots and only a thin
#                 scatter of leaves, velvety fruit pods hanging on long stalks. Its trunk has rotted hollow: a
#                 tall crack at its foot opens into a chamber inside, where fallen fruit has collected.
# content.gd calls region() for every region as it is made (before its rocks and plants, which keep clear).
# Where one stands depends only on the region and the land, so the debug test spots can find the nearest.

const CHANCE := 0.01          # per savanna region: about one every 320 units
const CLEAR := 80.0
const NEST_RES := "res://world_content/structures/meshes/weaver_nest.res"
const BAOBAB_RES := "res://world_content/structures/meshes/baobab_trunk.res"

static var acacia_cache := {}
static var nest_mesh: ArrayMesh
static var nest_shape: ConcavePolygonShape3D
static var nest_mat: ShaderMaterial
static var looted := {}
static var baobab_parts: Dictionary
static var baobab_mat: ShaderMaterial

const DUNG_BEETLE_CHANCE := 0.1   # per savanna region

static func region(c: Content, job: Dictionary) -> void:
	beetles(c, job["key"])
	var site := site_at(c, job["key"])
	if site.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(site["seed"])
	match site["kind"]:
		"acacia":
			place_acacia(c, site["x"], site["z"], site["yaw"], rng)
		"baobab":
			place_baobab(c, site["x"], site["z"], site["yaw"], rng)

static func site_at(c: Content, key: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 5519))   # its own dice, so the rest of the region is unchanged
	if rng.randf() > CHANCE:
		return {}
	var rect := Rect2(Vector2(key) * Main.REGION_SIZE, Vector2(Main.REGION_SIZE, Main.REGION_SIZE))
	var x := rect.get_center().x + rng.randf_range(-6.0, 6.0)
	var z := rect.get_center().y + rng.randf_range(-6.0, 6.0)
	var kind := "acacia" if rng.randf() < 0.55 else "baobab"
	var yaw := rng.randf() * TAU
	if c.terrain.biome_at(x, z) != Main.SAVANNA:
		return {}
	if Vector2(x, z).distance_to(Main.STORAGE_XZ) < CLEAR:
		return {}
	if not c.inland(x, z) or c.terrain.near_pool(x, z, 14.0):
		return {}
	return {"kind": kind, "x": x, "z": z, "yaw": yaw, "seed": rng.randi()}

# A dung beetle rolling its ball (dung_beetle.gd) in some savanna squares. Its own dice.
static func beetles(c: Content, key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 5521))
	if rng.randf() > DUNG_BEETLE_CHANCE:
		return
	var rect := Rect2(Vector2(key) * Main.REGION_SIZE, Vector2(Main.REGION_SIZE, Main.REGION_SIZE))
	var x := rect.get_center().x + rng.randf_range(-10.0, 10.0)
	var z := rect.get_center().y + rng.randf_range(-10.0, 10.0)
	if c.terrain.biome_at(x, z) != Main.SAVANNA or not c.inland(x, z) or c.terrain.near_pool(x, z, 4.0):
		return
	if Vector2(x, z).distance_to(Main.STORAGE_XZ) < 30.0:
		return
	c.m.pop.spawn_tundra(DungBeetle.new(), Vector3(x, c.terrain.ground_height(x, z) + 0.5, z))

# The nearest of a kind to a point, searching outward square by square. Debug use.
static func find_nearest(c: Content, kind: String, from: Vector2, max_dist := 12000.0) -> Dictionary:
	var k0 := Vector2i(floori(from.x / Main.REGION_SIZE), floori(from.y / Main.REGION_SIZE))
	var rings := int(max_dist / Main.REGION_SIZE)
	for r in rings + 1:
		var best := {}
		var best_d := INF
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var site := site_at(c, k0 + Vector2i(dx, dz))
				if site.is_empty() or site["kind"] != kind:
					continue
				var d := Vector2(site["x"], site["z"]).distance_to(from)
				if d < best_d:
					best_d = d
					best = site
		if not best.is_empty():
			return best
	return {}

static func viewpoint(site: Dictionary) -> Vector2:
	# For the baobab: in front of the crack into its hollow (which faces +Z in its own space).
	var off := Vector2(1, 0).rotated(float(site["yaw"])) * 30.0
	if site["kind"] == "baobab":
		var f := Basis(Vector3.UP, float(site["yaw"])) * Vector3(0, 0, 22.0)
		off = Vector2(f.x, f.z)
	return Vector2(float(site["x"]), float(site["z"])) + off

static func stash(c: Content, pos: Vector3, kind: String, amount: int) -> void:
	var id := Vector3i(roundi(pos.x), roundi(pos.y), roundi(pos.z))
	if looted.has(id):
		return
	var p := Pickup.new()
	p.kind = kind
	p.amount = amount
	p.home = pos
	p.freeze = true
	p.depleted.connect(func(): looted[id] = true)
	c.m.stream.region_node(c.m.stream.region_key(pos.x, pos.z)).add_child(p)
	p.global_position = pos

# ---------- The weaver tree ----------

const ACACIA_VARIANTS := 3

static func place_acacia(c: Content, x: float, z: float, yaw: float, rng: RandomNumberGenerator) -> void:
	var variant := rng.randi() % ACACIA_VARIANTS
	if not acacia_cache.has(variant):
		var vr := RandomNumberGenerator.new()
		vr.seed = 6100 + variant * 17
		acacia_cache[variant] = build_acacia(vr)
	var v: Dictionary = acacia_cache[variant]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("climbable", true)
	c.m.stream.region_node(c.m.stream.region_key(x, z)).add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(x, c.terrain.ground_height(x, z), z))
	var wood := MeshInstance3D.new()
	wood.mesh = v["wood"]
	wood.material_override = OakTree.bark_material()
	c.fade_far(wood)
	wood.visibility_range_end *= 2.0   # a landmark: seen from further off than an ordinary tree
	body.add_child(wood)
	var leaves := MeshInstance3D.new()
	leaves.mesh = v["leaves"]
	leaves.material_override = FoliageCards.material()
	leaves.set_meta("leafy", true)
	c.fade_far(leaves)
	leaves.visibility_range_end *= 2.0
	body.add_child(leaves)
	for pair: Array in v["shapes"]:
		var cs := CollisionShape3D.new()
		cs.shape = pair[0]
		cs.transform = pair[1]
		body.add_child(cs)
	# The nests, each solid inside and out, a few with something left in them.
	load_nest()
	var k := 0
	for nx: Transform3D in v["nests"]:
		var mi := MeshInstance3D.new()
		mi.mesh = nest_mesh
		mi.material_override = nest_material()
		mi.transform = nx
		mi.set_instance_shader_parameter("fresh", float(v["fresh"][k]))
		c.fade_far(mi)
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		cs.shape = nest_shape
		cs.transform = nx
		body.add_child(cs)
		if k % 3 == 0:
			var inside: Vector3 = body.global_transform * (nx * Vector3(0, NEST_H * 0.42, 0))
			stash(c, inside, "fiber" if k % 2 == 0 else "sugar", rng.randi_range(3, 6))
		k += 1
	c.add_obstacle({"pos": body.global_position, "radius": 4.5})

# The tree itself, built once per variant. In its own space: the trunk's foot at the origin.
# A real umbrella thorn: a short trunk that soon forks into a few thick limbs rising at a slant, each forking
# again and again into a wide fan of branches that all end at about the same height, carrying a broad,
# flat, layered canopy. Long paired white thorns along the limbs. The weavers hang their nests from the
# ends of the lower, outer branches, where snakes cannot easily reach.
static func build_acacia(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var thorns := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.35)
	var bark := Color(0.27, 0.2, 0.15)
	var H := rng.randf_range(50.0, 58.0)
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * rng.randf_range(1.0, 2.5)
	var r := 3.0
	var fork := Vector3(0, rng.randf_range(9.0, 12.0), 0) + lean
	OakTree.limb(wb, Vector3.ZERO, fork * 0.55, r * 1.15, r * 0.98, bark, 12)
	OakTree.limb(wb, fork * 0.55, fork, r * 0.98, r * 0.85, bark, 12)
	var tips: Array = []      # [position, direction]
	var segs: Array = []      # [a, b, radius] of every bough, for the thorns
	var limbs := rng.randi_range(4, 5)
	var spin := rng.randf() * TAU
	for i in limbs:
		var a := spin + TAU * float(i) / float(limbs) + rng.randf_range(-0.25, 0.25)
		var out := Vector3(cos(a), 0, sin(a))
		var dir := (out * rng.randf_range(0.7, 0.95) + Vector3.UP).normalized()
		grow(wb, rng, fork, dir, rng.randf_range(14.0, 17.0), r * 0.62, 0, 3, bark, tips, segs, H * 0.78)
	OakTree.end_shapes()
	# The canopy: broad flat layers over the branch ends, darker underneath, sunlit on top, a little domed.
	var top := 0.0
	for t: Array in tips:
		top = maxf(top, (t[0] as Vector3).y)
	for t: Array in tips:
		var p: Vector3 = t[0]
		var w := rng.randf_range(10.0, 14.0)
		Trees.umbrella(lb, Vector3(p.x, lerpf(p.y, top, 0.6), p.z), w, rng)
	Trees.umbrella(lb, Vector3(lean.x, top + 0.8, lean.z), H * 0.55, rng)
	Trees.umbrella(lb, Vector3(lean.x, top + 0.2, lean.z), H * 0.45, rng)
	# Thorns: long, straight, pale, in pairs, all along the boughs.
	for sg: Array in segs:
		var a: Vector3 = sg[0]
		var b: Vector3 = sg[1]
		var rad: float = sg[2]
		if rad < 0.25:
			continue
		var n := int(a.distance_to(b) / 1.4)
		var d := (b - a).normalized()
		var side := d.cross(Vector3.UP)
		if side.length() < 0.1:
			side = Vector3.RIGHT
		side = side.normalized()
		for k in n:
			var p := a.lerp(b, (float(k) + rng.randf()) / float(maxi(n, 1)))
			var rot := rng.randf() * TAU
			for s in [-1.0, 1.0]:
				var o: Vector3 = side.rotated(d, rot) * float(s)
				var base: Vector3 = p + o * rad * 0.92
				var tip: Vector3 = base + (o * 0.9 + d * 0.35).normalized() * rng.randf_range(0.55, 0.85)
				Flora.rod(thorns, 0.0, 0.05, base.distance_to(tip), base, Color(0.86, 0.83, 0.74), 4, Basis(Quaternion(Vector3.UP, (tip - base).normalized())))
	wb.verts.append_array(thorns.verts)
	var base_i := wb.verts.size() - thorns.verts.size()
	wb.norms.append_array(thorns.norms)
	wb.cols.append_array(thorns.cols)
	wb.uvs.append_array(thorns.uvs)
	wb.uv2s.append_array(thorns.uv2s)
	for ix in thorns.idx:
		wb.idx.append(base_i + ix)
	# Nests: hung from the ends of the lower branches round the outside, where the twigs droop.
	var nests: Array = []
	var fresh: Array = []
	# The outermost branch ends first (furthest from the trunk), keeping to the lower ones.
	var cands := tips.duplicate()
	cands.sort_custom(func(p: Array, q: Array) -> bool:
		var dp := Vector2((p[0] as Vector3).x - lean.x, (p[0] as Vector3).z - lean.z).length() - (p[0] as Vector3).y * 0.3
		var dq := Vector2((q[0] as Vector3).x - lean.x, (q[0] as Vector3).z - lean.z).length() - (q[0] as Vector3).y * 0.3
		return dp > dq)
	var want := rng.randi_range(14, 20)
	# Spread over the outer ends rather than all on one: take every other one of the outermost.
	var picked: Array = []
	for i in cands.size():
		if i % 2 == 0 or rng.randf() < 0.3:
			picked.append(cands[i])
	for t: Array in picked:
		if nests.size() >= want:
			break
		var p: Vector3 = t[0]
		var flat := Vector2(p.x - lean.x, p.z - lean.z)
		if flat.length() < 12.0:
			continue
		# Several to a branch end, at different drops.
		for k in rng.randi_range(1, 2):
			var hang := p + Vector3(rng.randf_range(-1.6, 1.6), -rng.randf_range(0.2, 1.2) - NEST_H, rng.randf_range(-1.6, 1.6))
			var bas := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12))
			nests.append(Transform3D(bas, hang))
			fresh.append(1.0 if rng.randf() < 0.4 else 0.0)
			# The strip of grass it hangs from.
			var top_p := hang + bas * Vector3(0, NEST_H, 0)
			OakTree.limb(wb, top_p, p + Vector3(0, -0.1, 0), 0.16, 0.12, Color(0.55, 0.5, 0.3), 5)
	return {"wood": wb.build(), "leaves": lb.build(), "shapes": shapes, "nests": nests, "fresh": fresh, "height": top}

# One bough and everything that grows from it. Boughs fan out and level off as they near the canopy height.
static func grow(wb: Flora.Builder, rng: RandomNumberGenerator, start: Vector3, dir: Vector3, length: float, radius: float,
		depth: int, max_depth: int, bark: Color, tips: Array, segs: Array, canopy_y: float) -> void:
	var bend := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
	var mid := start + dir * length * 0.5 + bend * length * 0.3
	var end := start + dir * length
	if end.y > canopy_y:
		end.y = lerpf(end.y, canopy_y, 0.7)
	OakTree.limb(wb, start, mid, radius, radius * 0.88, bark, 9 if radius > 0.8 else 6)
	OakTree.limb(wb, mid, end, radius * 0.88, radius * 0.72, bark, 9 if radius > 0.8 else 6)
	segs.append([start, mid, radius])
	segs.append([mid, end, radius * 0.88])
	if depth >= max_depth:
		tips.append([end, dir])
		return
	var kids := 2 if rng.randf() < 0.7 else 3
	var around := rng.randf() * TAU
	for k in kids:
		var axis := dir.cross(Vector3.UP)
		if axis.length() < 0.05:
			axis = Vector3.RIGHT
		axis = axis.normalized().rotated(dir, around + TAU * float(k) / float(kids))
		var cd := dir.rotated(axis, rng.randf_range(0.35, 0.6))
		# Toward the top the boughs flatten out, spreading the canopy wide rather than tall.
		var flat_k := clampf((end.y - canopy_y * 0.6) / (canopy_y * 0.4), 0.0, 1.0)
		cd.y = lerpf(maxf(cd.y, 0.25), 0.12, flat_k * 0.7)
		grow(wb, rng, end, cd.normalized(), length * rng.randf_range(0.62, 0.78), radius * 0.62, depth + 1, max_depth, bark, tips, segs, canopy_y)

# ---------- The great baobab ----------

static func place_baobab(c: Content, x: float, z: float, yaw: float, rng: RandomNumberGenerator) -> void:
	load_baobab()
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("climbable", true)
	c.m.stream.region_node(c.m.stream.region_key(x, z)).add_child(body)
	# Sunk to the lowest ground under its foot, so it never hangs over a dip.
	var g := c.terrain.ground_height(x, z)
	for k in 8:
		var a := TAU * float(k) / 8.0
		g = minf(g, c.terrain.ground_height(x + cos(a) * 9.0, z + sin(a) * 9.0))
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(x, g - 0.4, z))
	for part in [["trunk", baobab_material()], ["wood", baobab_material()], ["leaves", FoliageCards.material()], ["pods", baobab_material()]]:
		var mi := MeshInstance3D.new()
		mi.mesh = baobab_parts[part[0]]
		mi.material_override = part[1]
		c.fade_far(mi)
		mi.visibility_range_end *= 2.0
		if part[0] == "leaves":
			mi.set_meta("leafy", true)
		body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = baobab_parts["trunk_shape"]
	body.add_child(cs)
	for pair: Array in baobab_parts["shapes"]:
		var bs := CollisionShape3D.new()
		bs.shape = pair[0]
		bs.transform = pair[1]
		body.add_child(bs)
	c.add_obstacle({"pos": body.global_position, "radius": 12.0})
	# Fallen fruit collected in the hollow.
	stash(c, body.global_transform * Vector3(-1.5, 1.2, 0.5), "sugar", rng.randi_range(10, 16))
	stash(c, body.global_transform * Vector3(1.8, 1.2, -1.2), "sugar", rng.randi_range(6, 10))
	stash(c, body.global_transform * Vector3(0.0, 1.2, -2.6), "fiber", rng.randi_range(4, 7))

static func load_baobab() -> void:
	if not baobab_parts.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7301
	baobab_parts = build_baobab_crown(rng)
	var trunk: ArrayMesh
	if ResourceLoader.exists(BAOBAB_RES):
		trunk = load(BAOBAB_RES)
	else:
		trunk = build_baobab_trunk()
	baobab_parts["trunk"] = trunk
	var shape := trunk.create_trimesh_shape()
	shape.backface_collision = true
	baobab_parts["trunk_shape"] = shape

# The trunk as a distance field. Its foot at the origin, about 31 tall, the crack into the hollow facing +Z.
#   - a bottle: swelling out to about 9 across a quarter of the way up, then narrowing to 5 at the top
#   - fluted: deep vertical folds and buttresses round it, deepest near the ground, the whole thing twisting
#     slightly as it rises
#   - creased: shallow horizontal rings like the skin on an elephant's leg
#   - hollow: a chamber inside, reached through a tall, ragged crack at its foot
const BAO_TOP := 29.0

static func baobab_sdf(p: Vector3) -> float:
	var y := p.y
	var t := clampf(y / BAO_TOP, 0.0, 1.0)
	var r := 9.0 + 2.6 * sin(clampf(t / 0.5, 0.0, 1.0) * PI * 0.6) - 5.6 * smoothstep(0.42, 1.0, t)
	r += 2.2 * exp(-maxf(y, 0.0) / 2.2)   # the foot spreading into the ground
	var ang := atan2(p.z, p.x) + y * 0.025
	var flute := 0.55 * sin(ang * 7.0) + 0.35 * sin(ang * 11.0 + 1.3) + 0.25 * sin(ang * 4.0 + y * 0.05)
	r += flute * (0.6 + 0.9 * exp(-maxf(y, 0.0) / 6.0))
	var d := Vector2(p.x, p.z).length() - r
	# Rounded off at the top, where the branches take over.
	d = maxf(d, y - BAO_TOP - 2.0 * (1.0 - Vector2(p.x, p.z).length() / maxf(r, 0.1)))
	d = maxf(d, -y - 1.5)
	# The hollow.
	var room := DesertLandmarks.ell(p - Vector3(0, 4.4, 0), Vector3(5.4, 4.2, 5.4))
	d = maxf(d, -room)
	# The crack: tall and narrow, ragged-edged, from the floor up, on the +Z side.
	var crack := DesertLandmarks.ell(Vector3(p.x * (1.0 + 0.12 * sin(y * 1.7)), y - 2.8, p.z - 8.5), Vector3(1.7, 4.0, 6.0))
	crack += 0.12 * sin(y * 5.0 + p.x * 3.0)
	d = maxf(d, -crack)
	# A level floor of dust and fallen fruit inside.
	var floor_d := maxf(y - 0.8, DesertLandmarks.ell(p - Vector3(0, 0.8, 0), Vector3(4.8, 3.0, 4.8)))
	d = minf(d, floor_d)
	return d

static func build_baobab_trunk() -> ArrayMesh:
	return DesertLandmarks.SurfaceNets.mesh(SavannaLandmarks.baobab_sdf, Vector3(-16.0, -1.6, -16.0), Vector3(16.0, BAO_TOP + 2.5, 16.0), 0.38)

# The crown: stubby, crooked branches spreading out from the top like roots, a few short twigs at their ends
# with sparse tufts of leaves, and velvety fruit pods hanging on long stalks.
static func build_baobab_crown(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var pb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.5)
	var bark := Color(1, 1, 1)
	var top := Vector3(0, BAO_TOP - 1.5, 0)
	var tips: Array = []
	var n := rng.randi_range(7, 9)
	var spin := rng.randf() * TAU
	for i in n:
		var a := spin + TAU * float(i) / float(n) + rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(a), 0, sin(a))
		var from := top + out * rng.randf_range(1.0, 2.6) + Vector3(0, rng.randf_range(-0.5, 1.0), 0)
		var dir := (out * rng.randf_range(0.8, 1.2) + Vector3.UP * rng.randf_range(0.6, 1.1)).normalized()
		var len := rng.randf_range(7.0, 10.0)
		var r := rng.randf_range(1.2, 1.6)
		# Crooked: two lengths with a kink.
		var mid := from + dir * len * 0.5
		var dir2 := (dir + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0.0, 0.3), rng.randf_range(-0.4, 0.4))).normalized()
		var end := mid + dir2 * len * 0.5
		OakTree.limb(wb, from, mid, r, r * 0.75, bark, 10)
		OakTree.limb(wb, mid, end, r * 0.75, r * 0.45, bark, 9)
		for k in rng.randi_range(2, 3):
			var td := (dir2 + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(0.1, 0.6), rng.randf_range(-0.7, 0.7))).normalized()
			var tip := end + td * rng.randf_range(2.5, 4.0)
			OakTree.limb(wb, end, tip, r * 0.35, r * 0.15, bark, 6)
			tips.append(tip)
	OakTree.end_shapes()
	var pal := [Color(0.14, 0.22, 0.06), Color(0.3, 0.44, 0.12), Color(0.48, 0.6, 0.2)]
	for t: Vector3 in tips:
		if rng.randf() < 0.55:
			MoreTrees.crown(lb, t, 1.6, 1.1, 4, Vector2(1.5, 2.1), pal, rng)
	# Fruit pods: long thin stalks hanging from the twigs, each ending in a fat oval pod.
	for t: Vector3 in tips:
		if rng.randf() < 0.6:
			var drop := rng.randf_range(2.0, 3.5)
			var pod_top := t + Vector3(rng.randf_range(-0.3, 0.3), -drop, rng.randf_range(-0.3, 0.3))
			OakTree.limb(pb, t, pod_top, 0.07, 0.06, Color(0.45, 0.4, 0.3, 1.0), 4)
			Flora.ball(pb, 0.55, pod_top + Vector3(0, -0.85, 0), Vector3(0.85, 1.6, 0.85), Color(0.5, 0.48, 0.38), 10, 6)
	# Mark the pods for the shader (velvet, not bark).
	for i in pb.cols.size():
		pb.cols[i] = Color(pb.cols[i].r, pb.cols[i].g, pb.cols[i].b, 0.5)
	return {"wood": wb.build(), "leaves": lb.build(), "pods": pb.build(), "shapes": shapes}

static func baobab_material() -> ShaderMaterial:
	if baobab_mat == null:
		var sh := Shader.new()
		sh.code = BAOBAB_SHADER
		baobab_mat = ShaderMaterial.new()
		baobab_mat.shader = sh
	return baobab_mat

# Baobab bark: smooth and soft, grey with a pinkish-copper cast, creased in fine horizontal rings, with
# vertical streaks where the rain runs down, pale lichen, old scars, and darker down in the folds (the trunk's
# baked occlusion, COLOR.a, on the distance-field mesh). The pods (COLOR.a = 0.5) are velvety grey-green.
const BAOBAB_SHADER = """
shader_type spatial;
varying vec3 lp;
varying vec3 ln;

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

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	float pod = step(0.3, COLOR.a) * step(COLOR.a, 0.7);
	float occl = mix(COLOR.a, 1.0, pod);
	float big = vn(lp * 0.12);
	vec3 col = mix(vec3(0.6, 0.57, 0.54), vec3(0.66, 0.58, 0.52), big);   // grey with a faint copper-pink cast
	// Creases: fine wavy horizontal rings, deeper in places.
	// Creases: soft, wavy, broken horizontal wrinkles, like the skin on an elephant's leg.
	float ring = abs(fract(lp.y * 1.3 + vn(lp * vec3(0.5, 0.2, 0.5)) * 1.6 + vn(lp * 2.0) * 0.3) - 0.5);
	float crease = smoothstep(0.1, 0.02, ring) * smoothstep(0.35, 0.7, vn(lp * vec3(0.6, 1.5, 0.6) + 4.0));
	// Streaks running down, and a fine mottle.
	float streak = vn(vec3(lp.x * 3.0, lp.y * 0.15, lp.z * 3.0));
	float mottle = vn(lp * 4.0) * 0.6 + vn(lp * 11.0) * 0.4;
	col *= 0.86 + 0.18 * streak;
	col *= 0.92 + 0.12 * mottle;
	col *= 1.0 - crease * 0.18;
	// Old scars, rubbed smooth and paler.
	float scar = smoothstep(0.72, 0.78, vn(lp * vec3(0.3, 0.15, 0.3) + 9.0));
	col = mix(col, vec3(0.74, 0.68, 0.6), scar * 0.6);
	// Pale grey-green lichen in patches, more on the shaded side.
	float lich = smoothstep(0.7, 0.74, vn(lp * 2.0 + 3.0) * 0.6 + vn(lp * 9.0) * 0.4) * smoothstep(0.4, -0.3, ln.x);
	col = mix(col, vec3(0.74, 0.74, 0.68), lich * 0.45);
	col *= mix(0.4, 1.0, occl);
	// The pods: dull velvety grey-green, fine fuzz.
	vec3 pc = vec3(0.5, 0.5, 0.4) * (0.85 + 0.2 * vn(lp * 30.0));
	col = mix(col, pc, pod);
	ALBEDO = pow(col, vec3(2.2));
	ROUGHNESS = mix(0.78, 0.95, pod);
	SPECULAR = 0.35;
	AO = occl;
	AO_LIGHT_AFFECT = 0.5;
	float h = -crease * 0.8 + mottle * 0.2 + streak * 0.2;
	float bump = 0.22 * (1.0 - smoothstep(15.0, 50.0, length(VERTEX))) * (1.0 - pod);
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

# ---------- A weaver bird nest ----------
# A woven pouch about three units tall: a rounded chamber, and a short tube at the bottom to one side that is
# the way in, opening downward. Built as a distance field (hollow, walls a little thick so it is solid) and
# meshed once; saved as weaver_nest.res.

const NEST_K := 1.45                # the nest's shape below is drawn at 1; it is built this much bigger
const NEST_H := 3.2 * NEST_K

static func nest_sdf(q: Vector3) -> float:
	return nest_sdf_unit(q / NEST_K) * NEST_K

static func nest_sdf_unit(p: Vector3) -> float:
	var body := DesertLandmarks.ell(p - Vector3(0, 1.85, 0), Vector3(1.35, 1.3, 1.25))
	var tube := DesertLandmarks.round_cone(p, Vector3(0.75, 1.1, 0), Vector3(1.0, -0.35, 0), 0.62, 0.5)
	var top := DesertLandmarks.round_cone(p, Vector3(0, 2.9, 0), Vector3(0, 3.4, 0), 0.55, 0.2)   # where it is knotted on
	var outer := DesertLandmarks.smin(DesertLandmarks.smin(body, tube, 0.5), top, 0.5)
	var inner := DesertLandmarks.smin(DesertLandmarks.ell(p - Vector3(0, 1.85, 0), Vector3(1.12, 1.07, 1.02)),
		DesertLandmarks.round_cone(p, Vector3(0.75, 1.1, 0), Vector3(1.0, -0.6, 0), 0.4, 0.32), 0.35)
	var d := maxf(outer, -inner)
	# Ragged loose ends of grass round the mouth of the tube.
	d += 0.04 * sin(p.x * 13.0 + p.y * 7.0) * sin(p.z * 11.0 - p.y * 5.0)
	return d

static func build_nest() -> ArrayMesh:
	return DesertLandmarks.SurfaceNets.mesh(SavannaLandmarks.nest_sdf, Vector3(-1.7, -0.9, -1.6) * NEST_K, Vector3(2.0, 3.7, 1.6) * NEST_K, 0.11)

static func load_nest() -> void:
	if nest_mesh != null:
		return
	if ResourceLoader.exists(NEST_RES):
		nest_mesh = load(NEST_RES)
	else:
		nest_mesh = build_nest()
	nest_shape = nest_mesh.create_trimesh_shape()
	nest_shape.backface_collision = true

static func nest_material() -> ShaderMaterial:
	if nest_mat == null:
		var sh := Shader.new()
		sh.code = NEST_SHADER
		nest_mat = ShaderMaterial.new()
		nest_mat.shader = sh
	return nest_mat

const NEST_SHADER := """
shader_type spatial;
render_mode cull_disabled;
// Woven grass: long blades looping round and through each other, green where freshly built, straw where old.
instance uniform float fresh = 0.0;
varying vec3 lp;
varying vec3 ln;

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
// One layer of loose grass blades: in each cell of a grid, a short straight blade lying at its own angle.
// Several layers, shifted, cross over one another like the strips of a real weaver's nest.
vec2 blades(vec3 p, vec3 n, float freq, float seed) {
	vec3 q = p * freq + seed * 13.1;
	vec3 c = floor(q);
	vec3 f = fract(q) - 0.5;
	float h1 = h31(c + seed);
	float h2 = h31(c + seed + 5.7);
	vec3 dir = vec3(cos(h1 * 6.283), (h2 - 0.5) * 1.6, sin(h1 * 6.283));
	dir = normalize(dir - n * dot(dir, n) + vec3(0.0001));   // lying flat along the surface
	vec3 off = (vec3(h31(c + 2.3), h31(c + 4.1), h31(c + 8.9)) - 0.5) * 0.35;
	vec3 l = f - off;
	float along = dot(l, dir);
	float dist = length(l - dir * along);
	float b = smoothstep(0.16, 0.07, dist) * smoothstep(0.8, 0.5, abs(along));
	return vec2(b, h31(c + seed + 9.1));
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 green = vec3(0.36, 0.43, 0.17);
	vec3 straw = vec3(0.62, 0.53, 0.33);
	vec3 base = mix(straw, green, fresh * (0.7 + 0.3 * vn(lp * 1.3)));
	// The packed weave underneath: dark, with blades crossing over it in layers.
	vec3 col = base * 0.62;
	float h = 0.0;
	for (int k = 0; k < 12; k++) {
		vec2 bl = blades(lp, normalize(ln), 2.0 + float(k) * 0.35, float(k) * 1.7);
		vec3 bc = base * (0.8 + 0.45 * bl.y);
		col = mix(col, bc, bl.x);
		h = max(h, bl.x * (0.4 + 0.06 * float(k)));
	}
	col *= 0.92 + 0.16 * vn(lp * 25.0);
	// Sun-bleached on top, dusty below.
	col *= 0.9 + 0.15 * smoothstep(-0.2, 0.8, ln.y);
	if (!FRONT_FACING) {
		col *= 0.35;   // the dark inside
	}
	ALBEDO = pow(col, vec3(2.2));
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	float bump = 0.35 * (1.0 - smoothstep(8.0, 30.0, length(VERTEX)));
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
