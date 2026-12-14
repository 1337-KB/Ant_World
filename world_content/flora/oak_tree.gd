class_name OakTree
extends RefCounted

# A broadleaf tree modelled on a mature oak: a short thick trunk that flares into buttress roots,
# into a few heavy boughs that bend outward and up, thinner limbs and twigs, and a crown made of
# many separate leaf clumps (lighter on top where the sun hits, darker underneath) instead of a few
# big balls. The wood is one merged mesh with plain dark brown bark and
# the leaves are another, which sways in the wind. Two draw calls per tree.

# Bark: the colour comes from the vertices, and a shader draws the wood the same way as the cabin's logs and
# stools (cabin.gd): fine grain streaks and a finer fibre running along the wood, soft tonal plates, long thin
# fissures and the odd knot, with a gentle bump and a little moss near the ground. The pattern runs along
# each piece of wood (a root, a bough) rather than straight up, and birch gets its own smooth marked bark.
static var bark_mat: ShaderMaterial

const BARK_SHADER = """
shader_type spatial;
#include "res://visuals/appear.gdshaderinc"

varying vec3 lp;   // the point, in the tree's own space (for moss near the ground)
varying vec3 ap;   // the point turned so the piece of wood it is on runs along y (so furrows follow every bough and root)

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

// Wood grain: fine streaks running along the wood (y in ap space), slowly wandering, as on the cabin's
// logs and stools (cabin.gd). Returns 0..1.
float grain(vec3 p) {
	vec2 q = p.xz;
	float wander = vnoise(vec3(q * 0.6, p.y * 0.08)) * 1.5;
	vec3 g = vec3(q * 9.0 + wander, p.y * 0.25);
	return vnoise(g) * 0.6 + vnoise(vec3(g.xy * 2.3 + 9.0, p.y * 0.5)) * 0.4;
}

// Long, thin fissures running along the trunk, in runs that come and go.
float fissures(vec3 p) {
	float c = abs(vnoise(vec3(p.xz * 2.2, p.y * 0.05) + 4.0) - 0.5);
	float runs = smoothstep(0.3, 0.55, vnoise(vec3(p.xz * 0.7, p.y * 0.12) + 21.0));
	return smoothstep(0.03, 0.008, c) * runs;
}

// The height of the bark at a point, for the bump: fine grain, with the fissures cut in.
float bark_h(vec3 p) {
	return clamp(0.55 + grain(p) * 0.35 - fissures(p) * 0.8, 0.0, 1.0);
}

void vertex() {
	lp = VERTEX;
	vec3 axis = vec3(0.0, 1.0, 0.0);
	if (dot(UV, UV) > 0.000001) {
		axis = normalize(vec3(UV.x, sqrt(max(0.0, 1.0 - dot(UV, UV))), UV.y));
	}
	vec3 ref = abs(axis.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 t1 = normalize(cross(axis, ref));
	vec3 t2 = cross(axis, t1);
	ap = vec3(dot(VERTEX, t1), dot(VERTEX, axis), dot(VERTEX, t2));
}

void fragment() {
	appear_dither(FRAGCOORD.xy);
	float birch = step(COLOR.a, 0.9);   // birch bark is marked by a lower vertex alpha (more_trees.gd)
	float h = mix(bark_h(ap), 0.75, birch * 0.85);   // birch is smooth
	float moss_n = vnoise(lp * vec3(1.5, 0.6, 1.5));
	vec3 col = COLOR.rgb;
	// The same recipe as the cabin's wood: grain streaks, a finer fibre on top, soft tonal plates, and thin
	// dark fissures, rather than deep blotchy furrows.
	float g = grain(ap);
	float fine = vnoise(vec3(ap.xz * 34.0, ap.y * 0.9)) * 0.6 + vnoise(vec3(ap.xz * 70.0, ap.y * 2.0)) * 0.4;
	float plates = vnoise(ap * vec3(0.7, 0.12, 0.7) + 5.0);
	float fis = fissures(ap);
	vec3 wood = col * (0.72 + 0.42 * g + 0.25 * (fine - 0.5)) * (0.9 + 0.2 * plates) * (1.0 - fis * 0.6);
	float knot = smoothstep(0.86, 0.92, vnoise(ap * vec3(0.9, 0.35, 0.9) + 5.0));
	wood = mix(wood, col * 0.45, knot * 0.7);
	wood *= 0.8;   // as deep as the old bark
	float lum = dot(wood, vec3(0.3, 0.55, 0.15));
	wood = mix(vec3(lum), wood, 1.3);   // keep the brown rich
	// Weathered a little toward grey where the rain and sun reach.
	wood = mix(wood, vec3(lum) * vec3(1.04, 1.0, 0.94), smoothstep(0.45, 0.85, plates) * 0.12);
	col = mix(wood, col, birch);
	// Birch: short dark dashes running across the trunk, a few darker scars, and a faint warm tinge where it peels.
	float dash = smoothstep(0.74, 0.8, vnoise(vec3(ap.x * 1.6, ap.y * 9.0, ap.z * 1.6)));
	float scar = smoothstep(0.7, 0.78, vnoise(ap * vec3(1.1, 0.45, 1.1) + 11.0));
	float peel = smoothstep(0.55, 0.8, vnoise(ap * vec3(0.8, 0.3, 0.8) + 23.0));
	vec3 bc = mix(col, col * vec3(1.0, 0.93, 0.85), peel * 0.5);
	bc = mix(bc, vec3(0.09, 0.08, 0.07), max(dash * 0.85, scar * 0.9));
	col = mix(col, bc, birch);
	float low = 1.0 - smoothstep(0.2, 1.6, lp.y);
	col = mix(col, vec3(0.16, 0.26, 0.09), low * smoothstep(0.5, 0.75, moss_n) * 0.4 * (0.3 + 0.7 * h));
	ALBEDO = col;
	ROUGHNESS = 0.85;
	// A gentle bump from the height (like the cabin's logs), fading out with distance so far trunks do not shimmer.
	float bump = 0.16 * (1.0 - smoothstep(18.0, 55.0, length(VERTEX)));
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

# A tapered piece of wood from a to b (a trunk, a root, a bough, a twig), added to the wood mesh. Every
# tree is built from these, so this is where wood gets its shape:
#   - it is a smooth tube with rings along it, not a hard-edged cylinder;
#   - its foot tucks back into whatever it grows from, with a slight swelling (the collar a real branch
#     has where it joins), and its end is rounded, so pieces flow into each other with no steps or flat lids;
#   - its cross-section is a little uneven, so a trunk is never a perfect pipe;
#   - a trunk rising from the ground flares out at the foot into soft root bulges and sinks into the soil.
static func limb(b: Flora.Builder, a: Vector3, to: Vector3, r0: float, r1: float, color: Color, seg: int = 8) -> void:
	var d := to - a
	var len := d.length()
	if len < 0.01:
		return
	var dir := d / len
	var ref := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var u := dir.cross(ref).normalized()
	var v := dir.cross(u).normalized()
	var sd := float(b.get_instance_id() % 997) * 0.37   # one shape for the whole tree, so stacked pieces line up at the seams
	var thick := maxf(r0, r1)
	var segs := seg + (4 if thick >= 1.0 else 0)
	var is_base := a.y < 0.6 and dir.y > 0.75 and r0 >= 0.6   # a trunk standing on the ground
	var tuck := minf(r0 * 0.5, len * 0.25)                     # how far its foot reaches back into its parent
	var collar := 0.0 if (is_base or dir.y > 0.9) else 1.0      # a trunk carrying straight on up has no collar, only a branch angling off
	var start := a - dir * tuck
	if is_base:
		start = a - dir * minf(1.2, r0)                        # sink the foot into the soil so it never floats on a slope
	var full := len + (a - start).length()
	var rings := clampi(int(full / maxf(thick, 0.25) * 1.4), 2, 14)
	if thick < 0.35:
		rings = 1   # twigs: too thin to show curves, and an oak has hundreds of them
	elif thick < 0.7:
		rings = mini(rings, 3)
	var lobe := 0.05 if thick >= 0.5 else 0.025                # how uneven the cross-section is
	var col := Look.mute(color)
	var first := b.verts.size()
	for i in rings + 1:
		var t := float(i) / float(rings)
		var along := full * t
		var tt := clampf((along - (a - start).length()) / len, 0.0, 1.0)   # 0 at a, 1 at b
		var rad := lerpf(r0, r1, tt)
		rad *= 1.0 + 0.12 * exp(-tt * 10.0) * collar   # the collar where it joins its parent
		var flare := 0.0
		if is_base:
			flare = 0.55 * exp(-maxf(along - 0.4, 0.0) / maxf(r0 * 0.9, 0.5))   # wide at the soil, narrowing fast
		for j in segs:
			var ang := TAU * float(j) / float(segs)
			var radial := u * cos(ang) + v * sin(ang)
			var height := (start + dir * along).y
			var wob := 1.0 + lobe * sin(ang * 3.0 + sd) + lobe * 0.6 * sin(ang * 5.0 + sd * 1.7 + height * 0.12)
			var roots := 1.0 + flare * (0.7 + 0.6 * maxf(0.0, sin(ang * 5.0 + sd * 0.7)))   # bulges where the roots go down
			b.verts.append(start + dir * along + radial * rad * wob * roots)
			b.norms.append((radial + dir * flare * 0.3).normalized())
			b.cols.append(col)
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, 1.0))
	# A rounded end instead of a flat lid.
	var cap_rings := 1 if thick < 0.7 else 3
	for k in range(1, cap_rings + 1):
		var phi := float(k) / float(cap_rings + 1) * PI * 0.5
		for j in segs:
			var ang := TAU * float(j) / float(segs)
			var radial := u * cos(ang) + v * sin(ang)
			b.verts.append(to + dir * sin(phi) * r1 * 0.8 + radial * r1 * cos(phi))
			b.norms.append((radial * cos(phi) + dir * sin(phi)).normalized())
			b.cols.append(col)
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, 1.0))
	var tip := b.verts.size()
	b.verts.append(to + dir * r1 * 0.8)
	b.norms.append(dir)
	b.cols.append(col)
	b.uvs.append(Vector2.ZERO)
	b.uv2s.append(Vector2(0.0, 1.0))
	# Faces, wound so they point outward.
	var first_index := b.idx.size()
	var rows := rings + cap_rings
	var p0: Vector3 = b.verts[first]
	var geo := (b.verts[first + segs] - p0).cross(b.verts[first + 1] - p0)
	var flip := geo.dot(b.norms[first]) > 0.0
	for i in rows:
		for j in segs:
			var a0 := first + i * segs + j
			var b0 := first + i * segs + (j + 1) % segs
			var c0 := a0 + segs
			var d0 := b0 + segs
			if flip:
				b.idx.append_array([a0, b0, c0, b0, d0, c0])
			else:
				b.idx.append_array([a0, c0, b0, b0, c0, d0])
	var last := first + rows * segs
	for j in segs:
		var a0 := last + j
		var b0 := last + (j + 1) % segs
		if flip:
			b.idx.append_array([a0, b0, tip])
		else:
			b.idx.append_array([a0, tip, b0])
	var dn := dir if dir.y >= 0.0 else Vector3(dir.x, 0.0, dir.z).normalized()   # (the shader rebuilds y as up-pointing)
	b.axis_ranges.append([first, b.verts.size() - first, dn])
	# Limbs thicker than shape_min_r are solid, so the ant can stand and walk on them. Only the thinnest twigs are not, to keep physics cheap.
	if shape_on and b == shape_wood and maxf(r0, r1) >= shape_min_r:
		if minf(a.y, to.y) < thick or thick >= 0.7:
			# Ground-level wood needs its actual bark surface (a hull would bridge root hollows), and thick limbs use
			# it too: as triangles, every piece of a tree melts into one shared shape (trees.gd merge_shapes).
			var faces := PackedVector3Array()
			faces.resize(b.idx.size() - first_index)
			for i in faces.size():
				faces[i] = b.verts[b.idx[first_index + i]]
			var sh := ConcavePolygonShape3D.new()
			sh.backface_collision = true
			sh.set_faces(faces)
			shape_list.append([sh, Transform3D.IDENTITY])
		else:
			var q := Quaternion(Vector3.UP, dir) if dir.dot(Vector3.UP) > -0.999 else Quaternion(Vector3.RIGHT, PI)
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
