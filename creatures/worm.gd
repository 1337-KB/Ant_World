class_name TunnelWorm
extends Crawler

# A tunnel worm. It lives in the rock deep underground and cannot be seen until you dig into it:
# now and then the ground you dig bursts open and it lunges out. It is big, soft and slow but hits
# hard, so you cannot just dig on and ignore it. You have to beat it: spray acid, throw rocks, dash
# into it, or run (it is slower than a walking ant and gives up if you get far away).
# Killing one drops sugar. The ambush is started by Population.maybe_worm() while you dig.

enum State { EMERGE, CHASE, ATTACK, REAR, DIVE, TUNNEL, RUMBLE, STUN, SPIT, QUAKE_WIND, QUAKE }

signal collapse_requested(point: Vector3)

const EMERGE_TIME := 0.8       # it bursts out, growing from small, and cannot bite yet
const CHASE_SPEED := 4.6
const BITE_RANGE := 2.9
const BITE_DAMAGE := 12.0
const BITE_INTERVAL := 1.3
const GIVE_UP_RANGE := 45.0    # if you get this far away it burrows back into the rock
const SEGMENTS := 7
const SEG_SPACING := 0.8

# Boss moves (Elder Tunnel Worm). It rears up and slams the spot where you stood (a red ring shows
# where it will land), or dives into the rock and bursts up under you (a ring shows where).
# Either way its head is stuck or dazed afterwards, so that is when to hit it.
const MOVE_GAP_MIN := 3.5
const MOVE_GAP_MAX := 5.5

# The Elder's temper. It does not lie there and take it:
#   - it crawls faster than a normal worm, and from far off it dives and tunnels to you
#   - between moves it spits clods of rock at you from range
#   - hit from far off, it answers at once
#   - FRUSTRATED: when it has gone a while without hurting you, it dives, quakes and slams again
#     and again with hardly a pause
#   - below DESPERATE of its health it is faster still and barely rests after a move
const BOSS_CHASE := 5.6
const ENGAGE_RANGE := 70.0
const FRUSTRATED_AFTER := 5.0
const DESPERATE := 0.3
const CLOD_GAP := 3.8          # seconds between single clods at range...
const CLOD_GAP_ANGRY := 2.2    # ...when enraged, frustrated or desperate
const UP_HIGH := 2.0           # you are this far above the ground: the slam and burst cannot reach you
const SLAM_RANGE := 16.0       # it only slams a spot this close to it
const REAR_TIME := 1.2
const SLAM_RADIUS := 4.8
const SLAM_DAMAGE := 24.0
const DIVE_TIME := 0.6
const TUNNEL_SPEED := 15.0
const RUMBLE_TIME := 1.3
const BURST_RADIUS := 5.5
const BURST_DAMAGE := 26.0
const STUN_TIME := 1.8
const SPIT_WINDUP := 1.0
const SPIT_COUNT := 3
const QUAKE_WINDUP := 1.1
const QUAKE_SPEED := 15.0     # how fast the shockwave spreads
const QUAKE_MAX := 26.0
const QUAKE_DAMAGE := 16.0

var state := State.EMERGE
var state_time := 0.0
var bite_cd := 0.5
var segs: Array = []           # each: {"node": Node3D, "z": float}
var head: Node3D
var kit: WormModel            # builds the body and moves the jaws
var move_cd := 4.0
var wave: MeshInstance3D
var wave_r := 0.0
var wave_hit := false
var phase_time := 0.0
var dive := 0.0
var rear := 0.0
var target_point := Vector3.ZERO
var frustration := 0.0
var last_ant_health := -1.0
var clod_cd := 2.0
var after_spit := false
var tube: MeshInstance3D      # the whole body as one smooth tube, bent along the segment nodes every frame
var tube_idx := PackedInt32Array()
var tube_cols := PackedColorArray()
var tube_uv := PackedVector2Array()

var profile := PackedFloat32Array()
var circle := PackedVector2Array()

const TUBE_RINGS := 97        # rings along the body
const TUBE_SIDES := 16        # points round each ring
const RING_EVERY := 4          # a fine annulus (a shallow groove, a little darker) every this many rings

func _ready() -> void:
	max_health = 90.0
	can_climb = false   # it tunnels, it does not climb
	uses_trail = true
	body_radius = 1.4
	wander_speed = 2.0
	bar_height = 2.2
	bar_scale = 1.3
	hit_radius = 1.7
	hit_offset = Vector3(0, 0.7, 2.0)   # the middle of the long body, behind the head
	super()

func loot_kind() -> String:
	return "sugar"

