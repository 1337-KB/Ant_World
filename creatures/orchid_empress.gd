extends Crawler

# The Orchid Empress, the savanna's boss: a giant orchid mantis (models/orchid_mantis/), four times the size of the
# savanna's own. She stalks you slowly, swaying like a flower in a breeze, her head turning to follow you, and fights
# with her forelegs as scythes:
#   scythe strikes  She stretches one foreleg high with its blade flung open and chops it down on you. A red ring shows
#                   where it will land and follows you until just before the blow. Then the other arm: one strike at a
#                   time, two in a row, three when she is angry, four when desperate. Get out of the ring, or dash
#                   through the blow. After the last she stands with her arms down, open to attack.
#   scything sweep  Both forelegs stretch out wide and low and sweep across in front of her; the ring is their reach.
#                   Jump over them or get out of the ring. She sweeps when you crowd her or get round behind her.
#   leaping pounce  From range she crouches, the ring marking where she will land, and leaps onto it. Up on a rock in
#                   the ring, the landing shakes you off. She is slow to get up afterwards.
# Halfway through the fight she molts: she grips the ground, her skin splits down the back, and the winged adult climbs
# out and spreads her wings to dry, leaving the empty skin behind. In the old skin she cannot be hurt, and she always
# molts before she can be killed. From then on her strikes come quicker, and she adds:
#   wing flash      She rears up and throws her wings open; the gust blows you back. Then she takes off:
#   gliding dive    She glides up over the field and swoops down onto the ring, steering after you until just
#                   before. It reaches you anywhere, even up a tree. She lands hard and is open to attack.
# Her temper is the other bosses': once the fight starts she never loses interest while you are within ENGAGE_RANGE;
# when she has gone a while without hurting you she barely pauses between moves; below DESPERATE of her health she is
# quicker still.

signal molting(empress: Node3D)

const MantisModel := preload("res://creatures/models/orchid_mantis/orchid_mantis_model.gd")

enum State { WANDER, STALK, RAISE, SLASH, OPEN, SWEEP_WIND, SWEEP, CROUCH, LEAP, LANDED, MOLT, FLASH, TAKEOFF, GLIDE, DIVE }

const BOSS_SIZE := 4.0          # times the savanna mantis. Distances below are for this size and grow with her.
const SIGHT := 32.0
const ENGAGE_RANGE := 70.0
const FRUSTRATED_AFTER := 5.0
const DESPERATE := 0.3
const STALK_SPEED := 3.4
const HURRY_SPEED := 6.5        # far behind, she hurries
const MOVE_GAP := Vector2(1.4, 2.4)
const OPEN_DAMAGE := 1.5        # how much harder she is hurt while open after a move
const REACH_UP := 5.5           # how high her forelegs reach: above this you are out of reach, until she can fly
const DODGE_CUE := 0.25
# Scythe strikes.
const STRIKE_RANGE := 10.0      # she starts her strikes when you are this close
const STRIKE_REACH := 8.0       # and the ring is never further than this from her
const ARM_REACH := 3.8          # how far in front a blow lands without her lunging in
const STRIKE_WINDUP := 0.95
const STRIKE_WINDUP_NEXT := 0.7
const STRIKE_LOCK := 0.45       # the ring stops following you this long before the blow
const STRIKE_SLASH := 0.14
const STRIKE_RADIUS := 2.3
const STRIKE_DAMAGE := 14.0
const OPEN_TIME := 1.5
# Scything sweep.
const SWEEP_RADIUS := 7.5
const SWEEP_WINDUP := 1.1
const SWEEP_TIME := 0.45
const SWEEP_DAMAGE := 18.0
const SWEEP_CLEAR := 0.8        # jump this high and the blades pass under you
const SWEEP_OPEN := 1.0
# Leaping pounce.
const POUNCE_MIN := 11.0
const POUNCE_MAX := 26.0
const CROUCH_TIME := 1.0
const LEAP_TIME := 0.75
const LEAP_HEIGHT := 6.0
const POUNCE_RADIUS := 3.6
const POUNCE_DAMAGE := 22.0
const SHAKE_HEIGHT := 6.0       # up on something in the ring lower than this, the landing throws you off
const LAND_TIME := 1.6
# The molt.
const MOLT_AT := 0.5            # of her health
const MOLT_FLOOR := 0.45        # she cannot be hurt below this until she has molted
const MOLT_TIME := 7.5
const MOLT_SPLIT := 1.2         # her skin splits...
const MOLT_OUT := 3.4           # ...she is out of it...
const MOLT_DRY := 5.8           # ...and her wings are full size, and fold
const EMERGE := 2.4             # how far forward she climbs out of the old skin
const HUSK_LIFE := 240.0        # seconds the empty skin stays
# The adult: wing flash and gliding dive.
const FLASH_TIME := 0.95
const FLASH_SNAP := 0.4         # the wings snap open and the gust goes out
const FLASH_RADIUS := 11.0
const FLASH_PUSH := 9.0
const TAKEOFF_TIME := 0.6
const GLIDE_HEIGHT := 9.0
const GLIDE_TIME := 1.5
const DIVE_RUN := 9.0           # she starts her dive this far short of the ring...
const DIVE_HEIGHT := 6.0        # ...and this high above it
const DIVE_TIME := 0.7          # the ring stops following you as she dives
const DIVE_RADIUS := 3.8
const DIVE_DAMAGE := 24.0
const DIVE_LAND_TIME := 1.8

