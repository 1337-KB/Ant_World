extends SceneTree

const Empress := preload("res://creatures/orchid_empress.gd")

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
		if invuln <= 0.0:
			damage_taken += amount
			last_source = source

class DirectionalAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func respawn() -> void:
		health = max_health

class MovementAnt extends Ant:
	var ground_available := true
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func find_surface(_dir: Vector3) -> Variant:
		return basis.y if ground_available else null
	func collect_nearby() -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)

class TestMain extends Main:
	var messages := 0
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func _unhandled_input(_event: InputEvent) -> void:
		pass
	func show_message(_text: String) -> void:
		messages += 1

class TestSpider extends Spider:
	var sight := true
	var landing_clear := true
	var movement_blocked := false
	var panic := false
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)
	func can_see_ant() -> bool:
		return sight and not ant_hidden()
	func pounce_ok(point: Vector3) -> bool:
		return landing_clear and super(point)
	func fire_react(_delta: float) -> bool:
		return panic
	func walk_toward(goal: Vector3, speed: float, delta: float) -> void:
		if not movement_blocked:
			global_position = global_position.move_toward(goal, speed * delta)
			moving = true
	func stick_to_ground(_delta: float) -> void:
		pass
	func animate(_delta: float) -> void:
		pass

class TestCentipede extends Centipede:
	var last_goal := Vector3.INF
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)
	func walk_toward(goal: Vector3, _speed: float, _delta: float) -> void:
		last_goal = goal

class MovingSpider extends Spider:
	func _physics_process(_delta: float) -> void:
		pass

class TestGrasshopper extends Grasshopper:
	var last_goal := Vector3.ZERO
	func _physics_process(_delta: float) -> void:
		pass
	func walk_toward(goal: Vector3, _speed: float, _delta: float) -> void:
		last_goal = goal

class TestWaterStrider extends WaterStrider:
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)

class TestAntlion extends Antlion:
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)

class TestBiomeHunter extends BiomeHunter:
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)
	func can_see_ant() -> bool:
		return true

class TestEmpress extends "res://creatures/orchid_empress.gd":
	func _physics_process(_delta: float) -> void:
		pass
	func can_see_ant() -> bool:
		return true
	func tick(delta: float) -> void:
		var to_ant := ant.global_position - global_position
		think(delta, to_ant, to_ant.length())

class PitTerrain extends Terrain:
	var desert := true
	var water_near := false
	var test_biome := Main.FOREST
	func biome_at(_x: float, _z: float) -> int:
		return Main.DESERT if desert else test_biome
	func base_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 50.0
	func pools_at(_x: float, _z: float) -> Array:
		return []
	func near_pool(_x: float, _z: float, _factor: float = 1.3) -> bool:
		return water_near

class TestContent extends Content:
	func inland(_x: float, _z: float, _wet_ok := false) -> bool:
		return true
	func near_obstacle(_x: float, _z: float, _margin: float = 1.5) -> bool:
		return false

class TestQueen extends Node3D:
	var damage_taken := 0.0
	func take_damage(amount: float) -> void:
		damage_taken += amount

class FeedbackTarget extends Creature:
	var immune := false
	func _ready() -> void:
		pass
	func take_damage(amount: float) -> void:
		if not immune:
			health -= amount

var error := ""

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition and error == "":
		error = message

func set_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func start_hunt(spider: TestSpider, ant: TestAnt) -> void:
	spider.position = Vector3.ZERO
	ant.position = Vector3(6, 0, 0)
	spider.state = Spider.State.CHASE
	spider.hunt_pounce_cd = 0.0
	spider.hunt_pounce_step(0.01, 6.0)

func advance_pounce(spider: TestSpider, ant: TestAnt) -> void:
	spider.hunt_pounce_step(Spider.HUNT_POUNCE_WINDUP, spider.global_position.distance_to(ant.global_position))
	for i in 10:
		if spider.state != Spider.State.HUNT_POUNCE:
			break
		spider.hunt_pounce_step(0.1, spider.global_position.distance_to(ant.global_position))

# The Orchid Empress: one-arm scythe strikes under a ring that locks before the blow, the sweep you jump, the pounce,
# the molt at half health (she cannot be killed or hurt through it, and leaves her skin), and the winged half.
func check_empress(scene: Node3D, ant: TestAnt, arcs: VitalArcs) -> void:
	var empress := TestEmpress.new()
	empress.ant = ant
	scene.add_child(empress)
	empress.make_boss("Orchid Empress", Empress.BOSS_SIZE, 7.0, 1.7)
	check(empress.model.kind == "OrchidMantis", "The Orchid Empress is not an orchid mantis.")
	empress.position = Vector3(400, 0, 0)
	empress.forward = Vector3.RIGHT
	ant.attached = true
	ant.invuln = 0.0
	ant.damage_taken = 0.0
	ant.position = Vector3(407, 0, 0)
	empress.state = Empress.State.STALK
	empress.move_cd = 0.0
	empress.tick(0.01)
	arcs._process(0.0)
	check(empress.state == Empress.State.RAISE and empress.ring.visible and arcs.bite_kind == "MANTIS" and arcs.bite_warning == 1 and ant.damage_taken == 0.0, "The Empress did not raise a scythe under a ring before striking.")
	var first_arm: int = empress.arm
	empress.tick(empress.windup - Empress.STRIKE_LOCK + 0.01)
	var locked: Vector3 = empress.aim
	ant.position = Vector3(407, 0, 6)
	empress.tick(Empress.STRIKE_LOCK - Empress.DODGE_CUE)
	arcs._process(0.0)
	check(empress.aim.is_equal_approx(locked), "The strike ring kept following after it should have locked.")
	empress.tick(Empress.DODGE_CUE)
	empress.tick(Empress.STRIKE_SLASH)
	check(ant.damage_taken == 0.0 and empress.state == Empress.State.RAISE and empress.arm != first_arm, "Leaving the ring did not dodge the blow, or the other arm did not follow.")
	empress.tick(empress.windup + Empress.STRIKE_SLASH - Empress.DODGE_CUE + 0.01)
	arcs._process(0.0)
	check(arcs.bite_warning == 2, "The Empress's strike did not show the dodge cue.")
	empress.tick(Empress.DODGE_CUE)
	empress.tick(Empress.STRIKE_SLASH)
	check(ant.damage_taken > 0.0 and empress.state == Empress.State.OPEN and not empress.ring.visible, "A blow inside the ring missed, or she was not left open after her strikes.")
	var before: float = empress.health
	empress.take_damage(10.0)
	check(is_equal_approx(before - empress.health, 10.0 * Empress.OPEN_DAMAGE), "She was not hurt more while open.")

	# The sweep, when you are behind her: it hits on the ground and passes under a jump.
	for jump in [false, true]:
		empress.position = Vector3(400, 0, 0)
		empress.forward = Vector3.RIGHT
		empress.state = Empress.State.STALK
		empress.move_cd = 0.0
		ant.position = Vector3(396.5, 1.5 if jump else 0.0, 0.5)
		ant.attached = not jump
		empress.ground_at = func(_x: float, _z: float) -> float: return 0.0
		ant.damage_taken = 0.0
		empress.tick(0.01)
		check(empress.state == Empress.State.SWEEP_WIND, "Getting behind the Empress did not bring on her sweep.")
		empress.tick(empress.windup)
		empress.tick(Empress.SWEEP_TIME * 0.5)
		check((ant.damage_taken == 0.0) == jump, "The sweep did not hit on the ground, or did not pass under a jump.")
		empress.tick(Empress.SWEEP_TIME * 0.5)
		empress.state = Empress.State.STALK
	ant.attached = true
	ant.position.y = 0.0

	# Down a tunnel beside her, you are out of her reach: she waits above.
	empress.position = Vector3(400, 0, 0)
	empress.state = Empress.State.STALK
	empress.move_cd = 0.0
	ant.position = Vector3(405, -3.0, 0)
	empress.tick(0.01)
	check(empress.state == Empress.State.STALK, "The Empress went for an ant down a tunnel.")
	ant.position.y = 0.0

	# The pounce lands on the ring.
	empress.position = Vector3(400, 0, 0)
	ant.position = Vector3(415, 0, 0)
	ant.damage_taken = 0.0
	empress.begin_pounce()
	empress.tick(empress.windup)
	check(empress.state == Empress.State.LEAP and empress.ghost, "The Empress did not leap from her crouch.")
	empress.tick(Empress.LEAP_TIME)
	check(empress.state == Empress.State.LANDED and not empress.ghost and ant.damage_taken > 0.0, "Her pounce did not land on you.")

	# The molt: she cannot be brought below the floor before it, cannot be hurt during it, and leaves her skin.
	empress.health = empress.max_health * 0.52
	empress.take_damage(empress.max_health)
	check(is_equal_approx(empress.health, empress.max_health * Empress.MOLT_FLOOR) and empress.molt_due, "A big hit took her past her molt.")
	empress.tick(0.01)
	check(empress.state == Empress.State.MOLT, "She did not molt at half health.")
	before = empress.health
	empress.take_damage(50.0)
	check(empress.health == before, "She was hurt inside her old skin.")
	empress.tick(Empress.MOLT_SPLIT)
	var husk: Node3D = empress.husk
	check(husk != null and husk.get_parent() == scene and empress.model.adult and empress.model.wings.size() == 4, "Her skin did not split to leave a husk and the winged adult.")
	empress.tick(Empress.MOLT_TIME)
	check(empress.molted and empress.state == Empress.State.STALK, "The molt did not end in her winged half.")
	empress.take_damage(10.0)
	check(empress.health < empress.max_health * Empress.MOLT_FLOOR, "She could not be hurt after the molt.")

	# Winged: the flash blows you back, then she glides up and dives onto the ring.
	empress.position = Vector3(400, 0, 0)
	ant.position = Vector3(408, 0, 0)
	ant.velocity = Vector3.ZERO
	ant.damage_taken = 0.0
	empress.begin_flash()
	empress.tick(Empress.FLASH_SNAP)
	check(ant.velocity.x > 0.0, "The wing flash did not blow you back.")
	empress.tick(Empress.FLASH_TIME)
	check(empress.state == Empress.State.TAKEOFF and empress.ghost, "She did not take off after her flash.")
	empress.tick(Empress.TAKEOFF_TIME)
	empress.tick(Empress.GLIDE_TIME)
	check(empress.state == Empress.State.DIVE and empress.global_position.y > 1.0 and empress.ring.visible, "She did not glide in to dive under a ring.")
	empress.tick(Empress.DIVE_TIME)
	check(empress.state == Empress.State.LANDED and not empress.ghost and ant.damage_taken > 0.0, "Her dive did not land on you.")
	empress.queue_free()
	if is_instance_valid(husk):
		husk.queue_free()
	ant.attached = false
	ant.velocity = Vector3.ZERO
	await process_frame

