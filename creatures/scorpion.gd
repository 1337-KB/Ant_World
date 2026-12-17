class_name Scorpion
extends Crawler

# The Sand Scorpion: a boss, built to guard a relic. A fat-tailed desert scorpion, straw yellow with a smoky tail tip
# (models/scorpion: sculpted, like the mantis). It has three moves, each with a tell you can read:
#   pinch    up close: it raises its claws and opens them (PINCH_WIND), then snaps them shut
#   sting    a little further off: the tail draws back and cracks glow on the ground where you stand (STING_WIND);
#            the sting stabs down there as it lunges in, poisoning you. Then it is stuck for a moment, its tail in the
#            ground: your chance (STUCK, more damage gets through)
#   burrow   when you keep away, or now and then: it digs into the sand, a trail of sand bubbling toward you; cracks
#            open under you (ERUPT_WIND) and it bursts up there, throwing you. It lies exposed after (more damage)
# Below DESPERATE of its health it winds up faster and stings twice in a row.
# Its sizes are in its own model's units (about 1.45 long without the tail), scaled by `size`.

enum State { IDLE, CHASE, PINCH_WIND, STING_WIND, STUCK, DIG, UNDER, ERUPT_WIND, EXPOSED, RECOVER }

const ScorpionModel := preload("res://creatures/models/scorpion/scorpion_model.gd")

const PINCH_RANGE := 2.0        # (times size) the claws reach this far from its middle
const STING_RANGE := 3.0        # the sting lands up to this far in front: it lunges in behind it
const STING_TIP := 0.8          # how far in front of its middle the sting lands, without the lunge
const STING_RING := 1.1         # the sting's warning ring's radius
const PINCH_WIND := 0.7
const STING_WIND := 0.95
const ERUPT_WIND := 1.05
const DODGE_CUE := 0.25
const STUCK_TIME := 1.4
const EXPOSED_TIME := 2.2
const OPEN_DAMAGE := 1.6        # damage taken while stuck or exposed, against 1 otherwise
const PINCH_DAMAGE := 9.0
const STING_DAMAGE := 11.0
const POISON := Vector2(6.0, 2.5)   # seconds, damage a second
const ERUPT_DAMAGE := 13.0
const ERUPT_RING := 1.6
const UNDER_SPEED := 7.5
const UNDER_MAX := 3.0          # it comes up within this many seconds, wherever it is
const DIG_TIME := 0.7
const BURROW_CD := 11.0
const KEEP_AWAY := 2.5          # seconds you stay out of reach before it goes under
const SIGHT := 26.0
const ENGAGE := 70.0
const DESPERATE := 0.35
const CHASE_SPEED := 4.2

# Tail poses: an angle for each of the five segment joints and the telson (radians; negative curls it up and forward).
const TAIL_REST := [-0.85, -0.62, -0.6, -0.55, -0.5, -0.25]   # carried high over the back, the sting forward
const TAIL_COCK := [-0.55, -0.8, -0.8, -0.75, -0.6, -0.45]    # drawn back and coiled tight
const TAIL_STAB := [-1.45, -0.75, -0.55, -0.45, -0.5, -0.15]  # thrown over the head, the sting driven down in front

var state := State.IDLE
var timer := 0.0
var model: ScorpionModel
var arms: Array[Node3D] = []
var legs: Array = []
var tail_pose := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var claws := 0.0
var lunge := 0.0
var sink := 0.0                 # 0 standing, 1 under the sand
var aim := Vector3.ZERO         # where the sting or the eruption will land
var burrow_cd := 4.0
var away_t := 0.0
var stings_left := 0
var lunge_goal := Vector3.INF   # where the sting's lunge carries it
var engaged := false
var dust_t := 0.0

func _ready() -> void:
	max_health = 70.0
	body_radius = 0.9
	hit_radius = 1.0
	hit_offset = Vector3(0, 0.6, 0)
	wander_speed = 1.4
	wander_radius = 10.0
	super()

