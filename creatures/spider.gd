class_name Spider
extends Creature

const DeathAnim := preload("res://creatures/death_anim.gd")

# A night hunter. It chases and bites, or crouches before a short pounce at its target's last position.
# It walks on whatever ground is under it (hills, rocks, tunnel floors), found with rays.
# It runs a little slower than a sprinting ant, so sprinting is how you escape.

enum State { WANDER, CHASE, ATTACK, FLEE, RAID, STEPBACK, WEBS, SUMMON, GUARD, CROUCH, LEAP, STUNNED, CURTAIN, VOLLEY, HUNT_CROUCH, HUNT_POUNCE, HUNT_RECOVER, BITE_WINDUP }

signal summon_requested(spider: Spider, count: int)

const WANDER_SPEED := 2.0
const CHASE_SPEED := 5.5
const FLEE_SPEED := 6.5
const SIGHT_RANGE := 16.0     # notices an ant this close, if nothing is in the way
const LOSE_RANGE := 26.0      # gives up the chase beyond this
const BITE_RANGE := 2.4
const BITE_DAMAGE := 10.0
const BITE_INTERVAL := 1.0
const BITE_WINDUP_TIME := 0.8
const BITE_DODGE_CUE := 0.25
const WANDER_RADIUS := 12.0
const FLEE_BELOW := 0.3       # runs away when health falls below this fraction
const QUEEN_SIGHT := 45.0     # smells the queen from this far away and goes for her
const QUEEN_BITE_RANGE := 3.4 # measured to the queen's center, she is big
const QUEEN_BITE_DAMAGE := 4.0
const STUCK_SPEED := 0.1       # speed multiplier while stuck in a web
const STUCK_SECONDS := 4.0
const WEB_COOLDOWN := 2.5     # after breaking free, a spider ignores webs for a moment
const BACKOFF_DIST := 15.0    # the boss retreats this far before spitting webs
const WEB_COUNT := 4
const WEB_WINDUP := 1.1
const WEB_GAP := 0.8
const BROOD_COUNT := 5
const LAST_BROOD_COUNT := 3   # the second, smaller brood at a quarter health

# Boss moves she uses from the start: a pounce (a red ring marks where she lands) and a web
# curtain (a line of web patches across the ground; jump them or go through the gap).
const MOVE_GAP_MIN := 3.5
const MOVE_GAP_MAX := 5.5
const CROUCH_TIME := 1.0
const LEAP_TIME := 0.8
const LEAP_HEIGHT := 7.0
const POUNCE_RADIUS := 4.5
const POUNCE_DAMAGE := 22.0
const STUN_TIME := 1.5
const CURTAIN_WINDUP := 0.9
const CURTAIN_PATCHES := 9
const CURTAIN_SPACING := 2.3
const ANT_PRIORITY := 9.0     # a raiding spider turns on an ant this close
const HUNT_POUNCE_MIN := 4.0
const HUNT_POUNCE_MAX := 9.0
const HUNT_POUNCE_WINDUP := 0.9
const HUNT_POUNCE_TIME := 0.65
const HUNT_POUNCE_SPEED := 14.0
const HUNT_POUNCE_RADIUS := 1.8
const HUNT_POUNCE_DAMAGE := 12.0
const HUNT_POUNCE_RECOVERY := 1.1
const HUNT_POUNCE_COOLDOWN := 7.0

# The Broodmother's temper. She does not stand and take it:
#   - once the fight starts she never loses interest while you are within ENGAGE_RANGE
#   - she spits globs of web at you from range, more often as she gets angry
#   - every few seconds she pounces or throws up a web curtain, sooner when hurt
#   - FRUSTRATED: when she has chased you a while without landing anything, she pounces again and again
#     with hardly a pause, and if she cannot pounce (you are up on something) she fires volleys of web
#   - a webbed ant is an open invitation: she pounces at once
#   - below DESPERATE of her health she is faster and never lets up
#   - while her brood guards her she is not idle: she keeps spitting web
const BOSS_SIGHT := 32.0
const ENGAGE_RANGE := 70.0
const SPIT_GAP := 3.6          # seconds between web globs at range...
const SPIT_GAP_ANGRY := 2.0    # ...when enraged or frustrated
const FRUSTRATED_AFTER := 5.0  # seconds of chasing without landing anything
const DESPERATE := 0.3
const VOLLEY_COUNT := 3
const VOLLEY_GAP := 0.42
const GUARD_MAX := 14.0        # she rejoins the fight even if some of the brood still live

