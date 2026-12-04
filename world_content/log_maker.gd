extends RefCounted

# Fallen logs that look like they really fell and have been lying there a while, instead of a straight
# tube with two neat cut discs and balls of moss stuck on top.
#
#   The trunk    It bows and sags a little along its length, tapers toward the top, swells and narrows
#                unevenly, is not quite round, and has settled flatter on the side it lies on.
#   The ends     The root end flares out. One end is torn off: a jagged crown of splinters around a pale,
#                ragged break. The other has rotted hollow: a dark hole with a crumbling rim.
#   The bark     Deep fissures running along the log, broken into plates (drawn by the log shader, so it
#                is sharp up close at no cost). In places the bark has fallen away and pale, grainy wood
#                shows through.
#   On it        Moss grows over the top in soft-edged patches (part of the surface, not stuck-on balls),
#                pale lichen spots the bark, a couple of snapped-off branch stubs stick out, and shelves
#                of bracket fungus grow from the sides.
#
# The mesh lies along X, centred on the origin, with the log's middle line at y = 0.
# COLOR.a tells the shader where bark is (1) and where it is bare wood, moss or rot (0).

const SEG := 36

class Parts:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

static var cache := {}
static var mat: ShaderMaterial

# A log mesh, made once per (length, radius, colour, seed) and shared.
static func get_mesh(length: float, radius: float, bark: Color, seed_v: int, hollow := true) -> ArrayMesh:
	var key := "%d_%d_%s_%d_%s" % [int(length * 10.0), int(radius * 100.0), bark.to_html(), seed_v, hollow]
	if not cache.has(key):
		cache[key] = build(length, radius, bark, seed_v, hollow)
	return cache[key]

static func material() -> ShaderMaterial:
	if mat == null:
		var sh := Shader.new()
		sh.code = SHADER
		mat = ShaderMaterial.new()
		mat.shader = sh
	return mat

