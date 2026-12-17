extends SceneTree

# Streaming work that runs while you walk:
#   - finished terrain generation is applied a slice at a time, never lost or reordered;
#   - the region built next is the nearest ahead of a walking ant, and regions left far behind are dropped;
#   - finishing a column's deep ground re-meshes only the layers that can change: a chunk's mesh reads one layer above
#     and below itself, so the surface layers keep exactly the mesh they had;
#   - the slowest region pieces are spread over steps: a lake bed made a few tries at a time is the same bed as one made
#     in one go, and a termite colony brings its queen first, then the rooms' contents, then one termite per step.

class TestStreaming extends Streaming:
	var completed: Array[int] = []
	func gen_start_layers(job: Dictionary) -> void:
		completed.append(job["id"])
		if job["id"] == 1:
			OS.delay_msec(10)
			gen_done.append({"id": 4, "col": Vector2i(4, 0), "stage": 0})

class TestTerrain extends Terrain:
	var committed: Array[Vector3i] = []
	func commit_chunk(pos: Vector3i, _result: Array) -> void:
		committed.append(pos)
		OS.delay_msec(10)

class TestContent extends Content:
	func spawn_cave_contents(_col: Vector2i) -> void:
		pass

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestPopulation extends Population:
	var made := []
	func spawn_termite(_col: Dictionary, kind: String) -> void:
		made.append(kind)

var failures: Array[String] = []
var game: Main


func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)


func _initialize() -> void:
	run.call_deferred()


# The managers a Main makes for itself, which are freed by hand as the test never runs its _ready.
func detached_of(main: Main) -> Array[Node]:
	var detached: Array[Node] = []
	for property in main.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = main.get(property["name"])
			if value is Node and value.get_parent() == null and not detached.has(value):
				detached.append(value)
	return detached


func free_detached(detached: Array[Node]) -> void:
	for node in detached:
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()


