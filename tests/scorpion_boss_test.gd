extends SceneTree

# The Sand Scorpion boss (scorpion.gd): its pinch up close, its sting (dodged by stepping off the cracks; landing it
# poisons, and the scorpion lunges in after it and is left stuck, taking more damage), and its burrow: it goes under
# when you keep away, cannot be hurt down there, comes up under you, and lies exposed afterwards.

class TestAnt extends Ant:
	var damage_taken := 0.0
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func take_damage(amount: float, _source: Vector3 = Vector3.INF) -> void:
		damage_taken += amount
	func knock_up(_power: float) -> void:
		pass

class TestScorpion extends Scorpion:
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		time += delta
		moving = false
		var to_ant := ant.global_position - global_position
		think(delta, to_ant, to_ant.length())
		animate(delta)
	func can_see_ant() -> bool:
		return true
	func walk_toward(goal: Vector3, speed: float, delta: float) -> void:
		var g := Vector3(goal.x, global_position.y, goal.z)
		global_position = global_position.move_toward(g, speed * delta)
		moving = true

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func flat(_x: float, _z: float) -> float:
	return 0.0

func make(scene: Node3D, ant: TestAnt) -> TestScorpion:
	var s := TestScorpion.new()
	s.ant = ant
	s.ground_at = flat
	scene.add_child(s)
	s.global_position = Vector3.ZERO
	s.make_boss("Sand Scorpion", 2.6, 8.0, 1.7)
	s.set_active(true)
	return s

func run_for(s: TestScorpion, seconds: float, each: Callable = Callable()) -> void:
	var t := 0.0
	while t < seconds:
		s.tick(1.0 / 30.0)
		if each.is_valid():
			each.call()
		t += 1.0 / 30.0

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var ant := TestAnt.new()
	scene.add_child(ant)
	# The pinch: you stand in its claws' reach.
	var s := make(scene, ant)
	ant.global_position = Vector3(0, 0, -3.5)
	var seen := {}
	run_for(s, 2.0, func(): seen[s.state] = true)
	check(seen.has(Scorpion.State.PINCH_WIND), "It never wound up a pinch up close.")
	check(ant.damage_taken > 0.0, "The pinch did no damage.")
	print("[scorpion-test] pinch: %.1f damage" % ant.damage_taken)
	s.queue_free()
	# The sting: a little further off. Standing still, it lands, poisons you, and the scorpion lunges in and sticks.
	ant.damage_taken = 0.0
	ant.poison_time = 0.0
	s = make(scene, ant)
	ant.global_position = Vector3(0, 0, -6.5)
	seen = {}
	var start := s.global_position
	run_for(s, 1.4, func(): seen[s.state] = true)
	check(seen.has(Scorpion.State.STING_WIND), "It never wound up a sting at middle range.")
	check(ant.damage_taken > 0.0 and ant.poison_time > 0.0, "The sting did not hurt and poison you.")
	check(s.global_position.distance_to(start) > 2.0, "It did not lunge in behind its sting.")
	print("[scorpion-test] sting: %.1f damage, poisoned %.0f s, lunged %.1f" % [ant.damage_taken, ant.poison_time, s.global_position.distance_to(start)])
	run_for(s, 0.1)
	check(s.state == Scorpion.State.STUCK, "It is not stuck after stinging.")
	var h := s.health
	s.take_damage(10.0)
	check(h - s.health > 10.0 * 1.2, "Stuck, it does not take extra damage.")
	s.queue_free()
	# Dodging the sting: step off the cracks before it lands.
	ant.damage_taken = 0.0
	s = make(scene, ant)
	ant.global_position = Vector3(0, 0, -6.5)
	var flags := {"dodged": false, "landed": false}   # (a lambda cannot change the locals around it)
	run_for(s, 1.4, func():
		if s.state == Scorpion.State.STING_WIND and s.timer < 0.3 and not flags["dodged"]:
			ant.global_position += Vector3(4.0, 0, 0)
			flags["dodged"] = true
		if flags["dodged"] and s.state == Scorpion.State.STUCK and not flags["landed"]:
			flags["landed"] = true
			check(ant.damage_taken == 0.0, "Stepping off the cracks did not dodge the sting."))
	check(flags["dodged"] and flags["landed"], "The dodged sting never landed.")
	s.queue_free()
	# The burrow: you keep away; it goes under, cannot be hurt there, comes up under you and lies exposed.
	ant.damage_taken = 0.0
	s = make(scene, ant)
	s.burrow_cd = 0.0
	ant.global_position = Vector3(0, 0, -16.0)
	seen = {}
	var hurt_under := {"n": 0, "tries": 0}
	run_for(s, 9.0, func():
		seen[s.state] = true
		if not seen.has(Scorpion.State.UNDER):   # you keep running away until it goes under
			var away := Vector3(ant.global_position.x - s.global_position.x, 0.0, ant.global_position.z - s.global_position.z)
			ant.global_position = s.global_position + away.normalized() * 16.0
		if s.state == Scorpion.State.UNDER:
			var hh := s.health
			s.take_damage(5.0)
			hurt_under["tries"] += 1
			if s.health < hh:
				hurt_under["n"] += 1)
	check(seen.has(Scorpion.State.UNDER), "It never burrowed when you kept away.")
	check(hurt_under["tries"] > 0 and hurt_under["n"] == 0, "It could be hurt under the sand.")
	check(seen.has(Scorpion.State.ERUPT_WIND) and seen.has(Scorpion.State.EXPOSED), "It never came up under you.")
	check(ant.damage_taken > 0.0, "Coming up under you did no damage.")
	check(Vector2(s.global_position.x - ant.global_position.x, s.global_position.z - ant.global_position.z).length() < 6.0, "It did not come up near you.")
	print("[scorpion-test] burrow: came up %.1f from you, %.1f damage" % [Vector2(s.global_position.x - ant.global_position.x, s.global_position.z - ant.global_position.z).length(), ant.damage_taken])
	s.queue_free()
	if failures.is_empty():
		print("[scorpion-test] PASS")
	else:
		for f in failures:
			push_error("[scorpion-test] " + f)
	quit(0 if failures.is_empty() else 1)
