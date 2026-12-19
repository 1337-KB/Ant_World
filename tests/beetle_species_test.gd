extends SceneTree

const Fixture := preload("res://tests/beetle_model_test.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var shapes := {}
	var ok := true
	for i in 8:
		var model: BeetleModel
		var holder: Node3D
		if i < 6:
			var beetle := Fixture.TestBeetle.new()
			scene.add_child(beetle)
			CreatureKinds.dress(beetle, "beetle", i)
			model = beetle.model
			holder = beetle
			shapes[model.shell.scale] = true
			beetle.state = Beetle.State.WINDUP
			for frame in 16:
				beetle.animate(1.0 / 60.0)
			ok = ok and model.gape > 0.9 and model.shell.scale.is_equal_approx(model.shell_shape)
			beetle.state = Beetle.State.CHARGE
			for frame in 6:
				beetle.animate(1.0 / 60.0)
			ok = ok and model.gape < 0.01
			# Reset the windup pose for the gallery.
			beetle.body_root.rotation = Vector3.ZERO
			beetle.body_root.position = Vector3.ZERO
			model.head.rotation = Vector3.ZERO
		else:
			holder = Node3D.new()
			scene.add_child(holder)
			model = BeetleModel.new()
			model.scarab = i == 6
			model.keeper = i == 7
			holder.add_child(model)
		holder.position = Vector3((1.5 - (i % 4)) * 4.9, 0, 2.7 if i < 4 else -2.7)
		holder.rotation.y = 0.48
		model.time = 0.0
		model.threatening = i == 5 or i == 7
		for frame in 20:
			model.animate(1.0 / 60.0, 0.0)
		ok = ok and model.jaws.size() == 2 and model.jaws[0].rotation.y < 0.0 and model.jaws[1].rotation.y > 0.0
	ok = ok and shapes.size() == 6
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		await preview(scene, args[0])
	scene.free()
	Registry.clear_all()
	print("[beetle-species] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func preview(scene: Node3D, path: String) -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60,60)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("827765")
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
	camera.size = 11.3
	camera.position = Vector3(0, 18, -12)
	camera.look_at(Vector3(0, 0.5, -0.25))
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.83, 0.87, 1.0)
	env.ambient_light_energy = 0.8
	camera.environment = env
	root.msaa_3d = Viewport.MSAA_4X
	for frame in 6:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
