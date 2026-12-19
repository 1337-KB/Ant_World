class_name Beetle
extends Crawler

# A day beetle in a hard shell. It ignores you until you come close, then rears up and
# charges in a straight line. Dodge sideways and it crashes past, then rests, tired, with its
# shell open. Its armor cuts most damage while it is on its feet, but not while it rests.
# It only goes for ants, never the queen. Killing one drops resin.

enum State { WANDER, WINDUP, CHARGE, RECOVER, CURL, ROLL, STUN, SLAM_WIND, KICK, STALK, DIG, UNDER, ERUPT_WIND, EMERGED, THROW }
# The Keeper of the Stones only: it digs itself into the ground, leaving a real hole, tunnels under you and bursts up
# where you stand. The ground cracks in a ring over it before it comes up: dash out of the ring in time. Coming up, it
# leaves a second hole, and it is open (no armour) for a moment while it heaves itself out.
const BURROW_DIG := 1.3          # seconds it takes to dig in: your cue that it is going under
const BURROW_HOLE := 1.15        # the hole it digs, as a share of its body radius
const BURROW_SPEED := 8.5        # under the ground, faster than you can run
const BURROW_MAX := 3.2          # it comes up within this many seconds, wherever it is
const BURROW_WIND := 1.15        # the ring shows this long before it bursts up
const BURROW_RING := 1.05        # the ring's radius, as a share of its body radius
const BURROW_DAMAGE := 22.0
const BURROW_OPEN := 2.6         # how long it lies open after coming up
const BURROW_CD := 12.0
const BURROW_DEPTH := 3.0        # how far under the ground it travels (times size)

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
# Boss only: it prises a rock out of the ground with its jaws, rears, and hurls it at you: one of its moves when you
# keep your distance, and its answer when you climb out of reach (it never climbs after you). The rear is your cue:
# sidestep, dash, or move along the branch.
const THROW_WINDUP := 0.9
const THROW_CD := 2.2
const THROW_DAMAGE := 14.0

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
var burrow_cd := 6.0             # the Keeper does not dig in at the very start of a fight
var burrow_aim := Vector3.ZERO
var last_spd := 0.0
var last_fwd := Vector3.ZERO
var sink := 0.0                  # 0 on the ground, 1 gone under
var throw_cd := 0.0
var throws_left := 0
var held_rock: MeshInstance3D    # the rock in its jaws while it winds up a throw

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
	if state in [State.UNDER, State.ERUPT_WIND] or (state == State.DIG and sink > 0.6):
		return   # under the ground: nothing reaches it
	if state == State.EMERGED:
		amount *= 1.4   # heaving itself out of the hole, its belly open
	elif state == State.STUN:
		amount *= 1.5     # dazed against a wall: it takes extra
	elif state != State.RECOVER:
		amount *= minf(0.95, ARMOR + CRACK_ARMOR * float(cracks))
	super(amount)
	# The blow knocks it back: its body rocks away from you and its head flinches (beetle_model.gd recoil).
	if model != null and is_instance_valid(ant) and health > 0.0:
		var away := global_position - ant.global_position
		away.y = 0.0
		if away.length() > 0.01:
			model.recoil(global_transform.basis.inverse() * away.normalized(), clampf(amount / (max_health * 0.03), 0.35, 1.3))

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

var keeper := false   # the Keeper of the Stones: its own black, scaled body (become_keeper)

func build_model() -> void:
	# The sculpted golden ground beetle keeps movable shell and head pivots for recovery and rolling.
	body_root = Node3D.new()
	add_child(body_root)
	model = BeetleModel.new()
	pose.springs = false   # its model has its own (beetle_model.gd)
	model.keeper = keeper
	body_root.add_child(model)
	shell = model.shell
	head = model.head
	last_pos = global_position

