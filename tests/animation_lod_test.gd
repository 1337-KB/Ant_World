extends SceneTree

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestCrawler extends Crawler:
	var poses := 0
	var pose_time := 0.0
	var thoughts := 0
	func _ready() -> void:
		Registry.add(self, "creatures")
		body_root = Node3D.new()
		add_child(body_root)
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)
	func think(delta: float, _to_ant: Vector3, _dist: float) -> void:
		thoughts += 1
		global_position.x += delta
		moving = true
	func fire_react(_delta: float) -> bool:
		return false
	func survive_step(_delta: float) -> bool:
		return false
	func raid_step(_delta: float, _dist: float) -> bool:
		return false
	func hurt_motion(_delta: float) -> void:
		pass
	func ease_stop(_delta: float) -> void:
		pass
	func push_apart(_delta: float) -> void:
		pass
	func earth_push(_delta: float) -> void:
		pass
	func keep_clear_of_obstacles(_delta: float) -> void:
		pass
	func stick_to_ground(_delta: float) -> void:
		pass
	func apply_pain() -> void:
		pass
	func animate(delta: float) -> void:
		poses += 1
		pose_time += delta

class TestPillBug extends PillBug:
	func _ready() -> void:
		health = 100.0
		max_health = 100.0
		underside = Node3D.new()
		add_child(underside)
	func _physics_process(_delta: float) -> void:
		pass
	func react_to_hit(_amount: float) -> void:
		pass
	func show_bar() -> void:
		pass
	func hit_fx() -> void:
		pass

class CountingSpiderModel extends SpiderModel:
	var poses := 0
	func _ready() -> void:
		pass
	func animate(_delta: float, _speed: float) -> void:
		poses += 1

class TestWoollyBear extends WoollyBear:
	func _ready() -> void:
		body_root = Node3D.new()
		add_child(body_root)
		health = 100.0
		max_health = 100.0
	func _physics_process(_delta: float) -> void:
		pass
	func react_to_hit(_amount: float) -> void:
		pass
	func show_bar() -> void:
		pass
	func hit_fx() -> void:
		pass

class TestSpider extends Spider:
	func _ready() -> void:
		body_root = Node3D.new()
		add_child(body_root)
		model = CountingSpiderModel.new()
		body_root.add_child(model)
	func _physics_process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)
	func stick_to_ground(_delta: float) -> void:
		pass

class CountingFireflyModel extends FireflyModel:
	var poses := 0
	func _ready() -> void:
		pass
	func animate(_delta: float) -> void:
		poses += 1
	func flap(_time: float) -> void:
		pass

class TestFirefly extends Firefly:
	func _ready() -> void:
		model = CountingFireflyModel.new()
		add_child(model)
		glow_mat = StandardMaterial3D.new()
		light = OmniLight3D.new()
		add_child(light)
	func _physics_process(_delta: float) -> void:
		pass

class TestRival extends RefCounted:
	var lays := 0
	func lay() -> void:
		lays += 1

var failures: Array[String] = []
var scene: Node3D
var camera: Camera3D
const STEP := 1.0 / 60.0
const OFFSCREEN := Vector3(300, 0, -100)

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func crawler(point: Vector3) -> TestCrawler:
	var value := TestCrawler.new()
	scene.add_child(value)
	value.position = point
	return value

func reset_clock(value: Creature) -> void:
	value.visual_elapsed = 0.0
	value.visual_wait = 0.0
	value.visual_interval = 0.0

