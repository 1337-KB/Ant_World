class_name OakTree
extends RefCounted

# A broadleaf tree modelled on a mature oak: a short thick trunk that flares into buttress roots,
# into a few heavy boughs that bend outward and up, thinner limbs and twigs, and a crown made of
# many separate leaf clumps (lighter on top where the sun hits, darker underneath) instead of a few
# big balls. The wood is one merged mesh with plain dark brown bark and
# the leaves are another, which sways in the wind. Two draw calls per tree.

# Bark: the colour still comes from the vertices, but a shader cuts deep vertical furrows and ridges into it,
# with a finer crackle on top, darker in the grooves, a soft bump for the light to catch, and a little moss
# near the ground. The pattern is 3D noise stretched along the up axis, so a trunk gets long vertical
# plates with no seams.
static var bark_mat: ShaderMaterial

const BARK_SHADER = """
shader_type spatial;

varying vec3 lp;

float h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

// The height of the bark at a point, 0 in a groove to 1 on a ridge.
float bark_h(vec3 p) {
	// Long ridges: stretched along y, and wobbled so they wander instead of running ruler-straight.
	float wob = vnoise(vec3(p.x * 0.6, p.y * 0.08, p.z * 0.6)) * 0.7;
	float n = vnoise(vec3((p.x + wob) * 2.2, p.y * 0.06, (p.z + wob) * 2.2));
	float ridge = 1.0 - abs(n * 2.0 - 1.0);            // 1 along the crest, falling away both sides
	ridge = smoothstep(0.5, 0.9, ridge);
	// Cross cracks that break the ridges into plates.
	float c = vnoise(vec3(p.x * 1.2, p.y * 0.9, p.z * 1.2));
	float crack = smoothstep(0.0, 0.08, abs(c - 0.5));
	// A finer crackle.
	float f = vnoise(p * vec3(6.0, 0.7, 6.0));
	return clamp(ridge * (0.8 + 0.2 * crack) * (0.85 + 0.2 * f), 0.0, 1.0);
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float h = bark_h(lp);
	float moss_n = vnoise(lp * vec3(1.5, 0.6, 1.5));
	vec3 col = COLOR.rgb;
	col *= mix(0.66, 0.84, h);                                   // dark grooves, lighter ridge tops
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(vec3(lum), col, 1.35);   // keep the brown rich
	float low = 1.0 - smoothstep(0.2, 1.6, lp.y);
	col = mix(col, vec3(0.16, 0.26, 0.09), low * smoothstep(0.5, 0.75, moss_n) * 0.4 * (0.3 + 0.7 * h));
	ALBEDO = col;
	ROUGHNESS = 0.95;
	// A soft bump from the height, fading out with distance so far trunks do not shimmer.
	float bump = 0.4 * (1.0 - smoothstep(18.0, 55.0, length(VERTEX)));
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	float hx = dFdx(h);
	float hy = dFdy(h);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (hx * r1 + hy * r2);
		NORMAL = normalize(abs(det) * NORMAL - bump * grad);
	}
}
"""

static func bark_material() -> ShaderMaterial:
	if bark_mat == null:
		var shader := Shader.new()
		shader.code = BARK_SHADER
		bark_mat = ShaderMaterial.new()
		bark_mat.shader = shader
	return bark_mat

# While a tree is being built, limbs added to this wood mesh also get collision on this body.
static var shape_list: Array = []
static var shape_on := false
static var shape_wood: Flora.Builder
static var shape_min_r := 0.5

static func start_shapes(list: Array, wood: Flora.Builder, min_r: float) -> void:
	shape_list = list
	shape_on = true
	shape_wood = wood
	shape_min_r = min_r

static func end_shapes() -> void:
	shape_on = false
	shape_wood = null

# A tapered round segment from a to b, added to the wood mesh.
static func limb(b: Flora.Builder, a: Vector3, to: Vector3, r0: float, r1: float, color: Color, seg: int = 8) -> void:
	var d := to - a
	var len := d.length()
	if len < 0.01:
		return
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0
	cm.top_radius = r1
	cm.height = len
	cm.radial_segments = seg
	cm.rings = 1
	var dir := d / len
	var q := Quaternion(Vector3.UP, dir) if dir.dot(Vector3.UP) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	b.add(cm, Transform3D(Basis(q), (a + to) * 0.5), color)
	# Limbs thicker than shape_min_r are solid, so the ant can stand and walk on them. Only the thinnest twigs are not, to keep physics cheap.
	if shape_on and b == shape_wood and maxf(r0, r1) >= shape_min_r:
		var sh := CylinderShape3D.new()
		sh.radius = maxf((r0 + r1) * 0.5 * 1.05, 0.3)   # thin branches get a slightly fatter collider so you cannot slip through
		sh.height = len
		shape_list.append([sh, Transform3D(Basis(q), (a + to) * 0.5)])

