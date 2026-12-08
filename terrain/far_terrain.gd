class_name FarTerrain
extends Node3D

# A cheap, simple picture of the land far beyond the detailed ground, so you can see the hills
# and the colors of the biomes out to the horizon. It is a plain grid of heights taken straight
# from the world's height formula (no digging, no tunnels, no scenery), built a little at a
# time so it never stutters, and rebuilt around you as you walk. The detailed ground is drawn
# over it near you, and the distance fog fades it into the haze.

const SLICE_MS := 3.0          # time spent building per frame
const WATER_COLOR := Color(0.18, 0.42, 0.62)

# The game uses two of these: a finer one for the middle distance and a coarse one for the horizon.
# Their settings are given when they are made (see make_far_terrain in main.gd).
var radius := 900.0            # how far out the picture reaches
var step := 16.0               # distance between grid points
var hole := 24.0               # nothing is drawn this close to the middle (the detailed ground, or a finer picture, covers it)
var rebuild_dist := 32.0       # rebuild the picture when you are this far from its middle
var sink := 2.5                # drawn this far under the real ground, so the detailed ground always wins
var tree_skip := 285.0         # real trees are drawn up to about here, so none are added closer
var tree_chance := 0.55        # share of grid points that get a tree, in wooded biomes
var draw_mounds := true
var density_fn: Callable       # (x, z) -> how thick the woods are here (1 normal; terrain.gd stand_density)
var woodland_fn: Callable      # (x, z, biome) -> the kind of woodland here, for the stand-ins' colour (woodlands.gd)
var tree_mat: ShaderMaterial

