class_name Beetle
extends Crawler

# A day beetle in a hard shell. It ignores you until you come close, then rears up and
# charges in a straight line. Dodge sideways and it crashes past, then rests, tired, with its
# shell open. Its armor cuts most damage while it is on its feet, but not while it rests.
# It only goes for ants, never the queen. Killing one drops resin.

enum State { WANDER, WINDUP, CHARGE, RECOVER, CURL, ROLL, STUN, SLAM_WIND, KICK, STALK }

const SIGHT_RANGE := 13.0
const WINDUP_TIME := 0.9      # how long it rears up before charging, your cue to move
const CHARGE_SPEED := 10.0    # faster than a sprinting ant, but only for a short run
const CHARGE_TIME := 1.1
const RECOVER_TIME := 2.2     # how long it is tired after a charge
const HIT_RANGE := 2.1
const HIT_DAMAGE := 16.0
const CURL_TIME := 1.0        # boss only: it tucks into a ball before rolling, your cue to get ready
const ROLL_TIME := 6.0        # how long it rolls
const ROLL_SPEED := 11.0
const ROLL_TURN := 1.0        # radians per second it can steer toward you: wide arcs, so you can sidestep
const ROLL_DAMAGE := 14.0
const ROLL_HIT_GAP := 0.7     # seconds between hits while it rolls over you
const ROLL_DIZZY := 3.0       # how long it lies dazed, shell open, afterwards
# Boss only: hitting a wall, tree or rock during a charge or roll stuns it and cracks its shell
# (more damage gets through every time). It also slams the ground around itself.
const WALL_STUN_TIME := 3.0
const CRACK_ARMOR := 0.12     # armor lost per crack
const MAX_CRACKS := 5
const SLAM_WINDUP := 1.1
const SLAM_RADIUS := 7.0
const SLAM_DAMAGE := 20.0
const ARMOR := 0.35           # fraction of damage that gets through while armored

# The Ironback's temper (boss only). It does not stand and take it:
#   - once the fight starts it never loses interest while you are within ENGAGE_RANGE
#   - it rests only briefly between charges, and charges from further away, running longer to reach you
#   - out of reach (far off, or up on a rock or tree) it turns its back and kicks clods of dirt at you
#   - its slam shakes whatever you stand on: up on a rock inside the ring, you are thrown off
#   - FRUSTRATED: when it has gone a while without hurting you, it chains charges back to back
#   - below DESPERATE of its health it charges faster, rolls more often and barely rests
const BOSS_SIGHT := 30.0
const ENGAGE_RANGE := 70.0
const FRUSTRATED_AFTER := 5.0
const DESPERATE := 0.3
const BOSS_WINDUP := 0.75
const CHAIN_WINDUP := 0.45     # the quick rear between chained charges
const BOSS_RECOVER := 1.3
const BOSS_CHARGE_MAX := 2.3   # a long charge to close the gap from far off
const KICK_WINDUP := 0.65      # it turns its back and digs in: your cue
const KICK_GAP := 0.22
const KICK_COUNT := 4
const KICK_RANGE := 15.0       # further than this it may kick instead of charging
const KICK_CD := 4.0
const UP_HIGH := 1.6           # you are this far above the ground: a charge cannot reach you

var state := State.WANDER
var timer := 0.0
var charge_dir := Vector3.FORWARD
var hit_done := false
var cracks := 0
var roll_unlocked := false    # boss: below half health it learns to roll
var charges_since_roll := 0
var roll_dir := Vector3.FORWARD
var roll_hit_cd := 0.0
var roll_blocked := 0.0
var roll_spin := 0.0
var head: Node3D
var shell: Node3D
var model: BeetleModel
var last_pos := Vector3.ZERO
var legs: Array = []          # each: {"node": Node3D, "side": float, "phase": float}
var engaged := false          # boss: in a fight with you
var frustration := 0.0        # boss: seconds without hurting you
var last_ant_health := -1.0
var chain_left := 0           # boss: charges still to come back to back
var kicks_left := 0
var kick_cd := 0.0
var charge_time := CHARGE_TIME

func _ready() -> void:
	max_health = 120.0
	body_radius = 1.5
	wander_speed = 1.6
	diurnal = true
	flee_below = 0.25    # too slow to dodge, but it will lumber off when badly hurt
	flee_speed = 5.0
	super()

func loot_kind() -> String:
	return "resin"

