class_name TermiteSoldier
extends Crawler

# A termite soldier: a big orange head with long jaws.
#
# At its mound (mound_defense.gd) it keeps a guard post, handed out in a fixed order, and walks a fixed
# round from it, so you can watch a guard go round and time your way past; the royal guard stands by the
# queen instead. It sees what is in front of its head, or feels you right behind it, never through walls,
# and not at all while you wear termite scent (mound_raid.gd). A soldier that finds you while the mound is calm drums the
# alarm with its head for a few seconds first: kill it before it finishes and the rest never hear. Once
# the alarm sounds, the few soldiers nearest to it hunt you, feeling where you are through the mound and
# coming down the tunnels (mound_nav.gd), and after a while the royal guard closes ranks in the queen's
# antechamber, facing the way in. Stay out of their sight long enough and the mound calms down.
# Its head is armoured: blows from the front do half damage and from behind half as much again, and one
# that has not noticed you takes two and a half times as much for the first moment after the first blow
# (it is still turning round); killed before it can drum, it makes no sound.
#
# Nearby soldiers approach from the sides while the closest presses forward; their jaws open before each
# bite. It gives up (and goes back to its post) if you get far from the mound. It is a little slower than
# a walking ant, so running away works. If the queen dies, soldiers fade away. Night raiders (raids.gd)
# use the same body with a stand-in colony and keep the simpler ways in skirmish().

enum State { GUARD, CHASE, ATTACK, RETURN, WINDUP, DRUM, HOLD }

const FEEL_RANGE := 45.0      # a raider's stand-in colony: inside it, soldiers this far away come for you
const DIRECT_RANGE := 7.0     # this close and in sight, it goes straight at you

const SIGHT_RANGE := 14.0
const SIGHT_CONE := 0.34      # at its mound it sees only ahead: within about 70 degrees of where its head points
const TOUCH_RANGE := 2.2      # this close it feels you, behind it or even round a corner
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
const LOSE_AFTER := 4.0       # one that is not hunting you gives up this long after it last saw you
const HOLD_REACH := 6.0       # at lockdown the royal guard leaves its line only for an ant this close to it
const ROUND_WAIT := 3.0       # seconds a guard waits at each stop on its round
const POPUP_GAP := 0.6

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
# At its mound (population.gd sets the first three):
var post := 0                 # its guard post, an index into the colony's posts
var post_slot := 0            # how many soldiers already kept that post when it took it
var royal := false            # the royal guard: posts by the queen, and never sent hunting
var drum_left := 0.0
var lost_for := 0.0           # seconds since it last had you in sight
var last_known := Vector3.INF
var round_pts: Array = []
var round_i := 0
var round_wait := 0.0
var hold_at := Vector3.INF
var hold_face := Vector3.ZERO
var alert_mark: Label3D
var popup_cd := 0.0
var surprised_until := -INF   # caught unawares: blows land as an ambush until then

func _ready() -> void:
	max_health = 70.0
	body_radius = 0.5
	bar_height = 1.3
	wander_speed = 1.8
	wander_radius = 4.0
	wall_climber = true   # termites climb walls and ceilings like the ant (creature.gd)
	super()

func loot_kind() -> String:
	if colony.get("dead", false):
		return ""
	return "pebble"

func now() -> float:
	return Time.get_ticks_msec() / 1000.0

# At its own mound (not a raider's stand-in colony).
func at_mound() -> bool:
	return MoundDefense.is_mound(colony) and not is_raider()

# Has it noticed you? One on guard, or on its way back to its post, has not.
func aware() -> bool:
	return state != State.GUARD and state != State.RETURN

# Blows on a soldier at its mound go through its armour, by where you stand (mound_defense.gd).
func take_damage(amount: float) -> void:
	if at_mound() and not is_boss and not dead and ant != null and not colony.get("dead", false) \
			and global_position.distance_to(ant.global_position) < MoundDefense.ARMOUR_REACH:
		var t := MoundDefense.now()
		if not aware():
			surprised_until = t + MoundDefense.SURPRISE_TIME
		var mult := MoundDefense.armour_mult(forward, up, global_position, ant.global_position, t >= surprised_until)
		if mult != 1.0 and popup_cd <= 0.0:
			popup_cd = POPUP_GAP
			MoundDefense.popup(self, mult)
		amount *= mult
	super(amount)

func on_hurt() -> void:
	if not at_mound():
		colony["alarm_until"] = now() + 25.0
		if state == State.GUARD or state == State.RETURN:
			begin_chase()
		return
	if health <= 0.0:
		return   # killed: one that had not noticed you dies without a sound
	if ant != null:
		last_known = ant.global_position
		lost_for = 0.0
	if state == State.GUARD or state == State.RETURN:
		notice()

func die() -> void:
	if alert_mark != null:
		alert_mark.visible = false
	super()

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
	popup_cd -= delta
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

	if at_mound():
		defend(delta, to_ant, dist)
	else:
		skirmish(delta, to_ant, dist)

