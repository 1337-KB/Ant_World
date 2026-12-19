class_name SurfaceMesher
extends RefCounted

const SIZE := Chunk.SIZE
const PAD := SIZE + 2   # samples from -1 to SIZE, so we can read past the chunk edges
const CS := SIZE + 1    # cells from -1 to SIZE-1

# The 8 corners of a cell, as offsets from its minimum corner.
const CORNERS = [
	Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0),
	Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1),
]
# The 12 edges of a cell, as pairs of corner indices.
const EDGES = [
	[0, 1], [2, 3], [4, 5], [6, 7],
	[0, 2], [1, 3], [4, 6], [5, 7],
	[0, 4], [1, 5], [2, 6], [3, 7],
]
const EDGE_A := [0, 2, 4, 6, 0, 1, 4, 5, 0, 1, 2, 3]
const EDGE_B := [1, 3, 5, 7, 2, 3, 6, 7, 4, 5, 6, 7]
const CORNERS_F := [
	Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0),
	Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1),
]
const AXES = [Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 0, 1)]

static func block_color(id: int) -> Color:
	match id:
		Blocks.STONE: return Color(0.27, 0.265, 0.255)   # (linear: a mid grey on screen; brighter read as snow in sunlight)
		Blocks.DIRT: return Color(0.40, 0.27, 0.15)
		Blocks.GRASS: return Color(0.22, 0.68, 0.12)
		Blocks.MEADOW: return Color(0.24, 0.58, 0.12)
		Blocks.CLAY: return Color(0.62, 0.38, 0.25)
		Blocks.SAND: return Color(0.80, 0.72, 0.48)
		Blocks.MUD: return Color(0.17, 0.12, 0.09)
		Blocks.GRAVEL: return Color(0.33, 0.31, 0.28)
		Blocks.CHALK: return Color(0.86, 0.85, 0.80)
		Blocks.SNOW: return Color(0.93, 0.96, 1.0)
		Blocks.DRY_GRASS: return Color(0.80, 0.66, 0.28)
		Blocks.MOUND: return Color(0.60, 0.31, 0.16)   # laterite: iron-red chewed earth
		Blocks.DEAD_MOUND: return Color(0.50, 0.50, 0.52)
	return Color(1, 0, 1)  # magenta = unknown material

# Final color of one vertex: base material color, then slope, veins, staining,
# speckle, and depth. Uses world position so chunks match at their borders.
static func vertex_color(mat: int, wp: Vector3, normal: Vector3,
		vein_noise: FastNoiseLite, speck_noise: FastNoiseLite,
		blotch_noise: FastNoiseLite) -> Color:
	return color_from(mat, wp, normal, noise_at(wp, vein_noise, speck_noise, blotch_noise))

# The noise a vertex's colour needs, sampled once, so blending several earths at one point does not sample it again.
# [mid, big, blotch, speck, stone layers, stone veins]
static func noise_at(wp: Vector3, vein_noise: FastNoiseLite, speck_noise: FastNoiseLite, blotch_noise: FastNoiseLite) -> PackedFloat32Array:
	return PackedFloat32Array([
		speck_noise.get_noise_3d(wp.x * 0.3, wp.y * 0.3, wp.z * 0.3),
		blotch_noise.get_noise_3d(wp.x * 2.2 + 40.0, wp.y * 2.2, wp.z * 2.2),
		blotch_noise.get_noise_3d(wp.x, wp.y, wp.z),
		speck_noise.get_noise_3d(wp.x, wp.y, wp.z),
		vein_noise.get_noise_3d(wp.x, 0.0, wp.z),
		vein_noise.get_noise_3d(wp.x, wp.y, wp.z),
	])

