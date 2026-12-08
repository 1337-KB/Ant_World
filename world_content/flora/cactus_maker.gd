class_name CactusMaker
extends RefCounted

# A saguaro cactus the way a real one looks: a tall column with deep vertical pleats (ribs), arms that grow out
# sideways and then curve up, a rounded top, tufts of pale spines along every rib, and a few flowers.
# The body is drawn ring by ring along a curved path, so arms bend smoothly instead of being tubes stuck together.
# A handful of variants are built once and shared by every cactus (like the trees), each turned a random way.

const VARIANTS := 5
const RIBS := 9
const SEG := 2          # sides per rib: more is smoother and heavier
static var cache: Array = []
static var body_mat: StandardMaterial3D
static var spine_mat: ShaderMaterial

static func body_material() -> StandardMaterial3D:
	if body_mat == null:
		body_mat = StandardMaterial3D.new()
		body_mat.vertex_color_use_as_albedo = true
		body_mat.roughness = 0.8
		body_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return body_mat

static func spine_material() -> ShaderMaterial:
	if spine_mat == null:
		spine_mat = ShaderMaterial.new()
		spine_mat.shader = FoliageCards.material().shader
		spine_mat.set_shader_parameter("leaf_tex", FoliageCards.needle_texture())
		spine_mat.set_shader_parameter("sway", 0.0)
	return spine_mat

# A smooth curve through the points (Catmull-Rom), `per` steps between each pair.
static func smooth(pts: Array, per: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in pts.size() - 1:
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, pts.size() - 1)]
		for s in per:
			var t := float(s) / float(per)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[pts.size() - 1])
	return out

# One ribbed limb along `path`, with a rounded end. Spine tufts are added to `sb` along the rib crests.
static func limb(b: Flora.Builder, sb: Flora.Builder, path: Array[Vector3], r: float, flare: float, dark: Color, light: Color, rng: RandomNumberGenerator) -> void:
	var n := path.size()
	# Rings: the path itself, then a few more past its end that close it into a dome.
	var centres: Array[Vector3] = []
	var radii: Array[float] = []
	var tans: Array[Vector3] = []
	for i in n:
		var a := path[maxi(i - 1, 0)]
		var c := path[mini(i + 1, n - 1)]
		var t := (c - a).normalized()
		centres.append(path[i])
		tans.append(t)
		var f := float(i) / float(n - 1)
		radii.append(r * (1.0 + flare * (1.0 - f) * (1.0 - f)))
	var last_t := tans[n - 1]
	for phi in [0.4, 0.8, 1.15, 1.4, 1.54]:
		centres.append(path[n - 1] + last_t * r * sin(phi))
		tans.append(last_t)
		radii.append(r * cos(phi))
	var m := RIBS * SEG
	var first := b.verts.size()
	# Walk a frame along the limb so the ribs never twist.
	var u := (tans[0].cross(Vector3.UP) if tans[0].cross(Vector3.UP).length() > 0.2 else tans[0].cross(Vector3.RIGHT)).normalized()
	for i in centres.size():
		var t: Vector3 = tans[i]
		u = (u - t * u.dot(t)).normalized()
		var v := t.cross(u).normalized()
		var tone := rng.randf_range(-0.04, 0.04)
		for j in m:
			var th := TAU * float(j) / float(m)
			var crest := 0.5 + 0.5 * cos(float(RIBS) * th)   # 1 on a rib, 0 in the groove between
			var dir := u * cos(th) + v * sin(th)
			var rad := radii[i] * (0.88 + 0.24 * crest)
			b.verts.append(centres[i] + dir * rad)
			b.norms.append(dir)
			var c := dark.lerp(light, crest * crest)
			b.cols.append(Look.mute(Color(c.r + tone, c.g + tone, c.b + tone * 0.5)))
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, 1.0))
		# Spine tufts on every rib, every other ring (not on the dome).
		if i % 2 == 1 and i < n:
			for k in RIBS:
				var th2 := TAU * float(k) / float(RIBS)
				var d2 := u * cos(th2) + v * sin(th2)
				sb.add_card(centres[i] + d2 * (radii[i] * 1.12 + 0.04), 0.55, Color(0.93, 0.88, 0.62), d2)
	for i in centres.size() - 1:
		for j in m:
			var a0 := first + i * m + j
			var b0 := first + i * m + (j + 1) % m
			var c0 := first + (i + 1) * m + j
			var d0 := first + (i + 1) * m + (j + 1) % m
			b.idx.append_array([a0, c0, b0, b0, c0, d0])

