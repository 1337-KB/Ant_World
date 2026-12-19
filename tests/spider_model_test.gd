extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var regular := SpiderModel.new()
	scene.add_child(regular)
	var mother := SpiderModel.new()
	mother.broodmother = true
	scene.add_child(mother)
	var other := SpiderModel.new()
	scene.add_child(other)
	var ok: bool = regular.abdomen.get_child(0).mesh == other.abdomen.get_child(0).mesh
	ok = ok and mother.abdomen.get_child(0).mesh != regular.abdomen.get_child(0).mesh
	other.free()
	regular.position.x = 2.92
	mother.position.x = -2.92
	for spider in [regular, mother]:
		spider.rotation.y = 0.38
		spider.time = 0.0
		ok = ok and spider.legs.size() == 8 and spider.jaws.size() == 2
		for stage in 4:
			spider.threat = stage == 0
			spider.drop = 0.25 if stage == 0 else 0.0
			spider.air = 1.0 if stage == 1 else 0.0
			spider.spread = 0.1 if stage == 2 else 0.0
			for frame in 20:
				spider.animate(1.0 / 60, 2.0 if stage == 1 else 0.0)
			ok = ok and is_equal_approx(spider.gape, 1.0 if stage == 0 else 0.0)
			for leg in spider.legs:
				ok = ok and leg.upper.transform.is_finite() and leg.lower.transform.is_finite()
	mother.threat = true
	for frame in 15:
		mother.animate(1.0 / 60, 0.0)
	ok = ok and mother.eye_mat.emission_energy_multiplier > 4.0
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		await preview(scene, args[0])
	scene.free()
	print("[spider-model] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func preview(scene: Node3D, path: String) -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60,60)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("66594c")
	ground.material_override = mat
	scene.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 42
	sun.light_energy = 1.55
	scene.add_child(sun)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.55
	camera.position = Vector3(0, 13, -16)
	camera.look_at(Vector3(0, 0.82, 0))
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.83, 0.87, 1.0)
	env.ambient_light_energy = 0.8
	camera.environment = env
	root.msaa_3d = Viewport.MSAA_4X
	for frame in 6:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
