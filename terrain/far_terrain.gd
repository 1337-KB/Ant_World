class_name FarTerrain
extends Node3D

# A cheap, simple picture of the land far beyond the detailed ground, so you can see the hills
# and the colors of the biomes out to the horizon. It is a plain grid of heights taken straight
# from the world's height formula (no digging, no tunnels, no scenery), built a little at a
# time so it never stutters, and rebuilt around you as you walk. The detailed ground is drawn
# over it near you, and the distance fog fades it into the haze. Simple stand-ins of the trees that
# grow in each kind of woodland (far_trees.gd) and of the termite mounds stand on it.

const SLICE_MS := 3.0          # time spent building per frame
const WATER_COLOR := Color(0.18, 0.42, 0.62)
const FarTrees := preload("res://terrain/far_trees.gd")   # the stand-in trees

# The game uses two of these: a finer one for the middle distance and a coarse one for the horizon.
# Their settings are given when they are made (see make_far_terrain in main.gd).
var radius := 900.0            # how far out the picture reaches
var step := 16.0               # distance between grid points
var hole := 24.0               # fixed hole radius, or zero for a moving opening under the ant
var backing: ShaderMaterial
const BACKING_SHADER := """
shader_type spatial;
uniform vec2 player_xz;
varying vec2 world_xz;
void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	// Leave nearby excavations and tunnel entrances completely open.
	if (distance(world_xz, player_xz) < 36.0) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
"""
var rebuild_dist := 32.0       # rebuild the picture when you are this far from its middle
var sink := 2.5                # drawn this far under the real ground, so the detailed ground always wins
var tree_skip := 285.0         # real trees are drawn up to about here, so none are added closer
var tree_chance := 0.55        # share of grid points that get a tree, in the thickest woods (the forest's)
var draw_mounds := true
var density_fn: Callable       # (x, z) -> how thick the woods are here (1 normal; terrain.gd stand_density)
var woodland_fn: Callable      # (x, z, biome) -> the kind of woodland here, so its own trees stand in for it (woodlands.gd)
var field_fn: Callable         # (x, z) -> the angle the field boundaries run at here, for the hedgerows (woodlands.gd)
var tree_mat: ShaderMaterial
var coarse := false            # plainer stand-in trees, for the horizon picture