var model: MantisModel
var state := State.WANDER
var phase_time := 0.0
var engaged := false
var frustration := 0.0
var last_ant_health := -1.0
var move_cd := 1.0
var strikes_left := 0
var arm := 0                    # the foreleg striking next: 0 right, 1 left
var windup := 0.0               # how long the current move's warning lasts
var aim := Vector3.ZERO         # where the current move lands (the ring)
var lunge_from := Vector3.ZERO
var lunge := Vector3.ZERO       # how far she lunges in on this blow
var sweep_hit := false
var open_time := 0.0
var leap_from := Vector3.ZERO
var molted := false
var molt_due := false
var show_wings := false         # just molted: her first move is the wing flash
var molt_from := Vector3.ZERO
var emerge := 0.0
var husk: Node3D
var gusted := false
var fly_from := Vector3.ZERO
var turning := false
var clock := 0.0
# The pose, eased toward what each move asks for.
var a_rear := 0.0
var a_display := 0.0
var a_crouch := 0.0
var a_sway := 0.0
var a_look := Vector2.ZERO
var a_raise := [0.0, 0.0]
var a_slash := [0.0, 0.0]
var a_reach := [0.0, 0.0]
var a_yaw := [0.0, 0.0]
var a_spread := 0.0
var a_lift := 0.0
var a_fan := 0.0

func _ready() -> void:
	max_health = 60.0
	body_radius = 0.8
	reach_radius = 0.9
	hit_radius = 1.0
	hit_offset = Vector3(0, 0.7, 0)
	wander_speed = 1.6
	wander_radius = 10.0
	can_climb = false   # far too big for trunks
	super()

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	model = MantisModel.new()
	model.build(body_root, BOSS_SIZE)

func loot_kind() -> String:
	return "sugar"

# How much bigger (or smaller) than BOSS_SIZE she is: every reach and ring is set for that size and grows with her.
func grown() -> float:
	return size / BOSS_SIZE

func desperate() -> bool:
	return health < max_health * DESPERATE

func frustrated() -> bool:
	return frustration > FRUSTRATED_AFTER

func airborne() -> bool:
	return state == State.LEAP or state == State.TAKEOFF or state == State.GLIDE or state == State.DIVE

# Each warning is shorter once she has wings, when she is desperate, and when she is losing patience.
func speed_k() -> float:
	var s := 1.0
	if molted:
		s *= 0.85
	if desperate():
		s *= 0.85
	if frustrated():
		s *= 0.9
	return s

# How high you are above the ground (up on a rock, a stump or a tree); below zero, you are down a tunnel.
func ant_height() -> float:
	if not ground_at.is_valid():
		return 0.0
	return ant.global_position.y - float(ground_at.call(ant.global_position.x, ant.global_position.z))

# The ground's surface under a point: everything she lands on is up here, never down in your tunnels.
func surface_y(p: Vector3) -> float:
	return float(ground_at.call(p.x, p.z)) if ground_at.is_valid() else p.y