# Swaps the ground beetle's body for the Keeper's (the relic guardian: content.gd spawn_guardian). Called before
# make_boss, which then scales the new body up.
func become_keeper() -> void:
	keeper = true
	var old := body_root
	old.get_parent().remove_child(old)   # it may hang under the ground-pose pivot (ground_pose.gd)
	old.queue_free()
	build_model()

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	if ridden:
		if ride_speed > 0.1 and ride_dir != Vector3.ZERO:
			walk_toward(global_position + ride_dir * 8.0, ride_speed, delta)   # goes where you steer it
		return
	if is_boss:
		temper(delta)
		if can_climb:
			can_climb = false   # a boss never climbs after you: up a tree, it throws rocks instead
			climbing = false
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
		State.DIG, State.UNDER, State.ERUPT_WIND, State.EMERGED:
			burrow_think(delta, to_ant, dist)
		State.THROW:
			face(to_ant)
			timer -= delta
			if timer <= 0.0:
				hurl_rock(dist)
				if throws_left > 0:
					throws_left -= 1
					grab_rock()
					timer = THROW_WINDUP * 0.6
				else:
					state = State.RECOVER
					timer = boss_rest() * 0.5
		State.SLAM_WIND:
			face(to_ant)
			set_ring(global_position, SLAM_RADIUS, true)
			timer -= delta
			if timer <= 0.0:
				set_ring(global_position, 1.0, false)
				model.impact(1.2)   # it comes down hard and its body squashes into the ground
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
	if model != null:
		model.impact(0.8)
		model.recoil(Vector3(0, 0, 1), 1.2)   # the crash throws its front back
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
	burrow_cd -= delta
	throw_cd -= delta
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
	if high:
		# Out of its reach (a tree, a rock): it throws at you, slams what you stand on, or kicks dirt up at you.
		if throw_cd <= 0.0 and not ant.is_on_floor():
			start_move("throw", dist)
		elif dist < SLAM_RADIUS * 1.2:
			start_move("slam", dist)
		elif kick_cd <= 0.0:
			start_move("kick", dist)
		else:
			state = State.STALK   # it closes in under you, to slam whatever you stand on
			timer = 1.2
		return
	if roll_unlocked and charges_since_roll >= (1 if desperate() else 2) and dist < 40.0:
		state = State.CURL
		timer = CURL_TIME
		return
	if dist < CLOSE_RANGE:
		# Close up it runs at you (the charge), now and then slamming the ground if you are right under it.
		start_move("slam" if dist < SLAM_RADIUS and randf() < 0.25 else "charge", dist)
		return
	# Farther off it mixes its moves, never the same one twice running: rocks, the burrow (the Keeper, once it is down
	# to half its health), kicked dirt, and a long charge.
	var options := {}
	if throw_cd <= 0.0:
		options["throw"] = 1.0
	if keeper and health <= max_health * BURROW_FROM and burrow_cd <= 0.0:
		options["burrow"] = 1.2 if frustrated else 1.0
	if kick_cd <= 0.0:
		options["kick"] = 0.6
	options["charge"] = 0.7
	if options.size() > 1:
		options.erase(last_move)
	var total := 0.0
	for k in options:
		total += float(options[k])
	var r := randf() * total
	var pick := "charge"
	for k in options:
		r -= float(options[k])
		if r <= 0.0:
			pick = k
			break
	start_move(pick, dist)

const CLOSE_RANGE := 14.0         # nearer than this it runs at you
var last_move := ""

func start_move(move: String, dist: float) -> void:
	last_move = move
	var frustrated := frustration > FRUSTRATED_AFTER
	match move:
		"throw":
			start_throw()
		"burrow":
			start_burrow()
		"slam":
			state = State.SLAM_WIND
			timer = SLAM_WINDUP * (0.75 if desperate() else 1.0)
		"kick":
			state = State.KICK
			timer = KICK_WINDUP
			kicks_left = KICK_COUNT + (2 if desperate() else 0)
			kick_cd = KICK_CD * (0.5 if frustrated or desperate() else 1.0)
		_:
			chain_left = (3 if desperate() else 2) if frustrated else 0
			start_windup(BOSS_WINDUP * (0.8 if desperate() else 1.0), dist)

# ---------- Throwing rocks ----------

func start_throw() -> void:
	state = State.THROW
	timer = THROW_WINDUP * (0.75 if desperate() else 1.0)
	throws_left = 1 if desperate() or frustration > FRUSTRATED_AFTER else 0
	throw_cd = THROW_CD
	grab_rock()
	Effects.dust(get_parent(), global_position + forward * (body_radius * size * 0.9), 0.7 * size, Color(0.36, 0.3, 0.24))   # earth sprays as it prises the rock out

# A rock in its jaws, held out in front of its head until it lets go.
func grab_rock() -> void:
	if held_rock == null or not is_instance_valid(held_rock):
		held_rock = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.32
		sm.height = 0.56
		sm.radial_segments = 8
		sm.rings = 5
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.42, 0.38, 0.34)
		mat.roughness = 0.95
		sm.material = mat
		held_rock.mesh = sm
		head.add_child(held_rock)
		held_rock.position = Vector3(0.0, 0.05, -0.55)
	held_rock.visible = true

