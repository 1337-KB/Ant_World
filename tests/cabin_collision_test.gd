extends SceneTree

class TestAnt extends Ant:
	func _ready() -> void:
		var collision := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.4 * BODY_SCALE
		collision.shape = sphere
		collision.position.y = sphere.radius
		add_child(collision)
		camera = Camera3D.new()
		add_child(camera)
	func _physics_process(_delta: float) -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)
	func collect_nearby() -> void:
		pass

var failures: Array[String] = []
var scene: Node3D
var cabin: StaticBody3D
const REFERENCE_OFFSET := Vector3(150, 0, 0)

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func test_surfaces() -> void:
	var th := atan(Cabin.RISE / (Cabin.W * 0.5))
	var yr := Cabin.WALL_H + Cabin.RISE + 0.45
	var slab_len := (Cabin.W * 0.5) / cos(th) + 1.9
	var roof_basis := Basis(Vector3.BACK, -th)
	var roof_center := Vector3(0, yr, 0) + Vector3(cos(th), -sin(th), 0) * (slab_len * 0.5 - 0.4)
	var hinge := Transform3D(Basis(Vector3.UP, -1.3), Vector3(-Cabin.DOOR_HALF + 0.1, 0, Cabin.D * 0.5 + 0.5))
	var door_center := hinge * Vector3(Cabin.DOOR_HALF * 0.5, Cabin.DOOR_H * 0.5, 0)
	var door_normal := hinge.basis.z
	var porch_normal := Basis(Vector3.RIGHT, 0.14).y
	var porch_center := Vector3(0, 7.9, 12.5)
	var probes: Array = [
		["back logs", Vector3(5, 3.5, -15), Vector3(5, 3.5, -7), true],
		["log grooves", Vector3(5, 4, -15), Vector3(5, 4, -7), true],
		["side wall", Vector3(-20, 5, 0), Vector3(-10, 5, 0), true],
		["window trim", Vector3(7.6, 4.2, 15), Vector3(7.6, 4.2, 7), true],
		["floor", Vector3(0, 4, 0), Vector3(0, -2, 0), true],
		["foundation", Vector3(20, -3, 0), Vector3(10, -3, 0), true],
		["door frame", Vector3(-2.6, 3.5, 15), Vector3(-2.6, 3.5, 8), true],
		["open door panel", door_center + door_normal, door_center - door_normal, true],
		["clear doorway", Vector3(0, 1, 14), Vector3(0, 1, 7), false],
		["under table", Vector3(-3, 1.3, 6), Vector3(-3, 1.3, 0), false],
		["tabletop", Vector3(-3, 5, 3), Vector3(-3, 2, 3), true],
		["bed pillow", Vector3(-11.4, 5, -7.6), Vector3(-11.4, 0, -7.6), true],
		["roof top", roof_center + roof_basis.y * 3, roof_center, true],
		["roof underside", roof_center - roof_basis.y * 2, roof_center, true],
		["roof ridge", Vector3(0, 22, 0), Vector3(0, 17, 0), true],
		["gable", Vector3(7, 12, 15), Vector3(7, 12, 8), true],
		["chimney cap", Vector3(14.7, 25, -4), Vector3(14.7, 19, -4), true],
		["chimney side", Vector3(20, 4, -4), Vector3(14, 4, -4), true],
		["porch post", Vector3(6, 4, 14.8), Vector3(3, 4, 14.8), true],
		["porch floor", Vector3(2, 3, 13), Vector3(2, -2, 13), true],
		["porch roof", porch_center + porch_normal * 2, porch_center, true],
		["porch roof underside", porch_center - porch_normal * 2, porch_center, true],
		["front step", Vector3(0, 2, 15.9), Vector3(0, -3, 15.9), true],
		["woodpile", Vector3(-16.6, 6, 4), Vector3(-16.6, -1, 4), true],
		["stepping stone", Vector3(0, 2, 18.5), Vector3(0, -3, 18.5), true],
	]
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.4 * Ant.BODY_SCALE
	query.shape = sphere
	var space := root.world_3d.direct_space_state
	for probe: Array in probes:
		var from: Vector3 = probe[1]
		var to: Vector3 = probe[2]
		query.motion = cabin.basis * (to - from)
		query.transform.origin = cabin.to_global(from)
		query.collision_mask = 1
		var actual := space.cast_motion(query)
		query.transform.origin += REFERENCE_OFFSET
		query.collision_mask = 2
		var visible := space.cast_motion(query)
		var expected_solid: bool = probe[3]
		check((visible[0] < 1.0) == expected_solid, str(probe[0]) + ": the probe does not exercise the intended visible geometry.")
		check((actual[0] < 1.0) == expected_solid, str(probe[0]) + ": collision is missing or blocks an opening.")
		var gap := (actual[0] - visible[0]) * query.motion.length()
		check(absf(gap) <= 0.08, "%s: collision differs from visible surface by %.3f units." % [probe[0], gap])