# In her old skin she cannot be hurt; open after a move she is hurt more; and until she has molted she cannot be
# brought below MOLT_FLOOR, so the fight always reaches its second half.
func take_damage(amount: float) -> void:
	if state == State.MOLT:
		return
	if state == State.OPEN or state == State.LANDED:
		amount *= OPEN_DAMAGE
	if is_boss and not molted:
		amount = minf(amount, maxf(0.0, health - max_health * MOLT_FLOOR))
	super(amount)
	if is_boss and not molted and health < max_health * MOLT_AT:
		molt_due = true

func on_hurt() -> void:
	engaged = true
	if state == State.WANDER:
		state = State.STALK
		phase_time = 0.0
	if ant != null and global_position.distance_to(ant.global_position) > 14.0:
		move_cd = minf(move_cd, 0.6)   # hit from far off: she answers at once

func die() -> void:
	set_ring(global_position, 1.0, false)
	ghost = false   # shot down in the air, she falls
	solid = true
	super()

# For the crosshair countdown (vital_arcs.gd): [seconds left, the whole warning, the dodge cue, the attacker's name]
# while a blow or a sweep is coming at you, or empty.
func dodge_countdown() -> Array:
	if dead or ant == null:
		return []
	var left := 0.0
	var whole := 0.0
	var radius := 0.0
	match state:
		State.RAISE:
			left = windup - phase_time + STRIKE_SLASH
			whole = windup + STRIKE_SLASH
			radius = STRIKE_RADIUS
		State.SLASH:
			left = STRIKE_SLASH - phase_time
			whole = windup + STRIKE_SLASH
			radius = STRIKE_RADIUS
		State.SWEEP_WIND:
			left = windup - phase_time + SWEEP_TIME * 0.5
			whole = windup + SWEEP_TIME * 0.5
			radius = SWEEP_RADIUS * 0.8
		State.SWEEP:
			left = SWEEP_TIME * 0.5 - phase_time
			whole = windup + SWEEP_TIME * 0.5
			radius = SWEEP_RADIUS * 0.8
		_:
			return []
	if left < 0.0:
		return []
	var off := ant.global_position - aim
	if Vector2(off.x, off.z).length() > radius * grown() * 1.5:
		return []   # well clear of it
	return [left, whole, DODGE_CUE, "MANTIS"]

