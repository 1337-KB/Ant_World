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
		try_leave()
		return true
	var d := nearest_dock()
	if d == null:
		return false
	board(d)
	return true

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
	burst(pos, 30)
	end_ride()
	m.ant.global_position = pos + Vector3(0, 0.2, 0)
	m.ant.velocity = v
	m.show_message("The leaf tore apart! Swim for the bank.")

func hit(why: String) -> void:
	if hit_cool > 0.0:
		return
	hit_cool = HIT_COOL
	hits += 1
	raft.set_wear(hits, MAX_HITS)
	burst(pos, 12)
	if hits >= MAX_HITS:
		tear()
		return
	m.show_message("%s The leaf is tearing (%d of %d)." % [why, hits, MAX_HITS])

func ride(delta: float, pressed: bool) -> void:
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
