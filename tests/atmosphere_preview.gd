extends "res://tests/night_lighting_test.gd"

# Fixed forest path for comparing light at different times without opening a save.
# Pass a filename prefix after -- to capture the same path at each time.
func place(mesh: Mesh, mat: Material, pos: Vector3, size: float, angle: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.scale = Vector3.ONE * size
	node.rotation.y = angle
	game.add_child(node)

func forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 912
	var tree := Trees.make_variant("oak", rng, Color.WHITE)
	for i in 38:
		var z := 1.0 - i * 2.9
		var x := rng.randf_range(10.0, 20.0) * (-1 if i % 2 else 1) + 3.0 * sin(i * 0.46)
		var pos := Vector3(x, 0, z)
		var size := rng.randf_range(0.25, 0.46)
		var turn := rng.randf() * TAU
		place(tree.wood, OakTree.bark_material(), pos, size, turn)
		place(tree.lite, tree.leaf_mat, pos, size, turn)
	for id in [0, 3, 12, 18, 19, 23, 25]:
		var mat := Flora.make_material(id, 85, 110)
		for i in (65 if id == 19 or id == 23 else 13):
			var z := rng.randf_range(-22, 1.2)
			var x := rng.randf_range(1.15, 7.0) * (-1 if i % 2 else 1)
			place(Flora.get_mesh(id), mat, Vector3(x,0,z), rng.randf_range(0.55,1.05), rng.randf() * TAU)
	game.hill_grass.setup(game)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = game.hill_grass.tuft_meshes[0]
	mm.instance_count = 2100
	for i in mm.instance_count:
		var z := rng.randf_range(-18, 2)
		var x := rng.randf_range(0.8, 8.0) * (-1 if i % 2 else 1) + 0.36 * sin(z)
		var basis := Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE * rng.randf_range(0.38, 1.0))
		mm.set_instance_transform(i, Transform3D(basis,Vector3(x,0,z)))
		mm.set_instance_color(i,Color(1,1,1,3+rng.randf()*0.99))
	var grass := MultiMeshInstance3D.new()
	grass.multimesh = mm
	grass.material_override = game.hill_grass.mats[0]
	game.add_child(grass)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		quit()
		return
	game = TestMain.new()
	for property in game.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property.name)
			if value is Node and value.get_parent() == null and not detached.has(value):
				detached.append(value)
	root.add_child(game)
	game.terrain = TestTerrain.new()
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ant.build_model()
	game.ant.camera = Camera3D.new()
	game.ant.add_child(game.ant.camera)
	game.ant.camera.position = Vector3(0.38, 1.19, 2.65)
	game.ant.camera.look_at(Vector3(0,0.43,-2.0))
	game.ant.camera.fov = 57
	game.ant.camera.far = 5000
	var sun := DirectionalLight3D.new()
	sun.name = "DirectionalLight3D"
	game.add_child(sun)
	var a := game.atmos
	a.setup(game)
	a.setup_environment()
	a.setup_headlamp()
	game.sky_life = SkyLife.new()
	game.add_child(game.sky_life)
	var gfx := game.gfx
	gfx.setup(game)
	gfx.quality = 1
	gfx.start()
	TerrainLook.setup(game.material)
	var floor_mesh := terrain_quad(Blocks.GRASS, Color(0.22,0.68,0.12), Vector4(1,0,0,0))
	place(floor_mesh, game.material, Vector3.ZERO, 1.0, 0.0)
	forest()
	for texture in ["grain","cells"]:
		var noise: NoiseTexture2D = game.material.get_shader_parameter(texture)
		if noise.get_image() == null:
			await noise.changed
	for period in ["morning", "day", "evening", "night", "overcast"]:
		a.day_time = {"morning":0.035,"day":0.19,"evening":0.465,"night":0.75,"overcast":0.19}[period]
		a.wet = 1.0 if period == "overcast" else 0.0
		a.mist_now = 0.32 if period == "morning" else (0.1 if period == "evening" else 0.0)
		a.update_daynight(0.0)
		gfx.update(0.0)
		for frame in 6:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.save_jpg(args[0] + period + ".jpg",0.95)
		print("[atmosphere] ", period, " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	for node in detached:
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()
	game.free()
	quit()

func terrain_quad(id: int, color: Color, fam: Vector4) -> ArrayMesh:
	var s := 100.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-s, 0, s), Vector3(s, 0, s), Vector3(s, 0, -s), Vector3(-s, 0, -s)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	color.a = float(id) / 32.0
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([color, color, color, color])
	var uv := Vector2(fam.x, fam.y)
	var uv2 := Vector2(fam.z, fam.w)
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([uv, uv, uv, uv])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([uv2, uv2, uv2, uv2])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
