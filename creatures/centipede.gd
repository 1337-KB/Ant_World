class_name Centipede
extends Crawler

# A fast night hunter, long and segmented. Its bite is weak but poisons: you keep losing
# health for a few seconds afterwards, until you eat sugar. It is a little slower than a
# sprinting ant, so sprint away. It also goes for the queen, but bites her gently.
# After biting an ant, it pulls away briefly before coming in again. Killing one drops sugar.

enum State { WANDER, CHASE, ATTACK, FLEE, RAID, COIL, SWEEP, BURROW, TUNNEL, RUMBLE, STUN, SPIT, TAIL, PROWL, HIT_AND_RUN, BITE_WINDUP }

const CHASE_SPEED := 8.5
const FLEE_SPEED := 9.0
const SIGHT_RANGE := 20.0
const LOSE_RANGE := 32.0
const BITE_RANGE := 2.6
const BITE_DAMAGE := 5.0
const BITE_INTERVAL := 1.2
const BITE_WINDUP_TIME := 0.8
const BITE_DODGE_CUE := 0.25
const POISON_SECONDS := 5.0
const POISON_DPS := 3.0
const FLEE_BELOW := 0.25
const QUEEN_SIGHT := 45.0
const QUEEN_BITE_RANGE := 3.6
const QUEEN_BITE_DAMAGE := 3.0
const ANT_PRIORITY := 9.0
const SEGMENTS := 9
const SEG_SPACING := 0.78
const HIT_RUN_TIME := 1.3
const HIT_RUN_DISTANCE := 7.0

# Boss moves. The Elder Centipede coils up and whips its body round in a circle (get out of the
# red ring, or jump over it), and burrows to come up under you (move out of the ring where it
# will surface). Both leave it open to attack afterwards.
const SWEEP_RADIUS := 9.0
const COIL_TIME := 1.1
const SWEEP_TIME := 1.2
const SWEEP_DAMAGE := 18.0
const BURROW_TIME := 0.6
const TUNNEL_SPEED := 17.0
const RUMBLE_TIME := 1.2
const ERUPT_RADIUS := 5.5
const ERUPT_DAMAGE := 22.0
const STUN_TIME := 1.6
const SPIT_WINDUP := 0.8
const SPIT_COUNT := 3
const TAIL_WINDUP := 0.6
const TAIL_RADIUS := 5.0
const TAIL_DAMAGE := 14.0
const TAIL_GAP := 3.0          # seconds between tail whips
const MOVE_GAP_MIN := 3.5
const MOVE_GAP_MAX := 5.5

# The Elder's temper. It does not stand and take it:
#   - once the fight starts it never loses interest while you are within ENGAGE_RANGE
#   - between moves it spits single globs of poison at you from range
#   - from far off it burrows and tunnels to you instead of crawling
#   - up a tree, where it cannot climb, it spits volleys at you
#   - FRUSTRATED: when it has gone a while without hurting you, it burrows, sweeps and spits again
#     and again with hardly a pause
#   - below DESPERATE of its health it is faster and barely rests after a move
const BOSS_SIGHT := 32.0
const ENGAGE_RANGE := 70.0
const FRUSTRATED_AFTER := 5.0
const DESPERATE := 0.3
const GLOB_GAP := 3.5          # seconds between single globs at range...
const GLOB_GAP_ANGRY := 2.0    # ...when enraged, frustrated or desperate
const UP_HIGH := 2.0           # you are this far above the ground: out of its reach
# It does not run you down nonstop. It chases at about your walking pace (a sprint gets you away), and after
# a few seconds of chasing it backs off and circles you at a distance, spitting, before it comes in again.
const BOSS_CHASE := 6.5
const BOSS_CHASE_DESPERATE := 7.5
const CHASE_BURST := 4.0       # seconds it chases before backing off to circle
const PROWL_TIME := 3.0        # seconds it circles you
const PROWL_RADIUS := 13.0
const PROWL_SPEED := 4.0

