class_name RockMaker
extends RefCounted

# Natural, weathered rocks: lumpy and lopsided, with a few broad flattish faces worn into them, rounded
# irregular edges where those faces meet, and a rough, pitted skin. Never a ball and never a cut gem.
# A rock starts as a finely divided sphere stretched into an uneven oval. Broad noise pushes it into
# lumps, a handful of soft cuts at random angles flatten some sides (the cut eases in, so its edge is a
# worn curve, not a knife line, and it follows the lumps underneath, so it is never straight), the
# bottom is flattened to sit on the ground, and fine noise roughens the whole skin. Shading is part
# smooth, part faceted, so it reads as stone rather than clay.
#
# Making one costs a little script time, so a few of each size are made once and shared: every
# rock placed in the world reuses one of them, turned to face a random way (see Content.add_rock).

const CLASSES := 8          # size classes, each 1.4 times the one below
const SMALLEST := 0.4       # radius of the smallest class
const VARIANTS := 3         # shapes per size class

static var cache := {}

static func class_of(r: float) -> int:
	return clampi(int(floor(log(maxf(r, 0.05) / SMALLEST) / log(1.4))) + 1, 0, CLASSES - 1)

static func class_radius(k: int) -> float:
	return SMALLEST * pow(1.4, float(k)) * 1.0

# A shared rock (mesh + solid shape) for a rock of radius r.
static func pick(r: float, rng: RandomNumberGenerator) -> Dictionary:
	var k := class_of(r)
	var list: Array = cache.get(k, [])
	if list.size() < VARIANTS:
		var v := make(rng, class_radius(k))
		list.append(v)
		cache[k] = list
		return v
	return list[rng.randi() % list.size()]

const SUBDIV := 3           # sphere detail: 642 corners, 1280 triangles