# Plays out a dash just started on the ant until well after it stops, ticking the ant 60 times a second as the game does
# and drawing its body fps times a second. Gives how far the body ran on over its feet along the dash ("ahead") and back
# the other way ("back"), its furthest swivel ("swivel", left positive), how far any foot slid from where it stood once
# the ant had stopped ("slip", in the ant's own frame), how far any leg's femur came off its hip on the swaying body
# ("gap"), and whether the body ended exactly at rest.
func skid(skidder: MovementAnt, fps: float) -> Dictionary:
	var model := skidder.model
	var along := (skidder.basis.inverse() * skidder.dash_vec).normalized()
	var stood := []
	for leg: Dictionary in model.legs:
		stood.append(foot_tip(model, leg))
	var seen := {"ahead": 0.0, "back": 0.0, "swivel": 0.0, "slip": 0.0, "gap": 0.0}
	var ticks := 0
	for frame in int(2.5 * fps):
		while ticks < floori((frame + 1) * 60.0 / fps + 0.0001):
			skidder.tick(1.0 / 60.0)
			ticks += 1
		skidder.update_model(1.0 / fps)
		var run_on := (model.torso.transform * model.hub - model.hub).dot(along)
		seen["ahead"] = maxf(seen["ahead"], run_on)
		seen["back"] = minf(seen["back"], run_on)
		var swivel := model.torso.transform.basis.get_euler().y
		if absf(swivel) > absf(seen["swivel"]):
			seen["swivel"] = swivel
		for leg: Dictionary in model.legs:
			var hip: Vector3 = model.torso.transform * (leg["hip"] as Vector3)
			seen["gap"] = maxf(seen["gap"], (leg["femur"] as Node3D).transform.origin.distance_to(hip))   # legs stay on the body
		if ticks >= 60.0 * Ant.DASH_TIME:
			for i in model.legs.size():
				seen["slip"] = maxf(seen["slip"], foot_tip(model, model.legs[i]).distance_to(stood[i]))
	seen["settled"] = model.torso.transform == Transform3D.IDENTITY
	return seen

# Where a leg's foot touches the ground, in the ant's own frame.
func foot_tip(model: AntModel, leg: Dictionary) -> Vector3:
	var tarsus: Node3D = leg["tarsus"]
	return model.transform * (model.parts.transform * (tarsus.transform * Vector3(0, 0, -float(leg["ltar"]))))