var state := State.WANDER
var bite_cd := 0.0
var bite_windup := 0.0
var bite_warning: Label3D
var thought_this_frame := false
var flee_time := 0.0
var tail_cd := 2.0
var chain := 0                # burrows done in a row (below a quarter health it chains two)
var move_cd := 4.0            # boss: seconds until its next special move
var phase_time := 0.0
var sweep_hit := false
var spin := 0.0
var curl := 0.0               # 0 = stretched out, 1 = coiled tight
var dive := 0.0               # how far it has sunk into the ground (0..1)
var erupt_point := Vector3.ZERO
var segs: Array = []          # each: {"node": Node3D, "z": float, "legs": Array}
var kit: CentipedeModel        # builds and animates the body parts and legs
var last_pos := Vector3.ZERO
var engaged := false
var frustration := 0.0
var last_ant_health := -1.0
var glob_cd := 2.0
var after_spit := false       # the breather after a spit is short
var chase_t := 0.0
var prowl_t := 0.0
var prowl_side := 1.0
var hit_run_left := 0.0

# The size a grown centipede spawns at (1 = the model as built, about 6 ant lengths long).
# Tried at 2.0 (true to life, 12 ant lengths) and it looked too big.
const NORMAL_SIZE := 1.0

# The boss moves were set for an Elder Centipede at size 2.4; they reach out in step with its size.
func moves_k() -> float:
	return size / 2.4

func _ready() -> void:
	max_health = 60.0
	can_climb = false   # too long and heavy for trunks
	body_radius = 1.0
	hit_radius = 1.2
	hit_offset = Vector3(0, 0.6, 0.8)   # just behind the head, where the body is thickest
	wander_speed = 3.0
	nocturnal = true
	uses_trail = true
	flee_below = FLEE_BELOW
	flee_speed = FLEE_SPEED
	evade_chance = 0.2
	super()

func loot_kind() -> String:
	return "sugar"

# Underground it cannot be hurt, and it is easy prey while stunned after a move.
func take_damage(amount: float) -> void:
	if is_boss and (state == State.BURROW or state == State.TUNNEL or state == State.RUMBLE):
		return
	if state == State.STUN:
		amount *= 1.5
	super(amount)

func on_hurt() -> void:
	if is_boss:
		engaged = true
		if state == State.WANDER or state == State.RAID or state == State.FLEE:
			state = State.CHASE
		# Hit from far off: it answers straight away instead of crawling toward you.
		if global_position.distance_to(ant.global_position) > 10.0:
			move_cd = minf(move_cd, 0.8)
			glob_cd = minf(glob_cd, 0.6)
		return
	# Hit from where it could not see you: it knows now, and comes for you (unless it is too hurt).
	if (state == State.WANDER or state == State.RAID) and not wary and retreat_t <= 0.0:
		state = State.CHASE

func turned_on_ant() -> void:
	state = State.CHASE

func build_model() -> void:
	# Baked redheaded-centipede anatomy on the original trail-following body chain.
	body_root = Node3D.new()
	add_child(body_root)
	kit = CentipedeModel.new()
	var head := Node3D.new()
	head.position = Vector3(0, 0.55, -0.4)
	body_root.add_child(head)
	kit.build_head(head)
	bite_warning = Label3D.new()
	bite_warning.text = "!"
	bite_warning.font_size = 100
	bite_warning.outline_size = 12
	bite_warning.pixel_size = 0.01
	bite_warning.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bite_warning.visible = false
	add_child(bite_warning)
	for i in SEGMENTS:
		var node := Node3D.new()
		var z := 0.25 + i * SEG_SPACING
		node.position = Vector3(0, 0.55, z)
		body_root.add_child(node)
		kit.build_segment(node, i, SEGMENTS)
		segs.append({"node": node, "z": z, "legs": []})
	last_pos = global_position

func queen_in_reach() -> bool:
	var q := get_queen()
	return q != null and global_position.distance_to(q.global_position) < QUEEN_SIGHT