# A small bunch of leaf lumps around `p`. The outer shell of the crown catches the light and is
# yellow-green; the inside is dark, as in a real oak seen against the sky.
static func clump(lb: Flora.Builder, p: Vector3, size: float, rng: RandomNumberGenerator, ctx: Dictionary) -> void:
	var cy: float = ctx["cy"]
	var hr: float = ctx["R"]
	var vr: float = ctx["Ry"]
	var low: float = ctx["low"]
	var high: float = ctx["high"]
	var out := clampf(Vector3(p.x / hr, (p.y - cy) / vr, p.z / hr).length(), 0.0, 1.2) / 1.2
	var top := clampf((p.y - low) / maxf(1.0, high - low), 0.0, 1.0)
	# Leaf cards: a few dark ones deep inside so no sky shows through, then lighter ones around them. Each card
	# is lit as if it were part of one big ball (its normal points away from the middle of the crown).
	var centre := Vector3(0, cy, 0)
	for i in 2:
		var cp := p + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.4, 0.4)) * size
		var dark := Color(0.04, 0.09, 0.03).lerp(Color(0.10, 0.18, 0.05), clampf(out * 0.5, 0.0, 1.0))
		lb.add_card(cp, size * rng.randf_range(2.2, 2.8), dark, ((cp - centre).normalized() + Vector3.UP * 0.2).normalized())
	for i in 5:
		var off := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.5, 0.9), rng.randf_range(-1.0, 1.0)) * size * 0.8
		var pos := p + off
		var lit := clampf(out * 0.65 + top * 0.35 + rng.randf_range(-0.15, 0.15), 0.0, 1.0)
		var col := Color(0.07, 0.14, 0.05).lerp(Color(0.30, 0.46, 0.12), lit * lit + 0.1)
		if rng.randf() < 0.1:
			col = col.lerp(Color(0.6, 0.5, 0.12), 0.55)   # the odd golden patch
		var nrm := ((pos - centre).normalized() + Vector3.UP * 0.25).normalized()
		lb.add_card(pos, size * rng.randf_range(1.9, 2.7), col, nrm)

# Grow one limb and, recursively, everything that forks off it. Each level is shorter and thinner,
# forks into two or three, and is pulled back inside the crown's egg shape so the outline stays
# a round dome like the real tree. The finest limbs end in leaf clumps.
static func grow(wb: Flora.Builder, lb: Flora.Builder, rng: RandomNumberGenerator, start: Vector3, dir: Vector3, length: float, radius: float, depth: int, ctx: Dictionary) -> void:
	var cy: float = ctx["cy"]
	var hr: float = ctx["R"]
	var vr: float = ctx["Ry"]
	var max_depth: int = ctx["depth"]
	var bark_c: Color = ctx["bark"]
	var d := dir
	var tip := start + d * length
	# Keep the tip inside the crown: if it would leave the egg, bend the limb back toward the centre.
	var e := Vector3(tip.x / hr, (tip.y - cy) / vr, tip.z / hr).length()
	if e > 1.0:
		var inward := (Vector3(0, cy, 0) - start).normalized()
		d = d.lerp(inward, clampf((e - 1.0) * 1.2 + 0.25, 0.0, 0.85)).normalized()
		tip = start + d * length * clampf(1.0 / e, 0.5, 1.0)
	var end_r := radius * 0.62
	limb(wb, start, tip, radius, end_r, bark_c, 8 if depth == 0 else (6 if depth == 1 else 4))
	if depth >= max_depth:
		clump(lb, tip + Vector3(0, 0.6, 0), rng.randf_range(2.0, 3.4), rng, ctx)
		return
	if depth >= 2:
		# Leaves along the limb, but only out in the shell of the crown, so the branches show inside it.
		var mid := start.lerp(tip, 0.55)
		if Vector3(mid.x / hr, (mid.y - cy) / vr, mid.z / hr).length() > 0.62:
			clump(lb, mid, rng.randf_range(1.8, 2.8), rng, ctx)
	var kids := 3 if rng.randf() < 0.4 else 2
	var around := rng.randf() * TAU
	for k in kids:
		var axis := d.cross(Vector3.UP)
		if axis.length() < 0.05:
			axis = Vector3.RIGHT
		axis = axis.normalized().rotated(d, around + TAU * float(k) / float(kids) + rng.randf_range(-0.4, 0.4))
		var cd := d.rotated(axis, rng.randf_range(0.45, 0.85))
		cd.y = maxf(cd.y, 0.05 if depth < 2 else -0.25)   # young limbs rise; the outer twigs may droop a little
		cd = cd.normalized()
		grow(wb, lb, rng, tip, cd, length * rng.randf_range(0.7, 0.88), end_r * 0.95, depth + 1, ctx)

