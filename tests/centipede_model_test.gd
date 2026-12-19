extends SceneTree

const DeathAnim := preload("res://creatures/death_anim.gd")

class TestCentipede extends Centipede:
	func _ready() -> void:
		build_model()
	func _physics_process(_delta: float) -> void:
		pass
	func _process(_delta: float) -> void:
		pass

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func check_joints(kit: CentipedeModel) -> void:
	for leg: Dictionary in kit.legs:
		var femur: Node3D = leg["femur"]
		var tibia: Node3D = leg["tibia"]
		var tarsus: Node3D = leg["tarsus"]
		var dirs: Array = leg["rest_dirs"]
		var knee: Vector3 = femur.transform * (dirs[0] * float(leg["l1"]))
		var ankle: Vector3 = tibia.transform * (dirs[1] * float(leg["l2"]))
		var toe: Vector3 = tarsus.transform * (dirs[2] * float(leg["l3"]))
		check(knee.is_finite() and ankle.is_finite() and toe.is_finite(), "A centipede leg produced a non-finite pose.")
		check(knee.distance_to(tibia.position) < 0.001 and ankle.distance_to(tarsus.position) < 0.001,
			"Sculpted leg joints separate while stepping or folding.")
		check(toe.distance_to(leg["foot"]) < 0.001, "A sculpted foot does not reach its IK target.")

func fang_gap(kit: CentipedeModel) -> float:
	var tips: Array[Vector3] = []
	for jaw: MeshInstance3D in kit.forcipules:
		var vertices: PackedVector3Array = jaw.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var tip := vertices[0]
		for p in vertices:
			if p.z < tip.z:
				tip = p
		tips.append(jaw.global_transform * tip)
	return tips[0].x - tips[1].x

func check_spine(animal: Centipede) -> void:
	var end := Centipede.NECK
	var half := Vector3.BACK * Centipede.SEG_SPACING * 0.5
	for section in animal.segs:
		var node: Node3D = section["node"]
		check((node.transform * -half).distance_to(end) < 0.0001, "A body joint opened up.")
		check(is_equal_approx(node.basis.determinant(), 1.0), "A section stretched or flipped.")
		end = node.transform * half

