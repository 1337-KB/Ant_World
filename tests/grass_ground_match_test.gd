extends SceneTree

const Fixture := preload("res://tests/meadow_composition_test.gd")

func _initialize() -> void:
	run.call_deferred()

func capture() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func ground(material: ShaderMaterial) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-16, 0, 16), Vector3(16, 0, 16),
		Vector3(16, 0, -16), Vector3(-16, 0, -16),
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var color := Color(0.22, 0.68, 0.12, float(Blocks.GRASS) / 32.0)
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([color, color, color, color])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.RIGHT, Vector2.RIGHT, Vector2.RIGHT, Vector2.RIGHT])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	return instance

func measure(grass: Image, floor_image: Image) -> Vector3:
	var grass_light := 0.0
	var floor_light := 0.0
	var count := 0
	for y in range(430, 690, 3):
		for x in range(170, 1110, 3):
			var a := grass.get_pixel(x, y)
			var b := floor_image.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.09:
				grass_light += a.get_luminance()
				floor_light += b.get_luminance()
				count += 1
	return Vector3(grass_light / maxf(floor_light, 0.0001), float(count), grass_light / maxf(float(count), 1.0))

func run() -> void:
	root.size = Vector2i(1280, 720)
	var game := Fixture.TestMain.new()
	var detached: Array[Node] = []
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null and not detached.has(value):
				detached.append(value)
	game.terrain = Fixture.FlatMeadow.new()
	var content := Fixture.MeadowContent.new()
	game.content = content
	content.setup(game)
	root.add_child(game)
	game.add_child(content)
	RenderingServer.global_shader_parameter_add("ant_pos", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0, -1000, 0))
	RenderingServer.global_shader_parameter_add("ant_fwd", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.FORWARD)
	game.hill_grass.setup(game)
	var profile := OS.get_cmdline_user_args().has("--profile")
	if profile:
		game.hill_grass.density_k = 0.5
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for x in range(-1, 2):
		for z in range(-1, 2):
			game.hill_grass.build_tile(Vector3i(x, z, 0))
	var material := ShaderMaterial.new()
	TerrainLook.setup(material)
	for name in ["grain", "cells"]:
		var texture: NoiseTexture2D = material.get_shader_parameter(name)
		if texture.get_image() == null:
			await texture.changed
	game.add_child(ground(material))
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.position = Vector3(0, 3.2, 7)
	camera.look_at(Vector3(0, 0.4, 0))
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	light.light_color = Color(1.0, 0.95, 0.85)
	game.add_child(light)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.74, 0.79, 0.84)
	world.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	game.add_child(world)
	var args := OS.get_cmdline_user_args()
	var failed := false
	for phase in ["sun", "shade"]:
		light.light_energy = 1.5 if phase == "sun" else 0.15
		world.environment.ambient_light_energy = 0.42 if phase == "sun" else 0.18
		var with_grass := await capture()
		game.hill_grass.root.visible = false
		var bare := await capture()
		game.hill_grass.root.visible = true
		var result := measure(with_grass, bare)
		print("[grass-ground-test] ", phase, " grass/ground=", result.x, "; pixels=", int(result.y), "; grass mean=", result.z)
		if result.y < 3000:
			printerr("[grass-ground-test] FAIL: insufficient visible grass in ", phase)
			failed = true
		var max_ratio := 1.23 if phase == "sun" else 1.42
		var min_light := 0.58 if phase == "sun" else 0.25
		if result.x < 0.8 or result.x > max_ratio or result.z < min_light:
			printerr("[grass-ground-test] FAIL: grass and moss do not remain balanced in ", phase)
			failed = true
		for argument in args:
			if argument.begins_with("--directory="):
				var path := argument.trim_prefix("--directory=").path_join("grass-ground-" + phase + ".png")
				if with_grass.save_png(path) != OK:
					printerr("[grass-ground-test] FAIL: could not save ", path)
					failed = true
	# Grass shadows must actually render: the shadow pass once collapsed every blade, so this compares real pixels.
	light.light_energy = 1.5
	world.environment.ambient_light_energy = 0.42
	light.shadow_enabled = true
	var means: Array[float] = []
	for on in [false, true]:
		game.hill_grass.set_shadows(on)
		var shot := await capture()
		if profile:
			var times: Array[float] = []
			for i in 72:
				await process_frame
				if i >= 12:
					times.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			times.sort()
			print("[grass-profile] shadows=", on, " GPU median ms=", times[30], " primitives=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var total := 0.0
		for y in range(430, 690, 3):
			for x in range(170, 1110, 3):
				total += shot.get_pixel(x, y).get_luminance()
		means.append(total / (87.0 * 314.0))
	print("[grass-ground-test] shadows off=", means[0], "; on=", means[1])
	if means[1] > means[0] * 0.97:
		printerr("[grass-ground-test] FAIL: grass shadows are not visible")
		failed = true
	if profile:
		camera.position = Vector3(0, 0.95, 6)
		camera.look_at(Vector3(0, 0.35, 1))
		var close := await capture()
		for arg in args:
			if arg.begins_with("--directory="):
				close.save_png(arg.trim_prefix("--directory=").path_join("ant-view.png"))
	for node in detached:
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()
	game.free()
	RenderingServer.global_shader_parameter_remove("ant_pos")
	RenderingServer.global_shader_parameter_remove("ant_fwd")
	print("[grass-ground-test] ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
