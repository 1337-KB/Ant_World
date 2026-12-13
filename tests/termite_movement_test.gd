extends SceneTree

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestSoldier extends TermiteSoldier:
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)

class TestWorker extends TermiteWorker:
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

var failures: Array[String] = []
var scene: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func ground_box(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta("ground", true)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	scene.add_child(body)
	body.position = center
	return body

func earth(point: Vector3) -> float:
	var floor_depth := minf(1.0 - absf(point.y + 1.0), minf(10.0 - absf(point.x), 10.0 - absf(point.z)))
	var wall_depth := minf(0.5 - absf(point.x - 3.0), minf(1.5 - absf(point.y - 1.5), 10.0 - absf(point.z)))
	return maxf(floor_depth, wall_depth)

func reset(creature: Crawler, at: Vector3) -> void:
	creature.position = at
	creature.up = Vector3.UP
	creature.forward = Vector3.RIGHT
	creature.last_dir = Vector3.RIGHT
	creature.last_good = Vector3.INF
	creature.cur_speed = 0.0
	creature.path_weave = 0.0
	creature.sep_vec = Vector3.ZERO
	creature.fall_speed = 0.0

func check_path(creature: Crawler, from: Vector3, label: String) -> void:
	for i in range(1, 101):
		var point := from.lerp(creature.position, float(i) / 100.0)
		if earth(point + Vector3.UP * 0.5) > Creature.IN_EARTH + 0.001:
			check(false, label + " crossed solid mound terrain.")
			return

func test_voxel_mound(soldier: TestSoldier, worker: TestWorker) -> void:
	for child in scene.get_children():
		if child is StaticBody3D:
			child.queue_free()
	await physics_frame
	var world := World.new()
	for x in range(-12, 13):
		for z in range(-12, 13):
			for y in range(-6, 9):
				var density := clampf(earth(Vector3(x, y, z)), -1.0, 1.0)
				world.set_voxel(x, y, z, density, Blocks.MOUND if density >= 0.0 else Blocks.AIR)
	for cp: Vector3i in world.chunks:
		var mesh := SurfaceMesher.build(world, cp)
		if mesh == null:
			continue
		var body := StaticBody3D.new()
		body.set_meta("ground", true)
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(mesh.get_meta("faces"))
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		scene.add_child(body)
		body.position = Vector3(cp * Chunk.SIZE)
	Creature.earth_at = world.sample_density
	await physics_frame
	await physics_frame
	soldier.colony = {"x": 0.0, "z": 0.0, "R": 20.0, "center": Vector3.ZERO, "alarm_until": 0.0, "dead": false}
	reset(soldier, Vector3.ZERO)
	soldier.state = TermiteSoldier.State.CHASE
	worker.position = Vector3(-8, 0, -8)
	for i in 120:
		soldier.tick(1.0 / 60.0)
		check(soldier.body_depth(soldier.position) <= Creature.IN_EARTH + 0.001,
			"A pursuing soldier entered the actual meshed mound wall.")
		check(soldier.position.y >= -0.15, "A pursuing soldier sank below the actual meshed mound floor.")
	reset(worker, Vector3.ZERO)
	soldier.position = Vector3(-8, 0, -8)
	for i in 120:
		worker.walk_toward(Vector3(8, 0, 0), 5.6, 1.0 / 60.0)
		worker.earth_push(1.0 / 60.0)
		worker.stick_to_ground(1.0 / 60.0)
		check(worker.body_depth(worker.position) <= Creature.IN_EARTH + 0.001,
			"A worker entered the actual meshed mound wall.")
		check(worker.position.y >= -0.15, "A worker sank below the actual meshed mound floor.")

func run() -> void:
	Registry.clear_all()
	scene = Node3D.new()
	root.add_child(scene)
	var ant := TestAnt.new()
	scene.add_child(ant)
	ant.position = Vector3(8, 0, 0)
	var floor_body := ground_box(Vector3(0, -1, 0), Vector3(20, 2, 20))
	ground_box(Vector3(3, 1.5, 0), Vector3(1, 3, 20))
	Creature.earth_at = earth
	var soldier := TestSoldier.new()
	soldier.ant = ant
	scene.add_child(soldier)
	var worker := TestWorker.new()
	worker.ant = ant
	scene.add_child(worker)
	await physics_frame
	await physics_frame
	for creature: Crawler in [soldier, worker]:
		reset(creature, Vector3(0, 4, 0))
		creature.fall_speed = 25.0
		creature.stick_to_ground(0.3)
		check(creature.position.y >= -0.05, "A falling termite passed through the mound floor during a slow frame.")
		reset(creature, Vector3.ZERO)
		creature.walk_toward(Vector3(8, 0, 0), 5.2, 1.0)
		check_path(creature, Vector3.ZERO, "Chasing")
		reset(creature, Vector3.ZERO)
		creature.knock = Vector3(30, 0, 0)
		creature.hurt_motion(0.3)
		check_path(creature, Vector3.ZERO, "Attack knockback")
		reset(creature, Vector3(2.2, 0, 0))
		creature.moving = false
		creature.cur_speed = 10.0
		creature.ease_stop(0.15)
		check_path(creature, Vector3(2.2, 0, 0), "Stopping")
		reset(creature, Vector3(-5, 0, 0))
		for i in 60:
			creature.walk_toward(Vector3(-2, 0, 0), 3.0, 1.0 / 60.0)
			creature.stick_to_ground(1.0 / 60.0)
		check(creature.position.x > -4.0 and absf(creature.position.y) < 0.1, "The terrain guard stopped ordinary walking on a mound floor.")
	floor_body.collision_layer = 0
	await physics_frame
	await physics_frame
	reset(soldier, Vector3(0, 4, 0))
	soldier.fall_speed = 25.0
	soldier.stick_to_ground(0.3)
	check(soldier.position.y >= -0.05, "A temporarily missing floor collider let a termite fall through solid voxel terrain.")
	await test_voxel_mound(soldier, worker)
	Creature.earth_at = Callable()
	Registry.clear_all()
	scene.free()
	if failures.is_empty():
		print("[termite-movement-test] PASS")
	else:
		for failure in failures:
			printerr("[termite-movement-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