# ---------- Thinking ----------

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	phase_time += delta
	turning = false
	temper()
	if engaged and state != State.WANDER and state != State.MOLT:
		frustration += delta
	var flat := to_ant - up * to_ant.dot(up)
	if molt_due and not airborne() and state != State.SLASH and state != State.SWEEP:
		begin_molt()
	match state:
		State.WANDER:
			if (engaged and dist < ENGAGE_RANGE and not ant_hidden()) or (dist < SIGHT and can_see_ant()):
				engaged = true
				state = State.STALK
				phase_time = 0.0
				move_cd = 1.0
			else:
				wander(delta)
		State.STALK:
			stalk(delta, flat, dist)
		State.RAISE:
			# The ring follows you until just before the blow, then stays where it is.
			if phase_time < windup - STRIKE_LOCK:
				aim = aim.lerp(strike_point(), minf(1.0, 10.0 * delta))
			turn_to(aim - global_position, delta, 5.0)
			set_ring(aim, STRIKE_RADIUS * grown(), true)
			if phase_time >= windup:
				start_slash()
		State.SLASH:
			var u := clampf(phase_time / STRIKE_SLASH, 0.0, 1.0)
			if lunge != Vector3.ZERO:
				var p := lunge_from + lunge * u
				global_position = Vector3(p.x, global_position.y, p.z)
			if phase_time >= STRIKE_SLASH:
				land_strike()
		State.OPEN, State.LANDED:
			if phase_time >= open_time:
				state = State.STALK
				phase_time = 0.0
		State.SWEEP_WIND:
			turn_to(flat, delta, 2.5)
			aim = sweep_centre()
			set_ring(aim, SWEEP_RADIUS * 0.8 * grown(), true)
			if phase_time >= windup:
				state = State.SWEEP
				phase_time = 0.0
				sweep_hit = false
		State.SWEEP:
			set_ring(aim, SWEEP_RADIUS * 0.8 * grown(), true)
			if not sweep_hit and phase_time >= SWEEP_TIME * 0.5:
				sweep_hit = true
				sweep_strike()
			if phase_time >= SWEEP_TIME:
				set_ring(aim, SWEEP_RADIUS * 0.8 * grown(), false)
				be_open(SWEEP_OPEN)
		State.CROUCH:
			turn_to(aim - global_position, delta, 4.0)
			set_ring(aim, POUNCE_RADIUS * grown(), true)
			if phase_time >= windup:
				state = State.LEAP
				phase_time = 0.0
				leap_from = global_position
				take_off()
		State.LEAP:
			var u := clampf(phase_time / LEAP_TIME, 0.0, 1.0)
			var p := leap_from.lerp(aim, u)
			p.y += sin(u * PI) * LEAP_HEIGHT * grown()
			global_position = p
			fly_basis(aim - leap_from, 0.6 * cos(u * PI))
			set_ring(aim, POUNCE_RADIUS * grown(), true)
			if u >= 1.0:
				land_pounce()
		State.MOLT:
			molt_step()
		State.FLASH:
			turn_to(flat, delta, 3.0)
			if not gusted and phase_time >= FLASH_SNAP:
				gusted = true
				wing_gust()
			if phase_time >= FLASH_TIME:
				state = State.TAKEOFF
				phase_time = 0.0
				fly_from = global_position
				aim = dive_target()
				take_off()
		State.TAKEOFF:
			var u := clampf(phase_time / TAKEOFF_TIME, 0.0, 1.0)
			global_position = fly_from + Vector3.UP * GLIDE_HEIGHT * grown() * (1.0 - (1.0 - u) * (1.0 - u))
			track_dive(delta)
			fly_basis(aim - global_position, 0.35 * (1.0 - u))
			if u >= 1.0:
				state = State.GLIDE
				phase_time = 0.0
				fly_from = global_position
		State.GLIDE:
			track_dive(delta)
			var u := clampf(phase_time / GLIDE_TIME, 0.0, 1.0)
			var to := dive_start()
			var p := fly_from.lerp(to, smoothstep(0.0, 1.0, u))
			p.y += sin(u * PI) * 1.5 * grown()
			global_position = p
			fly_basis(to - fly_from, -0.1)
			if u >= 1.0:
				state = State.DIVE
				phase_time = 0.0
				fly_from = global_position
		State.DIVE:
			# The ring stays put now: she has picked her spot. She comes down on the ground under it, slashing up.
			var u := clampf(phase_time / DIVE_TIME, 0.0, 1.0)
			var floor_at := Vector3(aim.x, surface_y(aim), aim.z)
			global_position = fly_from.lerp(floor_at, u * u)
			fly_basis(floor_at - fly_from, -0.45)
			set_ring(aim, DIVE_RADIUS * grown(), true)
			if u >= 1.0:
				land_dive()

# Patience runs out while she fails to hurt you; any damage she does resets it.
func temper() -> void:
	if last_ant_health >= 0.0 and ant.health < last_ant_health - 0.01:
		frustration = 0.0
	last_ant_health = ant.health

# Closes in on you, slowly, and picks her next move.
func stalk(delta: float, flat: Vector3, dist: float) -> void:
	if dist > ENGAGE_RANGE or ant_hidden():
		engaged = false
		state = State.WANDER
		pick_target()
		return
	move_cd -= delta * (1.5 if frustrated() else 1.0) * (1.3 if desperate() else 1.0)
	var fd := flat.length()
	if fd > STRIKE_RANGE * 0.6 * grown():
		var speed := HURRY_SPEED if fd > 22.0 * grown() else STALK_SPEED
		walk_toward(ant.global_position, speed * (1.25 if desperate() else 1.0), delta)
	else:
		turn_to(flat, delta, 2.5)
	if move_cd <= 0.0:
		choose_move(flat, fd)