# At its own mound: keep its round, drum the alarm when it finds you, hunt you when sent, and hold the
# line at lockdown (mound_defense.gd).
func defend(delta: float, to_ant: Vector3, dist: float) -> void:
	var t := MoundDefense.now()
	MoundDefense.tick(colony, t)
	var stage := MoundDefense.stage(colony)
	var sees := senses_ant(dist)
	if sees:
		last_known = ant.global_position
		lost_for = 0.0
		if stage != MoundDefense.Stage.CALM:
			MoundDefense.saw_ant(colony, t)
	else:
		lost_for += delta
	var center: Vector3 = colony["center"]
	var ant_off := Vector2(ant.global_position.x - center.x, ant.global_position.z - center.z).length()
	var leash := LEASH if stage == MoundDefense.Stage.CALM else ALARM_LEASH
	var hunt := hunting(stage, dist)
	match state:
		State.GUARD, State.RETURN:
			if sees and ant_off < leash:
				notice()
			elif hunt:
				begin_chase()
			elif royal and stage == MoundDefense.Stage.LOCKDOWN:
				state = State.HOLD
				nav().clear()
			elif state == State.RETURN:
				go_back(delta)
			else:
				keep_round(delta)
		State.DRUM:
			drum_left -= delta
			if stage != MoundDefense.Stage.CALM:
				drum_left = 0.0   # the alarm is sounding already: no need to finish
			if drum_left <= 0.0:
				MoundDefense.raise_alarm(colony, global_position, t)
				MoundDefense.enlist(colony, self)
				begin_chase()
		State.HOLD:
			if stage == MoundDefense.Stage.CALM:
				state = State.RETURN
				hold_at = Vector3.INF
				nav().clear()
			elif sees and dist < ATTACK_RANGE:
				state = State.ATTACK
			else:
				hold_line(delta)
		State.CHASE:
			if royal and stage == MoundDefense.Stage.LOCKDOWN and ant.global_position.distance_to(hold_point()) > HOLD_REACH:
				state = State.HOLD
				nav().clear()
			elif not sees and not hunt and (lost_for > LOSE_AFTER or last_known == Vector3.INF):
				state = State.RETURN
				nav().clear()
			elif (sees or hunt) and (ant_off > leash + 10.0 or dist > 70.0):
				state = State.RETURN
				nav().clear()
			elif sees and dist < ATTACK_RANGE:
				state = State.ATTACK
			elif sees and dist < DIRECT_RANGE and can_see_ant() and not climbing and not above_me(ant.global_position):
				walk_toward(flank_goal(dist), CHASE_SPEED, delta)
			else:
				# To you if it can see or feel you, or else to where it last saw you.
				var goal := ant.global_position if (sees or hunt) else last_known
				var goal_in := MoundNav.inside(colony, goal)
				if (sees or hunt) and (climbing or above_me(goal)):
					walk_toward(goal, CHASE_SPEED, delta)   # up the wall and onto the roof after you (creature.gd wall_climber)
				elif goal_in or MoundNav.inside(colony, global_position):
					# Through the tunnels: to the goal inside, or out of the door to one outside.
					nav().go(goal if goal_in else Vector3(colony["entrance_out"]), CHASE_SPEED, delta, 1.0)
				else:
					walk_toward(goal, CHASE_SPEED, delta)
				if not sees and not hunt and global_position.distance_to(goal) < 2.0:
					last_known = Vector3.INF   # nobody here: it gives up and goes back
		State.ATTACK, State.WINDUP:
			bite(delta, to_ant, dist)

# You are up a wall or on the roof close by: it climbs after you instead of standing underneath (creature.gd
# wall_climber), since the tunnels' route ends right below you.
func above_me(p: Vector3) -> bool:
	return p.y > global_position.y + 2.0 and Vector2(p.x - global_position.x, p.z - global_position.z).length() < 9.0

# Sees you in front of it, or feels you right against it. Not while you hide in a bush or wear termite scent.
func senses_ant(dist: float) -> bool:
	if ant == null or ant_hidden() or ant.disguise > 0.0:
		return false
	if dist < TOUCH_RANGE:
		return true
	var to := ant.global_position - global_position
	return dist < SIGHT_RANGE and forward.dot(to.normalized()) > SIGHT_CONE and can_see_ant()

# While the alarm sounds, the soldiers sent after you feel where you are through the mound.
func hunting(stage: int, dist: float) -> bool:
	return stage != MoundDefense.Stage.CALM and not royal and dist < MoundDefense.HUNT_RANGE \
			and MoundDefense.is_hunter(colony, self) and not ant_hidden() and ant.disguise <= 0.0

# It has just found you. While the mound is calm it stops to drum the alarm first.
func notice() -> void:
	if MoundDefense.stage(colony) == MoundDefense.Stage.CALM:
		state = State.DRUM
		drum_left = MoundDefense.DRUM_TIME
		nav().clear()
	else:
		MoundDefense.enlist(colony, self)
		begin_chase()

