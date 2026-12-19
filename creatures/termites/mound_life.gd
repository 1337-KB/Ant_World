class_name MoundLife
extends RefCounted

# What is in a termite mound's rooms, so you can see the colony actually living there:
#   - the larder: a heap of what the workers have brought home (sugar crystals, pebbles, leaf fiber).
#     It grows as they bring more, and you can follow a worker down to it.
#   - nurseries: clutches of pale eggs, with a few curled larvae among them
#   - fungus rooms and stores: the spongy fungus combs termites farm on chewed plant matter
# Made when the colony moves in (population.gd), under the mound's land, so it goes when the land does.

const LARDER_MAX := 70        # most pieces shown in the heap

static var _mats := {}

static func mat(kind: String) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	var m: StandardMaterial3D
	match kind:
		"egg":
			m = BugParts.soft(Color(0.93, 0.9, 0.8), 0.35, 0.6, 0.35)
		"larva":
			m = BugParts.soft(Color(0.95, 0.9, 0.78), 0.4, 0.55, 0.2)
		"fungus":
			m = BugParts.soft(Color(0.82, 0.74, 0.58), 0.9, 0.2)
			m.detail_normal = BugParts.pits()   # crumbly, pitted
			m.uv2_scale = Vector3.ONE * 4.0
		"sugar":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.94, 0.92, 0.86)
			m.roughness = 0.25
			m.metallic_specular = 0.7
		"pebble":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.5, 0.47, 0.43)
			m.roughness = 0.9
		_:
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.42, 0.45, 0.24)
			m.roughness = 0.8
	_mats[kind] = m
	return m

# The floor under a room's middle (from the earth itself), or a guess when the ground is not there yet.
static func floor_of(world, chm: Dictionary) -> Vector3:
	var c: Vector3 = chm["c"]
	var r: Vector3 = chm["r"]
	if world != null:
		var hit = world.raycast(c, Vector3.DOWN, r.y + 4.0, 0.1)
		if hit != null:
			return hit
	return Vector3(c.x, c.y - r.y + 0.3, c.z)

static func decorate(col: Dictionary, parent: Node3D, world) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2(float(col["x"]), float(col["z"])))
	# The larder: its own room, or failing that a store room, or the great hall.
	var larder_i := -1
	var chs: Array = col.get("chambers", [])
	for want in ["larder", "store", "hall"]:
		for i in chs.size():
			if String(chs[i]["role"]) == want:
				larder_i = i
				break
		if larder_i >= 0:
			break
	for ci in chs.size():
		var chm: Dictionary = chs[ci]
		var role := String(chm["role"])
		if ci == larder_i:
			var heap := Node3D.new()
			heap.name = "Larder"
			parent.add_child(heap)
			heap.global_position = floor_of(world, chm)
			col["larder_node"] = heap
			col["larder_floor"] = heap.global_position
			col["larder_shown"] = -1
			update_larder(col)
		elif role == "nursery":
			var clutch := eggs(parent, floor_of(world, chm), chm["r"], rng)
			if not col.has("egg_nodes"):
				col["egg_nodes"] = {}
			col["egg_nodes"][ci] = clutch   # mound_raid.gd clears it away when you spoil the nursery
			if MoundDefense.is_spoiled(col, ci):
				clutch.queue_free()   # made all the same, so the rooms after it come out as they always do
		elif role == "fungus" or role == "store" and ci != larder_i:
			combs(parent, floor_of(world, chm), chm["r"], rng)

# Where workers bring food: the larder's floor, or the great hall if this mound has no larder.
static func larder_spot(col: Dictionary) -> Vector3:
	if col.has("larder_floor"):
		return col["larder_floor"]
	return col.get("larder", col["hall"])