# The shell shrugs off most damage, except while the beetle is resting after a charge.
func take_damage(amount: float) -> void:
	if state == State.STUN:
		amount *= 1.5     # dazed against a wall: it takes extra
	elif state != State.RECOVER:
		amount *= minf(0.95, ARMOR + CRACK_ARMOR * float(cracks))
	super(amount)

func on_hurt() -> void:
	if is_boss and not roll_unlocked and health > 0.0 and health < max_health * 0.5:
		roll_unlocked = true
		if state != State.ROLL:
			state = State.CURL
			timer = CURL_TIME
		return
	if is_boss:
		engaged = true
		var d := global_position.distance_to(ant.global_position)
		if state == State.WANDER:
			boss_next(d)
		elif state == State.RECOVER and d > KICK_RANGE:
			timer = minf(timer, 0.4)   # hit from far off: it answers at once
		return
	if state == State.WANDER and not wary and retreat_t <= 0.0:
		state = State.WINDUP   # hit from anywhere: it turns on you
		timer = WINDUP_TIME
	elif state == State.RECOVER and not is_boss:
		timer = minf(timer, 0.6)   # hit while resting: it shakes it off and gets up fast

func turned_on_ant() -> void:
	if state != State.CURL and state != State.ROLL:
		state = State.WINDUP
		timer = WINDUP_TIME * 0.6

func build_model() -> void:
	# The sculpted golden ground beetle keeps movable shell and head pivots for recovery and rolling.
	body_root = Node3D.new()
	add_child(body_root)
	model = BeetleModel.new()
	body_root.add_child(model)
	shell = model.shell
	head = model.head
	last_pos = global_position

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	if ridden:
		if ride_speed > 0.1 and ride_dir != Vector3.ZERO:
			walk_toward(global_position + ride_dir * 8.0, ride_speed, delta)   # goes where you steer it
		return
	if is_boss:
		temper(delta)
	if state == State.CURL or state == State.ROLL:
		roll_think(delta, to_ant, dist)
		return
	if wary and (state == State.WINDUP or state == State.CHARGE):
		state = State.WANDER   # too hurt to pick a fight
		pick_target()
	match state:
		State.WANDER:
			if is_boss and ((engaged and dist < ENGAGE_RANGE and not ant_hidden()) or (dist < BOSS_SIGHT and can_see_ant())):
				engaged = true
				boss_next(dist)
			elif dist < SIGHT_RANGE and can_see_ant() and not wary:
				state = State.WINDUP
				timer = WINDUP_TIME
			else:
				wander(delta)
		State.WINDUP:
			face(to_ant)
			timer -= delta
			if timer <= 0.0:
				charge_dir = (to_ant - up * to_ant.dot(up)).normalized()   # it aims once, so you can dodge
				state = State.CHARGE
				charges_since_roll += 1
				timer = charge_time
				hit_done = false
		State.CHARGE:
			timer -= delta
			walk_toward(global_position + charge_dir * 10.0, CHARGE_SPEED * (1.15 if desperate() else 1.0), delta)
			if not hit_done and dist < HIT_RANGE * size:
				hit_done = true
				ant.take_damage(HIT_DAMAGE * damage_mult, global_position)
			if not moving:
				if is_boss:
					wall_stun()   # ran into something: stunned, and the shell cracks
				else:
					state = State.RECOVER
					timer = RECOVER_TIME + 1.0
			elif timer <= 0.0:
				if is_boss and chain_left > 0:
					chain_left -= 1   # straight into the next charge
					start_windup(CHAIN_WINDUP, dist)
				else:
					state = State.RECOVER
					timer = boss_rest() if is_boss else RECOVER_TIME
		State.STALK:
			timer -= delta
			walk_toward(ant.global_position, 5.5, delta)
			if timer <= 0.0 or dist < SLAM_RADIUS * 0.8:
				boss_next(dist)
		State.KICK:
			face(-to_ant)   # its back to you, digging in with the hind legs
			timer -= delta
			if timer <= 0.0:
				if kicks_left > 0:
					kicks_left -= 1
					kick_clod(kicks_left)
					timer = KICK_GAP
				else:
					state = State.RECOVER
					timer = boss_rest() * 0.6
		State.SLAM_WIND:
			face(to_ant)
			set_ring(global_position, SLAM_RADIUS, true)
			timer -= delta
			if timer <= 0.0:
				set_ring(global_position, 1.0, false)
				var off := ant.global_position - global_position
				if Vector2(off.x, off.z).length() < SLAM_RADIUS and off.y < 0.9:   # jump over it, or get out
					ant.take_damage(SLAM_DAMAGE * damage_mult, global_position)
				elif Vector2(off.x, off.z).length() < SLAM_RADIUS and off.y < 5.0 and ant.is_on_floor():
					ant.take_damage(SLAM_DAMAGE * 0.6 * damage_mult, global_position)   # standing on a rock in the ring: shaken off
					ant.knock_up(6.0)
				state = State.RECOVER
				timer = boss_rest() if is_boss else RECOVER_TIME
		State.STUN:
			timer -= delta
			if timer <= 0.0:
				if is_boss:
					boss_next(dist)
				else:
					state = State.WINDUP if dist < SIGHT_RANGE * 1.5 and not wary else State.WANDER
					timer = WINDUP_TIME
		State.RECOVER:
			timer -= delta
			if timer <= 0.0:
				if is_boss:
					boss_next(dist)
				elif (dist < SIGHT_RANGE * 1.5 or (alerted() and dist < 40.0)) and not wary:
					state = State.WINDUP
					timer = WINDUP_TIME
				else:
					state = State.WANDER
					pick_target()