# A worker ran to tell it where it saw you.
func warned(at: Vector3) -> void:
	last_known = at
	lost_for = 0.0
	if state == State.GUARD or state == State.RETURN:
		notice()

# On guard: walks its fixed round from its post, waiting a moment at each stop. The royal guard stands at
# its post by the queen.
func keep_round(delta: float) -> void:
	if not MoundNav.inside(colony, home):
		patrol(delta)   # a post outside the tunnels: it paces round it
		return
	if royal:
		if global_position.distance_to(home) > 1.5:
			nav().go(home, wander_speed, delta)
		return
	if round_pts.is_empty():
		round_pts = MoundDefense.round_for(colony, home, post)
		round_i = post_slot % round_pts.size()
	if round_wait > 0.0:
		round_wait -= delta
		return
	if nav().go(round_pts[round_i], wander_speed, delta):
		round_i = (round_i + 1) % round_pts.size()
		round_wait = ROUND_WAIT

func go_back(delta: float) -> void:
	var back := false
	if MoundNav.inside(colony, global_position) or MoundNav.inside(colony, home):
		back = nav().go(home, RETURN_SPEED, delta)
	else:
		walk_toward(home, RETURN_SPEED, delta)
	if back or global_position.distance_to(home) < 3.0:
		state = State.GUARD
		round_wait = 0.0
		nav().clear()

# Its place in the royal guard's line across the antechamber at lockdown.
func hold_point() -> Vector3:
	if hold_at == Vector3.INF:
		var spot := MoundDefense.hold_spot(colony, self)
		hold_at = spot[0]
		hold_face = spot[1]
	return hold_at

func hold_line(delta: float) -> void:
	var spot := hold_point()
	if global_position.distance_to(spot) > 1.0:
		nav().go(spot, RETURN_SPEED, delta)
	else:
		face(hold_face)   # armoured head toward the way in

# The old, simpler ways, for a raider's stand-in colony.
func skirmish(delta: float, to_ant: Vector3, dist: float) -> void:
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
			elif climbing or above_me(ant.global_position):
				walk_toward(ant.global_position, CHASE_SPEED, delta)   # up the wall and onto the roof after you
			elif dist < DIRECT_RANGE and can_see_ant():
				walk_toward(flank_goal(dist), CHASE_SPEED, delta)
			elif ant_in or me_in:
				# Through the tunnels: to you if you are inside, or out of the door if you are not.
				nav().go(ant.global_position if ant_in else Vector3(colony["entrance_out"]), CHASE_SPEED, delta, 1.0)
			else:
				walk_toward(ant.global_position, CHASE_SPEED, delta)
		State.ATTACK, State.WINDUP:
			bite(delta, to_ant, dist)
		State.RETURN:
			var back := nav().go(home, RETURN_SPEED, delta) if (me_in or MoundNav.inside(colony, home)) else false
			if not me_in and not MoundNav.inside(colony, home):
				walk_toward(home, RETURN_SPEED, delta)
			if back or global_position.distance_to(home) < 3.0:
				state = State.GUARD
				patrol_to = Vector3.INF
			elif (dist < SIGHT_RANGE * 0.7 and ant_off < leash and can_see_ant()) or (ant_in and dist < FEEL_RANGE):
				begin_chase()

# Close enough to bite: the jaws open wide first (WINDUP), then snap shut on you if you are still there.
func bite(delta: float, to_ant: Vector3, dist: float) -> void:
	face(to_ant)
	if ant_hidden() or dist > ATTACK_RANGE * 1.5:
		state = State.CHASE
	elif state == State.ATTACK:
		if bite_cd <= 0.0:
			bite_cd = BITE_INTERVAL if is_boss else REGULAR_BITE_INTERVAL
			if is_boss:
				ant.take_damage(DAMAGE, global_position)
			else:
				state = State.WINDUP
				bite_windup = BITE_WINDUP
	else:
		bite_windup -= delta
		if bite_windup <= 0.0:
			if dist < ATTACK_RANGE * 1.5 and can_see_ant():
				ant.take_damage(DAMAGE, global_position)
			state = State.ATTACK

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
	model.drum = 1.0 if state == State.DRUM else 0.0
	model.animate(delta, speed / (MODEL_SCALE * size))
	show_alert()

# A "!" over a soldier drumming the alarm, seen through walls, turning from yellow to red as it nears
# the end.
func show_alert() -> void:
	var on := state == State.DRUM and not dead
	if alert_mark == null:
		if not on:
			return
		alert_mark = Label3D.new()
		alert_mark.text = "!"
		alert_mark.font_size = 100
		alert_mark.outline_size = 12
		alert_mark.pixel_size = 0.01
		alert_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		alert_mark.no_depth_test = true
		alert_mark.position = Vector3(0, 2.4, 0)
		add_child(alert_mark)
	alert_mark.visible = on
	if on:
		var k := 1.0 - clampf(drum_left / MoundDefense.DRUM_TIME, 0.0, 1.0)
		alert_mark.modulate = Color(1.0, lerpf(0.85, 0.15, k), 0.1)
