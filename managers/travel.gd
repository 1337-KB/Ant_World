class_name Travel
extends Node

# Things that make getting around the world fun (with pheromone highways in pheromone.gd and spring
# grass in springs.gd):
#
#   Seed gliding   Pull seeds off tall dandelion seed clocks (seed_clock.gd) by walking up to them; you carry
#                  up to MAX_SEEDS. In the air (off a spring blade, a jump or a ledge), press Space to open a
#                  seed's parachute: you sink slowly and sail forward, steering as you turn. Press Space
#                  again to let go. The seed is used up when you land.
#   Finds          Dew drops, sweet crumbs and aphids to milk for honeydew, along the way (find.gd).
#   Events         Out on the surface, now and then:
#                  - a rain shower: drops as big as you hit like rocks, so get under cover (a bush, or
#                    underground);
#                  - a hawk: its shadow sweeps across the ground toward you, then it strikes. Hide in a
#                    bush or a tunnel before the shadow reaches you.
#
# Runs after the ant has moved each physics frame (like Springs), so it can change the ant's flight.

const MAX_SEEDS := 3
const GRAB_REACH := 1.8        # how close to a seed clock's stalk you must walk
const GLIDE_SINK := 3.0        # fastest you fall while gliding
const GLIDE_SPEED := 8.0       # the speed you sail forward at
const GLIDE_LIFT := 0.85       # how much of gravity the parachute cancels
const FIND_REACH := 1.2

const EVENT_MIN := 70.0        # seconds of being out on the surface between events, at least...
const EVENT_MAX := 150.0       # ...and at most
const RAIN_TIME := 18.0
const RAIN_EVERY := 0.1        # a drop this often
const RAIN_RADIUS := 13.0
const DROP_FALL := 32.0
const DROP_DAMAGE := 6.0
const DROP_HIT_R := 1.3
const HAWK_WARN := 4.0         # seconds from seeing the shadow to the strike
const HAWK_DAMAGE := 30.0

var m: Main
var gliding := false
var chute: Node3D
var space_was := false
var hint := ""
var find_cool := 0.0
var meter: SeedMeter       # the seeds you carry, as white puffs in the bottom left corner
var grab_cool := 0.0

var event_timer := 0.0
var rain_time := 0.0
var rain_timer := 0.0
var drops: Array = []          # [node, impact point]
var hawk_time := -1.0
var hawk_from := Vector3.ZERO
var hawk_dir := Vector3.ZERO
var hawk_shadow: Decal

static var drop_mesh: CapsuleMesh
static var drop_mat: StandardMaterial3D

func setup(main: Main) -> void:
	m = main
	process_physics_priority = 11
	event_timer = randf_range(EVENT_MIN, EVENT_MAX)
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
	var space := Input.is_key_pressed(KEY_SPACE) and not ant.controls_locked
	var pressed := space and not space_was
	space_was = space
	grab_cool -= delta
	if grab_cool <= 0.0:
		grab_seeds()
	glide(delta, pressed)
	events(delta)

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
		var v := ant.velocity
		v.y += Ant.GRAVITY * GLIDE_LIFT * delta
		v.y = maxf(v.y, -GLIDE_SINK)
		var lift := Campfire.updraft_at(ant.global_position)   # hot air rising over a campfire or a grass fire
		if lift > 0.0:
			v.y = minf(v.y + lift * delta, 9.0)
		var flat := Vector3(v.x, 0.0, v.z)
		var fwd := Vector3(-ant.global_transform.basis.z.x, 0.0, -ant.global_transform.basis.z.z).normalized()
		var speed := maxf(GLIDE_SPEED, flat.length() * (1.0 - 1.2 * delta))   # fast launches slow down to a glide
		flat = flat.lerp(fwd * speed, 1.6 * delta)
		ant.velocity = Vector3(flat.x, v.y, flat.z)
		# The parachute sways a little.
		chute.rotation = Vector3(sin(Time.get_ticks_msec() * 0.003) * 0.12, 0.0, cos(Time.get_ticks_msec() * 0.0024) * 0.12)
		hint = "Riding the hot air  ([Space] to let go)" if lift > 0.0 else "Gliding  ([Space] to let go)"
		return
	if not ant.attached and not ant.swimming and ant.seeds > 0:
		hint = "Dandelion seeds: %d   [Space] glide" % ant.seeds
		if pressed and ant.velocity.y < 6.0:
			gliding = true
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
	return not m.ant.hidden and m.atmos.openness > 0.55 and not m.ant.swimming