# A dash ends in a skid: the feet stay planted while the body runs on over them and springs back past its rest, swivels
# to the side and back, then settles exactly where it sits, the same at any frame rate.
func check_dash_skid(scene: Node3D) -> void:
	var skidder := MovementAnt.new()
	scene.add_child(skidder)
	skidder.position = Vector3(-900, 0, 900)   # clear of anything a forward dash could hit
	skidder.rotation.y = PI * 0.5   # facing across the world: the follow-through works in the ant's own frame
	skidder.build_model()
	var swivels := []
	for key in [0, KEY_S, KEY_A, KEY_D]:
		skidder.velocity = Vector3.ZERO
		skidder.attached = true
		skidder.energy = 100.0
		if key != 0:
			set_key(key, true)
			await process_frame
		skidder.start_dash()
		if key != 0:
			set_key(key, false)
			await process_frame
		var seen := skid(skidder, 60.0)
		check(seen["ahead"] > 0.05 and seen["ahead"] < 0.2, "A dash did not carry the body on over its feet.")
		check(seen["back"] < -0.01 and seen["back"] > -seen["ahead"] * 0.6, "A dash's body did not spring back past its rest, less far.")
		check(absf(seen["swivel"]) > 0.2 and absf(seen["swivel"]) < 0.6, "A dash did not swivel the body to the side.")
		check(seen["slip"] < 0.01, "A dash's feet slid while the body swivelled over them.")
		check(seen["gap"] < 0.001, "A dash's legs came away from the swaying body.")
		check(seen["settled"], "A dash's follow-through did not settle back to rest.")
		swivels.append(seen["swivel"])
	check(swivels[0] * swivels[1] < 0.0, "Dashes without turning all swivelled the same way.")
	check(swivels[2] < 0.0 and swivels[3] > 0.0, "A side dodge did not swing its gaster out the way it went.")
	skidder.dash_swivel = -1.0
	skidder.look_yaw = -0.3   # turning right
	skidder.energy = 100.0
	skidder.start_dash()
	check(skid(skidder, 60.0)["swivel"] < 0.0, "A forward dash did not swivel the way the ant was turning.")
	skidder.look_yaw = 0.0
	var slow := {}
	for fps in [30.0, 144.0]:
		skidder.velocity = Vector3.ZERO
		skidder.energy = 100.0
		skidder.start_dash()
		var seen := skid(skidder, fps)
		if slow.is_empty():
			slow = seen
		else:
			check(absf(seen["ahead"] - slow["ahead"]) < seen["ahead"] * 0.1 and absf(absf(seen["swivel"]) - absf(slow["swivel"])) < absf(seen["swivel"]) * 0.1, "A dash's follow-through changed with the frame rate.")
	skidder.queue_free()
	await process_frame

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var ant := TestAnt.new()
	scene.add_child(ant)
	var spider := TestSpider.new()
	spider.ant = ant
	scene.add_child(spider)
	var grasshopper := TestGrasshopper.new()
	grasshopper.ant = ant
	scene.add_child(grasshopper)
	grasshopper.position = Vector3.ZERO
	ant.position = Vector3(3, 0, 0)
	grasshopper.think(0.1, ant.position - grasshopper.position, 3.0)
	check(grasshopper.hop == Grasshopper.Hop.CROUCH, "A startled grasshopper did not crouch before it leapt.")
	grasshopper.think(Grasshopper.CROUCH_TIME, ant.position - grasshopper.position, 3.0)
	grasshopper.think(0.1, ant.position - grasshopper.position, 3.0)
	grasshopper.animate(0.1)
	check(grasshopper.hop == Grasshopper.Hop.FLIGHT and grasshopper.last_goal.x < 0.0 and grasshopper.body_root.position.y > 0.0 and ant.damage_taken == 0.0, "A startled grasshopper did not leap harmlessly away.")
	grasshopper.hop = Grasshopper.Hop.NONE
	grasshopper.moving = true
	grasshopper.cur_speed = 1.0
	var first_foot: Vector3 = grasshopper.walking_legs[0]["foot"]
	grasshopper.animate(0.1)
	check(not (grasshopper.walking_legs[0]["foot"] as Vector3).is_equal_approx(first_foot), "Grasshopper walking legs did not step.")
	check(grasshopper.model.kind == "Grasshopper", "The grasshopper is not the sculpted grasshopper.")
	var standing_foot: Vector3 = grasshopper.walking_legs[0]["foot"]
	Crawler.DeathAnim.pose_legs(grasshopper, 1.0, 0.0, 0.0, 0.0)
	check(absf((grasshopper.walking_legs[0]["foot"] as Vector3).x) < absf(standing_foot.x) * 0.7, "A dead grasshopper's legs did not fold in.")
	var strider := TestWaterStrider.new()
	var water_cells := {}
	for x in 9:
		water_cells[Vector2i(x, 0)] = -1.0
	strider.ant = ant
	strider.water_manager = Water.new()
	scene.add_child(strider.water_manager)
	strider.water = {"cells": water_cells, "level0": 1.0, "level_now": 1.0}
	scene.add_child(strider)
	strider.position = Vector3(4, 1, 0)
	ant.position = Vector3(2, 1, 0)
	strider.tick(0.1)
	check(strider.position.x > 4.0 and is_equal_approx(strider.position.y, 1.03), "Water strider did not flee across the surface.")
	strider.water["level_now"] = 2.0
	strider.tick(0.1)
	check(is_equal_approx(strider.position.y, 2.03), "Water strider did not follow the water level.")
	strider.position.x = 8.0
	strider.heading = Vector2.RIGHT
	strider.startled = 1.0
	ant.position = Vector3(-20, 2, 0)
	strider.tick(0.1)
	check(strider.position.x <= 8.5, "Water strider left the water.")
	water_cells.erase(Vector2i(roundi(strider.position.x), 0))
	strider.tick(0.01)
	check(strider.visible and water_cells.has(Vector2i(roundi(strider.position.x), roundi(strider.position.z))), "Water strider did not find remaining water after its cell dried.")
	water_cells.clear()
	strider.tick(0.01)
	check(not strider.visible, "Water strider remained visible after its marsh dried.")
	water_cells[Vector2i(1, 0)] = -1.0
	strider.tick(0.01)
	check(strider.visible and roundi(strider.position.x) == 1, "Water strider did not return when water came back.")
	grasshopper.queue_free()
	strider.queue_free()
	await process_frame
	var terrain := PitTerrain.new()
	var pit_key := Vector2i.ZERO
	while terrain.antlion_site(pit_key) == Vector2.INF:
		pit_key.x += 1
		if pit_key.x > 100:
			check(false, "No deterministic antlion pit candidate was found.")
			break
	var pit := terrain.antlion_site(pit_key)
	check(pit == terrain.antlion_site(pit_key), "Antlion pit location was not deterministic.")
	check(is_equal_approx(terrain.ground_height(pit.x, pit.y), 50.0 - Terrain.ANTLION_DEPTH), "Antlion pit did not carve its center.")
	check(is_equal_approx(terrain.ground_height(pit.x + Terrain.ANTLION_RADIUS, pit.y), 50.0), "Antlion pit did not blend into the ground at its edge.")
	terrain.water_near = true
	check(terrain.antlion_site(pit_key) == Vector2.INF and is_equal_approx(terrain.ground_height(pit.x, pit.y), 50.0), "Antlion pit overlapped water.")
	terrain.water_near = false
	terrain.desert = false
	check(terrain.antlion_site(pit_key) == Vector2.INF, "Antlion pit appeared outside the desert.")

	var pill := PillBug.new()
	pill.ant = ant
	scene.add_child(pill)
	pill.think(0.1, Vector3.ZERO, 1.0)
	pill.animate(0.4)
	check(pill.curl > 0.6, "Pill bug did not curl when startled.")
	check(pill.plates[0].position.z > -0.75 and pill.plates[6].position.z < 0.75 and pill.underside.scale.z < 1.0, "Pill bug shell did not close around its body.")
	var old_health := pill.health
	pill.take_damage(10.0)
	check(is_equal_approx(pill.health, old_health - 5.0), "Curled pill bug did not reduce damage.")
	pill.queue_free()
	await process_frame
	start_hunt(spider, ant)
	check(spider.state == Spider.State.HUNT_CROUCH and spider.ring_was_shown and ant.damage_taken == 0.0, "Spider did not warn before pouncing.")
	var marked := spider.leap_to
	ant.position = Vector3(6, 0, 5)
	advance_pounce(spider, ant)
	check(spider.leap_to == marked and ant.damage_taken == 0.0, "Spider tracked or hit a player who left the marked spot.")
	check(spider.state == Spider.State.HUNT_RECOVER and not spider.ring_was_shown, "Spider did not enter recovery or clear its warning.")
	spider.hunt_pounce_step(Spider.HUNT_POUNCE_RECOVERY, 5.0)
	check(spider.state == Spider.State.CHASE and not spider.hunt_pounce_step(0.01, 6.0), "Spider failed to recover or ignored its cooldown.")

	start_hunt(spider, ant)
	advance_pounce(spider, ant)
	check(is_equal_approx(ant.damage_taken, Spider.HUNT_POUNCE_DAMAGE), "A successful pounce did not hit exactly once.")
	check(ant.last_source.is_equal_approx(spider.global_position), "Spider hit did not report its position.")
	spider.hunt_pounce_step(0.1, 0.0)
	check(is_equal_approx(ant.damage_taken, Spider.HUNT_POUNCE_DAMAGE), "A pounce hit again during recovery.")
	start_hunt(spider, ant)
	spider.movement_blocked = true
	advance_pounce(spider, ant)
	check(is_equal_approx(ant.damage_taken, Spider.HUNT_POUNCE_DAMAGE) and spider.state == Spider.State.HUNT_RECOVER, "Blocked pounce hit or failed to time out.")
	spider.movement_blocked = false
	start_hunt(spider, ant)
	spider.landing_clear = false
	spider.hunt_pounce_step(Spider.HUNT_POUNCE_WINDUP, 6.0)
	check(spider.state == Spider.State.CHASE and not spider.ring_was_shown, "An obstructed landing did not cancel the warning.")
	spider.landing_clear = true
	spider.climbing = true
	check(not spider.hunt_pounce_step(0.01, 6.0), "Spider pounced while climbing.")
	spider.climbing = false

	start_hunt(spider, ant)
	spider.stuck_time = 1.0
	spider.hunt_pounce_step(0.01, 6.0)
	check(spider.state == Spider.State.CHASE and not spider.ring_was_shown, "A web trap did not interrupt the pounce.")
	spider.stuck_time = 0.0
	start_hunt(spider, ant)
	spider.panic = true
	spider.tick(0.01)
	check(spider.state == Spider.State.CHASE and not spider.ring_was_shown, "Fire did not interrupt the pounce.")
	spider.panic = false
	start_hunt(spider, ant)
	spider.set_active(false)
	check(spider.state == Spider.State.CHASE and not spider.ring_was_shown, "Sheltering did not clear the pounce.")
	spider.set_active(true)
	start_hunt(spider, ant)
	spider.is_loaded = func(_point: Vector3) -> bool: return false
	spider.tick(0.01)
	check(spider.state == Spider.State.CHASE and not spider.ring_was_shown, "Unloaded terrain left a warning behind.")
	spider.is_loaded = Callable()

	var moving_spider := MovingSpider.new()
	moving_spider.ant = ant
	scene.add_child(moving_spider)
	moving_spider.position = Vector3.ZERO
	moving_spider.forward = Vector3.RIGHT
	moving_spider.state = Spider.State.CHASE
	moving_spider.hunt_pounce_cd = 0.0
	ant.position = Vector3(9, 0, 0)
	ant.damage_taken = 0.0
	moving_spider.hunt_pounce_step(0.01, 9.0)
	for i in 9:
		moving_spider.hunt_pounce_step(0.05, 9.0)
		moving_spider.animate(0.05)
	check(moving_spider.model.drop > 0.3 and ant.damage_taken == 0.0, "Spider did not visibly crouch before the pounce.")
	moving_spider.hunt_pounce_step(0.5, 9.0)
	moving_spider.hunt_pounce_step(0.1, 9.0)
	moving_spider.animate(0.1)
	check(moving_spider.body_root.position.y > 0.0 and moving_spider.model.air > 0.0, "Spider did not visibly lift off during the pounce.")
	for i in 45:
		if moving_spider.state != Spider.State.HUNT_POUNCE:
			break
		moving_spider.hunt_pounce_step(1.0 / 60.0, moving_spider.global_position.distance_to(ant.global_position))
		moving_spider.animate(1.0 / 60.0)
	check(is_equal_approx(ant.damage_taken, Spider.HUNT_POUNCE_DAMAGE), "Real movement failed to reach a stationary target at maximum pounce range.")
	check(moving_spider.state == Spider.State.HUNT_RECOVER and moving_spider.model.spread > 0.3, "Spider did not brace on landing.")
	var deepest_crouch := moving_spider.model.drop
	for i in 12:
		moving_spider.hunt_pounce_step(1.0 / 60.0, moving_spider.global_position.distance_to(ant.global_position))
		moving_spider.animate(1.0 / 60.0)
		deepest_crouch = maxf(deepest_crouch, moving_spider.model.drop)
	check(moving_spider.model.drop > 0.3 and moving_spider.model.position.y < -0.3, "Spider did not crouch visibly after landing.")
	check(deepest_crouch > 0.42, "Spider landing did not overshoot its recovery crouch.")
	for i in 70:
		moving_spider.hunt_pounce_step(1.0 / 60.0, moving_spider.global_position.distance_to(ant.global_position))
		moving_spider.animate(1.0 / 60.0)
	check(absf(moving_spider.model.drop) < 0.12, "Spider did not recover from its landing crouch.")

	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 4, 8)
	shape.shape = box
	wall.add_child(shape)
	scene.add_child(wall)
	wall.position = Vector3(3, 1, 0)
	await physics_frame
	moving_spider.position = Vector3.ZERO
	moving_spider.state = Spider.State.CHASE
	moving_spider.hunt_pounce_cd = 0.0
	check(not moving_spider.hunt_pounce_step(0.01, 9.0), "Spider started a pounce through a wall.")
	wall.queue_free()
	await process_frame

	var boss := TestSpider.new()
	boss.is_boss = true
	boss.ant = ant
	scene.add_child(boss)
	boss.start_pounce(ant.global_position)
	boss.boss_think(0.1, ant.global_position - boss.global_position, 6.0)
	boss.cancel_hunt_pounce()
	check(boss.state == Spider.State.CROUCH and boss.ring_was_shown, "Regular pounce cleanup changed the boss move.")

	var centipede := TestCentipede.new()
	centipede.ant = ant
	scene.add_child(centipede)
	ant.position = Vector3.ZERO
	centipede.position = Vector3(3.0, 0, 0)
	centipede.state = Centipede.State.CHASE
	centipede.bite_cd = 0.0
	for i in 12:
		centipede.animate(1.0 / 60.0)
	check(centipede.body_root.rotation.x < -0.15, "A nearby centipede did not raise its front before entering bite range.")
	centipede.position = Vector3(12, 0, 0)
	for i in 30:
		centipede.animate(1.0 / 60.0)
	check(absf(centipede.body_root.rotation.x) < 0.02, "The centipede warning did not clear when it moved away.")
	centipede.position = Vector3(1, 0, 0)
	ant.position = Vector3.ZERO
	ant.damage_taken = 0.0
	centipede.state = Centipede.State.ATTACK
	centipede.think(0.01, -centipede.position, 1.0)
	check(centipede.state == Centipede.State.BITE_WINDUP and centipede.bite_warning.visible and ant.damage_taken == 0.0, "Centipede bite did not give a visible warning before damage.")
	centipede.think(Centipede.BITE_WINDUP_TIME - Centipede.BITE_DODGE_CUE + 0.01, -centipede.position, 1.0)
	check(centipede.bite_warning.modulate == Color("ff5948") and ant.damage_taken == 0.0, "Centipede did not signal the dodge timing before its bite.")
	centipede.think(Centipede.BITE_DODGE_CUE, -centipede.position, 1.0)
	check(is_equal_approx(ant.damage_taken, Centipede.BITE_DAMAGE) and ant.poison_time == Centipede.POISON_SECONDS and ant.poison_dps == Centipede.POISON_DPS, "Centipede bite or poison changed.")
	check(centipede.state == Centipede.State.HIT_AND_RUN and not centipede.bite_warning.visible, "Centipede did not clear its warning and retreat after biting.")
	centipede.think(0.1, -centipede.position, 1.0)
	check(centipede.last_goal.x > centipede.position.x, "Centipede did not retreat away from the ant.")
	centipede.think(Centipede.HIT_RUN_TIME, -centipede.position, 1.0)
	check(centipede.state == Centipede.State.CHASE, "A blocked retreat did not time out.")
	ant.poison_time = 0.0
	ant.poison_dps = 0.0
	ant.damage_taken = 0.0
	centipede.state = Centipede.State.ATTACK
	centipede.bite_cd = 0.0
	centipede.think(0.01, -centipede.position, 1.0)
	ant.invuln = 0.2
	centipede.think(Centipede.BITE_WINDUP_TIME, -centipede.position, 1.0)
	check(ant.damage_taken == 0.0 and ant.poison_time == 0.0, "A dodged centipede bite still poisoned the ant.")
	ant.invuln = 0.0
	centipede.state = Centipede.State.ATTACK
	centipede.bite_cd = 0.0
	centipede.think(0.01, -centipede.position, 1.0)
	centipede.think(0.1, Vector3(20, 0, 0), 20.0)
	check(centipede.state == Centipede.State.CHASE and not centipede.bite_warning.visible and ant.damage_taken == 0.0, "Escaping bite range did not cancel the warning and bite.")
	centipede.state = Centipede.State.ATTACK
	centipede.think(0.01, -centipede.position, 1.0)
	centipede.is_loaded = func(_position: Vector3) -> bool: return false
	centipede.tick(0.1)
	check(centipede.state == Centipede.State.CHASE and not centipede.bite_warning.visible, "Interrupted centipede left a stale bite warning.")
	centipede.is_loaded = Callable()

	var queen := TestQueen.new()
	scene.add_child(queen)
	start_hunt(spider, ant)
	spider.raid_queen = queen
	spider.raid_path = [Vector3.ZERO]
	spider.raid_fighting = true
	ant.position = Vector3(30, 0, 0)
	spider.tick(0.01)
	check(not spider.raid_fighting and not spider.ring_was_shown and queen.damage_taken > 0.0, "Spider did not cancel its warning and return to the queen objective.")
	queen.damage_taken = 0.0
	centipede.position = Vector3(1, 0, 0)
	centipede.raid_queen = queen
	centipede.raid_path = [Vector3(1, 0, 0), Vector3.ZERO]
	centipede.raid_fighting = true
	centipede.state = Centipede.State.HIT_AND_RUN
	var resumed := centipede.raid_step(0.01, Creature.RAID_DISENGAGE + 1.0)
	check(resumed and not centipede.raid_fighting and centipede.state == Centipede.State.CHASE and queen.damage_taken > 0.0, "Retreat prevented the raider returning to its queen objective.")
	var elder := TestCentipede.new()
	elder.is_boss = true
	elder.ant = ant
	scene.add_child(elder)
	ant.position = Vector3.ZERO
	elder.position = Vector3(1, 0, 0)
	elder.state = Centipede.State.ATTACK
	elder.think(0.01, -elder.position, 1.0)
	check(elder.state == Centipede.State.BITE_WINDUP and elder.bite_warning.visible, "Elder bite did not show a warning.")
	elder.think(Centipede.BITE_WINDUP_TIME, -elder.position, 1.0)
	check(elder.state == Centipede.State.ATTACK, "Regular hit-and-run behavior changed the boss bite.")

	var game := TestMain.new()
	scene.add_child(game)
	game.ant = ant
	var arcs := VitalArcs.new()
	arcs.ant = ant
	scene.add_child(arcs)
	arcs._process(0.0)
	check(arcs.bite_warning == 0, "Bite HUD warning appeared without a bite.")
	centipede.bite_cd = 0.0
	centipede.state = Centipede.State.ATTACK
	centipede.think(0.01, -centipede.position, 1.0)
	arcs._process(0.0)
	check(arcs.bite_kind == "CENTIPEDE" and arcs.bite_warning == 1 and is_equal_approx(arcs.bite_remaining, 1.0), "A regular centipede bite did not show a full HUD countdown.")
	centipede.think(Centipede.BITE_WINDUP_TIME * 0.5, -centipede.position, 1.0)
	arcs._process(0.0)
	check(is_equal_approx(arcs.bite_remaining, 0.5), "The centipede countdown did not track the bite.")
	centipede.think(Centipede.BITE_WINDUP_TIME * 0.5 - Centipede.BITE_DODGE_CUE + 0.01, -centipede.position, 1.0)
	arcs._process(0.0)
	check(arcs.bite_warning == 2, "The HUD did not show the centipede's dodge cue.")
	centipede.think(Centipede.BITE_DODGE_CUE, -centipede.position, 1.0)
	arcs._process(0.0)
	check(arcs.bite_warning == 0 and is_zero_approx(arcs.bite_remaining), "The HUD countdown remained after the centipede bite.")
	elder.bite_cd = 0.0
	elder.think(0.01, -elder.position, 1.0)
	arcs._process(0.0)
	check(arcs.bite_kind == "CENTIPEDE" and arcs.bite_warning == 1, "The Elder's bite did not show a HUD warning.")
	centipede.bite_cd = 0.0
	centipede.state = Centipede.State.ATTACK
	centipede.think(0.01, -centipede.position, 1.0)
	centipede.think(Centipede.BITE_WINDUP_TIME - Centipede.BITE_DODGE_CUE + 0.01, -centipede.position, 1.0)
	arcs._process(0.0)
	check(arcs.bite_warning == 2 and is_equal_approx(arcs.bite_remaining, (Centipede.BITE_DODGE_CUE - 0.01) / Centipede.BITE_WINDUP_TIME), "The HUD countdown did not prioritize the next bite.")
	centipede.think(0.1, Vector3(20, 0, 0), 20.0)
	elder.think(0.1, Vector3(20, 0, 0), 20.0)
	arcs._process(0.0)
	check(arcs.bite_warning == 0, "The HUD warning remained after the bite was cancelled.")

	var biter := TestSpider.new()
	biter.ant = ant
	scene.add_child(biter)
	biter.position = Vector3(100, 0, 0)
	ant.position = Vector3(101, 0, 0)
	ant.damage_taken = 0.0
	biter.state = Spider.State.ATTACK
	biter.bite_cd = 0.0
	biter.tick(0.01)
	arcs._process(0.0)
	check(biter.state == Spider.State.BITE_WINDUP and ant.damage_taken == 0.0 and arcs.bite_kind == "SPIDER" and is_equal_approx(arcs.bite_remaining, 1.0), "Spider bite did not start a full countdown before dealing damage.")
	biter.tick(Spider.BITE_WINDUP_TIME * 0.5)
	arcs._process(0.0)
	check(arcs.bite_warning == 1 and is_equal_approx(arcs.bite_remaining, 0.5), "Spider bite countdown did not track the windup.")
	centipede.position = biter.position
	centipede.state = Centipede.State.ATTACK
	centipede.bite_cd = 0.0
	centipede.think(0.01, Vector3.RIGHT, 1.0)
	centipede.think(0.6, Vector3.RIGHT, 1.0)
	arcs._process(0.0)
	check(arcs.bite_kind == "CENTIPEDE" and arcs.bite_warning == 2, "Overlapping bite warnings did not prioritize the first impact.")
	centipede.think(0.1, Vector3(20, 0, 0), 20.0)
	centipede.position = Vector3.ZERO
	biter.tick(Spider.BITE_WINDUP_TIME * 0.5 - Spider.BITE_DODGE_CUE + 0.01)
	arcs._process(0.0)
	check(arcs.bite_kind == "SPIDER" and arcs.bite_warning == 2 and ant.damage_taken == 0.0, "Spider did not show its dodge cue before the bite.")
	ant.invuln = 0.3
	biter.tick(Spider.BITE_DODGE_CUE)
	arcs._process(0.0)
	check(ant.damage_taken == 0.0 and arcs.bite_warning == 0 and biter.state == Spider.State.ATTACK, "A dodged spider bite dealt damage or left a warning.")
	ant.invuln = 0.0
	biter.bite_cd = 0.0
	biter.tick(0.01)
	biter.tick(Spider.BITE_WINDUP_TIME)
	check(is_equal_approx(ant.damage_taken, Spider.BITE_DAMAGE) and ant.last_source.is_equal_approx(biter.global_position), "Spider bite damage or source changed.")
	biter.tick(0.1)
	check(biter.state == Spider.State.ATTACK, "Spider started its next bite warning too early.")
	biter.tick(0.11)
	check(biter.state == Spider.State.BITE_WINDUP, "Spider did not preserve its bite cadence after the warning.")
	biter.cancel_bite()
	biter.bite_cd = 0.0
	biter.state = Spider.State.ATTACK
	biter.tick(0.01)
	ant.position = Vector3(120, 0, 0)
	biter.tick(0.1)
	arcs._process(0.0)
	check(biter.state == Spider.State.CHASE and arcs.bite_warning == 0, "Leaving bite range did not cancel the spider warning.")
	ant.position = Vector3(101, 0, 0)
	biter.state = Spider.State.ATTACK
	biter.tick(0.01)
	biter.panic = true
	biter.tick(0.1)
	arcs._process(0.0)
	check(biter.state == Spider.State.CHASE and arcs.bite_warning == 0, "Fire did not interrupt the spider bite.")
	biter.panic = false
	biter.state = Spider.State.ATTACK
	biter.tick(0.01)
	biter.is_loaded = func(_point: Vector3) -> bool: return false
	biter.tick(0.1)
	check(biter.state == Spider.State.CHASE, "Unloaded terrain did not cancel the spider bite.")
	biter.is_loaded = Callable()
	boss.position = Vector3(100, 0, 0)
	boss.state = Spider.State.ATTACK
	boss.bite_cd = 0.0
	boss.tick(0.01)
	arcs._process(0.0)
	check(boss.state == Spider.State.BITE_WINDUP and arcs.bite_kind == "SPIDER", "The Broodmother bite did not show a countdown.")
	boss.tick(Spider.BITE_WINDUP_TIME)
	check(boss.state == Spider.State.ATTACK, "The Broodmother bite did not complete after its warning.")
	for kind in [BiomeHunter.Kind.PSEUDOSCORPION, BiomeHunter.Kind.MANTIS]:
		var hunter := TestBiomeHunter.new()
		hunter.kind = kind
		hunter.ant = ant
		scene.add_child(hunter)
		hunter.position = Vector3(200, 0, 0)
		ant.position = Vector3(201, 0, 0)
		ant.damage_taken = 0.0
		hunter.moving = true
		hunter.cur_speed = 2.0
		var hunter_foot: Vector3 = hunter.legs[0]["foot"]
		hunter.animate(0.1)
		check(not (hunter.legs[0]["foot"] as Vector3).is_equal_approx(hunter_foot), "Biome predator walking legs did not step.")
		if kind == BiomeHunter.Kind.MANTIS:
			check(hunter.mantis_model.kind == "GreenMantis", "The savanna mantis is not a green praying mantis.")
		hunter.state = BiomeHunter.State.CHASE
		hunter.think(0.01, Vector3.RIGHT, 1.0)
		arcs._process(0.0)
		var expected := "MANTIS" if kind == BiomeHunter.Kind.MANTIS else "PINCER"
		check(hunter.state == BiomeHunter.State.WINDUP and arcs.bite_kind == expected and ant.damage_taken == 0.0, "Biome predator did not warn before striking.")
		if kind == BiomeHunter.Kind.PSEUDOSCORPION:
			hunter.animate(0.5)
			check(hunter.pincer_model.kind == "Pseudoscorpion" and absf(hunter.pincer_model.fingers[0].rotation.y) > 0.2,
				"The pseudoscorpion did not open its claws as it threatened.")
		ant.invuln = 0.3
		finish_strike(hunter)
		check(is_zero_approx(ant.damage_taken) and hunter.state == BiomeHunter.State.RECOVER, "Dodging a biome predator strike failed.")
		ant.invuln = 0.0
		hunter.state = BiomeHunter.State.CHASE
		hunter.think(0.01, Vector3.RIGHT, 1.0)
		finish_strike(hunter)
		check(ant.damage_taken > 0.0, "Biome predator strike did not deal damage.")
		hunter.state = BiomeHunter.State.WINDUP
		hunter.windup = 0.5
		hunter.is_loaded = func(_point: Vector3) -> bool: return false
		hunter.tick(0.1)
		arcs._process(0.0)
		check(hunter.state == BiomeHunter.State.IDLE and arcs.bite_kind != expected, "Unloading did not cancel a biome predator warning.")
		var standing: Vector3 = hunter.legs[0]["foot"]
		Crawler.DeathAnim.pose_legs(hunter, 1.0, 0.0, 0.0, 0.0)
		check(absf((hunter.legs[0]["foot"] as Vector3).x) < absf(standing.x) * 0.7, "A dead biome predator's legs did not fold in.")
		hunter.queue_free()
		await process_frame
	await check_empress(scene, ant, arcs)
	var antlion := TestAntlion.new()
	antlion.ant = ant
	scene.add_child(antlion)
	antlion.position = Vector3(300, 0, 0)
	ant.position = Vector3(303, 0, 0)
	ant.attached = true
	ant.sand_pull = Vector3.ZERO
	antlion.tick(0.01)
	check(ant.sand_pull.x < 0.0 and antlion.state == Antlion.State.WAIT, "Antlion pit did not pull the ant toward its center.")
	ant.position = Vector3(301, 0, 0)
	ant.damage_taken = 0.0
	antlion.tick(0.01)
	arcs._process(0.0)
	check(antlion.state == Antlion.State.WINDUP and arcs.bite_kind == "ANTLION" and ant.damage_taken == 0.0, "Antlion did not warn before its bite.")
	ant.invuln = 0.3
	antlion.tick(Antlion.WINDUP_TIME)
	check(is_zero_approx(ant.damage_taken) and antlion.state == Antlion.State.RECOVER, "A dodged antlion bite dealt damage.")
	ant.invuln = 0.0
	antlion.state = Antlion.State.WINDUP
	antlion.windup = 0.2
	antlion.is_loaded = func(_point: Vector3) -> bool: return false
	antlion.tick(0.1)
	arcs._process(0.0)
	check(antlion.state == Antlion.State.WAIT and arcs.bite_kind != "ANTLION", "Unloading did not cancel the antlion warning.")
	ant.attached = false
	ant.sand_pull = Vector3.ZERO
	antlion.queue_free()
	await process_frame
	terrain.desert = true
	game.terrain = terrain
	game.stream.m = game
	game.pop.m = game
	game.content.m = game
	game.content.terrain = terrain
	game.rival.site = Vector3(10000, 0, 10000)
	game.content.region_antlion({"key": pit_key})
	var pit_holder := game.stream.region_node(pit_key)
	var spawned_lion: Antlion
	if pit_holder.get_child_count() == 1:
		spawned_lion = pit_holder.get_child(0) as Antlion
	check(spawned_lion != null, "Desert pit did not spawn its antlion.")
	if spawned_lion != null:
		check(is_equal_approx(spawned_lion.position.x, pit.x) and is_equal_approx(spawned_lion.position.z, pit.y) and is_equal_approx(spawned_lion.position.y, terrain.ground_height(pit.x, pit.y) + 0.1) and spawned_lion.loot_kind() == "", "Antlion spawn did not match its pit or dropped desert food.")
	terrain.desert = false
	game.content.region_antlion({"key": pit_key})
	check(pit_holder.get_child_count() == 1, "Antlion spawned outside the desert.")
	pit_holder.queue_free()
	await process_frame
	game.pop.spawn_boss("mantis", Vector3(600, 0, 600))
	var boss_holder := game.stream.region_node(game.stream.region_key(600.0, 600.0))
	var savanna_boss: Creature = boss_holder.get_child(0) as Creature if boss_holder.get_child_count() == 1 else null
	check(savanna_boss != null and savanna_boss.is_boss and savanna_boss.boss_name == "Orchid Empress" and is_equal_approx(savanna_boss.size, Empress.BOSS_SIZE) and savanna_boss.active, "The savanna boss did not spawn as the Orchid Empress.")
	if savanna_boss != null:
		var messages_before := game.messages
		savanna_boss.emit_signal("molting", savanna_boss)
		check(game.messages == messages_before + 1, "The Orchid Empress's molt was not announced.")
		game.messages = messages_before
		# Walk off mid-fight: once its region sleeps, the boss keeps going while you are near, and finishes a move.
		boss_holder.process_mode = Node.PROCESS_MODE_DISABLED
		game.pop.keep_awake(savanna_boss, 50.0)
		check(savanna_boss.can_process(), "A boss you were fighting froze when its region went to sleep.")
		game.pop.keep_awake(savanna_boss, 200.0)
		check(not savanna_boss.can_process(), "A boss far away kept running after its region went to sleep.")
		savanna_boss.set_ring(savanna_boss.global_position, 3.0, true)
		game.pop.keep_awake(savanna_boss, 115.0)
		check(savanna_boss.can_process(), "A boss froze in the middle of a move as you walked off.")
		savanna_boss.set_ring(savanna_boss.global_position, 1.0, false)
	var asleep := Node3D.new()
	asleep.process_mode = Node.PROCESS_MODE_DISABLED
	scene.add_child(asleep)
	for thrown: Node in [WebShot.new(), WebPatch.new(), PoisonShot.new(), PoisonPuddle.new(), RockChunk.new()]:
		check(thrown.process_mode == Node.PROCESS_MODE_PAUSABLE, "A boss's projectile would hang in the air where its region was asleep.")
		thrown.free()
	Effects.dust(asleep, Vector3.ZERO)
	check(asleep.get_child_count() == 1 and asleep.get_child(0).can_process(), "A burst of dust hung in the air where its region was asleep.")
	asleep.queue_free()
	boss_holder.queue_free()
	await process_frame
	var test_content := TestContent.new()
	test_content.m = game
	test_content.terrain = terrain
	for biome in [Main.PLAINS, Main.FOREST, Main.HIGHLANDS, Main.SAVANNA]:
		terrain.test_biome = biome
		var found := false
		for i in range(10, 200):
			var wildlife_key := Vector2i(i, biome)
			test_content.region_biome_wildlife({"key": wildlife_key})
			if not game.stream.region_nodes.has(wildlife_key):
				continue
			var holder: Node3D = game.stream.region_nodes[wildlife_key]
			var animal := holder.get_child(0)
			found = (biome == Main.PLAINS and animal is Grasshopper) or (biome == Main.FOREST and animal is PillBug) or (biome == Main.HIGHLANDS and animal is BiomeHunter and animal.kind == BiomeHunter.Kind.PSEUDOSCORPION) or (biome == Main.SAVANNA and animal is BiomeHunter and animal.kind == BiomeHunter.Kind.MANTIS)
			holder.queue_free()
			game.stream.region_nodes.erase(wildlife_key)
			break
		check(found, "Biome wildlife was not placed in its expected biome.")
	terrain.test_biome = Main.TUNDRA
	for i in range(10, 200):
		var tundra_key := Vector2i(i, Main.TUNDRA)
		test_content.region_biome_wildlife({"key": tundra_key})
		check(not game.stream.region_nodes.has(tundra_key), "Region wildlife created a second tundra swarm.")
	test_content.free()
	await process_frame
	ant.position = Vector3.ZERO
	ant.damage_taken = 0.0
	var victim := FeedbackTarget.new()
	scene.add_child(victim)
	ant.damage_creature(victim, 5.0)
	check(is_equal_approx(victim.health, 25.0) and arcs.hit_mark > 0.0 and is_zero_approx(arcs.defeat_mark), "A damaging hit did not show ordinary crosshair confirmation.")
	arcs._process(VitalArcs.HIT_MARK_TIME + 0.01)
	check(is_zero_approx(arcs.hit_mark), "The hit confirmation did not fade.")
	victim.immune = true
	ant.damage_creature(victim, 5.0)
	check(is_zero_approx(arcs.hit_mark), "An immune target falsely showed a damaging hit.")
	victim.immune = false
	ant.damage_creature(victim, 0.0)
	check(is_zero_approx(arcs.hit_mark), "Zero damage falsely showed a hit.")
	ant.position = Vector3.ZERO
	ant.dash_vec = Vector3.FORWARD
	victim.position = Vector3.FORWARD * 0.9
	Registry.clear_all()
	Registry.add(victim, "creatures")
	ant.dash_hit.clear()
	ant.dash_strike()
	check(victim.health < 25.0 and arcs.hit_mark > 0.0, "A forward dash did not confirm a successful hit.")
	arcs._process(VitalArcs.HIT_MARK_TIME + 0.01)
	victim.immune = true
	ant.dash_hit.clear()
	ant.dash_strike()
	check(is_zero_approx(arcs.hit_mark), "A dash against an immune target falsely showed a hit.")
	victim.immune = false
	victim.health = 2.0
	ant.damage_creature(victim, 5.0)
	check(is_zero_approx(arcs.hit_mark) and arcs.defeat_mark > 0.0, "A finishing blow did not show defeat confirmation.")
	var other := FeedbackTarget.new()
	scene.add_child(other)
	ant.damage_creature(other, 1.0)
	check(arcs.defeat_mark > 0.0 and arcs.hit_mark > 0.0, "A later hit erased the defeat confirmation.")
	arcs._process(VitalArcs.HIT_MARK_TIME + 0.01)
	check(is_zero_approx(arcs.hit_mark) and arcs.defeat_mark > 0.0, "The defeat confirmation did not outlast an ordinary hit.")
	arcs._process(VitalArcs.DEFEAT_MARK_TIME)
	check(is_zero_approx(arcs.defeat_mark), "The defeat confirmation did not fade.")
	ant.damage_creature(victim, 5.0)
	check(is_zero_approx(arcs.hit_mark) and is_zero_approx(arcs.defeat_mark), "An already defeated target falsely showed confirmation.")
	Registry.remove(victim, "creatures")

	var directional_ant := DirectionalAnt.new()
	scene.add_child(directional_ant)
	var camera := Camera3D.new()
	directional_ant.add_child(camera)
	directional_ant.camera = camera
	var direction_hud := VitalArcs.new()
	direction_hud.ant = directional_ant
	scene.add_child(direction_hud)
	direction_hud._process(0.0)
	check(direction_hud.damage_screen_direction(Vector3.FORWARD).is_equal_approx(Vector2.UP), "Front damage was not shown above the crosshair.")
	check(direction_hud.damage_screen_direction(Vector3.BACK).is_equal_approx(Vector2.DOWN), "Rear damage was not shown below the crosshair.")
	check(direction_hud.damage_screen_direction(Vector3.RIGHT).is_equal_approx(Vector2.RIGHT), "Right-side damage was not shown on the right.")
	check(direction_hud.damage_screen_direction(Vector3.LEFT).is_equal_approx(Vector2.LEFT), "Left-side damage was not shown on the left.")
	camera.rotation.y = PI * 0.5
	check(direction_hud.damage_screen_direction(Vector3.LEFT).is_equal_approx(Vector2.UP), "Damage direction did not follow the camera.")
	camera.rotation = Vector3.ZERO
	directional_ant.rotation.z = -PI * 0.5
	check(direction_hud.damage_screen_direction(Vector3.FORWARD).is_equal_approx(Vector2.UP), "Forward damage was wrong while climbing a wall.")
	check(direction_hud.damage_screen_direction(Vector3.DOWN).is_equal_approx(Vector2.RIGHT), "Side damage was wrong while climbing a wall.")
	directional_ant.rotation = Vector3.ZERO
	camera.rotation.x = -PI * 0.5
	check(direction_hud.damage_screen_direction(Vector3.FORWARD).is_equal_approx(Vector2.UP), "Damage direction failed while looking straight down.")
	camera.rotation = Vector3.ZERO
	directional_ant.take_damage(2.0, Vector3.FORWARD * 4.0)
	check(direction_hud.damage_marks.size() == 1, "Incoming damage did not show a direction.")
	directional_ant.take_damage(2.0, Vector3.FORWARD * 6.0)
	check(direction_hud.damage_marks.size() == 1, "Repeated damage from one direction created duplicate markers.")
	directional_ant.take_damage(2.0, Vector3.RIGHT * 4.0)
	check(direction_hud.damage_marks.size() == 2, "Damage from different directions did not show separate markers.")
	direction_hud._process(VitalArcs.DAMAGE_MARK_TIME + 0.01)
	check(direction_hud.damage_marks.is_empty(), "Damage direction did not fade.")
	directional_ant.invuln = 1.0
	directional_ant.take_damage(2.0, Vector3.LEFT)
	check(direction_hud.damage_marks.is_empty(), "Dodged damage falsely showed a direction.")
	directional_ant.invuln = 0.0
	directional_ant.take_damage(0.0, Vector3.LEFT)
	directional_ant.take_damage(2.0)
	check(direction_hud.damage_marks.is_empty(), "Zero or source-free damage showed a direction.")
	directional_ant.take_damage(200.0, Vector3.LEFT)
	directional_ant.finish_dying()   # (the death plays out over DEATH_TIME in play)
	check(direction_hud.damage_marks.is_empty(), "Damage direction persisted after respawn.")
	check(is_zero_approx(direction_hud.dodge_protection()), "Dodge feedback appeared without protection.")
	directional_ant.start_dash()
	check(directional_ant.dash_forward and is_zero_approx(direction_hud.dodge_protection()), "A forward dash falsely showed dodge protection.")
	for key in [KEY_A, KEY_D, KEY_S]:
		directional_ant.invuln = 0.0
		set_key(key, true)
		await process_frame
		directional_ant.start_dash()
		set_key(key, false)
		await process_frame
		check(not directional_ant.dash_forward and is_equal_approx(direction_hud.dodge_protection(), 1.0), "A side or back dodge did not show its protection window.")
		directional_ant.invuln = Ant.EVADE_TIME * 0.5
		check(is_equal_approx(direction_hud.dodge_protection(), 0.5), "Dodge feedback did not track the remaining protection.")
		directional_ant.invuln = 0.0
		check(is_zero_approx(direction_hud.dodge_protection()), "Dodge feedback continued after protection ended.")

	var mover := MovementAnt.new()
	scene.add_child(mover)
	var priority_ant := Ant.new()
	scene.add_child(priority_ant)
	check(priority_ant.process_physics_priority < elder.process_physics_priority, "The ant does not process dodge input before enemy attacks.")
	priority_ant.queue_free()
	await process_frame
	elder.ant = mover
	mover.attached = true
	set_key(KEY_S, true)
	await process_frame
	mover.start_dash()
	set_key(KEY_S, false)
	await process_frame
	elder.state = Centipede.State.BITE_WINDUP
	elder.bite_windup = Centipede.BITE_DODGE_CUE
	for i in 15:
		mover.tick(1.0 / 60.0)
		elder.think(1.0 / 60.0, Vector3.RIGHT, 1.0)
	elder.think(0.001, Vector3.RIGHT, 1.0)
	check(is_equal_approx(mover.health, Ant.MAX_HEALTH) and is_zero_approx(mover.poison_time), "A dodge started on the Elder's cue failed to prevent damage or poison.")
	elder.erupt_point = mover.global_position
	var velocity_before_erupt := mover.velocity
	elder.erupt()
	check(is_equal_approx(mover.health, Ant.MAX_HEALTH) and is_zero_approx(mover.poison_time) and mover.velocity.is_equal_approx(velocity_before_erupt), "A dodged eruption still caused damage, poison or knockback.")
	for i in 14:
		mover.tick(1.0 / 60.0)
	elder.state = Centipede.State.BITE_WINDUP
	elder.bite_windup = 0.01
	elder.think(0.02, Vector3.RIGHT, 1.0)
	check(mover.health < Ant.MAX_HEALTH and mover.poison_time > 0.0, "A bite after dodge protection expired did not hit and poison.")
	mover.poison_time = 0.0
	mover.poison_dps = 0.0
	elder.ant = ant
	for key in [0, KEY_A, KEY_S]:
		mover.velocity = Vector3.ZERO
		mover.momentum = 0.0
		mover.attached = true
		mover.energy = 100.0
		if key != 0:
			set_key(key, true)
			await process_frame
		mover.start_dash()
		if key != 0:
			set_key(key, false)
			await process_frame
		var distance := 0.0
		var peak := 0.0
		var late_speed := INF
		for i in 15:
			mover.tick(1.0 / 60.0)
			var dash_speed := mover.velocity.dot(mover.dash_vec)
			distance += dash_speed / 60.0
			peak = maxf(peak, dash_speed)
			if i >= 8:
				check(dash_speed <= late_speed + 0.001, "Dash did not slow smoothly toward its end.")
				late_speed = dash_speed
		check(peak > 25.0 and peak < 35.0 and distance > 3.0 and distance < 5.0, "Dash speed or distance was not reduced as intended.")
		check(absf(late_speed) < 0.01, "A stationary dash did not ease to a stop.")
		mover.tick(1.0 / 60.0)
		check(absf(mover.velocity.dot(mover.dash_vec)) < 0.01, "A stationary dash jolted after ending.")

	set_key(KEY_W, true)
	await process_frame
	mover.attached = true
	mover.momentum = 0.0
	mover.start_dash()
	for i in 15:
		mover.tick(1.0 / 60.0)
	var exit_speed := mover.velocity.dot(mover.dash_vec)
	mover.tick(1.0 / 60.0)
	check(exit_speed > Ant.SPEED and absf(exit_speed - mover.velocity.dot(mover.dash_vec)) < 1.0, "Forward dash did not ease into its carried running speed.")
	set_key(KEY_A, true)
	await process_frame
	mover.attached = true
	mover.momentum = 4.0
	mover.start_dash()
	set_key(KEY_A, false)
	await process_frame
	for i in 15:
		mover.tick(1.0 / 60.0)
	var side_exit := mover.velocity
	check(mover.mom_dir.is_equal_approx(-mover.basis.z), "Side dodge redirected forward momentum.")
	mover.tick(1.0 / 60.0)
	check(side_exit.distance_to(mover.velocity) < 1.0 and side_exit.z < -5.0 and absf(side_exit.x) < 0.01, "Side dodge did not ease back into forward movement.")
	set_key(KEY_W, false)
	await process_frame
	mover.momentum = 0.0
	mover.velocity = Vector3.ZERO
	mover.attached = true
	mover.ground_available = false
	mover.start_dash()
	for i in 15:
		mover.tick(1.0 / 60.0)
	check(absf(mover.velocity.dot(mover.dash_vec)) < 0.01, "A dash off an edge did not ease out.")
	mover.ground_available = true
	mover.rotation.z = -PI * 0.5
	mover.attached = true
	mover.velocity = Vector3.ZERO
	mover.start_dash()
	for i in 15:
		mover.tick(1.0 / 60.0)
	check(absf(mover.velocity.dot(mover.dash_vec)) < 0.01, "A wall dash did not ease out along the surface.")
	await check_dash_skid(scene)
	var abilities := Abilities.new()
	abilities.setup(game)
	ant.acid_max = 70.0
	ant.acid = 10.0
	check(is_equal_approx(abilities.use_acid(0.2, true), 0.2) and is_equal_approx(ant.acid, 5.0), "A controlled acid burst did not use the expected fuel.")
	abilities.use_acid(0.5, false)
	check(is_equal_approx(ant.acid, 11.0), "Stopping before empty did not immediately recharge acid.")
	ant.acid = 5.0
	check(is_equal_approx(abilities.use_acid(0.3, true), 0.2) and ant.acid_locked and ant.acid == 0.0, "The last acid gave extra spray time or failed to lock.")
	check(game.messages == 1, "Running dry did not notify the player.")
	abilities.use_acid(0.65, true)
	check(is_zero_approx(ant.acid), "An empty tank recharged before the recovery delay.")
	abilities.use_acid(0.5, true)
	check(is_equal_approx(ant.acid, 6.0) and ant.acid_locked, "An empty tank did not recharge after its delay.")
	abilities.use_acid(1.0, true)
	check(is_equal_approx(ant.acid, 18.0) and ant.acid_locked, "The tank restarted below the threshold.")
	abilities.use_acid(0.2, true)
	check(ant.acid >= Abilities.ACID_RESTART and ant.acid_locked, "The tank did not continue recovering while held.")
	check(abilities.use_acid(0.1, true) > 0.0 and not ant.acid_locked, "The tank did not restart after recovering.")
	ant.acid = 5.0
	ant.acid_locked = false
	var sprayed := 0.0
	for i in 30:
		sprayed += abilities.use_acid(1.0 / 60.0, true)
		if ant.acid_locked:
			break
	check(is_equal_approx(sprayed, 0.2) and ant.acid_locked, "Fine-frame acid use produced the wrong amount of spray.")

	Registry.clear_all()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	scene.free()
	if error != "":
		printerr("[hunter-combat-test] FAIL: " + error)
		quit(1)
	else:
		print("[hunter-combat-test] PASS")
		quit(0)

# Runs a biome predator's attack to the end: the wind-up, then for the mantis its near-instant strike.
func finish_strike(hunter: BiomeHunter) -> void:
	hunter.think(hunter.windup + 0.001, Vector3.RIGHT, 1.0)
	if hunter.state == BiomeHunter.State.STRIKE:
		hunter.think(BiomeHunter.MANTIS_STRIKE, Vector3.RIGHT, 1.0)