func choose_move(flat: Vector3, fd: float) -> void:
	var h := ant_height()
	if h < -1.0:
		move_cd = 0.5   # down a tunnel, out of her reach: she waits above
		return
	var high := h > REACH_UP * grown()
	var wet := water_depth_at(ant.global_position.x, ant.global_position.z) > 0.5   # no leaping or diving into a pond
	var behind := fd > 0.1 and forward.dot(flat / fd) < -0.2
	var angry := frustrated() or desperate()
	move_cd = randf_range(MOVE_GAP.x, MOVE_GAP.y) * (0.45 if angry else 1.0)
	if not wet and (show_wings or (molted and (high or (fd > STRIKE_RANGE * grown() * 0.8 and randf() < 0.7) or (angry and randf() < 0.3)))):
		show_wings = false   # fresh out of her skin, she shows her wings off first
		begin_flash()
	elif not high and fd < SWEEP_RADIUS * 0.7 * grown() and (behind or randf() < 0.35):
		begin_sweep()
	elif not high and fd < STRIKE_RANGE * grown():
		begin_strikes()
	elif not wet and fd < POUNCE_MAX * grown() and pounce_ok():
		begin_pounce()
	else:
		move_cd = 0.3   # nothing fits yet: she keeps closing in, and looks again soon

# Turns on the spot toward a direction, at most rate radians a second.
func turn_to(dir: Vector3, delta: float, rate: float) -> void:
	var flat := dir - up * dir.dot(up)
	if flat.length() < 0.01:
		return
	var angle := forward.signed_angle_to(flat.normalized(), up)
	if absf(angle) > 0.02:
		forward = forward.rotated(up, clampf(angle, -rate * delta, rate * delta)).normalized()
		turning = absf(angle) > 0.15

func hurt_ant(base: float) -> void:
	ant.take_damage(base * damage_mult, global_position)

# ---------- Scythe strikes ----------

func begin_strikes() -> void:
	strikes_left = 4 if desperate() else (3 if frustrated() or enraged or molted else 2)
	arm = 0 if (ant.global_position - global_position).dot(global_transform.basis.x) >= 0.0 else 1   # the arm on your side first
	start_raise(STRIKE_WINDUP)

func start_raise(time: float) -> void:
	state = State.RAISE
	phase_time = 0.0
	windup = time * speed_k()
	aim = strike_point()
	set_ring(aim, STRIKE_RADIUS * grown(), true)

# Where a blow aimed at you lands: on you, or as near as she can reach.
func strike_point() -> Vector3:
	var p := ant.global_position
	var off := Vector3(p.x - global_position.x, 0.0, p.z - global_position.z)
	var most := STRIKE_REACH * grown()
	if off.length() > most:
		p -= off.normalized() * (off.length() - most)
		p.y = surface_y(p)
	return p

func start_slash() -> void:
	state = State.SLASH
	phase_time = 0.0
	lunge_from = global_position
	lunge = Vector3.ZERO
	var off := Vector3(aim.x - global_position.x, 0.0, aim.z - global_position.z)
	var need := off.length() - ARM_REACH * grown()
	if need > 0.0 and not blocked(off.normalized(), need):
		lunge = off.normalized() * need   # the ring is beyond her arm: she lunges in

func land_strike() -> void:
	set_ring(aim, STRIKE_RADIUS * grown(), false)
	var off := ant.global_position - aim
	if Vector2(off.x, off.z).length() < STRIKE_RADIUS * grown() and absf(off.y) < 2.5 * grown() and ant_height() > -1.0:
		hurt_ant(STRIKE_DAMAGE)
	Effects.dust(get_parent(), aim + Vector3(0, 0.2, 0), 1.2 * grown())
	strikes_left -= 1
	arm = 1 - arm
	if strikes_left > 0:
		start_raise(STRIKE_WINDUP_NEXT)
	else:
		be_open(OPEN_TIME)

func be_open(time: float) -> void:
	state = State.OPEN
	phase_time = 0.0
	open_time = time * (0.6 if frustrated() or desperate() else 1.0)

# ---------- Scything sweep ----------

func begin_sweep() -> void:
	state = State.SWEEP_WIND
	phase_time = 0.0
	windup = SWEEP_WINDUP * speed_k()
	aim = sweep_centre()
	set_ring(aim, SWEEP_RADIUS * 0.8 * grown(), true)

# The blades sweep the ground in front of her: the ring sits forward of her middle.
func sweep_centre() -> Vector3:
	return global_position + forward * SWEEP_RADIUS * 0.45 * grown()

func sweep_strike() -> void:
	var off := ant.global_position - aim
	var jumped := not ant.attached and ant_height() > SWEEP_CLEAR
	var h := ant_height()
	if Vector2(off.x, off.z).length() < SWEEP_RADIUS * 0.8 * grown() and not jumped and h > -1.0 and h < REACH_UP * grown():
		var dodging := ant.invuln > 0.0
		hurt_ant(SWEEP_DAMAGE)
		if not dodging:
			var away := Vector3(off.x, 0.0, off.z).normalized() if Vector2(off.x, off.z).length() > 0.1 else forward
			ant.velocity += away * 6.0   # flung aside
			ant.knock_up(3.0)

