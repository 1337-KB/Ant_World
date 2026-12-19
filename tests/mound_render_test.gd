extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene := Node3D.new()
	scene.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(scene)
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	var nursery := MoundLife.eggs(scene, Vector3(-1.5, 0, 0), Vector3.ONE, rng)
	MoundLife.combs(scene, Vector3(1.5, 0, 0), Vector3.ONE, rng)
	var ok := nursery.get_child_count() == 2
	var eggs: MultiMesh = nursery.get_child(0).multimesh
	var larvae: MultiMesh = nursery.get_child(1).multimesh
	ok = ok and eggs.instance_count >= 28 and larvae.instance_count >= 20
	var garden := scene.get_child(1)
	ok = ok and garden.get_child_count() == 1 and garden.get_child(0).multimesh.instance_count >= 15
	for caste in [TermiteModel.WORKER, TermiteModel.QUEEN, TermiteModel.SOLDIER]:
		var model := TermiteModel.new()
		model.caste = caste
		model.position.y = -TermiteModel.GROUND
		model.rotation.y = -0.9
		scene.add_child(model)
		for step in 5:
			await physics_frame
			model.animate(0.05, 0.4)
			await process_frame
			for antenna in model.antennae:
				var beads: MultiMesh = antenna.segs
				ok = ok and beads.instance_count == model.P.beads
				var tip := Vector3.ZERO
				for i in beads.instance_count:
					var pose := beads.get_instance_transform(i)
					ok = ok and pose.is_finite() and pose.origin.distance_to(tip) < 0.0001
					tip = pose * Vector3.FORWARD
				ok = ok and absf(tip.length() - float(model.P.antenna)) < 0.05
		if caste != TermiteModel.SOLDIER:
			model.free()
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.position = Vector3(0, 2.5, 4)
	camera.look_at(Vector3(0, 0.25, 0))
	camera.fov = 39
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 20, 0)
	light.light_energy = 2.0
	scene.add_child(light)
	for path in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		ok = root.get_texture().get_image().save_png(path) == OK and ok
	scene.free()
	print("[mound-render-test] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
