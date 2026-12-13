extends SceneTree

const SAMPLE_FRAMES := 300
const TEST_SUGAR := 3
const TEST_SOIL := 7.25
const TEST_WATER := 11.0

var game: Main
var startup_ms := 0.0
var frame_times: Array[float] = []


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["write", "read"]:
		fail("Expected a phase and an isolated user directory.")
		return
	var actual_dir := ProjectSettings.globalize_path("user://").simplify_path().replace("\\", "/").trim_suffix("/")
	var expected_dir := args[1].simplify_path().replace("\\", "/").trim_suffix("/")
	if actual_dir.to_lower() != expected_dir.to_lower():
		fail("User directory is not the isolated test directory: " + actual_dir)
		return

	var start := Time.get_ticks_usec()
	var scene := load("res://main.tscn") as PackedScene
	if scene == null:
		fail("Could not load the main scene.")
		return
	game = scene.instantiate() as Main
	if game == null:
		fail("Could not instantiate the main scene.")
		return
	root.add_child(game)
	startup_ms = float(Time.get_ticks_usec() - start) / 1000.0
	if not is_instance_valid(game.ant) or not is_instance_valid(game.ant.camera) or not game.ant.camera.is_inside_tree():
		fail("The ant or its camera was not created.")
		return
	if game.crafting == null or game.save == null:
		fail("Game startup did not complete.")
		return

	if args[0] == "read":
		if not game.save.has_save:
			fail("The game did not load the test save.")
			return
		if game.ant.inventory["sugar"] != TEST_SUGAR or not is_equal_approx(game.ant.soil, TEST_SOIL) or not is_equal_approx(game.ant.water, TEST_WATER):
			fail("The ant's saved inventory or resources were not restored.")
			return
		if game.ant.acid_bombs != 2 or game.ant.selected_ammo != Ant.Ammo.ACID_BOMB:
			fail("Acid bombs or selected ammo were not restored.")
			return
		print("[smoke] save/load PASS")
		quit(0)
		return

	if game.save.has_save:
		fail("The isolated test directory unexpectedly contains a save.")
		return
	print("[smoke] sampling %d frames" % SAMPLE_FRAMES)
	for i in SAMPLE_FRAMES:
		var frame_start := Time.get_ticks_usec()
		await process_frame
		frame_times.append(float(Time.get_ticks_usec() - frame_start) / 1000.0)

	game.ant.inventory["sugar"] = TEST_SUGAR
	game.ant.soil = TEST_SOIL
	game.ant.water = TEST_WATER
	game.ant.acid_bombs = 2
	game.ant.selected_ammo = Ant.Ammo.ACID_BOMB
	game.save.save_now(false, true)
	if not FileAccess.file_exists(SaveGame.PATH):
		fail("The save file was not written.")
		return

	frame_times.sort()
	var total := 0.0
	for value in frame_times:
		total += value
	var stream := game.stream
	var metrics := {
		"godot_version": Engine.get_version_info().get("string", ""),
		"mode": "windowed",
		"scene_startup_ms": startup_ms,
		"sample_frames": SAMPLE_FRAMES,
		"average_frame_ms": total / float(frame_times.size()),
		"p95_frame_ms": frame_times[ceili(float(frame_times.size()) * 0.95) - 1],
		"peak_frame_ms": frame_times.back(),
		"static_memory_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"render_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()),
		"render_gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()),
		"terrain_columns_waiting": stream.data_wanted.size(),
		"terrain_columns_building": stream.gen_inflight.size(),
		"deep_columns_waiting": stream.deep_wanted.size(),
		"regions_waiting": stream.region_queue.size(),
		"meshes_waiting": stream.remesh_queue.size(),
		"meshes_building": stream.mesh_inflight.size(),
		"drawn_chunks": stream.chunk_nodes.size(),
	}
	var file := FileAccess.open("user://benchmark.json", FileAccess.WRITE)
	if file == null:
		fail("Could not write benchmark JSON.")
		return
	file.store_string(JSON.stringify(metrics, "\t"))
	file.close()
	print("[smoke] startup and save PASS")
	print("[smoke] benchmark ", JSON.stringify(metrics))
	quit(0)


func fail(message: String) -> void:
	printerr("[smoke] FAIL: " + message)
	quit(1)