# ---------- Leaping pounce ----------

# Not into water, and not at you up a tree, where even the landing would not shake you down.
func pounce_ok() -> bool:
	var p := ant.global_position
	return water_depth_at(p.x, p.z) <= 0.3 and ant_height() <= SHAKE_HEIGHT * grown()

func begin_pounce() -> void:
	state = State.CROUCH
	phase_time = 0.0
	windup = CROUCH_TIME * speed_k()
	aim = ant.global_position   # she aims once, so you can step away
	var off := Vector3(aim.x - global_position.x, 0.0, aim.z - global_position.z)
	if off.length() > POUNCE_MAX * grown():
		aim -= off.normalized() * (off.length() - POUNCE_MAX * grown())
	aim.y = surface_y(aim)
	set_ring(aim, POUNCE_RADIUS * grown(), true)

func land_pounce() -> void:
	touch_down()
	set_ring(aim, POUNCE_RADIUS * grown(), false)
	Effects.dust(get_parent(), global_position + Vector3(0, 0.3, 0), 2.0 * grown())
	var off := ant.global_position - aim
	if Vector2(off.x, off.z).length() < POUNCE_RADIUS * grown():
		var dodging := ant.invuln > 0.0
		var h := ant_height()
		if h > -1.0 and h < 2.0:
			hurt_ant(POUNCE_DAMAGE)
			if not dodging:
				ant.knock_up(6.0)
		elif h >= 2.0 and h < SHAKE_HEIGHT * grown() and ant.attached:
			hurt_ant(POUNCE_DAMAGE * 0.5)   # shaken off whatever you stood on
			if not dodging:
				ant.knock_up(6.0)
	be_landed(LAND_TIME)

func be_landed(time: float) -> void:
	state = State.LANDED
	phase_time = 0.0
	open_time = time * (0.6 if frustrated() or desperate() else 1.0)

# Off the ground: she no longer follows it or bumps into things until she lands.
func take_off() -> void:
	ghost = true
	solid = false
	cur_speed = 0.0

func touch_down() -> void:
	ghost = false
	solid = true
	up = Vector3.UP

# Faces along dir in the air, nose up by pitch (radians).
func fly_basis(dir: Vector3, pitch: float) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() > 0.01:
		forward = flat.normalized()
	var b := Basis.looking_at(forward, Vector3.UP)
	global_transform.basis = Basis(b.x, pitch) * b

# ---------- The molt ----------

func begin_molt() -> void:
	molt_due = false
	state = State.MOLT
	phase_time = 0.0
	set_ring(global_position, 1.0, false)
	molt_from = global_position
	emerge = 0.0 if blocked(forward, EMERGE * grown()) else EMERGE * grown()   # against a rock she climbs out where she is
	molting.emit(self)

func molt_step() -> void:
	if husk == null and phase_time >= MOLT_SPLIT:
		split_skin()
	if phase_time > MOLT_SPLIT and phase_time < MOLT_OUT + 0.2:
		# She climbs forward out of the old skin, which stays where it is.
		var p := molt_from + forward * emerge * smoothstep(MOLT_SPLIT, MOLT_OUT, phase_time)
		global_position = Vector3(p.x, global_position.y, p.z)
	if phase_time >= MOLT_TIME:
		molted = true
		show_wings = true
		state = State.STALK
		phase_time = 0.0
		move_cd = 0.6

# The skin splits: an empty copy of the nymph stays where she stands, and the winged adult is inside it.
func split_skin() -> void:
	husk = model.shed_skin()
	get_parent().add_child(husk)
	husk.global_transform = model.body.global_transform
	if is_inside_tree():
		get_tree().create_timer(HUSK_LIFE).timeout.connect(husk.queue_free)
	model.grow_wings()
	model.abdomen_rest = 0.0   # the abdomen lies down slowly as she comes out (animate)

# ---------- Wing flash and gliding dive ----------

func begin_flash() -> void:
	state = State.FLASH
	phase_time = 0.0
	gusted = false

