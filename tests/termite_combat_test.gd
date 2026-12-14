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

class TestWorker extends TermiteWorker:
	func _physics_process(_delta: float) -> void:
		pass
	func can_see_ant() -> bool:
		return true
	func walk_toward(_goal: Vector3, _speed: float, _delta: float) -> void:
		pass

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

	mound_defense(game)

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

# ---------- Raiding a mound (mound_defense.gd, mound_raid.gd) ----------

# A small mound on one level: the door, the great hall with a nursery to each side, then the antechamber
# and the royal cell, joined by tunnels.
func mound() -> Dictionary:
	var door := Vector3(0, 0, -20)
	var hall := Vector3.ZERO
	var ante := Vector3(0, 0, 30)
	var royal := Vector3(0, 0, 48)
	var prims: Array = []
	for pair in [[door, hall], [hall, Vector3(20, 0, 0)], [hall, Vector3(-20, 0, 0)], [hall, ante], [ante, royal]]:
		prims.append({"t": 1, "c": pair[0], "b": pair[1]})
	return {"x": 0.0, "z": 0.0, "R": 20.0, "center": Vector3.ZERO, "alarm_until": 0.0, "dead": false, "prims": prims,
		"workers": 0, "soldiers": 0, "hall": hall, "queen_pos": royal, "entrance_in": door, "entrance_out": door + Vector3(0, 0, -5),
		"posts": [door, hall, ante, royal + Vector3(4.5, 0, 0), royal - Vector3(4.5, 0, 0)],
		"chambers": [
			{"c": hall, "r": Vector3(6, 4, 6), "role": "hall"},
			{"c": royal, "r": Vector3(8.5, 4.2, 7), "role": "royal"},
			{"c": ante, "r": Vector3(4.4, 3, 4.4), "role": "antechamber"},
			{"c": Vector3(20, 0, 0), "r": Vector3(4, 3, 4), "role": "nursery"},
			{"c": Vector3(-20, 0, 0), "r": Vector3(4, 3, 4), "role": "nursery"},
		]}

func guard(game: TestMain, colony: Dictionary, post: int, facing: Vector3) -> TestSoldier:
	var s := TestSoldier.new()
	s.colony = colony
	s.ant = game.ant
	s.post = post
	s.royal = MoundDefense.is_royal_post(colony, post)
	s.home = colony["posts"][post]
	game.add_child(s)
	s.global_position = s.home
	s.forward = facing
	return s

func step(c: Crawler, dt: float) -> void:
	var to_ant := c.ant.global_position - c.global_position
	c.think(dt, to_ant, to_ant.length())