func _physics_process(delta: float) -> void:
	thought_this_frame = false
	super(delta)
	if sim_skip:
		return   # it did not move this step (creature.gd sim_delta)
	if state == State.BITE_WINDUP and (not thought_this_frame or dead):
		state = State.CHASE
	if bite_warning != null:
		bite_warning.visible = state == State.BITE_WINDUP and not dead

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	thought_this_frame = true
	bite_cd -= delta
	if is_boss:
		if boss_think(delta, to_ant, dist):
			return
	match state:
		State.WANDER:
			if dist < SIGHT_RANGE and can_see_ant() and not wary:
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
					walk_toward(q.global_position, CHASE_SPEED * 0.7, delta)
		State.CHASE:
			var lose := ENGAGE_RANGE if (is_boss and engaged) else LOSE_RANGE
			if (dist > lose and not alerted()) or ant_hidden() or wary:
				state = State.WANDER
				engaged = false
				pick_target()
			elif dist < BITE_RANGE * size:
				state = State.ATTACK
			else:
				var speed := CHASE_SPEED
				if is_boss:
					speed = BOSS_CHASE_DESPERATE if desperate() else BOSS_CHASE
				walk_toward(ant.global_position, speed, delta)
		State.ATTACK:
			face(to_ant)
			if dist > BITE_RANGE * size * 1.5:
				state = State.CHASE
			elif bite_cd <= 0.0:
				state = State.BITE_WINDUP
				bite_windup = BITE_WINDUP_TIME
				update_bite_warning()
		State.BITE_WINDUP:
			face(to_ant)
			if dist > BITE_RANGE * size * 1.5 or ant_hidden():
				state = State.CHASE
				bite_warning.visible = false
				return
			bite_windup -= delta
			if bite_windup <= 0.0:
				bite_warning.visible = false
				bite_cd = BITE_INTERVAL
				ant.take_damage(BITE_DAMAGE * damage_mult, global_position)
				if ant.invuln <= 0.0:
					ant.apply_poison(POISON_SECONDS, POISON_DPS)
				if not is_boss:
					state = State.HIT_AND_RUN
					hit_run_left = HIT_RUN_TIME
				else:
					state = State.ATTACK
			else:
				update_bite_warning()
		State.HIT_AND_RUN:
			hit_run_left -= delta
			if hit_run_left <= 0.0 or dist >= HIT_RUN_DISTANCE or ant_hidden():
				state = State.CHASE
			else:
				var away := -to_ant + up * to_ant.dot(up)
				if away.length_squared() < 0.01:
					away = -forward
				walk_toward(global_position + away.normalized() * HIT_RUN_DISTANCE, CHASE_SPEED, delta)
		State.FLEE:
			flee_time -= delta
			walk_toward(global_position - to_ant, FLEE_SPEED, delta)
			if flee_time <= 0.0:
				state = State.WANDER
				pick_target()

func update_bite_warning() -> void:
	bite_warning.position = Vector3(0, 2.2 * size, -0.4 * size)
	bite_warning.modulate = Color("ff5948") if bite_windup <= BITE_DODGE_CUE else Color("ffd25c")
	bite_warning.visible = true

func raid_step(delta: float, dist: float) -> bool:
	var was_fighting := raid_fighting
	var handled := super(delta, dist)
	if was_fighting and not raid_fighting and state == State.HIT_AND_RUN:
		state = State.CHASE
	return handled

# ---------- Boss moves ----------