# The wings snap open: a gust blows you back.
func wing_gust() -> void:
	Effects.shockwave(get_parent(), global_position, FLASH_RADIUS * 0.6 * grown(), Color(0.96, 0.88, 0.9))
	var off := ant.global_position - global_position
	var flat := Vector3(off.x, 0.0, off.z)
	if flat.length() < FLASH_RADIUS * grown() and ant.invuln <= 0.0 and not ant_hidden():
		var away := flat.normalized() if flat.length() > 0.1 else forward
		ant.velocity += away * FLASH_PUSH
		ant.knock_up(4.0)

# Where a dive at you lands: where you are, up on something or on the ground. Jumping, the ring stays on the ground
# under you; down a tunnel, it is on the ground above you.
func dive_target() -> Vector3:
	var p := ant.global_position
	var g := surface_y(p)
	if p.y < g or (not ant.attached and p.y - g < 3.0):
		p.y = g
	return p

# Until she dives, the ring follows you.
func track_dive(delta: float) -> void:
	if not ant_hidden():
		aim = aim.lerp(dive_target(), minf(1.0, 6.0 * delta))
	set_ring(aim, DIVE_RADIUS * grown(), true)

# Where she starts her dive: short of the ring on her side of it, and above it.
func dive_start() -> Vector3:
	var back := Vector3(fly_from.x - aim.x, 0.0, fly_from.z - aim.z)
	if back.length() < 0.1:
		back = -forward
	return aim + back.normalized() * DIVE_RUN * grown() + Vector3.UP * DIVE_HEIGHT * grown()

func land_dive() -> void:
	touch_down()
	set_ring(aim, DIVE_RADIUS * grown(), false)
	Effects.dust(get_parent(), global_position + Vector3(0, 0.3, 0), 2.2 * grown())
	var off := ant.global_position - aim
	if Vector2(off.x, off.z).length() < DIVE_RADIUS * grown() and absf(off.y) < 2.5 * grown() and ant_height() > -1.0:
		var dodging := ant.invuln > 0.0
		hurt_ant(DIVE_DAMAGE)
		if not dodging:
			ant.knock_up(7.0)
	be_landed(DIVE_LAND_TIME)

# ---------- Animation ----------

