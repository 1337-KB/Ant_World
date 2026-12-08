extends RefCounted

# The scarecrow in the middle of a corn field (corn_field.gd), built as an old, weathered one would really be:
#   the frame    a split, greying post with a crossbar, the shirt hung on the bar
#   the shirt    a faded red flannel work shirt with a plaid, slumped and creased, buttons down the front,
#                sleeves sagging over the bar with frayed cuffs and straw bursting out of them, a patch at the elbow
#   the trousers old denim, hanging limp from a rope belt, patched at a knee, straw poking out of the hems
#   the head     a lumpy burlap sack stuffed with straw, gathered and tied at the neck with rope, its loose end
#                flaring out over the collar; a stitched X for one eye, a sewn-on button for the other, and a
#                stitched mouth
#   the hat      a floppy, frayed straw hat with a dented crown, a cloth band and a drooping, ragged brim
#   a crow       perched on one arm
# The patterns (plaid, weave, twill, grain, plaited straw, feathers) are drawn per pixel by the shader, so the
# mesh only carries each part's colour and what it is made of (COLOR.a).
# Built facing +Z, the post's foot at the origin, about 18 tall; corn_field.gd scales it down.

const WOOD := 0.05
const ROPE := 0.15
const BURLAP := 0.25
const FLANNEL := 0.35
const DENIM := 0.45
const STRAW := 0.55
const THREAD := 0.65
const HAT := 0.75
const FEATHER := 0.85
const PATCH := 0.95

class Parts:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

static var mat: ShaderMaterial
static var cache: ArrayMesh

static func material() -> ShaderMaterial:
	if mat == null:
		var sh := Shader.new()
		sh.code = SHADER
		mat = ShaderMaterial.new()
		mat.shader = sh
	return mat

static func mesh() -> ArrayMesh:
	if cache == null:
		cache = build()
	return cache

# ---------- Shapes ----------

# A tube along `path`. radii[i] is (across, up) at each point, in the ring's own frame. `wrinkle` adds folds
# running along it, `rag` cuts the last ring unevenly (a frayed hem). arc limits it to part of the way round
# (for patches). UV: (distance along, distance round).
static func tube(P: Parts, path: Array, radii: Array, col: Color, kind: float, sides: int, rng: RandomNumberGenerator,
		wrinkle := 0.0, rag := 0.0, cap_end := false, arc := Vector2(0.0, TAU), lift := 0.0) -> void:
	var n := path.size()
	var frames := []
	var t0: Vector3 = (path[1] - path[0]).normalized()
	var ref := Vector3.UP if absf(t0.y) < 0.9 else Vector3.BACK
	var nrm: Vector3 = ref - t0 * ref.dot(t0)
	nrm = nrm.normalized()
	var along := 0.0
	var starts := []
	var full := arc.y - arc.x >= TAU - 0.001
	var ring := sides if full else sides + 1
	var fold_ph := rng.randf() * TAU
	for i in n:
		var t: Vector3
		if i == 0:
			t = (path[1] - path[0]).normalized()
		elif i == n - 1:
			t = (path[n - 1] - path[n - 2]).normalized()
		else:
			t = (path[i + 1] - path[i - 1]).normalized()
		nrm = (nrm - t * nrm.dot(t)).normalized()
		var bi := t.cross(nrm)
		if i > 0:
			along += (path[i] as Vector3).distance_to(path[i - 1])
		var r: Vector2 = radii[i]
		starts.append(P.v.size())
		for j in ring:
			var a := lerpf(arc.x, arc.y, float(j) / float(sides))
			var k := 1.0 + wrinkle * (0.6 * sin(a * 5.0 + fold_ph + along * 0.4) + 0.4 * sin(a * 9.0 - along * 0.9 + fold_ph * 2.0))
			var off := (bi * cos(a) * r.x + nrm * sin(a) * r.y) * k + (bi * cos(a) + nrm * sin(a)) * lift
			var p: Vector3 = path[i] + off
			if i == n - 1 and rag > 0.0:
				p -= t * rag * absf(sin(a * 3.7 + fold_ph) * 0.6 + sin(a * 11.0) * 0.4)
			P.v.append(p)
			P.c.append(Color(col.r, col.g, col.b, kind))
			P.uv.append(Vector2(along, a * (r.x + r.y) * 0.5))
	for i in n - 1:
		for j in (sides if full else sides):
			var j2 := (j + 1) % ring if full else j + 1
			var a0: int = starts[i] + j
			var b0: int = starts[i] + j2
			var c0: int = starts[i + 1] + j
			var d0: int = starts[i + 1] + j2
			P.idx.append_array([a0, b0, c0, b0, d0, c0])
	if cap_end and full:
		var mid := P.v.size()
		P.v.append(path[n - 1])
		P.c.append(Color(col.r, col.g, col.b, kind))
		P.uv.append(Vector2(along, 0.0))
		for j in sides:
			P.idx.append_array([starts[n - 1] + j, starts[n - 1] + (j + 1) % sides, mid])