func mound_defense(game: TestMain) -> void:
	var ant := game.ant as TestAnt
	var ahead := Vector3(0, 0, 1)
	MoundDefense.time_offset = 0.0

	# A guard sees only ahead, not through termite scent, and drums for DRUM_TIME before the alarm sounds.
	var col := mound()
	var hall := guard(game, col, 1, ahead)
	ant.global_position = Vector3(0, 0, -6)
	step(hall, 0.1)
	check(hall.state == TermiteSoldier.State.GUARD, "A guard saw you behind its back.")
	ant.global_position = Vector3(0, 0, 6)
	ant.disguise = 5.0
	step(hall, 0.1)
	check(hall.state == TermiteSoldier.State.GUARD, "A guard saw through termite scent.")
	ant.disguise = 0.0
	step(hall, 0.1)
	check(hall.state == TermiteSoldier.State.DRUM and not MoundDefense.alarmed(col), "A guard that found you did not drum the alarm first.")
	step(hall, MoundDefense.DRUM_TIME - 0.5)
	check(not MoundDefense.alarmed(col), "The alarm sounded before the drumming was done.")
	step(hall, 0.6)
	check(MoundDefense.stage(col) == MoundDefense.Stage.ALARM and MoundDefense.is_hunter(col, hall) and hall.state == TermiteSoldier.State.CHASE,
		"Finished drumming did not sound the alarm and send the drummer after you.")

	# Armour: one caught unawares takes 2.5 times for a moment, then its back 1.5 times and its head half.
	var col2 := mound()
	var door := guard(game, col2, 0, ahead)
	ant.global_position = Vector3(0, 0, -26)
	var hp := door.health
	door.take_damage(10.0)
	check(is_equal_approx(hp - door.health, 25.0) and door.state == TermiteSoldier.State.DRUM, "A soldier caught unawares did not take an ambush blow, then drum.")
	hp = door.health
	door.take_damage(10.0)
	check(is_equal_approx(hp - door.health, 25.0), "The blow straight after an ambush was not one too.")
	MoundDefense.time_offset += MoundDefense.SURPRISE_TIME + 0.5
	hp = door.health
	door.take_damage(10.0)
	check(is_equal_approx(hp - door.health, 15.0), "A blow from behind was not 1.5 times as strong.")
	ant.global_position = Vector3(0, 0, -14)
	hp = door.health
	door.take_damage(4.0)
	check(is_equal_approx(hp - door.health, 2.0), "A blow on the armoured head was not halved.")

	# Killed before it noticed you: no drumming, no alarm.
	var col3 := mound()
	var quiet := guard(game, col3, 1, ahead)
	ant.global_position = Vector3(0, 0, -6)
	quiet.take_damage(40.0)
	check(quiet.health <= 0.0 and quiet.state == TermiteSoldier.State.GUARD and not MoundDefense.alarmed(col3), "A soldier killed in one ambush made a sound.")

	# The alarm sends the three soldiers nearest to it that are not royal guards. Seen for long enough the
	# mound goes into lockdown and the royal guard holds the antechamber, facing the way in; out of sight it calms.
	var col4 := mound()
	var others: Array = [guard(game, col4, 0, ahead), guard(game, col4, 0, ahead), guard(game, col4, 1, ahead), guard(game, col4, 1, ahead)]
	var royal := guard(game, col4, 2, ahead)
	MoundDefense.raise_alarm(col4, Vector3(0, 0, 30), MoundDefense.now())
	var sent := others.filter(func(s: Node) -> bool: return MoundDefense.is_hunter(col4, s))
	check(sent.size() == 3 and sent.has(others[2]) and sent.has(others[3]) and not MoundDefense.is_hunter(col4, royal),
		"The alarm did not send the three nearest soldiers that are not royal guards.")
	for i in 7:
		MoundDefense.time_offset += 10.0
		MoundDefense.saw_ant(col4, MoundDefense.now())
	ant.global_position = Vector3(-20, 0, 0)
	royal.sight = false
	step(royal, 0.1)
	check(MoundDefense.stage(col4) == MoundDefense.Stage.LOCKDOWN and royal.state == TermiteSoldier.State.HOLD, "A long alarm did not end in lockdown with the royal guard holding.")
	step(royal, 0.1)
	check(royal.hold_face.dot(Vector3(0, 0, -1)) > 0.9, "At lockdown the royal guard did not face the way in.")
	MoundDefense.time_offset += MoundDefense.CALM_AFTER + 1.0
	step(royal, 0.1)
	check(MoundDefense.stage(col4) == MoundDefense.Stage.CALM and royal.state == TermiteSoldier.State.RETURN, "The mound did not calm down once you were out of sight.")

	# A worker that sees you runs to warn the nearest soldier, which drums; termite scent fools it.
	var col5 := mound()
	var sentry := guard(game, col5, 0, Vector3(0, 0, -1))
	var worker := TestWorker.new()
	worker.colony = col5
	worker.ant = ant
	game.add_child(worker)
	worker.global_position = Vector3(0, 0, -18)
	ant.global_position = Vector3(0, 0, -12)
	ant.disguise = 5.0
	step(worker, 0.1)
	check(worker.state != TermiteWorker.State.WARN, "A worker saw through termite scent.")
	ant.disguise = 0.0
	step(worker, 0.1)
	check(sentry.state == TermiteSoldier.State.DRUM and worker.state == TermiteWorker.State.FLEE, "A worker did not warn the nearest soldier, or it did not drum.")

	# Walking into a nursery gives you away. Acid there for SABOTAGE_TIME spoils its eggs; each nursery
	# spoiled slows the queen, and with every one spoiled she lays nothing.
	var col6 := mound()
	var raid := MoundRaid.new()
	raid.m = game
	game.mound_raid = raid
	raid.col = col6
	var eggs := Node3D.new()
	game.add_child(eggs)
	col6["egg_nodes"] = {3: eggs}
	ant.global_position = Vector3(0, 0, 4)
	ant.disguise = 5.0
	raid.watch_cover()
	check(ant.disguise > 0.0, "Termite scent gave you away in a room anyone may walk through.")
	ant.global_position = Vector3(20, -2, 0)
	raid.watch_cover()
	check(ant.disguise == 0.0, "Walking into a nursery in termite scent did not give you away.")
	game.abilities.spray_on = true
	raid.sabotage(1.0)
	raid.sabotage(1.0)
	check(not MoundDefense.is_spoiled(col6, 3), "A nursery spoiled too soon.")
	raid.sabotage(1.0)
	check(MoundDefense.is_spoiled(col6, 3) and eggs.is_queued_for_deletion(), "Acid in a nursery did not spoil its eggs.")
	game.abilities.spray_on = false
	var laid: Array = []
	var queen := TermiteQueen.new()
	queen.colony = col6
	queen.spawn_cb = func(_c: Dictionary, kind: String) -> void: laid.append(kind)
	game.add_child(queen)
	queen.set_physics_process(false)
	MoundDefense.raise_alarm(col6, Vector3.ZERO, MoundDefense.now())
	for i in 40:
		queen._physics_process(1.0)
	check(laid.count("soldier") == 3, "With one of two nurseries spoiled, the queen did not lay soldiers at half the alarm's pace.")
	MoundDefense.spoil(col6, 4)
	laid.clear()
	for i in 60:
		queen._physics_process(1.0)
	check(laid.is_empty(), "The queen still laid with every nursery spoiled.")
	MoundDefense.time_offset = 0.0
