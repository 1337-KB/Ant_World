extends RefCounted

# Sculpt: shapes a creature's parts from signed distance fields and turns them into smooth, detailed meshes.
#
# A part is described as a field: for any point, how far it is from the part's surface (negative inside). Simple
# shapes (spheres, ellipsoids, round cones) are blended with smooth unions, so parts grow into each other with soft
# fillets, the way cuticle does, instead of meeting at a seam. sculpt() finds the surface on a grid (surface nets, only
# near the surface, so it stays fast), moves every vertex onto the exact surface and takes its normal from the field's
# gradient, so shading is smooth at any resolution. Each vertex also gets:
#   - ambient occlusion sampled from a second field, usually the whole animal in its rest pose, so creases and the gaps
#     between parts are darker (stored in the vertex colour's alpha), and
#   - a colour and a surface (material) from a paint function, so eyes or glossy parts can use their own material.
# Very thin parts (antennae, spines, claws) are added as tubes instead: a field would need a far finer grid.
#
# It takes seconds per part in GDScript, so it runs offline: each model has a bake script that saves the result.
# Godot's front faces wind clockwise; every triangle is wound to face along its vertex normals.

const BLOCK := 4          # fine cells per side of the coarse blocks that rule out empty space
const SLACK := 3.0        # safety margin on that test, for fields that are close to, but not exactly, distances

const EDGES := [0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7]
const CORNERS := [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0),
	Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)]

# ---------- Distance primitives (after Inigo Quilez) ----------

static func sphere(p: Vector3, c: Vector3, r: float) -> float:
	return p.distance_to(c) - r

# An ellipsoid at the origin with radii r. A close bound rather than the exact distance.
static func ellipsoid(p: Vector3, r: Vector3) -> float:
	var k0 := (p / r).length()
	var k1 := (p / (r * r)).length()
	if k1 < 1e-12:
		return -minf(r.x, minf(r.y, r.z))
	return k0 * (k0 - 1.0) / k1

