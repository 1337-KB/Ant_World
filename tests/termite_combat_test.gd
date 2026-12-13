extends SceneTree

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestAnt extends Ant:
	var damage_taken := 0.0
	var last_source := Vector3.INF
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func take_damage(amount: float, source: Vector3 = Vector3.INF) -> void:
		damage_taken += amount
		last_source = source

class TestSoldier extends TermiteSoldier:
	var sight := true
	var flank_blocked := false
	var last_goal := Vector3.INF
	func _physics_process(_delta: float) -> void:
		pass
	func can_see_ant() -> bool:
		return sight
	func blocked(_dir: Vector3, _length: float, _narrow: bool = false) -> bool:
		return flank_blocked
	func walk_toward(goal: Vector3, _speed: float, _delta: float) -> void:
		last_goal = goal

class TestQueen extends Placeable:
	var damage_taken := 0.0
	func _ready() -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func take_damage(amount: float) -> void:
		damage_taken += amount

class TestTerrain extends Terrain:
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 0.0

var error := ""

func _initialize() -> void:
	call_deferred("run")

func soldier(game: TestMain, colony: Dictionary, pos: Vector3) -> TestSoldier:
	var s := TestSoldier.new()
	s.colony = colony
	s.ant = game.ant
	game.add_child(s)
	s.global_position = pos
	s.state = TermiteSoldier.State.CHASE
	return s

func run() -> void:
	var game := TestMain.new()
	root.add_child(game)
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	var colony := {"x": 0.0, "z": 0.0, "R": 0.0, "center": Vector3.ZERO, "alarm_until": 0.0, "dead": false}
	var leader := soldier(game, colony, Vector3(0, 0, 3.5))
	var flank := soldier(game, colony, Vector3(3, 0, 4))
	var to_ant := game.ant.global_position - flank.global_position
	flank.think(0.01, to_ant, to_ant.length())
	check(not flank.last_goal.is_equal_approx(game.ant.global_position), "A nearby ally did not attempt to flank.")
	check(leader.flank_goal(3.5).is_equal_approx(game.ant.global_position), "The closest soldier did not press forward.")
	flank.flank_blocked = true
	check(flank.flank_goal(5.0).is_equal_approx(game.ant.global_position), "A blocked flank did not fall back to pursuit.")
	flank.flank_blocked = false
	leader.sight = false
	check(flank.flank_goal(5.0).is_equal_approx(game.ant.global_position), "A soldier coordinated with an ally that could not see the ant.")
	leader.sight = true
	leader.colony = colony.duplicate()
	check(flank.flank_goal(5.0).is_equal_approx(game.ant.global_position), "Soldiers from unrelated colonies coordinated.")
	leader.colony = colony

	leader.position = Vector3(0, 0, 1)
	leader.state = TermiteSoldier.State.ATTACK
	leader.bite_cd = 0.0
	leader.think(0.01, -leader.position, 1.0)
	check(leader.state == TermiteSoldier.State.WINDUP and game.ant.damage_taken == 0.0, "Bite did not start with a warning.")
	leader.think(0.2, -leader.position, 1.0)
	leader.animate(0.01)
	check(leader.model.jaw_prepare > 0.0 and absf(leader.model.mandibles[0].rotation.y) > 0.4 and leader.model.lunge < -0.1 and game.ant.damage_taken == 0.0, "The jaw warning did not show before the bite.")
	leader.position = Vector3(0, 0, 4)
	leader.think(0.3, -leader.position, 4.0)
	check(leader.state == TermiteSoldier.State.CHASE and game.ant.damage_taken == 0.0, "Dodging out of range did not avoid the bite.")
	leader.position = Vector3(0, 0, 1)
	leader.state = TermiteSoldier.State.ATTACK
	leader.bite_cd = 0.0
	leader.think(0.01, -leader.position, 1.0)
	leader.sight = false
	leader.think(0.5, -leader.position, 1.0)
	check(game.ant.damage_taken == 0.0, "A bite hit through an obstruction.")
	leader.sight = true
	leader.bite_cd = 0.0
	leader.think(0.01, -leader.position, 1.0)
	leader.think(0.5, -leader.position, 1.0)
	leader.think(0.01, -leader.position, 1.0)
	check(is_equal_approx(game.ant.damage_taken, TermiteSoldier.DAMAGE), "A completed bite did not deal exactly one hit.")
	check(game.ant.last_source.is_equal_approx(leader.global_position), "Termite bite did not report its position.")
	leader.think(0.75, -leader.position, 1.0)
	check(leader.state == TermiteSoldier.State.ATTACK, "A regular soldier began another bite too soon.")
	leader.think(0.12, -leader.position, 1.0)
	check(leader.state == TermiteSoldier.State.WINDUP, "A regular soldier failed to attack again after its recovery.")
	leader.is_boss = true
	leader.state = TermiteSoldier.State.ATTACK
	leader.bite_cd = 0.0
	leader.think(0.01, -leader.position, 1.0)
	check(leader.state == TermiteSoldier.State.ATTACK and is_equal_approx(leader.bite_cd, TermiteSoldier.BITE_INTERVAL), "The boss soldier's bite timing changed.")
	leader.is_boss = false

	var queen := TestQueen.new()
	game.add_child(queen)
	game.queen = queen
	game.terrain = TestTerrain.new()
	game.raids.setup(game)
	game.raids.walk = [Vector3(0, 0, 5), Vector3.ZERO]
	var raider := game.raids.spawn_raider("termite", Vector3(0, 0, 3), false) as TermiteSoldier
	raider.set_physics_process(false)
	check(raider.colony.has("x") and raider.colony.has("z"), "Raid soldier lacks the mound navigation coordinates.")
	raider.raid_fighting = true
	raider.state = TermiteSoldier.State.CHASE
	raider.think(0.01, game.ant.global_position - raider.global_position, 3.0)
	var raider_flank := game.raids.spawn_raider("termite", Vector3(3, 0, 4), false) as TermiteSoldier
	raider_flank.set_physics_process(false)
	raider_flank.raid_fighting = true
	raider_flank.state = TermiteSoldier.State.CHASE
	await physics_frame
	check(not raider_flank.flank_goal(5.0).is_equal_approx(game.ant.global_position), "Raiders fighting the ant did not coordinate.")
	raider.raid_fighting = false
	check(raider_flank.flank_goal(5.0).is_equal_approx(game.ant.global_position), "A raider following its path was treated as a fighting ally.")
	raider.raid_fighting = true
	var continues := raider.raid_step(0.01, Creature.RAID_DISENGAGE + 1.0)
	check(continues and not raider.raid_fighting and queen.damage_taken > 0.0, "Raider did not resume attacking the queen after disengaging.")

	Registry.clear_all()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	game.free()
	if error != "":
		printerr("[termite-combat-test] FAIL: " + error)
		quit(1)
	else:
		print("[termite-combat-test] PASS")
		quit(0)

func check(condition: bool, message: String) -> void:
	if not condition and error == "":
		error = message
