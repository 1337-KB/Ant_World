class_name GroundPose
extends RefCounted

# How a walking animal's body sits on the ground and carries its weight, for every walker (crawler.gd, spider.gd).
# The body is turned and lifted on a pivot (`tilt`) between the animal and its model, so this is only the look: where
# it walks and what it collides with are unchanged.
#
# Two parts:
#   - The ground pose. Its body follows the plane its feet stand on, not the one spot under its middle: a pebble under
#     its belly no longer tips it over, and going up a step or over the lip of a tunnel it pitches up gradually as its
#     front feet climb, rises with them, and settles as its back feet follow. Four points round its footprint (at its
#     legs' reach) give the plane. A heavy animal keeps nearer the lie of the land and lets its legs take the bump.
#   - Weight. Springs on the body: it rocks back as it sets off and dips forward as it stops, swings out in a turn,
#     jerks away from a blow and squashes when it lands from a fall. Bigger animals spring slower and heavier.
#
# Only near you (NEAR); farther off the body sits plain.

const NEAR := 40.0
const POSE_RATE := 9.0

var tilt: Node3D
var springs := true             # false for an animal whose model has its own (beetle_model.gd)
var pose_n := Vector3.UP        # the plane under its feet (world), eased
var pose_base := Vector3.UP     # the lie of the land, eased slowly: what a heavy body keeps to over a bump
var pose_lift := 0.0
var plane_goal := Vector3.UP
var lift_goal := 0.0
var on_ground := 0.0            # 1 on the ground, easing to 0 while it climbs or swims (the pose fades out)
var tick := 0
# Springs: x is the value, y its speed.
var pitch := Vector2.ZERO
var roll := Vector2.ZERO
var bob := Vector2.ZERO
var squash := Vector2.ZERO
var last_pos := Vector3.INF
var last_fwd := Vector3.ZERO
var last_spd := 0.0
var accel_s := 0.0
var turn_s := 0.0

static func spring(s: Vector2, target: float, k: float, damp: float, delta: float) -> Vector2:
	var v := s.y + ((target - s.x) * k - s.y * damp) * delta
	return Vector2(s.x + v * delta, v)

func near(c: Creature, at: Vector3) -> bool:
	var a: Node3D = c.ant
	return a == null or not is_instance_valid(a) or at.distance_squared_to(a.global_position) < NEAR * NEAR

# Its body hung under the pivot (made on first use; a new body, as when the beetle becomes the Keeper, is moved too).
func pivot(c: Creature, body_root: Node3D) -> bool:
	if body_root == null or not is_instance_valid(body_root):
		return false
	if tilt == null or not is_instance_valid(tilt):
		tilt = Node3D.new()
		tilt.name = "Tilt"
		c.add_child(tilt)
	if body_root.get_parent() != tilt:
		body_root.reparent(tilt, false)
	return true

# Standing on the ground at `at` (where its body rests), the surface there facing `centre_n`.
func ground(c: Creature, body_root: Node3D, at: Vector3, centre_n: Vector3, delta: float) -> void:
	if not pivot(c, body_root):
		return
	on_ground = minf(1.0, on_ground + delta * 4.0)
	var is_near := near(c, at)
	if not is_near or bool(c.get("dead")) or not FootGround.enabled:
		plane_goal = centre_n
		pose_base = centre_n
		lift_goal = 0.0
	else:
		tick += 1
		if tick % 2 == 0:
			footprint(c, at, centre_n)
	apply(c, delta, is_near)

# Climbing a trunk, swimming, in the air: the ground pose fades out; its weight still swings.
func relax(c: Creature, body_root: Node3D, delta: float) -> void:
	if not pivot(c, body_root):
		return
	on_ground = maxf(0.0, on_ground - delta * 4.0)
	plane_goal = c.global_transform.basis.y.normalized()
	pose_base = plane_goal
	lift_goal = 0.0
	apply(c, delta, near(c, c.global_position))

# A hard landing from a fall, or a slam: it squashes down, then springs back up. `k` about 1 for a heavy one.
func impact(k: float) -> void:
	squash.y += 3.0 * k
	bob.y -= 1.0 * k

# Hit: `away` is the way the blow pushes it (world), `k` how hard (about 1 for a heavy hit).
func recoil(c: Creature, away: Vector3, k: float) -> void:
	if not springs:
		return
	var local := c.global_transform.basis.orthonormalized().inverse() * away
	pitch.y += local.z * 3.0 * k    # hit in the face (pushed back, +z): the head goes up
	roll.y += -local.x * 3.0 * k    # pushed to its left: it leans over to its left
	squash.y += 1.2 * k

