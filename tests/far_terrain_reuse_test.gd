extends SceneTree

# A far picture that moves copies the samples it already has (far_terrain.gd update). It must come out exactly like a
# picture built from scratch at the new spot (ground, colours, water and stand-in trees) while working out far fewer
# heights, including after a jump with no overlap and after the hand-over distance changes.

class Probe extends FarTerrain:
	var lists := {}
	func make_stand_ins(list: Array, mesh: ArrayMesh) -> MultiMesh:
		var kind := str(list[0][5])
		if not lists.has(kind):
			lists[kind] = []
		lists[kind].append_array(list.duplicate(true))
		return super(list, mesh)

var heights := [0]
var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)


func picture(opening := 60.0) -> Probe:
	var ft := Probe.new()
	ft.radius = 240.0
	ft.step = 8.0
	ft.hole = opening
	ft.rebuild_dist = 20.0
	ft.tree_skip = 100.0
	ft.tree_chance = 0.5
	ft.height_fn = func(x: float, z: float) -> float:
		heights[0] += 1
		return 40.0 + 6.0 * sin(x * 0.013) + 4.0 * cos(z * 0.021)
	ft.kind_fn = func(x: float, z: float) -> int: return Blocks.GRASS if sin(x * 0.01 + z * 0.007) > -0.3 else Blocks.SAND
	ft.edge_fn = func(x: float, _z: float) -> float: return 10000.0 if x > -200.0 else 5.0
	ft.lake_fn = func(x: float, z: float) -> float: return 38.0 if Vector2(x - 120.0, z + 80.0).length() < 30.0 else -1.0e9
	ft.biome_fn = func(_x: float, _z: float) -> int: return Main.FOREST
	ft.glade_fn = func(x: float, z: float) -> float: return 1.0 if Vector2(x + 60.0, z - 150.0).length() < 25.0 else 0.0
	ft.woodland_fn = func(x: float, _z: float, _b: int) -> String: return "Birch grove" if x < 50.0 else "Autumn maple wood"
	root.add_child(ft)
	return ft


func build(ft: Probe, at: Vector2) -> int:
	ft.lists.clear()
	heights[0] = 0
	ft.update(at)
	while not ft.job.is_empty():
		ft.update(at)
	return heights[0]


func same(moved: Probe, fresh: Probe, label: String) -> void:
	check(moved.center == fresh.center, label + ": the pictures are not centred alike.")
	var a := moved.mesh_node.mesh.surface_get_arrays(0)
	var b := fresh.mesh_node.mesh.surface_get_arrays(0)
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR]:
		check(a[k] == b[k], label + ": the moved picture's ground differs from a fresh one.")
	check(not fresh.lists.is_empty() and moved.lists == fresh.lists, label + ": the moved picture's stand-in trees differ from a fresh one.")
	for kind: String in fresh.tree_nodes:
		var mm_b: MultiMesh = (fresh.tree_nodes[kind] as MultiMeshInstance3D).multimesh
		var node_a = moved.tree_nodes.get(kind)
		var mm_a: MultiMesh = (node_a as MultiMeshInstance3D).multimesh if node_a != null else null
		check((mm_a.instance_count if mm_a != null else 0) == (mm_b.instance_count if mm_b != null else 0),
			label + ": the moved picture shows a different number of stand-in trees.")


func run() -> void:
	var backing := picture(0.0)
	build(backing, Vector2.ZERO)
	var stride := backing.n - 1
	check(backing.indices.size() == stride * stride * 6, "The backing grid has missing faces.")
	var walk := Vector2(15.0, -4.0)
	backing.update(walk)
	check(backing.job.is_empty() and backing.backing.get_shader_parameter("player_xz") == walk,
		"The opening must follow the player even between grid rebuilds.")
	backing.free()
	var moved := picture()
	build(moved, Vector2(3, -5))
	var walked := build(moved, Vector2(37, 11))
	var fresh := picture()
	var from_scratch := build(fresh, Vector2(37, 11))
	same(moved, fresh, "Short walk")
	check(walked > 0 and walked * 4 < from_scratch, "A moved picture worked out %d heights; from scratch takes %d." % [walked, from_scratch])
	fresh.free()

	build(moved, Vector2(1000, -700))
	fresh = picture()
	build(fresh, Vector2(1000, -700))
	same(moved, fresh, "Jump with no overlap")
	fresh.free()

	moved.set_handover(150.0)
	var again := build(moved, Vector2(1000, -700))
	fresh = picture()
	fresh.set_handover(150.0)
	build(fresh, Vector2(1000, -700))
	same(moved, fresh, "New hand-over distance")
	check(again == 0, "Changing the hand-over distance worked out the ground again.")
	fresh.free()
	moved.free()

	if failures.is_empty():
		print("[far-terrain-reuse-test] PASS")
	else:
		for failure in failures:
			printerr("[far-terrain-reuse-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
