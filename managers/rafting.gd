class_name Rafting
extends Node

# Riding the rivers on a leaf (world_content/leaf_raft.gd, terrain/streams.gd).
#   E next to a leaf at the water's edge: climb on.     E near a bank: climb off.
#   The current carries you. W paddles, S back-paddles, A/D and the mouse steer, the Left/Right arrows paddle
#   sideways (strafe), as on foot. If A/D are set to strafe (Ant.A_D_TURNS false), they strafe here too.
#   Space hops the leaf (over a rock). Rocks tear the leaf: after MAX_HITS it falls apart.
#   At a dip the leaf goes over the edge. Falling the whole way is a hard landing (a tear), but
#   press Space in the air with a dandelion seed and the leaf floats down and sails on.
# It also makes the current push you while you swim in a river.

const RAFT_R := 1.0           # how wide the leaf is when bumping rocks
const PADDLE := 4.5
const BACK := 2.2
const STRAFE := 3.0           # paddling sideways
const BOARD_REACH := 2.8
const HOP_SPEED := 6.0
const GRAVITY := 20.0
const HARD_LANDING := 8.0     # landing while falling faster than this tears the leaf
const MAX_HITS := 3
const HIT_COOL := 0.8         # seconds after a hit before the next one counts
const GLIDE_SINK := 2.0
const GLIDE_FORWARD := 9.0
const SWIM_PUSH := 0.6        # how much of the flow carries a swimming ant
const SIT := 0.14             # the ant sits this high on the leaf

# Your own leaf boat (crafted, ui/crafting.gd "leaf_boat"): you carry it, launch it with E at the water's edge or
# while swimming, and paddle it over any water: the swamp (which is all water), lakes, ponds and rivers (where the
# current still carries you). E near land pulls it ashore and you carry it again. It keeps its wear between trips.
const BOAT_HITS := 5
const BOAT_PADDLE := 6.5      # on still water you do all the work, so it paddles quicker than a river leaf
const BOAT_KNOCK := 3.0       # hitting a trunk or rock faster than this tears it
const DRAFT := 0.25           # it runs aground where the water is shallower than this
const LAUNCH_REACH := 3.5
const LAND_REACH := 4.0
var boat := false             # riding your own boat (not a river leaf)
var boat_wear := 0
var launch_at := Vector3.INF  # where E would launch the boat from here (worked out every few steps)
var launch_tick := 0

var m: Main
var hint := ""
var raft: LeafRaft            # the leaf you ride (one, kept for the whole game)
var fresh := false            # just boarded: the leaf's first placing is a jump, not movement
var dock: LeafRaft            # the leaf you took: it waits, hidden, and is back when you get off
var riding := false
var pos := Vector3.ZERO
var vel := Vector3.ZERO       # flat
var vy := 0.0
var airborne := false
var gliding := false
var hits := 0
var hit_cool := 0.0
var bob := 0.0
var roll := 0.0
var space_was := false
var splash: CPUParticles3D
var water: RiverWater        # draws the rivers' flowing water (river_water.gd)

func setup(main: Main) -> void:
	m = main
	process_physics_priority = -1   # before the ant moves, so the current is set for this frame
	raft = LeafRaft.new()
	raft.visible = false
	m.add_child(raft)
	raft.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON   # moved each physics step, like the ant on it
	raft.make_rider()
	splash = make_splash()
	m.add_child(splash)
	water = RiverWater.new()
	m.add_child(water)
	water.setup(m)

func _physics_process(delta: float) -> void:
	var ant := m.ant
	if ant == null or m.terrain.streams == null:
		return
	hint = ""
	var space := Settings.held(KEY_SPACE) and not ant.controls_locked
	var pressed := space and not space_was
	space_was = space
	if riding:
		if ant.riding != raft:
			end_ride()   # respawned or knocked off
			return
		ride(delta, pressed)
		return
	# Swimming in a river: the current takes you.
	ant.current = Vector3.ZERO
	if ant.swimming:
		var sm := m.terrain.streams.sample(ant.global_position.x, ant.global_position.z)
		ant.current = m.terrain.streams.flow_at(sm) * SWIM_PUSH
	var near := nearest_dock()
	if near != null:
		hint = "[E] ride the leaf down the river"
		return
	launch_tick += 1
	if launch_tick % 8 == 0:
		launch_at = launch_spot() if owns_boat() else Vector3.INF
	if launch_at != Vector3.INF and owns_boat():
		hint = "[E] launch your leaf boat"

func owns_boat() -> bool:
	return m.crafting != null and int(m.crafting.items.get("leaf_boat", 0)) > 0

