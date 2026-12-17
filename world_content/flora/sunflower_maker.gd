class_name SunflowerMaker
extends RefCounted

# Sunflowers for the plains (content.gd region_sunflowers): 5 to 8 ant lengths tall, a few times the height of the
# meadow flowers, so a stand of them stands out over the grass. A tall hairy stem that bends over at the top, big heart
# leaves spiralling up it (steps to climb), and a heavy head that nods towards the east, the way real sunflowers
# face the morning sun: a ring of golden ray petals around a dark seed disc with its seeds in the golden-angle
# spiral, and green bracts behind. A handful of variants are built once and shared (like the cacti). Kept light
# (about 1,200 triangles), with simple solid shapes (content.gd add_sunflower): you can climb the stem and stand on
# the head.

const VARIANTS := 5
const GOLDEN := 2.39996       # the golden angle (radians): how sunflower seeds are packed
static var cache: Array = []
static var mat: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true   # vertex colours are written as normal (sRGB) colours, like the other flowers
		mat.roughness = 0.85
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # petals and leaves are single sheets
	return mat

## One of the shared sunflowers (made on first use).
static func pick(rng: RandomNumberGenerator) -> Dictionary:
	if cache.size() < VARIANTS:
		var v := make(rng)
		cache.append(v)
		return v
	return cache[rng.randi() % cache.size()]

## {"mesh", "h" (height to the head), "reach" (how far it spreads from the stem)}. Built facing +X (east).
static func make(rng: RandomNumberGenerator) -> Dictionary:
	var h := rng.randf_range(5.0, 8.0)
	var k := h / 13.0             # the head and leaves grow with the plant
	var b := Flora.Builder.new()
	var stem_c := Color(0.29, 0.44, 0.16)
	var stem_hi := Color(0.42, 0.55, 0.24)
	# The stem: nearly straight, then bending over towards the east at the top, under the weight of the head.
	var bend := rng.randf_range(1.2, 2.2) * k
	var pts: Array[Vector3] = []
	var n := 6
	for i in n + 1:
		var f := float(i) / float(n)
		var lean := pow(f, 3.0) * bend
		pts.append(Vector3(lean, h * f, rng.randf_range(-0.08, 0.08) * f))
	for i in n:
		var a: Vector3 = pts[i]
		var c: Vector3 = pts[i + 1]
		var axis := c - a
		var f := float(i) / float(n)
		var r0 := lerpf(0.5, 0.3, f) * k
		var r1 := lerpf(0.5, 0.3, float(i + 1) / float(n)) * k
		var tilt := Basis(Quaternion(Vector3.UP, axis.normalized()))
		Flora.rod(b, r1, r0 * 1.04, axis.length() + 0.05, a, stem_c.lerp(stem_hi, 0.3 * float(i % 2)), 6, tilt)
	# Big heart-shaped leaves spiralling up the stem, smaller towards the top. A short stalk holds each out.
	var leaves := rng.randi_range(5, 7)
	var turn := rng.randf() * TAU
	for i in leaves:
		var f := lerpf(0.1, 0.78, float(i) / float(leaves - 1))
		var at := pts[int(f * float(n))]
		turn += GOLDEN
		var dir := Vector3(cos(turn), 0.0, sin(turn))
		var size := lerpf(4.0, 2.2, f) * k * rng.randf_range(0.9, 1.1)
		var stalk_end := at + dir * size * 0.2 + Vector3(0, size * 0.08, 0)
		Flora.petal(b, stalk_end, dir, size, size * 0.78, 0.25, 0.55, Color(0.17, 0.36, 0.1), Color(0.26, 0.47, 0.15))
	# The head, built facing up, then turned to face east and a little down, at the top of the stem.
	var hb := Flora.Builder.new()
	head(hb, k, rng)
	var down := deg_to_rad(rng.randf_range(15.0, 35.0))
	var face := Vector3(cos(down), -sin(down), 0.0).normalized()
	var top: Vector3 = pts[n]
	var xf := Transform3D(Basis(Quaternion(Vector3.UP, face)), top + face * 0.5 * k)
	merge(b, hb, xf)
	return {"mesh": b.build(), "h": h, "reach": 4.8 * k + bend, "top": top, "head": xf.origin, "face": face,
		"head_r": 2.2 * k * 1.6, "stem_r": 0.5 * k}

