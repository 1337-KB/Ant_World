class_name TermiteSoldier
extends Crawler

# A termite soldier: a big orange head with long jaws. It patrols the tunnels and rooms around its
# guard post. It chases ants that come near, and once you are inside the mound every soldier within
# reach knows (they feel you through the walls) and comes for you down the tunnels (mound_nav.gd),
# instead of standing at a wall it cannot see through. Nearby soldiers approach from the sides
# while the closest presses forward; their jaws open before each bite.
# It gives up (and goes back to its post) if you get far from the mound. It is a little slower
# than a walking ant, so running away works. If the queen dies, soldiers fade away.

enum State { GUARD, CHASE, ATTACK, RETURN, WINDUP }

const FEEL_RANGE := 45.0      # inside the mound, soldiers this far away by the tunnels come for you
const DIRECT_RANGE := 7.0     # this close and in sight, it goes straight at you

const SIGHT_RANGE := 14.0
const ATTACK_RANGE := 1.7
const DAMAGE := 8.0
const BITE_INTERVAL := 1.1
const REGULAR_BITE_INTERVAL := 1.35
const BITE_WINDUP := 0.45
const CHASE_SPEED := 5.2
const FLANK_RADIUS := 2.5
const FLANK_MIN_DIST := 3.0
const RETURN_SPEED := 6.0
const LEASH := 55.0           # does not chase an ant that is farther than this from the mound
const ALARM_LEASH := 80.0     # during an alarm, it chases farther

static var passive := false  # when true, soldiers never attack (toggled with [P] in main)
var colony: Dictionary
var state := State.GUARD
var bite_cd := 0.0
var bite_windup := 0.0
var fade_after := -1.0
var head: Node3D
var model: TermiteModel
var last_pos := Vector3.ZERO
var walker: MoundNav.Walker
var patrol_to := Vector3.INF
var patrol_wait := 0.0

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
		begin_chase()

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
		state = State.GUARD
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
		patrol(delta)
		return

	var center: Vector3 = colony["center"]
	var ant_off := Vector2(ant.global_position.x - center.x, ant.global_position.z - center.z).length()
	var alarmed := now() < float(colony["alarm_until"])
	var leash := ALARM_LEASH if alarmed else LEASH
	var ant_in := not ant_hidden() and MoundNav.inside(colony, ant.global_position)
	var me_in := MoundNav.inside(colony, global_position)
	if ant_in:
		colony["alarm_until"] = maxf(float(colony["alarm_until"]), now() + 10.0)   # you are in the mound

	match state:
		State.GUARD:
			if dist < SIGHT_RANGE and ant_off < leash and can_see_ant():
				begin_chase()
			elif ant_in and dist < FEEL_RANGE:
				begin_chase()
			elif alarmed and ant_off < leash and dist < 60.0 and not ant_hidden():
				begin_chase()
			else:
				patrol(delta)
		State.CHASE:
			if ant_hidden() or (not ant_in and (ant_off > leash + 10.0 or dist > 70.0)):
				state = State.RETURN
				nav().clear()
			elif dist < ATTACK_RANGE:
				state = State.ATTACK
			elif dist < DIRECT_RANGE and can_see_ant():
				walk_toward(flank_goal(dist), CHASE_SPEED, delta)
			elif ant_in or me_in:
				# Through the tunnels: to you if you are inside, or out of the door if you are not.
				nav().go(ant.global_position if ant_in else Vector3(colony["entrance_out"]), CHASE_SPEED, delta, 1.0)
			else:
				walk_toward(ant.global_position, CHASE_SPEED, delta)
		State.ATTACK:
			face(to_ant)
			if ant_hidden() or dist > ATTACK_RANGE * 1.5:
				state = State.CHASE
			elif bite_cd <= 0.0:
				bite_cd = BITE_INTERVAL if is_boss else REGULAR_BITE_INTERVAL
				if is_boss:
					ant.take_damage(DAMAGE, global_position)
				else:
					state = State.WINDUP
					bite_windup = BITE_WINDUP
		State.WINDUP:
			face(to_ant)
			if ant_hidden() or dist > ATTACK_RANGE * 1.5:
				state = State.CHASE
			else:
				bite_windup -= delta
				if bite_windup <= 0.0:
					if dist < ATTACK_RANGE * 1.5 and can_see_ant():
						ant.take_damage(DAMAGE, global_position)
					state = State.ATTACK
		State.RETURN:
			var back := nav().go(home, RETURN_SPEED, delta) if (me_in or MoundNav.inside(colony, home)) else false
			if not me_in and not MoundNav.inside(colony, home):
				walk_toward(home, RETURN_SPEED, delta)
			if back or global_position.distance_to(home) < 3.0:
				state = State.GUARD
				patrol_to = Vector3.INF
			elif (dist < SIGHT_RANGE * 0.7 and ant_off < leash and can_see_ant()) or (ant_in and dist < FEEL_RANGE):
				begin_chase()

