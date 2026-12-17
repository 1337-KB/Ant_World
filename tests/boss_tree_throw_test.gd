extends SceneTree
# You climb a tree to get away from a boss beetle: it must not climb after you (beetle.gd), it throws rocks at you
# instead, and a rock that lands where you cling hurts.

class TestAnt extends Ant:
	var damage_taken := 0.0
	var hits := 0
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func take_damage(amount: float, _source: Vector3 = Vector3.INF) -> void:
		damage_taken += amount
		hits += 1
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
		stick_to_ground(delta)
		animate(delta)
	func can_see_ant() -> bool:
		return true

var scene: Node3D

func box(center: Vector3, sz: Vector3, tree := false) -> void:
	var body := StaticBody3D.new()
	body.set_meta("ground", not tree)
	if tree:
		body.set_meta("climbable", true)
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	cs.shape = b
	body.add_child(cs)
	scene.add_child(body)
	body.position = center

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	scene = Node3D.new()
	root.add_child(scene)
	box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	box(Vector3(8, 6, 0), Vector3(1.6, 12, 1.6), true)   # a trunk
	await physics_frame
	await physics_frame
	var ant := TestAnt.new()
	scene.add_child(ant)
	ant.global_position = Vector3(7.0, 5.0, 0)   # clinging to the trunk, 5 up
	var results := {}
	for kind in ["Ironback Beetle", "Keeper of the Stones"]:
		var b := TestBeetle.new()
		b.ant = ant
		b.ground_at = func(_x: float, _z: float) -> float: return 0.0
		b.earth_at = func(p: Vector3) -> float: return -p.y - 1.0
		scene.add_child(b)
		if kind.begins_with("Keeper"):
			b.become_keeper()
		b.global_position = Vector3(-6, 0, 0)
		b.make_boss(kind, 2.6, 6.0, 1.8)
		b.set_active(true)
		b.engaged = true
		ant.damage_taken = 0.0
		ant.hits = 0
		var highest := 0.0
		var climbed := false
		var throws := 0
		var was_throw := false
		for i in 600:   # 20 s
			await physics_frame
			b.tick(1.0 / 30.0)
			highest = maxf(highest, b.global_position.y)
			climbed = climbed or b.climbing
			var t := b.state == Beetle.State.THROW
			if t and not was_throw:
				throws += 1
			was_throw = t
		results[kind] = [highest, climbed, throws, ant.hits, ant.damage_taken]
		print("[tree-throw] %s: highest %.2f climbed %s throws %d hits %d damage %.1f" % [kind, highest, climbed, throws, ant.hits, ant.damage_taken])
		b.queue_free()
		await physics_frame
	var ok := true
	for k in results:
		var r: Array = results[k]
		ok = ok and r[0] < 1.0 and not r[1] and r[2] >= 3 and r[3] >= 2
	Creature.dig_at = Callable()
	print("[tree-throw] ", "PASS" if ok else "FAIL")
	quit()
