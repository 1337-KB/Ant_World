extends SceneTree

# Waking inside a tree (main.gd free_ant): an ant set down inside a tree's trunk is moved to clear ground nearby;
# one on open ground is left where it is.

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func _unhandled_input(_event: InputEvent) -> void:
		pass

class TestAnt extends Ant:
	func _ready() -> void:
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.4 * BODY_SCALE
		shape.shape = sphere
		add_child(shape)
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func run() -> void:
	var game := TestMain.new()
	root.add_child(game)
	game.world_map = WorldMap.new()
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.terrain.setup_noise()
	game.terrain.water = game.water
	game.stream.setup(game)
	game.pop.setup(game)
	game.content.setup(game)
	# Find dry, gentle ground and stand a big tree there.
	var at := Vector2.ZERO
	for i in 400:
		var x := 300.0 + float(i) * 37.0
		var z := -200.0 + float(i % 13) * 29.0
		if not game.terrain.near_pool(x, z, 6.0) and game.terrain.streams.sample(x, z).get("d", 99.0) > 20.0:
			at = Vector2(x, z)
			break
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var key := game.stream.region_key(at.x, at.y)
	game.stream.region_node(key)
	var tree := Trees.place(game.content, at.x, at.y, rng, "oak")
	await physics_frame
	await physics_frame
	var g := game.terrain.ground_height(at.x, at.y)
	# In the trunk.
	game.ant.global_position = Vector3(at.x, g + 1.5, at.y)
	check(not game.clear_at(game.ant.global_position), "Inside the trunk counts as clear.")
	await game.free_ant()
	var moved := Vector2(game.ant.global_position.x - at.x, game.ant.global_position.z - at.y).length()
	check(moved > 1.0, "The ant was left inside the trunk.")
	check(game.clear_at(game.ant.global_position), "Where the ant was moved to is not clear.")
	print("[free-ant-test] moved %.1f out of the trunk" % moved)
	# A tree that grows up where the ant already stands (the land built round it as it runs ahead) moves it out.
	game.loading = false
	var at2 := Vector2(at.x + 60.0, at.y)
	var g2 := game.terrain.ground_height(at2.x, at2.y)
	game.ant.global_position = Vector3(at2.x, g2 + 0.6, at2.y)
	game.stream.region_node(game.stream.region_key(at2.x, at2.y))
	Trees.place(game.content, at2.x, at2.y, rng, "oak")
	for i in 4:
		await physics_frame
	var moved2 := Vector2(game.ant.global_position.x - at2.x, game.ant.global_position.z - at2.y).length()
	check(moved2 > 1.0, "A tree grown where the ant stood left the ant inside it.")
	print("[free-ant-test] tree grown on the ant: moved %.1f" % moved2)
	# On open ground: left alone.
	var open := Vector3(at.x + 40.0, game.terrain.ground_height(at.x + 40.0, at.y) + 1.0, at.y)
	game.ant.global_position = open
	await game.free_ant()
	check(game.ant.global_position.distance_to(open) < 0.01 or not game.clear_at(open), "An ant on open ground was moved.")
	if failures.is_empty():
		print("[free-ant-test] PASS")
	else:
		for f in failures:
			push_error("[free-ant-test] " + f)
	quit(0 if failures.is_empty() else 1)
