class_name HillGrass
extends RefCounted

# All the grass in the game: real blades, built in tiles that follow the ant. Forest, plains hills, swamp and
# savanna all use it, each with its own colours and height. This follows what the
# well known grass renderers do (the Ghost of Tsushima talk, the Godot grass series on hexaquo.at, GodotGrass):
#   - blades are real geometry, each a curved strip that tapers to a point, dark at the root and bright at the tip,
#     so the field has depth, self-shadowing and light moving through it, instead of looking like a flat carpet;
#   - a thick near ring of blades, a sparse far ring of wider blades, and past that the ground shader paints the
#     same colours (terrain_look.gd, meadow turf), so nothing pops or shows a bare edge;
#   - each ring fades by shrinking the blades to nothing with distance, never with hard cut-offs;
#   - the blade's normal is pulled toward "up", so the field is lit like the ground under it and does not flicker;
#   - the blades sway in a wind that rolls across the hills, and lean away from you as you walk through them.
#
# Tiles are built from the grid of ground heights worked out once per tile, so a tile costs about 50 noise lookups
# plus filling a buffer, and at most two are built per frame.

var m: Main

const TILE := 8.0
const NEAR_R := 24.0        # tiles whose centre is closer than this get the thick ring
const FAR_R := 64.0         # and tiles out to here get the sparse ring
const NEAR_DENSITY := 36.0  # blades per square unit in the thick ring
const FAR_DENSITY := 4.0    # and in the sparse ring (the blades are wider, so it still reads as full)
const AHEAD := 2.0          # tiles are built this far beyond the visible edge, so they already exist when the fade-in reaches them
const FAR_FROM := 15.0      # the sparse ring starts here, overlapping the thick one while it fades
const GRID := 5             # ground heights per tile side: every 2 units

var tiles := {}             # Vector3i(tile x, tile z, tier) -> MultiMeshInstance3D
var wanted: Array = []      # keys still to build, nearest first
var root: Node3D
var blade_mesh: ArrayMesh
var mats: Array = []
var last_tile := Vector2i(1 << 20, 1 << 20)
var scan_timer := 0.0
var dirty := {}             # tiles whose ground was dug or filled, to be rebuilt: Vector3i -> true

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://visuals/region_tint.gdshaderinc"

global uniform vec3 ant_pos;
uniform float fade_in0 = 0.0;
uniform float fade_in1 = 0.1;
uniform float fade_out0 = 26.0;
uniform float fade_out1 = 30.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);
varying float hv;
varying vec4 tint;
varying float seed_v;
varying float fade_s;   // how much of the distance fade is left for this blade: whole blades drop out instead of shrinking
varying float style;   // 0 green meadow or forest, 1 dry savanna grass, 2 dark swamp grass
varying vec2 gxz;      // where the blade stands, for the regional colour

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	gxz = o.xz;
	float d = length(o - INV_VIEW_MATRIX[3].xyz);
	float s = smoothstep(fade_in0, fade_in1, d) * (1.0 - smoothstep(fade_out0, fade_out1, d));
	hv = UV.y;
	tint = COLOR;
	style = floor(COLOR.a);
	float seed = fract(COLOR.a);
	seed_v = seed;
	fade_s = s;
	if (s <= 0.0) {
		VERTEX *= 0.0;   // fully faded: collapse it so it costs nothing
	}
	// A gust rolls across the hills as a slow wave, and each blade sways on its own beat.
	float gust = sin(dot(o.xz, wind_dir) * 0.07 - TIME * 0.8) * 0.5 + 0.5;
	float sway = (0.1 + 0.4 * gust) * sin(TIME * 1.5 + o.x * 0.8 + o.z * 0.6 + seed * 6.2832);
	VERTEX.x += sway * hv * hv * 0.6;
	// You push the blades aside as you walk through them.
	vec2 away = o.xz - ant_pos.xz;
	float len = length(away);
	float touch = (1.0 - smoothstep(0.4, 1.8, len)) * (1.0 - smoothstep(1.2, 3.5, ant_pos.y - o.y));
	if (len > 0.01) {
		vec3 push = inverse(mat3(MODEL_MATRIX)) * vec3(away.x / len, 0.0, away.y / len);
		VERTEX += push * touch * hv * hv * 0.4;
	}
}

