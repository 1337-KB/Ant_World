extends RefCounted

# Fallen logs that look like they really fell and have been lying there a while, instead of a straight
# tube with two neat cut discs and balls of moss stuck on top.
#
#   The trunk    It bows and sags a little along its length, tapers toward the top, swells and narrows
#                unevenly, is not quite round, and has settled flatter on the side it lies on.
#   The ends     Uneven breaks expose recessed heartwood, growth rings and drying splits, edged by
#                short splinters. The root end flares out and can have a dark, rotted hollow.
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
	var uv2 := PackedVector2Array()   # trunk: (bare wood, moss); x = -7 marks planar end grain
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
			var ridge := pow(0.5 + 0.5 * sin(ang * 11.0 + a3 + 0.6 * nz.get_noise_1d(q.x * 0.5)), 4.0)
			r *= 1.0 + 0.055 * nz.get_noise_3d(q.x * 0.45, q.y * 3.0, q.z * 3.0) - 0.04 * ridge
			# Breaks follow the fibres, rather than forming an even, saw-cut rim.
			var rag := 0.12 * sin(ang * 3.0 + a2) + 0.08 * sin(ang * 7.0 + a5)
			var splinter := 0.25 * pow(maxf(0.0, sin(ang * 5.0 + a3)), 12.0)
			x += r0 * (rag + splinter) * smoothstep(0.88, 1.0, t)
			x += r0 * rag * (1.0 - smoothstep(0.0, 0.1, t))
			# Bark fallen away (a little sunk) and moss over the top (a little raised). The shader draws both,
			# with sharp ragged edges; the mesh only gets their amounts.
			var peel := nz.get_noise_3d(q.x * 0.9 + 40.0, q.y * 1.4, q.z * 1.4)
			if radial.y < -0.6:
				peel -= 1.0
			r *= 1.0 - 0.035 * smoothstep(0.32, 0.4, peel)
			var m := nz.get_noise_3d(q.x * 0.7 - 30.0, q.y * 1.1, q.z * 1.1) * 0.65 + 0.3 * radial.y - 0.1
			r *= 1.0 + 0.03 * smoothstep(0.25, 0.42, m)
			var col := Color(bark.r, bark.g, bark.b, 1.0)
			P.uv2.append(Vector2(peel, m))
			P.v.append(Vector3(x, cen.y, cen.z) + radial * r)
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
	# ---- Torn end, with a recessed, uneven face and an intact bark rim ----
	var last: int = rings[rows]
	var cen1: Vector3 = centre.call(1.0)
	var r1: float = rad.call(1.0)
	end_face(P, last, cen1, r1, 1.0, wood, a5)
	# ---- The root end: rotted hollow, or a weathered cut ----
	var first: int = rings[0]
	var cen0: Vector3 = centre.call(0.0)
	var r0e: float = rad.call(0.0)
	if hollow:
		# A ragged rim, then a dark hole that runs into the log.
		while P.uv2.size() < P.v.size():
			P.uv2.append(Vector2(-9.0, -9.0))
		var edge := P.v.size()
		for j in SEG:
			P.v.append(P.v[first + j])
			P.c.append(mute(Color(wood.r, wood.g, wood.b, 0.0)))
			var offset := (P.v[first + j] - cen0) / r0e
			P.uv.append(Vector2(offset.y, offset.z))
			P.uv2.append(Vector2(-7.0, 0.0))
		var rim := P.v.size()
		var inner := 0.6
		for j in SEG:
			var ang := TAU * float(j) / float(SEG)
			var radial := Vector3(0.0, cos(ang), sin(ang))
			var ri := r0e * inner * (1.0 + 0.12 * rng.randf_range(-1.0, 1.0))
			P.v.append(cen0 + radial * ri + Vector3(rng.randf_range(0.0, 0.12) * r0e, 0, 0))
			P.c.append(mute(Color(rot.r * 1.6, rot.g * 1.6, rot.b * 1.6, 0.0)))
			P.uv.append(Vector2(radial.y, radial.z) * ri / r0e)
			P.uv2.append(Vector2(-7.0, 0.0))
		for j in SEG:
			var j2 := (j + 1) % SEG
			P.idx.append_array([edge + j, edge + j2, rim + j, edge + j2, rim + j2, rim + j])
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
		end_face(P, first, cen0, r0e, -1.0, wood.darkened(0.12), a2)
	# ---- Snapped branch stubs ----
	for s in rng.randi_range(2, 3):
		var t := rng.randf_range(0.2, 0.8)
		var ang := rng.randf_range(0.65, 1.65) * (1.0 if s % 2 == 0 else -1.0)
		var radial := Vector3(0.0, cos(ang), sin(ang))
		var cen: Vector3 = centre.call(t)
		var rr: float = rad.call(t)
		var dir := (radial + Vector3(rng.randf_range(-0.5, 0.5), 0.0, 0.0)).normalized()
		stub(P, cen + radial * rr * 0.8, dir, rr * rng.randf_range(0.5, 1.0), rr * rng.randf_range(0.23, 0.33), bark, wood, rng)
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