func events(delta: float) -> void:
	update_rain(delta)
	update_hawk(delta)
	if rain_time > 0.0 or hawk_time >= 0.0:
		return
	# Only count time spent out in the open, and not while a raid is on.
	if m.atmos.openness < 0.7 or m.raids.hud_line() != "":
		return
	event_timer -= delta
	if event_timer > 0.0:
		return
	event_timer = randf_range(EVENT_MIN, EVENT_MAX)
	var day := m.atmos.day_time < 0.48
	if day and randf() < 0.5:
		start_hawk()
	else:
		start_rain()

func start_rain() -> void:
	rain_time = RAIN_TIME
	rain_timer = 0.0
	m.show_message("Rain! Each drop is as big as you and hits like a rock. Get under a bush or underground.")

func update_rain(delta: float) -> void:
	# Drops falling: move them, and splash when they land.
	for i in range(drops.size() - 1, -1, -1):
		var d: Array = drops[i]
		var node: Node3D = d[0]
		var hit: Vector3 = d[1]
		node.global_position.y -= DROP_FALL * delta
		if node.global_position.y <= hit.y + 0.3:
			Effects.water_splash(m, hit)
			Effects.water_splash(m, hit + Vector3(0.3, 0, 0.2))
			var ant := m.ant
			if ant.global_position.distance_to(hit) < DROP_HIT_R and exposed():
				ant.take_damage(DROP_DAMAGE)
				ant.knock_up(5.0)
				ant.water = minf(ant.water_cap(), ant.water + 3.0)
			node.queue_free()
			drops.remove_at(i)
	if rain_time <= 0.0:
		return
	rain_time -= delta
	rain_timer -= delta
	if rain_timer > 0.0:
		return
	rain_timer = RAIN_EVERY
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
	var hit = m.world.raycast(top, Vector3.DOWN, 70.0, 0.5)
	if hit == null:
		return
	var drop := MeshInstance3D.new()
	if drop_mesh == null:
		drop_mesh = CapsuleMesh.new()
		drop_mesh.radius = 0.3
		drop_mesh.height = 1.4
		drop_mesh.radial_segments = 10
		drop_mesh.rings = 4
		drop_mat = StandardMaterial3D.new()
		drop_mat.albedo_color = Color(0.8, 0.9, 1.0, 0.45)
		drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		drop_mat.roughness = 0.0
		drop_mat.metallic_specular = 1.0
		drop_mat.rim_enabled = true
	drop.mesh = drop_mesh
	drop.material_override = drop_mat
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(drop)
	drop.global_position = top
	drops.append([drop, hit])

func start_hawk() -> void:
	var ant := m.ant
	var a := randf() * TAU
	hawk_dir = Vector3(cos(a), 0, sin(a))
	hawk_from = ant.global_position - hawk_dir * 60.0
	hawk_time = 0.0
	if hawk_shadow == null:
		hawk_shadow = Decal.new()
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.6))
		g.set_color(1, Color(0, 0, 0, 0.0))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		hawk_shadow.texture_albedo = tex
		hawk_shadow.size = Vector3(16.0, 60.0, 7.0)
		m.add_child(hawk_shadow)
	hawk_shadow.visible = true
	m.show_message("A hawk's shadow is sweeping toward you! Hide in a bush or a tunnel!")

func update_hawk(delta: float) -> void:
	if hawk_time < 0.0:
		return
	var before := hawk_time
	hawk_time += delta
	var speed := 60.0 / HAWK_WARN
	var ant := m.ant
	var pos := hawk_from + hawk_dir * speed * hawk_time
	pos.y = ant.global_position.y
	hawk_shadow.global_position = pos
	hawk_shadow.rotation.y = atan2(hawk_dir.x, hawk_dir.z) + PI * 0.5
	if before < HAWK_WARN and hawk_time >= HAWK_WARN:
		if exposed() and not gliding:
			ant.take_damage(HAWK_DAMAGE)
			ant.knock_up(12.0)
			m.show_message("The hawk struck you!")
		elif exposed():
			ant.take_damage(HAWK_DAMAGE * 1.5)
			stop_glide()
			m.show_message("The hawk snatched at you in mid-air and tore your seed away!")
		else:
			m.show_message("The hawk missed you. You hid just in time.")
	if hawk_time > HAWK_WARN * 2.0:
		hawk_time = -1.0
		hawk_shadow.visible = false