static func build(length: float, radius: float, bark: Color, seed_v: int, hollow: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var nz := FastNoiseLite.new()
	nz.seed = seed_v
	nz.frequency = 1.0
	var P := Parts.new()
	var half := length * 0.5
	var R := radius
	var rows := int(length * 3.0 / maxf(R * 0.5, 0.4)) + 12
	rows = clampi(rows, 24, 140)
	var bow := rng.randf_range(-0.035, 0.035) * length
	var sag := rng.randf_range(0.0, 0.012) * length
	var ph := rng.randf() * TAU
	var a2 := rng.randf() * TAU
	var a3 := rng.randf() * TAU
	var a5 := rng.randf() * TAU
	var wood := Color(0.78, 0.62, 0.42)
	var rot := Color(0.2, 0.13, 0.08)
	var moss := Color(0.27, 0.45, 0.16)
	var lichen := Color(0.62, 0.66, 0.52)
	var centre := func(t: float) -> Vector3:
		return Vector3(-half + length * t, -sag * sin(PI * t), bow * sin(PI * t + ph * 0.2))
	var rad := func(t: float) -> float:
		var r := R * lerpf(1.0, 0.8, t) * (1.0 + 0.07 * nz.get_noise_1d(t * length * 0.35 / R))
		if t < 0.1:
			r *= 1.0 + 0.16 * pow(1.0 - t / 0.1, 2.0)   # the root end flares out a little
		return r
	# ---- The trunk ----
	var rings: Array = []   # vertex index of each row's first vertex
	for i in rows + 1:
		var t := float(i) / float(rows)
		var cen: Vector3 = centre.call(t)
		var r0: float = rad.call(t)
		rings.append(P.v.size())
		for j in SEG:
			var ang := TAU * float(j) / float(SEG)
			var radial := Vector3(0.0, cos(ang), sin(ang))
			var k := 1.0 + 0.05 * sin(2.0 * ang + a2) + 0.035 * sin(3.0 * ang + a3) + 0.02 * sin(5.0 * ang + a5)
			if radial.y < -0.5:
				k *= lerpf(1.0, 0.86, smoothstep(-0.5, -1.0, radial.y))   # settled flat where it lies
			var r := r0 * k
			var x := cen.x
			var arc := ang * R
			var q := Vector3(x / R, cos(ang) * 1.3, sin(ang) * 1.3)
			# Bark plates: low, broad bumps (the fine fissures are in the shader).
			r *= 1.0 + 0.025 * nz.get_noise_3d(q.x * 1.6, q.y * 3.0, q.z * 3.0)
			var col := Color(bark.r, bark.g, bark.b, 1.0)
			# Bark fallen away: pale grainy wood, a little sunk.
			var peel := nz.get_noise_3d(q.x * 0.9 + 40.0, q.y * 1.4, q.z * 1.4)
			if peel > 0.32 and radial.y > -0.6:
				var e := smoothstep(0.32, 0.4, peel)
				r *= 1.0 - 0.035 * e
				var grain := 0.85 + 0.15 * sin(arc * 22.0 / R + nz.get_noise_2d(x * 2.0, ang * 3.0) * 2.0)
				col = col.lerp(Color(wood.r * grain, wood.g * grain, wood.b * grain, 0.0), e)
			# Moss over the top, in soft-edged patches.
			var m := nz.get_noise_3d(q.x * 0.7 - 30.0, q.y * 1.1, q.z * 1.1) * 0.6 + 0.45 * radial.y
			if m > 0.25:
				var e2 := smoothstep(0.25, 0.42, m)
				r *= 1.0 + 0.03 * e2
				var mv := 0.8 + 0.3 * nz.get_noise_3d(q.x * 6.0, q.y * 6.0, q.z * 6.0)
				col = col.lerp(Color(moss.r * mv, moss.g * mv, moss.b * mv, 0.0), e2)
			# Pale lichen spots on bare bark.
			elif col.a > 0.9 and nz.get_noise_3d(q.x * 5.0 + 9.0, q.y * 5.0, q.z * 5.0) > 0.55:
				col = col.lerp(Color(lichen.r, lichen.g, lichen.b, 0.4), 0.7)
			P.v.append(cen + radial * r)
			P.c.append(mute(col))
			P.uv.append(Vector2(x, arc))
	for i in rows:
		for j in SEG:
			var j2 := (j + 1) % SEG
			var a0: int = rings[i] + j
			var b0: int = rings[i] + j2
			var c0: int = rings[i + 1] + j
			var d0: int = rings[i + 1] + j2
			P.idx.append_array([a0, c0, b0, b0, c0, d0])
	# ---- The torn end (top end): a crown of splinters round a pale, ragged break ----
	var last: int = rings[rows]
	var cen1: Vector3 = centre.call(1.0)
	var r1: float = rad.call(1.0)
	var spikes := PackedFloat32Array()
	for j in SEG:
		var s := rng.randf_range(0.04, 0.22)
		if rng.randf() < 0.15:
			s = rng.randf_range(0.3, 0.6)   # a few longer splinters
		spikes.append(s * r1)
	var crown_rows := 3
	var prev := last
	for k in range(1, crown_rows + 1):
		var f := float(k) / float(crown_rows)
		var start := P.v.size()
		for j in SEG:
			var base := P.v[last + j]
			var out := Vector3(0.0, base.y - cen1.y, base.z - cen1.z)
			var pull := lerpf(1.0, 0.9 - 0.3 * (spikes[j] / r1), f)
			var p := Vector3(base.x + spikes[j] * f, cen1.y + out.y * pull, cen1.z + out.z * pull)
			P.v.append(p)
			P.c.append(mute(Color(bark.r, bark.g, bark.b, 1.0).lerp(Color(wood.r, wood.g, wood.b, 0.0), f)))
			P.uv.append(Vector2(p.x, TAU * float(j) / float(SEG) * R))
		for j in SEG:
			var j2 := (j + 1) % SEG
			P.idx.append_array([prev + j, start + j, prev + j2, prev + j2, start + j, start + j2])
		prev = start
	# The broken face: dips into the log in the middle, rough and pale.
	var mid := P.v.size()
	P.v.append(cen1 + Vector3(-0.15 * r1, 0, 0))
	P.c.append(mute(Color(wood.r * 0.8, wood.g * 0.8, wood.b * 0.8, 0.0)))
	P.uv.append(Vector2(cen1.x, 0.0))
	for j in SEG:
		var j2 := (j + 1) % SEG
		P.idx.append_array([mid, prev + j2, prev + j])
	# ---- The root end: rotted hollow, or a weathered cut ----
	var first: int = rings[0]
	var cen0: Vector3 = centre.call(0.0)
	var r0e: float = rad.call(0.0)
	if hollow:
		# A ragged rim, then a dark hole that runs into the log.
		var rim := P.v.size()
		var inner := 0.6
		for j in SEG:
			var ang := TAU * float(j) / float(SEG)
			var radial := Vector3(0.0, cos(ang), sin(ang))
			var ri := r0e * inner * (1.0 + 0.12 * rng.randf_range(-1.0, 1.0))
			P.v.append(cen0 + radial * ri + Vector3(rng.randf_range(0.0, 0.12) * r0e, 0, 0))
			P.c.append(mute(Color(rot.r * 1.6, rot.g * 1.6, rot.b * 1.6, 0.0)))
			P.uv.append(Vector2(cen0.x, ang * R))
		for j in SEG:
			var j2 := (j + 1) % SEG
			P.idx.append_array([first + j, first + j2, rim + j, first + j2, rim + j2, rim + j])
		var depth := minf(length * 0.35, r0e * 2.5)
		var prev2 := rim
		for k in range(1, 4):
			var f := float(k) / 3.0
			var start := P.v.size()
			for j in SEG:
				var ang := TAU * float(j) / float(SEG)
				var radial := Vector3(0.0, cos(ang), sin(ang))
				P.v.append(cen0 + Vector3(depth * f, 0, 0) + radial * r0e * inner * lerpf(1.0, 0.6, f))
				P.c.append(mute(Color(rot.r * (1.3 - f), rot.g * (1.3 - f), rot.b * (1.3 - f), 0.0)))
				P.uv.append(Vector2(cen0.x + depth * f, ang * R))
			for j in SEG:
				var j2 := (j + 1) % SEG
				P.idx.append_array([prev2 + j, prev2 + j2, start + j, prev2 + j2, start + j2, start + j])
			prev2 = start
		var back := P.v.size()
		P.v.append(cen0 + Vector3(depth, 0, 0))
		P.c.append(Color(0.05, 0.035, 0.025, 0.0))
		P.uv.append(Vector2.ZERO)
		for j in SEG:
			P.idx.append_array([back, prev2 + (j + 1) % SEG, prev2 + j])
	else:
		var cut := P.v.size()
		P.v.append(cen0)
		P.c.append(mute(Color(wood.r * 0.7, wood.g * 0.7, wood.b * 0.7, 0.0)))
		P.uv.append(Vector2.ZERO)
		for j in SEG:
			P.idx.append_array([cut, first + j, first + (j + 1) % SEG])
	# ---- Snapped branch stubs ----
	for s in rng.randi_range(2, 3):
		var t := rng.randf_range(0.2, 0.8)
		var ang := rng.randf_range(-1.3, 1.3)   # mostly upward and to the sides
		var radial := Vector3(0.0, cos(ang), sin(ang))
		var cen: Vector3 = centre.call(t)
		var rr: float = rad.call(t)
		var dir := (radial + Vector3(rng.randf_range(-0.5, 0.5), 0.0, 0.0)).normalized()
		stub(P, cen + radial * rr * 0.85, dir, rr * rng.randf_range(0.6, 1.4), rr * rng.randf_range(0.18, 0.28), bark, wood, rng)
	# ---- Bracket fungus shelves on the sides ----
	var fungus := Color(0.86, 0.55, 0.22) if rng.randf() < 0.6 else Color(0.82, 0.76, 0.62)
	for s in rng.randi_range(2, 4):
		var t := rng.randf_range(0.15, 0.85)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var ang := side * rng.randf_range(1.2, 1.9)
		var radial := Vector3(0.0, cos(ang), sin(ang))
		var cen: Vector3 = centre.call(t)
		var rr: float = rad.call(t)
		var size := R * rng.randf_range(0.18, 0.3)
		for k in rng.randi_range(1, 3):
			shelf(P, cen + radial * rr * 0.95 + Vector3(rng.randf_range(-0.3, 0.3) * R, float(k) * size * 0.55, 0), Vector3(0, 0, radial.z).normalized(), size * (1.0 - 0.2 * float(k)), fungus)
	return finish(P)

# A snapped-off branch: tapering, with a jagged pale tip.
static func stub(P: Parts, base: Vector3, dir: Vector3, length: float, r: float, bark: Color, wood: Color, rng: RandomNumberGenerator) -> void:
	var seg := 10
	var ref := Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.UP
	var u := dir.cross(ref).normalized()
	var w := dir.cross(u).normalized()
	var rows := 4
	var starts: Array = []
	for i in rows + 1:
		var f := float(i) / float(rows)
		starts.append(P.v.size())
		for j in seg:
			var ang := TAU * float(j) / float(seg)
			var jag := 0.0
			if i == rows:
				jag = rng.randf_range(-0.25, 0.15) * length   # the break is ragged
			var p := base + dir * (length * f + jag) + (u * cos(ang) + w * sin(ang)) * r * lerpf(1.0, 0.7, f)
			P.v.append(p)
			P.c.append(mute(Color(bark.r, bark.g, bark.b, 1.0) if i < rows else Color(wood.r, wood.g, wood.b, 0.0)))
			P.uv.append(Vector2(f * length * 3.0, ang * r))
	for i in rows:
		for j in seg:
			var j2 := (j + 1) % seg
			var a0: int = starts[i] + j
			var b0: int = starts[i] + j2
			var c0: int = starts[i + 1] + j
			var d0: int = starts[i + 1] + j2
			P.idx.append_array([a0, b0, c0, b0, d0, c0])
	var tip := P.v.size()
	P.v.append(base + dir * length * 0.92)
	P.c.append(mute(Color(wood.r * 0.85, wood.g * 0.85, wood.b * 0.85, 0.0)))
	P.uv.append(Vector2.ZERO)
	for j in seg:
		P.idx.append_array([tip, starts[rows] + j, starts[rows] + (j + 1) % seg])

# A shelf of bracket fungus: a half disc sticking out from the bark, domed on top, banded in rings.
static func shelf(P: Parts, at: Vector3, out: Vector3, size: float, col: Color) -> void:
	var side := Vector3.RIGHT
	var n := 9
	var rings := 4
	var starts: Array = []
	for k in rings + 1:
		var f := float(k) / float(rings)
		starts.append(P.v.size())
		for i in n + 1:
			var a := lerpf(-PI * 0.5, PI * 0.5, float(i) / float(n))
			var dir := out * cos(a) + side * sin(a)
			var p := at + dir * size * f * (1.0 + 0.08 * sin(a * 5.0)) + Vector3.UP * size * 0.22 * (1.0 - f * f)
			var band := 0.85 + 0.2 * float(k % 2)
			var cc := col.lerp(Color(0.97, 0.93, 0.82), f * 0.5) * band
			P.v.append(p)
			P.c.append(mute(Color(cc.r, cc.g, cc.b, 0.0)))
			P.uv.append(Vector2.ZERO)
	for k in rings:
		for i in n:
			var a0: int = starts[k] + i
			var b0: int = starts[k] + i + 1
			var c0: int = starts[k + 1] + i
			var d0: int = starts[k + 1] + i + 1
			P.idx.append_array([a0, c0, b0, b0, c0, d0, a0, b0, c0, b0, d0, c0])   # both sides

static func mute(c: Color) -> Color:
	var m := Look.mute(Color(c.r, c.g, c.b))
	return Color(m.r, m.g, m.b, c.a)

# Smooth normals from the triangles, then the mesh.
static func finish(P: Parts) -> ArrayMesh:
	var nrm := PackedVector3Array()
	nrm.resize(P.v.size())
	for t in range(0, P.idx.size(), 3):
		var a := P.v[P.idx[t]]
		var b := P.v[P.idx[t + 1]]
		var c := P.v[P.idx[t + 2]]
		var fn := (c - a).cross(b - a)   # Godot draws clockwise triangles as the front
		nrm[P.idx[t]] += fn
		nrm[P.idx[t + 1]] += fn
		nrm[P.idx[t + 2]] += fn
	for i in nrm.size():
		nrm[i] = nrm[i].normalized() if nrm[i].length() > 0.0 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P.v
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_COLOR] = P.c
	arrays[Mesh.ARRAY_TEX_UV] = P.uv
	arrays[Mesh.ARRAY_INDEX] = P.idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