func loot_kind() -> String:
	return "resin"

func desperate() -> bool:
	return health < max_health * DESPERATE

func wind(t: float) -> float:
	return t * (0.7 if desperate() else 1.0)

# The crosshair countdown (vital_arcs.gd): [seconds left, whole warning, cue, name] while a blow is coming at you.
func dodge_countdown() -> Array:
	if not is_instance_valid(ant):
		return []
	match state:
		State.PINCH_WIND:
			if global_position.distance_to(ant.global_position) <= PINCH_RANGE * size * 1.5:
				return [timer, wind(PINCH_WIND), DODGE_CUE, "PINCER"]
		State.STING_WIND:
			return [timer, wind(STING_WIND), DODGE_CUE, "STING"]
		State.ERUPT_WIND:
			return [timer, wind(ERUPT_WIND), DODGE_CUE, "BURROW"]
	return []

func take_damage(amount: float) -> void:
	if state in [State.DIG, State.UNDER] and sink > 0.6:
		return   # under the sand: nothing reaches it
	if state in [State.STUCK, State.EXPOSED]:
		amount *= OPEN_DAMAGE
	super(amount)

# ---------- Model ----------

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	model = ScorpionModel.new()
	model.build(body_root)
	arms = model.arms
	legs = model.legs
	for k in TAIL_REST.size():
		tail_pose[k] = TAIL_REST[k]
	model.curl_tail(tail_pose)

