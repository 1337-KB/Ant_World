extends SceneTree

# Jumping on real ground: the ant crouches over its planted feet before it springs, comes down until its feet reach the
# ground instead of stopping in mid-air, and crouches again as it lands (deeper the harder it lands, never into the
# ground) before its body settles back to rest.

class JumpAnt extends Ant:
	func _ready() -> void:
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.4 * BODY_SCALE
		shape.shape = sphere
		shape.position.y = sphere.radius
		add_child(shape)
		camera = Camera3D.new()
		add_child(camera)
		floor_max_angle = deg_to_rad(60.0)
		floor_snap_length = 0.5
		build_model()
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func collect_nearby() -> void:
		pass
	# One game frame: the ant moves, then its body is drawn.
	func step() -> void:
		super._physics_process(STEP)
		update_model(STEP)

const STEP := 1.0 / 60.0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func set_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func step(ant: JumpAnt) -> void:
	ant.step()
	await physics_frame

# How far the body you see has sunk over its feet, in model units.
func sunk(ant: JumpAnt) -> float:
	return -(ant.model.torso.transform * ant.model.hub - ant.model.hub).y

# Where a leg's foot touches the ground.
func foot(leg: Dictionary) -> Vector3:
	return (leg["tarsus"] as Node3D).global_transform * Vector3(0, 0, -float(leg["ltar"]))

# How far the feet are from their hips on average, and how far below them.
func leg_spread(ant: JumpAnt) -> Array[float]:
	var spread := 0.0
	var drop := 0.0
	for leg: Dictionary in ant.model.legs:
		var hip: Vector3 = ant.model.torso.global_transform * (leg["hip"] as Vector3)
		spread += hip.distance_to(foot(leg)) / ant.model.legs.size()
		drop += (hip.y - foot(leg).y) / ant.model.legs.size()
	return [spread, drop]

# The lowest point of the head, body and gaster.
func lowest_body_point(ant: JumpAnt) -> float:
	var low := INF
	for mi: MeshInstance3D in ant.model.torso.find_children("*", "MeshInstance3D", true, false):
		var xf := mi.global_transform
		for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			low = minf(low, (xf * v).y)
	return low

