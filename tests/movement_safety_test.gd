extends SceneTree

class TestMain extends Main:
	var messages: Array[String] = []
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func show_message(text: String) -> void:
		messages.append(text)

class TestAnt extends Ant:
	var move_attempts := 0
	func _ready() -> void:
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.4 * BODY_SCALE
		shape.shape = sphere
		shape.position.y = sphere.radius
		add_child(shape)
		camera = Camera3D.new()
		add_child(camera)
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)
	func find_surface(_dir: Vector3) -> Variant:
		return Vector3.UP
	func collect_nearby() -> void:
		pass
	func move_when_ready(delta: float) -> void:
		move_attempts += 1
		super(delta)

class TestStream extends Streaming:
	var blocked := false
	var band := Vector2(2.0, 3.0)
	func ground_ready(pos: Vector3) -> bool:
		return not blocked or pos.x < band.x or pos.x > band.y

class TestTerrain extends Terrain:
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 4.0
	func pools_at(_x: float, _z: float) -> Array:
		return pools
	func pool_dist(p: Dictionary, x: float, z: float) -> float:
		return Vector2(x - float(p["x"]), z - float(p["z"])).length()

class TestWater extends Water:
	var ground_is_ready := true
	func water_ground_ready(_pool: Dictionary) -> bool:
		return ground_is_ready

class TestWorld extends World:
	func sample_density(pos: Vector3) -> float:
		return -pos.y if pos.x < 1.0 else -1.0

var failures: Array[String] = []
var scene: Node3D
var game: TestMain
var ant: TestAnt
var stream: TestStream
var terrain: TestTerrain
var water: TestWater
var STEP := 1.0 / Engine.physics_ticks_per_second

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func test_loading_edge() -> void:
	stream.blocked = true
	var previous := ant.position
	for i in 45:
		ant.velocity = Vector3(6, 0, 0)
		ant.move_when_ready(STEP)
		check(ant.position.x >= previous.x, "Moving towards unfinished ground rewound the player.")
		previous = ant.position
	check(ant.position.x > 1.5 and ant.position.x < 2.0, "The player did not stop before entering unfinished ground.")
	check(game.messages.size() == 1 and stream.movement_wait_reason == "terrain", "Terrain loading did not report a rate-limited wait.")
	var paused := ant.position
	ant.velocity = Vector3(0, 0, 6)
	ant.move_when_ready(STEP)
	check(ant.position.z > paused.z, "A loading edge prevented moving sideways into ready ground.")
	stream.blocked = false
	for i in 20:
		ant.velocity = Vector3(6, 0, 0)
		ant.move_when_ready(STEP)
	check(ant.position.x > 3.0 and stream.movement_wait_reason.is_empty(), "Movement did not resume automatically once terrain was ready.")
	stream.blocked = true
	stream.band = Vector2(1.9, 2.1)
	check(not game.player_movement_ready(Vector3.ZERO, Vector3(6, 0, 0)), "A fast step skipped an unfinished strip between ready endpoints.")
	check(game.player_movement_ready(Vector3(1.8, 0, 0), Vector3(1.0, 0, 0)), "Moving away from a loading edge was blocked.")
	stream.blocked = false

func test_water_entry() -> void:
	var pool := {"x": 0.0, "z": 0.0, "radius": 2.0, "floor": -5.0, "level0": 1.0, "built": false}
	terrain.pools = [pool]
	ant.position = Vector3(-2.6, 0, 0)
	var before := ant.position
	ant.velocity = Vector3(12, 0, 0)
	game.movement_msg_cooldown = 0.0
	ant.move_when_ready(STEP)
	check(ant.position.is_equal_approx(before), "Unfinished water moved the player before blocking the step.")
	check(ant.velocity.is_zero_approx() and stream.movement_wait_reason == "water", "Unfinished water did not stop the step with a water wait.")
	check(game.messages.back().contains("water"), "The water wait did not explain why movement stopped.")
	check(game.player_movement_ready(Vector3(-3, 2, 0), Vector3(0, 2, 0)), "An unfinished pool blocked a dry bank or bridge above its water line.")
	check(game.player_movement_ready(Vector3(-3, -8, 0), Vector3(0, -8, 0)), "An unfinished pool blocked a tunnel beneath it.")
	check(game.player_movement_ready(Vector3(0, 0, 0), Vector3(-3, 0, 0)), "Loading inside unfinished water trapped the player instead of allowing an exit.")
	pool["built"] = true
	ant.velocity = Vector3(12, 0, 0)
	ant.move_when_ready(STEP)
	check(ant.position.x > before.x, "Built water did not release a waiting player.")
	pool["lake"] = true
	water.ground_is_ready = false
	check(not game.player_movement_ready(Vector3(-3, 0, 0), Vector3(0, 0, 0)), "A preview lake without generated ground allowed unsafe entry.")
	water.ground_is_ready = true
	check(game.player_movement_ready(Vector3(-3, 0, 0), Vector3(0, 0, 0)), "A ready lake still blocked entry.")
	terrain.pools = []

