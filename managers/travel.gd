class_name Travel
extends Node

# Things that make getting around the world fun (with pheromone highways in pheromone.gd and spring
# grass in springs.gd):
#
#   Seed gliding   Pull seeds off tall dandelion seed clocks (seed_clock.gd) by walking up to them; you carry
#                  up to MAX_SEEDS. In the air (off a spring blade, a jump or a ledge), press Space to open a
#                  seed's parachute: it catches the air and slows you right down, then you sink slowly and
#                  drift the way you face. Hold W to sail faster, S to nearly hang still; steer as you turn. Press Space
#                  again to let go. The seed is used up when you land.
#   Finds          Dew drops, sweet crumbs and aphids to milk for honeydew, along the way (find.gd).
#   Events         Out on the surface, now and then:
#                  - weather (weather.gd picks the kind for the biome): a rain shower, where drops as big as
#                    you hit like rocks, so get under cover (a bush, or underground); a thunderstorm, the
#                    same but heavier, with lightning; a sandstorm, snowfall or a thick mist.
#
# Runs after the ant has moved each physics frame (like Springs), so it can change the ant's flight.

const MAX_SEEDS := 3
const GRAB_REACH := 1.8        # how close to a seed clock's stalk you must walk
const GLIDE_SINK := 3.0        # fastest you fall while gliding
const GLIDE_SPEED := 8.0       # the speed you sail forward at while holding W
const GLIDE_DRIFT := 4.0       # ...and with no key held: the seed just drifts the way you face
const GLIDE_BRAKE := 1.5       # ...and holding S: almost hanging in the air
const GLIDE_DRAG := 2.6        # how hard the fully open seed brakes you (per second)
const GLIDE_OPEN := 0.9        # seconds for the seed to open fully and take hold: the braking eases in over this
const GLIDE_DRAG_START := 0.12 # share of the full braking at the moment it opens
const GLIDE_LIFT := 0.85       # how much of gravity the parachute cancels
const FIND_REACH := 1.2

const EVENT_MIN := 70.0        # seconds of being out on the surface between events, at least...
const EVENT_MAX := 150.0       # ...and at most
const RAIN_TIME := 18.0
const STORM_TIME := 45.0       # a thunderstorm lasts longer...
const STORM_DROPS := 2.0       # ...with this many times the drops...
const STORM_HIT := 1.35        # ...hitting this much harder
const RAIN_EVERY := 0.1        # a drop this often
const RAIN_RADIUS := 13.0
const DROP_FALL := 32.0
const DROP_DAMAGE := 6.0
const DROP_HIT_R := 1.3

var m: Main
var gliding := false
var glide_time := 0.0          # seconds since the seed opened
var chute: Node3D
var space_was := false
var hint := ""
var find_cool := 0.0
var meter: SeedMeter       # the seeds you carry, as white puffs in the bottom left corner
var grab_cool := 0.0

var event_timer := 0.0
var encounters: TravelEncounters
var rain_time := 0.0
var rain_timer := 0.0
var storm := false             # this shower is a thunderstorm
var drops: Array = []          # [node, impact point]

var rain_look: Node            # how the rain looks: clouds, streaks, clear drops, splashes (rain_look.gd)

func setup(main: Main) -> void:
	m = main
	process_physics_priority = 11
	event_timer = randf_range(EVENT_MIN, EVENT_MAX)
	encounters = TravelEncounters.new()
	encounters.setup(m)
	rain_look = preload("res://managers/weather/rain_look.gd").new()
	add_child(rain_look)
	rain_look.setup(m)
	chute = make_chute()
	chute.visible = false
	m.ant.add_child(chute)
	# The seed meter, just above the soil, water, energy, health and acid bars.
	var layer := CanvasLayer.new()
	add_child(layer)
	meter = SeedMeter.new()
	meter.slots = MAX_SEEDS
	meter.anchor_top = 1.0
	meter.anchor_bottom = 1.0
	meter.offset_left = 16.0
	meter.offset_right = 160.0
	meter.offset_top = -346.0
	meter.offset_bottom = -302.0
	layer.add_child(meter)