func test_cadence() -> void:
	for sample in [[Vector3(0, 0, -10), 120], [Vector3(0, 0, -60), 60], [Vector3(0, 0, -130), 30], [OFFSCREEN, 0]]:
		var value := crawler(sample[0])
		for i in 120:
			value.animate_visuals(STEP)
		check(value.poses == sample[1], "Unexpected pose count at %s: %d instead of %d." % [sample[0], value.poses, sample[1]])
		if value.poses > 0:
			check(absf(value.pose_time + value.visual_elapsed - 2.0) < 0.00001, "Throttling lost elapsed animation time.")
		print("[animation-lod-test] position=%s poses=%d/120" % [sample[0], value.poses])
		value.free()
	var irregular := crawler(Vector3(0, 0, -130))
	var elapsed := 0.0
	for i in 200:
		var delta := 0.011 if i % 2 == 0 else 0.023
		elapsed += delta
		irregular.animate_visuals(delta)
	check(absi(irregular.poses - int(elapsed * 15.0)) <= 1, "Variable frame times caused animation cadence to drift.")
	check(absf(irregular.pose_time + irregular.visual_elapsed - elapsed) < 0.00001, "Variable frame times lost animation time.")
	irregular.free()

func test_exemptions_and_reentry() -> void:
	var value := crawler(OFFSCREEN)
	for flag in ["is_boss", "ridden"]:
		value.set(flag, true)
		value.animate_visuals(STEP)
		check(value.poses == 1, "%s did not retain full-rate visuals." % flag)
		value.set(flag, false)
		value.poses = 0
	var ant := TestAnt.new()
	scene.add_child(ant)
	ant.position = OFFSCREEN
	value.ant = ant
	value.animate_visuals(STEP)
	check(value.poses == 1, "A nearby combatant was throttled when the camera was far away.")
	value.ant = null
	ant.free()
	value.poses = 0
	for i in 300:
		value.animate_visuals(STEP)
	value.position = Vector3(0, 0, -130)
	value.animate_visuals(STEP)
	check(value.poses == 1 and is_equal_approx(value.pose_time, STEP * 4.0), "Returning to the screen delayed posing or replayed off-screen time.")
	value.position.z = -60.0
	value.animate_visuals(STEP)
	check(value.poses == 2, "Moving to a closer animation tier did not refresh immediately.")
	value.position.z = -10.0
	for i in 10:
		value.animate_visuals(STEP)
	check(value.poses == 12, "Returning nearby did not restore full-rate posing.")
	value.free()
	camera.clear_current()
	value = crawler(Vector3(0, 0, -130))
	for i in 10:
		value.animate_visuals(STEP)
	check(value.poses == 10, "A missing camera changed existing headless behavior.")
	value.free()
	camera.make_current()

func test_frustum_bounds() -> void:
	var edge := Vector3(0, 0, -100)
	while camera.is_position_in_frustum(edge) and edge.x < 1000.0:
		edge.x += 1.0
	var value := crawler(edge + Vector3(3, 0, 0))
	check(not camera.is_position_in_frustum(value.global_position), "Edge fixture must have an off-screen origin.")
	check(camera.is_position_in_frustum(value.global_position - Vector3(8, 0, 0)), "Edge fixture must have part of its body inside the frustum.")
	value.animate_visuals(STEP)
	check(value.poses == 1, "A partially visible body was culled by its origin.")
	value.position.x += 60.0
	value.animate_visuals(STEP)
	check(value.poses == 1, "A body entirely outside the frustum was still posed.")
	value.position = Vector3(0, 0, -100)
	value.size = 10.0
	reset_clock(value)
	value.poses = 0
	for i in 10:
		value.animate_visuals(STEP)
	check(value.poses == 10, "Large bodies lost full-rate animation too close to the camera.")
	value.free()
	camera.rotation.y = PI
	value = crawler(Vector3(0, 0, 60))
	value.animate_visuals(STEP)
	check(value.poses == 1, "Turning the camera did not update visual eligibility immediately.")
	value.free()
	camera.rotation = Vector3.ZERO

