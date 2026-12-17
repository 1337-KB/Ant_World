extends SceneTree
# The Keeper of the Stones' burrow (beetle.gd): it digs in leaving a real hole, tunnels to you, cracks a ring in the
# ground under you, and bursts up. Standing in the ring hurts; dashing out in time does not. It cannot be hurt under
# the ground, and it leaves a second hole where it comes up.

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

class TestBeetle extends Beetle:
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
var holes: Array = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func flat(_x: float, _z: float) -> float:
	return 0.0

func make(scene: Node3D, ant: TestAnt) -> TestBeetle:
	var b := TestBeetle.new()
	b.ant = ant
	b.ground_at = flat
	scene.add_child(b)
	b.become_keeper()
	b.global_position = Vector3.ZERO
	b.make_boss("Keeper of the Stones", 2.6, 6.0, 1.8)
	b.set_active(true)
	b.engaged = true
	return b

func run_for(b: TestBeetle, seconds: float, each: Callable = Callable()) -> void:
	var t := 0.0
	while t < seconds:
		b.tick(1.0 / 30.0)
		if each.is_valid():
			each.call()
		t += 1.0 / 30.0

func run() -> void:
	Creature.dig_at = func(p: Vector3, r: float) -> void: holes.append([p, r])
	var scene := Node3D.new()
	root.add_child(scene)
	var ant := TestAnt.new()
	scene.add_child(ant)
	# 0. Above half its health it never goes under; at half or below, it does.
	ant.global_position = Vector3(12, 0, 0)
	var picks := {"full": 0, "half": 0}
	var k := make(scene, ant)
	for half in [false, true]:
		k.health = k.max_health * (0.5 if half else 1.0)
		for n in 400:
			k.state = Beetle.State.STALK
			k.burrow_cd = 0.0
			k.boss_next(25.0)
			if k.state == Beetle.State.DIG:
				picks["half" if half else "full"] += 1
	print("[keeper-burrow-test] burrow picks at full health %d, at half %d" % [picks["full"], picks["half"]])
	check(picks["full"] == 0, "It burrowed above half health.")
	check(picks["half"] > 50, "It did not burrow at half health.")
	# Its mix: far off at half health it throws, burrows, kicks and charges, never the same twice running; close up it
	# runs at you.
	k.health = k.max_health * 0.5
	var mix := {}
	var repeats := 0
	var prev := -1
	for n in 600:
		k.state = Beetle.State.STALK
		k.burrow_cd = 0.0
		k.throw_cd = 0.0
		k.kick_cd = 0.0
		k.charges_since_roll = 0
		k.boss_next(25.0)
		mix[k.state] = int(mix.get(k.state, 0)) + 1
		if k.state == prev:
			repeats += 1
		prev = k.state
	var close := {}
	for n in 300:
		k.state = Beetle.State.STALK
		k.charges_since_roll = 0
		k.boss_next(10.0)
		close[k.state] = int(close.get(k.state, 0)) + 1
	var named := func(d: Dictionary) -> String:
		return ", ".join(d.keys().map(func(st: int) -> String: return "%s %d" % [Beetle.State.keys()[st], d[st]]))
	print("[keeper-burrow-test] far: %s (same twice running %d); close: %s" % [named.call(mix), repeats, named.call(close)])
	check(int(mix.get(Beetle.State.THROW, 0)) > 100 and int(mix.get(Beetle.State.DIG, 0)) > 100, "Far off it does not mix rocks and the burrow.")
	check(repeats == 0, "It repeated a move.")
	check(int(close.get(Beetle.State.WINDUP, 0)) > 200, "Close up it does not run at you.")
	k.queue_free()
	holes.clear()
	ant.global_position = Vector3.ZERO
	# 1. Stand still: it comes up under you.
	var b := make(scene, ant)
	ant.global_position = Vector3(0, 0, -14.0)
	b.start_burrow()
	var seen := {}
	var hurt := {"tries": 0, "n": 0}
	run_for(b, 7.0, func():
		seen[b.state] = true
		if b.state == Beetle.State.UNDER:
			var hh := b.health
			b.take_damage(20.0)
			hurt["tries"] += 1
			if b.health < hh:
				hurt["n"] += 1)
	check(seen.has(Beetle.State.UNDER) and seen.has(Beetle.State.ERUPT_WIND) and seen.has(Beetle.State.EMERGED), "It never went under and came back up.")
	check(holes.size() >= 2, "It did not leave a hole going down and another coming up.")
	check(hurt["tries"] > 0 and hurt["n"] == 0, "It could be hurt under the ground.")
	check(ant.damage_taken > 0.0, "Coming up under you did no damage.")
	print("[keeper-burrow-test] stood still: %.1f damage, %d holes (radius %.1f)" % [ant.damage_taken, holes.size(), float(holes[0][1]) if holes.size() > 0 else 0.0])
	b.queue_free()
	# 2. Dash out of the ring when it shows: no damage.
	ant.damage_taken = 0.0
	b = make(scene, ant)
	ant.global_position = Vector3(0, 0, -14.0)
	b.start_burrow()
	var flags := {"dashed": false}
	run_for(b, 7.0, func():
		if b.state == Beetle.State.ERUPT_WIND and b.timer < 0.4 and not flags["dashed"]:
			ant.global_position += Vector3(9.0, 0, 0)   # a dash out of the ring
			flags["dashed"] = true)
	check(flags["dashed"], "The ring never showed.")
	check(ant.damage_taken == 0.0, "Dashing out of the ring did not dodge it.")
	print("[keeper-burrow-test] dashed out: %.1f damage" % ant.damage_taken)
	b.queue_free()
	Creature.dig_at = Callable()   # (a static holding this script's lambda would outlive it at exit)
	if failures.is_empty():
		print("[keeper-burrow-test] PASS")
	else:
		for f in failures:
			push_error("[keeper-burrow-test] " + f)
	quit(0 if failures.is_empty() else 1)
