extends SceneTree

class TestWorm extends TunnelWorm:
	func _ready() -> void:
		build_model()
	func _physics_process(_delta: float) -> void:
		pass
	func _process(_delta: float) -> void:
		pass

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var worm := TestWorm.new()
	scene.add_child(worm)
	var ok := worm.tube.mesh != null and worm.kit.jaws.size() == 6
	worm.trail = [Vector3(0,0,1), Vector3(0.75,0,2), Vector3(2.1,0,3), Vector3(2.5,0,4), Vector3(2.4,0,12)]
	for state in [TunnelWorm.State.EMERGE, TunnelWorm.State.REAR, TunnelWorm.State.TUNNEL, TunnelWorm.State.ATTACK, TunnelWorm.State.CHASE]:
		worm.state = state
		worm.moving = state == TunnelWorm.State.CHASE
		worm.dive = 0.0
		worm.bite_cd = TunnelWorm.BITE_INTERVAL * 0.75
		for i in 15:
			worm.animate(1.0 / 60)
		ok = ok and worm.body_root.visible == (state != TunnelWorm.State.TUNNEL)
		var arrays := worm.tube.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v in verts:
			ok = ok and v.is_finite()
		for ring in TunnelWorm.TUBE_RINGS:
			var start := ring * (TunnelWorm.TUBE_SIDES + 1)
			ok = ok and verts[start].distance_to(verts[start + TunnelWorm.TUBE_SIDES]) < 0.001
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		await preview(scene, args[0])
	scene.free()
	print("[worm-model] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func preview(scene: Node3D, path: String) -> void:
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80,80)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("797467")
	floor_mesh.material_override = mat
	scene.add_child(floor_mesh)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 24
	sun.light_energy = 1.6
	scene.add_child(sun)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 5.5
	camera.position = Vector3(10, 8, -5)
	camera.look_at(Vector3(1.15, 0.5, 2.4))
	root.msaa_3d = Viewport.MSAA_4X
	for frame in 4:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
