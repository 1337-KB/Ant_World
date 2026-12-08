class_name DungBeetle
extends Crawler

# A dung beetle of the savanna, at work. It lives by a dung pile (its home). It shapes a ball there, then picks
# a spot some way off and rolls the ball to it as straight as it can, backwards, head down and back end up,
# shoving with its hind legs. Now and then it climbs up on the ball to get its bearings. When something is in
# the way (a rock, a trunk, a steep bank, water) it turns aside and works round it. At the spot it digs in and
# buries the ball, then walks back to the pile and starts a new one.
# It pays you no attention. The ball is solid: you can climb on it, but get in front of it while it rolls and you
# are flattened and shoved aside. Hurt the beetle and it lets go and scuttles off, then comes back to its ball.
# Killing one drops fiber (the ball is mostly chewed grass).
# The beetle's body is the ground beetle's model (beetle_model.gd) made into a scarab: broader, rounder and black.

enum Job { SHAPE, ROLL, BEARINGS, BURY, BACK }

const SIZE := 0.6             # the beetle's body (beetle_model.gd is about 3.4 long) and its ball are scaled by this
const BALL_R := 2.3 * SIZE
const ROLL_SPEED := 2.4
const SQUASH_DAMAGE := 4.0
const SQUASH_SHOVE := 7.0
const SQUASH_CD := 1.5
const TRIP := Vector2(22.0, 38.0)    # how far from the pile it takes each ball
const SHAPE_TIME := 6.0
const BURY_TIME := 6.0
const BEARINGS_EVERY := Vector2(10.0, 18.0)
const BEARINGS_TIME := 1.6
const GIVE_UP := 40.0              # seconds on one trip before it settles for burying where it is

var model: BeetleModel
var ball: MeshInstance3D
var ball_body: AnimatableBody3D
var ball_pos := Vector3.ZERO
var ball_spin := Basis.IDENTITY
var ball_size := 1.0           # 0..1: grows while it is shaped, shrinks as it is buried
var squash_cd := 0.0
var heading := Vector3.FORWARD
var told := false
var holding := true            # has its ball (lets go when hurt, picks it up again after)
var job := Job.SHAPE
var job_t := 0.0
var trip_t := 0.0
var goal := Vector3.ZERO
var bearings_t := 12.0
var detour := 0.0              # > 0 while it is working round something, steering off to `detour_side`
var detour_side := 1.0
var pile: MeshInstance3D
var shape_spot := Vector3.ZERO   # where on the edge of the pile this ball is being shaped
static var ball_mesh: SphereMesh
static var ball_mat: ShaderMaterial
static var ball_shape: SphereShape3D

func _ready() -> void:
	max_health = 40.0
	body_radius = 1.4 * SIZE
	wander_speed = ROLL_SPEED
	wander_radius = 30.0
	diurnal = true
	flee_below = 1.0          # any hurt and it runs (without its ball)
	flee_speed = 6.0
	bar_height = 2.2
	super()
	resize(SIZE)
	heading = forward
	ball_size = 0.0
	begin_shape()

func loot_kind() -> String:
	return "fiber"

func build_model() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	model = BeetleModel.new()
	body_root.add_child(model)
	# A scarab: broader and rounder, all black with a faint sheen; legs black and spiny.
	model.metal_mat.albedo_color = Color(0.07, 0.065, 0.06)
	model.metal_mat.metallic = 0.1
	model.metal_mat.roughness = 0.55
	model.metal_mat.clearcoat = 0.15
	model.dark_mat.albedo_color = Color(0.05, 0.045, 0.04)
	model.leg_mat.albedo_color = Color(0.12, 0.1, 0.09)
	model.shell.scale = Vector3(1.3, 1.25, 0.82)
	model.scale = Vector3(1.0, 1.0, 0.92)
	# The ball: a rough sphere of packed dung and chewed grass. Solid, so it cannot be walked through.
	if ball_mesh == null:
		ball_mesh = SphereMesh.new()
		ball_mesh.radius = BALL_R
		ball_mesh.height = BALL_R * 2.0
		ball_mesh.radial_segments = 28
		ball_mesh.rings = 16
		var sh := Shader.new()
		sh.code = BALL_SHADER
		ball_mat = ShaderMaterial.new()
		ball_mat.shader = sh
		ball_shape = SphereShape3D.new()
		ball_shape.radius = BALL_R * 0.92
	ball = MeshInstance3D.new()
	ball.mesh = ball_mesh
	ball.material_override = ball_mat
	ball.top_level = true
	add_child(ball)
	ball_body = AnimatableBody3D.new()
	ball_body.top_level = true
	ball_body.collision_layer = 1
	ball_body.collision_mask = 0
	ball_body.set_meta("climbable", true)
	var cs := CollisionShape3D.new()
	cs.shape = ball_shape
	ball_body.add_child(cs)
	add_child(ball_body)
	# The dung pile at home: a low, lumpy heap, the same stuff as the ball.
	pile = MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 2.6 * SIZE
	pm.height = 1.6 * SIZE
	pm.radial_segments = 20
	pm.rings = 8
	pile.mesh = pm
	pile.material_override = ball_mat
	pile.top_level = true
	add_child(pile)