func build_model() -> void:
	# A giant earthworm-like tunnel worm (see models/worm_model.gd).
	body_root = Node3D.new()
	add_child(body_root)
	kit = WormModel.new()
	head = Node3D.new()
	head.position = Vector3(0, 0.6, -0.2)
	body_root.add_child(head)
	kit.build_head(head)
	# The segment nodes are only the spine now: the body is one tube drawn through them (update_tube), so
	# when the worm curls it bends smoothly instead of breaking into stiff pieces.
	for i in SEGMENTS:
		var node := Node3D.new()
		var z := 0.7 + float(i) * SEG_SPACING
		node.position = Vector3(0, 0.55, z)
		body_root.add_child(node)
		segs.append({"node": node, "z": z})
	BugParts.end()
	setup_tube()

# Underground it cannot be hurt, and it takes extra damage while stunned after a move.
func take_damage(amount: float) -> void:
	if is_boss and (state == State.DIVE or state == State.TUNNEL or state == State.RUMBLE):
		return
	if state == State.STUN:
		amount *= 1.5
	super(amount)

func on_hurt() -> void:
	if is_boss and state != State.EMERGE and global_position.distance_to(ant.global_position) > 12.0:
		move_cd = minf(move_cd, 0.8)   # hit from far off: it answers straight away
		clod_cd = minf(clod_cd, 0.6)

func think(delta: float, to_ant: Vector3, dist: float) -> void:
	bite_cd -= delta
	state_time += delta
	if is_boss and state != State.EMERGE:
		if boss_think(delta, to_ant, dist):
			return
	if dist > GIVE_UP_RANGE and state != State.EMERGE and not is_boss:
		queue_free()   # burrows away: no loot, and a new one can ambush you later
		return
	match state:
		State.EMERGE:
			face(to_ant)
			if state_time >= EMERGE_TIME:
				state = State.CHASE
		State.CHASE:
			if dist < BITE_RANGE * size:
				state = State.ATTACK
			else:
				var speed := CHASE_SPEED
				if is_boss:
					speed = BOSS_CHASE * (1.3 if desperate() else 1.0)
				walk_toward(ant.global_position, speed, delta)
		State.ATTACK:
			face(to_ant)
			if dist > BITE_RANGE * size * 1.5:
				state = State.CHASE
			elif bite_cd <= 0.0:
				bite_cd = BITE_INTERVAL
				ant.take_damage(BITE_DAMAGE * damage_mult, global_position)

# ---------- Boss moves ----------