# ---------- Behaviour ----------

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	burrow_cd -= delta
	if lunge_goal != Vector3.INF:   # the sting's lunge, carried through whatever comes next
		global_position = global_position.move_toward(Vector3(lunge_goal.x, global_position.y, lunge_goal.z), delta * 30.0 * size)
		if Vector2(global_position.x - lunge_goal.x, global_position.z - lunge_goal.z).length() < 0.05:
			lunge_goal = Vector3.INF
	var flat := Vector3(to_ant.x, 0.0, to_ant.z)
	match state:
		State.IDLE:
			if (engaged and dist < ENGAGE) or (dist < SIGHT and can_see_ant()):
				engaged = true
				state = State.CHASE
			else:
				wander(delta)
		State.CHASE:
			if dist > ENGAGE:
				engaged = false
				state = State.IDLE
				return
			if ant_hidden():
				wander(delta)
				return
			away_t = away_t + delta if dist > STING_RANGE * size * 1.3 else 0.0
			if (away_t > KEEP_AWAY and burrow_cd <= 0.0) or (burrow_cd <= -6.0 and dist > PINCH_RANGE * size):
				start_dig()
			elif dist <= PINCH_RANGE * size:
				face(flat)
				state = State.PINCH_WIND
				timer = wind(PINCH_WIND)
			elif dist <= STING_RANGE * size:
				start_sting(flat)
			else:
				walk_toward(ant.global_position, CHASE_SPEED * (1.25 if desperate() else 1.0), delta)
		State.PINCH_WIND:
			face(flat)
			timer -= delta
			if timer <= 0.0:
				if dist <= PINCH_RANGE * size * 1.25:
					ant.take_damage(PINCH_DAMAGE * damage_mult, global_position)
				rest(0.6)
		State.STING_WIND:
			face(Vector3(aim.x - global_position.x, 0.0, aim.z - global_position.z))
			set_ring(aim, STING_RING * size, true)
			timer -= delta
			if timer <= 0.0:
				set_ring(aim, 1.0, false)
				var off := ant.global_position - aim
				if Vector2(off.x, off.z).length() < STING_RING * size and off.y < 1.2 * size:
					ant.take_damage(STING_DAMAGE * damage_mult, global_position)
					ant.apply_poison(POISON.x, POISON.y)
				Effects.impact(get_parent(), aim, 0.8 * size, Color(0.72, 0.6, 0.42))
				# The lunge: it throws itself forward so the sting lands on the cracks.
				var to_aim := Vector3(aim.x - global_position.x, 0.0, aim.z - global_position.z)
				lunge_goal = Vector3.INF
				if to_aim.length() > STING_TIP * size:
					lunge_goal = global_position + to_aim.normalized() * (to_aim.length() - STING_TIP * size)
				stings_left -= 1
				if stings_left > 0 and dist <= STING_RANGE * size * 1.4:
					start_sting(flat, false)
				else:
					state = State.STUCK
					timer = STUCK_TIME
		State.STUCK:
			timer -= delta
			if timer <= 0.0:
				rest(0.4)
		State.DIG:
			sink = move_toward(sink, 1.0, delta / DIG_TIME)
			kick_sand(delta, 1.2)
			if sink >= 1.0:
				state = State.UNDER
				timer = UNDER_MAX
				ghost = true
				body_root.visible = false
		State.UNDER:
			timer -= delta
			var go := Vector3(ant.global_position.x - global_position.x, 0.0, ant.global_position.z - global_position.z)
			if go.length() > 0.5:
				global_position += go.normalized() * minf(UNDER_SPEED * delta, go.length())
				face(go)
			global_position.y = burrow_y(global_position)
			kick_sand(delta, 0.8)
			if go.length() < 1.0 or timer <= 0.0:
				aim = Vector3(ant.global_position.x, burrow_y(ant.global_position), ant.global_position.z)
				state = State.ERUPT_WIND
				timer = wind(ERUPT_WIND)
		State.ERUPT_WIND:
			set_ring(aim, ERUPT_RING * size, true)
			kick_sand(delta, 0.6)
			timer -= delta
			if timer <= 0.0:
				set_ring(aim, 1.0, false)
				global_position = aim
				ghost = false
				body_root.visible = true
				sink = 0.6
				var off := ant.global_position - aim
				if Vector2(off.x, off.z).length() < ERUPT_RING * size and off.y < 2.0 * size:
					ant.take_damage(ERUPT_DAMAGE * damage_mult, global_position)
					ant.knock_up(7.0)
				Effects.impact(get_parent(), aim + Vector3(0, 0.3, 0), 1.6 * size, Color(0.78, 0.66, 0.46))
				Effects.debris(get_parent(), aim + Vector3(0, 0.4, 0), Color(0.75, 0.62, 0.42), 20, 1.4)
				burrow_cd = BURROW_CD * (0.6 if desperate() else 1.0)
				away_t = 0.0
				state = State.EXPOSED
				timer = EXPOSED_TIME
		State.EXPOSED:
			sink = move_toward(sink, 0.0, delta * 1.5)
			timer -= delta
			if timer <= 0.0:
				rest(0.2)
		State.RECOVER:
			timer -= delta
			if timer <= 0.0:
				state = State.CHASE if engaged else State.IDLE

func rest(t: float) -> void:
	state = State.RECOVER
	timer = t * (0.6 if desperate() else 1.0)

func start_sting(flat: Vector3, first: bool = true) -> void:
	face(flat)
	if first:
		stings_left = 2 if desperate() else 1
	# It aims where you are now: move off the cracks.
	aim = Vector3(ant.global_position.x, burrow_y(ant.global_position), ant.global_position.z)
	state = State.STING_WIND
	timer = wind(STING_WIND) * (0.75 if not first else 1.0)

func start_dig() -> void:
	state = State.DIG
	sink = 0.0
	Effects.dust(get_parent(), global_position, 1.4 * size, Color(0.78, 0.66, 0.46))

# Sand thrown up as it digs and as it moves under the surface.
func kick_sand(delta: float, every: float) -> void:
	dust_t -= delta
	if dust_t <= 0.0:
		dust_t = 0.18 * every
		var p := global_position
		p.y = burrow_y(p) + 0.1
		Effects.dust(get_parent(), p, 0.7 * size, Color(0.78, 0.66, 0.46))

