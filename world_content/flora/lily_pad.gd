class_name LilyPad
extends StaticBody3D

# A floating lily pad. It is solid on top, so the ant can climb onto it and stand above the water,
# out of reach of the fish. It rides the lake's water level up and down and bobs a little.
# Swim into the edge of a pad and the ant hops up onto it (see Ant.swim).

var lake: Dictionary = {}
var radius := 2.0
var flower := false
var phase := randf() * TAU
var time := 0.0
var base_y := 0.0

func _ready() -> void:
	collision_layer = 1
	collision_mask = 0

	var mi := MeshInstance3D.new()
	mi.mesh = pick_leaf()
	mi.scale = Vector3.ONE * radius
	mi.position.y = 0.07
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.vertex_color_use_as_albedo = true
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf_mat.roughness = 0.32          # wet and glossy
	leaf_mat.metallic_specular = 0.7
	mi.material_override = leaf_mat
	mi.rotation.y = randf() * TAU      # so the notch points a different way on every pad
	add_child(mi)

	if flower:
		build_flower()

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 0.7
	col.shape = shape
	col.position.y = -0.28   # top of the shape sits at the top of the leaf
	add_child(col)
	base_y = global_position.y

# A real lily pad: nearly round with a narrow notch cut from the rim to the middle, edges lifted and
# rippled, glossy dark green with faint pale veins and a reddish rim, and a purple-red underside.
# Built at radius 1 and scaled to each pad. A few are made once and shared, so a lake full of pads costs nothing extra.
static var leaf_cache: Array = []

func pick_leaf() -> ArrayMesh:
	if leaf_cache.size() < 5:
		leaf_cache.append(build_leaf())
		return leaf_cache[leaf_cache.size() - 1]
	return leaf_cache[randi() % leaf_cache.size()]

func build_leaf() -> ArrayMesh:
	var rings := 7
	var segs := 56
	var half_notch := 0.16                      # the notch, in radians each side
	var a0 := half_notch
	var span := TAU - half_notch * 2.0
	var ph1 := randf() * TAU
	var ph2 := randf() * TAU
	var wave := randi_range(5, 8)
	var top: Array = []
	var cols: Array = []
	var bot: Array = []
	for i in rings + 1:
		var t := float(i) / float(rings)
		var row: Array = []
		var crow: Array = []
		var brow: Array = []
		for j in segs + 1:
			var th := a0 + span * float(j) / float(segs)
			var rr := t
			# The surface: slightly cupped, edges lifted, with soft ripples around the rim.
			var edge := pow(t, 3.0)
			var y := 0.05 * edge + 0.03 * edge * (sin(th * float(wave) + ph1) * 0.6 + sin(th * 3.0 + ph2) * 0.4)
			# Pull the rim in and out a little so the outline is not a perfect circle.
			rr *= 1.0 + 0.03 * sin(th * 4.0 + ph2) * t
			var p := Vector3(cos(th) * rr, y, sin(th) * rr)
			row.append(p)
			# Colour: darker in the middle, paler toward the rim, with a red edge and faint spokes.
			var vein := pow(maxf(0.0, cos((th - a0) * 9.0)), 30.0) * (1.0 - t * 0.5) * clampf(t * 3.0, 0.0, 1.0)
			var c := Color(0.07, 0.3, 0.1).lerp(Color(0.13, 0.4, 0.12), t)
			c = c.lerp(Color(0.2, 0.5, 0.18), vein * 0.8)
			c = c.lerp(Color(0.38, 0.22, 0.12), clampf((t - 0.93) * 12.0, 0.0, 1.0) * 0.55)
			crow.append(c)
			brow.append(p + Vector3(0, -0.07, 0))
		top.append(row)
		cols.append(crow)
		bot.append(brow)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	var under := Color(0.32, 0.14, 0.2)
	for i in rings:
		for j in segs:
			var p00: Vector3 = top[i][j]
			var p01: Vector3 = top[i][j + 1]
			var p10: Vector3 = top[i + 1][j]
			var p11: Vector3 = top[i + 1][j + 1]
			var n1 := (p10 - p00).cross(p01 - p00).normalized()
			if n1.y < 0.0:
				n1 = -n1
			var n2 := (p11 - p10).cross(p01 - p10).normalized()
			if n2.y < 0.0:
				n2 = -n2
			var c00: Color = cols[i][j]
			var c01: Color = cols[i][j + 1]
			var c10: Color = cols[i + 1][j]
			var c11: Color = cols[i + 1][j + 1]
			for v in [[p00, c00, n1], [p10, c10, n1], [p01, c01, n1], [p01, c01, n2], [p10, c10, n2], [p11, c11, n2]]:
				verts.append(v[0])
				colors.append(v[1])
				norms.append(v[2])
			# The underside, a little lower and reddish-purple, facing down.
			var q00: Vector3 = bot[i][j]
			var q01: Vector3 = bot[i][j + 1]
			var q10: Vector3 = bot[i + 1][j]
			var q11: Vector3 = bot[i + 1][j + 1]
			for v in [q00, q01, q10, q01, q11, q10]:
				verts.append(v)
				colors.append(under)
				norms.append(Vector3.DOWN)
	# A thin rim joining the top and the underside along the outer edge.
	for j in segs:
		var t0: Vector3 = top[rings][j]
		var t1: Vector3 = top[rings][j + 1]
		var b0: Vector3 = bot[rings][j]
		var b1: Vector3 = bot[rings][j + 1]
		var out := Vector3(t0.x, 0.0, t0.z).normalized()
		for v in [t0, b0, t1, t1, b0, b1]:
			verts.append(v)
			colors.append(Color(0.3, 0.2, 0.12))
			norms.append(out)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# A pink lotus bloom sitting on the pad's far side.
func build_flower() -> void:
	var petal := StandardMaterial3D.new()
	petal.albedo_color = Color(1.0, 0.62, 0.78)
	petal.roughness = 0.4
	petal.emission_enabled = true
	petal.emission = Color(0.6, 0.2, 0.35)
	petal.emission_energy_multiplier = 0.25
	var centre := StandardMaterial3D.new()
	centre.albedo_color = Color(1.0, 0.85, 0.2)
	centre.emission_enabled = true
	centre.emission = Color(0.8, 0.6, 0.05)
	var holder := Node3D.new()
	holder.position = Vector3(radius * 0.45, 0.1, 0)
	add_child(holder)
	for ring in 2:
		for i in 7:
			var p := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.5
			sm.height = 1.0
			sm.radial_segments = 8
			sm.rings = 4
			p.mesh = sm
			p.material_override = petal
			p.scale = Vector3(0.22, 0.55, 0.08)
			var a := TAU * float(i) / 7.0 + float(ring) * 0.45
			var tilt := 0.35 + float(ring) * 0.35
			p.position = Vector3(cos(a) * 0.12, 0.25 - float(ring) * 0.05, sin(a) * 0.12)
			p.rotation = Vector3(0, -a, 0)
			p.rotate_object_local(Vector3(0, 0, 1), -tilt)
			holder.add_child(p)
	var c := MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = 0.14
	cs.height = 0.28
	c.mesh = cs
	c.material_override = centre
	c.position.y = 0.18
	holder.add_child(c)

func _physics_process(delta: float) -> void:
	if lake.is_empty():
		return
	time += delta
	var level := float(lake.get("level_now", lake.get("level0", base_y)))
	var y := level + 0.02 + sin(time * 0.9 + phase) * 0.025
	if absf(global_position.y - y) > 0.002:
		global_position.y = y