func hurl_rock(dist: float) -> void:
	var from := global_position + up * (0.8 * size) + forward * (body_radius * size * 0.9)
	if held_rock != null and is_instance_valid(held_rock):
		from = held_rock.global_position
		held_rock.visible = false
	model.recoil(Vector3(0, 0, 1), 0.8)   # the heave throws its body back
	var rock := RockChunk.new()
	rock.ant = ant
	rock.stays = false   # it bursts against the branch instead of sticking in the tree as a boulder
	rock.size_k = 0.75
	rock.damage = THROW_DAMAGE * damage_mult
	rock.flight = clampf(dist / 24.0, 0.45, 1.1)
	rock.arc = 1.5 + dist * 0.08
	rock.tint = Color(0.42, 0.38, 0.34)
	rock.from = from
	rock.to = ant.global_position + ant.velocity * rock.flight * 0.5   # leads you a little: keep moving
	get_parent().add_child(rock)

# ---------- The Keeper's burrow ----------

const BURROW_FROM := 0.5         # it only starts going under once it is down to half its health

func start_burrow() -> void:
	if not keeper:
		return   # only the Keeper of the Stones, the relic's guardian, can go under
	state = State.DIG
	timer = BURROW_DIG * (0.75 if desperate() else 1.0)
	sink = 0.0
	burrow_cd = BURROW_CD * (0.6 if desperate() else 1.0)
	Effects.dust(get_parent(), global_position, 1.4 * size, Color(0.36, 0.3, 0.24))
	var lip := global_position + forward * (body_radius * size * 0.5) + up * 0.25
	Effects.debris(get_parent(), lip, Color(0.46, 0.37, 0.28), 12, 0.55 * size, true)
	# The hole it leaves: real, in the ground, where it went down.
	if dig_at.is_valid():
		dig_at.call(global_position - up * (0.4 * size) + forward * (body_radius * size * 0.5), body_radius * size * BURROW_HOLE)   # under its head, where it noses in

# Going under: it tips nose-first into the hole, its rear rising as its head and jaws bite down, then drives in along
# its own length, legs scrabbling, until only its hind end and then nothing is left. `sink` runs 0 to 1 over the dig.
const DIVE_TIP := 1.05            # how steeply it goes in, nose down (radians)
func dive_pose() -> void:
	var tip := smoothstep(0.0, 0.4, sink)              # first it noses down into the hole
	var drive := smoothstep(0.25, 1.0, sink)           # then it pushes itself in, along its body
	var pitch := -DIVE_TIP * tip
	body_root.rotation.x = pitch
	var along := Vector3(0.0, sin(pitch), -cos(pitch))  # the way its nose points, now
	# It pivots on its front legs (the nose drops, the rear lifts), and then slides in, head first.
	var pivot_drop := -0.35 * size * tip
	body_root.position = Vector3(0.0, pivot_drop, -0.25 * size * tip) + along * (2.6 * size * drive)

func burrow_think(delta: float, to_ant: Vector3, _dist: float) -> void:
	match state:
		State.DIG:
			timer -= delta
			sink = move_toward(sink, 1.0, delta / (BURROW_DIG * 0.9))
			dive_pose()
			churn(delta, 1.0)
			if timer <= 0.0:
				state = State.UNDER
				timer = BURROW_MAX
				ghost = true
				body_root.visible = false
				body_root.position = Vector3.ZERO
				body_root.rotation.x = 0.0
		State.UNDER:
			timer -= delta
			var go := Vector3(ant.global_position.x - global_position.x, 0.0, ant.global_position.z - global_position.z)
			if go.length() > 0.5:
				global_position += go.normalized() * minf(BURROW_SPEED * delta, go.length())
				face(go)
			global_position.y = burrow_y(global_position) - BURROW_DEPTH * size
			churn(delta, 0.7)
			if go.length() < 1.2 or timer <= 0.0:
				burrow_aim = Vector3(ant.global_position.x, burrow_y(ant.global_position), ant.global_position.z)
				state = State.ERUPT_WIND
				timer = BURROW_WIND * (0.8 if desperate() else 1.0)
		State.ERUPT_WIND:
			var ring_r := body_radius * size * BURROW_RING
			set_ring(burrow_aim, ring_r, true)
			global_position = burrow_aim - up * (BURROW_DEPTH * size)
			churn(delta, 0.5)
			timer -= delta
			if timer <= 0.0:
				set_ring(burrow_aim, 1.0, false)
				if dig_at.is_valid():
					dig_at.call(burrow_aim - up * (0.3 * size), body_radius * size * BURROW_HOLE)   # the hole it bursts out of
				global_position = burrow_aim
				ghost = false
				body_root.visible = true
				last_good = Vector3.INF
				fall_speed = 0.0
				var off := ant.global_position - burrow_aim
				if Vector2(off.x, off.z).length() < ring_r and off.y < 2.5 * size:
					ant.take_damage(BURROW_DAMAGE * damage_mult, burrow_aim)
					ant.knock_up(9.0)
				Effects.impact(get_parent(), burrow_aim + Vector3(0, 0.3, 0), 1.8 * size, Color(0.4, 0.33, 0.26))
				model.impact(1.4)   # it heaves up out of the ground and lands heavy
				Effects.debris(get_parent(), burrow_aim + Vector3(0, 0.4, 0), Color(0.51, 0.43, 0.34), 26, 0.8 * size, true)
				frustration = 0.0
				state = State.EMERGED
				timer = BURROW_OPEN * (0.7 if desperate() else 1.0)
		State.EMERGED:
			sink = move_toward(sink, 0.0, delta * 1.2)
			body_root.position.y = -sink * 1.6 * size
			timer -= delta
			if timer <= 0.0:
				sink = 0.0
				body_root.position.y = 0.0
				boss_next(to_ant.length())