# ---------- Animation ----------

# Never quite still: the claws drift and feel the air, their fingers working now and then; the tail breathes and
# sways, held a little higher and tighter once it is fighting; the body bobs and rolls with its steps.
var idle_t := 0.0
var twitch := 0.0
var twitch_wait := 1.5

func animate(delta: float) -> void:
	idle_t += delta
	var f := minf(1.0, delta * 9.0)
	var target: Array = TAIL_REST
	var claws_to := 0.0
	var arm_up := 0.0
	var pitch := 0.0
	var lunge_to := 0.0
	var alert := state in [State.CHASE, State.RECOVER, State.EXPOSED]
	match state:
		State.PINCH_WIND:
			claws_to = 1.0
			arm_up = 0.75
			pitch = -0.15
		State.STING_WIND:
			target = TAIL_COCK
			pitch = 0.08
			lunge_to = -0.15
		State.STUCK:
			target = TAIL_STAB
			pitch = -0.22
			lunge_to = 0.45
			f = minf(1.0, delta * 30.0)
		State.RECOVER:
			f = minf(1.0, delta * 5.0)
		State.EXPOSED:
			pitch = 0.25   # reared back, belly showing, as it shakes itself out of the sand
	if state == State.STING_WIND and timer < 0.08:
		target = TAIL_STAB   # the stab itself, at the very end of the wind-up
		f = 1.0
	var calm := state in [State.IDLE, State.CHASE, State.RECOVER]
	for k in tail_pose.size():
		var want := float(target[k])
		if calm:
			if alert:
				want = lerpf(want, float(TAIL_COCK[k]), 0.3)   # fighting: held a little tighter, ready
			want += sin(idle_t * 0.9 + float(k) * 0.7) * 0.035 * (1.0 if k < 4 else 0.5)   # breathing
		tail_pose[k] = lerpf(float(tail_pose[k]), want, f)
	var sway := sin(idle_t * 1.3) * 0.06 + sin(time * 3.0) * 0.1 * (1.0 if moving else 0.0)
	model.curl_tail(tail_pose, sway)
	# The claws: held open a little when it is fighting, and every few seconds the fingers work open and shut.
	twitch_wait -= delta
	if twitch_wait <= 0.0:
		twitch = 1.0
		twitch_wait = randf_range(1.2, 3.5)
	twitch = maxf(0.0, twitch - delta * 3.0)
	if calm:
		claws_to = (0.25 if alert else 0.05) + 0.45 * sin(PI * twitch)
	claws = move_toward(claws, claws_to, delta * 5.0)
	model.open_claws(claws)
	for i in arms.size():
		var side := -1.0 if i == 0 else 1.0
		var drift := sin(idle_t * (0.8 + 0.15 * float(i)) + float(i) * 2.0)
		var arm: Node3D = arms[i]
		arm.rotation.x = lerpf(arm.rotation.x, arm_up + (0.06 * drift if calm else 0.0) + (0.12 if alert and calm else 0.0), f)
		arm.rotation.y = lerpf(arm.rotation.y, (0.07 * drift * side) if calm else 0.0, f)
	# The body: a bob and a roll in time with the steps, and a slow breath at rest.
	var step := model.phase * TAU * 2.0
	var bob := (sin(step) * 0.012 if moving else sin(idle_t * 1.1) * 0.004) * size
	var roll := sin(step * 0.5) * 0.025 if moving else 0.0
	body_root.rotation.x = lerpf(body_root.rotation.x, pitch, f)
	body_root.rotation.z = lerpf(body_root.rotation.z, roll, minf(1.0, delta * 6.0))
	lunge = lerpf(lunge, lunge_to, f)
	body_root.position = Vector3(0, -sink * 1.0 * size + bob, -lunge * size)
	model.walk(cur_speed, delta, moving)
