extends SceneTree

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func show_message(_text: String) -> void:
		pass

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestCreature extends Creature:
	func _process(_delta: float) -> void:
		pass
	func show_bar() -> void:
		pass

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func enemy(parent: Node, at: Vector3) -> TestCreature:
	var creature := TestCreature.new()
	parent.add_child(creature)
	creature.position = at
	return creature

func run() -> void:
	Registry.clear_all()
	var game := TestMain.new()
	root.add_child(game)
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ant.camera = Camera3D.new()
	game.ant.add_child(game.ant.camera)
	var targeting := game.targeting
	targeting.setup(game)
	var near := enemy(game, Vector3(6, 0, 0))
	var ahead := enemy(game, Vector3(0, 0, -18))
	var far := enemy(game, Vector3(0, 0, -40))
	check(targeting.best_in_front() == near, "A distant crosshair-aligned enemy must not beat a much closer threat.")
	ahead.position = Vector3(0, 0, -8)
	check(targeting.best_in_front() == ahead, "Aim must still choose between similarly close enemies.")
	game.ant.camera.position = Vector3(0, 0, 30)
	ahead.position = Vector3(0, 0, -18)
	check(targeting.best_in_front() == near, "Camera zoom must not override player-relative proximity.")
	game.ant.camera.position = Vector3.ZERO
	near.active = false
	ahead.hide()
	check(targeting.best_in_front() == null, "Inactive or hidden nearby creatures must not leave a distant creature eligible.")
	ahead.show()
	ahead.position = Vector3(0, 0, -20)
	check(targeting.best_in_front() == ahead, "An enemy at the acquisition boundary must remain eligible.")
	ahead.position.z = -20.01
	check(targeting.best_in_front() == null, "Enemies just beyond the shortened range must not be acquired.")
	near.active = true
	ahead.position.z = -18
	targeting.toggle()
	targeting.process(0.0)
	check(targeting.target == near and game.ant.lock_target == near, "Locking must use the nearby selection and keep the camera target in sync.")
	targeting.cycle()
	check(targeting.target == ahead, "Manual cycling must still select another eligible enemy.")
	ahead.position.z = -25
	targeting.process(0.0)
	check(targeting.target == ahead, "An existing lock must have some leeway beyond acquisition range.")
	ahead.position.z = -28.01
	targeting.process(0.0)
	check(not targeting.is_locked() and game.ant.lock_target == null, "A target beyond the shortened break range must release the camera.")
	ahead.position.z = -18
	targeting.toggle()
	near.health = 0.0
	targeting.process(0.0)
	check(targeting.target == ahead and game.ant.lock_target == ahead, "A defeated target must still transfer the lock to a nearby living enemy.")
	ahead.health = 0.0
	targeting.process(0.0)
	check(not targeting.is_locked() and game.ant.lock_target == null, "Death retargeting must not jump to a distant enemy.")
	check(far.health > 0.0, "The distant enemy must remain alive during the retargeting check.")
	targeting.release()
	Registry.clear_all()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	game.free()
	if failures.is_empty():
		print("[targeting-test] PASS")
	else:
		for failure in failures:
			printerr("[targeting-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