# Returns true when a special move is running (the normal chase and bite are skipped).
func boss_think(delta: float, to_ant: Vector3, dist: float) -> bool:
	phase_time += delta
	var flat := to_ant - up * to_ant.dot(up)
	# Has it hurt you lately? A bite, a hit or poison still working all count.
	if last_ant_health >= 0.0 and ant.health < last_ant_health - 0.01:
		frustration = 0.0
	last_ant_health = ant.health
	var frustrated := frustration > FRUSTRATED_AFTER
	match state:
		State.WANDER, State.RAID:
			if (engaged and dist < ENGAGE_RANGE and not ant_hidden()) or (dist < BOSS_SIGHT and can_see_ant()):
				engaged = true
				state = State.CHASE
			return false
		State.PROWL:
			# Circles you at a distance, still spitting, and its moves still come.
			prowl_t -= delta
			glob_cd -= delta
			move_cd -= delta * (1.4 if enraged else 1.0)
			var away := -flat.normalized() if flat.length() > 0.1 else -forward
			var side := up.cross(away).normalized() * prowl_side
			var goal := ant.global_position + (away * PROWL_RADIUS + side * 6.0)
			walk_toward(goal, PROWL_SPEED, delta)
			face(to_ant)
			if glob_cd <= 0.0 and dist > 8.0 and dist < 34.0 and can_see_ant():
				glob_cd = GLOB_GAP_ANGRY if (enraged or desperate()) else GLOB_GAP
				spit_poison(1)
			if prowl_t <= 0.0 or move_cd <= 0.0:
				state = State.CHASE
				chase_t = 0.0
			return true
		State.CHASE, State.ATTACK:
			engaged = true
			frustration += delta
			if state == State.CHASE:
				chase_t += delta
			# Done chasing for now: it backs off and circles (more briefly when frustrated or nearly dead).
			if chase_t > CHASE_BURST and dist < 30.0:
				state = State.PROWL
				prowl_t = PROWL_TIME * (0.5 if (frustrated or desperate()) else 1.0)
				prowl_side = 1.0 if randf() < 0.5 else -1.0
				chase_t = 0.0
				frustration = maxf(0.0, frustration - 2.0)   # it chose to back off
				return true
			move_cd -= delta * (1.4 if enraged else 1.0) * (1.6 if desperate() else 1.0)
			glob_cd -= delta
			tail_cd -= delta
			# Stand behind it and the tail whips round.
			var behind := forward.dot(flat.normalized()) < -0.2 if flat.length() > 0.1 else false
			if tail_cd <= 0.0 and behind and dist < TAIL_RADIUS * moves_k() * 2.0:
				state = State.TAIL
				phase_time = 0.0
				return true
			if move_cd <= 0.0 and dist < ENGAGE_RANGE and dist > 2.0:
				var high := ant_height() > UP_HIGH
				var can_dig := water_depth_at(ant.global_position.x, ant.global_position.z) < 0.5 * size   # never up under you in water
				if high or not can_dig:
					start_spit()   # out of reach: poison instead
				elif dist > 26.0:
					begin_burrow()   # far off: it tunnels to you
				elif dist < SWEEP_RADIUS * moves_k() * 0.8 and randf() < (0.5 if frustrated else 0.65):
					begin_sweep()
				elif dist > 11.0 and randf() < (0.25 if frustrated else 0.45):
					start_spit()
				else:
					begin_burrow()
				# Frustrated, it hardly pauses between moves.
				move_cd = randf_range(1.2, 2.0) if frustrated else randf_range(MOVE_GAP_MIN, MOVE_GAP_MAX) / (1.6 if desperate() else 1.0)
				return true
			# Between moves, single globs at range.
			if glob_cd <= 0.0 and dist > 8.0 and dist < 34.0 and can_see_ant():
				glob_cd = GLOB_GAP_ANGRY if (enraged or frustrated or desperate()) else GLOB_GAP
				spit_poison(1)
			return false
		State.SPIT:
			face(to_ant)
			if phase_time >= SPIT_WINDUP:
				spit_poison(SPIT_COUNT + (2 if desperate() else 0))
				state = State.STUN   # a short breather after spitting
				after_spit = true
				phase_time = 0.0
			return true
		State.TAIL:
			var tail_pos := global_position - forward * (float(SEGMENTS) * SEG_SPACING * size * 0.45)
			set_ring(tail_pos, TAIL_RADIUS * moves_k(), true)
			if phase_time >= TAIL_WINDUP:
				set_ring(tail_pos, 1.0, false)
				var off := ant.global_position - tail_pos
				if Vector2(off.x, off.z).length() < TAIL_RADIUS * moves_k() and off.y < 2.0:
					ant.take_damage(TAIL_DAMAGE * damage_mult, global_position)
					if ant.invuln <= 0.0:
						ant.apply_poison(POISON_SECONDS, POISON_DPS)
				tail_cd = TAIL_GAP
				state = State.CHASE
			return true
		State.COIL:
			face(to_ant)
			set_ring(global_position, SWEEP_RADIUS * moves_k(), true)
			if phase_time >= COIL_TIME:
				state = State.SWEEP
				phase_time = 0.0
				sweep_hit = false
				after_spit = false
			return true
		State.SWEEP:
			spin += delta * TAU * 2.0 / SWEEP_TIME
			set_ring(global_position, SWEEP_RADIUS * moves_k(), true)
			# One hit, halfway through the spin: out of the ring, or in the air, and it misses.
			if not sweep_hit and phase_time >= SWEEP_TIME * 0.5:
				sweep_hit = true
				var off := ant.global_position - global_position
				var along := Vector2(off.x, off.z).length()
				if along < SWEEP_RADIUS * moves_k() and off.y < 0.9:
					ant.take_damage(SWEEP_DAMAGE * damage_mult, global_position)
					if ant.invuln <= 0.0:
						ant.apply_poison(POISON_SECONDS, POISON_DPS)
			if phase_time >= SWEEP_TIME:
				set_ring(global_position, 1.0, false)
				state = State.STUN
				phase_time = 0.0
				spin = 0.0
			return true
		State.BURROW:
			solid = false
			dive = minf(1.0, dive + delta / BURROW_TIME)
			if dive >= 1.0:
				state = State.TUNNEL
				ghost = true
				phase_time = 0.0
			return true
		State.TUNNEL:
			# Swims through the ground toward you, out of sight.
			var dir := flat.normalized() if flat.length() > 0.01 else forward
			global_position += dir * TUNNEL_SPEED * delta
			global_position.y = lerpf(global_position.y, burrow_y(global_position), minf(1.0, 3.0 * delta))
			forward = dir
			if flat.length() < 14.0 or phase_time > 5.0:
				erupt_point = ant.global_position
				erupt_point.y = burrow_y(erupt_point)   # comes up on the ground, never on a tree
				state = State.RUMBLE
				phase_time = 0.0
			return true
		State.RUMBLE:
			# It stops tracking you: the ring shows where it will come up.
			set_ring(erupt_point, ERUPT_RADIUS * moves_k(), true)
			ring.scale = Vector3(ERUPT_RADIUS * moves_k(), 1.0, ERUPT_RADIUS * moves_k()) * (1.0 + 0.06 * sin(phase_time * 25.0))
			var to_pt := erupt_point - global_position
			to_pt.y = 0.0
			if to_pt.length() > 0.5:
				global_position += to_pt.normalized() * minf(to_pt.length(), TUNNEL_SPEED * 1.3 * delta)
			global_position.y = lerpf(global_position.y, erupt_point.y, minf(1.0, 4.0 * delta))
			if phase_time >= RUMBLE_TIME * (0.6 if chain > 0 else 1.0):
				erupt()
			return true
		State.STUN:
			solid = true
			dive = maxf(0.0, dive - delta * 4.0)
			# Less and less of a breather as its patience and health run out.
			var stun := STUN_TIME
			if after_spit:
				stun = 0.5
			elif frustrated:
				stun = 0.8
			elif desperate():
				stun = 1.0
			if phase_time >= stun:
				after_spit = false
				state = State.CHASE
			return true
	return false

