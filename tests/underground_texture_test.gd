extends SceneTree

var scene: Node3D

func _initialize() -> void:
	run.call_deferred()

func panel(points: PackedVector3Array, normal: Vector3, id: int, color: Color, material: ShaderMaterial) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([normal, normal, normal, normal])
	color.a = float(id) / 32.0
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([color, color, color, color])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var family := Vector2(1, 0) if id == Blocks.STONE else Vector2.ZERO
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([family, family, family, family])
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
	root.size = Vector2i(1000, 700)
	scene = Node3D.new()
	root.add_child(scene)
	var material := ShaderMaterial.new()
	TerrainLook.setup(material)
	material.set_shader_parameter("underground_soil", 1.0)
	for name in ["grain", "cells"]:
		var texture: NoiseTexture2D = material.get_shader_parameter(name)
		if texture.get_image() == null:
			await texture.changed
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.position = Vector3(0, 2.4, 7)
	camera.look_at(Vector3(0, 1.8, -3))
	camera.make_current()
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.015, 0.012, 0.01)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.55, 0.48, 0.4)
	environment.environment.ambient_light_energy = 0.35
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	scene.add_child(environment)
	var light := OmniLight3D.new()
	light.position = Vector3(-1, 3.8, 0)
	light.omni_range = 18.0
	light.light_energy = 3.5
	scene.add_child(light)
	var ids := [Blocks.DIRT, Blocks.STONE, Blocks.CLAY]
	var colors := [Color(0.4, 0.27, 0.15), Color(0.48, 0.47, 0.45), Color(0.62, 0.38, 0.25)]
	for i in 3:
		var x := -6.0 + float(i) * 4.0
		panel(PackedVector3Array([Vector3(x, 0, -6), Vector3(x + 4, 0, -6), Vector3(x + 4, 5, -6), Vector3(x, 5, -6)]),
			Vector3.BACK, ids[i], colors[i], material)
		panel(PackedVector3Array([Vector3(x, 0, 5), Vector3(x + 4, 0, 5), Vector3(x + 4, 0, -6), Vector3(x, 0, -6)]),
			Vector3.UP, ids[i], colors[i], material)
	var neutral := await capture()
	material.set_shader_parameter("underground_soil", 0.0)
	var surface := await capture()
	material.set_shader_parameter("underground_soil", 1.0)
	light.light_color = Color(0.65, 1.0, 0.18)
	var green := await capture()
	var lit := 0
	var changed := 0
	for y in range(150, 650, 5):
		for x in range(100, 900, 5):
			var a := neutral.get_pixel(x, y)
			var b := green.get_pixel(x, y)
			if a.r + a.g + a.b > 0.1:
				lit += 1
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.05:
				changed += 1
	var failed := lit < 8000 or changed < 4000
	for i in 3:
		var material_changed := 0
		for y in range(250, 390, 2):
			for x in range(310 + i * 140, 400 + i * 140, 2):
				var a := neutral.get_pixel(x, y)
				var b := surface.get_pixel(x, y)
				if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.03:
					material_changed += 1
		if material_changed < 500:
			printerr("[underground-texture-test] Material did not visibly change: ", ids[i])
			failed = true
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() > 0:
		var directory := arguments[0]
		if neutral.save_png(directory.path_join("underground-neutral.png")) != OK:
			failed = true
		if green.save_png(directory.path_join("underground-glow.png")) != OK:
			failed = true
	scene.free()
	print("[underground-texture-test] %s lit=%d lighting_changed=%d" % ["FAIL" if failed else "PASS", lit, changed])
	quit(1 if failed else 0)
