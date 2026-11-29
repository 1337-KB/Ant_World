class_name RockMaker
extends RefCounted

# Irregular, angular rocks like broken stone: flat faces meeting at sharp edges, one sloping top
# face, a steep side, chipped corners, never a smooth ball. A rock is made by taking an uneven
# oval and cutting it with a dozen planes at random angles; what is left is a lopsided chunk. The
# faces are then split into small triangles whose corners are nudged in and out, so each face is a
# little rough instead of flat as glass.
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

# The planes that cut the rock out of space. A point is inside the rock if it is behind every plane.
static func planes_for(rng: RandomNumberGenerator, r: float) -> Array:
	var A := r * rng.randf_range(0.95, 1.5)      # long axis
	var B := r * rng.randf_range(0.6, 0.95)      # height
	var C := r * rng.randf_range(0.8, 1.2)       # depth
	var yaw := rng.randf() * TAU
	var planes: Array = []
	var out := Basis(Vector3.UP, yaw)
	# Helper: add a plane with unit normal n at a fraction of the oval's own radius in that direction.
	var add := func(n: Vector3, frac: float) -> void:
		n = n.normalized()
		var local := out.inverse() * n
		var h := sqrt(pow(A * local.x, 2) + pow(B * local.y, 2) + pow(C * local.z, 2))
		planes.append([n, h * frac])
	# A flat, slightly sunk bottom.
	add.call(Vector3.DOWN, rng.randf_range(0.55, 0.7))
	# The top: one big sloping face and one or two smaller ones.
	var slope := rng.randf_range(0.25, 0.7)
	var slope_dir := rng.randf() * TAU
	add.call(Vector3(sin(slope) * cos(slope_dir), cos(slope), sin(slope) * sin(slope_dir)), rng.randf_range(0.8, 0.92))
	for i in rng.randi_range(2, 3):
		var t := rng.randf_range(0.5, 1.1)
		var a := slope_dir + rng.randf_range(1.2, 5.0)
		add.call(Vector3(sin(t) * cos(a), cos(t), sin(t) * sin(a)), rng.randf_range(0.75, 0.95))
	# The sides: steep faces all the way round, some leaning, at uneven spacing.
	var sides := rng.randi_range(7, 9)
	var a0 := rng.randf() * TAU
	for i in sides:
		var a := a0 + TAU * float(i) / float(sides) + rng.randf_range(-0.35, 0.35)
		var el := rng.randf_range(-0.12, 0.45)
		add.call(Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el)), rng.randf_range(0.72, 0.97))
	# Chipped corners: planes that slice off an edge.
	for i in rng.randi_range(4, 5):
		var a := rng.randf() * TAU
		var el := rng.randf_range(0.1, 1.0)
		add.call(Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el)), rng.randf_range(0.62, 0.8))
	# Safety: a loose box round everything, so the shape can never run off to infinity.
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD, Vector3.UP]:
		planes.append([n, r * 2.2])
	return planes

