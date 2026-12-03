class_name SculptMesher
extends RefCounted

# Surface Nets for moulded mud. A sculpture is stored in its own fine grid (Molding.STEP units between samples,
# four times finer than the ground), cut into chunks of Molding.N samples a side. To mesh one chunk it gets the
# samples of that chunk plus one ring from its neighbours (W = N + 3 a side, starting one sample before the
# chunk), so meshes of neighbouring chunks meet without cracks. Runs on a worker thread: it only touches the
# arrays it is given.
#
# dens: density per sample, positive inside the mud. wet: each sample's wetness (see Molding.WET), passed to the
# shader in UV2.x.

static func build(dens: PackedFloat32Array, wet: PackedFloat32Array, n: int, step: float, dye := PackedByteArray()) -> Dictionary:
	var w := n + 3          # samples a side, from -1 to n + 1
	var c := n + 2          # cells a side, from -1 to n
	var ww := w * w
	var cc := c * c
	var vidx := PackedInt32Array()
	vidx.resize(c * cc)
	vidx.fill(-1)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uv2 := PackedVector2Array()
	var cols := PackedColorArray()   # dye sprayed on the mud (painting.gd): colour, and how much (a)
	var dyed := not dye.is_empty()
	var d := PackedFloat32Array()
	d.resize(8)
	# Corner offsets in sample index, and the 12 edges as pairs of corners.
	var co := PackedInt32Array([0, 1, w, w + 1, ww, ww + 1, ww + w, ww + w + 1])
	var cx := PackedFloat32Array([0, 1, 0, 1, 0, 1, 0, 1])
	var cy := PackedFloat32Array([0, 0, 1, 1, 0, 0, 1, 1])
	var cz := PackedFloat32Array([0, 0, 0, 0, 1, 1, 1, 1])
	var ea := PackedInt32Array([0, 2, 4, 6, 0, 1, 4, 5, 0, 1, 2, 3])
	var eb := PackedInt32Array([1, 3, 5, 7, 2, 3, 6, 7, 4, 5, 6, 7])

	for z in c:
		for y in c:
			var s0 := y * w + z * ww
			for x in c:
				var s := s0 + x
				var inside := 0
				for k in 8:
					var v := dens[s + co[k]]
					d[k] = v
					if v > 0.0:
						inside |= 1 << k
				if inside == 0 or inside == 255:
					continue
				var px := 0.0
				var py := 0.0
				var pz := 0.0
				var hits := 0
				for e in 12:
					var a := ea[e]
					var b := eb[e]
					var da := d[a]
					var db := d[b]
					if (da > 0.0) == (db > 0.0):
						continue
					var t := da / (da - db)
					px += cx[a] + (cx[b] - cx[a]) * t
					py += cy[a] + (cy[b] - cy[a]) * t
					pz += cz[a] + (cz[b] - cz[a]) * t
					hits += 1
				var inv := 1.0 / float(hits)
				# Cell x starts at sample x, which is chunk position x - 1.
				verts.append(Vector3((float(x - 1) + px * inv) * step, (float(y - 1) + py * inv) * step, (float(z - 1) + pz * inv) * step))
				var gx := (d[1] + d[3] + d[5] + d[7]) - (d[0] + d[2] + d[4] + d[6])
				var gy := (d[2] + d[3] + d[6] + d[7]) - (d[0] + d[1] + d[4] + d[5])
				var gz := (d[4] + d[5] + d[6] + d[7]) - (d[0] + d[1] + d[2] + d[3])
				var nv := Vector3(-gx, -gy, -gz)
				norms.append(nv.normalized() if nv.length_squared() > 1e-12 else Vector3.UP)
				# Wet if any corner is wet; otherwise the most recent drying (the most negative stamp), so the fade shows.
				var wu := 0.0
				for k in 8:
					var wv := wet[s + co[k]]
					if wv > 0.5:
						wu = 1.0
						break
					if wv < wu:
						wu = wv
				uv2.append(Vector2(wu, 0.0))
				var dc := Color(0, 0, 0, 0)
				if dyed:
					var dn := 0
					for k in 8:
						var pid := dye[s + co[k]]
						if pid > 0:
							var pc: Color = Pigments.palette[pid]
							dc.r += pc.r
							dc.g += pc.g
							dc.b += pc.b
							dn += 1
					if dn > 0:
						dc = Color(dc.r / dn, dc.g / dn, dc.b / dn, float(dn) / 8.0)
				cols.append(dc)
				vidx[x + y * c + z * cc] = verts.size() - 1

	# One quad for each edge between two samples that crosses the surface. The chunk owns the edges that start
	# on its own samples (0 .. n-1), so each edge is drawn by exactly one chunk.
	var idx := PackedInt32Array()
	var faces := PackedVector3Array()
	for z in n:
		for y in n:
			for x in n:
				var s := (x + 1) + (y + 1) * w + (z + 1) * ww
				var d0 := dens[s]
				var solid0 := d0 > 0.0
				for axis in 3:
					var s1: int = s + (1 if axis == 0 else (w if axis == 1 else ww))
					if (dens[s1] > 0.0) == solid0:
						continue
					# The four cells around this edge. Cell i holds the cube from sample i to i + 1, and cell index
					# x + 1 is chunk cell x, so the cells sharing the edge are at x + 1 and x (and so on).
					var q0: int
					var q1: int
					var q2: int
					var q3: int
					var bx := x + 1
					var by := y + 1
					var bz := z + 1
					if axis == 0:
						q0 = vidx[bx + (by - 1) * c + (bz - 1) * cc]
						q1 = vidx[bx + by * c + (bz - 1) * cc]
						q2 = vidx[bx + by * c + bz * cc]
						q3 = vidx[bx + (by - 1) * c + bz * cc]
					elif axis == 1:
						q0 = vidx[(bx - 1) + by * c + (bz - 1) * cc]
						q1 = vidx[(bx - 1) + by * c + bz * cc]
						q2 = vidx[bx + by * c + bz * cc]
						q3 = vidx[bx + by * c + (bz - 1) * cc]
					else:
						q0 = vidx[(bx - 1) + (by - 1) * c + bz * cc]
						q1 = vidx[bx + (by - 1) * c + bz * cc]
						q2 = vidx[bx + by * c + bz * cc]
						q3 = vidx[(bx - 1) + by * c + bz * cc]
					if q0 < 0 or q1 < 0 or q2 < 0 or q3 < 0:
						continue
					# The face must look out of the mud. The four cells are listed the same way round for every axis, so
					# which way the quad faces only depends on which side the mud is (Godot draws clockwise faces as the
					# front). Deciding it from the triangle's own shape went wrong on thin, steep pieces.
					if solid0:
						var tq := q1
						q1 = q3
						q3 = tq
					idx.append_array([q0, q1, q2, q0, q2, q3])
					faces.append_array([verts[q0], verts[q1], verts[q2], verts[q0], verts[q2], verts[q3]])
	return {"verts": verts, "norms": norms, "uv2": uv2, "cols": cols, "idx": idx, "faces": faces}
