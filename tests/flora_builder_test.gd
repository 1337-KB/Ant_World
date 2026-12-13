extends SceneTree

# Flora.Builder.add transforms whole arrays at a time, and reads each sphere, box and cylinder from the graphics card
# once at a standard size, stretching it to each piece. Every tree, bush and cabin is built with it, so its meshes must
# stay what the old vertex-by-vertex version made from each piece's own shape: the same points (to rounding), colours,
# picture coordinates and triangles, and the same normals, for turned, moved, evenly and unevenly scaled and mirrored
# parts, ellipsoids, domes, cones and flipped faces.

var failures: Array[String] = []


func _initialize() -> void:
	var prims: Array[PrimitiveMesh] = []
	var box := BoxMesh.new()
	box.size = Vector3(1.2, 0.7, 2.3)
	prims.append(box)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.3
	cyl.bottom_radius = 0.5
	cyl.height = 2.0
	cyl.radial_segments = 9
	prims.append(cyl)
	var ball := SphereMesh.new()
	ball.radius = 0.8
	ball.height = 1.6
	ball.radial_segments = 10
	ball.rings = 6
	prims.append(ball)
	var egg := SphereMesh.new()
	egg.radius = 0.5
	egg.height = 2.4
	egg.radial_segments = 8
	egg.rings = 5
	prims.append(egg)
	var dome := SphereMesh.new()
	dome.radius = 1.2
	dome.height = 0.9
	dome.is_hemisphere = true
	dome.radial_segments = 7
	dome.rings = 3
	prims.append(dome)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.7
	cone.height = 1.3
	cone.radial_segments = 6
	cone.rings = 2
	prims.append(cone)
	var flipped := BoxMesh.new()
	flipped.size = Vector3(0.3, 2.0, 0.6)
	flipped.flip_faces = true
	prims.append(flipped)
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = 1.5
	capsule.radial_segments = 8
	capsule.rings = 3
	prims.append(capsule)
	var turn := Basis(Vector3(0.3, 1.0, -0.2).normalized(), 1.1)
	var xfs: Array[Transform3D] = [
		Transform3D.IDENTITY,
		Transform3D(turn, Vector3(4, -2, 7)),
		Transform3D(turn.scaled(Vector3.ONE * 2.5), Vector3(-1, 3, 0.5)),
		Transform3D(turn * Basis.from_scale(Vector3(0.4, 1.7, 1.0)), Vector3(2, 0, -3)),
		Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)) * turn, Vector3(0, 1, 0)),
	]
	var fast := Flora.Builder.new()
	var ref := {"verts": PackedVector3Array(), "norms": PackedVector3Array(), "cols": PackedColorArray(),
		"uvs": PackedVector2Array(), "uv2s": PackedVector2Array(), "idx": PackedInt32Array()}
	var k := 0
	for prim in prims:
		for xf in xfs:
			var colour := Color.from_hsv(float(k) * 0.13, 0.6, 0.7)
			k += 1
			fast.add(prim, xf, colour)
			reference_add(ref, prim, xf, colour)
	check(fast.verts.size() == (ref["verts"] as PackedVector3Array).size(), "Builder point count changed.")
	check(fast.cols == ref["cols"] and fast.uvs == ref["uvs"] and fast.uv2s == ref["uv2s"], "Builder colours or picture coordinates changed.")
	check(fast.idx == ref["idx"], "Builder triangles changed.")
	var worst_point := 0.0
	var worst := 0.0
	for i in mini(fast.verts.size(), (ref["verts"] as PackedVector3Array).size()):
		worst_point = maxf(worst_point, fast.verts[i].distance_to(ref["verts"][i]))
		worst = maxf(worst, fast.norms[i].distance_to(ref["norms"][i]))
	check(worst_point < 1e-4, "Builder points moved (worst %f)." % worst_point)
	check(fast.norms.size() == (ref["norms"] as PackedVector3Array).size() and worst < 1e-4, "Builder normals changed (worst %f)." % worst)
	# Pieces of one shape at different sizes share one reading of it.
	Flora.shapes.clear()
	var b := Flora.Builder.new()
	for r: float in [0.2, 0.5, 1.3]:
		var log := CylinderMesh.new()
		log.top_radius = r
		log.bottom_radius = r
		log.height = r * 7.0
		log.radial_segments = 12
		b.add(log, Transform3D.IDENTITY, Color.BROWN)
	check(Flora.shapes.size() == 1, "Logs of different sizes were each read from the graphics card.")
	if failures.is_empty():
		print("[flora-builder-test] PASS")
	else:
		for failure in failures:
			printerr("[flora-builder-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)


# The old vertex-by-vertex add, kept here as the reference.
func reference_add(ref: Dictionary, prim: PrimitiveMesh, xf: Transform3D, color: Color) -> void:
	color = Look.mute(color)
	var arrays := prim.get_mesh_arrays()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var verts: PackedVector3Array = ref["verts"]
	var norms: PackedVector3Array = ref["norms"]
	var cols: PackedColorArray = ref["cols"]
	var uvs: PackedVector2Array = ref["uvs"]
	var uv2s: PackedVector2Array = ref["uv2s"]
	var idx: PackedInt32Array = ref["idx"]
	var base := verts.size()
	var nb := xf.basis.inverse().transposed()
	for i in v.size():
		verts.append(xf * v[i])
		norms.append((nb * n[i]).normalized())
		cols.append(color)
		uvs.append(Vector2.ZERO)
		uv2s.append(Vector2(0.0, 1.0))
	for i in ix:
		idx.append(base + i)
	ref["verts"] = verts
	ref["norms"] = norms
	ref["cols"] = cols
	ref["uvs"] = uvs
	ref["uv2s"] = uv2s
	ref["idx"] = idx


func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)