func begin_sweep() -> void:
	state = State.COIL
	phase_time = 0.0

func begin_burrow() -> void:
	state = State.BURROW
	phase_time = 0.0
	chain = 0
	after_spit = false

func start_spit() -> void:
	state = State.SPIT
	phase_time = 0.0

func desperate() -> bool:
	return is_boss and health < max_health * DESPERATE

# How high you are above the ground (up on a rock, a stump or a tree).
func ant_height() -> float:
	if not ground_at.is_valid():
		return 0.0
	return ant.global_position.y - float(ground_at.call(ant.global_position.x, ant.global_position.z))

# Lobs globs of poison: the first at where you stand now, the rest around it.
func spit_poison(count: int = SPIT_COUNT) -> void:
	for i in count:
		var shot := PoisonShot.new()
		shot.ant = ant
		shot.from = global_position + up * (1.6 * size) + forward * (1.0 * size)
		var spot := ant.global_position
		if i > 0:
			var a := randf() * TAU
			spot += Vector3(cos(a), 0, sin(a)) * randf_range(2.5, 5.0)
		shot.to = spot
		get_parent().add_child(shot)

# Bursts out of the ground: hits and throws anything in the ring, then lies stunned.
func erupt() -> void:
	set_ring(global_position, 1.0, false)
	trail.clear()   # it comes up with its body stretched out behind it
	var off := ant.global_position - erupt_point
	if Vector2(off.x, off.z).length() < ERUPT_RADIUS * moves_k() and off.y < 2.0:
		ant.take_damage(ERUPT_DAMAGE * damage_mult, global_position)
		if ant.invuln <= 0.0:
			ant.knock_up(9.0)
			ant.apply_poison(POISON_SECONDS, POISON_DPS)
	phase_time = 0.0
	if desperate() and chain < 1:
		chain += 1   # nearly dead: it dives again at once, with a shorter warning
		state = State.BURROW
		return
	state = State.STUN
	solid = true
	ghost = false