func test_walk_and_swim_hooks() -> void:
	ant.position = Vector3(10, 0, 10)
	ant.velocity = Vector3.ZERO
	var checks := [0]
	ant.movement_ready = func(_from: Vector3, _to: Vector3) -> bool:
		checks[0] += 1
		return false
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	var before := ant.position
	ant.tick(STEP)
	check(checks[0] == 1 and ant.position.is_equal_approx(before), "Walking bypassed the pre-movement readiness check.")
	ant.swim(STEP, 0.7)
	check(checks[0] == 2 and ant.position.is_equal_approx(before), "Swimming bypassed the pre-movement readiness check.")
	event = InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = false
	Input.parse_input_event(event)
	ant.movement_ready = game.player_movement_ready

func test_fall_recovery() -> void:
	game.world = TestWorld.new()
	stream.safe_pos = Vector3.INF
	stream.last_ant_pos = Vector3.INF
	stream.went_into_ground = false
	ant.position = Vector3.ZERO
	ant.attached = true
	stream.catch_fall()
	ant.attached = false
	ant.position = Vector3(0.5, -4, 0)
	stream.catch_fall()
	check(ant.position.y > 0.0 and stream.fall_recoveries == 1, "The genuine terrain fall-through safety net was disabled.")
	stream.safe_pos = Vector3.ZERO
	stream.last_ant_pos = Vector3(2, 1, 0)
	stream.went_into_ground = false
	ant.position = Vector3(3, -4, 0)
	stream.catch_fall()
	check(is_equal_approx(ant.position.y, -4.0) and stream.fall_recoveries == 1, "A real fall through open air was treated as terrain fall-through.")

func test_debug_teleport() -> void:
	game.debug.setup(game)
	game.debug.spots = [
		{"name": "First", "xz": Vector2(30, 40)},
		{"name": "Second", "xz": Vector2(90, 100)},
	]
	game.debug.current = -1
	ant.velocity = Vector3(6, -2, 3)
	game.debug.teleport(1)
	check(ant.global_position.is_equal_approx(Vector3(30, 7, 40)), "Test-spot teleport did not place the ant above the destination ground.")
	check(ant.velocity.is_zero_approx(), "Test-spot teleport kept the old movement velocity.")
	check(game.ui.spot_text == "Test spot 1/2: First (30, 40)", "Test-spot teleport failed before updating the destination label.")
	game.debug.teleport(-1)
	check(ant.global_position.is_equal_approx(Vector3(90, 7, 100)), "Reverse test-spot cycling did not wrap to the last destination.")
	check(game.ui.spot_text == "Test spot 2/2: Second (90, 100)", "Reverse test-spot teleport failed before updating the destination label.")

func run() -> void:
	scene = Node3D.new()
	root.add_child(scene)
	game = TestMain.new()
	scene.add_child(game)
	ant = TestAnt.new()
	scene.add_child(ant)
	game.ant = ant
	stream = TestStream.new()
	game.stream = stream
	stream.setup(game)
	terrain = TestTerrain.new()
	game.terrain = terrain
	water = TestWater.new()
	game.water.free()
	game.water = water
	ant.movement_ready = game.player_movement_ready
	await physics_frame
	test_loading_edge()
	test_water_entry()
	test_walk_and_swim_hooks()
	test_fall_recovery()
	test_debug_teleport()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	scene.free()
	if failures.is_empty():
		print("[movement-safety-test] PASS")
	else:
		for failure in failures:
			push_error("[movement-safety-test] " + failure)
	quit(0 if failures.is_empty() else 1)