# A lumpy ellipsoid. `lumps` pushes the surface in and out (a stuffed sack).
static func blob(P: Parts, centre: Vector3, radii: Vector3, col: Color, kind: float, lumps: float, seed_v: int,
		rings := 14, segs := 20, basis := Basis.IDENTITY) -> void:
	var nz := FastNoiseLite.new()
	nz.seed = seed_v
	nz.frequency = 1.1
	var start := P.v.size()
	for i in rings + 1:
		var th := float(i) / float(rings) * PI
		for j in segs + 1:
			var ph := float(j) / float(segs) * TAU
			var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var k := 1.0 + lumps * nz.get_noise_3dv(d * 1.5)
			P.v.append(centre + basis * (d * radii * k))
			P.c.append(Color(col.r, col.g, col.b, kind))
			P.uv.append(Vector2(th * radii.y, ph * (radii.x + radii.z) * 0.5))
	for i in rings:
		for j in segs:
			var a := start + i * (segs + 1) + j
			var b := a + segs + 1
			P.idx.append_array([a, b, a + 1, a + 1, b, b + 1])

# One straw: a thin bent stalk from `from` along `dir`.
static func straw(P: Parts, from: Vector3, dir: Vector3, length: float, rng: RandomNumberGenerator, col: Color) -> void:
	var d := dir.normalized()
	var side := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var mid := from + d * length * 0.5 + side * rng.randf_range(-0.12, 0.12) * length + Vector3.DOWN * 0.08 * length
	var end := from + d * length + side * rng.randf_range(-0.2, 0.2) * length + Vector3.DOWN * 0.22 * length
	var w := rng.randf_range(0.03, 0.05)
	var shade := rng.randf_range(0.82, 1.12)
	tube(P, [from, mid, end], [Vector2(w, w), Vector2(w * 0.9, w * 0.9), Vector2(w * 0.4, w * 0.4)],
		Color(col.r * shade, col.g * shade, col.b * shade * rng.randf_range(0.85, 1.0)), STRAW, 3, rng)

# A tuft of straws bursting out of an opening, spreading round `dir`.
static func tuft(P: Parts, at: Vector3, dir: Vector3, count: int, length: float, spread: float, rng: RandomNumberGenerator, col: Color, ring := 0.0) -> void:
	var d := dir.normalized()
	var s1 := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var s2 := d.cross(s1)
	for i in count:
		var a := rng.randf() * TAU
		var o := (s1 * cos(a) + s2 * sin(a))
		straw(P, at + o * ring * rng.randf_range(0.5, 1.0), d + o * rng.randf_range(0.2, 1.0) * spread, length * rng.randf_range(0.6, 1.2), rng, col)

# A closed loop of rope.
static func loop(P: Parts, centre: Vector3, rx: float, rz: float, thick: float, col: Color, rng: RandomNumberGenerator, tilt := Basis.IDENTITY) -> void:
	var path := []
	var radii := []
	for i in 25:
		var a := TAU * float(i) / 24.0
		path.append(centre + tilt * Vector3(cos(a) * rx, sin(a * 3.0) * 0.03, sin(a) * rz))
		radii.append(Vector2(thick, thick))
	tube(P, path, radii, col, ROPE, 6, rng)

# A curve through points, sampled into `n` points (Catmull-Rom).
static func curve(pts: Array, n: int) -> Array:
	var out := []
	for i in n:
		var t := float(i) / float(n - 1) * float(pts.size() - 1)
		var k := mini(int(t), pts.size() - 2)
		var f := t - float(k)
		var p0: Vector3 = pts[maxi(k - 1, 0)]
		var p1: Vector3 = pts[k]
		var p2: Vector3 = pts[k + 1]
		var p3: Vector3 = pts[mini(k + 2, pts.size() - 1)]
		out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * f + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f * f + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * f * f * f))
	return out