func on_hurt() -> void:
	holding = false

# A new spot to take the ball: some way from the pile, on dry, open ground.
func pick_goal() -> void:
	for k in 8:
		var a := randf() * TAU
		var p := home + Vector3(cos(a), 0, sin(a)) * randf_range(TRIP.x, TRIP.y)
		if water_depth_at(p.x, p.z) > 0.1:
			continue
		var mn := get_tree().current_scene as Main
		if mn != null and mn.content.near_obstacle(p.x, p.z, BALL_R + 1.0):
			continue
		goal = p
		return
	goal = home + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * TRIP.x

func think(delta: float, _to_ant: Vector3, _dist: float) -> void:
	squash_cd -= delta
	job_t += delta
	if not holding:
		# Back to its ball.
		var to_ball := ball_pos - global_position
		to_ball.y = 0.0
		if to_ball.length() < BALL_R + 1.8 * SIZE:
			holding = true
			heading = flat(goal - ball_pos)
		else:
			walk_toward(ball_pos, ROLL_SPEED * 1.3, delta)
		return
	match job:
		Job.SHAPE:
			# At the edge of the pile, patting a new ball together.
			ball_pos = shape_spot
			var stand := shape_spot + flat(shape_spot - home) * (1.15 * SIZE + BALL_R)
			var to_stand := stand - global_position
			to_stand.y = 0.0
			if to_stand.length() > 0.8:
				walk_toward(stand, ROLL_SPEED * 1.2, delta)
				job_t = 0.0
				return
			face(shape_spot - global_position)
			ball_size = minf(1.0, job_t / SHAPE_TIME)
			if job_t >= SHAPE_TIME:
				pick_goal()
				heading = flat(goal - home)
				start(Job.ROLL)
				trip_t = 0.0
		Job.ROLL:
			trip_t += delta
			bearings_t -= delta
			var to_goal := goal - ball_pos
			to_goal.y = 0.0
			if to_goal.length() < 1.5 or trip_t > GIVE_UP:
				start(Job.BURY)
				return
			if bearings_t <= 0.0:
				bearings_t = randf_range(BEARINGS_EVERY.x, BEARINGS_EVERY.y)
				start(Job.BEARINGS)
				return
			steer(to_goal.normalized(), delta)
			# The ball leads: it rolls along the heading unless something is in the way, and the beetle keeps
			# right behind it (so the ball never swings sideways round the beetle into a rock).
			if not ball_blocked(heading):
				var step := heading * ROLL_SPEED * delta
				ball_pos += Vector3(step.x, 0.0, step.z)
				var axis := Vector3.UP.cross(heading)
				ball_spin = (Basis(axis, step.length() / BALL_R) * ball_spin).orthonormalized()
				moving = true
			var behind := ball_pos - heading * (1.15 * SIZE + BALL_R)
			global_position.x = lerpf(global_position.x, behind.x, minf(1.0, 10.0 * delta))
			global_position.z = lerpf(global_position.z, behind.z, minf(1.0, 10.0 * delta))
			face(heading)
			squash()
		Job.BEARINGS:
			# Up on top of the ball for a moment, turning, to check its line (it steers by the sun).
			if job_t >= BEARINGS_TIME:
				start(Job.ROLL)
		Job.BURY:
			# Digs in under the ball, which sinks into the ground with it.
			ball_size = 1.0
			if job_t >= BURY_TIME:
				ball_size = 0.0
				start(Job.BACK)
		Job.BACK:
			var to_home := home - global_position
			to_home.y = 0.0
			if to_home.length() < 2.5 * SIZE + 1.0:
				ball_size = 0.0
				begin_shape()
			else:
				wander_speed = ROLL_SPEED * 1.4
				walk_toward(home, ROLL_SPEED * 1.4, delta)

func begin_shape() -> void:
	var a := randf() * TAU
	shape_spot = home + Vector3(cos(a), 0, sin(a)) * (2.2 * SIZE + BALL_R)
	ball_pos = shape_spot
	start(Job.SHAPE)

