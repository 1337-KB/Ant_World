extends SceneTree

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func _unhandled_input(_event: InputEvent) -> void:
		pass
	func show_message(_text: String) -> void:
		pass

class TestAnt extends Ant:
	func _ready() -> void:
		camera = Camera3D.new()
		add_child(camera)
		model = AntModel.new()
		add_child(model)
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestWorld extends World:
	var hit := Vector3(5, 8, 8)
	var strokes: Array = []
	var shaped_strokes: Array = []
	func raycast(_origin: Vector3, _dir: Vector3, _max_dist: float, _step: float = 0.1) -> Variant:
		return hit
	func dig_capsule(a: Vector3, b: Vector3, radius: float) -> Array[Vector3i]:
		strokes.append({"from": a, "to": b, "radius": radius})
		return super(a, b, radius)
	func dig_shape(center: Vector3, axis: Vector3, up: Vector3, radius: float, shape: String) -> Array[Vector3i]:
		shaped_strokes.append({"center": center, "radius": radius, "shape": shape})
		return super(center, axis, up, radius, shape)

class TestStream extends Streaming:
	func mark_edited(_chunks: Array) -> void:
		pass
	func queue_remesh(_chunks: Array, _point: Vector3, _edit := true) -> void:
		pass

class TestContent extends Content:
	func wake_pickups(_point: Vector3, _radius: float) -> void:
		pass

class TestWater extends Water:
	func mark_water_dirty(_point: Vector3, _radius: float) -> void:
		pass

class TestDigging extends Digging:
	var protected_ground := false
	var sprays := 0
	func is_protected(_point: Vector3, _radius: float) -> bool:
		return protected_ground
	func clear_decor_near(_point: Vector3, _radius: float, _burn: bool = false) -> int:
		return 0
	func spray(_point: Vector3, _back: Vector3, _radius: float, _first: bool) -> void:
		sprays += 1

