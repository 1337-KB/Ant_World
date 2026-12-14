extends SceneTree

# Termites climb walls and ceilings like the ant (creature.gd wall_climber): a soldier on the floor of a chamber goes
# up the wall and across the roof to an ant standing on the ceiling, never through the earth, and lets go and drops
# when the ant is back down below it.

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

var failures: Array[String] = []
var scene: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

# A chamber 12 across and 5 high, dug in solid mound earth.
func earth(p: Vector3) -> float:
	return -minf(minf(6.0 - absf(p.x), 6.0 - absf(p.z)), minf(p.y, 5.0 - p.y))

func step(s: TestSoldier, goal: Vector3) -> void:
	s.walk_toward(s.plan_goal(goal) if s.has_method("plan_goal") else goal, 5.2, 1.0 / 60.0)
	s.earth_push(1.0 / 60.0)
	s.stick_to_ground(1.0 / 60.0)

func run() -> void:
	Registry.clear_all()
	scene = Node3D.new()
	root.add_child(scene)
	var world := World.new()
	for x in range(-9, 10):
		for z in range(-9, 10):
			for y in range(-3, 9):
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
	var ant := TestAnt.new()
	scene.add_child(ant)
	ant.position = Vector3(1.0, 4.9, 0.5)   # on the ceiling
	var soldier := TestSoldier.new()
	soldier.ant = ant
	scene.add_child(soldier)
	await physics_frame
	await physics_frame
	soldier.position = Vector3(-2.0, 0.0, -1.0)
	soldier.up = Vector3.UP
	soldier.forward = Vector3.RIGHT
	var reached := false
	var deepest := -INF
	for i in 900:
		step(soldier, ant.global_position)
		deepest = maxf(deepest, soldier.body_depth(soldier.position))
		if soldier.position.distance_to(ant.position) < 1.6 and soldier.up.y < -0.3:
			reached = true
			break
	print("[termite-climb-test] reached ceiling ant: %s at %s up %s" % [reached, soldier.position, soldier.up])
	check(reached, "A soldier did not climb the wall and cross the ceiling to an ant on the roof.")
	check(deepest <= Creature.IN_EARTH + 0.05, "A climbing soldier went into the earth.")
	# You drop back down to the floor: it lets go and follows.
	ant.position = Vector3(3.0, 0.0, 3.0)
	var dropped := false
	for i in 300:
		step(soldier, ant.global_position)
		if not soldier.climbing and soldier.position.y < 0.5:
			dropped = true
			break
	check(dropped, "A soldier on the ceiling did not drop when the ant went back down.")
	if failures.is_empty():
		print("[termite-climb-test] PASS")
	else:
		for f in failures:
			print("[termite-climb-test] FAIL: " + f)
	quit(0 if failures.is_empty() else 1)