func _physics_process(delta: float) -> void:
	var ant := m.ant
	if ant == null:
		return
	hint = ""
	meter.count = ant.seeds
	var space := Settings.held(KEY_SPACE) and not ant.controls_locked
	var pressed := space and not space_was
	space_was = space
	grab_cool -= delta
	if grab_cool <= 0.0:
		grab_seeds()
	glide(delta, pressed)
	events(delta)
	encounters.update(delta)

# ---------- Seeds and gliding ----------

func grab_seeds() -> void:
	var ant := m.ant
	if ant.seeds >= MAX_SEEDS:
		return
	var p := ant.global_position
	for c in Registry.of("seed_clocks"):
		var sc := c as SeedClock
		if sc == null or sc.seeds <= 0:
			continue
		var base := sc.global_position
		var flat := Vector2(p.x - base.x, p.z - base.z).length()
		if flat < GRAB_REACH and p.y > base.y - 1.0 and p.y < base.y + SeedClock.HEIGHT + 1.0 and sc.take():
			ant.seeds += 1
			grab_cool = 0.8   # one seed at a time
			m.show_message("Took a dandelion seed (%d/%d). In the air, press Space to glide." % [ant.seeds, MAX_SEEDS])
			return

func glide(delta: float, pressed: bool) -> void:
	var ant := m.ant
	if ant.riding != null:
		return   # on a leaf raft, rafting.gd handles the seeds
	if gliding:
		if ant.attached or ant.swimming or (pressed and ant.detach_timer <= 0.0):
			stop_glide()
			return
		ant.flung = true   # keep the ant's own air steering out of the way
		glide_time += delta
		# The seed opens over GLIDE_OPEN seconds and takes hold gradually: the braking and the lift ease
		# in from almost nothing, so a fast launch off a spring blade bleeds off smoothly instead of
		# stopping dead. Once it is open it brakes steadily.
		var open := smoothstep(0.0, GLIDE_OPEN, glide_time)
		var v := ant.velocity
		v.y += Ant.GRAVITY * GLIDE_LIFT * open * delta
		var drag := GLIDE_DRAG * lerpf(GLIDE_DRAG_START, 1.0, open)
		var k := 1.0 - exp(-drag * delta)
		if v.y < -GLIDE_SINK:
			v.y = lerpf(v.y, -GLIDE_SINK, 1.0 - exp(-(0.6 + 3.4 * open) * delta))   # a fast fall is slowed, not stopped
		var lift := Campfire.updraft_at(ant.global_position)   # hot air rising over a campfire or a grass fire
		if lift > 0.0:
			v.y = minf(v.y + lift * delta, 9.0)
		elif v.y > 0.0:
			v.y = lerpf(v.y, 0.0, k)   # rising from a launch: carried on up a little, then levels off
		var flat := Vector3(v.x, 0.0, v.z)
		var fwd := Vector3(-ant.global_transform.basis.z.x, 0.0, -ant.global_transform.basis.z.z).normalized()
		# W sails forward, S nearly hangs in the air, no key just drifts. Only the key makes you fast.
		var want := GLIDE_DRIFT
		if not ant.controls_locked:
			if Settings.held(KEY_W) or Settings.held(KEY_UP):
				want = GLIDE_SPEED
			elif Settings.held(KEY_S) or Settings.held(KEY_DOWN):
				want = GLIDE_BRAKE
		flat = flat.lerp(fwd * want, k)
		ant.velocity = Vector3(flat.x, v.y, flat.z)
		# The parachute sways a little.
		chute.rotation = Vector3(sin(Time.get_ticks_msec() * 0.003) * 0.12, 0.0, cos(Time.get_ticks_msec() * 0.0024) * 0.12)
		hint = "Riding the hot air  ([Space] to let go)" if lift > 0.0 else "Gliding  ([Space] to let go)"
		return
	if not ant.attached and not ant.swimming and ant.seeds > 0:
		hint = "Dandelion seeds: %d   [Space] glide" % ant.seeds
		if pressed and ant.velocity.y < 6.0:
			gliding = true
			glide_time = 0.0
			ant.seeds -= 1
			chute.visible = true
			chute.scale = Vector3.ONE * 0.2
			var tw := chute.create_tween()
			tw.tween_property(chute, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	elif ant.seeds > 0 and ant.attached:
		hint = ""

func stop_glide() -> void:
	gliding = false
	chute.visible = false
	m.ant.flung = false

# The parachute: a big dandelion seed held above the ant.
func make_chute() -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	SeedClock.setup_shared()
	mi.mesh = SeedClock.seed_mesh
	mi.material_override = SeedClock.mat
	mi.scale = Vector3.ONE * 6.0
	mi.position = Vector3(0, -0.5, 0)
	n.add_child(mi)
	return n

# ---------- Finds ----------

func pick_finds(delta: float) -> void:
	find_cool -= delta
	if find_cool > 0.0:
		return
	var ant := m.ant
	var p := ant.global_position
	for f in Registry.of("finds"):
		var fd := f as Find
		if fd == null or not fd.ready_to_give():
			continue
		if fd.global_position.distance_squared_to(p) > FIND_REACH * FIND_REACH * 2.0:
			continue
		var info: Dictionary = Find.KINDS[fd.kind]
		var kind: String = info["give"]
		var have := ant.carried(kind)
		var room := ant.carry_cap(kind) - have
		if room < 1.0:
			continue
		var got := minf(float(info["amount"]), room)
		ant.set_carried(kind, have + got)
		m.show_message("+%d %s (%s)" % [roundi(got), kind, info["label"]])
		if fd.kind == "dew":
			Effects.water_splash(m, fd.global_position)
		fd.taken()
		find_cool = 0.3
		return

# ---------- Events ----------

func exposed() -> bool:
	return not m.ant.hidden and m.atmos.openness > 0.55 and m.atmos.rain_open > 0.55 and not m.ant.swimming and not m.ant.umbrella_open   # an open leaf umbrella keeps the drops off

func events(delta: float) -> void:
	update_rain(delta)
	if rain_time > 0.0 or m.weather.busy():
		return
	# Only count time spent out in the open, and not while a raid is on.
	if m.atmos.openness < 0.7 or m.raids.hud_line() != "":
		return
	event_timer -= delta
	if event_timer > 0.0:
		return
	event_timer = randf_range(EVENT_MIN, EVENT_MAX)
	m.weather.start_event()

func start_rain(is_storm: bool = false) -> void:
	storm = is_storm
	rain_time = STORM_TIME if is_storm else RAIN_TIME
	rain_timer = 0.0
	rain_look.heavy = is_storm
	if is_storm:
		m.show_message("A thunderstorm! Heavy drops, and lightning that sets grass alight. An umbrella will not stop lightning: get under a roof, a bush or underground.")
	else:
		m.show_message("Rain! Each drop is as big as you and hits like a rock. Get under a bush or underground.")

func update_rain(delta: float) -> void:
	# Drops falling: move them, and splash when they land.
	for i in range(drops.size() - 1, -1, -1):
		var d: Array = drops[i]
		var node: Node3D = d[0]
		var hit: Vector3 = d[1]
		node.global_position.y -= DROP_FALL * delta
		if node.global_position.y <= hit.y + 0.3:
			rain_look.splash(hit)
			var ant := m.ant
			if ant.global_position.distance_to(hit) < DROP_HIT_R and exposed():
				ant.take_damage(DROP_DAMAGE * (STORM_HIT if storm else 1.0))
				ant.knock_up(5.0)
				ant.water = minf(ant.water_cap(), ant.water + 3.0)
			node.queue_free()
			drops.remove_at(i)
	rain_look.raining = rain_time > 0.0
	if rain_time <= 0.0:
		return
	rain_time -= delta
	rain_timer -= delta
	if rain_timer > 0.0:
		return
	rain_timer = RAIN_EVERY / (STORM_DROPS if storm else 1.0)
	var ant := m.ant
	var c := ant.global_position
	var target: Vector3
	if randf() < 0.18:
		target = c + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))   # some fall right by you
	else:
		var a := randf() * TAU
		var r := sqrt(randf()) * RAIN_RADIUS
		target = c + Vector3(cos(a) * r, 0, sin(a) * r)
	var top := Vector3(target.x, c.y + 30.0, target.z)
	var hit = rain_look.land_from(top, 70.0)   # the ground, or a roof or log in the way
	if hit == null:
		return
	hit = rain_look.surface_or(hit)   # over water, the drop lands on the surface
	var drop: Node3D = rain_look.make_drop()
	m.add_child(drop)
	drop.global_position = top
	drops.append([drop, hit])