func run() -> void:
	game = Main.new()
	var detached := detached_of(game)
	test_generation_budget()
	test_surface_priority()
	test_region_order()
	test_deep_remesh()
	test_lake_bed_parts()
	test_colony_steps()
	free_detached(detached)
	game.free()
	if failures.is_empty():
		print("[streaming-budget-test] PASS")
	else:
		for failure in failures:
			printerr("[streaming-budget-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)


func test_surface_priority() -> void:
	var stream := Streaming.new()
	var cc := Vector2i(-8, 5)
	var left := cc + Vector2i(-3, 0)
	var right := cc + Vector2i(3, 0)
	var side := cc + Vector2i(0, 3)
	var border := cc + Vector2i(-1, -1)
	stream.data_wanted = [left, side, right, border]
	stream.order_surface(cc, Vector2(10.2, 0))
	check(stream.data_wanted == [border, right, side, left], "The sprint path or immediate mesh border lost priority.")
	stream.order_surface(cc, Vector2(-10.2, 0))
	check(stream.data_wanted == [border, left, side, right], "Turning around did not reverse surface priority.")
	var far := Vector3i(9, 2, 0)
	var below := Vector3i(0, 1, 0)
	var beside := Vector3i(1, 2, 0)
	stream.remesh_queue.assign([far, beside, below])
	for cp in stream.remesh_queue:
		stream.remesh_set[cp] = true
	stream.prioritize_collision(Vector3(1, 33, 1))
	check(stream.remesh_queue == [below, beside, far], "Nearby collision must precede distant terrain without losing queued meshes.")

func test_generation_budget() -> void:
	var stream := TestStreaming.new()
	stream.m = game
	stream.max_gen_jobs = 0
	for i in range(1, 4):
		stream.gen_done.append({"id": i, "col": Vector2i(i, 0), "stage": 0})
	stream.gen_step(1.0)
	var ok := stream.completed == [1] and stream.gen_done.size() == 3
	if ok:
		ok = stream.gen_done[0]["id"] == 2 and stream.gen_done[1]["id"] == 3 and stream.gen_done[2]["id"] == 4
	stream.gen_step(1000.0)
	ok = ok and stream.completed == [1, 2, 3, 4] and stream.gen_done.is_empty()
	var old_terrain := game.terrain
	var terrain := TestTerrain.new()
	game.terrain = terrain
	for i in range(1, 3):
		var col := Vector2i(i, 2)
		stream.gen_inflight[Vector3i(col.x, col.y, 0)] = true
		stream.gen_done.append({"col": col, "stage": 1, "deep": false, "results": [[Vector3i(i, 0, 2), []]]})
	stream.gen_step(1.0)
	ok = ok and terrain.committed == [Vector3i(1, 0, 2)] and stream.gen_done.size() == 1
	ok = ok and stream.col_data.has(Vector2i(1, 2)) and stream.gen_inflight.has(Vector3i(2, 2, 0))
	stream.gen_step(1000.0)
	ok = ok and terrain.committed == [Vector3i(1, 0, 2), Vector3i(2, 0, 2)] and stream.gen_inflight.is_empty()
	game.terrain = old_terrain
	check(ok, "Completed terrain work exceeded its budget or was lost or reordered.")


func test_region_order() -> void:
	var ant := TestAnt.new()
	root.add_child(ant)
	game.ant = ant
	ant.global_position = Vector3(16, 0, 16)
	ant.velocity = Vector3(5, 0, 0)
	var stream := Streaming.new()
	stream.m = game
	stream.mesh_radius = 7
	var behind := Vector2i(-2, 0)
	var ahead := Vector2i(2, 0)
	var beside := Vector2i(0, 1)
	var far := Vector2i(20, 0)
	for key in [behind, far, beside, ahead]:
		stream.region_done[key] = true
		stream.region_queue.append(key)
	var order := [stream.next_region(), stream.next_region(), stream.next_region(), stream.next_region()]
	check(order == [ahead, beside, behind, null], "Regions were not built nearest and ahead first: %s." % str(order))
	check(not stream.region_done.has(far) and stream.region_done.has(ahead), "A region left far behind stayed queued or marked as made.")
	game.ant = null
	ant.free()


# A chunk whose density makes flat ground at y = 20.5, with a pocket of air just under layer 0 when `cave` is set.
func fill(cpos: Vector3i, cave: bool) -> Chunk:
	var ch := Chunk.new()
	for ly in Chunk.SIZE:
		for lz in Chunk.SIZE:
			for lx in Chunk.SIZE:
				var wy := cpos.y * Chunk.SIZE + ly
				var d := clampf(20.5 - float(wy), -1.0, 1.0)
				if cave and wy >= -7 and lx >= 4 and lx < 12 and lz >= 4 and lz < 12:
					d = -1.0
				var i := lx + lz * Chunk.SIZE + ly * Chunk.SIZE * Chunk.SIZE
				ch.density[i] = d
				ch.material[i] = Blocks.DIRT
	return ch


func vertices(world: World, cpos: Vector3i) -> PackedVector3Array:
	var mesh := SurfaceMesher.build(world, cpos)
	return PackedVector3Array() if mesh == null else mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func test_deep_remesh() -> void:
	var old_world := game.world
	var old_content := game.content
	var world := World.new()
	game.world = world
	game.content = TestContent.new()
	var stream := Streaming.new()
	stream.m = game
	world.pending_below = stream.col_deep_from
	var col := Vector2i.ZERO
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := col + Vector2i(dx, dz)
			stream.col_meshed[c] = true
			stream.col_deep_from[c] = 0
			for cy in range(0, 3):
				world.chunks[Vector3i(c.x, cy, c.y)] = fill(Vector3i(c.x, cy, c.y), false)
	var surface_before := vertices(world, Vector3i(0, 1, 0))
	var beside_before := vertices(world, Vector3i(1, 1, 0))
	# The column's deep ground arrives, with a cave just under the old bottom layer.
	for cy in range(Main.CY_MIN, 0):
		world.chunks[Vector3i(0, cy, 0)] = fill(Vector3i(0, cy, 0), true)
	stream.finish_deep(col)
	check(not surface_before.is_empty() and vertices(world, Vector3i(0, 1, 0)) == surface_before
		and vertices(world, Vector3i(1, 1, 0)) == beside_before, "Deep ground changed a surface layer's mesh.")
	check(not vertices(world, Vector3i(0, -1, 0)).is_empty(), "The test cave left no surface in the new deep ground.")
	var layers := {}
	for cp: Vector3i in stream.remesh_queue:
		layers[cp.y] = true
	check(stream.remesh_set.has(Vector3i(0, 0, 0)) and stream.remesh_set.has(Vector3i(-1, 0, 1)) and stream.remesh_set.has(Vector3i(0, -1, 0)),
		"Finishing deep ground did not re-mesh the layers that touch it.")
	check(not layers.has(1) and not layers.has(2), "Finishing deep ground re-meshed the surface layers.")
	check(int(stream.col_deep_from[col]) == Main.CY_MIN, "The column was not marked as fully generated.")
	game.content.free()
	game.content = old_content
	game.world = old_world


func test_lake_bed_parts() -> void:
	var beds := []
	var rngs := []
	for split in [[Main.LAKE_BED_TRIES], [6, 6, 6, Main.LAKE_BED_TRIES - 18]]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9001
		var bed := LakeBed.start(Vector3(16, 0, 16),
			func() -> Vector2: return Vector2(rng.randf_range(1.0, 31.0), rng.randf_range(1.0, 31.0)),
			func(x: float, _z: float) -> float: return -4.0 + 0.05 * x,
			func(x: float, z: float) -> float: return Vector2(x - 16.0, z - 16.0).length() / 24.0,
			0.0, rng)
		for tries in split:
			LakeBed.part(bed, tries)
		beds.append(bed)
		rngs.append(rng)
	var whole: Flora.Builder = beds[0]["b"]
	var parts: Flora.Builder = beds[1]["b"]
	check(not whole.verts.is_empty() and whole.verts == parts.verts and whole.cols == parts.cols and whole.idx == parts.idx
		and rngs[0].state == rngs[1].state, "A lake bed made a few tries at a time differs from one made in one go.")
	var holder := Node3D.new()
	root.add_child(holder)
	LakeBed.finish(beds[1], holder)
	check(holder.get_child_count() == 1 and holder.get_child(0) is MeshInstance3D, "Finishing a lake bed made no mesh.")
	holder.free()


func test_colony_steps() -> void:
	var main := TestMain.new()
	var detached := detached_of(main)
	root.add_child(main)
	main.stream.m = main
	var pop := TestPopulation.new()
	pop.m = main
	var col := {"dead": false, "queen_pos": Vector3(0, 1, 0), "royal": Vector3(0, 1, 0), "hall": Vector3(0, 1, 6),
		"x": 0.0, "z": 0.0}
	var job := {"key": Vector2i.ZERO, "items": []}
	pop.spawn_colony(col, job)
	var steps: Array = job.get("spawns", [])
	var queens := main.stream.region_node(Vector2i.ZERO).get_children().filter(func(n: Node) -> bool: return n is TermiteQueen)
	check(queens.size() == 1 and pop.made.is_empty() and steps.size() == 13,
		"A colony's termites were made in the same step as its queen (%d later steps)." % steps.size())
	if steps.size() == 13:
		(steps[0] as Callable).call()   # the rooms' contents, before the nurses that walk to the larder
		check(pop.made.is_empty(), "The rooms' step made termites.")
		for k in range(1, steps.size()):
			(steps[k] as Callable).call()
		check(pop.made == ["soldier", "soldier", "soldier", "soldier", "soldier", "soldier",
			"worker", "worker", "worker", "worker", "worker", "worker"],
			"A colony's later steps did not make its six soldiers and then its six workers: %s." % str(pop.made))
	main.free()
	free_detached(detached)