static func make(rng: RandomNumberGenerator, r: float) -> Dictionary:
	var sphere := icosphere(SUBDIV)
	var dirs: PackedVector3Array = sphere[0]
	var tris: PackedInt32Array = sphere[1]
	# The uneven oval, turned a random way.
	var A := rng.randf_range(1.0, 1.45)     # long axis
	var B := rng.randf_range(0.7, 1.05)     # height
	var C := rng.randf_range(0.8, 1.15)     # depth
	var lean := rng.randf_range(-0.35, 0.35)
	var turn := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.15, 0.15))
	var lumps := FastNoiseLite.new()
	lumps.seed = rng.randi()
	lumps.frequency = 0.9
	lumps.fractal_octaves = 3
	var grain := FastNoiseLite.new()
	grain.seed = rng.randi()
	grain.frequency = 4.5
	grain.fractal_octaves = 2
	var strata := FastNoiseLite.new()
	strata.seed = rng.randi()
	strata.frequency = 0.8
	# Soft cuts: a broad sloping top, a few worn sides, and a flat bottom.
	var cuts: Array = []   # [normal, distance from the middle, softness]
	var top_dir := rng.randf() * TAU
	var top_tilt := rng.randf_range(0.15, 0.55)
	cuts.append([Vector3(sin(top_tilt) * cos(top_dir), cos(top_tilt), sin(top_tilt) * sin(top_dir)), rng.randf_range(0.55, 0.72), 0.1])
	var sides := rng.randi_range(2, 4)
	var a0 := rng.randf() * TAU
	for i in sides:
		var a := a0 + TAU * float(i) / float(sides) + rng.randf_range(-0.6, 0.6)
		var el := rng.randf_range(0.0, 0.85)   # leaning faces, not upright walls
		cuts.append([Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el)), rng.randf_range(0.82, 0.98), rng.randf_range(0.1, 0.2)])
	var floor_h := B * rng.randf_range(0.55, 0.8)
	# Shape every corner (worked out on a unit-sized rock, then scaled to r).
	var pos := PackedVector3Array()
	pos.resize(dirs.size())
	var dent := PackedFloat32Array()   # how far each corner sank below the lumpy oval: hollows are darker
	dent.resize(dirs.size())
	for i in dirs.size():
		var d := dirs[i]
		var p := turn * (Vector3(d.x * A, d.y * B, d.z * C))
		var dd := d * 1.7
		p *= 1.0 + 0.3 * lumps.get_noise_3dv(dd)
		p.y += lean * p.x * 0.5   # lopsided: one side stands taller
		var before := p.length()
		for cut: Array in cuts:
			var n: Vector3 = cut[0]
			var h: float = cut[1] * (1.0 + 0.08 * lumps.get_noise_3dv(dd * 2.3 + n * 5.0))   # the cut follows the lumps: never a straight edge
			var k: float = cut[2]
			var over := p.dot(n) - (h - k)
			if over > 0.0:
				p -= n * (over - k * (1.0 - exp(-over / k)))   # eases into the cut: a worn, rounded edge
		# The bottom: flattened so it sits on the ground, with a small rounded rim.
		var under := -p.y - (floor_h - 0.05)
		if under > 0.0:
			p.y += under - 0.05 * (1.0 - exp(-under / 0.05))
		# A rough, pitted skin.
		p += p.normalized() * (0.035 * grain.get_noise_3dv(d * 3.0) - 0.02 * absf(grain.get_noise_3dv(d * 7.0 + Vector3(9, 9, 9))))
		dent[i] = clampf((before - p.length()) / 0.15, 0.0, 1.0)
		pos[i] = p * r
	# Smooth normals for the worn look.
	var smooth := PackedVector3Array()
	smooth.resize(pos.size())
	for t in range(0, tris.size(), 3):
		var fa := (pos[tris[t + 1]] - pos[tris[t]]).cross(pos[tris[t + 2]] - pos[tris[t]])   # outward
		for j in 3:
			smooth[tris[t + j]] += fa
	var tone := rng.randf_range(0.86, 1.08)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	for t in range(0, tris.size(), 3):
		var ia := tris[t]
		var ib := tris[t + 1]
		var ic := tris[t + 2]
		var fn := (pos[ib] - pos[ia]).cross(pos[ic] - pos[ia])   # outward
		if fn.length() < 0.0000001:
			continue
		fn = fn.normalized()
		for idx in [ia, ic, ib]:   # Godot treats clockwise as the front
			var v := pos[idx]
			verts.append(v)
			norms.append(smooth[idx].normalized().lerp(fn, 0.45).normalized())   # part smooth, part faceted: stone, not clay
			var u := v / r
			var band := 0.9 + 0.22 * (strata.get_noise_3d(u.x * 0.6, u.y * 3.0, u.z * 0.6) + 1.0) * 0.5
			var speck := 0.93 + 0.14 * (grain.get_noise_3dv(u * 6.0) + 1.0) * 0.5
			var g := tone * band * speck * (1.0 - 0.25 * dent[idx])
			cols.append(Color(g, g * 0.98, g * 0.94))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# The solid shape: a hull round a sample of the corners.
	var hull := PackedVector3Array()
	for i in range(0, pos.size(), 4):
		hull.append(pos[i])
	var shape := ConvexPolygonShape3D.new()
	shape.points = hull
	return {"mesh": mesh, "shape": shape}

# A sphere of evenly spread triangles: [unit corner directions, triangle corner indices].
static var sphere_cache := {}
static func icosphere(levels: int) -> Array:
	if sphere_cache.has(levels):
		return sphere_cache[levels]
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := PackedVector3Array([Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)])
	for i in v.size():
		v[i] = v[i].normalized()
	var f := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for l in levels:
		var mid := {}
		var nf := PackedInt32Array()
		for k in range(0, f.size(), 3):
			var m := PackedInt32Array()
			for e in 3:
				var a := f[k + e]
				var b := f[k + (e + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not mid.has(key):
					mid[key] = v.size()
					v.append(((v[a] + v[b]) * 0.5).normalized())
				m.append(mid[key])
			nf.append_array(PackedInt32Array([f[k], m[0], m[2], f[k + 1], m[1], m[0], f[k + 2], m[2], m[1], m[0], m[1], m[2]]))
		f = nf
	sphere_cache[levels] = [v, f]
	return [v, f]