# Rebuilds the heap when the amount stored has changed.
static func update_larder(col: Dictionary) -> void:
	var heap = col.get("larder_node")
	if heap == null or not is_instance_valid(heap):
		return
	var stock: Dictionary = col["stock"]
	var counts := {}
	var total := 0
	for k in ["sugar", "pebble", "fiber"]:
		counts[k] = int(stock.get(k, 0))
		total += int(counts[k])
	var shown := mini(total, LARDER_MAX)
	if shown == int(col.get("larder_shown", -1)):
		return
	col["larder_shown"] = shown
	for ch in (heap as Node3D).get_children():
		ch.queue_free()
	if total == 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 77

	for k in ["sugar", "pebble", "fiber"]:
		var n := int(round(float(counts[k]) / float(total) * shown))
		for j in n:
			# A heap: pieces lie in a disc, piled higher toward the middle as the heap grows.
			var spread := 0.3 + 0.07 * sqrt(float(shown))
			var a := rng.randf() * TAU
			var d := pow(rng.randf(), 0.8) * spread
			var y := (1.0 - d / spread) * 0.09 * sqrt(float(shown)) * rng.randf_range(0.6, 1.0) + 0.05
			var mi := MeshInstance3D.new()
			match k:
				"sugar":
					var bm := BoxMesh.new()   # a chipped crystal: never a neat cube
					var k2 := rng.randf_range(0.07, 0.12)
					bm.size = Vector3(k2 * rng.randf_range(0.7, 1.3), k2 * rng.randf_range(0.6, 1.1), k2 * rng.randf_range(0.8, 1.5))
					mi.mesh = bm
				"pebble":
					var sm := SphereMesh.new()
					sm.radius = rng.randf_range(0.08, 0.14)
					sm.height = sm.radius * 1.5
					sm.radial_segments = 8
					sm.rings = 4
					mi.mesh = sm
				_:
					var cm := CapsuleMesh.new()
					cm.radius = 0.035
					cm.height = rng.randf_range(0.3, 0.5)
					cm.radial_segments = 6
					cm.rings = 2
					mi.mesh = cm
			mi.material_override = mat(k)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(heap as Node3D).add_child(mi)
			mi.position = Vector3(cos(a) * d, y, sin(a) * d)
			mi.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
			if k == "fiber":
				mi.rotation = Vector3(PI * 0.5 + rng.randf_range(-0.3, 0.3), rng.randf() * TAU, 0.0)   # strands lie down

static func batch(parent: Node3D, mesh: Mesh, kind: String, poses: Array[Transform3D]) -> void:
	var group := MultiMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.mesh = mesh
	group.instance_count = poses.size()
	for i in poses.size():
		group.set_instance_transform(i, poses[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = group
	node.material_override = mat(kind)
	if kind == "egg":
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

static func eggs(parent: Node3D, at: Vector3, r: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	var egg := SphereMesh.new()
	egg.radius = 0.09
	egg.height = 0.26
	egg.radial_segments = 10
	egg.rings = 6
	var egg_poses: Array[Transform3D] = []
	var larva_poses: Array[Transform3D] = []
	for clutch in rng.randi_range(2, 3):
		var ca := rng.randf() * TAU
		var cd := rng.randf_range(0.0, minf(r.x, r.z) * 0.45)
		var cc := Vector3(cos(ca) * cd, 0.0, sin(ca) * cd)
		for e in rng.randi_range(14, 26):
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * 0.55
			var pos := cc + Vector3(cos(a) * d, 0.08 + (0.55 - d) * 0.18 * rng.randf(), sin(a) * d)
			var rot := Vector3(PI * 0.5 + rng.randf_range(-0.5, 0.5), rng.randf() * TAU, 0.0)
			egg_poses.append(Transform3D(Basis.from_euler(rot), pos))
		for l in rng.randi_range(2, 4):   # larvae: pale, soft, curled into a C, in a few segments
			var a2 := rng.randf() * TAU
			var lc := cc + Vector3(cos(a2) * 0.75, 0.0, sin(a2) * 0.75)
			var turn := rng.randf() * TAU
			for k in 5:
				var t := float(k) / 4.0
				var ang := turn + lerpf(-1.2, 1.2, t)
				var radius := lerpf(0.07, 0.045, absf(t - 0.35))
				var pos := lc + Vector3(cos(ang), 0.0, sin(ang)) * 0.12 + Vector3(0, radius * 0.9, 0)
				larva_poses.append(Transform3D(Basis.from_scale(Vector3.ONE * radius), pos))
	var segment := SphereMesh.new()
	segment.radius = 1.0
	segment.height = 2.0
	segment.radial_segments = 8
	segment.rings = 4
	batch(root, egg, "egg", egg_poses)
	batch(root, segment, "larva", larva_poses)
	return root

static func combs(parent: Node3D, at: Vector3, r: Vector3, rng: RandomNumberGenerator) -> void:
	# Fungus combs: pale, crumbly, brain-like lumps. Each is a cluster of smaller swellings.
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	var lump := SphereMesh.new()
	lump.radius = 0.5
	lump.height = 1.0
	lump.radial_segments = 12
	lump.rings = 6
	var poses: Array[Transform3D] = []
	for i in rng.randi_range(3, 5):
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.0, minf(r.x, r.z) * 0.6)
		var base := Vector3(cos(a) * d, 0.0, sin(a) * d)
		var size := rng.randf_range(0.45, 0.8)
		for k in rng.randi_range(5, 9):
			var o := Vector3(rng.randf_range(-1, 1), 0.0, rng.randf_range(-1, 1)) * size * 0.5
			var s2 := size * rng.randf_range(0.35, 0.65)
			var pos := base + o + Vector3(0, s2 * 0.35 + rng.randf() * size * 0.3, 0)
			var size3 := Vector3(s2, s2 * rng.randf_range(0.6, 0.9), s2 * rng.randf_range(0.8, 1.2))
			poses.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(size3), pos))
	batch(root, lump, "fungus", poses)