# The beetle's own look-ahead rays (crawler.gd) must not see its ball as something in the way.
func cast(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	var ex: Array = []
	if ant != null:
		ex.append(ant.get_rid())
	if ball_body != null:
		ex.append(ball_body.get_rid())
	q.exclude = ex
	return space().intersect_ray(q)

func start(j: Job) -> void:
	job = j
	job_t = 0.0

static func flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length() > 0.001 else Vector3.FORWARD

# Heads for the goal, but when the ball would run into something it turns aside and keeps to that side until
# the way toward the goal is clear again.
func steer(want: Vector3, delta: float) -> void:
	if detour > 0.0:
		detour -= delta
		if not ball_blocked(want):
			detour = 0.0
	if detour <= 0.0:
		if ball_blocked(want):
			# Which side is clear? Try turning further and further each way.
			for step in [0.5, 0.9, 1.3, 1.8]:
				var l := want.rotated(Vector3.UP, step)
				var r := want.rotated(Vector3.UP, -step)
				var lok := not ball_blocked(l)
				var rok := not ball_blocked(r)
				if lok or rok:
					detour_side = 1.0 if (lok and (not rok or randf() < 0.5)) else -1.0
					detour = 2.5
					heading = l if detour_side > 0.0 else r
					return
			heading = -want   # boxed in: back off
			detour = 1.5
			detour_side = 1.0
			return
		heading = heading.slerp(want, minf(1.0, 2.0 * delta)).normalized()
	else:
		# Keep working round it: hug the obstacle on the chosen side.
		var side := want.rotated(Vector3.UP, 0.9 * detour_side)
		if ball_blocked(heading):
			heading = heading.rotated(Vector3.UP, 0.6 * detour_side)
		elif not ball_blocked(side):
			heading = heading.slerp(side, minf(1.0, 2.0 * delta)).normalized()

# Would the ball run into something solid going this way? Rays from the ball at two heights and both sides,
# a bit beyond its edge; the ground itself only counts if it rises steeply. Also the registered obstacles
# (rocks, trunks, mounds) and deep water.
func ball_blocked(dir: Vector3) -> bool:
	var look := BALL_R + 1.2
	var next := ball_pos + dir * look
	var mn := get_tree().current_scene as Main
	if mn != null and mn.content.near_obstacle(next.x, next.z, BALL_R * 0.6):
		return true
	if water_depth_at(next.x, next.z) > 0.15:
		return true
	var side := dir.cross(Vector3.UP).normalized()
	var ex: Array = [ball_body.get_rid()]
	if ant != null:
		ex.append(ant.get_rid())
	for h in [0.35, 0.9]:
		for o in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var from := ball_pos + Vector3(0, (h - 0.5) * BALL_R, 0) + side * float(o) * BALL_R
			var q := PhysicsRayQueryParameters3D.create(from, from + dir * look)
			q.collision_mask = 1
			q.exclude = ex
			var hit := space().intersect_ray(q)
			if not hit.is_empty() and (hit["normal"] as Vector3).y < 0.6:
				return true
	return false

func _physics_process(delta: float) -> void:
	super(delta)
	if dead:
		ball.visible = false
		ball_body.process_mode = Node.PROCESS_MODE_DISABLED
		return
	update_ball(delta)

# The ball sits ahead of the beetle in the way it is going, on the ground, rolling as it moves.
func update_ball(_delta: float) -> void:
	var r := BALL_R * maxf(ball_size, 0.05)
	var sink := 0.0
	if job == Job.BURY:
		sink = smoothstep(0.0, BURY_TIME, job_t) * BALL_R * 2.3
	if ground_at.is_valid():
		ball_pos.y = float(ground_at.call(ball_pos.x, ball_pos.z)) + r - 0.15 - sink
	var shown := ball_size > 0.02 and sink < BALL_R * 2.2
	ball.visible = shown
	ball.global_transform = Transform3D(ball_spin.scaled(Vector3.ONE * maxf(ball_size, 0.05)), ball_pos)
	ball_body.global_transform = Transform3D(Basis.IDENTITY, ball_pos if (shown and ball_size > 0.6) else ball_pos + Vector3(0, -50, 0))
	if ground_at.is_valid():
		pile.global_transform = Transform3D(Basis.IDENTITY, Vector3(home.x, float(ground_at.call(home.x, home.z)) - 0.1, home.z))

# Under the ball: flattened and shoved aside.
func squash() -> void:
	if squash_cd > 0.0 or ant == null or not moving:
		return
	var off := ant.global_position - ball_pos
	if off.length() > BALL_R + 0.3 or flat(off).dot(heading) < 0.0:
		return   # only in front of the ball as it rolls
	squash_cd = SQUASH_CD
	ant.take_damage(SQUASH_DAMAGE)
	var side := Vector3(off.x, 0.0, off.z)
	if side.length() < 0.1:
		side = forward.cross(Vector3.UP)
	ant.velocity += side.normalized() * SQUASH_SHOVE
	ant.knock_up(3.0)
	if not told:
		told = true
		var mn := get_tree().current_scene as Main
		if mn != null:
			mn.show_message("Flattened by a dung ball! The beetle doesn't even know you're there. Keep out of its way.")

func animate(delta: float) -> void:
	var speed := ROLL_SPEED if moving else 0.0
	if job == Job.SHAPE or job == Job.BURY:
		speed = ROLL_SPEED * 0.6   # busy legs: patting the ball together, or digging
	model.animate(delta, speed)
	var rolling := holding and (job == Job.ROLL or job == Job.BEARINGS)
	# Rolling, it faces away from the ball, head down and back end raised, walking backwards.
	var target_yaw := PI if rolling else 0.0
	var tilt := -0.45 if rolling else 0.0
	var lift := 0.25 * SIZE if rolling else 0.0
	if job == Job.BEARINGS and holding:
		# Up on top of the ball, turning slowly round.
		target_yaw = job_t * 2.5
		tilt = 0.0
		lift = BALL_R * 2.0
		body_root.position.z = lerpf(body_root.position.z, -(1.15 * SIZE + BALL_R), minf(1.0, 6.0 * delta))
	else:
		body_root.position.z = lerpf(body_root.position.z, 0.0, minf(1.0, 6.0 * delta))
	if job == Job.BURY:
		lift = -smoothstep(0.0, BURY_TIME, job_t) * 1.2   # going down with it
	body_root.rotation.y = lerp_angle(body_root.rotation.y, target_yaw, minf(1.0, 6.0 * delta))
	body_root.rotation.x = lerpf(body_root.rotation.x, tilt, minf(1.0, 5.0 * delta))
	body_root.position.y = lerpf(body_root.position.y, lift, minf(1.0, 5.0 * delta))

const BALL_SHADER := """
shader_type spatial;
const float BALL_K = 0.6;
// Packed dung rolled into a ball: dark brown, lumpy, full of chewed grass fibres, dusted with soil where it has
// rolled. The pattern is in the ball's own space, so it turns with it.
varying vec3 lp;

float h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
vec2 fibre(vec3 p, vec3 n, float freq, float seed) {
	vec3 q = p * freq + seed * 13.1;
	vec3 c = floor(q);
	vec3 f = fract(q) - 0.5;
	vec3 dir = vec3(cos(h31(c + seed) * 6.283), h31(c + seed + 5.7) - 0.5, sin(h31(c + seed) * 6.283));
	dir = normalize(dir - n * dot(dir, n) + vec3(0.0001));
	vec3 l = f - (vec3(h31(c + 2.3), h31(c + 4.1), h31(c + 8.9)) - 0.5) * 0.35;
	float along = dot(l, dir);
	float dist = length(l - dir * along);
	return vec2(smoothstep(0.08, 0.03, dist) * smoothstep(0.6, 0.35, abs(along)), h31(c + seed + 9.1));
}

void vertex() {
	// Lumpy, not a perfect sphere.
	float lump = vn(VERTEX / BALL_K * 1.4) * 0.6 + vn(VERTEX / BALL_K * 3.5) * 0.4;
	lp = VERTEX / BALL_K;   // the pattern laid out at the ball's modelled size
	VERTEX += NORMAL * (lump - 0.5) * 0.35 * BALL_K;
}

void fragment() {
	vec3 n = normalize(lp);
	vec3 col = mix(vec3(0.2, 0.15, 0.09), vec3(0.3, 0.23, 0.13), vn(lp * 1.8));
	float h = vn(lp * 6.0) * 0.5;
	for (int k = 0; k < 6; k++) {
		vec2 fb = fibre(lp, n, 2.5 + float(k) * 0.6, float(k) * 2.3);
		col = mix(col, mix(vec3(0.42, 0.36, 0.2), vec3(0.58, 0.5, 0.3), fb.y), fb.x * 0.85);
		h = max(h, fb.x * 0.7);
	}
	// Soil picked up as it rolled.
	col = mix(col, vec3(0.5, 0.4, 0.26), smoothstep(0.55, 0.8, vn(lp * 2.6 + 7.0)) * 0.5);
	ALBEDO = pow(col, vec3(2.2));
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(abs(det) * NORMAL - 0.3 * grad);
	}
}
"""