# Returns true while a special move is running (the normal chase and bite are skipped).
func boss_think(delta: float, to_ant: Vector3, dist: float) -> bool:
	phase_time += delta
	var flat := to_ant - up * to_ant.dot(up)
	# Has it hurt you lately? Any damage to you resets its patience.
	if last_ant_health >= 0.0 and ant.health < last_ant_health - 0.01:
		frustration = 0.0
	last_ant_health = ant.health
	var frustrated := frustration > FRUSTRATED_AFTER
	match state:
		State.CHASE, State.ATTACK:
			frustration += delta
			clod_cd -= delta
			move_cd -= delta * (1.4 if enraged else 1.0) * (1.6 if desperate() else 1.0)
			if move_cd <= 0.0 and dist < ENGAGE_RANGE:
				# Frustrated, it hardly pauses between moves.
				move_cd = randf_range(1.2, 2.0) if frustrated else randf_range(MOVE_GAP_MIN, MOVE_GAP_MAX) / (1.6 if desperate() else 1.0)
				phase_time = 0.0
				after_spit = false
				var pick := randf()
				var high := ant_height() > UP_HIGH
				if high:
					state = State.SPIT if pick < 0.6 else State.QUAKE_WIND   # rocks, or shake you off your perch
				elif dist > 30.0:
					state = State.DIVE   # far off: it tunnels to you
				elif dist < SLAM_RANGE and pick < (0.45 if frustrated else 0.35):
					state = State.REAR
					target_point = ant.global_position   # it aims once, so you can step away
					target_point.y = burrow_y(target_point)
				elif dist < QUAKE_MAX - 2.0 and pick < 0.65:
					state = State.QUAKE_WIND
				elif dist > 8.0 and pick < (0.75 if frustrated else 0.85):
					state = State.SPIT
				else:
					state = State.DIVE
				return true
			# Between moves, single clods at range.
			if clod_cd <= 0.0 and dist > 8.0 and dist < 34.0 and can_see_ant():
				clod_cd = CLOD_GAP_ANGRY if (enraged or frustrated or desperate()) else CLOD_GAP
				spit_clod()
		State.SPIT:
			face(to_ant)
			if phase_time >= SPIT_WINDUP * (0.7 if desperate() else 1.0):
				spit_rocks()
				state = State.STUN
				after_spit = true
				phase_time = 0.0
			return true
		State.QUAKE_WIND:
			face(to_ant)
			if phase_time >= QUAKE_WINDUP:
				state = State.QUAKE
				phase_time = 0.0
				wave_r = 1.0
				wave_hit = false
			return true
		State.QUAKE:
			# A shockwave spreads out along the ground. Jump when it reaches you.
			wave_r += QUAKE_SPEED * delta
			set_wave(wave_r, true)
			if not wave_hit:
				var off := ant.global_position - global_position
				var along := Vector2(off.x, off.z).length()
				if absf(along - wave_r) < 1.4:
					wave_hit = true
					if off.y < 0.9:
						ant.take_damage(QUAKE_DAMAGE * damage_mult, global_position)
					elif off.y < 5.0 and ant.is_on_floor():
						ant.take_damage(QUAKE_DAMAGE * 0.6 * damage_mult, global_position)   # standing on a rock: shaken off
						ant.knock_up(6.0)
			if wave_r >= QUAKE_MAX:
				set_wave(0.0, false)
				state = State.STUN
				phase_time = 0.0
			return true
			return false
		State.REAR:
			face(target_point - global_position)
			set_ring(target_point, SLAM_RADIUS, true)
			if phase_time >= REAR_TIME:
				slam()
			return true
		State.DIVE:
			solid = false
			dive = minf(1.0, dive + delta / DIVE_TIME)
			if dive >= 1.0:
				state = State.TUNNEL
				ghost = true
				phase_time = 0.0
			return true
		State.TUNNEL:
			var dir := flat.normalized() if flat.length() > 0.01 else forward
			global_position += dir * TUNNEL_SPEED * delta
			global_position.y = lerpf(global_position.y, burrow_y(global_position), minf(1.0, 3.0 * delta))
			forward = dir
			if flat.length() < 14.0 or phase_time > 5.0:
				target_point = ant.global_position
				target_point.y = burrow_y(target_point)   # comes up on the ground, never on a tree
				state = State.RUMBLE
				phase_time = 0.0
			return true
		State.RUMBLE:
			set_ring(target_point, BURST_RADIUS, true)
			ring.scale = Vector3(BURST_RADIUS, 1.0, BURST_RADIUS) * (1.0 + 0.06 * sin(phase_time * 25.0))
			var to_pt := target_point - global_position
			to_pt.y = 0.0
			if to_pt.length() > 0.5:
				global_position += to_pt.normalized() * minf(to_pt.length(), TUNNEL_SPEED * 1.3 * delta)
			global_position.y = lerpf(global_position.y, target_point.y, minf(1.0, 4.0 * delta))
			if phase_time >= RUMBLE_TIME:
				burst()
			return true
		State.STUN:
			solid = true
			dive = maxf(0.0, dive - delta * 4.0)
			# Less and less of a breather as its patience and health run out.
			var stun := STUN_TIME
			if after_spit:
				stun = 0.6
			elif frustrated:
				stun = 0.9
			elif desperate():
				stun = 1.1
			if phase_time >= stun:
				after_spit = false
				state = State.CHASE
			return true
	return false

func desperate() -> bool:
	return is_boss and health < max_health * DESPERATE

# How high you are above the ground (up on a rock, a stump or a tree).
func ant_height() -> float:
	if not ground_at.is_valid():
		return 0.0
	return ant.global_position.y - float(ground_at.call(ant.global_position.x, ant.global_position.z))

# A single clod of rock spat at you between moves. It bursts where it lands.
func spit_clod() -> void:
	var clod := RockChunk.new()
	clod.ant = ant
	clod.stays = false
	clod.size_k = 0.55
	clod.damage = 10.0 * damage_mult
	clod.flight = 0.85
	clod.from = global_position + up * (2.2 * size) + forward * (1.2 * size)
	clod.to = ant.global_position
	get_parent().add_child(clod)

# A ring that spreads along the ground, the quake's shockwave.
func set_wave(radius: float, shown: bool) -> void:
	if wave == null:
		wave = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.95
		tm.outer_radius = 1.0
		tm.rings = 48
		tm.ring_segments = 6
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.9, 0.7, 0.4, 0.7)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tm.material = mat
		wave.mesh = tm
		wave.top_level = true
		add_child(wave)
	wave.visible = shown
	if shown:
		wave.global_position = global_position + Vector3(0, 0.3, 0)
		wave.scale = Vector3(radius, radius * 0.3, radius)