var state := State.WANDER
var queen_getter: Callable   # returns the colony's queen (Placeable) or null. Set by main.
var target := Vector3.ZERO
var wait := 0.0
var bite_cd := 0.0
var bite_windup := 0.0
var stuck_time := 0.0
var web_immunity := 0.0
var flee_time := 0.0
var time := 0.0
var walk_phase := 0.0
var moving := false
var dead := false
var death_time := 0.0
var ghost := false
var hunt_pounce_cd := 3.0
var move_cd := 5.0
var phase_time := 0.0
var leap_from := Vector3.ZERO
var leap_to := Vector3.ZERO
var phase_three_done := false
var brood_count := BROOD_COUNT
var phase_two_done := false   # boss only: the web and brood phase happens once, at half health
var phase_timer := 0.0
var webs_left := 0
var raise := 0.0
# The pounce, with weight: she sinks low and coils before the jump, springs up off straight legs, flies
# with her legs reaching ahead, and on landing the impact drives her body down past a crouch, legs splayed,
# the abdomen swinging on after it. She holds the crouch a moment, then pushes back up, overshooting a
# little before she settles. Springs, not tweens, so every landing bounces a little differently.
const SQUAT_K := 140.0          # stiffness of the legs (the body's spring toward its target height)
const SQUAT_DAMP := 9.5         # under-damped on purpose: it overshoots and settles
const LAND_KICK := 7.5          # downward speed the impact gives the body
const LAND_PITCH := 3.2         # and how hard it pitches her head down
var squat := 0.0                # body lowered (model units)
var squat_v := 0.0
var tilt := 0.0                 # extra nose-down pitch from the landing
var tilt_v := 0.0
var splay := 0.0
var sag_v := 0.0
var sag := 0.0
var in_air := 0.0
var brood: Array = []
var engaged := false          # the boss is in a fight with you
var frustration := 0.0        # seconds she has chased without hurting you
var spit_cd := 2.0
var guard_time := 0.0
var last_ant_health := -1.0
var legs: Array = []          # (unused: the legs live in the model now)
var model: SpiderModel
var last_pos := Vector3.ZERO
var body_root: Node3D

func _ready() -> void:
	max_health = 80.0
	body_radius = 1.4
	reach_radius = 2.1   # the legs stick out about this far to each side
	flee_below = FLEE_BELOW
	flee_speed = FLEE_SPEED
	evade_chance = 0.35   # quick on her feet: often skitters aside from a blow
	super()
	nocturnal = true
	build_model()
	forward = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	pick_target()

func loot_kind() -> String:
	return "silk"

func set_active(value: bool, smooth: bool = false) -> void:
	if not value:
		cancel_hunt_pounce()
		cancel_bite()
	super(value, smooth)

# Dies the way a real bug does: shudders, topples over onto its back, twitches its legs as they fold
# in, then fades away (see death_anim.gd). The loot drops the moment it dies.
func die() -> void:
	if dead:
		return
	cancel_hunt_pounce()
	cancel_bite()
	dead = true
	climbing = false   # a spider that dies up a tree falls out of it
	# Far from you, a creature's whole region is asleep (not processed), which froze it mid-death until you came
	# close. It now finishes dying on its own, wherever it is.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Registry.remove(self, "creatures")   # can't be hit or counted any more
	DeathAnim.start(self, ant.global_position if ant != null else global_position - global_transform.basis.x)
	died.emit(self)

# While her brood is out, the Broodmother cannot be hurt: clear the little ones first.
func take_damage(amount: float) -> void:
	if is_boss and (state == State.SUMMON or state == State.GUARD):
		return
	if state == State.STUNNED:
		amount *= 1.5
	super(amount)

func on_hurt() -> void:
	if is_boss and not phase_two_done and health > 0.0 and health < max_health * 0.5:
		phase_two_done = true
		state = State.STEPBACK
		phase_timer = 2.5
		return
	if is_boss and phase_two_done and not phase_three_done and health > 0.0 and health < max_health * 0.25 and state != State.SUMMON and state != State.GUARD:
		phase_three_done = true   # a second, smaller brood
		brood_count = LAST_BROOD_COUNT
		state = State.SUMMON
		phase_timer = 1.3
		return
	if is_boss:
		engaged = true
		if state == State.WANDER or state == State.RAID:
			state = State.CHASE
		# Hit from far off: she answers straight away instead of plodding toward you.
		if global_position.distance_to(ant.global_position) > 10.0:
			move_cd = minf(move_cd, 0.6)
			spit_cd = minf(spit_cd, 0.8)
		return
	# Hit from where she could not see you: she knows now, and comes for you (unless she is too hurt).
	if (state == State.WANDER or state == State.RAID) and not wary and retreat_t <= 0.0:
		state = State.CHASE

func turned_on_ant() -> void:
	cancel_hunt_pounce()
	state = State.CHASE

