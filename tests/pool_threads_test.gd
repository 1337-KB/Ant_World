extends SceneTree

# A column's ground is worked out on a worker thread (streaming.gd gen_cache_worker) while the water (water.gd) adds and
# removes its own keys in the same pools on the main thread. A worker must be handed frozen copies of the pools, never
# the live ones the water writes to, and must still work out exactly the same ground: lake beds, banks and islands.

var error := ""

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and error == "":
		error = message

func run() -> void:
	var terrain := Terrain.new()
	terrain.setup_noise()
	var water := Water.new()
	terrain.water = water
	var lake := {}
	for p: Dictionary in terrain.pools_at(1.0, 1.0):   # the square holding the start always has a lake
		if p.get("lake", false):
			lake = p
	check(not lake.is_empty(), "The start square has no lake.")
	if error == "":
		var mid := Vector2(float(lake["x"]), float(lake["z"]))
		var r := float(lake["radius"])
		# Columns across the lake and its banks, both ways, worked out on the main thread first.
		var cols: Array[Vector2i] = []
		for k in range(-ceili(r * 1.4 / Chunk.SIZE), ceili(r * 1.4 / Chunk.SIZE) + 1):
			for c: Vector2i in [Vector2i(floori(mid.x / Chunk.SIZE) + k, floori(mid.y / Chunk.SIZE)),
					Vector2i(floori(mid.x / Chunk.SIZE), floori(mid.y / Chunk.SIZE) + k)]:
				if not c in cols:
					cols.append(c)
		var expected := {}
		var deepest := INF
		for col in cols:
			terrain.ready_pools(col)
			expected[col] = terrain.gen_column_cache(col)
			deepest = minf(deepest, float(expected[col]["min"]))
		check(deepest < float(lake["rim"]) - 2.0, "The test columns do not cross the lake bed.")
		# The same columns on a worker, while the main thread keeps adding and removing keys in the live lake, as the
		# water does with its mesh, cells and slices (enough of them that the dictionary is rebuilt each time).
		var got := {}
		var handed := []
		var task := WorkerThreadPool.add_task(func() -> void:
			handed.append_array(terrain.pools_at(mid.x, mid.y))
			for col in cols:
				got[col] = terrain.gen_column_cache(col))
		var rounds := 0
		while not WorkerThreadPool.is_task_completed(task):
			for j in 16:
				lake["w%d" % j] = rounds
			for j in 16:
				lake.erase("w%d" % j)
			rounds += 1
		WorkerThreadPool.wait_for_task_completion(task)
		check(not handed.is_empty(), "A worker was handed no pools at the start lake.")
		for p: Dictionary in handed:
			check(p.is_read_only() and not is_same(p, lake), "A worker was handed the live pools the water writes to.")
		for col in cols:
			check(got.has(col) and got[col]["h"] == expected[col]["h"] and got[col]["k"] == expected[col]["k"],
				"A worker worked out different ground at the lake than the main thread.")
		# The main thread still gets the live pools, for the water to write to.
		var live := false
		for p: Dictionary in terrain.pools_at(mid.x, mid.y):
			live = live or is_same(p, lake)
		check(live and not lake.is_read_only(), "The main thread lost the live pools the water writes to.")
	terrain.streams.terrain = null
	terrain.water = null
	water.free()
	if error != "":
		printerr("[pool-threads-test] FAIL: " + error)
		quit(1)
	else:
		print("[pool-threads-test] PASS")
		quit(0)
