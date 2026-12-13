extends SceneTree

var scene: Node3D

func _initialize() -> void:
	run.call_deferred()

func panel(left: float, id: int, color: Color, material: ShaderMaterial) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(left, 0, 4), Vector3(left + 8, 0, 4),
		Vector3(left + 8, 0, -4), Vector3(left, 0, -4),
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	color.a = float(id) / 32.0
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([color, color, color, color])
	var family := Vector2(1, 0) if id == Blocks.GRASS else Vector2.ZERO
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([family, family, family, family])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	scene.add_child(instance)

func capture() -> Image:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func run() -> void:
	root.size = Vector2i(1200, 720)
	scene = Node3D.new()
	root.add_child(scene)
	var material := ShaderMaterial.new()
	TerrainLook.setup(material)
	for name in ["grain", "cells"]:
		var texture: NoiseTexture2D = material.get_shader_parameter(name)
		if texture.get_image() == null:
			await texture.changed
	panel(-8, Blocks.GRASS, Color(0.22, 0.68, 0.12), material)
	panel(0, Blocks.DIRT, Color(0.40, 0.27, 0.15), material)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 18
	camera.position = Vector3(0, 18, 0.01)
	camera.look_at(Vector3.ZERO, Vector3.FORWARD)
	camera.make_current()
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.04, 0.04, 0.04)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.74, 0.79, 0.84)
	environment.environment.ambient_light_energy = 0.42
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	scene.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, 0, 0)
	light.light_color = Color(1.0, 0.95, 0.85)
	light.light_energy = 1.5
	scene.add_child(light)
	var image := await capture()
	var total := 0.0
	var min_l := 1.0
	var max_l := 0.0
	for y in range(225, 495, 3):
		for x in range(300, 570, 3):
			var luminance := image.get_pixel(x, y).get_luminance()
			total += luminance
			min_l = minf(min_l, luminance)
			max_l = maxf(max_l, luminance)
	var mean := total / 8100.0
	print("[forest-floor-test] mean=", mean, " range=", min_l, "..", max_l)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and image.save_png(args[0]) != OK:
		printerr("[forest-floor-test] FAIL: screenshot could not be saved")
		quit(1)
		return
	var failed := mean < 0.70 or mean > 0.82 or max_l - min_l < 0.1
	if args.size() >= 2:
		var before := Image.load_from_file(args[1])
		if before == null or before.get_size() != image.get_size():
			printerr("[forest-floor-test] FAIL: invalid reference image")
			failed = true
		else:
			var difference := 0.0
			for y in range(225, 495, 3):
				for x in range(300, 890, 3):
					var a := before.get_pixel(x, y)
					var b := image.get_pixel(x, y)
					difference = maxf(difference, maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))))
			print("[forest-floor-test] reference maximum difference=", difference)
			if difference > 0.005:
				failed = true
	scene.free()
	print("[forest-floor-test] ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
