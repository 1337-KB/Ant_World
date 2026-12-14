class_name BiomeHunter
extends Crawler

# The pseudoscorpion raises its pedipalps for a slow 0.8 s wind-up and snaps its claws.
# The mantis is an ambusher: it waits without wandering, swaying like a stem; when you come near it stalks in slow,
# rocking steps, its head turned to follow you. Its strike is two beats, the way a real one goes:
#   cock    a short 0.45 s wind-up: it rears up and draws its spined forelegs up and open
#   strike  0.09 s, nearly instant: the whole body lunges forward, the forelegs shoot out and snap shut
# The crosshair countdown runs over both, and turns red DODGE_CUE before the blow.

enum Kind { PSEUDOSCORPION, MANTIS }
enum State { IDLE, CHASE, WINDUP, RECOVER, STRIKE }

const WINDUP_TIME := 0.8         # the pseudoscorpion's
const MANTIS_COCK := 0.45        # the mantis's: drawing back...
const MANTIS_STRIKE := 0.09      # ...and the strike itself
const DODGE_CUE := 0.25
const ATTACK_RANGE := 2.7
const MANTIS_RANGE := 3.2        # the forelegs reach further
const MANTIS_LUNGE := 0.55       # how far the body throws itself forward on the strike
const MANTIS_STALK := 2.0
const RECOVERY := 1.2
const MantisModel := preload("res://creatures/models/orchid_mantis/orchid_mantis_model.gd")
const PseudoscorpionModel := preload("res://creatures/models/pseudoscorpion/pseudoscorpion_model.gd")

var kind := Kind.PSEUDOSCORPION
var state := State.IDLE
var windup := 0.0
var recovery := 0.0
var thought := false
var arms: Array[Node3D] = []
var legs: Array = []
var mantis_model: MantisModel   # the mantis's body and rig: the green praying mantis (orchid_mantis/orchid_mantis_model.gd)
var pincer_model: PseudoscorpionModel   # the pseudoscorpion's: a book scorpion (pseudoscorpion/pseudoscorpion_model.gd)
var model: RefCounted          # whichever of the two it has, so its legs fold in when it dies (death_anim.gd)
var warning := 0.0              # the mantis's wind-up pose, eased in and out
var claws := 0.0                # how far the pseudoscorpion's chelae gape, eased in and out
var strike_t := 0.0             # the mantis's strike, 0 to MANTIS_STRIKE
var sway_t := 0.0

func reach() -> float:
	return MANTIS_RANGE if kind == Kind.MANTIS else ATTACK_RANGE

# The whole warning, for the crosshair countdown (vital_arcs.gd).
func windup_time() -> float:
	return MANTIS_COCK + MANTIS_STRIKE if kind == Kind.MANTIS else WINDUP_TIME

# Seconds until the blow lands, while one is coming (the mantis's counts its strike too); -1 otherwise.
func attack_left() -> float:
	if state == State.WINDUP:
		return windup + (MANTIS_STRIKE if kind == Kind.MANTIS else 0.0)
	if state == State.STRIKE:
		return maxf(0.0, MANTIS_STRIKE - strike_t)
	return -1.0

func _ready() -> void:
	max_health = 55.0 if kind == Kind.MANTIS else 35.0
	body_radius = 0.8
	hit_radius = 1.0
	hit_offset = Vector3(0, 0.7, 0)
	wander_speed = 1.5
	wander_radius = 12.0
	super()

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	if kind == Kind.MANTIS:
		mantis_model = MantisModel.new()
		mantis_model.build(body_root, 1.0, false, MantisModel.GREEN)
		model = mantis_model
		arms = mantis_model.arms
		legs = mantis_model.legs
		return
	pincer_model = PseudoscorpionModel.new()
	pincer_model.build(body_root)
	model = pincer_model
	arms = pincer_model.arms
	legs = pincer_model.legs