# The stand-in trees fade in by distance from the camera, over the same few units where the real trees
# fade out (Main.tree_fade_end), so the hand-over has neither a gap nor doubled trees. Being worked out
# on screen, it stays right however far you have walked since the picture was last rebuilt.
const TREE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float handover = 186.0;   // real trees are gone by here
uniform float band = 14.0;        // over how far the stand-ins fade in
varying float dist;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
void vertex() {
	dist = length(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz);
}
void fragment() {
	if (hash21(FRAGCOORD.xy) > smoothstep(handover - band, handover, dist)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
"""

var height_fn: Callable        # (x, z) -> ground height
var kind_fn: Callable          # (x, z) -> block id of the surface
var edge_fn: Callable          # (x, z) -> distance to the edge of the world (negative outside)
var glade_fn: Callable         # (x, z) -> how much of a meadow this is (0 to 1); no stand-in trees grow there
var biome_fn: Callable         # (x, z) -> biome number
var lake_fn: Callable          # (x, z) -> lake water level, or a huge negative number when not over a lake
var mounds_fn: Callable        # (center, radius) -> mounds as {x, z, gh, R, H}
var marks_fn: Callable         # (center, far, near) -> dye stones as [x, ground, z, colour] (pigments.gd)
var marks_min := 0.0           # dye stones closer than this are left to the real ones
var river_width := 17.0
var river_level := 37.5

var n := 0                     # grid points per side
var mesh_node: MeshInstance3D
var center := Vector2(INF, INF)   # middle of the picture on show
var job: Dictionary = {}
var indices := PackedInt32Array()
var colors_cache := {}
var trees_node: MultiMeshInstance3D
var bare_node: MultiMeshInstance3D
var umbrella_node: MultiMeshInstance3D   # savanna stand-ins: flat-topped acacias
var bottle_node: MultiMeshInstance3D     # and baobabs
var mounds_node: MultiMeshInstance3D
var marks_node: MultiMeshInstance3D


func _ready() -> void:
	n = int(radius * 2.0 / step) + 1
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mesh_node = MeshInstance3D.new()
	mesh_node.material_override = mat
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_node.extra_cull_margin = 2000.0
	add_child(mesh_node)

	tree_mat = ShaderMaterial.new()
	var tsh := Shader.new()
	tsh.code = TREE_SHADER
	tree_mat.shader = tsh
	trees_node = MultiMeshInstance3D.new()
	trees_node.material_override = tree_mat
	trees_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trees_node.extra_cull_margin = 2000.0
	add_child(trees_node)
	bare_node = MultiMeshInstance3D.new()
	bare_node.material_override = tree_mat
	bare_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bare_node.extra_cull_margin = 2000.0
	add_child(bare_node)
	umbrella_node = MultiMeshInstance3D.new()
	umbrella_node.material_override = tree_mat
	umbrella_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	umbrella_node.extra_cull_margin = 2000.0
	add_child(umbrella_node)
	bottle_node = MultiMeshInstance3D.new()
	bottle_node.material_override = tree_mat
	bottle_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bottle_node.extra_cull_margin = 2000.0
	add_child(bottle_node)
	var mound_mat := StandardMaterial3D.new()
	mound_mat.albedo_color = Color(0.5, 0.35, 0.24)
	mound_mat.roughness = 1.0
	mound_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mounds_node = MultiMeshInstance3D.new()
	mounds_node.material_override = mound_mat
	mounds_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mounds_node.extra_cull_margin = 2000.0
	add_child(mounds_node)
	# Dye stones, in their own bright colours, so a pigment patch can be spotted across the land.
	var mark_mat := StandardMaterial3D.new()
	mark_mat.vertex_color_use_as_albedo = true
	mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marks_node = MultiMeshInstance3D.new()
	marks_node.material_override = mark_mat
	marks_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks_node.extra_cull_margin = 2000.0
	add_child(marks_node)
	# The triangles never change (the hole is always in the middle of the grid), so make them once.
	var mid := float(n - 1) * 0.5
	for r in n - 1:
		for c in n - 1:
			var qx := (float(c) + 0.5 - mid) * step
			var qz := (float(r) + 0.5 - mid) * step
			if Vector2(qx, qz).length() < hole:
				continue
			var i0 := r * n + c
			indices.append_array(PackedInt32Array([i0, i0 + 1, i0 + n, i0 + 1, i0 + n + 1, i0 + n]))

# A solid of revolution from (radius, height) points, bottom to top, with smooth outward normals.
func lathe(points: Array, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size() - 1:
		var p0: Vector2 = points[i]
		var p1: Vector2 = points[i + 1]
		var slope := (p0.x - p1.x) / maxf(p1.y - p0.y, 0.001)
		for j in segments:
			var a0 := TAU * float(j) / float(segments)
			var a1 := TAU * float(j + 1) / float(segments)
			var n0 := Vector3(cos(a0), slope, sin(a0)).normalized()
			var n1 := Vector3(cos(a1), slope, sin(a1)).normalized()
			var v00 := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var v01 := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var v10 := Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			var v11 := Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			for tri in [[v00, n0, v10, n0, v01, n1], [v01, n1, v10, n0, v11, n1]]:
				for k in 3:
					st.set_normal(tri[k * 2 + 1])
					st.add_vertex(tri[k * 2])
	return st.commit()

func tree_mesh() -> ArrayMesh:
	# Three stacked skirts on a short trunk, about 1 unit wide and 1 unit tall, scaled per tree.
	return lathe([Vector2(0.05, 0.0), Vector2(0.05, 0.12), Vector2(0.5, 0.12), Vector2(0.14, 0.45), Vector2(0.4, 0.4), Vector2(0.1, 0.72), Vector2(0.28, 0.66), Vector2(0.0, 1.0)], 7)

# Savanna stand-ins. An acacia, in real units (scaled only a little per tree, and turned so no two look the same):
# a leaning trunk forking into a few limbs, under a broad, flat, uneven canopy of several overlapping layers,
# about 20 across and 15 tall, the size of the real ones up close.
func umbrella_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fork := Vector3(1.0, 7.0, 0.3)
	add_rod(st, Vector3.ZERO, fork, 0.55, 0.42)
	var lobes := [Vector3(-3.5, 11.6, 1.5), Vector3(3.8, 12.2, -0.8), Vector3(0.4, 12.6, -3.6), Vector3(1.2, 11.9, 4.0), Vector3(-1.2, 12.9, -0.5)]
	var sizes := [Vector3(5.2, 1.2, 4.6), Vector3(5.8, 1.3, 5.0), Vector3(4.6, 1.1, 4.2), Vector3(4.4, 1.0, 4.0), Vector3(5.0, 1.3, 5.0)]
	for i in lobes.size():
		var c: Vector3 = lobes[i]
		add_rod(st, fork, Vector3(c.x * 0.7, c.y - 0.8, c.z * 0.7), 0.32, 0.18)
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 10
		sm.rings = 5
		st.append_from(sm, 0, Transform3D(Basis.from_scale(sizes[i]), c))
	return st.commit()

# A tapered rod from a to b, for the stand-ins' trunks and limbs.
func add_rod(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = rb
	cm.bottom_radius = ra
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	cm.rings = 1
	var dir := (b - a).normalized()
	var q := Quaternion(Vector3.UP, dir) if dir.dot(Vector3.UP) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	st.append_from(cm, 0, Transform3D(Basis(q), (a + b) * 0.5))

# And a baobab: a fat bottle of a trunk with a small, low, spreading crown.
func bottle_tree_mesh() -> ArrayMesh:
	return lathe([Vector2(3.6, 0.0), Vector2(4.2, 2.5), Vector2(3.6, 8.0), Vector2(2.3, 13.0), Vector2(5.5, 15.0), Vector2(6.0, 17.0), Vector2(3.5, 18.6), Vector2(0.0, 19.0)], 10)   # about 19 tall, in real units

# The stand-in shape for a tree here: 0 the usual pointed one, 1 a flat-topped acacia, 2 a baobab.
func tree_shape(biome: int, x: float, z: float) -> int:
	if biome != 5:
		return 0
	if woodland_fn.is_valid():
		var name := str(woodland_fn.call(x, z, biome))
		if name == "Baobab stand":
			return 2
	return 1

func bare_tree_mesh() -> ArrayMesh:
	# A thin trunk with a faint, sparse spray of branches, no leaves.
	return lathe([Vector2(0.045, 0.0), Vector2(0.03, 0.5), Vector2(0.0, 1.0), Vector2(0.0, 0.5), Vector2(0.3, 0.74), Vector2(0.0, 0.62), Vector2(0.2, 0.9), Vector2(0.0, 0.8)], 4)

func mound_mesh() -> ArrayMesh:
	var pts := []
	for i in 9:
		var t := float(i) / 8.0
		pts.append(Vector2(pow(1.0 - t, 0.7) * (1.0 if i < 8 else 0.0), t))
	return lathe(pts, 14)

# Where the real trees hand over to the stand-ins (Main.apply_draw_distance). Stand-ins are made from a
# little inside it, so the fade has trees to fade in, and the picture is rebuilt to match.
func set_handover(d: float) -> void:
	if tree_mat != null:
		tree_mat.set_shader_parameter("handover", d)
	var skip := maxf(d - 40.0, hole)
	if absf(skip - tree_skip) > 1.0:
		tree_skip = skip
		center = Vector2(INF, INF)

# How common stand-in trees are in each biome, against the forest (1).
const BIOME_TREES := [1.0, 0.0, 0.9, 0.6, 0.8, 0.12, 0.25]   # the savanna: scattered trees, open grass between

# Stand-in colours by kind of woodland, so a birch grove, a maple wood or a cherry grove reads from afar.
const WOODLAND_COLOR := {
	"Birch grove": Color(0.2, 0.34, 0.12), "Autumn maple wood": Color(0.5, 0.2, 0.06), "Spruce taiga": Color(0.05, 0.18, 0.1),
	"Ancient grove": Color(0.06, 0.2, 0.08), "Oak woodland": Color(0.1, 0.25, 0.09), "Larch woods": Color(0.36, 0.3, 0.08),
	"Snow-laden firs": Color(0.42, 0.46, 0.48), "Cherry blossom groves": Color(0.7, 0.45, 0.5), "Cypress bayou": Color(0.08, 0.2, 0.1),
	"Acacia plain": Color(0.2, 0.26, 0.1), "Baobab stand": Color(0.22, 0.24, 0.1), "Marula scrub": Color(0.18, 0.26, 0.1),
	"Willow marsh": Color(0.16, 0.3, 0.12), "Mangrove tangle": Color(0.08, 0.22, 0.1), "Pine slopes": Color(0.08, 0.28, 0.14),
	"Wind-bent ridge": Color(0.1, 0.22, 0.12), "Hedgerow meadow": Color(0.12, 0.26, 0.08),
}

func tree_color(biome: int, h: int, x: float = 0.0, z: float = 0.0) -> Color:
	var g := 0.85 + 0.3 * float((h >> 16) & 255) / 255.0
	if woodland_fn.is_valid() and biome != 3:
		var name := str(woodland_fn.call(x, z, biome))
		if WOODLAND_COLOR.has(name):
			var wc: Color = WOODLAND_COLOR[name]
			return Look.mute(Color(wc.r * g, wc.g * g, wc.b * g))
	match biome:
		4:
			return Look.mute(Color(0.1 * g, 0.24 * g, 0.11 * g))   # swamp
		5:
			return Look.mute(Color(0.2 * g, 0.25 * g, 0.1 * g))    # savanna
		6:
			return Look.mute(Color(0.11 * g, 0.27 * g, 0.1 * g))   # plains
		0:
			return Look.mute(Color(0.07 * g, 0.26 * g, 0.13 * g))
		2:
			return Look.mute(Color(0.08 * g, 0.28 * g, 0.14 * g))
		3:
			# Bare winter trees: dark grey-brown. Alpha 0.5 marks them as bare (alpha is otherwise unused here).
			return Look.mute(Color(0.26 * g, 0.24 * g, 0.24 * g, 0.5))
	return Color(0, 0, 0, 0)

func color_of(kind: int) -> Color:
	if not colors_cache.has(kind):
		colors_cache[kind] = Look.mute(SurfaceMesher.block_color(kind))
	return colors_cache[kind]

# Called every frame with where you are.
func update(pos: Vector2) -> void:
	if job.is_empty() and center.distance_to(pos) > rebuild_dist and height_fn.is_valid():
		var snap_pos := Vector2(roundf(pos.x / step) * step, roundf(pos.y / step) * step)
		# Packed arrays are copied when read from a dictionary, so they are sized first and then stored.
		var h0 := PackedFloat32Array()
		var c0 := PackedColorArray()
		var w0 := PackedByteArray()
		h0.resize(n * n)
		c0.resize(n * n)
		w0.resize(n * n)
		job = {"center": snap_pos, "row": 0, "h": h0, "col": c0, "water": w0, "trees": []}
	if job.is_empty():
		return
	var start := Time.get_ticks_usec()
	var cen: Vector2 = job["center"]
	var hs: PackedFloat32Array = job["h"]
	var cs: PackedColorArray = job["col"]
	var ws: PackedByteArray = job["water"]
	while int(job["row"]) < n:
		var r := int(job["row"])
		for c in n:
			var x := cen.x - radius + float(c) * step
			var z := cen.y - radius + float(r) * step
			var i := r * n + c
			if Vector2(x - cen.x, z - cen.y).length() < hole - 2.0 * step:
				continue   # inside the hole nothing is drawn, so do not spend time on it
			var lake := -1.0e9
			if lake_fn.is_valid():
				lake = float(lake_fn.call(x, z))
			if float(edge_fn.call(x, z)) < river_width:
				hs[i] = river_level          # the river, and open water beyond the edge of the world
				cs[i] = WATER_COLOR
				ws[i] = 1
			elif lake > -1.0e8:
				hs[i] = lake - 0.2           # a lake, so far-off lakes show as water instead of dry bowls
				cs[i] = WATER_COLOR
				ws[i] = 1
			else:
				hs[i] = float(height_fn.call(x, z)) - sink
				cs[i] = color_of(int(kind_fn.call(x, z)))
				ws[i] = 0
				if biome_fn.is_valid() and Vector2(x - cen.x, z - cen.y).length() > tree_skip and not (glade_fn.is_valid() and float(glade_fn.call(x, z)) > 0.1):
					var hh := hash(Vector2i(roundi(x / step), roundi(z / step)))
					var biome := int(biome_fn.call(x, z))
					var chance := tree_chance * float(BIOME_TREES[clampi(biome, 0, 6)])
					if density_fn.is_valid():
						chance *= float(density_fn.call(x, z))   # thickets and thin patches, as the real woods
					if float(hh & 255) / 255.0 < chance:
						var tc := tree_color(biome, hh, x, z)
						if tc.a > 0.0:
							(job["trees"] as Array).append([x + float((hh >> 8) & 15) - 7.5, hs[i] + sink, z + float((hh >> 12) & 15) - 7.5, 0.8 + 0.6 * float((hh >> 24) & 255) / 255.0, tc, tree_shape(biome, x, z)])
		job["row"] = r + 1
		if (Time.get_ticks_usec() - start) / 1000.0 > SLICE_MS:
			job["h"] = hs      # store the work so far; the arrays above are copies
			job["col"] = cs
			job["water"] = ws
			return
	finish(cen, hs, cs, ws)

func finish(cen: Vector2, hs: PackedFloat32Array, cs: PackedColorArray, ws: PackedByteArray) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(n * n)
	norms.resize(n * n)
	for r in n:
		for c in n:
			var i := r * n + c
			verts[i] = Vector3(cen.x - radius + float(c) * step, hs[i], cen.y - radius + float(r) * step)
			if ws[i] == 1:
				norms[i] = Vector3.UP
			else:
				var hl := hs[i - 1] if c > 0 else hs[i]
				var hr := hs[i + 1] if c < n - 1 else hs[i]
				var hu := hs[i - n] if r > 0 else hs[i]
				var hd := hs[i + n] if r < n - 1 else hs[i]
				norms[i] = Vector3(hl - hr, 2.0 * step, hu - hd).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh_node.mesh = mesh
	center = cen
	build_props(cen, job["trees"])
	job = {}

# Stand-ins built in real units (the savanna's): scaled evenly, a little, and each turned its own way.
func make_real_trees(list: Array, mesh: ArrayMesh, k: float) -> MultiMesh:
	var tm := MultiMesh.new()
	tm.transform_format = MultiMesh.TRANSFORM_3D
	tm.use_colors = true
	tm.mesh = mesh
	tm.instance_count = list.size()
	for i in list.size():
		var t: Array = list[i]
		var sc: float = lerpf(0.8, 1.15, (float(t[3]) - 0.8) / 0.6) * k
		var yaw := fposmod(float(t[0]) * 0.37 + float(t[2]) * 0.71, TAU)
		var wide := 0.9 + 0.25 * fposmod(float(t[0]) * 1.3 + float(t[2]) * 0.2, 1.0)
		tm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc * wide, sc, sc * wide)), Vector3(t[0], t[1] - 0.5, t[2])))
		var c: Color = t[4]
		c.a = 1.0
		tm.set_instance_color(i, c)
	return tm

func make_trees(list: Array, mesh: ArrayMesh) -> MultiMesh:
	var tm := MultiMesh.new()
	tm.transform_format = MultiMesh.TRANSFORM_3D
	tm.use_colors = true
	tm.mesh = mesh
	tm.instance_count = list.size()
	for i in list.size():
		var t: Array = list[i]
		var sc: float = t[3]
		tm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(7.0 * sc, 40.0 * sc, 7.0 * sc)), Vector3(t[0], t[1], t[2])))
		var c: Color = t[4]
		c.a = 1.0
		tm.set_instance_color(i, c)
	return tm

# Trees and termite mounds standing on the far ground, so forests and mounds show out to the horizon.
func build_props(cen: Vector2, trees: Array) -> void:
	var leafy := []
	var bare := []
	var umbrellas := []
	var bottles := []
	for t in trees:
		var tc: Color = t[4]
		if tc.a < 0.9:
			bare.append(t)
		elif int(t[5]) == 1:
			umbrellas.append(t)
		elif int(t[5]) == 2:
			bottles.append(t)
		else:
			leafy.append(t)
	trees_node.multimesh = make_trees(leafy, tree_mesh())
	bare_node.multimesh = make_trees(bare, bare_tree_mesh())
	umbrella_node.multimesh = make_real_trees(umbrellas, umbrella_tree_mesh(), 1.0)
	bottle_node.multimesh = make_real_trees(bottles, bottle_tree_mesh(), 1.0)

	var ms := []
	if mounds_fn.is_valid() and draw_mounds:
		ms = mounds_fn.call(cen, radius)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mound_mesh()
	mm.instance_count = ms.size()
	for i in ms.size():
		var m: Dictionary = ms[i]
		var r: float = float(m["R"]) * 0.9     # a little inside the real mound, so the real one covers it up close
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(r, float(m["H"]) * 0.97, r)), Vector3(m["x"], float(m["gh"]) - 8.0, m["z"])))
	mounds_node.multimesh = mm

	var ks: Array = marks_fn.call(cen, radius, marks_min) if marks_fn.is_valid() else []
	var km := MultiMesh.new()
	km.transform_format = MultiMesh.TRANSFORM_3D
	km.use_colors = true
	km.mesh = lathe([Vector2(1.3, 0.0), Vector2(1.1, 0.5), Vector2(0.8, 0.92), Vector2(0.0, 1.0)], 6)
	km.instance_count = ks.size()
	for i in ks.size():
		var k: Array = ks[i]
		# A little bigger than the real stone, so it still shows as a speck far off.
		km.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.4, Pigments.MARK_HEIGHT * 1.4, 1.4)), Vector3(k[0], float(k[1]) - sink * 0.5, k[2])))
		km.set_instance_color(i, k[3])
	marks_node.multimesh = km