// UV.x runs along the log, UV.y round it (both in world units). COLOR.a: 1 where there is bark.

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
// Bark height: 0 deep in a fissure, 1 on a plate. Fissures run along the log and wander; cross
// cracks break them into plates.
void vertex() {
	// Tangents for the bark relief: along the log, and round it.
	vec3 t = vec3(1.0, 0.0, 0.0) - NORMAL * NORMAL.x;
	t = length(t) > 0.001 ? normalize(t) : vec3(0.0, 1.0, 0.0);
	TANGENT = t;
	BINORMAL = cross(t, NORMAL);
}
float bark_h(vec2 p) {
	float wob = vn(vec2(p.x * 0.15, p.y * 0.8)) * 1.2;
	float n = vn(vec2(p.x * 0.45, p.y * 4.5 + wob));
	float ridge = smoothstep(0.0, 0.35, 1.0 - abs(n * 2.0 - 1.0));
	float c = vn(vec2(p.x * 1.6, p.y * 1.1));
	float crack = smoothstep(0.0, 0.1, abs(c - 0.5));
	float fine = vn(p * vec2(4.0, 9.0));
	return clamp(ridge * (0.75 + 0.25 * crack) * (0.85 + 0.25 * fine), 0.0, 1.0);
}
void fragment() {
	vec2 p = UV;
	float h = bark_h(p);
	float e = 0.03;
	float hx = bark_h(p + vec2(e, 0.0));
	float hy = bark_h(p + vec2(0.0, e));
	float b = COLOR.a;
	// Bark: deep dark fissures and lighter plates. Bare wood, moss and rot keep their own colour.
	vec3 col = pow(COLOR.rgb, vec3(1.8)) * mix(1.0, mix(0.6, 1.1, h), b);
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(vec3(lum), col, 1.25);   // keep the browns and greens rich
	// A little grain noise everywhere, so nothing is flat colour.
	col *= 0.92 + 0.16 * vn(p * vec2(2.0, 6.0));
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.85, h * b);
	vec3 n = normalize(vec3(-(hx - h) / e * 0.06 * b, -(hy - h) / e * 0.06 * b, 1.0));
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	AO = mix(1.0, mix(0.55, 1.0, h), b);
	AO_LIGHT_AFFECT = 0.6;
}
"""
