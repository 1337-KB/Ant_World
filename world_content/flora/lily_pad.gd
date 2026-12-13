class_name LilyPad
extends StaticBody3D

# A floating lily pad. It is solid on top, so the ant can climb onto it and stand above the water,
# out of reach of the fish. It rides the lake's water level up and down and bobs a little.
# Swim into the edge of a pad and the ant hops up onto it (see Ant.swim).

var lake: Dictionary = {}
var water_manager: Water
var radius := 2.0
var flower := false
var stem_depth := 0.0   # how far down the lake bed is; the stalks reach down to it (0: no stalks)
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
	mi.material_override = leaf_material()
	mi.rotation.y = randf() * TAU      # so the notch points a different way on every pad
	add_child(mi)

	if flower:
		build_flower()
	if stem_depth > 0.5:
		build_stalks()

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 0.7
	col.shape = shape
	col.position.y = -0.28   # top of the shape sits at the top of the leaf
	add_child(col)
	base_y = global_position.y

# A water lily pad (Nymphaea): nearly round, with a narrow slit from the rim to the stalk in the middle and the
# two lobes either side of it ending in blunt points. It lies flat on the water, a little dished where the stalk
# holds it, with the rim faintly waved and on young pads turned up. The top is a waxy dark olive green with pale
# veins fanning out from the middle and a mottle of darker and yellower patches; old pads yellow and brown at
# the rim and may have a bite out of them. The underside is red-purple and shows as a thin dark line at the edge.
# Built at radius 1 and scaled to each pad. A few are made once and shared, so a lake full of pads costs nothing extra.
static var leaf_cache: Array = []
static var leaf_mat: StandardMaterial3D
static var flower_cache: Array = []
static var petal_mat: StandardMaterial3D

static func leaf_material() -> StandardMaterial3D:
	if leaf_mat == null:
		leaf_mat = StandardMaterial3D.new()
		leaf_mat.vertex_color_use_as_albedo = true
		leaf_mat.vertex_color_is_srgb = true
		leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		leaf_mat.roughness = 0.38          # a waxy, wet surface
		leaf_mat.metallic_specular = 0.6
	return leaf_mat

func pick_leaf() -> ArrayMesh:
	if leaf_cache.size() < 6:
		leaf_cache.append(build_leaf(leaf_cache.size()))
		return leaf_cache[leaf_cache.size() - 1]
	return leaf_cache[randi() % leaf_cache.size()]

static func hash1(x: float) -> float:
	return fposmod(sin(x * 127.1 + 311.7) * 43758.5453, 1.0)

# Smooth value noise in the leaf's own plane, for the mottle.
static func mottle(x: float, z: float, k: float) -> float:
	return 0.5 * sin(x * 5.3 * k + z * 2.1) * sin(z * 4.7 * k - x * 1.7) + 0.3 * sin(x * 11.0 * k + 1.3) * sin(z * 9.0 * k + 2.1)