static func color_from(mat: int, wp: Vector3, normal: Vector3, nz: PackedFloat32Array) -> Color:
	var base := block_color(mat)

	# Steep grass turns into bare dirt.
	if mat == Blocks.GRASS:
		var steep := 1.0 - smoothstep(0.45, 0.75, normal.y)
		base = base.lerp(block_color(Blocks.DIRT), steep)

	if mat == Blocks.MEADOW:
		base = base.lerp(block_color(Blocks.DIRT), 1.0 - smoothstep(0.3, 0.55, normal.y))   # only the very steepest slopes show earth

	# Richer ground: patches and layers that differ by material, so no area is one flat colour.
	var mid := nz[0]     # patches about 10 units wide
	var big := nz[1]     # a second, different pattern
	match mat:
		Blocks.GRASS:
			if mid > 0.0:
				base = base.lerp(Color(0.50, 0.62, 0.14), minf(mid * 1.3, 1.0) * 0.6)   # sun-bleached olive patches
			else:
				base = base.lerp(Color(0.08, 0.46, 0.16), minf(-mid * 1.3, 1.0) * 0.55)  # deep, damp green patches
			var bare := smoothstep(0.40, 0.60, big)
			base = base.lerp(Color(0.45, 0.31, 0.17), bare * 0.85)                      # worn bare soil
		Blocks.DRY_GRASS:
			base = base.lerp(Color(0.68, 0.46, 0.18), smoothstep(0.0, 0.5, mid) * 0.5)
			base = base.lerp(Color(0.90, 0.80, 0.40), smoothstep(0.0, 0.5, -mid) * 0.45)
		Blocks.DIRT, Blocks.CLAY:
			var band := sin(wp.y * 0.9 + big * 2.5) * 0.5 + 0.5                           # soil layers, easy to see in tunnels
			base = base.lerp(base.darkened(0.3), band * 0.4)
			base = base.lerp(Color(0.52, 0.38, 0.22), smoothstep(0.3, 0.7, mid) * 0.35)
		Blocks.SAND:
			var ripple := sin(wp.x * 0.7 + wp.z * 0.4 + big * 4.0) * 0.5 + 0.5
			base = base.lerp(Color(0.90, 0.82, 0.56), ripple * 0.5)
			base = base.lerp(Color(0.70, 0.60, 0.38), (1.0 - ripple) * 0.35)
		Blocks.STONE:
			var layers := sin(wp.y * 1.1 + nz[4] * 3.0) * 0.5 + 0.5
			base = base.lerp(Color(0.24, 0.24, 0.26), layers * 0.45)                     # rock strata
			base = base.lerp(Color(0.38, 0.33, 0.27), smoothstep(0.3, 0.7, big) * 0.35)
		Blocks.GRAVEL:
			base = base.lerp(Color(0.27, 0.26, 0.25), smoothstep(-0.2, 0.6, big) * 0.6)
			base = base.lerp(Color(0.44, 0.39, 0.32), smoothstep(0.0, 0.6, -mid) * 0.5)
		Blocks.SNOW:
			base = base.lerp(Color(0.78, 0.87, 0.98), smoothstep(0.1, 0.6, mid) * 0.7)   # cold blue hollows
		Blocks.MUD:
			base = base.lerp(Color(0.09, 0.07, 0.05), smoothstep(0.0, 0.5, big) * 0.7)   # wet dark spots
			base = base.lerp(Color(0.28, 0.20, 0.13), smoothstep(0.1, 0.6, -mid) * 0.5)

	# Thin, lighter veins running through stone.
	if mat == Blocks.STONE:
		var vein := 1.0 - smoothstep(0.0, 0.1, absf(nz[5]))
		base = base.lerp(Color(0.56, 0.53, 0.46), vein * 0.7)

	# Large soft patches: some areas stained warm (iron-rich), others cooler and greyer.
	var blotch := nz[2]
	if blotch > 0.0:
		base = base.lerp(Color(0.60, 0.38, 0.20), blotch * 0.35)
	else:
		base = base.lerp(Color(0.42, 0.45, 0.48), -blotch * 0.3)

	# Fine speckle so no area is a flat color.
	var shade := 1.0 + nz[3] * 0.18 + blotch * 0.1

	# Deeper ground is darker.
	var depth := 0.55 + 0.45 * smoothstep(8.0, 44.0, wp.y)

	var k := shade * depth
	return Look.mute(Color(base.r * k, base.g * k, base.b * k))

static func _pidx(x: int, y: int, z: int) -> int:
	return (x + 1) + (z + 1) * PAD + (y + 1) * PAD * PAD

static func _cidx(c: Vector3i) -> int:
	return (c.x + 1) + (c.z + 1) * CS + (c.y + 1) * CS * CS

# Which family of ground a material belongs to, so neighbouring families can be blended in the shader:
# 0 grass, 1 dry grass, 2 rock (stone, gravel, chalk), 3 sand, 4 everything else (snow, dirt, clay, mud, mounds).
static func family_of(mat: int) -> int:
	if mat == Blocks.GRASS or mat == Blocks.MEADOW:
		return 0
	if mat == Blocks.DRY_GRASS:
		return 1
	if mat == Blocks.STONE or mat == Blocks.GRAVEL or mat == Blocks.CHALK:
		return 2
	if mat == Blocks.SAND:
		return 3
	return 4