# Spits three chunks of rock around where you stand. They land as boulders you can hide behind.
func spit_rocks() -> void:
	for i in SPIT_COUNT + (1 if desperate() else 0):
		var chunk := RockChunk.new()
		chunk.ant = ant
		chunk.from = global_position + up * (2.2 * size) + forward * (1.2 * size)
		var spot := ant.global_position
		if i > 0:
			var a := randf() * TAU
			spot += Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 6.0)
		chunk.to = spot
		get_parent().add_child(chunk)

# The head comes down on the marked spot.
func slam() -> void:
	set_ring(target_point, 1.0, false)
	var off := ant.global_position - target_point
	if Vector2(off.x, off.z).length() < SLAM_RADIUS and off.y < 2.0:
		ant.take_damage(SLAM_DAMAGE * damage_mult, global_position)
		ant.knock_up(6.0)
	state = State.STUN
	phase_time = 0.0

# Comes up out of the rock under the marked spot, throwing anything there into the air.
func burst() -> void:
	set_ring(target_point, 1.0, false)
	trail.clear()
	var off := ant.global_position - target_point
	if Vector2(off.x, off.z).length() < BURST_RADIUS and off.y < 2.0:
		ant.take_damage(BURST_DAMAGE * damage_mult, global_position)
		ant.knock_up(11.0)
	state = State.STUN
	phase_time = 0.0
	solid = true
	ghost = false
	collapse_requested.emit(target_point)   # the burst shakes the ceiling loose, if there is one

func animate(delta: float) -> void:
	if moving:
		walk_phase += delta * 9.0
	if state == State.EMERGE:
		# Bursts out of the rock: grows from small with an overshoot.
		var t := clampf(state_time / EMERGE_TIME, 0.0, 1.0)
		var s := lerpf(0.15, 1.0, t) + sin(t * PI) * 0.12
		body_root.scale = Vector3.ONE * s * size
	else:
		body_root.scale = Vector3.ONE * size
	var burrowed := state == State.DIVE or state == State.TUNNEL or state == State.RUMBLE
	if burrowed and state != State.DIVE:
		dive = 1.0
	body_root.position.y = -3.5 * size * dive
	body_root.visible = dive < 0.95
	# Rears up before a slam, then drops fast.
	rear = lerpf(rear, 0.6 if state == State.REAR else (0.35 if (state == State.SPIT or state == State.QUAKE_WIND) else 0.0), minf(1.0, (6.0 if state == State.REAR else 14.0) * delta))
	body_root.rotation.x = rear
	# Pivot about the tail, so the head lifts instead of the tail sinking into the ground.
	var tail_z := (0.7 + float(SEGMENTS - 1) * SEG_SPACING) * size
	body_root.position.y += tail_z * sin(rear)
	body_root.position.z = tail_z * (1.0 - cos(rear))
	# The body follows the path the head took.
	follow_trail(body_root, segs, -0.2, 0.55)
	# The head rears back and lunges forward with each bite.
	var lunge := 0.0
	var bite_rear := 0.0
	if state == State.ATTACK:
		var phase := clampf(1.0 - bite_cd / BITE_INTERVAL, 0.0, 1.0)
		bite_rear = sin(phase * PI) * 0.35
		lunge = maxf(0.0, sin(phase * PI * 2.0)) * 0.3
	head.rotation.x = bite_rear
	head.position.z = -0.2 - lunge
	update_tube()
	kit.animate_jaws(clampf(lunge / 0.3 + (0.6 if state == State.EMERGE else 0.0), 0.0, 1.0), time)

# ---------- The body tube ----------
# One mesh for the whole body, rebuilt each frame along a smooth curve through the spine: from just inside
# the head, through every segment node, to a blunt tail. It keeps the look of the old pieces: wet pinkish
# skin darker along the back, fine rings, and the paler swollen saddle (clitellum) a third of the way down.