func _physics_process(delta: float) -> void:
	thought = false
	super(delta)
	if sim_skip:
		return   # it did not move this step (creature.gd sim_delta)
	if (state == State.WINDUP or state == State.STRIKE) and not thought:
		state = State.IDLE
		windup = 0.0

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	thought = true
	match state:
		State.IDLE:
			if dist < (6.0 if kind == Kind.MANTIS else 9.0) and can_see_ant():
				state = State.CHASE
			elif kind == Kind.PSEUDOSCORPION:
				wander(delta)
		State.CHASE:
			if dist > 14.0 or ant_hidden():
				state = State.IDLE
			elif dist <= reach():
				state = State.WINDUP
				windup = MANTIS_COCK if kind == Kind.MANTIS else WINDUP_TIME
				face(to_ant)
			else:
				walk_toward(ant.global_position, MANTIS_STALK if kind == Kind.MANTIS else 4.0, delta)
		State.WINDUP:
			face(to_ant)
			if dist > reach() * 1.5 or ant_hidden():
				state = State.IDLE
			else:
				windup -= delta
				if windup <= 0.0:
					if kind == Kind.MANTIS:
						state = State.STRIKE   # no more turning: once it goes, it goes where it was aimed
						strike_t = 0.0
					else:
						land_blow(dist)
		State.STRIKE:
			strike_t += delta
			if strike_t >= MANTIS_STRIKE:
				land_blow(dist)
		State.RECOVER:
			recovery -= delta
			if recovery <= 0.0:
				state = State.IDLE

func land_blow(dist: float) -> void:
	if dist <= reach() * 1.5:
		ant.take_damage(14.0 if kind == Kind.MANTIS else 8.0, global_position)
	state = State.RECOVER
	recovery = RECOVERY

func animate(delta: float) -> void:
	var raised := state == State.WINDUP
	if mantis_model != null:
		animate_mantis(delta)
		return
	# The pseudoscorpion raises its pedipalps and opens its claws as its warning, tipping forward onto them.
	for arm in arms:
		arm.rotation.x = lerpf(arm.rotation.x, 0.7 if raised else 0.0, minf(1.0, delta * 8.0))
	body_root.rotation.x = lerpf(body_root.rotation.x, -0.2 if raised else 0.0, minf(1.0, delta * 8.0))
	claws = move_toward(claws, 1.0 if raised else 0.0, delta * 5.0)
	pincer_model.open_claws(claws)
	pincer_model.walk(cur_speed, delta, moving)

# The mantis on its rig: pose(rear, strike, display) blends the neck rising, the forelegs shooting forward and the
# threat display (forelegs raised and spread). Cocked is reared with the forelegs drawn up and half open; the strike
# throws them forward with the body behind them, and the tibias snap shut at the end of it.
func animate_mantis(delta: float) -> void:
	sway_t += delta
	var rear := 0.0
	var strike := 0.0
	var display := 0.0
	var lunge := 0.0
	var snap := false
	var k := 10.0                 # how fast the pose follows
	match state:
		State.WINDUP:
			var c := smoothstep(0.0, 0.75, 1.0 - windup / MANTIS_COCK)
			rear = c
			display = 0.45 * c
			lunge = -0.12 * c     # it draws back a little before it goes
			k = 14.0
		State.STRIKE:
			var t := clampf(strike_t / MANTIS_STRIKE, 0.0, 1.0)
			rear = 1.0 - 0.6 * t
			strike = t
			display = 0.45 * (1.0 - t)
			lunge = MANTIS_LUNGE * t
			snap = t > 0.65
			k = 200.0             # no easing: the strike is meant to be nearly instant
		State.RECOVER:
			var held := recovery > RECOVERY - 0.2   # holds out where it struck for a moment...
			strike = 1.0 if held else 0.0
			lunge = MANTIS_LUNGE if held else 0.0
			snap = held
			k = 40.0 if held else 4.0                # ...then slowly folds back
	var f := minf(1.0, delta * k)
	warning = lerpf(warning, rear, f)
	claws = lerpf(claws, strike, f)                  # the mantis has no claws to open: reused for the strike pose
	var shown_display := lerpf(0.0, display, 1.0) if state != State.IDLE else 0.0
	var look := Vector2.ZERO
	if is_instance_valid(ant) and state != State.IDLE:
		var local := to_local(ant.global_position)
		look.x = clampf(atan2(-local.x, -local.z), -0.7, 0.7)   # the head turns to watch you
	mantis_model.pose(warning, claws, shown_display, look)
	if snap:
		for tib in mantis_model.tibiae:
			tib.rotation.x = 0.0
	body_root.position.z = lerpf(body_root.position.z, -lunge * size, f)
	# Still but for a slow sway like a grass stem; it rocks as it stalks.
	var sway := sin(sway_t * 1.3) * 0.04 + sin(sway_t * 3.1) * 0.015
	if state == State.CHASE:
		sway = sin(sway_t * 4.5) * 0.08
	body_root.rotation.z = lerpf(body_root.rotation.z, sway, minf(1.0, delta * 4.0))
	mantis_model.walk(cur_speed, delta, moving)