# The water's surface at x, z (a lake, pond, river or the swamp), or -INF where there is none. `near_y` is about where
# the surface is expected (the water bodies only answer for heights just under their surface).
func water_level(x: float, z: float, near_y: float) -> float:
	var g := m.terrain.ground_height(x, z)
	var lv := -INF
	if m.water != null:
		lv = m.water.water_surface_at(Vector3(x, maxf(g + 0.05, near_y - 0.2), z))
	if lv == -INF and m.terrain.swamp_flooded(x, z):
		lv = m.terrain.marsh_level_at(x, z)   # the swamp's water, before its body is built
	if lv != -INF and lv < g + DRAFT:
		return -INF   # too shallow to float
	return lv

# Water deep enough to float on, under you or a step or two away: where the boat goes in.
func launch_spot() -> Vector3:
	var a := m.ant.global_position
	for r: float in [0.0, 1.5, 2.6, LAUNCH_REACH]:
		var n := 1 if r == 0.0 else 8
		for k in n:
			var ang := TAU * float(k) / float(n)
			var x := a.x + cos(ang) * r
			var z := a.z + sin(ang) * r
			var lv := water_level(x, z, a.y)
			if lv != -INF and absf(lv - a.y) < 3.0:
				return Vector3(x, lv, z)
	return Vector3.INF

func nearest_dock() -> LeafRaft:
	var best: LeafRaft = null
	var best_d := BOARD_REACH
	for r in Registry.of("rafts"):
		var lr := r as LeafRaft
		if not lr.visible:
			continue
		var d := lr.global_position.distance_to(m.ant.global_position)
		if d < best_d:
			best_d = d
			best = lr
	return best

# E: get on a leaf, or get off at a bank. True when it used the key press.
func try_use() -> bool:
	if riding:
		if boat:
			try_land()
		else:
			try_leave()
		return true
	var d := nearest_dock()
	if d != null:
		board(d)
		return true
	if owns_boat():
		var at := launch_spot()
		if at != Vector3.INF:
			launch(at)
			return true
	return false

# Into the water with your own boat, and on it.
func launch(at: Vector3) -> void:
	var ant := m.ant
	var fwd := -ant.global_transform.basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z)
	dock = null
	boat = true
	riding = true
	airborne = false
	gliding = false
	hits = boat_wear
	hit_cool = 0.0
	vel = Vector3.ZERO
	vy = 0.0
	pos = at
	raft.set_wear(hits, BOAT_HITS)
	raft.visible = true
	fresh = true
	if m.travel.gliding:
		m.travel.stop_glide()
	ant.riding = raft
	ant.flung = false
	ant.current = Vector3.ZERO
	ant.basis = Basis.looking_at(fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD, Vector3.UP)
	burst(pos, 14)
	place(0.0)
	m.show_message("You launch your leaf boat. W paddle, A/D steer, Left/Right arrows strafe, E near land to get off.")

# E on your boat: onto the nearest dry land within reach, carrying the boat again.
func try_land() -> void:
	var best := Vector3.INF
	var best_d := INF
	for r: float in [1.6, 2.6, LAND_REACH]:
		for k in 12:
			var ang := TAU * float(k) / 12.0
			var x := pos.x + cos(ang) * r
			var z := pos.z + sin(ang) * r
			var g := m.terrain.ground_height(x, z)
			if g < pos.y - 0.05 or g > pos.y + 2.5:
				continue   # under the water, or a bank too high to climb onto
			if m.content.near_obstacle(x, z, 0.4) or m.terrain.near_pool(x, z, 1.0):
				continue
			var d := Vector2(x - pos.x, z - pos.z).length()
			if d < best_d:
				best_d = d
				best = Vector3(x, g, z)
		if best != Vector3.INF:
			break
	if best == Vector3.INF:
		m.show_message("Paddle closer to land to get off.")
		return
	boat_wear = hits
	end_ride()
	m.ant.global_position = best + Vector3(0, 0.4, 0)
	m.ant.velocity = Vector3.ZERO
	m.show_message("You pull the leaf boat ashore and roll it up to carry.")

func board(d: LeafRaft) -> void:
	var ant := m.ant
	dock = d
	dock.visible = false
	riding = true
	airborne = false
	gliding = false
	hits = 0
	hit_cool = 0.0
	vel = Vector3.ZERO
	vy = 0.0
	pos = d.global_position
	raft.set_wear(0, MAX_HITS)
	raft.visible = true
	fresh = true   # (place() starts the leaf's smoothing at the dock, not sliding from the last ride's end)
	if m.travel.gliding:
		m.travel.stop_glide()
	ant.riding = raft
	ant.flung = false
	ant.current = Vector3.ZERO
	var sm := m.terrain.streams.sample(pos.x, pos.z)
	var fwd: Vector3 = sm.get("tangent", -d.global_transform.basis.z)
	ant.basis = Basis.looking_at(fwd, Vector3.UP)
	place(0.0)
	m.show_message("On the leaf! The river carries you. W paddle, A/D steer, Left/Right arrows strafe, Space hop, E get off at a bank.")