func test_walking(label: String, from: Vector3, to: Vector3) -> void:
	var ant := TestAnt.new()
	ant.position = cabin.to_global(from)
	ant.basis = cabin.basis * Basis.looking_at((to - from).normalized())
	scene.add_child(ant)
	await physics_frame
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	var direction := (to - from).normalized()
	for i in 150:
		ant.tick(1.0 / 60.0)
		var local_position := cabin.to_local(ant.position)
		check(absf(local_position.y) < 0.35, label + ": walking sank into the floor or climbed an invisible blocker.")
		if (local_position - to).dot(direction) >= 0.0:
			break
		await physics_frame
	event.pressed = false
	Input.parse_input_event(event)
	check((cabin.to_local(ant.position) - to).dot(direction) >= 0.0, label + ": the ant could not walk through.")
	ant.free()

func test_climbing() -> void:
	var ant := TestAnt.new()
	scene.add_child(ant)
	ant.position = cabin.to_global(Vector3(5, 2.5, -10.5))
	ant.basis = cabin.basis * Basis.looking_at(Vector3.UP, Vector3.FORWARD)
	await physics_frame
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.4 * Ant.BODY_SCALE * 0.65
	query.shape = sphere
	query.collision_mask = 2
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	var highest := 2.5
	for i in 150:
		ant.tick(1.0 / 60.0)
		highest = maxf(highest, cabin.to_local(ant.position).y)
		query.transform.origin = ant.position + ant.basis.y * 0.4 * Ant.BODY_SCALE + REFERENCE_OFFSET
		check(root.world_3d.direct_space_state.intersect_shape(query, 1).is_empty(), "Climbing puts the ant inside the visible cabin wall.")
		if highest >= 6.0:
			break
		await physics_frame
	event.pressed = false
	Input.parse_input_event(event)
	check(highest >= 6.0, "The ant can no longer climb across the stacked logs and mortar.")
	ant.free()

func run() -> void:
	scene = Node3D.new()
	root.add_child(scene)
	cabin = StaticBody3D.new()
	cabin.collision_mask = 0
	scene.add_child(cabin)
	cabin.position = Vector3(-35, 7, 17)
	cabin.rotation.y = 0.47
	var site := {"x": cabin.position.x, "z": cabin.position.z, "yaw": cabin.rotation.y}
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	Cabin.make(cabin, site, cabin.position.y, rng, func(_x: float, _z: float) -> float: return 6.5)
	var reference := StaticBody3D.new()
	reference.collision_layer = 2
	reference.collision_mask = 0
	scene.add_child(reference)
	reference.transform = cabin.transform
	reference.position += REFERENCE_OFFSET
	for child in cabin.get_children():
		if child is MeshInstance3D and child.has_meta("fade"):
			var collision := CollisionShape3D.new()
			var shape: ConcavePolygonShape3D = child.mesh.create_trimesh_shape()
			shape.backface_collision = true
			collision.shape = shape
			reference.add_child(collision)
			break
	check(reference.get_child_count() == 1, "The cabin has no solid reference mesh.")
	await physics_frame
	await physics_frame
	test_surfaces()
	await test_walking("entering doorway", Vector3(0, 0.02, 14), Vector3(0, 0.02, 7))
	await test_walking("leaving doorway", Vector3(0, 0.02, 7), Vector3(0, 0.02, 14))
	await test_walking("walking under table", Vector3(-3, 0.02, 5.8), Vector3(-3, 0.02, 0.5))
	await test_climbing()
	scene.free()
	if failures.is_empty():
		print("[cabin-collision-test] PASS")
	else:
		for failure in failures:
			printerr("[cabin-collision-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
