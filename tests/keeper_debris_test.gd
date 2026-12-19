extends "res://tests/keeper_burrow_test.gd"

# Render a fixed instant in the actual eruption on a neutral test floor.
func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var ant := TestAnt.new()
	scene.add_child(ant)
	var keeper := make(scene, ant)
	keeper.face(Vector3.FORWARD)
	keeper.start_burrow()
	var chip_mesh := Effects.stone_fragment(true)
	var chunk_mesh := Effects.stone_fragment(false)
	check(chip_mesh != chunk_mesh, "Chips and rocks should have distinct silhouettes.")
	check(has_burst(scene, chip_mesh), "Missing dig spray.")
	for child in scene.get_children():
		if child is CPUParticles3D:
			child.free()
	keeper.state = Beetle.State.ERUPT_WIND
	keeper.burrow_aim = Vector3.ZERO
	keeper.timer = 0.0
	keeper.burrow_think(0.03, Vector3.ZERO, 0.0)
	check(has_burst(scene, chip_mesh) and has_burst(scene, chunk_mesh), "Missing eruption debris.")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		for child in scene.get_children():
			if child is CPUParticles3D:
				child.preprocess = 0.42
				child.restart()
		keeper.body_root.position.y = -0.9
		await preview(scene, args[0])
	scene.free()
	Registry.clear_all()
	print("[keeper-debris] ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)

func has_burst(scene: Node3D, mesh: Mesh) -> bool:
	for child in scene.get_children():
		if child is CPUParticles3D and child.mesh == mesh and child.one_shot:
			return true
	return false

func preview(scene: Node3D, path: String) -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100, 100)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("887662")
	ground.material_override = mat
	scene.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40
	sun.light_energy = 1.7
	scene.add_child(sun)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.position = Vector3(7, 6, -14)
	camera.look_at(Vector3(0, 1.85, 0))
	camera.fov = 38
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
