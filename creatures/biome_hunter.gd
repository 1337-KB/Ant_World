class_name BiomeHunter
extends Crawler

enum Kind { PSEUDOSCORPION, MANTIS }
enum State { IDLE, CHASE, WINDUP, RECOVER }

const WINDUP_TIME := 0.8
const DODGE_CUE := 0.25
const ATTACK_RANGE := 2.7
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
	if state == State.WINDUP and not thought:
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
			elif dist <= ATTACK_RANGE:
				state = State.WINDUP
				windup = WINDUP_TIME
				face(to_ant)
			else:
				walk_toward(ant.global_position, 5.0 if kind == Kind.MANTIS else 4.0, delta)
		State.WINDUP:
			face(to_ant)
			if dist > ATTACK_RANGE * 1.5 or ant_hidden():
				state = State.IDLE
			else:
				windup -= delta
				if windup <= 0.0:
					if dist <= ATTACK_RANGE * 1.5:
						ant.take_damage(14.0 if kind == Kind.MANTIS else 8.0, global_position)
					state = State.RECOVER
					recovery = RECOVERY
		State.RECOVER:
			recovery -= delta
			if recovery <= 0.0:
				state = State.IDLE

func animate(delta: float) -> void:
	var raised := state == State.WINDUP
	if mantis_model != null:
		# The mantis rears up and opens its forelegs as its warning, then walks on its own rig.
		warning = move_toward(warning, 1.0 if raised else 0.0, delta * 4.0)
		mantis_model.pose(warning, 0.0, warning * 0.3)
		mantis_model.walk(cur_speed, delta, moving)
		return
	# The pseudoscorpion raises its pedipalps and opens its claws as its warning, tipping forward onto them.
	for arm in arms:
		arm.rotation.x = lerpf(arm.rotation.x, 0.7 if raised else 0.0, minf(1.0, delta * 8.0))
	body_root.rotation.x = lerpf(body_root.rotation.x, -0.2 if raised else 0.0, minf(1.0, delta * 8.0))
	claws = move_toward(claws, 1.0 if raised else 0.0, delta * 5.0)
	pincer_model.open_claws(claws)
	pincer_model.walk(cur_speed, delta, moving)