var failures: Array[String] = []
var game: TestMain
var digging: TestDigging
var world: TestWorld

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func mouse(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func test_progressive_bite() -> void:
	mouse(true)
	digging.handle_dig(0.0)
	check(world.strokes.size() == 1 and digging.jobs.size() == 1, "The first click did not begin a staged bite.")
	var first_soil := game.ant.soil
	check(first_soil > 0.0 and first_soil < 10.0, "The first stroke removed too much or no soil.")
	mouse(false)
	var previous_pulse := game.ant.model.dig_pulse
	var previous_z := game.ant.model.body_root.position.z
	var max_pose_step := 0.0
	for i in 36:
		game.ant.model.animate(1.0 / 60.0, 0.0, 0.0, true, false)
		digging.handle_dig(1.0 / 60.0)
		check(game.ant.model.dig_pulse < previous_pulse, "A terrain update restarted the digging motion.")
		previous_pulse = game.ant.model.dig_pulse
		var z := game.ant.model.body_root.position.z
		max_pose_step = maxf(max_pose_step, absf(z - previous_z))
		previous_z = z
	check(world.strokes.size() >= 16 and world.strokes.size() <= 20 and digging.jobs.is_empty(), "Terrain did not widen with bounded smooth updates.")
	check(max_pose_step < 0.006, "The digging body motion jumped between frames.")
	check(digging.sprays <= 4, "Smooth terrain updates multiplied particle bursts.")
	for i in range(1, world.strokes.size()):
		var step := float(world.strokes[i]["radius"]) - float(world.strokes[i - 1]["radius"])
		check(step > 0.0 and step < 0.12, "The hole widened in a large discrete jump.")
	for i in 9:
		game.ant.model.animate(1.0 / 60.0, 0.0, 0.0, true, false)
	check(game.ant.model.dig_pulse < 0.00001 and absf(game.ant.model.body_root.position.z) < 0.00001, "The digging motion did not ease back to rest.")
	check(game.ant.soil > first_soil, "Finishing the bite did not collect its soil.")

func test_cooldown_and_stroke_limit() -> void:
	var count := world.strokes.size()
	world.hit = Vector3(8, 8, 8)
	mouse(true)
	digging.handle_dig(0.01)
	check(world.strokes.size() == count, "A fresh click bypassed the tunnel cooldown.")
	mouse(false)
	digging.handle_dig(0.01)
	mouse(true)
	digging.handle_dig(0.14)
	check(world.strokes.size() == count + 1, "A new bite did not become available after the cooldown.")
	if world.strokes.size() < count + 1:
		return
	check((world.strokes.back()["to"] as Vector3).is_equal_approx(world.hit), "A new click could not choose a new target.")
	world.hit = Vector3(12, 8, 8)
	digging.handle_dig(0.75)
	var first: Dictionary = world.strokes[world.strokes.size() - 1]
	check((first["to"] as Vector3).distance_to(first["from"]) <= Digging.TUNNEL_STEP + 0.0001, "A fast held stroke carved an unbounded tunnel segment.")
	check(is_equal_approx((first["to"] as Vector3).x, 9.0), "A held stroke did not advance toward its target.")
	check(digging.jobs.size() == 1, "Tunnel bites overlapped despite the cooldown.")
	mouse(false)
	digging.handle_dig(1.0)

func test_shapes_and_protection() -> void:
	digging.protected_ground = true
	var count := world.strokes.size()
	mouse(true)
	digging.handle_dig(0.0)
	check(world.strokes.size() == count and digging.jobs.is_empty(), "A tunnel bite bypassed protected ground.")
	mouse(false)
	digging.handle_dig(0.01)
	digging.protected_ground = false
	for shape in range(1, TunnelShapes.NAMES.size()):
		digging.shape = shape
		world.hit = Vector3(5, 8, 8)
		world.chunks[Vector3i.ZERO].density.fill(1.0)
		world.shaped_strokes.clear()
		mouse(true)
		digging.handle_dig(1.0)
		digging.handle_dig(0.6)
		check(world.shaped_strokes.size() == 2 and digging.jobs.is_empty(), "A slow frame replayed intermediate terrain updates instead of coalescing them.")
		if world.shaped_strokes.size() == 2:
			check(world.shaped_strokes[0]["radius"] < world.shaped_strokes[1]["radius"] and world.shaped_strokes[1]["shape"] == TunnelShapes.NAMES[shape], "Shaped tunnel updates did not widen the selected shape.")
		mouse(false)
		digging.handle_dig(0.01)

func test_size_scaled_bites() -> void:
	var durations: Array[float] = []
	for sample in [[Main.BRUSH_MIN, 0], [Main.DIG_RADIUS, 0], [Main.BRUSH_MAX, 0], [Main.BRUSH_MAX, 1]]:
		var radius: float = sample[0]
		digging.shape = sample[1]
		digging.brush = radius
		digging.tunnel_cooldown = 0.0
		world.hit = Vector3(8, 8, 8)
		world.chunks.clear()
		var chunk := Chunk.new()
		chunk.density.fill(1.0)
		chunk.material.fill(Blocks.DIRT)
		world.chunks[Vector3i.ZERO] = chunk
		var reference := World.new()
		var reference_chunk := Chunk.new()
		reference_chunk.density = chunk.density.duplicate()
		reference_chunk.material = chunk.material.duplicate()
		reference.chunks[Vector3i.ZERO] = reference_chunk
		if digging.shape == 0:
			reference.dig_capsule(world.hit, world.hit, radius)
		else:
			reference.dig_shape(world.hit, Vector3.FORWARD, Vector3.UP, radius, TunnelShapes.NAMES[digging.shape])
		var expected_soil := minf(game.ant.soil_cap(), reference.last_removed * Main.SOIL_PER_VOLUME)
		game.ant.soil = 0.0
		mouse(true)
		digging.handle_dig(0.0)
		game.ui.update_excavation_progress(0.0)
		check(game.ui.excavation_panel.visible and is_zero_approx(game.ui.excavation_bar.value)
			and game.ui.excavation_label.text == "Carving tunnel...", "Tunnel carving must start with its own progress alert at zero.")
		var duration: float = digging.jobs[0]["duration"]
		durations.append(duration)
		mouse(false)
		digging.brush = Main.BRUSH_MIN
		var frames := ceili(duration * 60.0)
		var delta := duration / frames
		var previous_progress := 0.0
		var previous_z := game.ant.model.body_root.position.z
		for frame in frames:
			game.ant.model.animate(delta, 0.0, 0.0, true, false)
			digging.handle_dig(delta)
			game.ui.update_excavation_progress(0.0)
			check(game.ui.excavation_bar.value >= previous_progress, "Tunnel progress moved backwards during excavation.")
			previous_progress = game.ui.excavation_bar.value
			var z := game.ant.model.body_root.position.z
			check(absf(z - previous_z) < 0.008, "A larger tunnel made the digging animation jump.")
			previous_z = z
			if frame == frames / 2 - 1:
				check(digging.jobs.size() == 1 and absf(previous_progress - 0.5) < 0.04, "A size-scaled tunnel did not remain active at half progress.")
				var work_count := world.strokes.size() + world.shaped_strokes.size()
				mouse(true)
				digging.handle_dig(0.0)
				check(digging.jobs.size() == 1 and world.strokes.size() + world.shaped_strokes.size() == work_count,
					"Shrinking the brush and clicking again bypassed the active tunnel's duration.")
				mouse(false)
				var arguments := OS.get_cmdline_user_args()
				if arguments.size() > 0 and radius == Main.BRUSH_MAX and digging.shape == 0:
					await process_frame
					await process_frame
					await RenderingServer.frame_post_draw
					check(root.get_texture().get_image().save_png(arguments[0]) == OK, "Could not save the requested tunnel HUD preview.")
		check(digging.jobs.is_empty() and is_equal_approx(game.ui.excavation_bar.value, 1.0)
			and game.ui.excavation_label.text == "Tunnel carved!", "Tunnel progress must reach 100 percent only when the final shape is carved.")
		check(is_equal_approx(game.ant.soil, expected_soil), "Size-based pacing changed the final soil reward.")
		for cp in reference.chunks:
			var actual_chunk := world.get_chunk(cp)
			var expected_chunk := reference.get_chunk(cp)
			var max_difference := INF if actual_chunk == null else 0.0
			if actual_chunk != null:
				for index in expected_chunk.density.size():
					max_difference = maxf(max_difference, absf(actual_chunk.density[index] - expected_chunk.density[index]))
			check(max_difference < 0.00001, "Size-based pacing changed the final tunnel shape.")
		game.ui.update_excavation_progress(0.3)
		check(not game.ui.excavation_panel.visible and not game.ui.chamber_sound.playing, "Tunnel completion must dismiss without playing the chamber sound.")
		digging.handle_dig(game.ant.model.dig_duration)
		game.ant.model.animate(game.ant.model.dig_duration, 0.0, 0.0, true, false)
	check(durations[0] < durations[1] and durations[2] >= durations[1] * 3.0, "Increasing the tool size must measurably slow down carving.")
	check(is_equal_approx(durations[2], durations[3]), "The size-based duration must also apply to shaped tunnels.")
	mouse(true)
	digging.handle_dig(0.0)
	mouse(false)
	digging.handle_dig(2.0)
	game.ui.update_excavation_progress(0.0)
	check(not game.ui.excavation_panel.visible, "Digging an already empty tunnel must not report successful carving.")

func run() -> void:
	game = TestMain.new()
	root.add_child(game)
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	world = TestWorld.new()
	var chunk := Chunk.new()
	chunk.density.fill(1.0)
	chunk.material.fill(Blocks.DIRT)
	world.chunks[Vector3i.ZERO] = chunk
	game.world = world
	game.stream = TestStream.new()
	game.content.free()
	game.content = TestContent.new()
	game.water.free()
	game.water = TestWater.new()
	game.crafting = Crafting.new()
	var progress_root := Control.new()
	game.add_child(progress_root)
	progress_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.ui.hud = Label.new()
	progress_root.add_child(game.ui.hud)
	game.ui.setup_excavation_progress(progress_root)
	digging = TestDigging.new()
	digging.setup(game)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	test_progressive_bite()
	test_cooldown_and_stroke_limit()
	test_shapes_and_protection()
	await test_size_scaled_bites()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.crafting.icons.free()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	game.free()
	if failures.is_empty():
		print("[tunnel-digging-test] PASS")
	else:
		for failure in failures:
			push_error("[tunnel-digging-test] " + failure)
	quit(0 if failures.is_empty() else 1)