static func make(rng: RandomNumberGenerator) -> Dictionary:
	var h := rng.randf_range(12.0, 19.0)
	var r := rng.randf_range(1.3, 1.7)
	var dark := Color(0.09, 0.27, 0.13)
	var light := Color(0.24, 0.50, 0.25)
	var b := Flora.Builder.new()
	var sb := Flora.Builder.new()
	# The trunk: nearly straight, with a very slight lean and sway.
	var lean := Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5))
	var trunk: Array = []
	for i in 7:
		var f := float(i) / 6.0
		trunk.append(Vector3(0, 0, 0) + Vector3(0, h * f, 0) + lean * f * f * 1.2)
	limb(b, sb, smooth(trunk, 4), r, 0.22, dark, light, rng)
	# Arms: out from the trunk, a bend, then straight up. Usually two, sometimes one or three.
	var roll := rng.randf()
	var arms := 2 if roll < 0.6 else (1 if roll < 0.8 else 3)
	var facing := rng.randf() * TAU
	for a in arms:
		var ang := facing + TAU * float(a) / float(arms) + rng.randf_range(-0.5, 0.5)
		var out := Vector3(cos(ang), 0.0, sin(ang))
		var ay := h * rng.randf_range(0.35, 0.62)
		var reach := r * rng.randf_range(2.2, 3.2)
		var rise := h * rng.randf_range(0.28, 0.45)
		var ar := r * rng.randf_range(0.5, 0.6)
		var base := lean * (ay / h) * (ay / h) * 1.2
		var pts: Array = [
			base + out * r * 0.2 + Vector3(0, ay, 0),
			base + out * (reach * 0.45) + Vector3(0, ay + 0.15 * r, 0),
			base + out * reach + Vector3(0, ay + 0.9 * r, 0),
			base + out * (reach + 0.1 * r) + Vector3(0, ay + 0.9 * r + rise * 0.5, 0),
			base + out * (reach + 0.05 * r) + Vector3(0, ay + 0.9 * r + rise, 0),
		]
		limb(b, sb, smooth(pts, 4), ar, 0.0, dark, light, rng)
		# A flower on top of each arm now and then.
		if rng.randf() < 0.5:
			var tip: Vector3 = pts[4] + Vector3(0, ar * 1.0, 0)
			Flora.ball(b, 0.28, tip, Vector3(1, 0.6, 1), Color(0.98, 0.78, 0.2) if rng.randf() < 0.5 else Color(0.95, 0.4, 0.6), 6, 3)
	if rng.randf() < 0.6:
		Flora.ball(b, 0.32, Vector3(0, h + r * 1.2, 0) + lean * 1.2, Vector3(1, 0.6, 1), Color(0.95, 0.4, 0.6), 6, 3)
	return {"body": b.build(), "spines": sb.build(), "h": h, "r": r, "reach": r * 3.4}


# ---------- Small ground cacti (flora kinds "barrel cactus" and "saguaro") ----------
# Built into one vertex-coloured mesh with the other ground plants. Ribbed like the big saguaro, with little
# cream thorns standing off every rib. kind 0 is a squat barrel, kind 1 a small saguaro with two arms.

static func thorn(b: Flora.Builder, pos: Vector3, dir: Vector3, length: float) -> void:
	var q := Quaternion(Vector3.UP, dir.normalized())
	Flora.rod(b, 0.0, 0.014, length, pos, Color(0.92, 0.86, 0.62), 3, Basis(q))