static func end_face(P: Parts, rim: int, centre: Vector3, radius: float, outward: float, wood: Color, phase: float) -> void:
	while P.uv2.size() < P.v.size():
		P.uv2.append(Vector2(-9.0, -9.0))
	var previous := -1
	for k in 8:
		var f := 1.0 if k == 0 else 0.94 * (1.0 - float(k - 1) / 7.0)
		var start := P.v.size()
		for j in SEG:
			var ang := TAU * float(j) / float(SEG)
			var outer := P.v[rim + j]
			var p := centre.lerp(outer, f)
			p.x -= outward * radius * (0.18 * (1.0 - f) + 0.045 * sin(ang * 7.0 + phase) * sin(PI * f))
			var col := wood.lerp(Color(0.46, 0.3, 0.17), (1.0 - f) * 0.55)
			if k == 0:
				col = P.c[rim + j]
			else:
				col = mute(Color(col.r, col.g, col.b, 0.0))
			P.v.append(p)
			P.c.append(col)
			P.uv.append(Vector2((p.y - centre.y) / radius, (p.z - centre.z) / radius))
			P.uv2.append(Vector2(-7.0, 0.0))
		if previous >= 0:
			for j in SEG:
				var j2 := (j + 1) % SEG
				var a := previous + j
				var b := previous + j2
				var c := start + j
				var d := start + j2
				P.idx.append_array([a, c, b, b, c, d] if outward > 0.0 else [a, b, c, b, d, c])
		previous = start
	var middle := P.v.size()
	P.v.append(centre - Vector3(outward * radius * 0.18, 0, 0))
	var heart := mute(wood.lerp(Color(0.46, 0.3, 0.17), 0.55))
	P.c.append(Color(heart.r, heart.g, heart.b, 0.0))
	P.uv.append(Vector2.ZERO)
	P.uv2.append(Vector2(-7.0, 0.0))
	for j in SEG:
		var a := previous + j
		var b := previous + (j + 1) % SEG
		P.idx.append_array([middle, b, a] if outward > 0.0 else [middle, a, b])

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
	while P.uv2.size() < P.v.size():
		P.uv2.append(Vector2(-9.0, -9.0))
	var cap := P.v.size()
	for j in seg:
		var p := P.v[int(starts[rows]) + j]
		P.v.append(p)
		P.c.append(mute(Color(wood.r, wood.g, wood.b, 0.0)))
		var offset := p - (base + dir * length)
		P.uv.append(Vector2(offset.dot(u), offset.dot(w)) / (r * 0.7))
		P.uv2.append(Vector2(-7.0, 0.0))
	var tip := P.v.size()
	P.v.append(base + dir * length * 0.92)
	P.c.append(mute(Color(wood.r * 0.85, wood.g * 0.85, wood.b * 0.85, 0.0)))
	P.uv.append(Vector2.ZERO)
	P.uv2.append(Vector2(-7.0, 0.0))
	for j in seg:
		P.idx.append_array([tip, cap + j, cap + (j + 1) % seg])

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
	while P.uv2.size() < P.v.size():
		P.uv2.append(Vector2(-9.0, -9.0))   # the ends, stubs and fungus: no patches
	arrays[Mesh.ARRAY_TEX_UV2] = P.uv2
	arrays[Mesh.ARRAY_INDEX] = P.idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://visuals/appear.gdshaderinc"