void fragment() {
	if (seed_v >= fade_s) {
		discard;   // this blade has dropped out of the distance fade, at full size, so nothing visibly grows
	}
	// Edge smoothing (MSAA) can sample just outside a thin blade, where the height up the blade runs a little below 0 or above 1.
	// A negative number raised to a power is not a number at all (NaN), which shows as a black dot with a glowing halo.
	float h = clamp(hv, 0.0, 1.0);
	vec3 root_c = vec3(0.10, 0.23, 0.04);      // the root is the ground's own colour (terrain_look.gd), so there is no seam
	vec3 tip_c = vec3(0.40, 0.58, 0.13);
	if (style > 1.5) {
		root_c = vec3(0.04, 0.13, 0.04);      // swamp: dark and damp
		tip_c = vec3(0.24, 0.40, 0.11);
	} else if (style > 0.5) {
		root_c = vec3(0.26, 0.19, 0.08);      // savanna: dark root, rich gold, pale straw at the tip
		tip_c = vec3(0.86, 0.72, 0.36);
	}
	vec3 col = mix(root_c, tip_c, pow(max(h, 0.0001), 0.8)) * tint.rgb;
	col = rt_ground(col, gxz);                                     // the regional colour, as on the ground below
	col *= mix(0.72, 1.0, h);                                      // a little darker at the root: blades shade each other
	col *= 0.9 + 0.2 * (1.0 - abs(UV.x - 0.5) * 1.2);              // slightly darker along the blade's edges
	ALBEDO = col;
	ROUGHNESS = 0.6;
	SPECULAR = 0.25;
	BACKLIGHT = col * 0.4;                                         // sunlight glows through thin blades
	vec3 up_v = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, up_v, 0.7) + vec3(0.0, 0.0001, 0.0));                    // partly lit like the ground below (so the field does not flicker) but keeping each blade's own facing, so blades differ in brightness
}
"""

func setup(main: Main) -> void:
	m = main
	root = Node3D.new()
	root.name = "HillGrass"
	m.add_child(root)
	blade_mesh = make_blade()
	var shader := Shader.new()
	shader.code = SHADER
	for t in 2:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		if t == 0:
			mat.set_shader_parameter("fade_in0", -1.0)
			mat.set_shader_parameter("fade_in1", 0.0)
			mat.set_shader_parameter("fade_out0", NEAR_R - 9.0)
			mat.set_shader_parameter("fade_out1", NEAR_R + 1.0)
		else:
			mat.set_shader_parameter("fade_in0", FAR_FROM)
			mat.set_shader_parameter("fade_in1", FAR_FROM + 8.0)
			mat.set_shader_parameter("fade_out0", FAR_R - 10.0)
			mat.set_shader_parameter("fade_out1", FAR_R)
		mats.append(mat)

# One blade, height 1, in three rows that narrow to a point and curve forward. UV.y is the height up the blade.
func make_blade() -> ArrayMesh:
	var w := 0.05
	var ys := [0.0, 0.4, 0.75]
	var ws := [1.0, 0.8, 0.45]
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	for r in 3:
		var y: float = ys[r]
		var z := 0.35 * y * y
		verts.append(Vector3(-w * ws[r], y, z))
		verts.append(Vector3(w * ws[r], y, z))
		uvs.append(Vector2(0.0, y))
		uvs.append(Vector2(1.0, y))
		norms.append(Vector3(-0.5, 0.3, 0.8).normalized())
		norms.append(Vector3(0.5, 0.3, 0.8).normalized())
	verts.append(Vector3(0.0, 1.0, 0.35))
	uvs.append(Vector2(0.5, 1.0))
	norms.append(Vector3(0.0, 0.3, 1.0).normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4, 4, 5, 6])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func update(delta: float) -> void:
	if m == null or not is_instance_valid(m.ant):
		return
	scan_timer -= delta
	var p := m.ant.global_position
	var ct := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if ct != last_tile or scan_timer <= 0.0:
		last_tile = ct
		scan_timer = 1.0
		rescan(p)
	var start := Time.get_ticks_usec()
	var built := 0
	while not wanted.is_empty() and built < 3:
		var key: Vector3i = wanted.pop_front()
		if tiles.has(key):
			continue
		build_tile(key)
		built += 1
		if (Time.get_ticks_usec() - start) > 4000:
			break
	# Tiles over ground that was just dug: one per frame, so digging never stalls.
	if not dirty.is_empty() and built < 2:
		var dkey: Vector3i = dirty.keys()[0]
		dirty.erase(dkey)
		if tiles.has(dkey):
			build_tile(dkey)

# Called whenever ground is dug or filled (Streaming.mark_edited): the tiles over those chunks are rebuilt, so blades no longer
# stand over a hole, or under soil that was piled on top of them.
func invalidate(chunks: Array) -> void:
	for c in chunks:
		var c3: Vector3i = c
		var x0 := c3.x * Chunk.SIZE
		var z0 := c3.z * Chunk.SIZE
		for tx in range(floori(float(x0) / TILE), floori(float(x0 + Chunk.SIZE - 1) / TILE) + 1):
			for tz in range(floori(float(z0) / TILE), floori(float(z0 + Chunk.SIZE - 1) / TILE) + 1):
				for tier in 2:
					var key := Vector3i(tx, tz, tier)
					if tiles.has(key):
						dirty[key] = true

# Called when ground cover is burnt or cleared in a circle (ground_cover.gd): the tiles there are rebuilt.
func invalidate_area(center: Vector3, radius: float) -> void:
	for tx in range(floori((center.x - radius) / TILE), floori((center.x + radius) / TILE) + 1):
		for tz in range(floori((center.z - radius) / TILE), floori((center.z + radius) / TILE) + 1):
			for tier in 2:
				var key := Vector3i(tx, tz, tier)
				if tiles.has(key):
					dirty[key] = true

# Works out which tiles should exist around the ant, frees the ones that do not, and queues the new ones nearest first.
func rescan(p: Vector3) -> void:
	var want := {}
	var order: Array = []
	var span := int(ceil((FAR_R + AHEAD) / TILE)) + 1
	var cx := floori(p.x / TILE)
	var cz := floori(p.z / TILE)
	for tx in range(cx - span, cx + span + 1):
		for tz in range(cz - span, cz + span + 1):
			var centre := Vector2((float(tx) + 0.5) * TILE, (float(tz) + 0.5) * TILE)
			var d := centre.distance_to(Vector2(p.x, p.z))
			if d <= NEAR_R + AHEAD:
				want[Vector3i(tx, tz, 0)] = d
			if d >= FAR_FROM - TILE and d <= FAR_R + AHEAD:
				want[Vector3i(tx, tz, 1)] = d
	for key in tiles.keys():
		if not want.has(key):
			if is_instance_valid(tiles[key]):
				(tiles[key] as MultiMeshInstance3D).queue_free()
			tiles.erase(key)
	for key in want:
		if not tiles.has(key):
			order.append([want[key], key])
	order.sort_custom(func(a, b): return a[0] < b[0])
	wanted.clear()
	for e in order:
		wanted.append(e[1])

func build_tile(key: Vector3i) -> void:
	var tier := key.z
	var ox := float(key.x) * TILE
	var oz := float(key.y) * TILE
	var step := TILE / float(GRID - 1)
	var wl_tint := Woodlands.ground_tint_at(ox + TILE * 0.5, oz + TILE * 0.5)   # this woodland's grass colour
	# Ground height and "is this meadow?" on a small grid, shared by every blade of the tile.
	var hs := PackedFloat32Array()
	var ok := PackedByteArray()     # 0 = no grass here, otherwise 1 + code (0 meadow, 1 dry, 2 swamp, 3 forest)
	var dn := PackedFloat32Array()  # how thick the grass is here: bare patches are thin, glades are thick
	hs.resize(GRID * GRID)
	ok.resize(GRID * GRID)
	dn.resize(GRID * GRID)
	var any := false
	var noise: FastNoiseLite = m.content.grass_density_noise
	if noise == null:
		noise = FastNoiseLite.new()
		noise.seed = 555
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.07
		m.content.grass_density_noise = noise
	for gx in GRID:
		for gz in GRID:
			var x := ox + float(gx) * step
			var z := oz + float(gz) * step
			var gi := gx * GRID + gz
			hs[gi] = m.terrain.ground_height(x, z)
			var kind := m.terrain.surface_kind(x, z)
			if (kind != Blocks.GRASS and kind != Blocks.MEADOW and kind != Blocks.DRY_GRASS) or not m.content.inland(x, z):
				continue
			if m.content.near_obstacle(x, z, 0.8):
				continue
			var d := noise.get_noise_2d(x, z)
			var glade := m.terrain.glade_at(x, z)
			if glade > 0.0:
				d = lerpf(d, 0.55, glade)
			if kind == Blocks.MEADOW:
				d = 0.5   # the hills are an even carpet
			var code := 0   # 0 meadow, 1 dry savanna, 2 swamp, 3 forest or other green grass
			if kind == Blocks.DRY_GRASS:
				code = 1
			elif kind == Blocks.GRASS:
				code = 2 if m.terrain.biome_at(x, z) == Main.SWAMP else 3
			ok[gi] = 1 + code
			dn[gi] = smoothstep(-0.5, 0.35, d)
			any = true
	# Over ground that has been dug or filled, work out which spots (every half unit) still have grass-covered ground at the
	# surface: solid just under the old surface, and open air just above it.
	var edited: bool = m.stream.edited_cols.has(Vector2i(floori(ox / float(Chunk.SIZE)), floori(oz / float(Chunk.SIZE))))
	var solid := PackedByteArray()
	if edited:
		solid.resize(17 * 17)
		for ci in 17:
			for cj in 17:
				var sx := float(ci) * 0.5
				var sz := float(cj) * 0.5
				var gfx := sx / step
				var gfz := sz / step
				var gi0 := mini(int(gfx), GRID - 2)
				var gj0 := mini(int(gfz), GRID - 2)
				var gtx := gfx - float(gi0)
				var gtz := gfz - float(gj0)
				var gh := lerpf(lerpf(hs[gi0 * GRID + gj0], hs[(gi0 + 1) * GRID + gj0], gtx), lerpf(hs[gi0 * GRID + gj0 + 1], hs[(gi0 + 1) * GRID + gj0 + 1], gtx), gtz)
				var under := m.world.sample_density(Vector3(ox + sx, gh - 0.5, oz + sz)) > 0.0
				var above := m.world.sample_density(Vector3(ox + sx, gh + 0.7, oz + sz)) <= 0.0
				solid[ci * 17 + cj] = 1 if (under and above) else 0
	var cleared := false   # whether any of this tile's ground was burnt or cleared
	for cx in range(floori(ox), floori(ox + TILE)):
		for cz in range(floori(oz), floori(oz + TILE)):
			if m.cover.cells.has(Vector2i(cx, cz)):
				cleared = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var density := NEAR_DENSITY if tier == 0 else FAR_DENSITY
	var n := int(TILE * TILE * density)
	var buf := PackedFloat32Array()
	buf.resize(n * 16)
	var k := 0
	var width_scale := 1.0 if tier == 0 else 2.3
	for i in n:
		var lx := rng.randf() * TILE
		var lz := rng.randf() * TILE
		var gx := mini(int(lx / step + 0.5), GRID - 1)
		var gz := mini(int(lz / step + 0.5), GRID - 1)
		var gi := gx * GRID + gz
		if ok[gi] == 0:
			continue
		if rng.randf() > dn[gi]:
			continue   # thinner grass here
		var code := int(ok[gi]) - 1
		var style := 0 if code == 0 or code == 3 else code   # the shader knows 0 green, 1 dry, 2 swamp
		# Height by bilinear blend of the four surrounding grid heights.
		var fx := lx / step
		var fz := lz / step
		var i0 := mini(int(fx), GRID - 2)
		var j0 := mini(int(fz), GRID - 2)
		var tx := fx - float(i0)
		var tz := fz - float(j0)
		var h00 := hs[i0 * GRID + j0]
		var h10 := hs[(i0 + 1) * GRID + j0]
		var h01 := hs[i0 * GRID + j0 + 1]
		var h11 := hs[(i0 + 1) * GRID + j0 + 1]
		var y := lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz) - 0.18   # sunk a little: the drawn ground is not exactly the calculated one
		var x := ox + lx
		var z := oz + lz
		# Clumps: neighbouring blades share a height and colour, so the field is not uniform.
		var cell := Vector2(floorf(x / 1.4), floorf(z / 1.4))
		var cl := fposmod(sin(cell.x * 12.9898 + cell.y * 78.233) * 43758.5453, 1.0)
		var height := rng.randf_range(0.42, 0.7) * (0.8 + 0.5 * cl)
		if code == 1:
			height *= 1.9   # tall savanna grass
		elif code == 3:
			height *= 1.3   # forest grass is a little longer than the short hill turf
		var yaw := rng.randf() * TAU + cl * 3.0
		var tilt := rng.randf_range(-0.12, 0.12)
		var basis := Basis.from_euler(Vector3(tilt, yaw, rng.randf_range(-0.12, 0.12))) * Basis.from_scale(Vector3(width_scale, height, height))
		var o := k * 16
		buf[o] = basis.x.x
		buf[o + 1] = basis.y.x
		buf[o + 2] = basis.z.x
		buf[o + 3] = x
		buf[o + 4] = basis.x.y
		buf[o + 5] = basis.y.y
		buf[o + 6] = basis.z.y
		buf[o + 7] = y
		buf[o + 8] = basis.x.z
		buf[o + 9] = basis.y.z
		buf[o + 10] = basis.z.z
		buf[o + 11] = z
		var br := 0.86 + 0.28 * cl + rng.randf_range(-0.05, 0.05)
		# Whole clumps share a lush or sun-dried tone (cl is the clump hash), so colour changes in patches, not blade by blade.
		var dryc := smoothstep(0.55, 1.0, cl)
		buf[o + 12] = br * (1.0 + 0.2 * dryc) * wl_tint.r   # wl_tint: this woodland's grass colour (woodlands.gd)
		buf[o + 13] = br * rng.randf_range(0.97, 1.04) * (1.0 - 0.04 * dryc) * wl_tint.g
		buf[o + 14] = br * 0.95 * (1.0 - 0.4 * dryc) * wl_tint.b
		buf[o + 15] = float(style) + rng.randf() * 0.99
		if edited and solid[mini(int(lx * 2.0 + 0.5), 16) * 17 + mini(int(lz * 2.0 + 0.5), 16)] == 0:
			continue   # no grass over a hole (or under soil piled on top). Skipped after all the random numbers are drawn, so the other blades stay put.
		if cleared and m.cover.is_cleared(x, z):
			continue   # burnt or pulled up (ground_cover.gd)
		k += 1
	var old_inst = tiles.get(key)
	if old_inst != null and is_instance_valid(old_inst):
		(old_inst as MultiMeshInstance3D).queue_free()
	if k == 0:
		tiles[key] = null
		return
	buf.resize(k * 16)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = blade_mesh
	mm.instance_count = k
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mats[tier]
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(ox, hs[0] - 20.0, oz) , Vector3(TILE, 60.0, TILE))
	root.add_child(mmi)
	tiles[key] = mmi