func try_leave() -> void:
	var st := m.terrain.streams
	var sm := st.sample(pos.x, pos.z)
	if not sm.is_empty() and not airborne:
		var d := float(sm["d"])
		var w := float(sm["w"])
		if d > w - 2.6:
			var c: Vector2 = sm["center"]
			var out := Vector2(pos.x, pos.z) - c
			out = out.normalized() if out.length() > 0.01 else Vector2(1, 0)
			var bank := c + out * (w + 2.2)
			end_ride()
			m.ant.global_position = Vector3(bank.x, m.terrain.ground_height(bank.x, bank.y) + 0.4, bank.y)
			m.ant.velocity = Vector3.ZERO
			return
	m.show_message("Steer close to a bank to get off.")

func end_ride() -> void:
	riding = false
	boat = false
	airborne = false
	stop_glide()
	raft.visible = false
	if m.ant.riding == raft:
		m.ant.riding = null
	if is_instance_valid(dock):
		dock.visible = true   # the leaf is back on its bank for next time
	dock = null

# The leaf tore: you fall in and swim.
func tear() -> void:
	var v := vel
	var was_boat := boat
	burst(pos, 30)
	end_ride()
	m.ant.global_position = pos + Vector3(0, 0.2, 0)
	m.ant.velocity = v
	if was_boat:
		boat_wear = 0
		m.crafting.remove_item("leaf_boat")
		m.show_message("Your leaf boat tore apart! Swim for land, and make another.")
		return
	m.show_message("The leaf tore apart! Swim for the bank.")

func hit(why: String) -> void:
	if hit_cool > 0.0:
		return
	hit_cool = HIT_COOL
	hits += 1
	var most := BOAT_HITS if boat else MAX_HITS
	raft.set_wear(hits, most)
	burst(pos, 12)
	if hits >= most:
		tear()
		return
	m.show_message("%s The leaf is tearing (%d of %d)." % [why, hits, most])