static func lerp_list(a: Vector2, b: Vector2, n: int, curve_k := 1.0) -> Array:
	var out := []
	for i in n:
		out.append(a.lerp(b, pow(float(i) / float(n - 1), curve_k)))
	return out

# ---------- The scarecrow ----------

static func build() -> ArrayMesh:
	var P := Parts.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var wood := Color(0.42, 0.36, 0.29)
	var rope := Color(0.6, 0.5, 0.34)
	var shirt := Color(0.58, 0.18, 0.13)
	var denim := Color(0.27, 0.33, 0.43)
	var straw_c := Color(0.8, 0.68, 0.38)
	var burlap := Color(0.66, 0.55, 0.38)
	var thread := Color(0.1, 0.08, 0.07)
	var hat_c := Color(0.74, 0.63, 0.4)
	var crow := Color(0.12, 0.12, 0.13)

	# ---- The frame: a post and a crossbar, split and weathered ----
	tube(P, curve([Vector3(0.02, -1.0, 0), Vector3(-0.03, 6.0, 0.02), Vector3(0.03, 15.4, -0.02)], 8),
		lerp_list(Vector2(0.44, 0.4), Vector2(0.36, 0.33), 8), wood, WOOD, 9, rng, 0.04, 0.0, true)
	tube(P, curve([Vector3(-6.7, 12.15, -0.05), Vector3(0, 12.25, -0.05), Vector3(6.7, 12.1, -0.05)], 8),
		lerp_list(Vector2(0.3, 0.28), Vector2(0.27, 0.25), 8), wood, WOOD, 8, rng, 0.04, 0.0, false)
	tube(P, [Vector3(6.7, 12.1, -0.05), Vector3(6.71, 12.1, -0.05)], [Vector2(0.27, 0.25), Vector2(0.01, 0.01)], wood.darkened(0.2), WOOD, 8, rng)
	tube(P, [Vector3(-6.7, 12.15, -0.05), Vector3(-6.71, 12.15, -0.05)], [Vector2(0.3, 0.28), Vector2(0.01, 0.01)], wood.darkened(0.2), WOOD, 8, rng)

	# ---- The shirt: slumped on the frame, creased, flaring at the hem ----
	var torso_path := curve([Vector3(0, 12.75, -0.05), Vector3(0, 12.2, 0.0), Vector3(0.05, 10.6, 0.1), Vector3(0.0, 9.0, 0.12), Vector3(-0.05, 7.4, 0.05)], 12)
	var torso_r := []
	for i in 12:
		var t := float(i) / 11.0
		var w := 1.15 + 0.85 * smoothstep(0.0, 0.18, t) - 0.18 * smoothstep(0.3, 0.75, t) + 0.25 * smoothstep(0.8, 1.0, t)
		var dpt := 0.85 + 0.45 * smoothstep(0.0, 0.2, t) + 0.1 * smoothstep(0.8, 1.0, t)
		torso_r.append(Vector2(w, dpt))
	# Path runs downward, so the ring's "up" points forward or back: swap so width is across X.
	tube(P, torso_path, torso_r, shirt, FLANNEL, 22, rng, 0.05, 0.35)
	# Shoulders closed over the top round the post.
	blob(P, Vector3(0, 12.6, -0.03), Vector3(1.85, 0.45, 1.05), shirt, FLANNEL, 0.08, 11, 8, 16)
	# Buttons down the front, one missing.
	for i in 6:
		if i == 3:
			continue
		var by := 11.8 - float(i) * 0.72
		var bz := 1.4 + 0.05 * sin(float(i))
		blob(P, Vector3(0.05, by, bz), Vector3(0.13, 0.13, 0.05), Color(0.82, 0.78, 0.68), THREAD, 0.0, 1, 4, 8)
	# A collar, folded flat over the shoulders.
	for s in [-1.0, 1.0]:
		tube(P, [Vector3(s * 0.15, 12.95, 0.65), Vector3(s * 0.75, 12.8, 0.7), Vector3(s * 1.1, 12.55, 0.55)],
			[Vector2(0.3, 0.05), Vector2(0.32, 0.05), Vector2(0.22, 0.04)], shirt.darkened(0.08), FLANNEL, 6, rng)
	# Sleeves along the bar, sagging below it, frayed at the cuff, straw bursting out.
	for s in [-1.0, 1.0]:
		var sp := curve([Vector3(s * 1.55, 12.25, 0.0), Vector3(s * 3.0, 11.95, 0.03), Vector3(s * 4.5, 11.92, 0.02), Vector3(s * 5.75, 12.0, 0.0)], 12)
		var sr := []
		for i in 12:
			var t := float(i) / 11.0
			sr.append(Vector2(0.95 - 0.25 * t, 0.85 - 0.18 * t + 0.08 * sin(t * PI)))
		tube(P, sp, sr, shirt, FLANNEL, 14, rng, 0.08, 0.3)
		tuft(P, Vector3(s * 5.6, 11.95, 0.0), Vector3(s, -0.25, 0.0), 20, 1.5, 0.7, rng, straw_c, 0.45)
		# Elbow patch on one side.
		if s > 0.0:
			var pp := curve([Vector3(s * 3.3, 11.93, 0.03), Vector3(s * 4.2, 11.92, 0.03)], 4)
			tube(P, pp, lerp_list(Vector2(0.86, 0.78), Vector2(0.84, 0.76), 4), Color(0.48, 0.42, 0.3), PATCH, 6, rng, 0.0, 0.0, false, Vector2(-0.3, 1.1), 0.03)
	# Straw out of the collar round the neck.
	tuft(P, Vector3(0, 12.85, 0.0), Vector3.UP, 26, 1.1, 1.3, rng, straw_c, 0.7)

	# ---- The trousers: hanging limp from a rope belt ----
	tube(P, curve([Vector3(0, 8.35, 0.08), Vector3(0, 7.4, 0.1), Vector3(0, 6.6, 0.1)], 5), lerp_list(Vector2(1.62, 1.2), Vector2(1.5, 1.05), 5), denim, DENIM, 18, rng, 0.04)
	loop(P, Vector3(0, 7.15, 0.1), 1.56, 1.12, 0.13, rope, rng, Basis(Vector3.BACK, 0.05))
	for s in [-1.0, 1.0]:
		var lp := curve([Vector3(s * 0.72, 6.9, 0.1), Vector3(s * 0.8, 5.2, 0.28 if s < 0 else 0.15), Vector3(s * (0.86 if s < 0 else 0.95), 3.3, 0.1)], 12)
		var lr := lerp_list(Vector2(0.78, 0.72), Vector2(0.62, 0.58), 12)
		tube(P, lp, lr, denim, DENIM, 14, rng, 0.07, 0.35)
		tuft(P, lp[11], Vector3(s * 0.15, -1.0, 0.0), 14, 1.2, 0.6, rng, straw_c, 0.4)
		if s < 0.0:
			# A knee patch, sewn on with big stitches.
			var kp := [lp[4], lp[5], lp[6]]
			tube(P, kp, [lr[4], lr[5], lr[6]], Color(0.5, 0.36, 0.24), PATCH, 6, rng, 0.0, 0.0, false, Vector2(0.9, 2.3), 0.04)

	# ---- The head: a stuffed sack, tied at the neck ----
	var head_c := Vector3(0, 14.65, 0.05)
	var head_r := Vector3(1.55, 1.68, 1.45)
	blob(P, head_c, head_r, burlap, BURLAP, 0.07, 77, 16, 24)
	# The gathered neck and the loose end flaring over the collar.
	tube(P, curve([Vector3(0, 13.35, 0.05), Vector3(0, 13.0, 0.05), Vector3(0, 12.55, 0.05)], 6),
		[Vector2(0.62, 0.6), Vector2(0.6, 0.58), Vector2(0.75, 0.7), Vector2(1.0, 0.95), Vector2(1.25, 1.15), Vector2(1.45, 1.3)], burlap.darkened(0.05), BURLAP, 16, rng, 0.14, 0.25)
	loop(P, Vector3(0, 13.25, 0.05), 0.66, 0.64, 0.1, rope, rng)
	tube(P, [Vector3(0.45, 13.2, 0.55), Vector3(0.6, 12.8, 0.85), Vector3(0.55, 12.35, 0.95)], [Vector2(0.08, 0.08), Vector2(0.08, 0.08), Vector2(0.05, 0.05)], rope, ROPE, 5, rng)   # the knot's loose end
	# Face. Points on the head's surface, a little proud of it.
	var surf := func(x: float, y: float) -> Vector3:
		var d := Vector3(x, y, sqrt(maxf(0.0, 1.0 - x * x - y * y)))
		return head_c + d * head_r * 1.04
	# Left eye: a stitched X.
	for k in 2:
		var a: Vector3 = surf.call(-0.52, 0.32 if k == 0 else -0.02)
		var b: Vector3 = surf.call(-0.22, -0.02 if k == 0 else 0.32)
		tube(P, [a, (a + b) * 0.5 + (a - head_c).normalized() * 0.03, b], [Vector2(0.07, 0.07), Vector2(0.08, 0.08), Vector2(0.07, 0.07)], thread, THREAD, 5, rng)
	# Right eye: a sewn-on button, with thread across it.
	var bc: Vector3 = surf.call(0.38, 0.16)
	var bn: Vector3 = (bc - head_c).normalized()
	var bb := Basis.looking_at(-bn, Vector3.UP)
	blob(P, bc, Vector3(0.3, 0.3, 0.09), Color(0.12, 0.1, 0.09), THREAD, 0.0, 2, 6, 14, bb)
	for k in 2:
		var o := bb * (Vector3(0.12, 0.12, 0) if k == 0 else Vector3(-0.12, 0.12, 0))
		tube(P, [bc - o + bn * 0.08, bc + o + bn * 0.08], [Vector2(0.03, 0.03), Vector2(0.03, 0.03)], Color(0.7, 0.62, 0.45), THREAD, 4, rng)
	# Mouth: a wavering stitched line with cross stitches.
	var mouth := []
	for i in 9:
		var t := float(i) / 8.0
		mouth.append(surf.call(lerpf(-0.48, 0.46, t), -0.34 + 0.07 * sin(t * PI) + 0.025 * sin(t * 13.0)))
	tube(P, mouth, lerp_list(Vector2(0.05, 0.05), Vector2(0.05, 0.05), 9), thread, THREAD, 4, rng)
	for i in range(1, 8):
		var m: Vector3 = mouth[i]
		tube(P, [m + Vector3(0.03, 0.16, 0.0), m + Vector3(-0.03, -0.16, 0.0)], [Vector2(0.04, 0.04), Vector2(0.04, 0.04)], thread, THREAD, 4, rng)
	# A seam up the side of the sack.
	var seam := []
	for i in 10:
		var t := float(i) / 9.0
		var ang := lerpf(-1.25, 1.3, t)
		seam.append(head_c + Vector3(cos(ang) * 0.0 + 0.98, sin(ang) * 0.95, 0.15) * head_r * 1.01)
	tube(P, seam, lerp_list(Vector2(0.05, 0.05), Vector2(0.05, 0.05), 10), burlap.darkened(0.35), THREAD, 4, rng)

	# ---- The hat: floppy straw, dented crown, drooping frayed brim ----
	var hb := Basis(Vector3.BACK, 0.13) * Basis(Vector3.RIGHT, -0.08)
	var hat_o := Vector3(0.1, 15.85, 0.05)
	var crown := []
	var crown_r := []
	for i in 7:
		var t := float(i) / 6.0
		crown.append(hat_o + hb * Vector3(0, t * 1.65, 0))
		crown_r.append(Vector2(lerpf(1.55, 1.2, t), lerpf(1.5, 1.15, t)))
	tube(P, crown, crown_r, hat_c, HAT, 22, rng, 0.03)
	# The crown's top, pinched in a dent along the middle.
	var top_start := P.v.size()
	var tseg := 22
	for ri in 4:
		var rr := 1.0 - float(ri) / 3.0
		for j in tseg:
			var a := TAU * float(j) / float(tseg)
			var x := cos(a) * 1.2 * rr
			var z := sin(a) * 1.15 * rr
			var y := 1.65 + 0.25 * (1.0 - rr * rr) - 0.35 * (1.0 - absf(x) / 1.2) * (1.0 - rr) * 1.4
			P.v.append(hat_o + hb * Vector3(x, y, z))
			P.c.append(Color(hat_c.r, hat_c.g, hat_c.b, HAT))
			P.uv.append(Vector2(rr * 1.2, a * 1.2 * rr))
	for ri in 3:
		for j in tseg:
			var a0 := top_start + ri * tseg + j
			var a1 := top_start + ri * tseg + (j + 1) % tseg
			P.idx.append_array([a0, a1, a0 + tseg, a1, a1 + tseg, a0 + tseg])
	# The band.
	tube(P, [hat_o + hb * Vector3(0, 0.08, 0), hat_o + hb * Vector3(0, 0.45, 0)], [Vector2(1.58, 1.53), Vector2(1.5, 1.45)], Color(0.32, 0.16, 0.12), PATCH, 22, rng)
	# The brim: rings outward, drooping more toward the edge and more on one side, the rim ragged.
	var brim_start := P.v.size()
	var bseg := 44
	var brings := 7
	for ri in brings + 1:
		var f := float(ri) / float(brings)
		for j in bseg:
			var a := TAU * float(j) / float(bseg)
			var rag := 0.0
			if ri == brings:
				rag = 0.18 * absf(sin(a * 7.3)) + 0.12 * rng.randf() + (0.5 if (j == 9 or j == 10 or j == 31) else 0.0)
			var r := lerpf(1.5, 3.35, f) - rag
			var droop := (0.45 + 0.3 * sin(a + 0.6) + 0.12 * sin(a * 3.0)) * f * f * 1.1
			P.v.append(hat_o + hb * Vector3(cos(a) * r, 0.05 - droop + 0.04 * sin(a * 9.0) * f, sin(a) * r))
			P.c.append(Color(hat_c.r, hat_c.g, hat_c.b, HAT))
			P.uv.append(Vector2(r, a * r))
	for ri in brings:
		for j in bseg:
			var a0 := brim_start + ri * bseg + j
			var a1 := brim_start + ri * bseg + (j + 1) % bseg
			P.idx.append_array([a0, a1, a0 + bseg, a1, a1 + bseg, a0 + bseg])
	# Loose straws at the frayed brim and from under the hat.
	for k in 9:
		var a := rng.randf() * TAU
		var r := 3.1
		straw(P, hat_o + hb * Vector3(cos(a) * r, -0.5, sin(a) * r), Vector3(cos(a), -0.4, sin(a)), rng.randf_range(0.5, 0.9), rng, hat_c)
	for k in 10:
		var a := rng.randf_range(-2.4, -0.6) + (PI if k % 2 == 0 else 0.0)
		straw(P, hat_o + Vector3(cos(a) * 1.3, -0.1, sin(a) * 1.2), Vector3(cos(a), -0.9, sin(a)), rng.randf_range(0.7, 1.2), rng, straw_c)

	# ---- A crow on the right arm ----
	var cp := Vector3(4.3, 12.95, 0.0)
	var cb := Basis(Vector3.UP, 0.6)
	blob(P, cp + cb * Vector3(0, 0.55, 0), Vector3(0.48, 0.45, 0.85), crow, FEATHER, 0.02, 5, 10, 16, cb * Basis(Vector3.RIGHT, -0.3))
	blob(P, cp + cb * Vector3(0, 1.05, 0.72), Vector3(0.34, 0.32, 0.38), crow, FEATHER, 0.0, 6, 8, 12, cb)
	tube(P, [cp + cb * Vector3(0, 1.02, 1.0), cp + cb * Vector3(0, 0.98, 1.55)], [Vector2(0.11, 0.09), Vector2(0.01, 0.01)], Color(0.1, 0.09, 0.09), FEATHER, 6, rng)
	for s in [-1.0, 1.0]:
		blob(P, cp + cb * Vector3(s * 0.22, 1.12, 0.94), Vector3(0.05, 0.05, 0.03), Color(0.02, 0.02, 0.02), THREAD, 0.0, 3, 4, 6)
		# Folded wings along the sides.
		blob(P, cp + cb * Vector3(s * 0.38, 0.6, -0.15), Vector3(0.14, 0.38, 0.9), crow, FEATHER, 0.0, 7, 8, 12, cb * Basis(Vector3.RIGHT, -0.4))
		# Legs gripping the sleeve.
		tube(P, [cp + cb * Vector3(s * 0.15, 0.3, 0.05), cp + cb * Vector3(s * 0.17, -0.05, 0.12)], [Vector2(0.04, 0.04), Vector2(0.035, 0.035)], Color(0.08, 0.08, 0.08), THREAD, 4, rng)
	# Tail: a flat wedge.
	tube(P, [cp + cb * Vector3(0, 0.55, -0.7), cp + cb * Vector3(0, 0.3, -1.55)], [Vector2(0.18, 0.05), Vector2(0.32, 0.03)], crow, FEATHER, 6, rng)

	return finish(P)