static func fill_small(b: Flora.Builder, kind: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + kind
	var sb := Flora.Builder.new()   # the big cactus's spine cards are not used for the small ones
	var dark := Color(0.08, 0.25, 0.14)
	var light := Color(0.26, 0.50, 0.28)
	if kind == 0 or kind == 2:
		var r := 0.55
		var path: Array[Vector3] = [Vector3(0, 0.05, 0), Vector3(0, 0.2, 0), Vector3(0, 0.34, 0)]
		limb(b, sb, path, r, 0.0, dark, light, rng)
		# Thorns on the shoulder of every rib.
		for ring in 3:
			var el := 0.15 + 0.5 * float(ring)
			for k in RIBS:
				var a := TAU * float(k) / float(RIBS) + 0.3 * float(ring)
				var d := Vector3(cos(a) * cos(el), sin(el) * 0.9, sin(a) * cos(el)).normalized()
				thorn(b, Vector3(0, 0.3, 0) + d * r * 1.1, d, 0.16)
		if kind == 2:
			crown(b, rng)
		return
	var h := 2.4
	var r := 0.22
	var trunk: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0.02, h * 0.35, 0), Vector3(0.0, h * 0.7, 0.02), Vector3(0, h - r, 0)]
	limb(b, sb, smooth(trunk, 3), r, 0.2, dark, light, rng)
	for a in 2:
		var out := Vector3(1, 0, 0) if a == 0 else Vector3(-0.9, 0, 0.3)
		var ay := 0.9 + 0.3 * float(a)
		var pts: Array = [
			Vector3(0, ay, 0) + out * r * 0.2,
			Vector3(0, ay + 0.04, 0) + out * 0.35,
			Vector3(0, ay + 0.3, 0) + out * 0.65,
			Vector3(0, ay + 0.6, 0) + out * 0.7,
			Vector3(0, ay + 0.95, 0) + out * 0.7,
		]
		limb(b, sb, smooth(pts, 3), r * 0.58, 0.0, dark, light, rng)
	for i in 3:
		var y := 0.5 + float(i) * 0.7
		for k in RIBS:
			var a := TAU * float(k) / float(RIBS) + 0.4 * float(i)
			var d := Vector3(cos(a), 0.15, sin(a))
			thorn(b, Vector3(0, y, 0) + Vector3(cos(a), 0, sin(a)) * r * 1.05, d, 0.12)
	# A saguaro flower: waxy, creamy white, with a yellow heart.
	Flora.petal_ring(b, 7, Vector3(0, h + 0.02, 0), 0.16, 0.08, 0.6, 0.0, Color(0.86, 0.84, 0.7), Color(0.97, 0.96, 0.9))
	Flora.ball(b, 0.05, Vector3(0, h + 0.06, 0), Vector3(1, 0.7, 1), Color(0.92, 0.78, 0.25), 6, 3)

# A barrel cactus in bloom: a ring of cup-shaped flowers round the crown, as they really grow, each with
# glossy petals (yellow at the tips, flushed red-orange toward the middle) and a tuft of stamens.
static func crown(b: Flora.Builder, rng: RandomNumberGenerator) -> void:
	var n := 7
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf_range(-0.12, 0.12)
		var out := Vector3(cos(a), 0, sin(a))
		var c := Vector3(0, 0.86, 0) + out * 0.2
		var tilt := (Vector3.UP * 0.8 + out * 0.6).normalized()
		var side := tilt.cross(out).normalized()
		var fwd := side.cross(tilt).normalized()
		var tip := Color(1.0, 0.86, 0.05).lerp(Color(1.0, 0.5, 0.0), rng.randf() * 0.7)
		for k in 9:
			var pa := TAU * float(k) / 9.0 + rng.randf() * 0.2
			var dir := (fwd * cos(pa) + side * sin(pa)).normalized()
			# Petals open upward from the base, a cup about as wide as it is deep.
			Flora.petal(b, c, (dir + tilt * 0.9).normalized(), rng.randf_range(0.14, 0.18), 0.07, 0.25, 0.0, Color(0.85, 0.1, 0.02), tip)
		Flora.ball(b, 0.035, c + tilt * 0.05, Vector3(1, 0.7, 1), Color(0.95, 0.85, 0.35), 5, 3)