func run() -> void:
	Registry.clear_all()
	var scene := Node3D.new()
	root.add_child(scene)
	var animal := TestCentipede.new()
	scene.add_child(animal)
	var second := TestCentipede.new()
	scene.add_child(second)
	second.position.x = 15
	var elder := TestCentipede.new()
	elder.is_boss = true
	scene.add_child(elder)
	elder.resize(2.4)
	await physics_frame
	var kit := animal.kit
	check(kit.legs.size() == 36 and kit.forcipules.size() == 2 and kit.antennae.size() == 2 and kit.ultimate.size() == 2,
		"The baked centipede is missing articulated anatomy.")
	var first_section: Node3D = animal.segs[0]["node"].get_child(0)
	var last_section: Node3D = animal.segs[-1]["node"].get_child(0)
	check((first_section as MeshInstance3D).mesh == (last_section as MeshInstance3D).mesh,
		"The moving body sections no longer share baked meshes.")
	check(kit.legs[0]["femur"].mesh == second.kit.legs[0]["femur"].mesh
		and kit.legs[0]["femur"].mesh == elder.kit.legs[0]["femur"].mesh,
		"Normal centipedes and the Elder must share baked leg geometry.")
	check(kit.legs[0]["femur"] != second.kit.legs[0]["femur"]
		and kit.legs[0]["femur"] != kit.legs[4]["femur"], "Centipedes or body sections share mutable leg pivots.")
	check(kit.legs[0]["femur"].get_surface_override_material(0) == second.kit.legs[0]["femur"].get_surface_override_material(0),
		"Identical centipedes no longer share their cuticle materials.")

	for speed in [0.0, 3.0, 8.5, 0.0]:
		for frame in 80:
			kit.animate(1.0 / 60.0, speed)
			check_joints(kit)
		if speed > 0.0:
			var low := INF
			var high := -INF
			for leg: Dictionary in kit.legs:
				low = minf(low, leg["foot"].y)
				high = maxf(high, leg["foot"].y)
			check(high - low > 0.025 and low >= -CentipedeModel.NODE_Y - 0.001,
				"The travelling gait no longer lifts different legs without pushing feet below ground.")
	for leg: Dictionary in kit.legs:
		check(leg["foot"].distance_to(leg["rest"]) < 0.001, "Stopped centipede feet do not settle at rest.")
	var rest_gap := fang_gap(kit)
	animal.state = Centipede.State.BITE_WINDUP
	animal.bite_windup = 0.02
	for frame in 30:
		animal.animate(1.0 / 60.0)
	check(fang_gap(kit) > rest_gap + 0.2, "Venom claws do not spread apart during the bite windup.")
	animal.state = Centipede.State.HIT_AND_RUN
	for frame in 30:
		animal.animate(1.0 / 60.0)
	check(absf(fang_gap(kit) - rest_gap) < 0.005, "Venom claws do not close after a bite.")

	for creature in [animal, elder]:
		creature.trail = [Vector3(0, 0, 0.5), Vector3(0.3, 0, 1.5), Vector3(1, 0, 3),
			Vector3(2, 0, 5), Vector3(3, 0, 9), Vector3(4, 0, 22)]
		for state in [Centipede.State.CHASE, Centipede.State.COIL, Centipede.State.SWEEP, Centipede.State.BURROW,
				Centipede.State.TUNNEL, Centipede.State.RUMBLE, Centipede.State.STUN, Centipede.State.CHASE]:
			creature.state = state
			creature.dive = 1.0 if state in [Centipede.State.TUNNEL, Centipede.State.RUMBLE] else 0.0
			for frame in 40:
				creature.animate(1.0 / 60.0)
				check_spine(creature)
			check_joints(creature.kit)
			check(creature.body_root.visible == (creature.dive < 0.95), "Remodelling broke burrow hiding or resurfacing.")
			for segment: Dictionary in creature.segs:
				check(segment["node"].transform.is_finite(), "A trail, coil or burrow pose is invalid.")
		check(creature.segs[-1]["node"].position.x > 0.5, "The sculpted body no longer follows the curved trail.")
		var args := OS.get_cmdline_user_args()
		if creature == animal and not args.is_empty() and DisplayServer.get_name() != "headless":
			elder.hide()
			await preview(scene, args[0])
			elder.show()
		var before: Vector3 = creature.kit.legs[0]["foot"]
		DeathAnim.pose_legs(creature, 1.0, 0.0, 2.0, 0.0)
		check(creature.kit.legs[0]["foot"].distance_to(before) > 0.1, "The new rig does not fold its legs on death.")
		check_joints(creature.kit)
	for scale_factor in [1.0, 2.4]:
		var runner := TestCentipede.new()
		runner.is_boss = scale_factor > 1.0
		scene.add_child(runner)
		runner.resize(scale_factor)
		runner.state = Centipede.State.CHASE
		runner.moving = true
		var peak := 0.0
		var previous := Vector3.ZERO
		for frame in 360:
			var yaw := sin(frame / 38.0) * 1.15
			runner.rotation.y = yaw
			runner.forward = -runner.basis.z
			runner.position += runner.forward * (0.078 * scale_factor)
			runner.update_trail()
			runner.animate(1.0 / 60.0)
			check_spine(runner)
			var tail: Vector3 = runner.segs[-1]["node"].global_position
			if frame > 0:
				peak = maxf(peak, previous.distance_to(tail) / scale_factor)
			previous = tail
		print("[centipede] scale=", scale_factor, " peak tail step=", peak)
		check(peak < 0.2, "Tail jumped during a moving turn.")
		runner.free()
	scene.free()
	Registry.clear_all()
	if failures.is_empty():
		print("[centipede-model-test] PASS")
	else:
		for failure in failures:
			printerr("[centipede-model-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)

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
	camera.size = 6.8
	camera.position = Vector3(10, 14, -6)
	camera.look_at(Vector3(1.2, 0.4, 2.7))
	root.msaa_3d = Viewport.MSAA_4X
	for frame in 4:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