# Earth thrown up as it digs and as it tunnels: the trail you can follow toward you.
var churn_t := 0.0
func churn(delta: float, every: float) -> void:
	churn_t -= delta
	if churn_t > 0.0:
		return
	churn_t = 0.16 * every
	var p := global_position
	p.y = burrow_y(p) + 0.2
	Effects.dust(get_parent(), p, 0.9 * size, Color(0.36, 0.3, 0.24))

# The crosshair countdown (vital_arcs.gd): [seconds left, whole warning, cue, name] while it is about to burst up.
func dodge_countdown() -> Array:
	if state == State.ERUPT_WIND and is_instance_valid(ant):
		return [timer, BURROW_WIND * (0.8 if desperate() else 1.0), 0.25, "BURROW"]
	return []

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
	if state == State.KICK or state == State.DIG:
		speed = 9.0   # the legs scrabble as it kicks, or digs itself in
	if keeper:
		var angry := 2.2 if state in [State.WINDUP, State.SLAM_WIND, State.CHARGE, State.KICK, State.THROW] else (0.35 if state == State.STUN else 1.0)
		model.fury = lerpf(model.fury, angry, minf(1.0, 6.0 * delta))
	# How it is speeding up and turning, for the body's springs (beetle_model.gd): it rocks back as it sets off, pitches
	# forward as it stops, and leans into its turns.
	var spd := minf(speed, 14.0) / size
	var accel := (spd - last_spd) / maxf(delta, 0.0001) if delta > 0.0 else 0.0
	last_spd = spd
	var flat_fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	var turn := 0.0
	if delta > 0.0 and last_fwd != Vector3.ZERO and flat_fwd != Vector3.ZERO:
		turn = last_fwd.signed_angle_to(flat_fwd, Vector3.UP) / delta
	last_fwd = flat_fwd
	model.loose = not (state == State.CURL or state == State.ROLL)
	model.threatening = state in [State.WINDUP, State.SLAM_WIND, State.ERUPT_WIND, State.THROW]
	model.animate(delta, spd, clampf(accel, -30.0, 30.0), clampf(turn, -6.0, 6.0))
	# Rears up while winding up, lowers its head to charge, and opens the shell to rest.
	var head_pitch := 0.0
	var shell_open := 0.0
	if state != State.THROW and held_rock != null and is_instance_valid(held_rock):
		held_rock.visible = false   # interrupted: it drops the rock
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
		State.THROW:
			head_pitch = -0.8 * (1.0 - clampf(timer / THROW_WINDUP, 0.0, 1.0)) - 0.15   # the head rears back with the rock
	# Curled into a ball: the shell swells round, the head and legs tuck away, and it spins.
	var ball := state == State.CURL or state == State.ROLL
	var ball_scale := Vector3(1.0, 1.45, 0.75) if ball else model.shell_shape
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
	if state == State.DIG:
		return   # diving in nose first: its body is posed by dive_pose
	body_root.rotation.x = lerpf(body_root.rotation.x, body_pitch, minf(1.0, 8.0 * delta))