func apply(c: Creature, delta: float, is_near: bool) -> void:
	var size := maxf(c.size, 0.3)
	var heavy := clampf((size - 1.0) / 1.6, 0.0, 1.0)
	var k := minf(1.0, POSE_RATE * lerpf(1.0, 0.55, heavy) * delta)
	pose_base = Creature.safe_up(pose_base, plane_goal, minf(1.0, 1.5 * delta))
	var goal := pose_base.lerp(plane_goal, lerpf(0.9, 0.45, heavy)).normalized()
	pose_n = Creature.safe_up(pose_n, goal, k)
	pose_lift = lerpf(pose_lift, lift_goal, minf(1.0, POSE_RATE * delta))
	var inv := c.global_transform.basis.orthonormalized().inverse()
	var local_n := (inv * pose_n).normalized()
	if local_n.y < 0.3:
		local_n = Vector3.UP
	# (lerp, not slerp: slerp insists on exactly unit vectors and complains at the slightest rounding)
	local_n = Vector3.UP.lerp(local_n, on_ground).normalized()
	if not local_n.is_finite():
		local_n = Vector3.UP
	var axis := Vector3.UP.cross(local_n)
	var turn := Basis.IDENTITY
	if axis.length() > 0.0001:
		turn = Basis(axis.normalized(), Vector3.UP.angle_to(local_n))
	var xf := Transform3D(turn, Vector3(0.0, pose_lift * on_ground / maxf(c.scale.y, 0.01), 0.0))
	if springs and is_near and delta > 0.0:
		xf = xf * weight(c, delta, size)
	elif not is_near:
		last_pos = Vector3.INF
	tilt.transform = xf

# The springs, driven by how it is moving: speeding up, braking and turning (measured here, from its own motion).
func weight(c: Creature, delta: float, size: float) -> Transform3D:
	var pos := c.global_position
	var fwd := -c.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	if last_pos == Vector3.INF:
		last_pos = pos
		last_fwd = fwd
	var spd := (pos - last_pos).dot(fwd) / delta / size   # in body lengths, so a big one is not thrown about more
	spd = clampf(spd, -12.0, 12.0)
	var accel := (spd - last_spd) / delta
	var turn := last_fwd.signed_angle_to(fwd, Vector3.UP) / delta
	last_pos = pos
	last_fwd = fwd
	last_spd = spd
	# Smoothed a little: a step-by-step position is jerky, the body should not shiver with it.
	accel_s = lerpf(accel_s, clampf(accel, -40.0, 40.0), minf(1.0, 12.0 * delta))
	turn_s = lerpf(turn_s, clampf(turn, -6.0, 6.0), minf(1.0, 12.0 * delta))
	var stiff := 55.0 / sqrt(size)    # bigger: slower, heavier swings
	var damp := 8.0 / pow(size, 0.25)
	var drive := clampf(absf(spd) / 2.0, 0.0, 1.0)
	pitch = spring(pitch, clampf(accel_s * 0.012, -0.12, 0.12), stiff, damp, delta)
	roll = spring(roll, clampf(-turn_s * 0.06 * maxf(drive, 0.3), -0.13, 0.13), stiff, damp, delta)
	bob = spring(bob, 0.0, stiff, damp, delta)
	squash = spring(squash, 0.0, stiff * 1.4, damp * 1.1, delta)
	var s := clampf(squash.x, -0.2, 0.25)
	var b := Basis.from_euler(Vector3(clampf(pitch.x, -0.35, 0.35), 0.0, clampf(roll.x, -0.35, 0.35))) \
		* Basis.from_scale(Vector3(1.0 + 0.4 * s, 1.0 - s, 1.0 + 0.4 * s))
	return Transform3D(b, Vector3(0.0, clampf(bob.x, -0.3, 0.3) - 0.25 * maxf(s, 0.0), 0.0))

func footprint(c: Creature, at: Vector3, centre_n: Vector3) -> void:
	var size := c.size
	var up := c.up
	var r := maxf(c.body_radius * size, 0.3)
	var f := c.forward - up * c.forward.dot(up)
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	var side := f.cross(up).normalized()
	var reach_up := up * (0.8 * maxf(size, 0.6) + 0.4)
	var reach_down := up * (1.2 * maxf(size, 0.6) + 0.5)
	var pts := []
	for off: Vector3 in [f * r * 0.8, -f * r * 0.8, -side * r * 0.6, side * r * 0.6]:
		var hit: Dictionary = c.call("cast", at + off + reach_up, at + off - reach_down)
		if hit.is_empty() or (hit["normal"] as Vector3).dot(up) < 0.25 or c.body_depth(hit["position"]) > Creature.IN_EARTH:
			pts.append(null)
		else:
			pts.append(hit["position"])
	var n := centre_n
	var lift := 0.0
	if pts[0] != null and pts[1] != null and pts[2] != null and pts[3] != null:
		var fit: Vector3 = (pts[0] - pts[1]).cross(pts[2] - pts[3])
		if fit.length() > 0.0001:
			fit = fit.normalized()
			if fit.dot(up) < 0.0:
				fit = -fit
			n = fit.lerp(centre_n, 0.2).normalized()
		var mid: Vector3 = (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
		lift = (mid - at).dot(up)
	elif pts[0] != null and pts[1] != null:
		# Only front and back found (a narrow ledge, a log): pitch with them, keep the roll from the middle.
		var along: Vector3 = (pts[0] - pts[1]).normalized()
		var fit2 := centre_n - along * centre_n.dot(along)
		if fit2.length() > 0.1:
			n = fit2.normalized()
		lift = (((pts[0] + pts[1]) * 0.5) - at).dot(up)
	if n.dot(up) < 0.5:
		n = centre_n   # never a lean the legs could not hold
	plane_goal = n
	# Raised with its feet onto a stone under its legs; let down a little over a bump under its belly (more than that
	# and its legs reach down instead, foot_ground.gd).
	lift_goal = clampf(lift, -0.15 * maxf(size, 0.5), 0.35 * maxf(size, 0.5))