# Falls until it lands, then watches the body for a second and a half. Gives how high the ant was when it landed, how
# fast it was falling, how deep the body sank, the lowest the body got while sunk deepest, whether the ant sprang off
# the ground again, and whether the body ended exactly at rest.
func land(ant: JumpAnt) -> Dictionary:
	var seen := {"height": INF, "speed": 0.0, "deepest": 0.0, "lowest": INF, "sprang": false, "rest": false}
	for i in 240:
		await step(ant)
		if ant.attached:
			seen["height"] = ant.position.y
			seen["speed"] = -ant.air_vel.y
			break
	for i in 90:
		var s := sunk(ant)
		if s > float(seen["deepest"]) + 0.0005:
			seen["deepest"] = s
			seen["lowest"] = lowest_body_point(ant)
		await step(ant)
		seen["sprang"] = seen["sprang"] or ant.velocity.y > 1.0
	seen["rest"] = ant.model.torso.transform == Transform3D.IDENTITY
	return seen

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	floor_shape.shape = box
	floor_shape.position.y = -0.5
	floor_body.add_child(floor_shape)
	scene.add_child(floor_body)
	var ant := JumpAnt.new()
	scene.add_child(ant)
	await physics_frame
	for i in 20:
		await step(ant)
	check(ant.attached and ant.is_on_floor(), "The ant did not stand on the floor.")

	# Space: the body crouches over its planted feet for the windup, and only then does the ant leave the ground.
	var planted := []
	for leg: Dictionary in ant.model.legs:
		planted.append(foot(leg))
		check(absf(foot(leg).y) < 0.01, "A foot did not stand on the floor.")
	var standing := leg_spread(ant)
	set_key(KEY_SPACE, true)
	for i in 5:
		if Settings.held(KEY_SPACE):
			break
		await process_frame
	var ticks := 0
	var crouched := 0.0
	var slid := 0.0
	while ant.velocity.y < 1.0 and ticks < 30:
		await step(ant)
		ticks += 1
		crouched = maxf(crouched, sunk(ant))
		if ant.velocity.y < 1.0:
			for i in planted.size():
				slid = maxf(slid, foot(ant.model.legs[i]).distance_to(planted[i]))
	set_key(KEY_SPACE, false)
	await process_frame
	check(ticks == roundi(Ant.JUMP_WINDUP * 60.0) + 1, "A jump did not crouch for its windup before leaving the ground.")
	check(crouched > Ant.CROUCH_DEPTH * 0.8 and crouched <= Ant.CROUCH_MAX, "The body did not crouch before the jump.")
	check(slid < 0.005, "The feet moved while the body crouched to jump.")

	# Springing off, the body goes up over its legs, which trail straight below it from the ground they pushed; as the
	# jump slows they draw up, closest to the body at the top.
	var spreads: Array[float] = []
	var drops: Array[float] = []
	while ant.velocity.y > 0.0 and spreads.size() < 60:
		var now := leg_spread(ant)
		spreads.append(now[0])
		drops.append(now[1])
		await step(ant)
	var early := 0.0
	var early_drop := 0.0
	for i in mini(6, spreads.size()):
		early = maxf(early, spreads[i])
		early_drop = maxf(early_drop, drops[i])
	var top: float = spreads.back()
	check(early > standing[0] * 1.15 and early_drop > standing[1] * 1.5, "The legs did not trail below the body as it sprang off.")
	check(top < early * 0.85 and top <= spreads.min() + 0.002, "The legs did not draw up toward the top of the jump.")
	check(absf(top - standing[0]) < standing[0] * 0.12, "At the top of the jump the legs were not close to their standing stance.")
	var drawing_up := true
	for i in range(spreads.find(early) + 1, spreads.size()):
		drawing_up = drawing_up and spreads[i] <= spreads[i - 1] + 0.005
	check(drawing_up, "The legs did not draw up steadily toward the top of the jump.")

	# It comes down until its feet reach the ground, at the speed it fell, and the body sinks over them and settles.
	var plain := await land(ant)
	check(float(plain["height"]) < Ant.LAND_REACH + 0.02, "The ant stopped in mid-air instead of landing on its feet.")
	check(float(plain["speed"]) > 6.0, "The ant did not land at the speed it fell.")
	check(float(plain["deepest"]) > 0.04, "The body did not crouch as the ant landed.")
	check(plain["rest"], "The body did not settle back to rest after landing.")

	# Dropped onto a steep slope, which a short ray straight down from its middle misses, it still takes hold.
	var slope := StaticBody3D.new()
	var slope_shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(12, 1, 12)
	slope_shape.shape = slab
	slope.add_child(slope_shape)
	slope.position = Vector3(30, 3, 0)
	slope.rotation.z = deg_to_rad(55.0)
	scene.add_child(slope)
	ant.position = slope.position + slope.basis.y * 0.5 + Vector3.UP * 1.5
	ant.velocity = Vector3.ZERO
	ant.basis = Basis.IDENTITY
	var held := false
	for i in 90:
		await step(ant)
		held = held or ant.attached
	check(held and ant.position.y > 0.5, "Landing on a steep slope did not take hold of it.")
	slope.free()
	ant.position = Vector3.ZERO
	ant.basis = Basis.IDENTITY
	for i in 60:
		await step(ant)

	# Caught just above the ground, it comes down the last bit at the speed it was falling, not slowly.
	ant.position = Vector3(0, 3, 0)
	ant.velocity = Vector3.ZERO
	await step(ant)   # in the air
	ant.position = Vector3(0, 0.09, 0)
	ant.velocity = Vector3(0, -7, 0)
	ant.air_vel = ant.velocity
	ant.air_time = 1.0
	await step(ant)
	check(ant.attached and ant.position.y < 0.01, "The ant sank slowly onto the ground after a jump.")
	for i in 90:
		await step(ant)

	# Thrown into the air while it crouches to jump, the jump is lost: it does not spring by itself on landing.
	set_key(KEY_SPACE, true)
	for i in 5:
		if Settings.held(KEY_SPACE):
			break
		await process_frame
	await step(ant)
	await step(ant)
	set_key(KEY_SPACE, false)
	await process_frame
	ant.knock_up(6.0)
	var thrown := await land(ant)
	check(not thrown["sprang"], "A jump lost in the air sprang by itself on landing.")

	# A short loss of grip, as over bumpy ground, is not a landing: the body does not crouch.
	ant.detach_timer = Ant.LAND_AFTER * 0.5
	var bumped := 0.0
	for i in 20:
		await step(ant)
		bumped = maxf(bumped, absf(sunk(ant)))
	check(ant.attached and bumped == 0.0, "A brief loss of grip crouched the body like a landing.")

	# Dropped from higher it lands harder and sinks deeper, but its body never reaches the ground; a soldier's big head
	# included.
	for soldier in [false, true]:
		ant.role = 1 if soldier else 0
		ant.apply_role_look()
		ant.position = Vector3(0, 0, 0)
		for i in 10:
			await step(ant)
		for leg: Dictionary in ant.model.legs:
			check(absf(foot(leg).y) < 0.01, "A soldier's feet did not stand on the floor.")
		ant.position = Vector3(0, 6, 0)
		ant.velocity = Vector3.ZERO
		var hard := await land(ant)
		check(float(hard["deepest"]) > float(plain["deepest"]) + 0.01 and float(hard["deepest"]) <= Ant.CROUCH_MAX + 0.0001,
			"A harder landing did not crouch deeper, within its limit.")
		check(float(hard["lowest"]) > 0.003, "A hard landing pushed the body into the ground.")
		check(hard["rest"], "The body did not settle back to rest after a hard landing.")

	scene.free()
	if failures.is_empty():
		print("[jump-test] PASS")
	else:
		for failure in failures:
			push_error("[jump-test] " + failure)
	quit(0 if failures.is_empty() else 1)
