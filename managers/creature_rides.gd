class_name CreatureRides
extends Node
## Rides: climb onto a creature and let it carry you.
## - A beetle that has just charged rests, tired, for a couple of seconds. Press E beside it to climb on
##   its back. It wakes up and runs where you steer (mouse or A/D), charging when you hold W and bowling
##   over anything in its way.
## - A dragonfly hangs low for a moment after a dive, catching its breath, and lies dazed after it crashes.
##   Press E beside it to grab on. It takes off and flies where you steer: W faster, S slower,
##   Space to climb, Ctrl to dive.
## Neither likes it. Your grip runs out (a beetle after about 10 seconds, a dragonfly after 12), it
## starts bucking near the end, and then it throws you off. Press E to jump off sooner. Your speed
## carries on when you come off (momentum), so leaping from a fast dragonfly with a seed is a long glide.

const REACH := 3.2               # how close you must be to climb on (added to the creature's body size)
const BEETLE_GRIP := 10.0
const BEETLE_TROT := 3.5         # its speed when you are not holding W
const BEETLE_RUN := 11.0         # holding W: a charge, faster than you can sprint
const RAM_DAMAGE := 18.0
const RAM_GAP := 1.0             # seconds before the same creature can be rammed again
const FLY_GRIP := 12.0
const FLY_CRUISE := 15.0
const FLY_FAST := 24.0
const FLY_SLOW := 8.0
const FLY_CLIMB := 8.0
const FLY_CEILING := 45.0        # highest it will go above the ground
const BUCK_TIME := 3.0           # it starts bucking this long before it throws you
const THROW_UP := 6.0
const REMOUNT_WAIT := 10.0       # a creature you just rode will not let you back on for this long

var m: Main
var ant: Ant
var creature: Creature = null    # what you are riding
var grip := 0.0
var hint := ""
var rammed := {}                 # creature -> time it was last rammed
var clock := 0.0
var buck := 0.0
var last_ridden := {}            # creature -> time you got off it

func setup(main: Main) -> void:
	m = main
	ant = m.ant
	process_priority = -100   # place the ant before its camera follows it this frame

# E: get off if riding, otherwise climb onto a creature you can ride.
func try_use() -> bool:
	if creature != null:
		dismount(false)
		return true
	var c := nearest_rideable()
	if c == null:
		return false
	mount(c)
	return true

func is_beetle(c: Creature) -> bool:
	return c is Beetle

func rideable(c: Creature) -> bool:
	if c == null or not is_instance_valid(c) or c.is_boss or c.is_minion or c.health <= 0.0 or not c.active:
		return false
	if clock - float(last_ridden.get(c, -100.0)) < REMOUNT_WAIT:
		return false
	if c is Beetle:
		return not (c as Beetle).dead and (c as Beetle).state == Beetle.State.RECOVER
	if c is Dragonfly:
		var d := c as Dragonfly
		return d.state == Dragonfly.State.CRASHED or (d.state == Dragonfly.State.RECOVER and d.linger > 0.0)
	return false

func nearest_rideable() -> Creature:
	var best: Creature = null
	var best_d := INF
	var here := ant.global_position
	for node in Registry.of("creatures"):
		var c := node as Creature
		if not rideable(c):
			continue
		var reach := REACH + (1.5 * c.size if c is Beetle else 1.5 * Dragonfly.GROW)
		var d := c.global_position.distance_to(here)
		if d < reach and d < best_d:
			best_d = d
			best = c
	return best

func mount(c: Creature) -> void:
	if m.travel.gliding:
		m.travel.stop_glide()
	creature = c
	c.ridden = true
	c.ride_dir = -c.global_transform.basis.z
	c.ride_speed = 0.0
	grip = BEETLE_GRIP if c is Beetle else FLY_GRIP
	buck = 0.0
	ant.riding = c
	ant.flung = false
	ant.momentum = 0.0
	ant.velocity = Vector3.ZERO
	if c is Dragonfly:
		(c as Dragonfly).linger = 0.0
		(c as Dragonfly).state = Dragonfly.State.RECOVER   # awake again
		(c as Dragonfly).set_ring(Vector3.ZERO, 1.0, false)
		(c as Dragonfly).vel = Vector3.UP * 7.0 - c.global_transform.basis.z * 4.0   # it bursts up off the ground
	m.show_message("You climbed onto the %s! Steer with the mouse or A/D. [E] jump off." % ("beetle" if c is Beetle else "dragonfly"))

