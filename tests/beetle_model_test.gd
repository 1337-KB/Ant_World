extends SceneTree

const DeathAnim := preload("res://creatures/death_anim.gd")

class TestBeetle extends Beetle:
	func _ready() -> void:
		build_model()
	func _physics_process(_delta: float) -> void:
		pass

class TestDungBeetle extends DungBeetle:
	func _ready() -> void:
		build_model()
	func _physics_process(_delta: float) -> void:
		pass

class TestMain extends Main:
	func _ready() -> void:
		for node in [world, terrain, perf, hill_grass, content, compass, progression, journal, save, rival,
				debug, stream, disasters, raids, dig, cover, targeting, abilities, building, ui, pop, atmos, gfx, water]:
			if node is Node:
				node.free()
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func show_message(_text: String) -> void:
		pass

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func check_legs(model: BeetleModel, folded := false) -> void:
	for leg: Dictionary in model.legs:
		var femur: Node3D = leg["femur"]
		var tibia: Node3D = leg["tibia"]
		var tarsus: Node3D = leg["tarsus"]
		var dirs: Array = leg["rest_dirs"]
		var knee: Vector3 = femur.transform * (dirs[0] * float(leg["l1"]))
		var ankle: Vector3 = tibia.transform * (dirs[1] * float(leg["l2"]))
		var toe: Vector3 = tarsus.transform * (dirs[2] * float(leg["l3"]))
		check(knee.is_finite() and ankle.is_finite() and toe.is_finite(), "A beetle leg has an invalid pose.")
		check(knee.distance_to(tibia.position) < 0.001 and ankle.distance_to(tarsus.position) < 0.001,
			"Beetle leg joints separate while stepping or folding.")
		# Walking targets stay planted in the parent frame while the thorax rocks.
		# DeathAnim instead folds each leg directly in the rig's local space.
		var placed := toe if folded else model.transform * toe
		check(placed.distance_to(leg["foot"]) < 0.001, "A beetle foot cannot reach its target.")

func run() -> void:
	Registry.clear_all()
	var scene := Node3D.new()
	root.add_child(scene)
	var beetle := TestBeetle.new()
	scene.add_child(beetle)
	var boss := TestBeetle.new()
	boss.is_boss = true
	scene.add_child(boss)
	boss.resize(2.4)
	var dung := TestDungBeetle.new()
	scene.add_child(dung)
	await physics_frame
	for model in [beetle.model, boss.model, dung.model]:
		check(model.legs.size() == 6 and model.antennae.size() == 2, "A beetle variant is missing articulated anatomy.")
		var start: Vector3 = model.antennae[0].rotation
		for speed in [0.0, 2.0, 8.0, 0.0]:
			var spread := 0.0
			var lowest := INF
			for frame in 80:
				model.animate(1.0 / 60.0, speed)
				check_legs(model)
				var low := INF
				var high := -INF
				for leg: Dictionary in model.legs:
					low = minf(low, leg["foot"].y)
					high = maxf(high, leg["foot"].y)
				lowest = minf(lowest, low)
				spread = maxf(spread, high - low)
			if speed > 0.0:
				check(spread > 0.03 and lowest >= -0.001, "Beetle gait does not lift alternating feet above the ground.")
		check(model.antennae[0].rotation.distance_to(start) > 0.01, "A beetle antenna no longer moves.")
		for leg: Dictionary in model.legs:
			check(leg["foot"].distance_to(leg["rest"]) < 0.001, "Beetle feet do not settle after stopping.")
		check_legs(model)
	var ground_shell := beetle.model.shell as MeshInstance3D
	var boss_shell := boss.model.shell as MeshInstance3D
	var dung_shell := dung.model.shell as MeshInstance3D
	check(ground_shell.mesh == boss_shell.mesh and ground_shell.mesh != dung_shell.mesh,
		"The Ironback must share the ground-beetle sculpt, while the dung beetle has its own scarab shell.")
	check(ground_shell.get_surface_override_material(0) == boss_shell.get_surface_override_material(0)
		and ground_shell.get_surface_override_material(0) != dung_shell.get_surface_override_material(0),
		"Dung beetle materials must not recolor the ground beetles.")
	check(dung.ball.mesh != null and dung.ball_body.get_child_count() == 1, "The dung beetle lost its ball or solid collision.")
	var game := TestMain.new()
	scene.add_child(game)
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.travel = Travel.new()
	game.add_child(game.travel)
	var rides := CreatureRides.new()
	game.add_child(rides)
	rides.set_process(false)
	rides.setup(game)
	beetle.health = 100.0
	beetle.state = Beetle.State.RECOVER
	boss.health = 100.0
	check(rides.rideable(beetle) and not rides.rideable(boss) and not rides.rideable(dung),
		"Only a resting ordinary beetle should be rideable.")
	rides.mount(beetle)
	rides._process(1.0 / 60.0)
	var seat := beetle.global_position + beetle.global_transform.basis.y * (1.35 * beetle.size) + beetle.global_transform.basis.z * 0.2
	check(beetle.ridden and game.ant.riding == beetle and game.ant.global_position.distance_to(seat) < 0.001,
		"The rider did not mount and sit on the beetle.")
	rides.dismount(false)
	check(not beetle.ridden and game.ant.riding == null and not rides.rideable(beetle),
		"Dismounting did not release the beetle or apply the remount delay.")
	for state in [Beetle.State.WINDUP, Beetle.State.CHARGE, Beetle.State.RECOVER, Beetle.State.CURL, Beetle.State.ROLL, Beetle.State.STUN]:
		boss.state = state
		boss.timer = Beetle.CURL_TIME * 0.25
		for frame in 35:
			boss.animate(1.0 / 60.0)
		var rolling: bool = state == Beetle.State.CURL or state == Beetle.State.ROLL
		check(boss.model.legs[0]["femur"].visible != rolling, "Ironback did not tuck or restore its legs.")
		if state == Beetle.State.ROLL:
			check(not boss.head.visible and absf(boss.shell.rotation.x) > 0.01, "Ironback lost its rolling shell pose.")
		if state == Beetle.State.RECOVER:
			check(boss.shell.rotation.x < -0.25, "The resting beetle no longer lifts its shell.")
		check_legs(boss.model)
	boss.wall_stun()
	check(boss.cracks == 1 and boss.shell.get_child_count() > 0, "Ironback shell cracks no longer attach.")
	for job in [DungBeetle.Job.SHAPE, DungBeetle.Job.ROLL, DungBeetle.Job.BEARINGS, DungBeetle.Job.BURY, DungBeetle.Job.BACK]:
		dung.job = job
		dung.holding = true
		dung.job_t = 1.0
		for frame in 30:
			dung.animate(1.0 / 60.0)
		check(dung.body_root.transform.is_finite(), "A dung beetle ball-handling pose is invalid.")
		check_legs(dung.model)
		if job == DungBeetle.Job.ROLL:
			check(absf(dung.body_root.rotation.y) > 2.5 and dung.body_root.rotation.x < -0.3,
				"Dung beetle no longer faces backward to roll its ball.")
	for animal in [beetle, dung]:
		var before: Vector3 = animal.model.legs[0]["foot"]
		DeathAnim.pose_legs(animal, 1.0, 0.0, 2.0, 0.0)
		check(animal.model.legs[0]["foot"].distance_to(before) > 0.1, "The beetle's legs no longer fold on death.")
		check_legs(animal.model, true)
	scene.free()
	Registry.clear_all()
	if failures.is_empty():
		print("[beetle-model-test] PASS")
	else:
		for failure in failures:
			printerr("[beetle-model-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