# One oak variant: the meshes and collision, built once and then shared by many trees (see Trees.place).
static func make(rng: RandomNumberGenerator) -> Dictionary:
	var r := rng.randf_range(2.4, 3.4)          # trunk radius
	var total := rng.randf_range(36.0, 44.0)    # height of the whole tree
	var trunk_h := total * rng.randf_range(0.2, 0.25)   # a short trunk, as on a real oak: it forks low

	var wb := Flora.Builder.new()   # trunk and limbs
	var lb := Flora.Builder.new()   # leaves
	var shapes: Array = []
	start_shapes(shapes, wb, 0.25)
	var bark_c := Color(0.26, 0.18, 0.11).lerp(Color(0.22, 0.15, 0.10), rng.randf())

	# The crown is an egg: wide, and reaching from just above the fork to the top.
	var low := trunk_h * 0.9
	var ctx := {
		"cy": (trunk_h + total) * 0.5 + 1.0,
		"R": rng.randf_range(15.0, 18.0),   # much wider than it is tall, like a spreading park oak
		"Ry": (total - trunk_h) * 0.5 + 2.0,
		"low": low,
		"high": total,
		"depth": 4,
		"bark": bark_c,
	}

	# Trunk: short, thick and flared, with a slight lean.
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * 0.8
	var fork := Vector3(0, trunk_h, 0) + lean
	limb(wb, Vector3.ZERO, Vector3(0, trunk_h * 0.35, 0) + lean * 0.3, r * 1.75, r * 1.2, bark_c, 14)
	limb(wb, Vector3(0, trunk_h * 0.35, 0) + lean * 0.3, fork + Vector3(0, 1.0, 0), r * 1.2, r * 0.95, bark_c, 14)
	# Buttress roots spreading from the foot.
	var roots := rng.randi_range(5, 7)
	for i in roots:
		var a := TAU * float(i) / float(roots) + rng.randf_range(-0.25, 0.25)
		var dirh := Vector3(cos(a), 0, sin(a))
		var rl := r * rng.randf_range(2.0, 3.0)
		var from := dirh * r * 0.9 + Vector3(0, trunk_h * 0.2, 0)
		var mid := dirh * (r * 1.6 + rl * 0.5) + Vector3(0, trunk_h * 0.05, 0)
		var rtip := dirh * (r * 1.4 + rl) + Vector3(0, 1.0, 0)
		limb(wb, from, mid, r * 0.5, r * 0.4, bark_c, 6)
		limb(wb, mid, rtip, r * 0.4, r * 0.15, bark_c, 6)

	# Main limbs leave the fork and rise outward at about 55 degrees, each splitting again and again.
	var mains := rng.randi_range(3, 4)
	var yaw0 := rng.randf() * TAU
	for i in mains:
		var a := yaw0 + TAU * float(i) / float(mains) + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), rng.randf_range(0.55, 0.85), sin(a)).normalized()   # sweeping out low, then curving up
		grow(wb, lb, rng, fork, dir, float(ctx["R"]) * rng.randf_range(0.42, 0.5), r * rng.randf_range(0.62, 0.74), 0, ctx)
	# And one leader carrying on up the middle, so the top of the dome is filled.
	grow(wb, lb, rng, fork, Vector3(rng.randf_range(-0.15, 0.15), 1.0, rng.randf_range(-0.15, 0.15)).normalized(), (total - trunk_h) * 0.35, r * 0.5, 0, ctx)

	end_shapes()
	return Trees.pack(wb, lb, low, total, 0.6, r, trunk_h + 2.0, shapes, true)