// UV.x runs along the log, UV.y round it (both in world units). COLOR.a: 1 where there is bark.
// UV2 (trunk only): how bare (x) and how mossy (y) it is there; the edges are drawn sharp and ragged here.
// The bark is the same recipe as the trees and the cabin's logs (oak_tree.gd, cabin.gd): grain streaks and
// fibre along the wood, soft plates and long thin fissures, only older and greyer, with deeper cracks.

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
// a: along the wood, r: round it.
float grain(float a, float r) {
	float wander = vn(vec2(r * 0.6, a * 0.08)) * 1.5;
	vec2 g = vec2(r * 9.0 + wander, a * 0.25);
	return vn(g) * 0.6 + vn(g * vec2(2.3, 2.0) + 9.0) * 0.4;
}
float fissures(float a, float r) {
	float wob = vn(vec2(r * 1.5, a * 0.5)) * 0.6;
	float c = abs(vn(vec2(r * 3.0 + wob, a * 0.18) + 4.0) - 0.5);
	float runs = smoothstep(0.4, 0.6, vn(vec2(r * 1.2, a * 0.35) + 21.0));
	return smoothstep(0.04, 0.008, c) * runs;
}
float cross_cracks(float a, float r) {
	float c = abs(vn(vec2(a * 1.3, r * 0.35) + 7.0) - 0.5);
	return smoothstep(0.03, 0.008, c) * smoothstep(0.55, 0.7, vn(vec2(a * 0.5, r * 1.5) + 3.0));
}