func animate(delta: float) -> void:
	if model == null:
		return
	model.on_ground = not airborne()
	clock += delta
	var rear := 0.0
	var display := 0.0
	var crouch := 0.0
	var sway := 0.0
	var raise := [0.0, 0.0]
	var slash := [0.0, 0.0]
	var reach := [0.0, 0.0]
	var yaw := [0.0, 0.0]
	var spread := 0.0
	var lift := 0.0
	var fan := 0.0
	var flap := 0.0
	var grow := 1.0
	var shudder := 0.0
	var snap := 8.0          # how quickly the pose follows
	match state:
		State.WANDER, State.STALK:
			sway = 1.0
		State.RAISE:
			raise[arm] = smoothstep(0.0, windup * 0.6, phase_time)
			rear = 0.35
		State.SLASH:
			raise[arm] = 1.0
			slash[arm] = clampf(phase_time / STRIKE_SLASH, 0.0, 1.0)
			rear = -0.7 * float(slash[arm])
			snap = 60.0
		State.OPEN:
			reach = [0.45, 0.45]
			rear = -0.35
			crouch = 0.05
		State.SWEEP_WIND:
			var u := smoothstep(0.0, windup * 0.55, phase_time)
			reach = [u, u]
			yaw = [1.3 * u, 1.3 * u]
			rear = -0.35 * u
			crouch = 0.07 * u
		State.SWEEP:
			var u := smoothstep(0.0, SWEEP_TIME, phase_time)
			reach = [1.0, 1.0]
			yaw = [lerpf(1.3, -0.35, u), lerpf(1.3, -0.35, u)]
			rear = -0.35
			crouch = 0.07
			snap = 40.0
		State.CROUCH:
			var u := smoothstep(0.0, windup * 0.6, phase_time)
			crouch = 0.14 * u + sin(clock * 50.0) * 0.006 * u   # coiled, trembling
			raise = [0.4 * u, 0.4 * u]
			rear = 0.25 * u
		State.LEAP:
			crouch = -0.1        # the legs hang beneath her
			raise = [1.0, 1.0]
			rear = 0.3
			snap = 14.0
		State.LANDED:
			crouch = 0.13 if phase_time < open_time * 0.5 else 0.0
			reach = [0.5, 0.5]
			rear = -0.45
		State.MOLT:
			crouch = 0.1
			shudder = 1.0 - smoothstep(MOLT_OUT, MOLT_OUT + 0.6, phase_time)
			rear = 0.35 * smoothstep(MOLT_SPLIT, MOLT_OUT, phase_time)
			if model.adult:
				# Out of the skin her wings are small and crumpled; she holds them up to dry as they spread to full
				# size, then folds them.
				var dry := smoothstep(MOLT_OUT, MOLT_DRY, phase_time)
				var fold := smoothstep(MOLT_DRY, MOLT_TIME - 0.3, phase_time)
				grow = lerpf(0.25, 1.0, dry)
				lift = smoothstep(MOLT_SPLIT + 1.2, MOLT_OUT, phase_time) * (1.0 - fold)
				fan = dry * (1.0 - fold)
				model.abdomen_rest = MantisModel.ADULT_CURL * smoothstep(MOLT_SPLIT, MOLT_OUT, phase_time)
			snap = 20.0
		State.FLASH:
			rear = 0.9
			display = 1.0
			lift = 1.0 if phase_time >= FLASH_SNAP else 0.25 * smoothstep(0.0, FLASH_SNAP, phase_time)
			fan = lift
			snap = 18.0
		State.TAKEOFF:
			spread = 1.0
			fan = 1.0
			flap = sin(clock * 16.0)
			crouch = -0.1
			raise = [0.6, 0.6]
			rear = 0.3
		State.GLIDE:
			spread = 1.0
			fan = 1.0
			flap = sin(clock * 6.0) * 0.25
			crouch = -0.12
			raise = [0.5, 0.5]
			display = 0.3
		State.DIVE:
			var u := clampf(phase_time / DIVE_TIME, 0.0, 1.0)
			spread = lerpf(1.0, 0.45, u)
			lift = 0.25 * u
			fan = 1.0 - 0.5 * u
			crouch = -0.12
			raise = [1.0, 1.0]
			slash = [smoothstep(0.75, 1.0, u), smoothstep(0.75, 1.0, u)]
			rear = 0.2
			snap = 30.0
	var t := minf(1.0, snap * delta)
	a_rear = lerpf(a_rear, rear, t)
	a_display = lerpf(a_display, display, t)
	a_crouch = lerpf(a_crouch, crouch, t)
	a_sway = lerpf(a_sway, sway, minf(1.0, 3.0 * delta))
	for i in 2:
		a_raise[i] = lerpf(a_raise[i], raise[i], t)
		a_slash[i] = lerpf(a_slash[i], slash[i], t)
		a_reach[i] = lerpf(a_reach[i], reach[i], t)
		a_yaw[i] = lerpf(a_yaw[i], yaw[i], t)
	a_spread = lerpf(a_spread, spread, t)
	a_lift = lerpf(a_lift, lift, t)
	a_fan = lerpf(a_fan, fan, t)
	a_look = a_look.lerp(look_at_ant(), minf(1.0, 6.0 * delta))
	model.pose(a_rear, 0.0, a_display, a_look)
	# She sways like a flower in the breeze while she stalks, and shudders as she molts.
	model.pro.rotation.z = sin(clock * 1.6) * 0.07 * a_sway + sin(clock * 47.0) * 0.05 * shudder
	for i in 2:
		model.scythe(i, a_raise[i], a_slash[i], a_reach[i], a_yaw[i])
	model.set_crouch(a_crouch)
	model.walk(maxf(cur_speed, 2.0 if turning else 0.0), delta, moving or turning)
	if model.adult:
		model.wings_pose(a_spread, a_lift, a_fan, flap, grow)

# Her head follows you: [turn, nod] in radians.
func look_at_ant() -> Vector2:
	if ant == null or dead:
		return Vector2.ZERO
	var local := global_transform.basis.inverse() * (ant.global_position - (global_position + global_transform.basis.y * 3.4 * grown()))
	var flat := Vector2(local.x, local.z).length()
	return Vector2(clampf(-atan2(local.x, -local.z), -0.7, 0.7), clampf(atan2(local.y, maxf(flat, 0.01)), -0.6, 0.4))