# Sample all joints from the same travelled path. No section chases the
# previous frame's neighbour. The first joint is tucked inside the neck.
const NECK := Vector3(0, 0.55, 0.25 - SEG_SPACING * 0.5)
const MAX_BEND := 0.55
var sway := 0.0
var spine := PackedVector3Array()
var ground_up := PackedVector3Array()
var bend := PackedVector2Array()

func sample_spine() -> void:
	spine.resize(SEGMENTS + 2)
	ground_up.resize(SEGMENTS + 1)
	spine[0] = NECK
	ground_up[0] = Vector3.UP
	var frame := global_transform.basis.orthonormalized()
	var inv := frame.inverse()
	var from := global_position
	var along := 0.0
	var k := 0
	var tangent := frame.z
	# One extra sample beyond the tail gives the last joint a centred tangent.
	for i in range(1, SEGMENTS + 2):
		var want := (NECK.z + SEG_SPACING * i) * size
		while k < trail.size():
			var edge: Vector3 = trail[k] - from
			var length := edge.length()
			if length > 0.0001:
				tangent = edge / length
				if along + length >= want:
					break
				along += length
			from = trail[k]
			k += 1
		# Extend a short trail at spawn or after burrowing instead of
		# stacking the remaining sections on its last point.
		var point := inv * (from - global_position + tangent * (want - along)) / size
		var lateral := Vector3.UP.cross(inv * tangent).normalized()
		point += lateral * (sway * sin(walk_phase - i * 0.77) * minf(1.0, i * 0.42))
		spine[i] = point + Vector3.UP * 0.55