# The stand-in trees fade in by distance from the camera, over the same few units where the real trees
# fade out (Main.tree_fade_end), so the hand-over has neither a gap nor doubled trees. Being worked out
# on screen, it stays right however far you have walked since the picture was last rebuilt. They are lit
# like the real trees' leaves: the same regional colour (region_tint.gdshaderinc), autumn included, and
# sunlight shining through. Their vertex alpha says what each part is: 0 wood, 0.5 evergreen needles or
# fronds, 1 leaves that can turn.
const TREE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://visuals/region_tint.gdshaderinc"
uniform float handover = 186.0;   // real trees are gone by here
uniform float band = 14.0;        // over how far the stand-ins fade in
// Which 32-unit squares already show their real trees (streaming.gd, update_ready_mask): 1 shown, 0 still loading.
// Where the real trees are still loading, the stand-in stays, even inside the hand-over, so you never see the woods
// ahead empty and then fill in.
uniform sampler2D ready_mask : filter_nearest, repeat_disable;
uniform vec2 mask_origin = vec2(0.0);
uniform float mask_span = 1.0;
uniform bool use_mask = false;
varying float dist;
varying vec2 pxz;
varying float loading;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
void vertex() {
	dist = length(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz);
	pxz = MODEL_MATRIX[3].xz;
	loading = 0.0;
	vec2 muv = (pxz - mask_origin) / mask_span;
	if (use_mask && all(greaterThanEqual(muv, vec2(0.0))) && all(lessThan(muv, vec2(1.0)))) {
		loading = 1.0 - textureLod(ready_mask, muv, 0.0).r;
	}
}
void fragment() {
	if (hash21(FRAGCOORD.xy) > max(smoothstep(handover - band, handover, dist), loading)) {
		discard;
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;   // undo the automatic back-face flip: the meshes' normals point outward however they wind
	}
	ALBEDO = rt_leaf(COLOR.rgb, pxz, pxz, step(0.75, COLOR.a));
	ROUGHNESS = 1.0;
	BACKLIGHT = ALBEDO * 0.35 * step(0.25, COLOR.a);   // sunlight shines through leaves, not through wood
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
var last: Dictionary = {}      # the picture on show's samples, reused where the next picture overlaps it (update)
var indices := PackedInt32Array()
var colors_cache := {}
var tree_nodes := {}           # kind and picture-relative sector -> draw batch
var mounds_node: MultiMeshInstance3D
var marks_node: MultiMeshInstance3D


func _ready() -> void:
	n = int(radius * 2.0 / step) + 1
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mesh_node = MeshInstance3D.new()
	mesh_node.material_override = mat
	if hole == 0.0:
		backing = ShaderMaterial.new()
		backing.shader = Shader.new()
		backing.shader.code = BACKING_SHADER
		mesh_node.material_override = backing
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_node.extra_cull_margin = 2000.0
	add_child(mesh_node)

	tree_mat = ShaderMaterial.new()
	var tsh := Shader.new()
	tsh.code = TREE_SHADER
	tree_mat.shader = tsh
	coarse = step >= 16.0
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

# A far mound: the broad base (its height is the mound's H) with the main chimney rising out of it to
# Terrain.TOWER_HEIGHT times that, as terrain.gd builds them up close. Heights in units of H, radii of R.
func mound_mesh() -> ArrayMesh:
	var pts := []
	var n := 16
	for i in n + 1:
		var y := Terrain.TOWER_HEIGHT * float(i) / float(n)
		var body := pow(maxf(1.0 - y, 0.0), Terrain.MOUND_TAPER) if y < 1.0 else 0.0
		var t := 1.0 - y / Terrain.TOWER_HEIGHT
		var tower := Terrain.TOWER_WIDTH * pow(t, Terrain.TOWER_TAPER) * (0.82 + 0.18 * t)
		pts.append(Vector2(0.0 if i == n else maxf(body, tower), y))
	return lathe(pts, 14)

# Stand-ins are made from at least this close (or the edge of the picture's hole), so they can stand in for real trees
# that are still loading, not only for the ones past the hand-over.
const LOADING_COVER := 48.0

# Where the real trees hand over to the stand-ins (Main.apply_draw_distance). Stand-ins are made from a
# little inside it, so the fade has trees to fade in, and the picture is rebuilt to match.
func set_handover(d: float) -> void:
	if tree_mat != null:
		tree_mat.set_shader_parameter("handover", d)
	var skip := maxf(minf(d - 40.0, LOADING_COVER), hole)
	if absf(skip - tree_skip) > 1.0:
		tree_skip = skip
		center = Vector2(INF, INF)

func color_of(kind: int) -> Color:
	if not colors_cache.has(kind):
		colors_cache[kind] = Look.mute(SurfaceMesher.block_color(kind))
	return colors_cache[kind]

# Called every frame with where you are. A rebuild runs a slice at a time: the samples (heights, colours, water and
# stand-in trees), then the mesh rows, then each kind of stand-in tree, and only then is the new picture shown. The grid
# is snapped to `step`, so where the new picture overlaps the last one its samples are copied over rather than worked
# out again: walking only costs the strip of new ground along the edge.
func update(pos: Vector2) -> void:
	if backing != null:
		backing.set_shader_parameter("player_xz", pos)
	if job.is_empty() and center.distance_to(pos) > rebuild_dist and height_fn.is_valid():
		var snap_pos := Vector2(roundf(pos.x / step) * step, roundf(pos.y / step) * step)
		# Packed arrays are copied when read from a dictionary, so they are sized first and then stored.
		var h0 := PackedFloat32Array()
		var c0 := PackedColorArray()
		var w0 := PackedByteArray()
		var d0 := PackedByteArray()   # 1 where the sample was worked out (everything but the middle of the hole)
		var t0 := PackedByteArray()   # the stand-in tree there: 0 not asked yet, 1 none, 2 one (kept in "tree_at")
		h0.resize(n * n)
		c0.resize(n * n)
		w0.resize(n * n)
		d0.resize(n * n)
		t0.resize(n * n)
		var at := []
		at.resize(n * n)
		job = {"center": snap_pos, "row": 0, "mesh_row": 0, "h": h0, "col": c0, "water": w0, "done": d0, "tree": t0,
			"tree_at": at, "trees": []}
	if job.is_empty():
		return
	var start := Time.get_ticks_usec()
	if int(job["row"]) < n and not sample_rows(start):
		return
	if int(job["mesh_row"]) < n and not mesh_rows(start):
		return
	if not build_stand_ins(start):
		return
	finish()

# Works out sample rows until the slice runs out. True when every row is done.
func sample_rows(start: int) -> bool:
	var cen: Vector2 = job["center"]
	var hs: PackedFloat32Array = job["h"]
	var cs: PackedColorArray = job["col"]
	var ws: PackedByteArray = job["water"]
	var ds: PackedByteArray = job["done"]
	var ts: PackedByteArray = job["tree"]
	var tree_at: Array = job["tree_at"]
	var trees: Array = job["trees"]
	var old_h: PackedFloat32Array = last.get("h", PackedFloat32Array())
	var old_c: PackedColorArray = last.get("col", PackedColorArray())
	var old_w: PackedByteArray = last.get("water", PackedByteArray())
	var old_d: PackedByteArray = last.get("done", PackedByteArray())
	var old_t: PackedByteArray = last.get("tree", PackedByteArray())
	var old_at: Array = last.get("tree_at", [])
	var reuse := old_d.size() == n * n
	var shift := Vector2i.ZERO   # how many grid points the picture moved since the last one
	if reuse:
		var was: Vector2 = last["center"]
		shift = Vector2i(roundi((cen.x - was.x) / step), roundi((cen.y - was.y) / step))
	var finished := true
	while int(job["row"]) < n:
		var r := int(job["row"])
		var old_r := r + shift.y
		for c in n:
			var x := cen.x - radius + float(c) * step
			var z := cen.y - radius + float(r) * step
			var i := r * n + c
			var dist := Vector2(x - cen.x, z - cen.y).length()
			if dist < hole - 2.0 * step:
				continue   # inside the hole nothing is drawn, so do not spend time on it
			var old_col := c + shift.x
			var oi := old_r * n + old_col if reuse and old_r >= 0 and old_r < n and old_col >= 0 and old_col < n else -1
			if oi >= 0 and old_d[oi] == 1:
				hs[i] = old_h[oi]
				cs[i] = old_c[oi]
				ws[i] = old_w[oi]
				ts[i] = old_t[oi]
				tree_at[i] = old_at[oi]
			else:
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
			ds[i] = 1
			if ws[i] == 0 and biome_fn.is_valid() and dist > tree_skip:
				if ts[i] == 0:
					ts[i] = 1
					if not (glade_fn.is_valid() and float(glade_fn.call(x, z)) > 0.1):
						var planted := []
						plant_stand_in(x, z, hs[i] + sink, planted)
						if not planted.is_empty():
							ts[i] = 2
							tree_at[i] = planted[0]
				if ts[i] == 2:
					trees.append(tree_at[i])
		job["row"] = r + 1
		if (Time.get_ticks_usec() - start) / 1000.0 > SLICE_MS:
			finished = false
			break
	job["h"] = hs      # store the work so far; the arrays above are copies
	job["col"] = cs
	job["water"] = ws
	job["done"] = ds
	job["tree"] = ts
	return finished

# Works out the mesh's vertex rows (positions and normals) until the slice runs out. True when every row is done.
func mesh_rows(start: int) -> bool:
	var cen: Vector2 = job["center"]
	var hs: PackedFloat32Array = job["h"]
	var ws: PackedByteArray = job["water"]
	var verts: PackedVector3Array = job.get("verts", PackedVector3Array())
	var norms: PackedVector3Array = job.get("norms", PackedVector3Array())
	if verts.is_empty():
		verts.resize(n * n)
		norms.resize(n * n)
	var finished := true
	while int(job["mesh_row"]) < n:
		var r := int(job["mesh_row"])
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
		job["mesh_row"] = r + 1
		if (Time.get_ticks_usec() - start) / 1000.0 > SLICE_MS:
			finished = false
			break
	job["verts"] = verts
	job["norms"] = norms
	return finished

# Fills one kind of stand-in tree at a time until the slice runs out. True when every kind is done.
func build_stand_ins(start: int) -> bool:
	if not job.has("kinds"):
		var by_kind := {}
		# Bound each MultiMesh to one part of the view. Relative keys keep
		# the node pool bounded as the picture moves across the world.
		var cen: Vector2 = job["center"]
		for t: Array in job["trees"]:
			var sx := clampi(floori((float(t[0]) - cen.x) * 2.0 / radius), -2, 1)
			var sz := clampi(floori((float(t[2]) - cen.y) * 2.0 / radius), -2, 1)
			var batch := "%s:%d" % [t[5], (sx + 2) * 4 + sz + 2]
			if not by_kind.has(batch):
				by_kind[batch] = []
			(by_kind[batch] as Array).append(t)
		job["by_kind"] = by_kind
		job["kinds"] = by_kind.keys()
		job["built"] = {}
	var kinds: Array = job["kinds"]
	while not kinds.is_empty():
		var batch: String = kinds.pop_back()
		var group: Array = job["by_kind"][batch]
		job["built"][batch] = make_stand_ins(group, FarTrees.mesh(group[0][5], coarse))
		if (Time.get_ticks_usec() - start) / 1000.0 > SLICE_MS:
			return kinds.is_empty()
	return true

# Shows the finished picture: the ground, its stand-in trees and the far mounds and dye stones, all at once.
func finish() -> void:
	var cen: Vector2 = job["center"]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = job["verts"]
	arrays[Mesh.ARRAY_NORMAL] = job["norms"]
	arrays[Mesh.ARRAY_COLOR] = job["col"]
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh_node.mesh = mesh
	center = cen
	build_props(cen, job["built"])
	last = {"center": cen, "h": job["h"], "col": job["col"], "water": job["water"], "done": job["done"],
		"tree": job["tree"], "tree_at": job["tree_at"]}
	job = {}

# A stand-in tree for the grid point at (x, z), when one grows there: the woods are as thick as their kind of woodland
# (far_trees.gd), thinner or thicker in patches as the real woods are (density_fn), and the tree is one of the kinds
# that really grow there. Which woodland a spot is in is only asked where a tree might stand.
func plant_stand_in(x: float, z: float, ground: float, trees: Array) -> void:
	var hh := hash(Vector2i(roundi(x / step), roundi(z / step)))
	var biome := int(biome_fn.call(x, z))
	var most := FarTrees.most(biome)
	var chance := tree_chance * most
	if density_fn.is_valid():
		chance *= float(density_fn.call(x, z))   # thickets and thin patches, as the real woods
	var roll := float(hh & 255) / 255.0
	if roll >= chance:
		return
	var stand := FarTrees.stand_of(str(woodland_fn.call(x, z, biome)) if woodland_fn.is_valid() else "", biome)
	if roll >= chance * float(stand[0]) / most:
		return
	var h2 := hash(Vector3i(roundi(x / step), roundi(z / step), 71))
	var kind := FarTrees.pick(stand, float(h2 & 1023) / 1023.0)
	var px := x + float((hh >> 8) & 15) - 7.5
	var pz := z + float((hh >> 12) & 15) - 7.5
	var field := float(field_fn.call(px, pz)) if kind == "hedge" and field_fn.is_valid() else 0.0
	trees.append([px, ground, pz, 0.8 + 0.6 * float((hh >> 24) & 255) / 255.0, FarTrees.tint(kind, hh, h2), kind,
		FarTrees.yaw(kind, h2, field)])

# One kind of stand-in tree, all of them: each a little bigger or smaller and broader or narrower, turned its own way.
func make_stand_ins(list: Array, mesh: ArrayMesh) -> MultiMesh:
	var tm := MultiMesh.new()
	tm.transform_format = MultiMesh.TRANSFORM_3D
	tm.use_colors = true
	tm.mesh = mesh
	tm.instance_count = list.size()
	var buf := PackedFloat32Array()
	buf.resize(list.size() * 16)
	for i in list.size():
		var t: Array = list[i]
		var sc: float = lerpf(0.8, 1.15, (float(t[3]) - 0.8) / 0.6)
		var wide := 0.9 + 0.25 * fposmod(float(t[0]) * 1.3 + float(t[2]) * 0.2, 1.0)
		var b := Basis(Vector3.UP, float(t[6])).scaled(Vector3(sc * wide, sc, sc * wide))
		var col: Color = t[4]
		var o := i * 16
		buf[o] = b.x.x
		buf[o + 1] = b.y.x
		buf[o + 2] = b.z.x
		buf[o + 3] = float(t[0])
		buf[o + 4] = b.x.y
		buf[o + 5] = b.y.y
		buf[o + 6] = b.z.y
		buf[o + 7] = float(t[1]) - 0.5
		buf[o + 8] = b.x.z
		buf[o + 9] = b.y.z
		buf[o + 10] = b.z.z
		buf[o + 11] = float(t[2])
		buf[o + 12] = col.r
		buf[o + 13] = col.g
		buf[o + 14] = col.b
		buf[o + 15] = col.a
	if not list.is_empty():
		tm.buffer = buf
	return tm

# Reuse one node per batch. The mesh bounds include all instance transforms.
func tree_node(kind: String) -> MultiMeshInstance3D:
	if not tree_nodes.has(kind):
		var mmi := MultiMeshInstance3D.new()
		mmi.material_override = tree_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		tree_nodes[kind] = mmi
	return tree_nodes[kind]

# Trees and termite mounds standing on the far ground, so forests and mounds show out to the horizon. `built` holds the
# stand-in trees already filled for each kind (build_stand_ins).
func build_props(cen: Vector2, built: Dictionary) -> void:
	for kind: String in tree_nodes:
		if not built.has(kind):
			(tree_nodes[kind] as MultiMeshInstance3D).multimesh = null
	for kind: String in built:
		tree_node(kind).multimesh = built[kind]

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
