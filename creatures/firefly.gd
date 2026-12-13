class_name Firefly
extends Creature

# A glowing insect that drifts around near its home and flees when an ant gets close.
# Killing one drops firefly glow, the material for building lights.

enum State { DRIFT, FLEE }

const WANDER_RADIUS := 14.0   # how far from home it drifts
const DRIFT_SPEED := 1.6
const FLEE_SPEED := 5.0
const FLEE_RANGE := 7.0       # an ant closer than this scares it
const CALM_RANGE := 11.0      # it settles again once the ant is this far away
const FIELD_LIMIT := 7000.0   # never leave the world (the world is about 14400 wide, centred on 0)

var state := State.DRIFT
var target := Vector3.ZERO
var wait := 0.0
var time := 0.0
var phase := 0.0
var flash := 0.0              # brief extra glow when hit
var glow_mat: StandardMaterial3D
var light: OmniLight3D
var wings: Array[MeshInstance3D] = []
var model: FireflyModel

func _ready() -> void:
	max_health = 30.0
	solid = false
	super()
	nocturnal = true
	phase = randf() * TAU
	build_model()
	pick_target()

func loot_kind() -> String:
	return "glow"

func on_hurt() -> void:
	flash = 1.0
	state = State.FLEE

func build_model() -> void:
	# A common eastern firefly in flight (see models/firefly_model.gd). Its lantern material is the one
	# this script pulses, and its hind wings are the ones it flaps.
	model = FireflyModel.new()
	add_child(model)
	glow_mat = model.glow_mat
	wings = model.wings

	light = OmniLight3D.new()
	light.light_color = Color(0.8, 1.0, 0.3)
	light.omni_range = 7.0
	light.shadow_enabled = false
	light.position = Vector3(0, -0.1, 0.6)
	add_child(light)

func add_blob(mat: StandardMaterial3D, size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 6
	mi.mesh = sm
	mi.scale = size * 1.8
	mi.position = pos
	mi.material_override = mat
	add_child(mi)

func _physics_process(delta: float) -> void:
	delta = sim_delta(delta)
	if delta <= 0.0:
		return   # far from you: it moves on a later physics step (creature.gd sim_delta)
	if shelter_step(delta):
		return   # settling down into the grass at dawn, or rising out of it at dusk
	if not active:
		return   # asleep for the day
	if is_loaded.is_valid() and not is_loaded.call(global_position):
		return   # the ground here is not built yet, so wait
	time += delta
	var dist := INF
	if ant != null:
		dist = (ant.global_position - global_position).length()

	match state:
		State.DRIFT:
			if dist < FLEE_RANGE:
				state = State.FLEE
			else:
				drift(delta)
		State.FLEE:
			if dist > CALM_RANGE:
				state = State.DRIFT
				pick_target()
			else:
				var away := (global_position - ant.global_position).normalized()
				away.y += 0.35
				move(away.normalized() * FLEE_SPEED * delta)

	animate(delta)

# At dawn it drifts down into the grass by its home.
func go_home(d: Vector3, delta: float) -> void:
	var goal := d + Vector3(0, 0.3, 0)
	move((goal - global_position).limit_length(DRIFT_SPEED * 1.5 * delta))
	animate(delta)

func sink_depth() -> float:
	return 0.3

func drift(delta: float) -> void:
	if wait > 0.0:
		wait -= delta
		global_position.y += sin(time * 2.0 + phase) * 0.2 * delta   # hover and bob
		return
	var to_target := target - global_position
	if to_target.length() < 1.0:
		wait = randf_range(0.5, 2.0)
		pick_target()
		return
	move(to_target.normalized() * DRIFT_SPEED * delta)

func pick_target() -> void:
	var x := clampf(home.x + randf_range(-WANDER_RADIUS, WANDER_RADIUS), -FIELD_LIMIT, FIELD_LIMIT)
	var z := clampf(home.z + randf_range(-WANDER_RADIUS, WANDER_RADIUS), -FIELD_LIMIT, FIELD_LIMIT)
	var g := 40.0
	if ground_at.is_valid():
		g = ground_at.call(x, z)
	target = Vector3(x, g + randf_range(1.8, 6.0), z)

func move(step: Vector3) -> void:
	if step.length() < 0.0001:
		return
	# Face the way it flies. Far from the middle of the world a tiny step can round away to nothing,
	# and a straight up or down step has no direction to face, so those keep the old facing.
	var face := Vector3(step.x, 0.0, step.z)
	if face.length() > 0.001:
		basis = Basis.looking_at(face.normalized(), Vector3.UP)

	# Solid things in the way (trunks, boulders, ground) stop it, and it slides along them.
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step + step.normalized() * 0.7)
	q.collision_mask = 1
	if ant != null:
		q.exclude = [ant.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var n: Vector3 = hit["normal"]
		step = step.slide(n) + n * 0.02
		if state == State.DRIFT:
			wait = 0.0
			pick_target()   # find another way
	global_position += step
	# Stay above the ground and inside the world.
	var p := global_position
	p.x = clampf(p.x, -FIELD_LIMIT, FIELD_LIMIT)
	p.z = clampf(p.z, -FIELD_LIMIT, FIELD_LIMIT)
	if ground_at.is_valid():
		p.y = maxf(p.y, float(ground_at.call(p.x, p.z)) + 1.2)
	global_position = p

func animate_visuals(delta: float) -> void:
	animate(delta)

func animate(delta: float) -> void:
	var elapsed := animation_delta(delta)
	if elapsed > 0.0:
		model.animate(elapsed)
		model.flap(time)
	flash = maxf(0.0, flash - delta * 3.0)
	var pulse := 0.5 + 0.5 * sin(time * 3.0 + phase)
	glow_mat.emission_energy_multiplier = 1.0 + 2.0 * pulse + 3.0 * flash
	light.light_energy = 0.4 + 0.9 * pulse + flash