# The 27 chunks around one (itself in the middle), looked up once. The meshing works from this
# list alone, so it can run on a worker thread without touching the world while the game edits it.
static func neighbors_of(world: World, cpos: Vector3i) -> Array:
	var near: Array = []
	for oy in range(-1, 2):
		for oz in range(-1, 2):
			for ox in range(-1, 2):
				var n := cpos + Vector3i(ox, oy, oz)
				var ch := world.get_chunk(n)
				if ch == null and world.is_pending(n):
					ch = World.solid_stub()   # deep ground not made yet: solid, so no hole shows into it
				near.append(ch)
	return near

static func build(world: World, cpos: Vector3i) -> ArrayMesh:
	if world.get_chunk(cpos) == null:
		return null
	return build_with(neighbors_of(world, cpos), cpos)

static func build_with(near: Array, cpos: Vector3i) -> ArrayMesh:
	if near[13] == null:
		return null
	var origin := cpos * SIZE

	var vein_noise := FastNoiseLite.new()
	vein_noise.seed = 11
	vein_noise.frequency = 0.12
	var speck_noise := FastNoiseLite.new()
	speck_noise.seed = 23
	speck_noise.frequency = 0.35
	var blotch_noise := FastNoiseLite.new()
	blotch_noise.seed = 31
	blotch_noise.frequency = 0.05
	blotch_noise.fractal_octaves = 2

	# 1. Copy samples into local arrays, including a 1-sample border from neighbors. Each row of 18 samples is
	#    one value from the left neighbour, 16 copied in one go from the chunk itself, and one from the right.
	var dens := PackedFloat32Array()
	var mats := PackedByteArray()
	var air_row_d := PackedFloat32Array()
	air_row_d.resize(SIZE)
	air_row_d.fill(-1.0)
	var air_row_m := PackedByteArray()
	air_row_m.resize(SIZE)
	air_row_m.fill(Blocks.AIR)
	# Dye sprayed on the ground (painting.gd): copied the same way, but only if any chunk around has some.
	var painted := false
	for nb in near:
		if nb != null and not (nb.paint as PackedByteArray).is_empty():
			painted = true
	var pnt := PackedByteArray()
	var zero_row := PackedByteArray()
	zero_row.resize(SIZE)
	for y in range(-1, SIZE + 1):
		var cy := 0 if y >= 0 and y < SIZE else (-1 if y < 0 else 1)
		var ly := y - cy * SIZE
		for z in range(-1, SIZE + 1):
			var cz := 0 if z >= 0 and z < SIZE else (-1 if z < 0 else 1)
			var lz := z - cz * SIZE
			var row0 := lz * SIZE + ly * SIZE * SIZE
			var base3 := (cz + 1) * 3 + (cy + 1) * 9
			var left = near[base3]
			if left != null:
				dens.append(left.density[row0 + SIZE - 1])
				mats.append(left.material[row0 + SIZE - 1])
			else:
				dens.append(-1.0)
				mats.append(Blocks.AIR)
			var mid_ch = near[base3 + 1]
			if mid_ch != null:
				dens.append_array(mid_ch.density.slice(row0, row0 + SIZE))
				mats.append_array(mid_ch.material.slice(row0, row0 + SIZE))
			else:
				dens.append_array(air_row_d)
				mats.append_array(air_row_m)
			var right = near[base3 + 2]
			if right != null:
				dens.append(right.density[row0])
				mats.append(right.material[row0])
			else:
				dens.append(-1.0)
				mats.append(Blocks.AIR)
			if painted:
				pnt.append(0 if left == null or left.paint.is_empty() else left.paint[row0 + SIZE - 1])
				if mid_ch == null or mid_ch.paint.is_empty():
					pnt.append_array(zero_row)
				else:
					pnt.append_array(mid_ch.paint.slice(row0, row0 + SIZE))
				pnt.append(0 if right == null or right.paint.is_empty() else right.paint[row0])

	# (Chunks buried in solid ground are skipped before they get here: streaming.gd checks is_buried_solid. A chunk
	# with no surface in it makes no vertices below and returns null.)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var dye := PackedByteArray()   # per vertex: the dye's colour (rgb) and how much of it there is (a)
	var fam_a := PackedVector2Array()   # family weights: grass and dry grass (UV), rock and sand (UV2); the rest is snow or earth
	var fam_b := PackedVector2Array()
	# Per vertex, smooth shares inside a family, so the ground does not switch look at triangle edges:
	# r = how much of the earth family is mud (not dirt), g = how much of the grass family is meadow turf,
	# a = 255 to say this mesh has them.
	var sub := PackedByteArray()
	var indices := PackedInt32Array()

	# 2. One vertex for every cell that the surface passes through.
	var cell_vertex := PackedInt32Array()
	cell_vertex.resize(CS * CS * CS)
	cell_vertex.fill(-1)
	var cd: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var pp := PAD * PAD
	var offs := PackedInt32Array([0, 1, pp, pp + 1, PAD, PAD + 1, pp + PAD, pp + PAD + 1])   # the 8 corners as steps in the sample array
	var mix_mats := PackedInt32Array()   # reused for every vertex instead of making new arrays each time
	var mix_wts := PackedFloat32Array()
	var fw := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])

	for cy in range(-1, SIZE):
		for cz in range(-1, SIZE):
			var row := (cz + 1) * PAD + (cy + 1) * pp + 1
			for cx in range(-1, SIZE):
				var b := row + cx
				var d0 := dens[b]
				var d1 := dens[b + 1]
				var d2 := dens[b + pp]
				var d3 := dens[b + pp + 1]
				var d4 := dens[b + PAD]
				var d5 := dens[b + PAD + 1]
				var d6 := dens[b + pp + PAD]
				var d7 := dens[b + pp + PAD + 1]
				var solid_count := int(d0 > 0.0) + int(d1 > 0.0) + int(d2 > 0.0) + int(d3 > 0.0) + int(d4 > 0.0) + int(d5 > 0.0) + int(d6 > 0.0) + int(d7 > 0.0)
				if solid_count == 0 or solid_count == 8:
					continue  # entirely air or entirely solid: no surface here
				cd[0] = d0
				cd[1] = d1
				cd[2] = d2
				cd[3] = d3
				cd[4] = d4
				cd[5] = d5
				cd[6] = d6
				cd[7] = d7

				# Average the points where the surface crosses the cell's edges.
				var sum := Vector3.ZERO
				var n := 0
				for ei in 12:
					var ia: int = EDGE_A[ei]
					var ib: int = EDGE_B[ei]
					var da := cd[ia]
					var db := cd[ib]
					if (da > 0.0) != (db > 0.0):
						var ca: Vector3 = CORNERS_F[ia]
						sum += ca + (CORNERS_F[ib] - ca) * (da / (da - db))
						n += 1
				var pos := Vector3(cx, cy, cz) + sum / n

				# Normal = direction the density decreases fastest (out of the solid).
				var g := Vector3(
					(cd[1] + cd[3] + cd[5] + cd[7]) - (cd[0] + cd[2] + cd[4] + cd[6]),
					(cd[2] + cd[3] + cd[6] + cd[7]) - (cd[0] + cd[1] + cd[4] + cd[5]),
					(cd[4] + cd[5] + cd[6] + cd[7]) - (cd[0] + cd[1] + cd[2] + cd[3])
				)
				var normal := Vector3.UP
				if g.length() > 0.0001:
					normal = (-g).normalized()

				# Material comes from the most solid corner.
				var best := -INF
				var mat := Blocks.STONE
				for k in 8:
					if cd[k] > best:
						best = cd[k]
						mat = mats[b + int(offs[k])]

				cell_vertex[(cx + 1) + (cz + 1) * CS + (cy + 1) * CS * CS] = verts.size()
				verts.append(pos)
				normals.append(normal)
				var wp := Vector3(origin) + pos
				var nz := noise_at(wp, vein_noise, speck_noise, blotch_noise)
				var vc := color_from(mat, wp, normal, nz)
				# Where two kinds of earth meet (grass and sand, say), blend their colours by how much of each
				# is around this point. Without this the colour flips from one to the other along the edges of
				# the triangles, which shows up as a hard zigzag line.
				mix_mats.clear()
				mix_wts.clear()
				for k in 8:
					if cd[k] <= 0.0:
						continue
					var mk: int = mats[b + int(offs[k])]
					var at := mix_mats.find(mk)
					if at < 0:
						mix_mats.append(mk)
						mix_wts.append(cd[k])
					else:
						mix_wts[at] = mix_wts[at] + cd[k]
				if mix_mats.size() > 1:
					var total := 0.0
					for wt in mix_wts:
						total += wt
					var blended := Color(0, 0, 0, 1)
					for q in mix_mats.size():
						var cq := vc if mix_mats[q] == mat else color_from(mix_mats[q], wp, normal, nz)
						var wq := mix_wts[q] / maxf(total, 0.0001)
						blended.r += cq.r * wq
						blended.g += cq.g * wq
						blended.b += cq.b * wq
					vc = blended
				vc.a = float(mat) / 32.0   # the ground shader reads which earth this is from the alpha
				colors.append(vc)
				# How much of each family of ground is around this vertex, so the shader can blend their looks smoothly.
				fw.fill(0.0)
				var ftot := 0.0
				for k in 8:
					if cd[k] > 0.0:
						var fi := family_of(mats[b + int(offs[k])])
						fw[fi] += cd[k]
						ftot += cd[k]
				if ftot <= 0.0:
					fw[family_of(mat)] = 1.0
					ftot = 1.0
				fam_a.append(Vector2(fw[0] / ftot, fw[1] / ftot))
				fam_b.append(Vector2(fw[2] / ftot, fw[3] / ftot))
				var mud_w := 0.0
				var earth_w := 0.0
				var meadow_w := 0.0
				var grass_w := 0.0
				for k in 8:
					if cd[k] > 0.0:
						var mk2: int = mats[b + int(offs[k])]
						var f2 := family_of(mk2)
						if f2 == 4 and mk2 != Blocks.SNOW:
							earth_w += cd[k]
							if mk2 == Blocks.MUD:
								mud_w += cd[k]
						elif f2 == 0:
							grass_w += cd[k]
							if mk2 == Blocks.MEADOW:
								meadow_w += cd[k]
				var mud_s := mud_w / earth_w if earth_w > 0.0 else (1.0 if mat == Blocks.MUD else 0.0)
				var mea_s := meadow_w / grass_w if grass_w > 0.0 else (1.0 if mat == Blocks.MEADOW else 0.0)
				sub.append_array(PackedByteArray([int(mud_s * 255.0), int(mea_s * 255.0), 0, 255]))
				# Dye: the average colour of the painted corners, and how many of the eight are painted, so a
				# sprayed patch fades out softly at its edge.
				var dr := 0.0
				var dg := 0.0
				var db := 0.0
				var dn := 0
				if painted:
					for k in 8:
						var pid: int = pnt[b + int(offs[k])]
						if pid > 0:
							var pc: Color = Pigments.palette[pid]
							dr += pc.r
							dg += pc.g
							db += pc.b
							dn += 1
				if dn > 0:
					dye.append_array(PackedByteArray([int(dr / dn * 255.0), int(dg / dn * 255.0), int(db / dn * 255.0), int(float(dn) / 8.0 * 255.0)]))
				else:
					dye.append_array(PackedByteArray([0, 0, 0, 0]))

	# 3. Connect vertices: each edge where density changes sign becomes one quad
	#    made from the 4 cells that share that edge.
	for y in SIZE:
		for z in SIZE:
			for x in SIZE:
				var pb := (x + 1) + (z + 1) * PAD + (y + 1) * pp
				var solid_a := dens[pb] > 0.0
				for axis in 3:
					var step := 1 if axis == 0 else (pp if axis == 1 else PAD)
					var solid_b := dens[pb + step] > 0.0
					if solid_a == solid_b:
						continue
					var eu: Vector3i = AXES[(axis + 1) % 3]
					var ev: Vector3i = AXES[(axis + 2) % 3]
					var p := Vector3i(x, y, z)
					var q0 := cell_vertex[_cidx(p - eu - ev)]
					var q1 := cell_vertex[_cidx(p - ev)]
					var q2 := cell_vertex[_cidx(p)]
					var q3 := cell_vertex[_cidx(p - eu)]
					# Flip the order so the face always points from solid to air.
					if solid_a:
						indices.append_array(PackedInt32Array([q0, q3, q2, q0, q2, q1]))
					else:
						indices.append_array(PackedInt32Array([q0, q1, q2, q0, q2, q3]))

	if indices.is_empty():
		return null

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = fam_a
	arrays[Mesh.ARRAY_TEX_UV2] = fam_b
	arrays[Mesh.ARRAY_CUSTOM0] = dye
	arrays[Mesh.ARRAY_CUSTOM1] = sub
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	var fmt := (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt)
	mesh.set_meta("faces", collision_faces(verts, indices))
	return mesh

# The triangles of this chunk as plain points, three to a triangle, worked out here (on a worker thread) so the main
# thread never has to read them back from the graphics card to make the collision shape. Empty if no triangle has any area.
static func collision_faces(verts: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	var real := false
	var i := 0
	while i + 2 < indices.size():
		var a := verts[indices[i]]
		var b := verts[indices[i + 1]]
		var c := verts[indices[i + 2]]
		faces[i] = a
		faces[i + 1] = b
		faces[i + 2] = c
		if not real and (b - a).cross(c - a).length_squared() > 1e-8:
			real = true
		i += 3
	if not real:
		return PackedVector3Array()
	return faces