func begin_chase() -> void:
	state = State.CHASE
	nav().clear()

func flank_goal(dist: float) -> Vector3:
	if is_boss or dist <= FLANK_MIN_DIST:
		return ant.global_position
	var leader: TermiteSoldier = self
	var closest := dist
	for c in Registry.of("creatures"):
		if not c is TermiteSoldier or c == self:
			continue
		var ally := c as TermiteSoldier
		if ally.dead or not ally.active or ally.is_boss or ally.ant != ant or ally.is_queued_for_deletion():
			continue
		if ally.state not in [State.CHASE, State.ATTACK, State.WINDUP]:
			continue
		if is_raider() != ally.is_raider():
			continue
		if is_raider():
			if raid_queen != ally.raid_queen or not ally.raid_fighting:
				continue
		elif not is_same(colony, ally.colony):
			continue
		if absf(ally.global_position.y - global_position.y) > 3.0:
			continue
		var ally_dist := ally.global_position.distance_to(ant.global_position)
		if ally_dist < closest or (is_equal_approx(ally_dist, closest) and ally.get_instance_id() < leader.get_instance_id()):
			leader = ally
			closest = ally_dist
	if leader == self or closest > DIRECT_RANGE or not leader.can_see_ant():
		return ant.global_position
	var approach := ant.global_position - leader.global_position
	approach -= up * approach.dot(up)
	if approach.length_squared() < 0.01:
		return ant.global_position
	var side := approach.normalized().cross(up).normalized()
	var offset := global_position - ant.global_position
	var sign_side := 1.0 if offset.dot(side) > 0.01 else -1.0 if offset.dot(side) < -0.01 else (1.0 if get_instance_id() % 2 == 0 else -1.0)
	var goal := ant.global_position + side * sign_side * FLANK_RADIUS
	var direction := goal - global_position
	if not room_at(goal) or (direction.length_squared() > 0.01 and blocked(direction.normalized(), minf(direction.length(), 1.5), true)):
		return ant.global_position
	return goal

func nav() -> MoundNav.Walker:
	if walker == null:
		walker = MoundNav.Walker.new(self, colony)
	return walker

# On guard: walks the tunnels and rooms near its post, stops a while, then walks on. A post
# outside the tunnels (none, usually) is guarded by pacing around it.
func patrol(delta: float) -> void:
	if not MoundNav.inside(colony, home):
		wander(delta)
		return
	if patrol_wait > 0.0:
		patrol_wait -= delta
		return
	if patrol_to == Vector3.INF:
		patrol_to = MoundNav.spot_near(colony, home, 14.0)
		nav().clear()
	if nav().go(patrol_to, wander_speed, delta):
		patrol_to = Vector3.INF
		patrol_wait = randf_range(2.0, 6.0)

func animate(delta: float) -> void:
	var speed := (global_position - last_pos).length() / maxf(delta, 0.0001) if moving else 0.0
	last_pos = global_position
	# The head jerks forward with each bite, jaws wide.
	var lunge := 0.0
	model.jaw_prepare = 0.0
	if state == State.WINDUP:
		model.jaw_prepare = clampf(1.0 - bite_windup / BITE_WINDUP, 0.0, 1.0)
		lunge = -0.35 * model.jaw_prepare
	if state == State.ATTACK:
		var interval := BITE_INTERVAL if is_boss else REGULAR_BITE_INTERVAL
		lunge = maxf(0.0, 1.0 - absf(bite_cd / interval * 2.0 - 1.0)) * 0.35
	model.lunge = lunge / MODEL_SCALE
	model.animate(delta, speed / (MODEL_SCALE * size))