static func make(rng: RandomNumberGenerator, r: float) -> Dictionary:
	var planes := planes_for(rng, r)
	var n := planes.size()
	# Corners: where three planes meet, if that point is behind all the others.
	var corners: Array = []   # [position, plane indices]
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var ni: Vector3 = planes[i][0]
				var nj: Vector3 = planes[j][0]
				var nk: Vector3 = planes[k][0]
				var det := ni.dot(nj.cross(nk))
				if absf(det) < 0.0001:
					continue
				var p: Vector3 = (nj.cross(nk) * float(planes[i][1]) + nk.cross(ni) * float(planes[j][1]) + ni.cross(nj) * float(planes[k][1])) / det
				var inside := true
				for m in n:
					if m == i or m == j or m == k:
						continue
					if (planes[m][0] as Vector3).dot(p) > float(planes[m][1]) + 0.001:
						inside = false
						break
				if inside:
					corners.append(p)
	# Merge corners that landed on the same spot.
	var pts: Array = []
	for p: Vector3 in corners:
		var dup := false
		for q: Vector3 in pts:
			if p.distance_to(q) < 0.02:
				dup = true
				break
		if not dup:
			pts.append(p)
	if pts.size() < 4:
		return make_fallback(rng, r)

	# Each plane that has at least three corners on it is a face. Order its corners round and fan them.
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var noise := FastNoiseLite.new()    # broad lumps
	noise.seed = rng.randi()
	noise.frequency = 0.9 / maxf(r, 0.1)
	var fine := FastNoiseLite.new()     # small chips and pits
	fine.seed = rng.randi()
	fine.frequency = 3.2 / maxf(r, 0.1)
	var strata := FastNoiseLite.new()   # the bands in the stone
	strata.seed = rng.randi()
	strata.frequency = 0.8
	for i in n:
		var pn: Vector3 = planes[i][0]
		var pd: float = planes[i][1]
		var face: Array = []
		for p: Vector3 in pts:
			if absf(pn.dot(p) - pd) < 0.02:
				face.append(p)
		if face.size() < 3:
			continue
		var c := Vector3.ZERO
		for p: Vector3 in face:
			c += p
		c /= float(face.size())
		var first: Vector3 = face[0]
		var ax: Vector3 = (first - c).normalized()
		var ay: Vector3 = pn.cross(ax)
		face.sort_custom(func(a: Vector3, b: Vector3) -> bool:
			return atan2((a - c).dot(ay), (a - c).dot(ax)) < atan2((b - c).dot(ay), (b - c).dot(ax)))
		# Cut every fan triangle into 16 small ones, then push their corners in and out. The push fades to
		# nothing at the face's edges, so faces still meet cleanly (no cracks) while their middles are rough.
		var tone := rng.randf_range(0.84, 1.1)
		var rc := {}   # each corner is shared by several small triangles, so it is worked out once
		for t in face.size():
			var tris: Array = [[c, face[t], face[(t + 1) % face.size()]]]
			for level in 2:
				var next: Array = []
				for tri: Array in tris:
					var p0: Vector3 = tri[0]
					var p1: Vector3 = tri[1]
					var p2: Vector3 = tri[2]
					var m01 := (p0 + p1) * 0.5
					var m12 := (p1 + p2) * 0.5
					var m20 := (p2 + p0) * 0.5
					next.append([p0, m01, m20])
					next.append([m01, p1, m12])
					next.append([m20, m12, p2])
					next.append([m01, m12, m20])
				tris = next
			for tri: Array in tris:
				var a: Vector3 = roughen(tri[0], pn, face, r, noise, fine, rc)
				var b: Vector3 = roughen(tri[1], pn, face, r, noise, fine, rc)
				var cc: Vector3 = roughen(tri[2], pn, face, r, noise, fine, rc)
				var fn := (b - a).cross(cc - a)
				if fn.length() < 0.00001:
					continue
				# Godot draws clockwise triangles as the front, which means this cross product must point
				# into the rock. If it points out, swap two corners.
				if fn.dot(pn) > 0.0:
					var tmp := b
					b = cc
					cc = tmp
				fn = -((b - a).cross(cc - a)).normalized()   # the outward face direction, used for lighting
				for v: Vector3 in [a, b, cc]:
					verts.append(v)
					norms.append(fn)
					# Grey with bands (strata) running through the stone, and a different shade for each face.
					var band := 0.88 + 0.3 * (strata.get_noise_3d(v.x * 0.25, v.y * 1.4, v.z * 0.25) + 1.0) * 0.5
					var speck := 0.92 + 0.16 * (fine.get_noise_3d(v.x * 4.0, v.y * 4.0, v.z * 4.0) + 1.0) * 0.5
					var g := tone * band * speck
					cols.append(Color(g, g * 0.98, g * 0.94))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array(pts)
	return {"mesh": mesh, "shape": shape}

# Moves a point on a face in or out along the face's normal. Points on the face's edge do not move at all.
static func roughen(p: Vector3, pn: Vector3, face: Array, r: float, noise: FastNoiseLite, fine: FastNoiseLite, rc: Dictionary) -> Vector3:
	if rc.has(p):
		return rc[p]
	var d := 1.0e9
	for i in face.size():
		var e0: Vector3 = face[i]
		var e1: Vector3 = face[(i + 1) % face.size()]
		var seg := e1 - e0
		var t := clampf((p - e0).dot(seg) / maxf(seg.length_squared(), 0.000001), 0.0, 1.0)
		d = minf(d, p.distance_to(e0 + seg * t))
	var w := clampf(d / (r * 0.22), 0.0, 1.0)
	var amount := noise.get_noise_3d(p.x, p.y, p.z) * r * 0.11 + fine.get_noise_3d(p.x, p.y, p.z) * r * 0.05
	var out := p + pn * amount * w
	rc[p] = out
	return out

# If the cuts ever leave nothing usable, a plain lumpy block rather than no rock at all.
static func make_fallback(rng: RandomNumberGenerator, r: float) -> Dictionary:
	var bm := BoxMesh.new()
	bm.size = Vector3(r * 1.6, r * 1.0, r * 1.4)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bm.get_mesh_arrays())
	return {"mesh": mesh, "shape": bm.create_convex_shape()}