func setup_tube() -> void:
	tube = MeshInstance3D.new()
	tube.material_override = kit.skin_mat
	body_root.add_child(tube)
	var n := TUBE_SIDES + 1
	# Bake the rest shape once. Only the travelling muscle wave changes in motion.
	for k in n:
		circle.append(Vector2.from_angle(TAU * float(k % TUBE_SIDES) / TUBE_SIDES))
	for r in TUBE_RINGS:
		var s := float(r) / float(TUBE_RINGS - 1)
		var saddle := smoothstep(0.155, 0.21, s) * (1.0 - smoothstep(0.335, 0.39, s))
		var fold := 0.5 + 0.5 * cos(TAU * float(r % RING_EVERY) / RING_EVERY)
		var crease := fold * fold * (1.0 - saddle * 0.88)
		var rad := 1.04 - 0.32 * smoothstep(0.37, 0.97, s)
		rad *= 1.0 + 0.135 * saddle - 0.065 * crease
		rad *= sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (s - 0.84) / 0.16), 2.0)))
		profile.append(rad)
		for k in n:
			var a := float(k) / TUBE_SIDES * TAU
			var pigment := 0.97 + 0.03 * sin(s * 52.0 + cos(a) * 3.0)
			var colour := kit.skin_colour(a, saddle * 0.9).darkened(0.28 * crease)
			tube_cols.append(colour.darkened(1.0 - pigment))
			tube_uv.append(Vector2(float(k) / float(TUBE_SIDES), s * 6.0))
	for r in TUBE_RINGS - 1:
		for k in TUBE_SIDES:
			var i0 := r * n + k
			var i1 := i0 + 1
			var i2 := i0 + n
			var i3 := i2 + 1
			tube_idx.append_array([i0, i2, i1, i1, i2, i3])

	update_tube()

# Catmull-Rom through the spine points.
static func spline(pts: Array, t: float) -> Vector3:
	var f := t * float(pts.size() - 1)
	var i := clampi(int(floor(f)), 0, pts.size() - 2)
	var u := f - float(i)
	var p0: Vector3 = pts[maxi(i - 1, 0)]
	var p1: Vector3 = pts[i]
	var p2: Vector3 = pts[i + 1]
	var p3: Vector3 = pts[mini(i + 2, pts.size() - 1)]
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3)

func update_tube() -> void:
	if tube == null or not body_root.visible:
		return
	# The spine: just inside the back of the head, every segment node, then on past the last for the tail.
	var pts: Array = [head.transform * Vector3(0, -0.05, 0.3)]
	for sd in segs:
		pts.append((sd["node"] as Node3D).position)
	var last: Vector3 = pts[pts.size() - 1]
	var before: Vector3 = pts[pts.size() - 2]
	pts.append(last + (last - before).normalized() * 0.5)
	var n := TUBE_SIDES + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tans := PackedFloat32Array()
	verts.resize(TUBE_RINGS * n)
	norms.resize(TUBE_RINGS * n)
	tans.resize(TUBE_RINGS * n * 4)
	var prev_side := Vector3.RIGHT
	for r in TUBE_RINGS:
		var s := float(r) / float(TUBE_RINGS - 1)
		var c := spline(pts, s)
		var ahead := spline(pts, minf(s + 0.01, 1.0))
		var behind := spline(pts, maxf(s - 0.01, 0.0))
		var t := (ahead - behind).normalized()
		if t.length_squared() < 0.5:
			t = Vector3.BACK
		var side := Vector3.UP.cross(t)
		if side.length_squared() < 0.0001:
			side = prev_side
		side = side.normalized()
		prev_side = side
		var up := t.cross(side).normalized()
		var wave := sin(walk_phase - s * 10.0) if moving else 0.0
		# As the tail narrows, let its centre settle towards the ground.
		var settle := 0.075 + 0.15 * smoothstep(0.4, 0.96, s)
		c += up * (0.042 * wave * sin(PI * s) - settle * smoothstep(0.0, 0.15, s))
		var rad := profile[r] * (1.0 + 0.048 * wave)
		# Tilt the normals into each fold and round off the tail tip.
		var slope := (profile[mini(r + 1, TUBE_RINGS - 1)] - profile[maxi(r - 1, 0)]) * 3.85
		for k in n:
			var offset := side * circle[k].x
			var vertical := up * circle[k].y
			var i := r * n + k
			verts[i] = c + (offset * 0.55 + vertical * 0.45) * rad
			norms[i] = t if r == TUBE_RINGS - 1 else (offset * 0.91 + vertical * 1.11 - t * slope).normalized()
			tans[i * 4] = t.x
			tans[i * 4 + 1] = t.y
			tans[i * 4 + 2] = t.z
			tans[i * 4 + 3] = 1.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TANGENT] = tans
	arrays[Mesh.ARRAY_COLOR] = tube_cols
	arrays[Mesh.ARRAY_TEX_UV] = tube_uv
	arrays[Mesh.ARRAY_TEX_UV2] = tube_uv
	arrays[Mesh.ARRAY_INDEX] = tube_idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tube.mesh = mesh
