extends SceneTree

# Walks the ant forward through a fresh world with real key presses and reports how smooth the frames are and how
# far ahead the scenery is ready. Only runs in an isolated user directory (run_smoke.ps1 -MovementOnly), so it never
# reads or writes your save. Results are printed as one "[move-bench]" JSON line.

const SETTLE_LIMIT := 150.0   # seconds allowed for the starting area to finish loading
const QUIET_FRAMES := 60      # the start counts as settled after this many frames with nothing left to build
const STAND_SECONDS := 10.0
const WALK_SECONDS := 40.0
const NEAR_VIEW := 64.0       # scenery this close should already be there when you walk up to it

var game: Main
var physics_steps := 0
var physics_start_us := 0
var pre_draw_us := 0
var post_draw_us := 0
var nodes_added := 0
var nodes_removed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		fail("Expected the isolated user directory.")
		return
	var actual := ProjectSettings.globalize_path("user://").simplify_path().replace("\\", "/").trim_suffix("/")
	var expected := args[0].simplify_path().replace("\\", "/").trim_suffix("/")
	if actual.to_lower() != expected.to_lower():
		fail("User directory is not the isolated test directory: " + actual)
		return
	if FileAccess.file_exists(SaveGame.PATH) and not args.has("existing-save"):
		fail("The isolated test directory unexpectedly contains a save.")
		return
	var scene := load("res://main.tscn") as PackedScene
	game = scene.instantiate() as Main
	root.add_child(game)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # measure the work, not the monitor
	game.perf.timer = -1.0e12   # keep the per-system timings adding up; each phase reads and clears them itself
	physics_frame.connect(on_physics_frame)
	RenderingServer.frame_pre_draw.connect(func() -> void: pre_draw_us = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: post_draw_us = Time.get_ticks_usec())
	node_added.connect(func(_n: Node) -> void: nodes_added += 1)
	node_removed.connect(func(_n: Node) -> void: nodes_removed += 1)
	if OS.get_environment("ANT_MOUND_PROFILE") == "1":
		await mound_profile()
		return
	var settle := await settle_world()
	if OS.get_environment("ANT_STREAM_SPRINT") == "1" and game.loading:
		fail("World still loading at sprint start.")
		return
	var cols_start := game.stream.mesh_radius
	var stand := await sample(STAND_SECONDS, false)
	if OS.get_environment("ANT_RENDER_PROFILE") == "1":
		await profile_render()
	var walk := await sample(WALK_SECONDS, true)
	if float(walk["travelled"]) < 20.0:
		print("[move-bench] Incomplete walk: ", walk["travelled"], " units, ", walk["movement_wait_frames"], " terrain waits, ", walk["fps"], " FPS. Standing: ", stand["fps"], " FPS. Settled: ", settle)
		fail("The ant did not walk far enough to measure streaming.")
		return
	# Someone pressing Esc in the window (the menu stops the ant) or moving a slider makes the run not comparable.
	var interrupted: bool = cols_start != game.stream.mesh_radius or int(stand["menu_open_frames"]) + int(walk["menu_open_frames"]) > 0
	var result := {
		"settings": {"draw_cols": game.stream.mesh_radius, "draw_cols_start": cols_start, "quality": game.gfx.quality,
			"render_scale": root.scaling_3d_scale, "window": DisplayServer.window_get_size(),
			"no_focus": DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS)},
		"interrupted": interrupted, "settle": settle, "stand": stand, "walk": walk}
	if interrupted:
		printerr("[move-bench] WARNING: the Esc menu was opened or Draw distance changed during the run")
	print("[move-bench] ", JSON.stringify(result))
	quit(0)