func test_gameplay_and_death() -> void:
	var ant := TestAnt.new()
	scene.add_child(ant)
	var value := crawler(OFFSCREEN)
	value.ant = ant
	value.stuck_time = 3.0
	value.web_immunity = 4.0
	value.uses_trail = true
	for i in 120:
		value.tick(STEP)
	check(value.thoughts > 0 and value.thoughts < 40 and value.poses == 0, "A far, off-screen creature kept thinking at full rate or was posed.")
	check(absf(value.position.x + value.sim_elapsed - OFFSCREEN.x - 2.0) < 0.005, "Off-screen movement lost time.")
	check(is_equal_approx(value.stuck_time - value.sim_elapsed, 1.0) and is_equal_approx(value.web_immunity - value.sim_elapsed, 2.0), "Trap timers lost time.")
	check(not value.trail.is_empty() and value.trail[0].x > OFFSCREEN.x + 1.5, "Off-screen trail history stopped recording.")
	value.die()
	for i in 263:
		value.tick(STEP)
	check(not value.is_queued_for_deletion(), "Off-screen death ended before the normal fade finished.")
	for i in 2:
		value.tick(STEP)
	check(value.is_queued_for_deletion(), "Off-screen death failed to finish on time.")
	value.free()
	var spider := TestSpider.new()
	scene.add_child(spider)
	spider.position = OFFSCREEN
	spider.die()
	for i in 263:
		spider.tick(STEP)
	check(not spider.is_queued_for_deletion(), "Off-screen spider death ended early.")
	for i in 2:
		spider.tick(STEP)
	check(spider.is_queued_for_deletion(), "Off-screen spider death failed to finish on time.")
	spider.free()
	ant.free()

func test_coupled_state() -> void:
	var pill := TestPillBug.new()
	scene.add_child(pill)
	pill.position = OFFSCREEN
	pill.curl_time = PillBug.CURL_HOLD
	for i in 24:
		pill.animate_visuals(STEP)
	check(pill.curl > 0.6 and is_equal_approx(pill.underside.scale.z, 1.0), "Armour state was throttled or off-screen shell posing was not skipped.")
	pill.take_damage(10.0)
	check(is_equal_approx(pill.health, 95.0), "Off-screen curled armour stopped reducing damage.")
	pill.curl_time = 0.0
	for i in 30:
		pill.animate_visuals(STEP)
	check(is_zero_approx(pill.curl), "Off-screen pill bug stayed curled and unable to wander.")
	pill.free()
	var woolly := TestWoollyBear.new()
	scene.add_child(woolly)
	woolly.position = OFFSCREEN
	woolly.curl_t = WoollyBear.CURL_TIME
	for i in 24:
		woolly.animate_visuals(STEP)
	woolly.take_damage(10.0)
	check(woolly.curl > 0.6 and is_equal_approx(woolly.health, 95.0), "Off-screen woolly-bear armour was throttled.")
	woolly.curl_t = 0.0
	for i in 120:
		woolly.animate_visuals(STEP)
	check(is_zero_approx(woolly.curl), "Off-screen woolly bear stayed curled and unable to move.")
	woolly.free()
	var near_spider := TestSpider.new()
	var far_spider := TestSpider.new()
	scene.add_child(near_spider)
	scene.add_child(far_spider)
	near_spider.position = Vector3(0, 0, -10)
	far_spider.position = OFFSCREEN
	for value in [near_spider, far_spider]:
		value.state = Spider.State.HUNT_CROUCH
	for i in 90:
		for value in [near_spider, far_spider]:
			value.phase_time += STEP
			value.animate_visuals(STEP)
	check(is_equal_approx(near_spider.squat, far_spider.squat) and is_equal_approx(near_spider.sag, far_spider.sag), "Off-screen spider springs changed their integration rate.")
	check((far_spider.model as CountingSpiderModel).poses == 0, "Off-screen spider still solved model poses.")
	check((near_spider.model as CountingSpiderModel).poses == 90, "Nearby spider lost animation frames.")
	near_spider.free()
	far_spider.free()
	var firefly := TestFirefly.new()
	scene.add_child(firefly)
	firefly.position = OFFSCREEN
	firefly.flash = 1.0
	firefly.phase = 0.0
	for i in 30:
		firefly.time += STEP
		firefly.animate_visuals(STEP)
	check(is_zero_approx(firefly.flash), "Off-screen firefly hit flash froze.")
	var expected := 0.4 + 0.9 * (0.5 + 0.5 * sin(firefly.time * 3.0))
	check(is_equal_approx(firefly.light.light_energy, expected), "Off-screen light stopped following its full-rate pulse.")
	check((firefly.model as CountingFireflyModel).poses == 0, "Off-screen firefly model was still animated.")
	firefly.free()