void fragment() {
	appear_dither(FRAGCOORD.xy);
	float a = UV.x;
	float r = UV.y;
	vec3 base = COLOR.rgb;
	float barky = step(0.5, COLOR.a);
	bool trunk = UV2.x > -5.0;
	// Small jitter so patch edges are ragged, not smooth curves.
	float jit = vn(vec2(a, r) * 6.0) * 0.6 + vn(vec2(a, r) * 17.0) * 0.4 - 0.5;
	float bare = trunk ? smoothstep(0.33, 0.35, UV2.x + jit * 0.08) : 0.0;
	float moss = trunk ? smoothstep(0.23, 0.42, UV2.y + jit * 0.06) : 0.0;
	// Old bark: grain, fibre, plates, fissures and cross cracks, weathered toward grey.
	float g = grain(a, r);
	float fine = vn(vec2(r * 34.0, a * 0.9)) * 0.6 + vn(vec2(r * 70.0, a * 2.0)) * 0.4;
	float plates = vn(vec2(r * 0.7, a * 0.12) + 5.0);
	float fis = max(fissures(a, r), cross_cracks(a, r) * 0.8);
	vec3 bark = base * vec3(0.97, 0.93, 0.8) * (0.72 + 0.42 * g + 0.25 * (fine - 0.5)) * (0.9 + 0.2 * plates);
	float lum = dot(bark, vec3(0.3, 0.55, 0.15));
	bark = mix(vec3(lum) * vec3(1.02, 1.0, 0.95), bark, 1.15);
	bark = mix(bark, vec3(lum) * vec3(1.05, 1.03, 0.98), 0.2 + 0.2 * smoothstep(0.4, 0.8, plates));   // dead and weathered
	bark *= 1.0 - fis * 0.5;
	// Lichen: pale grey-green crusts in crisp blotches on the upper bark.
	float lich = smoothstep(0.82, 0.9, vn(vec2(a, r) * 7.0 + 13.0) * 0.75 + vn(vec2(a, r) * 23.0) * 0.25) * smoothstep(0.0, 0.3, UV2.y);
	bark = mix(bark, vec3(0.6, 0.63, 0.5) * (0.8 + 0.35 * vn(vec2(a, r) * 60.0)), lich * 0.9 * (1.0 - fis));
	// Bare wood: pale, silvered, with tight grain streaks and a few deep checks.
	float wg = vn(vec2(r * 26.0, a * 0.6)) * 0.7 + vn(vec2(r * 60.0, a * 1.5)) * 0.3;
	float check = smoothstep(0.03, 0.01, abs(vn(vec2(r * 4.0, a * 0.15) + 31.0) - 0.5));
	vec3 wood = vec3(0.62, 0.54, 0.43) * (0.78 + 0.35 * wg) * (1.0 - check * 0.6);
	wood = mix(wood, vec3(dot(wood, vec3(0.33))) * vec3(1.0, 0.98, 0.95), 0.35);
	// The bark lifts at the edge of a bare patch: a dark rim.
	float rim = trunk ? smoothstep(0.29, 0.33, UV2.x + jit * 0.08) * (1.0 - bare) : 0.0;
	// Moss: a dense pile of tiny tufts, darker in the hollows, with lighter tips.
	float tuft = vn(vec2(a, r) * 38.0) * 0.6 + vn(vec2(a, r) * 90.0) * 0.4;
	vec3 mosscol = mix(vec3(0.17, 0.24, 0.08), vec3(0.36, 0.45, 0.17), tuft * tuft) * (0.8 + 0.3 * vn(vec2(a, r) * 3.0));
	vec3 col = mix(bark, wood, bare);
	col *= 1.0 - rim * 0.4;
	col = mix(col, mosscol, moss);
	// The ends, stubs and fungus keep their own colour, with a little grain.
	vec3 other = base * (0.88 + 0.2 * vn(vec2(a, r) * 9.0));
	float end_relief = 0.6;
	if (UV2.x > -7.5 && UV2.x < -6.5) {
		vec2 p = UV - vec2(0.045, -0.035);
		float angle = atan(p.y, p.x);
		float dist = length(p * vec2(1.0, 1.06));
		float warped = dist + 0.018 * sin(angle * 3.0 + dist * 5.0) + 0.012 * vn(p * 12.0);
		float rings = sin(warped * 92.0);
		float aa = min(fwidth(warped * 92.0), 1.0);
		float latewood = smoothstep(0.45 - aa, 0.95 + aa, rings);
		float split = smoothstep(0.992, 0.999, sin(angle * 5.0 + 0.6 * sin(angle * 3.0))) * smoothstep(0.25, 0.65, dist);
		float fibres = vn(p * 80.0);
		other = base * (0.93 + 0.12 * fibres - 0.22 * latewood) * (1.0 - 0.65 * split);
		end_relief = 0.6 - 0.08 * latewood - 0.35 * split;
	}
	col = trunk ? col : mix(other, bark, barky);
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));   // worked out in display colours, like the vertex colours
	ROUGHNESS = mix(mix(0.88, 0.8, bare), 1.0, moss);
	SPECULAR = mix(0.4, 0.15, moss);
	// Bump: bark relief, the step down to bare wood, and the moss pile.
	float h = trunk || barky > 0.5 ? (0.55 + g * 0.3 - fis * 0.9) * (1.0 - bare) + (0.35 + wg * 0.15 - check * 0.4) * bare : end_relief;
	h = mix(h, 0.75 + tuft * 0.35, moss);
	float bump = 0.08 * (1.0 - smoothstep(15.0, 50.0, length(VERTEX)));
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
	AO = mix(1.0, 0.6, fis * (1.0 - bare)) * mix(1.0, 0.8, moss * (1.0 - tuft));
	AO_LIGHT_AFFECT = 0.5;
}
"""