func mound_profile() -> void:
	var colony := game.terrain.mound_at_cell(Vector2i(-1, -1))
	if colony.is_empty():
		fail("Expected the starting forest mound.")
		return
	game.ant.global_position = colony["hall"]
	game.ant.process_mode = Node.PROCESS_MODE_DISABLED
	var settle := await settle_world()
	if game.loading:
		fail("Mound still loading.")
		return
	game.ant.invuln = 1000.0
	# Fixed lens and angle for comparable measurements across player FOVs.
	# Mirror the live camera's enclosure range after the cover check.
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.global_position = colony["hall"]
	camera.look_at(colony["royal"])
	camera.current = true
	game.ant.camera.global_position = camera.global_position
	var result := {"settle": settle}
	for mode in ["hall", "hall_repeat"]:
		for i in 15:
			await process_frame
			camera.far = game.ant.camera.far
		var stats := await sample(6.0, false)
		print("[mound] ", mode, " fps=", stats.fps, " gpu=", stats.gpu_avg, " physics=", stats.physics_avg,
			" calls=", stats.draw_calls, " triangles_k=", stats.triangles_k, " termites=", colony.soldiers + colony.workers,
			" far=", camera.far, " openness=", game.atmos.openness, " enclosed=", game.atmos.enclosed_mound)
		result[mode] = stats
	print("[move-bench] ", JSON.stringify(result))
	quit()

func on_physics_frame() -> void:
	if physics_steps == 0:
		physics_start_us = Time.get_ticks_usec()
	physics_steps += 1


func busy() -> bool:
	var st := game.stream
	return (bool(game.get("loading")) or not st.data_wanted.is_empty() or not st.gen_inflight.is_empty() or not st.region_queue.is_empty()
		or not st.remesh_queue.is_empty() or not st.mesh_inflight.is_empty() or not game.content.region_job.is_empty()
		or not game.hill_grass.wanted.is_empty() or not game.mid_terrain.job.is_empty() or not game.far_terrain.job.is_empty())


func settle_world() -> Dictionary:
	var start := Time.get_ticks_msec()
	var quiet := 0
	var frames := 0
	var report := 10.0
	while quiet < QUIET_FRAMES and (Time.get_ticks_msec() - start) / 1000.0 < SETTLE_LIMIT:
		await process_frame
		frames += 1
		quiet = 0 if busy() else quiet + 1
		var seconds := (Time.get_ticks_msec() - start) / 1000.0
		if seconds >= report:
			report += 10.0
			print("[move-bench] settling %.0f s" % seconds)
	return {"seconds": (Time.get_ticks_msec() - start) / 1000.0, "frames": frames, "settled": quiet >= QUIET_FRAMES}


func hold(code: Key, down: bool) -> void:
	if Input.is_key_pressed(code) == down:
		return
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func percentile(sorted: Array[float], p: float) -> float:
	return sorted[clampi(ceili(float(sorted.size()) * p) - 1, 0, sorted.size() - 1)]