static func capsule(p: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - r

# A capsule whose radius runs from r1 at a to r2 at b (exact).
static func round_cone(p: Vector3, a: Vector3, b: Vector3, r1: float, r2: float) -> float:
	var ba := b - a
	var l2 := ba.dot(ba)
	var rr := r1 - r2
	var a2 := l2 - rr * rr
	var il2 := 1.0 / l2
	var pa := p - a
	var y := pa.dot(ba)
	var z := y - l2
	var xv := pa * l2 - ba * y
	var x2 := xv.dot(xv)
	var y2 := y * y * l2
	var z2 := z * z * l2
	var k := signf(rr) * rr * rr * x2
	if signf(z) * a2 * z2 > k:
		return sqrt(x2 + z2) * il2 - r2
	if signf(y) * a2 * y2 < k:
		return sqrt(x2 + y2) * il2 - r1
	return (sqrt(x2 * a2 * il2) + y * rr) * il2 - r1

static func smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25

static func smax(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return maxf(a, b) + h * h * k * 0.25

# A frame at origin with local +Z along axis and +Y as close to up as it can be. Use its affine_inverse() to bring
# points into the frame.
static func frame(origin: Vector3, axis: Vector3, up: Vector3) -> Transform3D:
	var z := axis.normalized()
	var x := up.cross(z)
	if x.length_squared() < 1e-10:
		x = Vector3.RIGHT
	x = x.normalized()
	return Transform3D(Basis(x, z.cross(x), z), origin)

# The field's gradient at p, from four samples on a tetrahedron.
static func gradient(field: Callable, p: Vector3, e: float) -> Vector3:
	var a: float = field.call(p + Vector3(e, -e, -e))
	var b: float = field.call(p + Vector3(-e, -e, e))
	var c: float = field.call(p + Vector3(-e, e, -e))
	var d: float = field.call(p + Vector3(e, e, e))
	return Vector3(a - b - c + d, -a - b + c + d, -a + b - c + d) / (4.0 * e)

# How open the space above a surface point is: 1 in the open, lower in creases. Samples the occluding field at a few
# heights along the normal and adds up how much closer the surroundings are than they would be on open ground.
static func occlusion(occluder: Callable, p: Vector3, n: Vector3, reach: float) -> float:
	var occ := 0.0
	var total := 0.0
	var weight := 1.0
	for i in 5:
		var h := reach * (0.06 + 0.235 * float(i))
		var d: float = occluder.call(p + n * h)
		occ += maxf(h - d, 0.0) * weight
		total += h * weight
		weight *= 0.75
	return clampf(1.0 - 1.25 * occ / total, 0.0, 1.0)

# ---------- Geometry being built ----------

class Surface:
	var name := ""
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func add(p: Vector3, n: Vector3, c: Color) -> int:
		verts.append(p)
		normals.append(n)
		colors.append(c)
		return verts.size() - 1

	# A triangle wound to face the way its vertex normals point.
	func tri(a: int, b: int, c: int) -> void:
		var pa := verts[a]
		var face := (verts[b] - pa).cross(verts[c] - pa)
		if face.length_squared() < 1e-20:
			return
		if face.dot(normals[a] + normals[b] + normals[c]) > 0.0:
			indices.append_array(PackedInt32Array([a, c, b]))
		else:
			indices.append_array(PackedInt32Array([a, b, c]))

class Part:
	var surfaces: Array[Surface] = []

	func _init(names: PackedStringArray) -> void:
		for n in names:
			var s := Surface.new()
			s.name = n
			surfaces.append(s)

	func vertex_count() -> int:
		var n := 0
		for s in surfaces:
			n += s.verts.size()
		return n

	func triangle_count() -> int:
		var n := 0
		for s in surfaces:
			n += s.indices.size() / 3
		return n

# The same part on the other side of the body: x flipped, triangles rewound.
static func mirrored(part: Part) -> Part:
	var names := PackedStringArray()
	for s in part.surfaces:
		names.append(s.name)
	var out := Part.new(names)
	for i in part.surfaces.size():
		var src := part.surfaces[i]
		var dst := out.surfaces[i]
		dst.verts.resize(src.verts.size())
		dst.normals.resize(src.normals.size())
		for v in src.verts.size():
			var p := src.verts[v]
			var n := src.normals[v]
			dst.verts[v] = Vector3(-p.x, p.y, p.z)
			dst.normals[v] = Vector3(-n.x, n.y, n.z)
		dst.colors = src.colors.duplicate()
		dst.indices.resize(src.indices.size())
		for t in range(0, src.indices.size(), 3):
			dst.indices[t] = src.indices[t]
			dst.indices[t + 1] = src.indices[t + 2]
			dst.indices[t + 2] = src.indices[t + 1]
	return out

# The finished mesh, with vertices relative to origin (the part's pivot) and simplified levels of detail for distance.
static func to_mesh(part: Part, origin: Vector3) -> ArrayMesh:
	var im := ImporterMesh.new()
	for s in part.surfaces:
		if s.indices.is_empty():
			continue
		var verts := PackedVector3Array()
		verts.resize(s.verts.size())
		for v in s.verts.size():
			verts[v] = s.verts[v] - origin
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = s.normals
		arrays[Mesh.ARRAY_COLOR] = s.colors
		arrays[Mesh.ARRAY_INDEX] = s.indices
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, s.name, 0)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

# ---------- Surfaces from fields ----------

# Adds the surface of a field to a part.
#   field     (p: Vector3) -> float, negative inside, in model space
#   box       a box that holds the whole surface
#   h         grid spacing; features down to about two cells survive
#   look      (p: Vector3, n: Vector3) -> Array [Color (sRGB), surface index]
#   occluder  (p: Vector3) -> float: what shades it, usually the whole animal at rest
#   reach     how far ambient occlusion looks
static func sculpt(part: Part, field: Callable, box: AABB, h: float, look: Callable, occluder: Callable, reach: float) -> void:
	var org := box.position - Vector3.ONE * (2.0 * h)
	var bx := int(ceil((box.size.x + 4.0 * h) / (h * BLOCK)))
	var by := int(ceil((box.size.y + 4.0 * h) / (h * BLOCK)))
	var bz := int(ceil((box.size.z + 4.0 * h) / (h * BLOCK)))
	var nx := bx * BLOCK + 1
	var ny := by * BLOCK + 1
	var nz := bz * BLOCK + 1
	var hb := h * BLOCK
	# Coarse samples at block corners rule out blocks the surface cannot reach.
	var cnx := bx + 1
	var cny := by + 1
	var coarse := PackedFloat32Array()
	coarse.resize(cnx * cny * (bz + 1))
	for k in bz + 1:
		for j in cny:
			for i in cnx:
				coarse[(k * cny + j) * cnx + i] = field.call(org + Vector3(i, j, k) * hb)
	var limit := hb * 1.7320508 * SLACK
	var grid := PackedFloat32Array()
	grid.resize(nx * ny * nz)
	grid.fill(NAN)
	var cx := nx - 1
	var cy := ny - 1
	var cell_vert := PackedInt32Array()
	cell_vert.resize(cx * cy * (nz - 1))
	cell_vert.fill(-1)
	var cells := PackedInt32Array()
	var pos := PackedVector3Array()
	var sy := nx
	var sz := nx * ny
	var dv := PackedFloat32Array()
	dv.resize(8)
	for bk in bz:
		for bj in by:
			for bi in bx:
				var empty := false
				for corner in 8:
					var ci := bi + (corner & 1)
					var cj := bj + ((corner >> 1) & 1)
					var ck := bk + ((corner >> 2) & 1)
					if absf(coarse[(ck * cny + cj) * cnx + ci]) > limit:
						empty = true
						break
				if empty:
					continue
				for k in range(bk * BLOCK, bk * BLOCK + BLOCK + 1):
					for j in range(bj * BLOCK, bj * BLOCK + BLOCK + 1):
						var row := (k * ny + j) * nx
						for i in range(bi * BLOCK, bi * BLOCK + BLOCK + 1):
							if is_nan(grid[row + i]):
								grid[row + i] = field.call(org + Vector3(i, j, k) * h)
				for k in range(bk * BLOCK, bk * BLOCK + BLOCK):
					for j in range(bj * BLOCK, bj * BLOCK + BLOCK):
						for i in range(bi * BLOCK, bi * BLOCK + BLOCK):
							var n0 := (k * ny + j) * nx + i
							dv[0] = grid[n0]
							dv[1] = grid[n0 + 1]
							dv[2] = grid[n0 + sy]
							dv[3] = grid[n0 + sy + 1]
							dv[4] = grid[n0 + sz]
							dv[5] = grid[n0 + sz + 1]
							dv[6] = grid[n0 + sz + sy]
							dv[7] = grid[n0 + sz + sy + 1]
							var inside := 0
							for c in 8:
								if dv[c] < 0.0:
									inside += 1
							if inside == 0 or inside == 8:
								continue
							var sum := Vector3.ZERO
							var count := 0
							for e in range(0, 24, 2):
								var a: int = EDGES[e]
								var b: int = EDGES[e + 1]
								var da := dv[a]
								var db := dv[b]
								if (da < 0.0) != (db < 0.0):
									sum += (CORNERS[a] as Vector3).lerp(CORNERS[b], da / (da - db))
									count += 1
							cell_vert[(k * cy + j) * cx + i] = pos.size()
							pos.append(org + (Vector3(i, j, k) + sum / float(count)) * h)
							cells.append_array(PackedInt32Array([i, j, k]))
	# Every vertex onto the true surface, with its normal, shading, colour and surface.
	var nverts := pos.size()
	var normals := PackedVector3Array()
	normals.resize(nverts)
	var colors := PackedColorArray()
	colors.resize(nverts)
	var surf := PackedInt32Array()
	surf.resize(nverts)
	for v in nverts:
		var p := pos[v]
		var g := gradient(field, p, h * 0.5)
		var gl2 := g.length_squared()
		if gl2 > 1e-12:
			p -= g * (float(field.call(p)) / gl2)
		var n := g.normalized() if gl2 > 1e-12 else Vector3.UP
		var res: Array = look.call(p, n)
		var col: Color = res[0]
		col.a = occlusion(occluder, p, n, reach)
		pos[v] = p
		normals[v] = n
		colors[v] = col
		surf[v] = int(res[1])
	# Faces: one quad across every grid edge the surface crosses, joining the four cells around it.
	var remap: Array[PackedInt32Array] = []
	for s in part.surfaces.size():
		var m := PackedInt32Array()
		m.resize(nverts)
		m.fill(-1)
		remap.append(m)
	for v in nverts:
		var i := cells[v * 3]
		var j := cells[v * 3 + 1]
		var k := cells[v * 3 + 2]
		var n0 := (k * ny + j) * nx + i
		var inside := grid[n0] < 0.0
		var c0 := (k * cy + j) * cx + i
		if j > 0 and k > 0 and (grid[n0 + 1] < 0.0) != inside:
			_quad(part, remap, pos, normals, colors, surf, cell_vert[c0], cell_vert[c0 - cx], cell_vert[c0 - cx - cx * cy], cell_vert[c0 - cx * cy])
		if i > 0 and k > 0 and (grid[n0 + sy] < 0.0) != inside:
			_quad(part, remap, pos, normals, colors, surf, cell_vert[c0], cell_vert[c0 - 1], cell_vert[c0 - 1 - cx * cy], cell_vert[c0 - cx * cy])
		if i > 0 and j > 0 and (grid[n0 + sz] < 0.0) != inside:
			_quad(part, remap, pos, normals, colors, surf, cell_vert[c0], cell_vert[c0 - 1], cell_vert[c0 - 1 - cx], cell_vert[c0 - cx])

static func _quad(part: Part, remap: Array[PackedInt32Array], pos: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, surf: PackedInt32Array, a: int, b: int, c: int, d: int) -> void:
	if a < 0 or b < 0 or c < 0 or d < 0:
		return
	# The quad goes to the surface most of its corners belong to.
	var s := surf[a]
	if int(surf[b] == s) + int(surf[c] == s) + int(surf[d] == s) < 2:
		if int(surf[c] == surf[b]) + int(surf[d] == surf[b]) >= 1:
			s = surf[b]
		elif surf[c] == surf[d]:
			s = surf[c]
	var target := part.surfaces[s]
	var map := remap[s]
	var ids := PackedInt32Array([a, b, c, d])
	for q in 4:
		var g := ids[q]
		if map[g] < 0:
			map[g] = target.add(pos[g], normals[g], colors[g])
		ids[q] = map[g]
	remap[s] = map
	# Split along the shorter diagonal, which keeps the triangles closer to the surface.
	if pos[a].distance_squared_to(pos[c]) <= pos[b].distance_squared_to(pos[d]):
		target.tri(ids[0], ids[1], ids[2])
		target.tri(ids[0], ids[2], ids[3])
	else:
		target.tri(ids[0], ids[1], ids[3])
		target.tri(ids[1], ids[2], ids[3])

# ---------- Thin parts as tubes ----------

# A smooth curve through points (Catmull-Rom), sampled about every `step`.
static func spline(points: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := points.size()
	for i in n - 1:
		var p0 := points[maxi(i - 1, 0)]
		var p1 := points[i]
		var p2 := points[i + 1]
		var p3 := points[mini(i + 2, n - 1)]
		var count := maxi(1, int(ceil(p1.distance_to(p2) / step)))
		for s in count:
			var t := float(s) / float(count)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
	out.append(points[n - 1])
	return out

# A tube along points with a radius and colour at each point (sRGB), closed at both ends; a radius of 0 makes a point.
static func tube(part: Part, surface: int, points: PackedVector3Array, radii: PackedFloat32Array, colors: PackedColorArray,
		sides: int, occluder: Callable, reach: float) -> void:
	var target := part.surfaces[surface]
	var n := points.size()
	if n < 2:
		return
	var tangent := (points[1] - points[0]).normalized()
	var side := tangent.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		side = tangent.cross(Vector3.RIGHT)
	side = side.normalized()
	var rings: Array[PackedInt32Array] = []
	for i in n:
		var t: Vector3 = (points[mini(i + 1, n - 1)] - points[maxi(i - 1, 0)]).normalized()
		side = (side - t * side.dot(t)).normalized()   # carried along the curve so the tube does not twist
		var other := t.cross(side)
		var span := points[mini(i + 1, n - 1)].distance_to(points[maxi(i - 1, 0)])
		var slope := (radii[mini(i + 1, n - 1)] - radii[maxi(i - 1, 0)]) / maxf(span, 1e-6)
		var ring := PackedInt32Array()
		for s in sides:
			var a := TAU * float(s) / float(sides)
			var radial := side * cos(a) + other * sin(a)
			var p := points[i] + radial * radii[i]
			var nrm := (radial - t * slope).normalized()
			var col := colors[i]
			col.a = occlusion(occluder, p, nrm, reach)
			ring.append(target.add(p, nrm, col))
		rings.append(ring)
	for i in n - 1:
		for s in sides:
			var s1 := (s + 1) % sides
			target.tri(rings[i][s], rings[i + 1][s], rings[i + 1][s1])
			target.tri(rings[i][s], rings[i + 1][s1], rings[i][s1])
	for end: int in [0, n - 1]:
		if radii[end] < 1e-5:
			continue
		var t: Vector3 = (points[1] - points[0]).normalized() if end == 0 else (points[n - 1] - points[n - 2]).normalized()
		var out := -t if end == 0 else t
		var col := colors[end]
		col.a = occlusion(occluder, points[end], out, reach)
		var tip := target.add(points[end] + out * radii[end] * 0.6, out, col)
		for s in sides:
			target.tri(rings[end][s], rings[end][(s + 1) % sides], tip)

# A small cone from base to tip, for spines and claws; it keeps the base colour until close to the tip.
static func spine(part: Part, surface: int, base: Vector3, tip: Vector3, radius: float, base_col: Color, tip_col: Color,
		occluder: Callable, reach: float, sides: int = 5) -> void:
	var mid := base.lerp(tip, 0.55)
	tube(part, surface, PackedVector3Array([base, mid, tip]), PackedFloat32Array([radius, radius * 0.5, 0.0]),
		PackedColorArray([base_col, base_col, tip_col]), sides, occluder, reach)
