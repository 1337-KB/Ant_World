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

class TestHud extends GameHud:
	func update_boss_bar(_delta: float, _boss: Creature) -> void:
		pass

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
	game.ui = TestHud.new()
	var at := Vector3(300, 0, 0)
	at.y = game.terrain.ground_height(at.x, at.z)
	game.ant.global_position = at + Vector3(8, 0.5, 0)
	game.pop.spawn_boss("beetle", at)
	var boss: Creature = game.pop.current_boss
	var others: Array = []
	for i in 3:
		var p := at + Vector3(-6 - i * 4, 0, 5)
		p.y = game.terrain.ground_height(p.x, p.z)
		var c: Creature = game.pop.spawn_spider(p)
		c.set_active(true)
		others.append(c)
	var far := at + Vector3(200, 0, 0)
	far.y = game.terrain.ground_height(far.x, far.z)
	var stranger: Creature = game.pop.spawn_beetle(far)
	stranger.set_active(true)
	for i in 3:
		await process_frame
		game.pop.update_boss(0.6)
	boss = game.pop.current_boss
	check(boss != null, "No boss fight started.")
	var all_held := true
	for c in others:
		all_held = all_held and (c as Creature).held_for_boss
	check(all_held, "Creatures near the boss were not sent away.")
	check(not stranger.held_for_boss, "A creature far from the fight was sent away.")
	check(not boss.held_for_boss, "The boss itself was sent away.")
	# Night falls mid-fight: a held creature must stay away.
	(others[0] as Creature).set_active(true)
	var o: Creature = others[0]
	check(not o.active or o.shelter == 1 or o.shelter == 2, "A held creature came back out during the fight.")
	boss.health = 0.0   # beaten (the death itself needs the whole game)
	for i in 3:
		await process_frame
		game.pop.update_boss(0.6)
	var all_back := true
	for c in others:
		all_back = all_back and not (c as Creature).held_for_boss
	check(all_back, "Creatures did not come back after the boss was beaten.")
	print("[boss-arena-test] ", "PASS" if failures.is_empty() else "FAIL: " + ", ".join(failures))
	quit()