func ride(delta: float, pressed: bool) -> void:
	if boat:
		ride_boat(delta)
		return
	var ant := m.ant
	var st := m.terrain.streams
	hit_cool -= delta
	var sm := st.sample(pos.x, pos.z)
	if sm.is_empty():
		end_ride()   # somehow off the river: just stand up
		return
	var w := float(sm["w"])
	var d := float(sm["d"])
	var c: Vector2 = sm["center"]
	var out := Vector3(pos.x - c.x, 0.0, pos.z - c.y)
	out = out.normalized() if out.length() > 0.01 else Vector3.ZERO
	var fwd := -ant.global_transform.basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var flow_sm := sm.duplicate()
	flow_sm["d"] = minf(d, w)
	var flow := st.flow_at(flow_sm)
	var paddle := Vector3.ZERO
	if not ant.controls_locked:
		if Settings.held(KEY_W): paddle += fwd * PADDLE
		if Settings.held(KEY_S): paddle -= fwd * BACK
		var side := 0.0
		if Settings.held(KEY_LEFT): side -= 1.0
		if Settings.held(KEY_RIGHT): side += 1.0
		if not Ant.A_D_TURNS:
			if Settings.held(KEY_A): side -= 1.0
			if Settings.held(KEY_D): side += 1.0
		var right := fwd.cross(Vector3.UP)
		paddle += right * clampf(side, -1.0, 1.0) * STRAFE

	if not airborne:
		# Left alone, the leaf slowly swings round to point downstream.
		if paddle == Vector3.ZERO and absf(ant.key_turn) < 0.05:
			var ang := fwd.signed_angle_to(sm["tangent"], Vector3.UP)
			ant.basis = ant.basis.rotated(Vector3.UP, clampf(ang, -0.5 * delta, 0.5 * delta)).orthonormalized()
		vel = vel.lerp(flow + paddle, minf(1.0, 1.8 * delta))
		# The banks: slide along them instead of climbing out.
		var edge := w - RAFT_R
		if d > edge:
			var ov := vel.dot(out)
			if ov > 0.0:
				vel -= out * ov * 1.3
			pos -= out * (d - edge)
		pos += vel * delta
		var sm2 := st.sample(pos.x, pos.z)
		var level := float(sm2.get("level", sm["level"]))
		if level < pos.y - 0.6:
			airborne = true   # over the edge of a dip
			vy = 0.0
			hint = "Over the edge!  [Space] open a seed to float down" if ant.seeds > 0 else "Over the edge!  Hold on!"
		elif pressed:
			airborne = true
			vy = HOP_SPEED
		else:
			bob += delta * (2.0 + vel.length() * 0.3)
			pos.y = level + 0.04 + sin(bob) * 0.04
		var nd := st.next_dip(int(sm["river"]), float(sm["s"]))
		if not airborne and not nd.is_empty() and float(nd["s"]) - float(sm["s"]) < Streams.RAPIDS:
			hint = "A drop ahead!  Jump it and open a seed to float down  (seeds: %d)" % ant.seeds if ant.seeds > 0 else "A drop ahead!  Grab dandelion seeds on the banks to float over the next one."
		elif not airborne:
			hint = "Leaf %d/%d   W paddle  A/D steer  Arrows strafe  Space hop  E get off at a bank" % [MAX_HITS - hits, MAX_HITS]
	else:
		if pressed:
			if gliding:
				stop_glide()
			elif ant.seeds > 0:
				start_glide()
		if gliding:
			vy = maxf(vy - GRAVITY * 0.15 * delta, -GLIDE_SINK)
			var heading := (vel.normalized() + fwd).normalized() if vel.length() > 0.5 else fwd
			vel = vel.lerp(heading * GLIDE_FORWARD, minf(1.0, 1.5 * delta))   # sail on, steering with A/D
			hint = "Floating down  ([Space] to let go)"
			m.travel.chute.rotation = Vector3(sin(Time.get_ticks_msec() * 0.003) * 0.12, 0.0, cos(Time.get_ticks_msec() * 0.0024) * 0.12)
		else:
			vy -= GRAVITY * delta
			vel += paddle * 0.3 * delta
		pos += vel * delta
		pos.y += vy * delta
		var sm3 := st.sample(pos.x, pos.z)
		var inside := not sm3.is_empty() and float(sm3["d"]) < float(sm3["w"])
		if not inside:
			var g := m.terrain.ground_height(pos.x, pos.z)
			if pos.y <= g:
				end_ride()   # floated ashore
				ant.global_position = Vector3(pos.x, g + 0.4, pos.z)
				ant.velocity = Vector3.ZERO
				m.show_message("You drift down onto the bank.")
				return
		elif pos.y <= float(sm3["level"]) + 0.04:
			pos.y = float(sm3["level"]) + 0.04
			var fall := -vy
			airborne = false
			vy = 0.0
			burst(pos, 10 + int(fall * 2.0))
			if gliding:
				stop_glide()
			elif fall > HARD_LANDING:
				hit("Splash! A hard landing.")
				if not riding:
					return
	bump_rocks()
	if not riding:
		return
	place(delta)

func paddle_input(fwd: Vector3) -> Vector3:
	var paddle := Vector3.ZERO
	if m.ant.controls_locked:
		return paddle
	if Settings.held(KEY_W): paddle += fwd * (BOAT_PADDLE if boat else PADDLE)
	if Settings.held(KEY_S): paddle -= fwd * BACK
	var side := 0.0
	if Settings.held(KEY_LEFT): side -= 1.0
	if Settings.held(KEY_RIGHT): side += 1.0
	if not Ant.A_D_TURNS:
		if Settings.held(KEY_A): side -= 1.0
		if Settings.held(KEY_D): side += 1.0
	var right := fwd.cross(Vector3.UP)
	return paddle + right * clampf(side, -1.0, 1.0) * STRAFE