func profile_render() -> void:
	# Hold the same view and simulation time for each isolated GPU comparison.
	var scale_before := root.scaling_3d_scale
	var lod_before := root.mesh_lod_threshold
	var sun_before := game.atmos.sun.shadow_enabled
	var moon_before := game.atmos.moon.shadow_enabled
	var env := game.atmos.env
	var ssao := env.ssao_enabled
	var fog := env.volumetric_fog_enabled
	paused = true
	for mode in ["base", "grass_off", "shadows_off", "half_scale", "lod", "effects_off", "base_again"]:
		match mode:
			"grass_off": game.hill_grass.root.visible = false
			"shadows_off":
				game.atmos.sun.shadow_enabled = false
				game.atmos.moon.shadow_enabled = false
			"half_scale": root.scaling_3d_scale = 0.5
			"lod": root.mesh_lod_threshold = 8.0
			"effects_off":
				env.ssao_enabled = false
				env.volumetric_fog_enabled = false
		var times: Array[float] = []
		for i in 30:
			await process_frame
			if i >= 10:
				times.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		times.sort()
		print("[render-profile] ", mode, " median GPU ms ", times[10], " primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		game.hill_grass.root.visible = true
		game.atmos.sun.shadow_enabled = sun_before
		game.atmos.moon.shadow_enabled = moon_before
		root.scaling_3d_scale = scale_before
		root.mesh_lod_threshold = lod_before
		env.ssao_enabled = ssao
		env.volumetric_fog_enabled = fog
	paused = false

func sample(seconds: float, walking: bool) -> Dictionary:
	# Optional streaming stress route. Move at sprint speed over obstacles
	# without bypassing the terrain or water readiness checks.
	var route := walking and OS.get_environment("ANT_STREAM_SPRINT") == "1"
	var ahead_ready := 0
	var blocked := {}
	if route:
		game.ant.process_mode = Node.PROCESS_MODE_DISABLED
	var perf := game.perf
	perf.window.clear()
	perf.worst.clear()
	perf.frame_acc.clear()
	perf.frames = 0
	var vp := root.get_viewport_rid()
	var frames: Array[float] = []
	var totals := {"gpu": 0.0, "draw_cpu": 0.0, "physics": 0.0, "steps": 0.0, "process": 0.0, "draw": 0.0, "draws": 0.0, "objects": 0.0, "triangles": 0.0}
	var peaks := {"columns": 0, "meshes": 0, "regions": 0, "grass": 0, "nodes_added": 0, "nodes_removed": 0}
	var gaps: Array[float] = []
	var ready_near := 0.0
	var probes := 0
	var waits := 0
	var menu_frames := 0
	var travelled := 0.0
	var last_pos := game.ant.global_position
	var start := Time.get_ticks_usec()
	var last := start
	var next_probe := 0.0
	await process_frame
	physics_steps = 0
	nodes_added = 0
	nodes_removed = 0
	var added_total := 0
	var removed_total := 0
	last = Time.get_ticks_usec()
	start = last
	while (Time.get_ticks_usec() - start) / 1.0e6 < seconds:
		if route:
			game.ant.velocity = Vector3.FORWARD * Ant.SPEED * Ant.SPRINT_MULT
			var next := last_pos + game.ant.velocity * minf(0.25, root.get_process_delta_time())
			next.y = game.terrain.ground_height(next.x, next.z) + 1.0
			if game.player_movement_ready(last_pos, next):
				game.ant.global_position = next
			else:
				var reason := game.stream.movement_wait_reason
				blocked[reason] = int(blocked.get(reason, 0)) + 1
		elif walking:
			hold(KEY_W, true)
			hold(KEY_SHIFT, true)
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		# The last frame in three parts: every script's _process (and freeing nodes), drawing, then physics steps.
		if pre_draw_us > last and post_draw_us >= pre_draw_us:
			totals["process"] += (pre_draw_us - last) / 1000.0
			totals["draw"] += (post_draw_us - pre_draw_us) / 1000.0
		last = now
		if physics_steps > 0:
			totals["physics"] += (now - physics_start_us) / 1000.0
		totals["steps"] += physics_steps
		physics_steps = 0
		totals["gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		totals["draw_cpu"] += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		totals["draws"] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		totals["objects"] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		totals["triangles"] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var pos := game.ant.global_position
		travelled += Vector2(pos.x - last_pos.x, pos.z - last_pos.z).length()
		last_pos = pos
		if not game.stream.movement_wait_reason.is_empty():
			var state := "frame_" + game.stream.movement_wait_reason
			blocked[state] = int(blocked.get(state, 0)) + 1
			waits += 1
		if game.settings_menu != null and game.settings_menu.is_open:
			menu_frames += 1
		peaks["columns"] = maxi(peaks["columns"], game.stream.data_wanted.size())
		peaks["meshes"] = maxi(peaks["meshes"], game.stream.remesh_queue.size())
		peaks["regions"] = maxi(peaks["regions"], game.stream.region_queue.size())
		peaks["grass"] = maxi(peaks["grass"], game.hill_grass.wanted.size())
		peaks["nodes_added"] = maxi(peaks["nodes_added"], nodes_added)
		peaks["nodes_removed"] = maxi(peaks["nodes_removed"], nodes_removed)
		added_total += nodes_added
		removed_total += nodes_removed
		nodes_added = 0
		nodes_removed = 0
		if (now - start) / 1.0e6 >= next_probe:
			next_probe += 0.5
			var s := scenery(pos)
			if route:
				var ahead := pos + Vector3.FORWARD * 48.0
				var key := game.stream.region_key(ahead.x, ahead.z)
				if game.stream.region_ground_built(key) and game.stream.region_nodes.has(key) and game.stream.region_nodes[key].visible:
					ahead_ready += 1
			gaps.append(s.x)
			ready_near += s.y
			probes += 1
	if route:
		game.ant.process_mode = Node.PROCESS_MODE_INHERIT
	elif walking:
		hold(KEY_W, false)
		hold(KEY_SHIFT, false)
	var count := float(frames.size())
	var total_ms := 0.0
	for f in frames:
		total_ms += f
	var sorted := frames.duplicate()
	sorted.sort()
	gaps.sort()
	var gap_total := 0.0
	for g in gaps:
		gap_total += g
	var systems := {}
	for key in perf.window:
		systems[key] = [snappedf(float(perf.window[key]) / 1000.0 / count, 0.01), snappedf(float(perf.worst.get(key, 0)) / 1000.0, 0.1)]
	return {
		"sprint_route": route, "wait_reasons": blocked, "ahead_ready": float(ahead_ready) / maxi(probes, 1) if route else null,
		"frames": frames.size(), "fps": snappedf(count / (total_ms / 1000.0), 0.1),
		"frame_avg": snappedf(total_ms / count, 0.01), "frame_p50": snappedf(percentile(sorted, 0.5), 0.01),
		"frame_p95": snappedf(percentile(sorted, 0.95), 0.01), "frame_p99": snappedf(percentile(sorted, 0.99), 0.01),
		"frame_max": snappedf(sorted.back(), 0.01),
		"physics_avg": snappedf(totals["physics"] / count, 0.01), "physics_steps": snappedf(totals["steps"] / count, 0.01),
		"process_avg": snappedf(totals["process"] / count, 0.01), "draw_avg": snappedf(totals["draw"] / count, 0.01),
		"gpu_avg": snappedf(totals["gpu"] / count, 0.01), "draw_cpu_avg": snappedf(totals["draw_cpu"] / count, 0.01),
		"draw_calls": roundi(totals["draws"] / count), "objects": roundi(totals["objects"] / count),
		"triangles_k": roundi(totals["triangles"] / count / 1000.0),
		"systems": systems, "peaks": peaks, "travelled": snappedf(travelled, 0.1), "movement_wait_frames": waits,
		"menu_open_frames": menu_frames,
		"nodes_added_per_s": roundi(added_total / (total_ms / 1000.0)), "nodes_removed_per_s": roundi(removed_total / (total_ms / 1000.0)),
		"scenery_gap_min": snappedf(gaps[0], 0.1), "scenery_gap_avg": snappedf(gap_total / float(gaps.size()), 0.1),
		"near_ready": snappedf(ready_near / float(maxi(probes, 1)), 0.001),
		"creatures": Registry.of("creatures").size()}


# Distance to the nearest scenery square around the ant that is not built and shown yet, and the share of the squares
# within NEAR_VIEW that are. Only the detailed ground carries scenery, so the search stops a column inside its edge.
func scenery(pos: Vector3) -> Vector2:
	var st := game.stream
	var queued := {}
	for key in st.region_queue:
		queued[key] = true
	var building: Vector2i = game.content.region_job.get("key", Vector2i(1 << 29, 1 << 29))
	var here := Vector2(pos.x, pos.z)
	var reach := float(st.mesh_radius - 1) * Chunk.SIZE
	var center := st.region_key(pos.x, pos.z)
	var span := ceili(reach / Main.REGION_SIZE) + 1
	var nearest := reach
	var total := 0
	var ready := 0
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var key := center + Vector2i(dx, dz)
			if not st.col_in_world(key * 2):
				continue
			var d := ((Vector2(key) + Vector2(0.5, 0.5)) * Main.REGION_SIZE).distance_to(here)
			if d > reach:
				continue
			var done: bool = st.region_done.has(key) and not queued.has(key) and building != key and bool(st.region_ready.get(key, false))
			if d <= NEAR_VIEW:
				total += 1
				if done:
					ready += 1
			if not done:
				nearest = minf(nearest, d)
	return Vector2(nearest, float(ready) / maxf(float(total), 1.0))


func fail(message: String) -> void:
	printerr("[move-bench] FAIL: " + message)
	quit(1)
