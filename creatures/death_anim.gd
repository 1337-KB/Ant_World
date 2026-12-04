extends RefCounted

# How a creature with legs dies (crawler.gd and spider.gd call step() every frame once it is dead).
# Modelled on how a real insect goes down, instead of a stiff cartoon flip and a shrink:
#
#   0.00 - 0.20  The blow lands: it shudders, its legs buckle and the body sags toward the ground.
#   0.20 - 0.75  It topples over sideways, away from whoever killed it, slowly at first and then
#                faster, like something falling under its own weight, rolling about the edge it tips on.
#   0.75 - 1.40  It lands on its back with a dull bump of dust, rocks a couple of times and settles.
#   1.40 - 3.40  It lies there. The legs fold in over the belly, with a few last twitches that fade.
#   3.40 - 4.40  It fades away into the ground (sinking a little as it goes), instead of shrinking.
#
# The legs are posed with each model's own leg solver, so they bend at the knees like real legs.

const SHUDDER := 0.2
const TOPPLE := 0.75
const SETTLE := 1.4
const FADE_START := 3.4
const FADE_TIME := 1.0

# Call once, when it dies: picks which way it falls and gathers the meshes to fade.
static func start(c: Node3D, attacker_pos: Vector3) -> void:
	var right := c.global_transform.basis.x
	var away := c.global_position - attacker_pos
	var side := 1.0 if right.dot(away) >= 0.0 else -1.0
	c.set_meta("death_side", side)
	c.set_meta("death_seed", randf() * 100.0)
	c.set_meta("death_bumped", false)
	var meshes: Array = []
	var br: Node3D = c.get("body_root")
	if br != null:
		collect(br, meshes)
	c.set_meta("death_meshes", meshes)
	# The body's extent (model units), so it rolls on its real edge and ends lying on its real back.
	var lo := Vector3(-0.5, 0.0, -0.5)
	var hi := Vector3(0.5, 0.6, 0.5)
	if br != null and not meshes.is_empty():
		var inv := br.global_transform.affine_inverse()
		var first := true
		for mi: GeometryInstance3D in meshes:
			var box: AABB = (inv * mi.global_transform) * mi.get_aabb()
			if first:
				lo = box.position
				hi = box.end
				first = false
			else:
				lo = lo.min(box.position)
				hi = hi.max(box.end)
	c.set_meta("death_lo", lo)
	c.set_meta("death_hi", hi)

static func collect(n: Node, out: Array) -> void:
	if n is GeometryInstance3D:
		out.append(n)
	for ch in n.get_children():
		collect(ch, out)

# One frame of dying, t seconds after death. Returns true when it is gone and can be freed.
static func step(c: Node3D, t: float) -> bool:
	var br: Node3D = c.get("body_root")
	var size: float = c.get("size")
	var side: float = c.get_meta("death_side", 1.0)
	var sd: float = c.get_meta("death_seed", 0.0)
	if br == null:
		return t > FADE_START
	# ---- The roll onto its back ----
	var roll := 0.0       # 0 upright, PI on its back
	var sag := 0.0        # how far the legs have given way
	var shake := 0.0
	if t < SHUDDER:
		var k := t / SHUDDER
		sag = smoothstep(0.0, 1.0, k)
		shake = sin(t * 70.0) * (1.0 - k) * 0.06
		roll = 0.12 * k
	elif t < TOPPLE:
		var k := (t - SHUDDER) / (TOPPLE - SHUDDER)
		sag = 1.0
		roll = 0.12 + (PI - 0.12) * k * k   # falling: slow, then faster
	else:
		sag = 1.0
		var k := t - TOPPLE
		# Rocking on its back: a damped wobble about the resting angle.
		roll = PI + 0.32 * exp(-k * 5.5) * sin(k * 16.0) * -1.0
		if not bool(c.get_meta("death_bumped", false)):
			c.set_meta("death_bumped", true)
			if c.is_inside_tree():
				Effects.dust(c.get_parent(), c.global_position + c.global_transform.basis.x * side * 0.6 * size, 0.45 * size)
	# Roll about the edge it tips over: each frame it is lifted just enough that its lowest point stays on
	# the ground, so it falls onto its side and then its back rather than spinning in place.
	var lo: Vector3 = c.get_meta("death_lo", Vector3(-0.5, 0.0, -0.5))
	var hi: Vector3 = c.get_meta("death_hi", Vector3(0.5, 0.6, 0.5))
	var hw := maxf(absf(lo.x), absf(hi.x)) * 0.5   # the legs fold in, so it rolls on its body, not its leg tips
	var phi := -side * roll
	var low := INF
	for cx in [-hw, hw]:
		for cy in [lo.y, hi.y]:
			low = minf(low, cx * sin(phi) + cy * cos(phi))
	var lift := lo.y - low
	var bump := 0.0
	if t >= TOPPLE:
		var k := t - TOPPLE
		bump = absf(sin(k * 16.0)) * exp(-k * 7.0) * 0.08 * (hi.y - lo.y)   # a small bounce as it lands
	var x := side * hw * (1.0 - cos(roll)) * 0.5
	var y := -0.1 * sag * (hi.y - lo.y) * (1.0 - roll / PI) + lift + bump
	var fade := clampf((t - FADE_START) / FADE_TIME, 0.0, 1.0)
	y -= 0.3 * (hi.y - lo.y) * fade * fade   # sinks a little as it fades
	br.rotation = Vector3(shake, br.rotation.y, -side * roll)
	br.position = Vector3(x, y, 0.0) * size
	# ---- The legs ----
	var curl := smoothstep(0.0, 1.0, clampf(t / 1.6, 0.0, 1.0))
	var twitch := 0.0
	if t > 1.0 and t < FADE_START:
		twitch = exp(-(t - 1.0) * 1.1)
	pose_legs(c, curl, twitch, t, sd)
	# ---- Fading away ----
	if fade > 0.0:
		for mi in c.get_meta("death_meshes", []):
			if is_instance_valid(mi):
				(mi as GeometryInstance3D).transparency = fade
				if fade > 0.3:
					# A fading body still casts a full shadow, which looks like a hole in the ground: drop it.
					(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return t >= FADE_START + FADE_TIME

# Folds every leg in under the body (curl 0 to 1), with twitches that come in short bursts.
static func pose_legs(c: Node, curl: float, twitch: float, t: float, sd: float) -> void:
	var model = c.get("model")
	if model == null:
		model = c.get("kit")
	if model == null or not ("legs" in model):
		return
	var legs: Array = model.legs
	var i := 0
	for leg: Dictionary in legs:
		var hip: Vector3 = leg["hip"]
		var rest: Vector3 = leg["rest"]
		var reach := hip.distance_to(rest)
		var folded := Vector3(hip.x * 0.35, hip.y - reach * 0.3, hip.z + (rest.z - hip.z) * 0.25)
		var foot := rest.lerp(folded, curl)
		if twitch > 0.0:
			# Bursts: each leg kicks now and then, not all together.
			var burst := maxf(0.0, sin(t * 3.1 + float(i) * 1.7 + sd))
			burst = burst * burst * burst
			foot += Vector3(sin(t * 31.0 + float(i)) * 0.5, cos(t * 27.0 + float(i) * 2.3), 0.3 * sin(t * 23.0 + float(i))) * reach * 0.22 * twitch * burst
		leg["foot"] = foot
		if model.has_method("solve_leg"):
			model.solve_leg(leg, foot)
		elif leg.has("upper"):
			BugParts.solve(leg, foot)
		i += 1