# Your own boat on any water: you paddle, a river's current still carries you, and it stops against the shore (it
# runs aground where the water gets too shallow) and against trunks and rocks, which tear it if you ram them.
func ride_boat(delta: float) -> void:
	var ant := m.ant
	hit_cool -= delta
	var fwd := -ant.global_transform.basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var flow := Vector3.ZERO
	var st := m.terrain.streams
	if st != null:
		var sm := st.sample(pos.x, pos.z)
		if not sm.is_empty() and float(sm["d"]) < float(sm["w"]):
			flow = st.flow_at(sm)
	vel = vel.lerp(flow + paddle_input(fwd), minf(1.0, 1.8 * delta))
	var step := vel * delta
	var lv := water_level(pos.x + step.x, pos.z + step.z, pos.y)
	if lv == -INF:
		# The shore: slide along it, one way or the other, or stop.
		var lx := water_level(pos.x + step.x, pos.z, pos.y)
		var lz := water_level(pos.x, pos.z + step.z, pos.y)
		if lx != -INF:
			step.z = 0.0
			vel.z *= 0.3
			lv = lx
		elif lz != -INF:
			step.x = 0.0
			vel.x *= 0.3
			lv = lz
		else:
			step = Vector3.ZERO
			vel *= 0.2
			hint = "Aground.  [E] get off here"
	pos.x += step.x
	pos.z += step.z
	if lv == -INF:
		lv = water_level(pos.x, pos.z, pos.y)
		if lv == -INF:
			lv = pos.y - 0.04   # (stuck on the bottom: keep it where it is)
	bump_trunks()
	bump_rocks()
	if not riding:
		return
	bob += delta * (2.0 + vel.length() * 0.3)
	pos.y = lerpf(pos.y, lv + 0.04 + sin(bob) * 0.04, minf(1.0, 10.0 * delta))
	if hint == "":
		hint = "Leaf boat %d/%d   W paddle  A/D steer  Arrows strafe  E get off at land" % [BOAT_HITS - hits, BOAT_HITS]
	place(delta)

# Trees standing in the water (the swamp's cypresses), boulders: it glances off them.
func bump_trunks() -> void:
	for o in m.content.obstacles_near(pos.x, pos.z):
		var op: Vector3 = o["pos"]
		var reach := float(o["radius"]) * 0.75 + RAFT_R * 0.7
		var dx := Vector2(pos.x - op.x, pos.z - op.z)
		if dx.length_squared() > reach * reach:
			continue
		var n := dx.normalized() if dx.length() > 0.01 else Vector2(1, 0)
		pos.x = op.x + n.x * reach
		pos.z = op.z + n.y * reach
		var n3 := Vector3(n.x, 0.0, n.y)
		var into := vel.dot(n3)
		if into < 0.0:
			vel -= n3 * into * 1.5
			if -into > BOAT_KNOCK:
				hit("Thunk! You rammed a trunk.")
				if not riding:
					return

func bump_rocks() -> void:
	for r in Registry.of("river_rocks"):
		var rb := r as Node3D
		var rp := rb.global_position
		var dx := Vector2(pos.x - rp.x, pos.z - rp.z)
		var reach := float(rb.get_meta("r")) + RAFT_R
		if dx.length_squared() > reach * reach or pos.y > float(rb.get_meta("top")):
			continue
		var n := dx.normalized() if dx.length() > 0.01 else Vector2(1, 0)
		pos.x = rp.x + n.x * reach
		pos.z = rp.z + n.y * reach
		var n3 := Vector3(n.x, 0.0, n.y)
		var into := vel.dot(n3)
		if into < 0.0:
			vel -= n3 * into * 1.6   # bounce off
			if -into > 1.5:
				hit("Crunch! You hit a rock.")
				if not riding:
					return

# Puts the leaf and the ant where they belong this frame.
func place(delta: float) -> void:
	var ant := m.ant
	var fwd := -ant.global_transform.basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	if fwd.length() < 0.5:
		fwd = Vector3.FORWARD
	var yaw_basis := Basis.looking_at(fwd, Vector3.UP)
	ant.basis = yaw_basis   # sit upright; A/D and the mouse still turn you
	roll = lerpf(roll, clampf(-ant.key_turn * 0.12, -0.2, 0.2), minf(1.0, 4.0 * delta))
	var pitch := clampf(vy * 0.03, -0.25, 0.25) if airborne else sin(bob * 0.7) * 0.03
	raft.global_transform = Transform3D(yaw_basis * Basis.from_euler(Vector3(pitch, 0.0, roll)), pos)
	if fresh:
		fresh = false
		raft.reset_physics_interpolation()
	ant.global_position = pos + Vector3(0, SIT, 0)
	ant.velocity = vel + Vector3(0, vy, 0)

func start_glide() -> void:
	gliding = true
	m.ant.seeds -= 1
	var chute := m.travel.chute
	chute.visible = true
	chute.scale = Vector3.ONE * 0.2
	var tw := chute.create_tween()
	tw.tween_property(chute, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	vy = maxf(vy, -1.0)

func stop_glide() -> void:
	if gliding:
		gliding = false
		m.travel.chute.visible = false

func burst(at: Vector3, amount: int) -> void:
	splash.global_position = at
	splash.amount = clampi(amount, 8, 48)
	splash.restart()

func make_splash() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.9
	p.lifetime = 0.8
	p.amount = 16
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 0.9
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(0.92, 0.97, 1.0, 0.7)
	mat.albedo_texture = Waterfall.soft_dot()
	q.material = mat
	p.mesh = q
	return p