# Hit a wall: stunned for a few seconds, and a new crack opens in the shell.
func wall_stun() -> void:
	state = State.STUN
	timer = WALL_STUN_TIME
	chain_left = 0
	if is_boss and (frustration > FRUSTRATED_AFTER or desperate()):
		timer = 2.0   # it shakes off the blow sooner
	cracks = mini(MAX_CRACKS, cracks + 1)
	var crack_mat := make_mat(Color(1.0, 0.75, 0.3), 0.4)
	var a := Vector3(randf_range(-0.5, 0.5), 0.62, randf_range(-1.0, 1.0))
	var c := a + Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.5, 0.5))
	shell.add_child(make_segment(a, c, 0.04, crack_mat))

# ---------- The boss's temper ----------

func desperate() -> bool:
	return is_boss and health < max_health * DESPERATE

# How high you are above the ground (up on a rock, a stump or a tree).
func ant_height() -> float:
	if not ground_at.is_valid():
		return 0.0
	return ant.global_position.y - float(ground_at.call(ant.global_position.x, ant.global_position.z))

# Patience runs out while it fails to hurt you; any damage it does resets it.
func temper(delta: float) -> void:
	kick_cd -= delta
	if last_ant_health >= 0.0 and ant.health < last_ant_health - 0.01:
		frustration = 0.0
	last_ant_health = ant.health
	if engaged and state != State.WANDER:
		frustration += delta

func boss_rest() -> float:
	if desperate():
		return 0.7
	if frustration > FRUSTRATED_AFTER:
		return 0.8
	return BOSS_RECOVER

# Picks the boss's next move.
func boss_next(dist: float) -> void:
	if dist > ENGAGE_RANGE or ant_hidden():
		engaged = false
		state = State.WANDER
		pick_target()
		return
	var high := ant_height() > UP_HIGH
	var frustrated := frustration > FRUSTRATED_AFTER
	if dist < SLAM_RADIUS * 1.2 and (high or randf() < 0.4):
		state = State.SLAM_WIND
		timer = SLAM_WINDUP * (0.75 if desperate() else 1.0)
	elif roll_unlocked and not high and charges_since_roll >= (1 if desperate() else 2) and dist < 40.0:
		state = State.CURL
		timer = CURL_TIME
	elif kick_cd <= 0.0 and (high or (dist > KICK_RANGE and (frustrated or randf() < 0.5))):
		state = State.KICK
		timer = KICK_WINDUP
		kicks_left = KICK_COUNT + (2 if desperate() else 0)
		kick_cd = KICK_CD * (0.5 if frustrated or desperate() else 1.0)
	elif high:
		state = State.STALK   # it closes in under you, to slam whatever you stand on
		timer = 1.2
	else:
		chain_left = (3 if desperate() else 2) if frustrated else 0
		start_windup(BOSS_WINDUP * (0.8 if desperate() else 1.0), dist)

func start_windup(t: float, dist: float) -> void:
	state = State.WINDUP
	timer = t
	# From far off it runs long enough to reach you.
	charge_time = clampf(dist / CHARGE_SPEED + 0.4, CHARGE_TIME, BOSS_CHARGE_MAX) if is_boss else CHARGE_TIME