static func finish(P: Parts) -> ArrayMesh:
	var nrm := PackedVector3Array()
	nrm.resize(P.v.size())
	for t in range(0, P.idx.size(), 3):
		var fn := (P.v[P.idx[t + 1]] - P.v[P.idx[t]]).cross(P.v[P.idx[t + 2]] - P.v[P.idx[t]])
		for q in 3:
			nrm[P.idx[t + q]] += fn
	for i in nrm.size():
		nrm[i] = -nrm[i].normalized() if nrm[i].length() > 0.0 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P.v
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_COLOR] = P.c
	arrays[Mesh.ARRAY_TEX_UV] = P.uv
	arrays[Mesh.ARRAY_INDEX] = P.idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
// COLOR.rgb: the part's colour (display colours). COLOR.a: what it is made of (see scarecrow.gd).
// UV: (distance along the part, distance round it).
varying vec3 lp;
varying vec3 ln;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float vn3(vec3 p) {
	return vn(p.xy + p.z * 1.7) * 0.5 + vn(p.zx * 1.1 + 3.0) * 0.5;
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	float kind = COLOR.a;
	vec3 base = COLOR.rgb;
	vec2 uv = UV;
	vec3 col = base;
	float h = 0.5;        // height for the bump
	float rough = 0.95;
	float spec = 0.3;
	float bump = 0.12;
	float n1 = vn(uv * 3.0);
	if (kind < 0.1) {
		// Old wood: grain along it, long cracks, greyed by the weather.
		float g = vn(vec2(uv.x * 0.4, uv.y * 14.0)) * 0.6 + vn(vec2(uv.x * 1.5, uv.y * 40.0)) * 0.4;
		float crack = smoothstep(0.03, 0.008, abs(vn(vec2(uv.x * 0.15, uv.y * 4.0) + 7.0) - 0.5));
		col = base * (0.75 + 0.4 * g) * (1.0 - crack * 0.65);
		col = mix(col, vec3(dot(col, vec3(0.33))) * vec3(1.02, 1.0, 0.96), 0.35);
		h = g * 0.6 - crack;
		bump = 0.25;
	} else if (kind < 0.2) {
		// Rope: twisted strands.
		float tw = fract(uv.x * 5.0 + uv.y * 3.2);
		float strand = smoothstep(0.0, 0.25, tw) * smoothstep(1.0, 0.7, tw);
		col = base * (0.6 + 0.5 * strand) * (0.9 + 0.2 * vn(uv * vec2(30.0, 8.0)));
		h = strand;
		bump = 0.3;
	} else if (kind < 0.3) {
		// Burlap: a coarse open weave of uneven, hairy threads.
		vec2 w = uv * 9.0;
		float wx = 0.5 + 0.5 * sin(w.x * 6.283 + vn(w * 0.3) * 2.0);
		float wy = 0.5 + 0.5 * sin(w.y * 6.283 + vn(w.yx * 0.3) * 2.0);
		float over = step(0.5, fract(floor(w.x) * 0.5 + floor(w.y) * 0.5));
		float weave = mix(wx, wy, over);
		float slub = vn(vec2(uv.x * 2.0, uv.y * 25.0)) * 0.5 + vn(vec2(uv.x * 25.0, uv.y * 2.0)) * 0.5;
		float gap = smoothstep(0.12, 0.0, min(wx, wy)) * 0.6;
		col = base * (0.72 + 0.35 * weave) * (0.85 + 0.3 * slub) * (1.0 - gap * 0.5);
		col *= 0.85 + 0.25 * vn(uv * 0.8);                       // blotchy stains
		h = weave * (1.0 - gap);
		bump = 0.18;
	} else if (kind < 0.4) {
		// Flannel plaid: broad dark bands both ways, thin black and pale lines, faded and soft.
		// Soft-edged bands (the threads blur together), plaid repeating about every 1.1 units.
		float px = fract(uv.x * 0.9);
		float py = fract(uv.y * 0.9 + 0.1);
		float bx = smoothstep(0.02, 0.06, px) * smoothstep(0.42, 0.38, px);
		float by = smoothstep(0.02, 0.06, py) * smoothstep(0.42, 0.38, py);
		float lx = smoothstep(0.03, 0.012, abs(px - 0.7));
		float ly = smoothstep(0.03, 0.012, abs(py - 0.7));
		col = base * (1.0 - (bx + by) * 0.24);
		col = mix(col, base * vec3(0.25, 0.2, 0.2), bx * by * 0.6);
		col = mix(col, vec3(0.6, 0.55, 0.45), max(lx, ly) * 0.35);
		float fuzz = vn(uv * vec2(18.0, 18.0)) * 0.6 + vn(uv * 45.0) * 0.4;
		col *= 0.92 + 0.1 * fuzz;
		col = mix(col, vec3(dot(col, vec3(0.33))), 0.15);   // washed and faded
		h = fuzz * 0.3;
		bump = 0.08;
	} else if (kind < 0.5) {
		// Denim: fine diagonal twill, faded unevenly, paler where it rubs.
		float tw = 0.5 + 0.5 * sin((uv.x + uv.y) * 70.0);
		float fade = smoothstep(0.35, 0.8, vn(uv * vec2(0.9, 1.6)));
		col = base * (0.82 + 0.25 * tw);
		col = mix(col, vec3(0.55, 0.6, 0.66), fade * 0.35);
		h = tw * 0.4;
		bump = 0.08;
	} else if (kind < 0.6) {
		// Straw: fine fibres along each stalk.
		float f = vn(vec2(uv.x * 4.0, uv.y * 60.0));
		col = base * (0.8 + 0.3 * f);
		rough = 0.7;
		spec = 0.45;
		h = f;
	} else if (kind < 0.7) {
		// Thread, buttons, eyes: plain.
		col = base * (0.9 + 0.15 * n1);
		rough = 0.55;
		spec = 0.4;
	} else if (kind < 0.8) {
		// Plaited straw hat: rows of braid going round, each braid a herringbone of flat straws.
		float row = fract(uv.x * 2.4);
		float braid = fract(uv.y * 3.0 + (step(0.5, row) - 0.5) * row * 2.0);
		float ridge = smoothstep(0.0, 0.2, row) * smoothstep(1.0, 0.8, row);
		float strawf = 0.5 + 0.5 * sin(braid * 6.283);
		col = base * (0.7 + 0.25 * ridge + 0.15 * strawf) * (0.88 + 0.24 * vn(uv * 2.5));
		col = mix(col, col * vec3(0.8, 0.72, 0.6), smoothstep(0.55, 0.8, vn(uv * 0.9 + 5.0)) * 0.6);   // weathered stains
		h = ridge * 0.7 + strawf * 0.3;
		rough = 0.85;
		bump = 0.2;
	} else if (kind < 0.9) {
		// Crow feathers: overlapping rows of feather tips, black with a faint blue-green sheen.
		float row = fract(uv.x * 6.0);
		float tip = smoothstep(0.0, 0.85, row);
		col = base * (0.7 + 0.5 * tip);
		h = tip;
		rough = 0.45;
		spec = 0.6;
		bump = 0.15;
	} else {
		// Patch cloth: plain coarse cotton, with a running stitch round its edge.
		float f = vn(uv * vec2(40.0, 40.0));
		col = base * (0.85 + 0.2 * f) * (0.9 + 0.2 * vn(uv * 1.5));
		h = f * 0.3;
		bump = 0.06;
	}
	// Weathering: grime toward the bottom, the top bleached a little by the sun.
	float grime = smoothstep(9.0, 3.0, lp.y) * 0.25 + smoothstep(0.6, 0.85, vn3(lp * 0.6)) * 0.12;
	col *= 1.0 - grime;
	col = mix(col, vec3(dot(col, vec3(0.33))) * 1.08, smoothstep(0.4, 1.0, ln.y) * 0.12);
	if (!FRONT_FACING) {
		col *= 0.45;   // the inside of a sleeve or hem
	}
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
	ROUGHNESS = rough;
	SPECULAR = spec;
	float bf = bump * (1.0 - smoothstep(10.0, 40.0, length(VERTEX)));
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	float hx = dFdx(h);
	float hy = dFdy(h);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (hx * r1 + hy * r2);
		NORMAL = normalize(abs(det) * NORMAL - bf * grad);
	}
}
"""