func pose_spine(delta: float) -> void:
	sample_spine()
	var smoothing := 1.0 - exp(-22.0 * delta)
	var first_pose := bend.is_empty()
	bend.resize(SEGMENTS)
	var frame := global_transform.basis.orthonormalized()
	var inv := frame.inverse()
	var previous := spine[0]
	for i in range(1, SEGMENTS + 1):
		var raw := spine[i]
		# Round the corners before projecting onto the ground.
		var target := (previous + 2.0 * raw + spine[i + 1]) * 0.25
		previous = raw
		var normal := Vector3.UP
		if not ghost and dive < 0.3 and curl < 0.99:
			var p := global_position + frame * (target * size)
			var hit := cast(p + up * 1.6 * size, p - up * 2.4 * size)
			if not hit.is_empty() and hit["normal"].y > 0.05:
				normal = inv * hit["normal"]
				target.y = (inv * (hit["position"] - global_position)).y / size + 0.55
		var old := ground_up[i]
		ground_up[i] = old.lerp(normal, 1.0 - exp(-14.0 * delta)).normalized() if not old.is_zero_approx() else normal
		spine[i] = target

	# Fit rigid plates along one continuous spine. Each plate spans two
	# shared joints, preserving length even when an abrupt turn cuts a corner.
	var joint := NECK
	var trail_joint := NECK
	var yaw := 0.0
	var pitch := 0.0
	var trail_yaw := 0.0
	var trail_pitch := 0.0
	# The head pitches with the attack. Counter that tilt along the spine
	# so the rear feet stay grounded while the head and neck rise.
	var level := Basis(Vector3.RIGHT, -body_root.rotation.x)
	for i in SEGMENTS:
		var node: Node3D = segs[i]["node"]
		var to_target := spine[i + 1] - trail_joint
		var heading := atan2(to_target.x, to_target.z)
		var turn := clampf(angle_difference(trail_yaw, heading), -MAX_BEND, MAX_BEND)
		var slope := atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
		var rise := move_toward(trail_pitch, clampf(slope, -0.75, 0.75), 0.36) - trail_pitch
		trail_yaw += turn
		trail_pitch += rise
		trail_joint += spine_axis(trail_yaw, trail_pitch) * SEG_SPACING
		# Filter all bends together, before posing any feet. The uncoiled
		# path stays independent of the sweep so it cannot pull the tail back.
		var angles := Vector2(turn, rise)
		bend[i] = angles if first_pose else bend[i].lerp(angles, smoothing)
		# Wind the Elder into an arc of the sweep's radius without
		# shortening the links or snapping to a separate layout.
		yaw += lerpf(bend[i].x, 0.48 if i > 0 else 0.1, curl)
		pitch += bend[i].y * (1.0 - curl)
		var axis := level * spine_axis(yaw, pitch)
		var normal := level * (ground_up[i] + ground_up[i + 1]).normalized().lerp(Vector3.UP, curl)
		var right := normal.cross(axis).normalized()
		if right.is_zero_approx():
			right = Vector3(cos(yaw), 0.0, -sin(yaw))
		var end := joint + axis * SEG_SPACING
		node.transform = Transform3D(Basis(right, axis.cross(right), axis), (joint + end) * 0.5)
		joint = end

static func spine_axis(yaw: float, pitch: float) -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))

func animate(delta: float) -> void:
	var travelled := global_position.distance_to(last_pos) / size if moving else 0.0
	var speed := minf(travelled / maxf(delta, 0.0001), 14.0)
	last_pos = global_position
	walk_phase = fposmod(walk_phase + speed * delta * 1.5, TAU)
	sway = lerpf(sway, 0.13 * smoothstep(0.0, 3.0, speed), 1.0 - exp(-9.0 * delta))
	var bite_ready := 0.35 + 0.65 * (1.0 - bite_windup / BITE_WINDUP_TIME) if state == State.BITE_WINDUP else 0.0
	var curl_to := 1.0 if (state == State.COIL or state == State.SWEEP) else 0.0
	curl = lerpf(curl, curl_to, minf(1.0, 7.0 * delta))
	var burrowed := state == State.BURROW or state == State.TUNNEL or state == State.RUMBLE
	if burrowed and state != State.BURROW:
		dive = 1.0
	body_root.position.y = -3.5 * size * dive
	body_root.visible = dive < 0.95
	# The front rears back a little when biting.
	var rear := 0.0
	if state == State.BITE_WINDUP:
		rear = 0.35
	elif state == State.ATTACK:
		rear = maxf(0.0, 1.0 - absf(bite_cd / BITE_INTERVAL * 2.0 - 1.0)) * 0.25
	elif not is_boss and state == State.CHASE and bite_cd <= 0.0 and is_instance_valid(ant) and not ant_hidden():
		var distance := global_position.distance_to(ant.global_position)
		rear = 0.32 * (1.0 - smoothstep(BITE_RANGE * size, BITE_RANGE * size + 3.0, distance))
	if state == State.COIL:
		rear = -0.35   # rears back as it coils
	body_root.rotation.x = lerpf(body_root.rotation.x, -rear, minf(1.0, 10.0 * delta))
	body_root.rotation.y = spin
	if body_root.visible:
		pose_spine(delta)
	# Solve foot contacts in the current pose, including turns and slopes.
	kit.animate(delta, speed, bite_ready)