# Off you come: by choice (E), or thrown when your grip runs out.
func dismount(thrown: bool) -> void:
	var c := creature
	creature = null
	hint = ""
	if ant.riding == c:
		ant.riding = null
	var carry := Vector3.ZERO
	if c != null and is_instance_valid(c):
		last_ridden[c] = clock
		c.ridden = false
		c.ride_speed = 0.0
		c.ride_climb = 0.0
		if c is Beetle:
			var b := c as Beetle
			carry = b.forward * b.cur_speed
			b.state = Beetle.State.RECOVER   # worn out after the run, so it does not turn on you at once
			b.timer = Beetle.RECOVER_TIME + 1.5
		elif c is Dragonfly:
			var d := c as Dragonfly
			carry = d.vel
			d.state = Dragonfly.State.RECOVER
			d.timer = Dragonfly.RECOVER_TIME
			d.recover_goal = d.global_position + Vector3.UP * 14.0
			d.provoked = false   # it flies off to calm down
			d.cd = 8.0
	# Your speed carries on (momentum in ant.gd), with a hop up and away.
	ant.velocity = carry + Vector3.UP * (THROW_UP if thrown else 4.0)
	ant.detach_timer = 0.3
	ant.attached = false
	if thrown:
		m.show_message("Thrown off!")

func _process(delta: float) -> void:
	clock += delta
	if creature == null:
		hint = ""
		var c := nearest_rideable()
		if c != null and ant.riding == null:
			hint = "[E] climb onto the tired beetle" if c is Beetle else "[E] grab the dazed dragonfly"
		return
	if not is_instance_valid(creature) or creature.health <= 0.0 or ant.riding != creature or (creature is Beetle and (creature as Beetle).dead):
		dismount(true)   # it died, or you respawned
		return
	grip -= delta
	if grip <= 0.0:
		dismount(true)
		return
	var c := creature
	# Steer where the ant faces: the mouse and A/D turn the ant as usual, and the creature follows.
	var face := -ant.global_transform.basis.z
	face.y = 0.0
	if face.length() < 0.1:
		face = -c.global_transform.basis.z
	face = face.normalized()
	ant.global_transform.basis = Basis.looking_at(face, Vector3.UP)   # sit upright on its back
	c.ride_dir = face
	var w := Input.is_key_pressed(KEY_W) and not ant.controls_locked
	var s := Input.is_key_pressed(KEY_S) and not ant.controls_locked
	buck = maxf(0.0, BUCK_TIME - grip) / BUCK_TIME   # 0 calm, 1 about to throw you
	var shake := sin(clock * 21.0) * buck
	if c is Beetle:
		c.ride_speed = BEETLE_RUN if w else (0.0 if s else BEETLE_TROT)
		c.ride_dir = face.rotated(Vector3.UP, shake * 0.5)   # bucking: it swerves
		ram(c)
		var seat := c.global_position + c.global_transform.basis.y * (1.35 * c.size) + c.global_transform.basis.z * 0.2
		ant.global_position = seat + c.global_transform.basis.x * shake * 0.25
	else:
		var d := c as Dragonfly
		c.ride_speed = FLY_FAST if w else (FLY_SLOW if s else FLY_CRUISE)
		var up := 0.0
		if Input.is_key_pressed(KEY_SPACE) and not ant.controls_locked:
			up += FLY_CLIMB
		if Input.is_key_pressed(KEY_CTRL) and not ant.controls_locked:
			up -= FLY_CLIMB * 1.5
		var above := d.global_position.y - d.ground_y(d.global_position)
		if above > FLY_CEILING:
			up = minf(up, -2.0)
		c.ride_climb = up + shake * 6.0   # bucking: it lurches up and down
		var seat2 := d.global_position + d.global_transform.basis.y * (0.55 * Dragonfly.GROW) + d.global_transform.basis.z * (0.25 * Dragonfly.GROW)
		ant.global_position = seat2
		# A roll you can see while it tries to shake you off.
		d.basis = d.basis.rotated(d.basis.z.normalized(), shake * 0.35 * delta * 10.0).orthonormalized()
	var kind := "beetle" if c is Beetle else "dragonfly"
	var keys := "[W] charge  [S] stop" if c is Beetle else "[W] faster  [S] slower  [Space] climb  [Ctrl] dive"
	if buck > 0.0:
		hint = "The %s is bucking! Hold on... [E] jump off" % kind
	else:
		hint = "Riding a %s   %s   [E] jump off   Grip %ds" % [kind, keys, ceili(grip)]

# A running beetle bowls over whatever is in its way.
func ram(b: Creature) -> void:
	if (b as Beetle).cur_speed < 6.0:
		return
	var front := b.global_position - b.global_transform.basis.z * 1.2 * b.size
	for node in Registry.of("creatures"):
		var o := node as Creature
		if o == null or o == b or not is_instance_valid(o) or o.health <= 0.0:
			continue
		if o.global_position.distance_to(front) > 1.8 + 0.8 * o.size:
			continue
		if clock - float(rammed.get(o, -10.0)) < RAM_GAP:
			continue
		rammed[o] = clock
		o.take_damage(RAM_DAMAGE)