# The head, facing up (+Y), centred on the origin: seed disc, golden ray petals, green bracts behind.
static func head(b: Flora.Builder, k: float, rng: RandomNumberGenerator) -> void:
	var disc := 2.2 * k
	var dark := Color(0.2, 0.11, 0.05)
	var green := Color(0.27, 0.4, 0.15)
	# The disc and the head's back, as one smooth surface: from the back's middle out to the rim, then in over the
	# domed face to the centre.
	Flora.lathe(b, Vector3.ZERO, [
		[0.0, -0.95 * k, green.darkened(0.15)],
		[0.6 * disc, -0.75 * k, green],
		[1.02 * disc, -0.3 * k, green],
		[1.06 * disc, -0.05 * k, dark.lerp(green, 0.4)],
		[0.95 * disc, 0.12 * k, dark],
		[0.5 * disc, 0.3 * k, dark.lightened(0.05)],
		[0.0, 0.36 * k, Color(0.32, 0.26, 0.08)],
	], 16)
	# Seeds in the golden-angle spiral: olive-gold in the young middle, dark brown towards the rim.
	var seeds := 34
	for i in seeds:
		var u := sqrt(float(i) / float(seeds))
		var a := float(i) * GOLDEN
		var r := u * disc * 0.93
		var y := lerpf(0.36, 0.12, u * u) * k + 0.03 * k
		var c := Color(0.4, 0.33, 0.1).lerp(Color(0.12, 0.07, 0.03), smoothstep(0.15, 0.6, u))
		if i % 3 == 0:
			c = c.lightened(0.12)
		Flora.ball(b, 0.16 * k * (0.7 + 0.5 * u), Vector3(cos(a) * r, y, sin(a) * r), Vector3(1, 0.6, 1), c, 4, 2)
	# Two rings of ray petals, the back ring a shade deeper and a little lower.
	var count := 17
	var phase := rng.randf() * TAU
	var first := b.cols.size()
	for ring in 2:
		for i in count:
			var a := phase + TAU * (float(i) + 0.5 * float(ring)) / float(count)
			var dir := Vector3(cos(a), 0.0, sin(a))
			var length := (2.5 if ring == 0 else 2.2) * k * rng.randf_range(0.9, 1.08)
			var c0 := Color(0.93, 0.64, 0.05) if ring == 0 else Color(0.85, 0.52, 0.04)
			var c1 := Color(1.0, 0.82, 0.18) if ring == 0 else Color(0.95, 0.7, 0.1)
			Flora.petal(b, dir * disc * 0.9 + Vector3(0, -0.04 * k - 0.1 * k * float(ring), 0), dir, length, 0.95 * k, 0.12, 0.3 + 0.1 * float(ring), c0, c1)
	# The petals keep their full gold: the muted palette every other plant gets (Look.mute, used by Flora.petal)
	# turns them ochre, and a sunflower is meant to be the brightest thing on the plains.
	var lo := 1.0
	var hi := 0.0
	for i in range(first, b.cols.size()):
		lo = minf(lo, b.cols[i].v)
		hi = maxf(hi, b.cols[i].v)
	for i in range(first, b.cols.size()):
		var t := (b.cols[i].v - lo) / maxf(hi - lo, 0.001)
		b.cols[i] = Color(0.98, 0.62, 0.02).lerp(Color(1.0, 0.84, 0.16), t)
	# Pointed green bracts behind the petals.
	for i in 10:
		var a := phase + TAU * (float(i) + 0.25) / 10.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		Flora.petal(b, dir * disc * 0.75 + Vector3(0, -0.42 * k, 0), dir, 1.4 * k, 0.55 * k, -0.15, 0.5, green.darkened(0.1), green.lightened(0.1))

# Adds everything in `from` to `into`, moved by `xf`.
static func merge(into: Flora.Builder, from: Flora.Builder, xf: Transform3D) -> void:
	var base := into.verts.size()
	for i in from.verts.size():
		into.verts.append(xf * from.verts[i])
		into.norms.append((xf.basis * from.norms[i]).normalized())
		into.cols.append(from.cols[i])
		into.uvs.append(from.uvs[i] if i < from.uvs.size() else Vector2.ZERO)
		into.uv2s.append(from.uv2s[i] if i < from.uv2s.size() else Vector2(0.0, 1.0))
	for j in from.idx:
		into.idx.append(base + j)