# Thinking and moving: every step near you, every second step farther off on screen, every fourth out of view, never
# losing time; bosses, mounts and creatures you just hurt stay at full rate, and walking up to one restores it at once.
func test_simulation_tiers() -> void:
	var ant := TestAnt.new()
	scene.add_child(ant)
	for sample in [[Vector3(0, 0, -10), 120, 120], [Vector3(0, 0, -100), 59, 62], [OFFSCREEN, 29, 32]]:
		var value := crawler(sample[0])
		value.ant = ant
		for i in 120:
			value.tick(STEP)
		check(value.thoughts >= sample[1] and value.thoughts <= sample[2], "Unexpected thinking rate at %s: %d of 120." % [sample[0], value.thoughts])
		check(absf(value.position.x + value.sim_elapsed - float(sample[0].x) - 2.0) < 0.005, "A throttled creature lost movement time.")
		value.free()
	for flag in ["is_boss", "ridden", "hurt"]:
		var value := crawler(OFFSCREEN)
		value.ant = ant
		if flag == "hurt":
			value.since_hurt = 0.0
		else:
			value.set(flag, true)
		for i in 12:
			value.tick(STEP)
		check(value.thoughts == 12, "A far %s creature was throttled." % flag)
		value.free()
	var walker := crawler(OFFSCREEN)
	walker.ant = ant
	for i in 12:
		walker.tick(STEP)
	walker.position = Vector3(0, 0, -10)
	for i in 4:
		walker.tick(STEP)
	walker.thoughts = 0
	for i in 12:
		walker.tick(STEP)
	check(walker.thoughts == 12, "A creature that came near stayed throttled.")
	walker.free()
	ant.free()

func test_queen_timers() -> void:
	var queen := TermiteQueen.new()
	queen.colony = {"workers": 0, "soldiers": 0}
	var spawns := [0]
	queen.spawn_cb = func(_colony: Dictionary, _kind: String) -> void: spawns[0] += 1
	scene.add_child(queen)
	queen.position = OFFSCREEN
	queen.timer = 0.0
	var model_time := queen.model.time
	queen._physics_process(STEP)
	check(spawns[0] == 1 and queen.timer > 0.0, "Off-screen termite queen stopped spawning.")
	check(is_equal_approx(queen.model.time, model_time), "Off-screen termite queen still animated her model.")
	queen.free()
	var red := RedQueen.new()
	var rival := TestRival.new()
	red.rival = rival
	scene.add_child(red)
	red.position = OFFSCREEN
	red.lay_timer = 0.0
	model_time = red.model.time
	red._physics_process(STEP)
	check(rival.lays == 1 and red.lay_timer > 0.0, "Off-screen red queen stopped laying.")
	check(is_equal_approx(red.model.time, model_time), "Off-screen red queen still animated her model.")
	red.free()

func run() -> void:
	scene = Node3D.new()
	root.add_child(scene)
	camera = Camera3D.new()
	camera.far = 1000.0
	scene.add_child(camera)
	camera.make_current()
	test_cadence()
	test_exemptions_and_reentry()
	test_frustum_bounds()
	test_gameplay_and_death()
	test_simulation_tiers()
	test_coupled_state()
	test_queen_timers()
	Registry.clear_all()
	scene.free()
	if failures.is_empty():
		print("[animation-lod-test] PASS")
	else:
		for failure in failures:
			push_error("[animation-lod-test] " + failure)
	quit(0 if failures.is_empty() else 1)