# ---------- Model ----------

func build_model() -> void:
	# A wolf spider (see models/spider_model.gd), inside body_root so the death flip and boss scaling apply.
	body_root = Node3D.new()
	add_child(body_root)
	model = SpiderModel.new()
	model.broodmother = is_boss
	body_root.add_child(model)
	last_pos = global_position

func add_blob(mat: StandardMaterial3D, size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.scale = size
	mi.position = pos
	mi.material_override = mat
	body_root.add_child(mi)

# A thin cylinder stretched between two points.
func make_segment(a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	mi.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	return mi

# ---------- Behavior ----------

func _physics_process(delta: float) -> void:
	if dead:
		death_time += delta
		stick_to_ground(delta)
		if DeathAnim.step(self, death_time):
			queue_free()
		return
	delta = sim_delta(delta)
	if delta <= 0.0:
		return   # far from you: she moves on a later physics step (creature.gd sim_delta)
	if is_loaded.is_valid() and not is_loaded.call(global_position):
		cancel_hunt_pounce()
		cancel_bite()
		return   # the ground here is not built yet, so wait
	if shelter != 0 or not active:
		cancel_hunt_pounce()
		cancel_bite()
	if shelter_step(delta):
		return   # going home to her burrow at dawn, or climbing out of it at dusk
	if not active:
		return   # hiding for the day
	time += delta
	bite_cd -= delta
	hunt_pounce_cd -= delta
	stuck_time -= delta
	web_immunity -= delta
	check_webs()
	moving = false

	var to_ant := ant.global_position - global_position
	var dist := to_ant.length()

	var panic := fire_react(delta)   # near a fire she runs instead of hunting
	var handled := panic or survive_step(delta) or (is_boss and boss_think(delta, to_ant, dist)) or raid_step(delta, dist)
	if handled:
		cancel_bite()
	if handled and not is_boss:
		cancel_hunt_pounce()
	elif not is_boss:
		handled = hunt_pounce_step(delta, dist)
	if not handled:
		match state:
			State.WANDER:
				if dist < (BOSS_SIGHT if is_boss else SIGHT_RANGE) and can_see_ant() and not wary:
					engaged = is_boss
					state = State.CHASE
				elif queen_in_reach():
					state = State.RAID
				else:
					wander(delta)
			State.RAID:
				var q := get_queen()
				if q == null or global_position.distance_to(q.global_position) > QUEEN_SIGHT * 1.3:
					state = State.WANDER
					pick_target()
				elif dist < ANT_PRIORITY and can_see_ant():
					state = State.CHASE
				else:
					var qd := global_position.distance_to(q.global_position)
					if qd < QUEEN_BITE_RANGE:
						face(q.global_position - global_position)
						if bite_cd <= 0.0:
							bite_cd = BITE_INTERVAL
							q.take_damage(QUEEN_BITE_DAMAGE)
					else:
						walk_toward(q.global_position, CHASE_SPEED * 0.8, delta)
			State.CHASE:
				if is_boss and engaged and dist < ENGAGE_RANGE and not ant_hidden():
					if dist < BITE_RANGE * size:
						state = State.ATTACK
					else:
						walk_toward(ant.global_position, CHASE_SPEED * (1.3 if health < max_health * DESPERATE else 1.0), delta)
				elif (dist > LOSE_RANGE and not alerted()) or ant_hidden() or wary:
					state = State.WANDER
					pick_target()
				elif dist < BITE_RANGE * size:
					state = State.ATTACK
				else:
					walk_toward(ant.global_position, CHASE_SPEED, delta)
			State.ATTACK:
				face(to_ant)
				if dist > BITE_RANGE * size * 1.5:
					state = State.CHASE
				elif bite_cd <= BITE_WINDUP_TIME:
					state = State.BITE_WINDUP
					bite_windup = BITE_WINDUP_TIME
			State.BITE_WINDUP:
				face(to_ant)
				if dist > BITE_RANGE * size * 1.5 or ant_hidden():
					cancel_bite()
				else:
					bite_windup -= delta
				if state == State.BITE_WINDUP and bite_windup <= 0.0:
					bite_cd = BITE_INTERVAL
					ant.take_damage(BITE_DAMAGE * damage_mult, global_position)
					state = State.ATTACK
			State.STEPBACK:
				# Backs away so you have room to see the webs coming.
				phase_timer -= delta
				walk_toward(global_position - to_ant, CHASE_SPEED * 1.3, delta)
				if dist >= BACKOFF_DIST or phase_timer <= 0.0:
					state = State.WEBS
					phase_timer = WEB_WINDUP
					webs_left = WEB_COUNT
			State.WEBS:
				face(to_ant)
				phase_timer -= delta
				if phase_timer <= 0.0:
					if webs_left > 0:
						webs_left -= 1
						spit_web(to_ant)
						phase_timer = WEB_GAP
					else:
						state = State.SUMMON
						phase_timer = 1.3
			State.SUMMON:
				face(to_ant)
				phase_timer -= delta
				if phase_timer <= 0.0:
					brood.clear()
					summon_requested.emit(self, brood_count)
					state = State.GUARD
					phase_timer = 1.0   # a moment for the brood to appear before checking on them
			State.GUARD:
				face(to_ant)
				phase_timer -= delta
				guard_time += delta
				# Shielded by her brood, but not idle: she keeps spitting web at you.
				spit_cd -= delta
				if spit_cd <= 0.0 and dist < 34.0:
					spit_cd = SPIT_GAP_ANGRY
					spit_web(to_ant)
				if phase_timer <= 0.0 and (brood_cleared() or guard_time > GUARD_MAX):
					guard_time = 0.0
					state = State.CHASE   # the brood is dead (or she has waited long enough): back to the fight
			State.FLEE:
				flee_time -= delta
				walk_toward(global_position - to_ant, FLEE_SPEED, delta)
				if flee_time <= 0.0:
					state = State.WANDER
					pick_target()

	hurt_motion(delta)
	ease_stop(delta)
	push_apart(delta)
	earth_push(delta)
	keep_clear_of_obstacles(delta)
	stick_to_ground(delta)
	apply_pain()
	animate_visuals(delta)

func cancel_bite() -> void:
	if state == State.BITE_WINDUP:
		state = State.CHASE
		bite_windup = 0.0

func cancel_hunt_pounce() -> void:
	if is_boss:
		return
	if state in [State.HUNT_CROUCH, State.HUNT_POUNCE, State.HUNT_RECOVER]:
		state = State.CHASE
		in_air = 0.0
		if body_root != null:
			body_root.position.y = 0.0
		if model != null:
			model.air = 0.0
	if ring_was_shown:
		set_ring(leap_to, HUNT_POUNCE_RADIUS, false)

func hunt_pounce_step(delta: float, dist: float) -> bool:
	if state not in [State.HUNT_CROUCH, State.HUNT_POUNCE, State.HUNT_RECOVER]:
		if state != State.CHASE or hunt_pounce_cd > 0.0 or stuck_time > 0.0 or wary or climbing:
			return false
		if dist < HUNT_POUNCE_MIN or dist > HUNT_POUNCE_MAX or not can_see_ant():
			return false
		var landing := ant.global_position
		landing.y = burrow_y(landing)
		if absf(landing.y - global_position.y) > 1.5 or (is_loaded.is_valid() and not is_loaded.call(landing)) or not pounce_ok(landing):
			return false
		leap_to = landing
		hunt_pounce_cd = HUNT_POUNCE_COOLDOWN
		cur_speed = 0.0
		phase_time = 0.0
		state = State.HUNT_CROUCH
		set_ring(leap_to, HUNT_POUNCE_RADIUS, true)
		return true
	if stuck_time > 0.0 or ant_hidden():
		cancel_hunt_pounce()
		return false
	phase_time += delta
	match state:
		State.HUNT_CROUCH:
			face(leap_to - global_position)
			if phase_time >= HUNT_POUNCE_WINDUP:
				if not pounce_ok(leap_to):
					cancel_hunt_pounce()
					return false
				state = State.HUNT_POUNCE
				phase_time = 0.0
		State.HUNT_POUNCE:
			walk_toward(leap_to, HUNT_POUNCE_SPEED, delta)
			if global_position.distance_to(leap_to) <= HUNT_POUNCE_RADIUS or phase_time >= HUNT_POUNCE_TIME:
				if global_position.distance_to(leap_to) <= HUNT_POUNCE_RADIUS:
					var off := ant.global_position - leap_to
					if Vector2(off.x, off.z).length() < HUNT_POUNCE_RADIUS and absf(off.y) < 2.0 and can_see_ant():
						ant.take_damage(HUNT_POUNCE_DAMAGE * damage_mult, global_position)
				set_ring(leap_to, HUNT_POUNCE_RADIUS, false)
				state = State.HUNT_RECOVER
				phase_time = 0.0
				cur_speed = 0.0
				landing_impact()
		State.HUNT_RECOVER:
			if phase_time >= HUNT_POUNCE_RECOVERY:
				state = State.CHASE
	return true

# ---------- Boss moves ----------

# Returns true while a pounce, stun or curtain is running (the normal chase and bite are skipped).
func boss_think(delta: float, to_ant: Vector3, dist: float) -> bool:
	phase_time += delta
	# Has she hurt you lately? A bite, a pounce or a web that stuck all count.
	if last_ant_health >= 0.0 and (ant.health < last_ant_health - 0.01 or ant.webbed_time > 0.0):
		frustration = 0.0
	last_ant_health = ant.health
	var desperate := health < max_health * DESPERATE
	match state:
		State.CHASE, State.ATTACK:
			engaged = true
			frustration += delta
			var frustrated := frustration > FRUSTRATED_AFTER
			var rate := 1.0 * (1.4 if enraged else 1.0) * (1.6 if desperate else 1.0)
			move_cd -= delta * rate
			spit_cd -= delta
			var target := ant.global_position
			target.y = burrow_y(target)
			# You are stuck in her web: she leaps on you at once.
			if ant.webbed_time > 0.3 and dist > 3.0 and dist < 24.0 and pounce_ok(target):
				move_cd = maxf(move_cd, 1.2)
				start_pounce(target)
				return true
			if move_cd <= 0.0 and dist < 30.0:
				move_cd = randf_range(1.0, 1.8) if frustrated else randf_range(MOVE_GAP_MIN, MOVE_GAP_MAX) / (1.6 if desperate else 1.0)
				phase_time = 0.0
				if dist > 4.0 and pounce_ok(target) and (frustrated or randf() < 0.7):
					start_pounce(target)
				elif frustrated or randf() < 0.5:
					state = State.VOLLEY   # you are out of reach: a volley of web instead
					webs_left = VOLLEY_COUNT + (1 if desperate else 0)
					phase_timer = 0.35
				else:
					state = State.CURTAIN
				return true
			# Between moves, globs of web at range.
			if spit_cd <= 0.0 and dist > 7.0 and dist < 34.0 and can_see_ant():
				spit_cd = SPIT_GAP_ANGRY if (enraged or frustrated or desperate) else SPIT_GAP
				spit_web(to_ant)
			return false
		State.VOLLEY:
			face(to_ant)
			phase_timer -= delta
			if phase_timer <= 0.0:
				if webs_left > 0:
					webs_left -= 1
					spit_web(to_ant)
					phase_timer = VOLLEY_GAP
				else:
					state = State.CHASE
			return true
		State.CROUCH:
			face(leap_to - global_position)
			set_ring(leap_to, POUNCE_RADIUS, true)
			if phase_time >= CROUCH_TIME:
				state = State.LEAP
				phase_time = 0.0
				leap_from = global_position
				ghost = true
			return true
		State.LEAP:
			var u := clampf(phase_time / LEAP_TIME, 0.0, 1.0)
			var p := leap_from.lerp(leap_to, u)
			p.y += sin(u * PI) * LEAP_HEIGHT
			global_position = p
			set_ring(leap_to, POUNCE_RADIUS, true)
			if u >= 1.0:
				land()
			return true
		State.STUNNED:
			# After a pounce she gathers herself; less and less as her patience and health run out.
			var stun := STUN_TIME
			if frustration > FRUSTRATED_AFTER:
				stun = 0.6
			elif desperate:
				stun = 0.9
			if phase_time >= stun:
				state = State.CHASE
			return true
		State.CURTAIN:
			face(to_ant)
			if phase_time >= CURTAIN_WINDUP:
				spawn_curtain(to_ant)
				state = State.CHASE
				phase_time = 0.0
			return true
	return false

func start_pounce(target: Vector3) -> void:
	state = State.CROUCH
	phase_time = 0.0
	leap_to = target   # she aims once, so you can step away

# A pounce only makes sense when you are on the ground and nothing solid is on the way or at the
# landing spot. Up a tree, behind a trunk or beside a rock she uses the web curtain instead.
func pounce_ok(target: Vector3) -> bool:
	if climbing:
		return false   # no leaping off a trunk
	if water_depth_at(target.x, target.z) > 0.3:
		return false   # she will not land in the water
	if ground_at.is_valid():
		var g := float(ground_at.call(target.x, target.z))
		if ant.global_position.y > g + 2.5:
			return false   # you are up a tree or on a rock
	var lift := Vector3(0.0, 1.5, 0.0)
	if not cast(global_position + lift, target + lift).is_empty():
		return false   # something solid on the way
	var r := reach_radius * size
	for i in 8:
		var a := TAU * float(i) / 8.0
		var edge := target + lift + Vector3(cos(a), 0.0, sin(a)) * r
		if not cast(target + lift, edge).is_empty():
			return false   # landing spot is against a trunk or rock
	return true

func land() -> void:
	ghost = false
	landing_impact()
	Effects.dust(get_parent(), global_position + Vector3(0, 0.3, 0), 1.4 * size)
	set_ring(leap_to, 1.0, false)
	var off := ant.global_position - leap_to
	if Vector2(off.x, off.z).length() < POUNCE_RADIUS and off.y < 2.0:
		ant.take_damage(POUNCE_DAMAGE * damage_mult, global_position)
		frustration = 0.0
	state = State.STUNNED
	phase_time = 0.0

func landing_impact() -> void:
	squat_v += LAND_KICK
	tilt_v += LAND_PITCH
	sag_v -= 4.0
	splay = 0.35
	in_air = 0.0

# The springs of the pounce: how low the body is, its landing pitch, the splayed legs and the abdomen's swing.
func pounce_body(delta: float) -> void:
	var target := 0.0
	match state:
		State.CROUCH:
			# Sinks low and coils, trembling a little as the tension builds.
			var c := clampf(phase_time / (CROUCH_TIME * 0.6), 0.0, 1.0)
			target = 0.42 * c + sin(phase_time * 55.0) * 0.012 * c
		State.HUNT_CROUCH:
			var c := clampf(phase_time / (HUNT_POUNCE_WINDUP * 0.6), 0.0, 1.0)
			target = 0.52 * c + sin(phase_time * 45.0) * 0.018 * c
		State.HUNT_POUNCE:
			target = -0.08
			in_air = minf(1.0, in_air + delta * 9.0)
		State.HUNT_RECOVER:
			target = 0.38 if phase_time < HUNT_POUNCE_RECOVERY * 0.45 else 0.0
		State.LEAP:
			target = -0.08
			in_air = minf(1.0, in_air + delta * 9.0)
		State.STUNNED:
			# Holds the crouch the landing drove her into, then pushes back up.
			var stun := 0.6 if frustration > FRUSTRATED_AFTER else (0.9 if health < max_health * DESPERATE else STUN_TIME)
			target = 0.38 if phase_time < stun * 0.55 else 0.0
	if state != State.LEAP and state != State.HUNT_POUNCE:
		in_air = maxf(0.0, in_air - delta * 12.0)
	if state == State.LEAP and phase_time < delta * 1.5:
		squat_v -= 9.0   # the legs snap straight as she springs
	var d := minf(delta, 0.05)
	squat_v += (SQUAT_K * (target - squat) - SQUAT_DAMP * squat_v) * d
	squat += squat_v * d
	squat = clampf(squat, -0.3, 0.72)   # the belly stops at the ground
	tilt_v += (-90.0 * tilt - 8.0 * tilt_v) * d
	tilt += tilt_v * d
	sag_v += (-110.0 * sag - 6.0 * sag_v - squat_v * 1.2) * d
	sag += sag_v * d
	splay = move_toward(splay, 0.12 if target > 0.3 else 0.0, delta * 0.6)
	model.drop = squat
	model.spread = splay
	model.air = in_air
	model.sag = clampf(sag, -0.35, 0.35)

# A line of web patches across the ground between her and you, with a gap to slip through.
func spawn_curtain(to_ant: Vector3) -> void:
	var flat := to_ant - up * to_ant.dot(up)
	if flat.length() < 0.1:
		return
	var along := flat.normalized()
	var across := along.cross(Vector3.UP).normalized()
	var centre := global_position + along * minf(flat.length() * 0.6, 9.0)
	var gap := randi_range(2, CURTAIN_PATCHES - 3)
	for i in CURTAIN_PATCHES:
		if i == gap or i == gap + 1:
			continue
		var pos := centre + across * (float(i) - float(CURTAIN_PATCHES - 1) * 0.5) * CURTAIN_SPACING
		if ground_at.is_valid():
			pos.y = float(ground_at.call(pos.x, pos.z))
		var patch := WebPatch.new()
		patch.ant = ant
		get_parent().add_child(patch)
		patch.global_position = pos

# Spits one glob of web at where you are now.
func spit_web(to_ant: Vector3) -> void:
	var shot := WebShot.new()
	shot.ant = ant
	var from := global_position + up * (1.8 * size) + forward * (1.2 * size)
	var aim := (ant.global_position + ant.basis.y * 0.4) - from
	shot.velocity = aim.normalized() * WebShot.SPEED
	get_parent().add_child(shot)
	shot.global_position = from

func brood_cleared() -> bool:
	for b in brood:
		if is_instance_valid(b) and not bool(b.get("dead")):
			return false
	return true

# Walk into a silk trap and you get stuck for a few seconds.
func check_webs() -> void:
	if stuck_time > 0.0 or web_immunity > 0.0:
		return
	for t in Registry.nearby("traps", global_position, Placeable.TRAP_RADIUS):
		var web := t as Placeable
		var off := web.global_position - global_position
		if Vector2(off.x, off.z).length() < Placeable.TRAP_RADIUS and absf(off.y) < 2.0:
			if web.try_catch():
				stuck_time = STUCK_SECONDS
				web_immunity = STUCK_SECONDS + WEB_COOLDOWN
				return

func get_queen() -> Placeable:
	if not queen_getter.is_valid():
		return null
	var q = queen_getter.call()
	if is_instance_valid(q):
		return q
	return null

func queen_in_reach() -> bool:
	var q := get_queen()
	return q != null and global_position.distance_to(q.global_position) < QUEEN_SIGHT

func wander(delta: float) -> void:
	if wait > 0.0:
		wait -= delta
		return
	var d := global_position.distance_to(target)
	var near_wall := d < 4.0 * maxf(size, 1.0) and blocked((target - global_position).normalized(), d, true)   # the spot is inside or behind something: close enough
	if d < maxf(1.5, 1.2 * size) or near_wall or goal_stuck(target, d, delta):
		wait = randf_range(1.0, 3.0)
		pick_target()
		reset_goal()
		return
	walk_toward(target, WANDER_SPEED, delta)

func pick_target() -> void:
	var a := randf() * TAU
	var r := randf_range(3.0, WANDER_RADIUS)
	target = home + Vector3(cos(a) * r, 0, sin(a) * r)
	if water_depth_at(target.x, target.z) > 0.3:
		target = dry_spot(home, 3.0, WANDER_RADIUS)

func face(dir: Vector3) -> void:
	var flat := dir - up * dir.dot(up)
	if flat.length() > 0.01:
		forward = flat.normalized()

# Walk toward a point along the ground, going around steep obstacles.
func walk_toward(goal: Vector3, speed: float, delta: float) -> void:
	var point := plan_climb(goal)   # may turn trunks into walkable ground, or send it back down
	var dir := point - global_position
	var flat := dir - up * dir.dot(up)
	if flat.length() < 0.05:
		flat = Vector3(dir.x, 0.0, dir.z)   # its tilt lines up with the goal: head for it across the ground
		if flat.length() < 0.05:
			return
	flat = spread(flat.normalized(), dir.length(), speed, delta)
	var step := speed * path_speed * water_slow * delta * (STUCK_SPEED if stuck_time > 0.0 else 1.0)
	watch_stuck(delta)
	var chosen := steer_clear(flat, step, delta)
	if chosen == Vector3.ZERO:
		return
	forward = forward.lerp(chosen, minf(1.0, 10.0 * delta)).normalized()
	var top := speed * path_speed * water_slow * (STUCK_SPEED if stuck_time > 0.0 else 1.0) * turn_slow(forward, chosen)
	cur_speed = move_toward(cur_speed, top, top * (8.0 if top > 9.5 else 3.0) * delta)
	var go := forward
	if blocked(go, cur_speed * delta + 0.5, true):
		go = chosen
	var to := global_position + go * cur_speed * delta
	if not room_at(to):
		to += up * cur_speed * delta   # up the slope a little, never into the earth (creature.gd room_at)
		if not room_at(to):
			cur_speed = 0.0
			return
	global_position = to
	last_dir = go
	moving = true

func space() -> PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state

func cast(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	if ant != null:
		q.exclude = [ant.get_rid()]
	return space().intersect_ray(q)

# True if something steep or tall is in the way in this direction.
# Is there a wall, tree or rock ahead? Three rays (middle, left, right) are cast as wide as the
# body, so a big creature does not squeeze its sides through a gap or clip a trunk beside it.
# A narrow check (middle ray only) is the fallback when the wide check finds no way through.
func blocked(dir: Vector3, length: float, narrow: bool = false) -> bool:
	var r := (reach_radius if reach_radius > 0.0 else body_radius) * size
	if water_blocks(dir, length + r):
		return true   # deep water: she will not walk in
	var from := global_position + up * (0.8 * maxf(size, 1.0))
	if squeeze_time > 0.0:
		narrow = true   # stuck a moment ago: squeeze through on its body width
		r = body_radius * size * 0.6
	var offsets := [0.0] if narrow else [0.0, -r * 0.5, r * 0.5, -r * 0.95, r * 0.95]
	var side := dir.cross(up).normalized()
	for o in offsets:
		var start: Vector3 = from + side * float(o)
		var hit := cast(start, start + dir * (length + (0.0 if narrow else r)))
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if n.dot(up) < 0.55:   # a gentle slope is walkable, a wall is not
			if bank_ok(hit, dir):
				continue   # a bank of earth it can scramble up
			if climb_ok and (climbing or is_tree(hit)):
				continue   # a trunk she is climbing, or about to
			return true
	return false

func can_see_ant() -> bool:
	if ant_hidden():
		return false
	var from := global_position + up * 1.2
	var hit := cast(from, ant.global_position + Vector3(0, 0.5, 0))
	return hit.is_empty()

var pose := GroundPose.new()

# Rest on the ground below, tilt with it, and fall if there isn't any.
# A ray that hits a surface from behind means we have ended up inside the ground,
# so in that case we climb back out instead of sinking further.
func stick_to_ground(delta: float) -> void:
	if ghost:
		return   # mid-leap: it follows its arc, not the ground
	if not dead:
		try_mount()
		if climbing:
			climb_stick(delta)
			if climbing:
				pose.relax(self, body_root, delta)
				return
		if water_float(delta):
			pose.relax(self, body_root, delta)
			return
	var found := false
	var inside := false
	for lift in [1.2, 0.5]:
		var from: Vector3 = global_position + Vector3.UP * float(lift)
		var hit := cast(from, global_position + Vector3.DOWN * 3.0)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if n.y <= 0.05:
			inside = true   # a back face or a ceiling: we are inside rock
			continue
		found = true
		if fall_speed > 7.0:
			pose.impact(clampf(fall_speed / 16.0, 0.3, 1.0))   # it lands with a thump
		fall_speed = 0.0
		up = Creature.safe_up(up, n, minf(1.0, 8.0 * delta))
		global_position = global_position.lerp(hit["position"], minf(1.0, 18.0 * delta))
		pose.ground(self, body_root, hit["position"], n, delta)   # its body on all its feet, and its weight (ground_pose.gd)
		break
	if not found:
		pose.relax(self, body_root, delta)
		if inside:
			global_position.y += 7.0 * delta   # scramble up out of the ground (a steep bank it is climbing)
		else:
			fall_speed += 20.0 * delta
			global_position.y -= fall_speed * delta
			if global_position.y < -20.0:
				global_position = home + Vector3(0, 5, 0)
				fall_speed = 0.0
	if not up.is_finite() or up.y < 0.2:
		up = Vector3.UP
	if not climbing and up.y < 0.72:
		# On a steep bank it leans into the slope but stays upright enough to keep walking: tipped right
		# over onto its side, "forward" toward the top of the bank would vanish and it would stall.
		var lean := Vector3(up.x, 0.0, up.z).normalized()
		up = (lean * 0.69 + Vector3.UP * 0.72).normalized()
	var f := forward - up * forward.dot(up)
	if f.length() < 0.01:
		f = Vector3.FORWARD
	global_transform.basis = Basis.looking_at(f.normalized(), up)

func animate_visuals(delta: float) -> void:
	animate(delta)

func animate(delta: float) -> void:
	pounce_body(delta)
	delta = animation_delta(delta)
	if delta <= 0.0:
		return
	# The legs step at the speed the body really moves, so the feet do not slide.
	var speed := (global_position - last_pos).length() / maxf(delta, 0.0001) if moving and state != State.LEAP else 0.0
	last_pos = global_position
	model.threat = state in [State.BITE_WINDUP, State.CROUCH, State.HUNT_CROUCH, State.SUMMON, State.VOLLEY, State.CURTAIN]
	model.animate(delta, minf(speed, 12.0) / size)
	# A quick lunge forward when biting.
	var lunge := 0.0
	if state == State.ATTACK:
		lunge = maxf(0.0, bite_cd) / BITE_INTERVAL
		lunge = (1.0 - lunge) * 0.0 + (1.0 - absf(lunge * 2.0 - 1.0)) * 0.3
	body_root.position.z = -lunge
	body_root.position.y = sin(PI * clampf(phase_time / HUNT_POUNCE_TIME, 0.0, 1.0)) * 0.55 if state == State.HUNT_POUNCE else 0.0
	# Rears up while it winds up its webs and when it calls the brood.
	var raise_to := 0.0
	if state == State.SUMMON:
		raise_to = 0.7
	elif state == State.WEBS and phase_timer > WEB_GAP * 0.5:
		raise_to = 0.55
	elif state == State.CROUCH or state == State.HUNT_CROUCH:
		raise_to = -0.12
	elif state == State.HUNT_POUNCE:
		raise_to = 0.25
	elif state == State.LEAP:
		# Nose up as she leaves the ground, nose down as she comes in to land.
		raise_to = lerpf(0.35, -0.2, clampf(phase_time / LEAP_TIME, 0.0, 1.0))
	raise = lerpf(raise, raise_to, minf(1.0, 8.0 * delta))
	body_root.rotation.x = raise - tilt
