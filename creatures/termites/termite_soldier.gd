class_name TermiteSoldier
extends Crawler

# A termite soldier: a big orange head with long jaws. It never leaves the mound's guard posts
# unless something threatens the colony. It chases ants that come near, rushes to anywhere
# the alarm was raised, and gives up (and returns to its post) if you get far from the mound.
# It is a little slower than a walking ant, so running away works. If the queen dies, soldiers
# lose their purpose and fade away.

enum State { GUARD, CHASE, ATTACK, RETURN }

const SIGHT_RANGE := 14.0
const ATTACK_RANGE := 1.7
const DAMAGE := 8.0
const BITE_INTERVAL := 1.1
const CHASE_SPEED := 5.2
const RETURN_SPEED := 6.0
const LEASH := 55.0           # does not chase an ant that is farther than this from the mound
const ALARM_LEASH := 80.0     # during an alarm, it chases farther

static var passive := false  # when true, soldiers never attack (toggled with [P] in main)
var colony: Dictionary
var state := State.GUARD
var bite_cd := 0.0
var fade_after := -1.0
var head: Node3D
var model: TermiteModel
var last_pos := Vector3.ZERO

func _ready() -> void:
	max_health = 70.0
	body_radius = 0.5
	bar_height = 1.3
	wander_speed = 1.8
	wander_radius = 4.0
	super()

func loot_kind() -> String:
	if colony.get("dead", false):
		return ""
	return "pebble"

func now() -> float:
	return Time.get_ticks_msec() / 1000.0

func on_hurt() -> void:
	colony["alarm_until"] = now() + 25.0
	if state == State.GUARD or state == State.RETURN:
		state = State.CHASE

const MODEL_SCALE := 0.9   # the termite body (see termite_model.gd) at this size is about 2 units long with its jaws, a little bigger than your ant

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	model = TermiteModel.new()
	model.caste = TermiteModel.SOLDIER
	model.scale = Vector3.ONE * MODEL_SCALE
	model.position = Vector3(0, -TermiteModel.GROUND * MODEL_SCALE, 0)   # feet on the creature's ground
	body_root.add_child(model)
	head = model.head_pivot
	last_pos = global_position

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	bite_cd -= delta
	if colony.get("dead", false):
		if fade_after < 0.0:
			fade_after = randf_range(15.0, 50.0)
		fade_after -= delta
		if fade_after <= 0.0:
			take_damage(9999.0)
			return
		wander(delta)
		return

	if passive:
		state = State.GUARD
		if global_position.distance_to(home) > 8.0:
			walk_toward(home, RETURN_SPEED, delta)
		else:
			wander(delta)
		return

	var center: Vector3 = colony["center"]
	var ant_off := Vector2(ant.global_position.x - center.x, ant.global_position.z - center.z).length()
	var alarmed := now() < float(colony["alarm_until"])
	var leash := ALARM_LEASH if alarmed else LEASH

	match state:
		State.GUARD:
			if dist < SIGHT_RANGE and ant_off < leash and can_see_ant():
				state = State.CHASE
			elif alarmed and ant_off < leash and dist < 60.0 and not ant_hidden():
				state = State.CHASE
			else:
				wander(delta)
		State.CHASE:
			if ant_off > leash + 10.0 or dist > 70.0 or ant_hidden():
				state = State.RETURN
			elif dist < ATTACK_RANGE:
				state = State.ATTACK
			else:
				walk_toward(ant.global_position, CHASE_SPEED, delta)
		State.ATTACK:
			face(to_ant)
			if dist > ATTACK_RANGE * 1.5:
				state = State.CHASE
			elif bite_cd <= 0.0:
				bite_cd = BITE_INTERVAL
				ant.take_damage(DAMAGE)
		State.RETURN:
			walk_toward(home, RETURN_SPEED, delta)
			if global_position.distance_to(home) < 3.0:
				state = State.GUARD
				pick_target()
			elif dist < SIGHT_RANGE * 0.7 and ant_off < leash and can_see_ant():
				state = State.CHASE

func animate(delta: float) -> void:
	var speed := (global_position - last_pos).length() / maxf(delta, 0.0001) if moving else 0.0
	last_pos = global_position
	# The head jerks forward with each bite, jaws wide.
	var lunge := 0.0
	if state == State.ATTACK:
		lunge = maxf(0.0, 1.0 - absf(bite_cd / BITE_INTERVAL * 2.0 - 1.0)) * 0.35
	model.lunge = lunge / MODEL_SCALE
	model.animate(delta, speed / (MODEL_SCALE * size))