static func build_leaf(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4417 + variant * 131
	var rings := 16
	var segs := 84
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var age: float = [0.15, 0.35, 0.55, 0.25, 0.8, 0.45][variant % 6]      # 0 young and fresh, 1 old and yellowing
	var upturn := 0.05 if age < 0.3 else 0.012                      # young pads turn their rim up
	var bite: bool = rng.randf() < 0.5 and age > 0.3
	var bite_a := rng.randf_range(1.0, TAU - 1.0)
	var veins := 15.0 + float(rng.randi_range(0, 4))
	var top_c := Color(0.19, 0.31, 0.1)
	var dark_c := Color(0.12, 0.22, 0.07)
	var vein_c := Color(0.32, 0.43, 0.18)
	var yellow_c := Color(0.55, 0.5, 0.18)
	var brown_c := Color(0.36, 0.22, 0.1)
	var rim_red := Color(0.4, 0.14, 0.12)
	var under := Color(0.36, 0.12, 0.17)
	var thick := 0.03
	var pts: Array = []
	var cols: Array = []
	for i in rings + 1:
		var t := float(i) / float(rings)
		var half := 0.025 + 0.07 * t                     # the slit widens a little toward the rim
		var row: Array = []
		var crow: Array = []
		for j in segs + 1:
			var f := float(j) / float(segs)
			var th := half + (TAU - half * 2.0) * f
			var rr := t
			# The two lobes either side of the slit end in blunt points.
			var lobe := exp(-pow((th - half) / 0.22, 2.0)) + exp(-pow((TAU - half - th) / 0.22, 2.0))
			rr *= 1.0 + 0.05 * lobe * t + 0.025 * sin(th * 3.0 + ph2) * t + 0.012 * sin(th * 7.0 + ph1) * t
			if bite:
				var bd := absf(angle_difference(th, bite_a))
				rr *= 1.0 - 0.13 * smoothstep(0.22, 0.0, bd) * smoothstep(0.7, 1.0, t)
			# Dished slightly at the stalk, flat across, the rim faintly waved and (young pads) turned up.
			var y := -0.025 * (1.0 - smoothstep(0.0, 0.35, t))
			y += upturn * smoothstep(0.82, 1.0, t) + 0.012 * smoothstep(0.6, 1.0, t) * sin(th * 6.0 + ph1)
			# Veins: shallow grooves fanning out from the middle.
			var vein := pow(absf(cos(th * veins * 0.5)), 24.0) * smoothstep(0.05, 0.25, t) * (1.0 - 0.6 * t)
			y -= 0.004 * vein
			var p := Vector3(cos(th) * rr, y, sin(th) * rr)
			row.append(p)
			# Colour.
			var m := mottle(p.x, p.z, 1.0 + 0.2 * float(variant))
			var c := top_c.lerp(dark_c, clampf(0.5 - t, 0.0, 1.0) * 0.6)
			c = c.lerp(dark_c, clampf(m, 0.0, 1.0) * 0.5).lerp(yellow_c, clampf(-m, 0.0, 1.0) * 0.25 * (0.4 + age))
			c = c.lerp(vein_c, vein * 0.55)
			# Age: the rim yellows, then browns in patches.
			var rim := smoothstep(0.7, 1.0, t)
			var patchy := 0.5 + 0.5 * sin(th * 4.0 + ph2) * sin(th * 9.0 + ph1)
			c = c.lerp(yellow_c, rim * age * 0.7 * patchy)
			c = c.lerp(brown_c, smoothstep(0.88, 1.0, t) * smoothstep(0.4, 0.9, age) * patchy * 0.8)
			# A few small brown spots where insects have grazed.
			var spot := mottle(p.x * 3.3 + float(variant), p.z * 3.1, 1.3)
			c = c.lerp(brown_c, smoothstep(0.55, 0.75, spot) * 0.55 * smoothstep(0.2, 0.4, t))
			# Young pads blush red at the rim.
			c = c.lerp(rim_red, smoothstep(0.93, 1.0, t) * (0.6 - 0.5 * age))
			crow.append(c)
		pts.append(row)
		cols.append(crow)
	var mesh := ArrayMesh.new()
	# The top, with smooth shading.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings + 1:
		for j in segs + 1:
			st.set_color(cols[i][j])
			st.add_vertex(pts[i][j])
	var w := segs + 1
	for i in rings:
		for j in segs:
			var a := i * w + j
			var b := a + 1
			var c2 := a + w
			var d := c2 + 1
			st.add_index(a); st.add_index(b); st.add_index(c2)
			st.add_index(b); st.add_index(d); st.add_index(c2)
	st.generate_normals()
	st.commit(mesh)
	# The underside and the thin rim round the edge and down both sides of the slit.
	var ub := SurfaceTool.new()
	ub.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings:
		for j in segs:
			var q00: Vector3 = pts[i][j] - Vector3(0, thick, 0)
			var q01: Vector3 = pts[i][j + 1] - Vector3(0, thick, 0)
			var q10: Vector3 = pts[i + 1][j] - Vector3(0, thick, 0)
			var q11: Vector3 = pts[i + 1][j + 1] - Vector3(0, thick, 0)
			for v in [q00, q10, q01, q01, q10, q11]:
				ub.set_normal(Vector3.DOWN)
				ub.set_color(under)
				ub.add_vertex(v)
	var edge := func(p0: Vector3, p1: Vector3, out: Vector3) -> void:
		for v in [p0, p0 - Vector3(0, thick, 0), p1, p1, p0 - Vector3(0, thick, 0), p1 - Vector3(0, thick, 0)]:
			ub.set_normal(out)
			ub.set_color(rim_red.darkened(0.55))
			ub.add_vertex(v)
	for j in segs:
		var p0: Vector3 = pts[rings][j]
		var p1: Vector3 = pts[rings][j + 1]
		edge.call(p0, p1, Vector3(p0.x, 0.0, p0.z).normalized())
	for i in rings:
		edge.call(pts[i][0], pts[i + 1][0], Vector3(0, 0, -1))
		edge.call(pts[i][segs], pts[i + 1][segs], Vector3(0, 0, 1))
	ub.commit(mesh)
	return mesh

# A water lily in flower, held just above the pad on the far side: four green sepals, three rings of pointed,
# cupped petals (white flushed pink, or pink), and a ring of golden stamens round a yellow centre.
func build_flower() -> void:
	if petal_mat == null:
		petal_mat = StandardMaterial3D.new()
		petal_mat.vertex_color_use_as_albedo = true
		petal_mat.vertex_color_is_srgb = true
		petal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		petal_mat.roughness = 0.55
		petal_mat.backlight_enabled = true       # thin petals let the light through
		petal_mat.backlight = Color(0.35, 0.3, 0.28)
	if flower_cache.size() < 2:
		flower_cache.append(build_bloom(flower_cache.size()))
	var mi := MeshInstance3D.new()
	mi.mesh = flower_cache[randi() % flower_cache.size()]
	mi.material_override = petal_mat
	mi.position = Vector3(radius * 0.45, 0.06, 0)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3.ONE * clampf(radius / 2.2, 0.8, 1.1)
	add_child(mi)

# One petal (or sepal) from `base`, pointing out at angle `a` and lifted by `tilt` from flat: length l, width w,
# cupped across by `cup`, coloured c0 at the base to c1 at the tip.
static func petal(st: SurfaceTool, base: Vector3, a: float, tilt: float, l: float, w: float, cup: float, c0: Color, c1: Color, seed: float) -> void:
	var nu := 7
	var nv := 4
	var dir := Vector3(cos(a), 0.0, sin(a))
	var side := Vector3(-sin(a), 0.0, cos(a))
	var bas := Basis(side, tilt)             # lift the petal about its sideways axis
	for i in nu + 1:
		var u := float(i) / float(nu)
		var half := w * 0.5 * pow(sin(PI * pow(u, 0.75)), 0.8) * (1.0 - 0.15 * u)   # narrow foot, widest past the middle, a point
		for j in nv + 1:
			var v := float(j) / float(nv) * 2.0 - 1.0
			var local := dir * (l * u) + side * (half * v) + Vector3(0, cup * w * v * v + 0.06 * l * u * u * (0.5 + 0.5 * sin(seed)), 0)
			var c := c0.lerp(c1, smoothstep(0.2, 1.0, u)).darkened(0.06 * absf(v) * (1.0 - u))
			st.set_color(c)
			st.add_vertex(base + bas * local)

static func petal_indices(st: SurfaceTool, start: int) -> void:
	var nu := 7
	var nv := 4
	var w := nv + 1
	for i in nu:
		for j in nv:
			var a := start + i * w + j
			st.add_index(a); st.add_index(a + w); st.add_index(a + 1)
			st.add_index(a + 1); st.add_index(a + w); st.add_index(a + w + 1)

static func build_bloom(variant: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	var per := 8 * 5   # vertices in one petal: (7 + 1) along by (4 + 1) across
	var white := Color(0.94, 0.92, 0.88)
	var pink := Color(0.9, 0.55, 0.66) if variant == 1 else Color(0.93, 0.78, 0.8)
	var base_c := white if variant == 0 else Color(0.94, 0.8, 0.82)
	# Sepals: green backs, lying nearly flat on the water.
	for k in 4:
		var a := float(k) * TAU / 4.0 + 0.4
		petal(st, Vector3.ZERO, a, 0.12, 0.62, 0.26, 0.05, Color(0.25, 0.32, 0.14), Color(0.42, 0.44, 0.24), float(k))
		petal_indices(st, count * per); count += 1
	# Three rings of petals, each more upright and shorter than the one outside it.
	var rings := [[8, 0.3, 0.56, 0.3, 0.0], [8, 0.62, 0.48, 0.27, 0.4], [6, 0.95, 0.36, 0.22, 0.15]]
	for r: Array in rings:
		var n: int = r[0]
		for k in n:
			var a := (float(k) + float(r[4])) * TAU / float(n) + 0.2 * (hash1(float(k) * 3.3 + float(variant)) - 0.5)
			var tilt: float = float(r[1]) + 0.12 * (hash1(float(k) * 1.7) - 0.5)
			petal(st, Vector3(0, 0.02, 0), a, tilt, float(r[2]), float(r[3]), 0.2, base_c, pink, float(k))
			petal_indices(st, count * per); count += 1
	# Stamens: a ring of short golden strips curving in over the centre.
	for k in 14:
		var a := float(k) * TAU / 14.0
		petal(st, Vector3(cos(a) * 0.05, 0.04, sin(a) * 0.05), a, 1.25, 0.16, 0.035, 0.0, Color(0.85, 0.6, 0.12), Color(0.98, 0.82, 0.3), float(k))
		petal_indices(st, count * per); count += 1
	st.generate_normals()
	var mesh := st.commit()
	# The yellow centre (the stigma disc).
	var disc := SphereMesh.new()
	disc.radius = 0.07
	disc.height = 0.06
	disc.radial_segments = 10
	disc.rings = 4
	var arr := disc.get_mesh_arrays()
	var dc := PackedColorArray()
	dc.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	dc.fill(Color(0.88, 0.72, 0.2))
	arr[Mesh.ARRAY_COLOR] = dc
	var dv := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	for i in dv.size():
		dv[i] += Vector3(0, 0.06, 0)
	arr[Mesh.ARRAY_VERTEX] = dv
	arr[Mesh.ARRAY_TANGENT] = null
	arr[Mesh.ARRAY_TEX_UV] = null
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

func _physics_process(delta: float) -> void:
	if lake.is_empty():
		return
	time += delta
	var level := float(lake.get("level_now", lake.get("level0", base_y)))
	if water_manager != null:
		level = water_manager.body_level_at(lake, global_position.x, global_position.z)
	var y := level + 0.02 + sin(time * 0.9 + phase) * 0.025
	if absf(global_position.y - y) > 0.002:
		global_position.y = y

# The long stalks that hold a pad (and its flower) to the root on the lake bed: soft, a little slack so
# they curve, reddish green near the pad and dull olive down in the dark. Scaled to the pad, so built in
# the pad's own units.
func build_stalks() -> void:
	var b := Flora.Builder.new()
	var depth := stem_depth / radius
	var foot := Vector3(randf_range(-0.6, 0.6), -depth, randf_range(-0.6, 0.6))
	var top := Vector3(0, 0.04, 0)
	var sway := Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
	var pts: Array = []
	for k in 7:
		var t := float(k) / 6.0
		pts.append(top.lerp(foot, t) + sway * sin(t * PI))
	var r := 0.035 / maxf(radius * 0.5, 0.5)
	FloraModels.tube(b, pts, r, r * 1.2, Color(0.4, 0.2, 0.14), Color(0.2, 0.22, 0.1), 5, 12)
	if flower:
		var fp := Vector3(0.45, 0.06, 0)
		var fpts: Array = []
		for k in 7:
			var t := float(k) / 6.0
			fpts.append(fp.lerp(foot + Vector3(0.05, 0, 0.05), t) - sway * 0.6 * sin(t * PI))
		FloraModels.tube(b, fpts, r * 0.9, r * 1.1, Color(0.36, 0.3, 0.14), Color(0.2, 0.22, 0.1), 5, 12)
	# The rhizome on the bed: a thick knobbly root the stalks rise from.
	FloraModels.tube(b, [foot + Vector3(-0.25, -0.03, 0.12), foot + Vector3(-0.05, 0.0, 0.03), foot + Vector3(0.12, 0.0, -0.05), foot + Vector3(0.3, -0.03, -0.02)], r * 1.8, r * 1.3, Color(0.3, 0.24, 0.14), Color(0.26, 0.2, 0.12), 6, 6)
	var mi := MeshInstance3D.new()
	mi.mesh = b.build()
	mi.material_override = leaf_material()
	mi.scale = Vector3.ONE * radius
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