# One clod of dirt, kicked back at you. The first goes where you stand, the rest scatter around it.
func kick_clod(i: int) -> void:
	var clod := RockChunk.new()
	clod.ant = ant
	clod.stays = false
	clod.size_k = 0.45
	clod.damage = 9.0 * damage_mult
	clod.flight = 0.75
	clod.arc = 3.0
	clod.tint = Color(0.33, 0.25, 0.18)
	clod.from = global_position + up * (0.9 * size) - forward * (1.1 * size)
	var spot := ant.global_position
	if i > 0:
		var a := randf() * TAU
		spot += Vector3(cos(a), 0, sin(a)) * randf_range(1.5, 4.0)
	clod.to = spot
	get_parent().add_child(clod)

# The ball: it curls up, then rolls after you, steering slowly so you can sidestep it.
func roll_think(delta: float, to_ant: Vector3, dist: float) -> void:
	match state:
		State.CURL:
			face(to_ant)
			timer -= delta
			if timer <= 0.0:
				roll_dir = (to_ant - up * to_ant.dot(up)).normalized()
				state = State.ROLL
				timer = ROLL_TIME
				roll_hit_cd = 0.0
				roll_blocked = 0.0
				charges_since_roll = 0
		State.ROLL:
			timer -= delta
			roll_hit_cd -= delta
			var want := (to_ant - up * to_ant.dot(up)).normalized()
			var angle := roll_dir.angle_to(want)
			var most := ROLL_TURN * (1.5 if desperate() else 1.0) * delta
			if angle <= most:
				roll_dir = want
			else:
				roll_dir = roll_dir.rotated(up, signf(roll_dir.cross(want).dot(up)) * most)
			walk_toward(global_position + roll_dir * 10.0, ROLL_SPEED, delta)
			if roll_hit_cd <= 0.0 and dist < HIT_RANGE * size * 1.2:
				roll_hit_cd = ROLL_HIT_GAP
				ant.take_damage(ROLL_DAMAGE * damage_mult, global_position)
			if moving:
				roll_blocked = 0.0
			else:
				roll_blocked += delta
			if roll_blocked > 0.4:
				wall_stun()   # rolled into something
			elif timer <= 0.0:
				state = State.RECOVER   # unrolls, dazed and without its armor
				timer = ROLL_DIZZY * (0.65 if desperate() else 1.0)

func animate(delta: float) -> void:
	var speed := (global_position - last_pos).length() / maxf(delta, 0.0001) if moving else 0.0
	last_pos = global_position
	if state == State.KICK:
		speed = 9.0   # the legs scrabble as it kicks
	model.animate(delta, minf(speed, 14.0) / size)
	# Rears up while winding up, lowers its head to charge, and opens the shell to rest.
	var head_pitch := 0.0
	var shell_open := 0.0
	match state:
		State.WINDUP:
			head_pitch = -0.5
		State.CHARGE:
			head_pitch = 0.35
		State.RECOVER, State.STUN:
			shell_open = 0.35
			head_pitch = 0.2
		State.SLAM_WIND:
			head_pitch = -0.7
		State.KICK:
			head_pitch = 0.4
	# Curled into a ball: the shell swells round, the head and legs tuck away, and it spins.
	var ball := state == State.CURL or state == State.ROLL
	var ball_scale := Vector3(1.0, 1.45, 0.75) if ball else Vector3.ONE
	shell.scale = shell.scale.lerp(ball_scale, minf(1.0, 9.0 * delta))
	head.visible = not (state == State.ROLL or (state == State.CURL and timer < CURL_TIME * 0.4))
	model.set_legs_visible(not ball)
	if state == State.ROLL:
		roll_spin = fposmod(roll_spin - ROLL_SPEED * delta / 0.95, TAU)
		shell.rotation.x = roll_spin
		body_root.rotation.x = 0.0
		return
	elif state == State.CURL:
		shell.rotation.x = lerpf(shell.rotation.x, 0.0, minf(1.0, 8.0 * delta))
		body_root.rotation.x = lerpf(body_root.rotation.x, -0.25, minf(1.0, 8.0 * delta))
		return
	head.rotation.x = lerpf(head.rotation.x, head_pitch, minf(1.0, 10.0 * delta))
	shell.rotation.x = lerpf(shell.rotation.x, -shell_open, minf(1.0, 8.0 * delta))
	var body_pitch := 0.0
	if state == State.WINDUP:
		body_pitch = -0.18
	elif state == State.SLAM_WIND:
		body_pitch = 0.6   # rears up on its back legs
	elif state == State.KICK:
		body_pitch = 0.22   # head down, rear up, digging
	body_root.rotation.x = lerpf(body_root.rotation.x, body_pitch, minf(1.0, 8.0 * delta))
