class_name HillGrass
extends RefCounted

# All the grass in the game: real blades, built in tiles that follow the ant. Forest, plains hills, swamp and
# savanna all use it, each with its own colours and height. This follows what the
# well known grass renderers do (the Ghost of Tsushima talk, the Godot grass series on hexaquo.at, GodotGrass):
#   - tufts are real geometry, with curved blades that taper to a point, dark at the root and bright at the tip,
#     so the field has depth, self-shadowing and light moving through it, instead of looking like a flat carpet;
#   - a thick near ring of six-blade tufts, a simpler far ring, and past that the ground shader paints the
#     same colours (terrain_look.gd, meadow turf), so nothing pops or shows a bare edge;
#   - each ring fades whole tufts with distance, never with hard cut-offs;
#   - the blade's normal is pulled toward "up", so the field is lit like the ground under it and does not flicker;
#   - the blades stand still (there is no wind in the grass), and lean away from you as you walk through them.
#
# Tiles are built from the grid of ground heights worked out once per tile, so a tile costs about 50 noise lookups
# plus filling a buffer, and at most two are built per frame.

var m: Main

const TILE := 8.0
const NEAR_R := 18.0        # tiles whose centre is closer than this get the thick ring
const FAR_R := 44.0         # and tiles out to here get the sparse ring
const NEAR_DENSITY := 13.0  # six-blade tufts per square unit
const FAR_DENSITY := 2.0    # four-blade tufts in the sparse, wider far ring
const AHEAD := 2.0          # tiles are built this far beyond the visible edge, so they already exist when the fade-in reaches them
const FAR_FROM := 10.0      # the sparse ring starts here, overlapping the thick one while it fades
const GRID := 5             # ground heights per tile side: every 2 units

var tiles := {}             # Vector3i(tile x, tile z, tier) -> MultiMeshInstance3D
var wanted: Array = []      # keys still to build, nearest first
var root: Node3D
var tuft_meshes: Array[ArrayMesh] = []
var mats: Array = []
var last_tile := Vector2i(1 << 20, 1 << 20)
var scan_timer := 0.0
var dirty := {}             # tiles whose ground was dug or filled, to be rebuilt: Vector3i -> true
# Near tufts cast shadows (the Grass shadows setting, settings.gd). Far tufts never do: their shadows are too small to
# see and would cost the most.
var near_shadows := true
# How thick the grass is, times NEAR_DENSITY and FAR_DENSITY (the Grass density setting, settings.gd): 0 is no grass at
# all, 1 the usual, 2 twice as thick. Changing it rebuilds the tiles around you over a second or two, the old blades
# staying until their tile's new ones are ready.
var density_k := 1.0
var restyle_t := -1.0         # counts down to rebuilding every tile after the density changed (waits while a slider moves)
const RESTYLE_WAIT := 0.35
const BUDGET_USEC := 2500     # building tiles stops for the frame once it has taken this long

func shadow_mode(tier: int) -> GeometryInstance3D.ShadowCastingSetting:
	if tier == 0 and near_shadows:
		return GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_density(k: float) -> void:
	k = clampf(k, 0.0, 2.0)
	if is_equal_approx(k, density_k):
		return
	density_k = k
	restyle_t = RESTYLE_WAIT

func set_shadows(on: bool) -> void:
	near_shadows = on
	for key: Vector3i in tiles:
		var mmi: MultiMeshInstance3D = tiles[key]
		if is_instance_valid(mmi):
			mmi.cast_shadow = shadow_mode(key.z)

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://visuals/region_tint.gdshaderinc"

global uniform vec3 ant_pos;
global uniform vec3 ant_fwd;
const float BODY_BACK = 0.6;    // how far your body reaches behind and ahead of your middle
const float BODY_FRONT = 0.7;
const float PRESS_NEAR = 0.3;   // tufts rooted this close to your body are pressed well over...
const float PRESS_FAR = 0.9;    // ...easing back up by this far out
const float PRESS_ANGLE = 1.05; // how far over (radians) a fully pressed tuft leans
uniform float fade_in0 = 0.0;
uniform float fade_in1 = 0.1;
uniform float fade_out0 = 26.0;
uniform float fade_out1 = 30.0;
varying vec3 blade_color;
varying float style;   // 0 meadow, 1 dry grass, 2 swamp, 3 forest

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	// Distance from the player's camera, not the camera of this pass: in the shadow pass that is the sun, so every
	// blade would count as far away and collapse before it could cast a shadow.
	float d = length(o - MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float s = smoothstep(fade_in0, fade_in1, d) * (1.0 - smoothstep(fade_out0, fade_out1, d));
	float hv = UV.y;
	style = floor(COLOR.a);
	float seed = fract(COLOR.a);
	float blade_tone = UV2.x;
	if (style > 2.5) {
		// Break up the repeated six-blade silhouette without moving the roots.
		float curl = fract(seed * 7.31 + blade_tone * 1.73);
		VERTEX.xz *= 0.82 + hv * (0.05 + 0.58 * curl);
		VERTEX.y *= 1.14 - 0.33 * curl * hv;
	}
	// Every vertex in a tuft shares its seed and origin. Collapse faded
	// triangles before rasterization so opaque blades can use early depth tests.
	if (seed >= s) {
		VERTEX = vec3(0.0);
	}
	// A low breeze moves the tips in waves. Tufts rooted under or
	// right beside your body are pressed over at the root, out from under you, so no blade pokes through you.
	// Neither happens when you are well above them (up a tree) or below them (in a tunnel).
	float level = (1.0 - smoothstep(1.2, 3.5, ant_pos.y - o.y)) * (1.0 - smoothstep(0.8, 2.0, o.y - ant_pos.y));
	vec2 fwd = length(ant_fwd.xz) > 0.01 ? normalize(ant_fwd.xz) : vec2(0.0, -1.0);
	vec2 rel = o.xz - ant_pos.xz;
	vec2 off = rel - fwd * clamp(dot(rel, fwd), -BODY_BACK, BODY_FRONT);   // from the nearest point of your body
	float d_body = length(off);
	float press = (1.0 - smoothstep(PRESS_NEAR, PRESS_FAR, d_body)) * level;
	if (d < 24.0 && hv > 0.0) {
		float breeze = sin(dot(o.xz, vec2(0.78, 0.34)) - TIME * 1.72);
		float bend = (0.042 * breeze + 0.015 * sin(TIME * 3.1 + seed * 6.28)) * hv * hv;
		// Tufts are rotated independently. Transform a common wind direction
		// back into their local space so whole patches move together.
		vec2 wind = vec2(dot(MODEL_MATRIX[0].xz,vec2(0.91,0.41)),dot(MODEL_MATRIX[2].xz,vec2(0.91,0.41)));
		VERTEX.xz += wind * bend * (1.0 - press) * (1.0 - smoothstep(12.0,24.0,d));
	}
	vec2 away = o.xz - ant_pos.xz;
	float len = length(away);
	float touch = (1.0 - smoothstep(0.4, 1.8, len)) * level * (1.0 - press);
	if (press > 0.0 || touch > 0.0) {
		mat3 M = mat3(MODEL_MATRIX);
		vec3 w = M * VERTEX;   // this point of the tuft, from its root, in world space
		if (press > 0.0) {
			vec2 out_dir = d_body > 0.01 ? off / d_body : vec2(-fwd.y, fwd.x) * (seed > 0.5 ? 1.0 : -1.0);
			vec3 axis = normalize(cross(vec3(0.0, 1.0, 0.0), vec3(out_dir.x, 0.0, out_dir.y)));
			float ang = press * (PRESS_ANGLE + 0.2 * hv);
			w = w * cos(ang) + cross(axis, w) * sin(ang) + axis * dot(axis, w) * (1.0 - cos(ang));
		}
		if (len > 0.01) {
			w += vec3(away.x / len, 0.0, away.y / len) * touch * hv * hv * 0.4;
		}
		VERTEX = inverse(M) * w;
	}
	// Interpolate the root, bend and tip colours across each opaque ribbon.
	// Only the fine rib and edge shading need the individual pixel's UV.
	float h = hv;
	vec3 root_c = vec3(0.10, 0.23, 0.04);
	vec3 tip_c = vec3(0.36, 0.55, 0.16);
	if (style > 2.5) {
		float warmth = fract(seed * 5.37 + blade_tone * 1.21);
		root_c = vec3(0.032, 0.091, 0.043);
		tip_c = mix(vec3(0.105, 0.335, 0.103), vec3(0.41, 0.465, 0.098), warmth * warmth);
	} else if (style > 1.5) {
		root_c = vec3(0.04, 0.13, 0.04);      // swamp: dark and damp
		tip_c = vec3(0.24, 0.40, 0.11);
	} else if (style > 0.5) {
		root_c = vec3(0.26, 0.19, 0.08);      // savanna: dark root, rich gold, pale straw at the tip
		tip_c = vec3(0.86, 0.72, 0.36);
	}
	vec3 col = mix(root_c, tip_c, h * (1.3 - 0.3 * h)) * COLOR.rgb;
	col *= 0.96 + 0.12 * blade_tone;
	blade_color = rt_ground(col, o.xz) * mix(0.72, 1.0, h);
}

void fragment() {
	vec3 col = blade_color;
	if (style > 2.5) {
		float rib = 1.0 - smoothstep(0.01, 0.105, abs(UV.x - 0.5));
		col *= 0.81 + 0.26 * UV.x + 0.22 * rib;
		col *= mix(vec3(0.86,0.99,0.89), vec3(1.14,1.04,0.83), smoothstep(0.26,1.0,UV.y));
	}
	col *= 0.9 + 0.2 * (1.0 - abs(UV.x - 0.5) * 1.2);              // slightly darker along the blade's edges
	ALBEDO = col;
	ROUGHNESS = 0.6;
	SPECULAR = 0.25;
	BACKLIGHT = col * (style < 0.5 || style > 2.5 ? 0.28 : 0.4); // sunlight glows through thin blades
	vec3 up_v = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, up_v, 0.7) + vec3(0.0, 0.0001, 0.0));                    // partly lit like the ground below (so the field does not flicker) but keeping each blade's own facing, so blades differ in brightness
}
"""

func setup(main: Main) -> void:
	m = main
	root = Node3D.new()
	root.name = "HillGrass"
	m.add_child(root)
	tuft_meshes = [make_tuft(true), make_tuft(false)]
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

# A near fan has two bent ribbons and four smaller blades to fill the gaps
# between roots. Far fans keep only silhouettes. All faces are opaque.
func make_tuft(nearby: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uvs2 := PackedVector2Array()
	var norms := PackedVector3Array()
	var indices := PackedInt32Array()
	var heights := [1.15, 1.03, 0.88, 0.74, 0.92, 0.80] if nearby else [1.13, 0.96, 0.83, 1.04]
	for blade in heights.size():
		var curved := nearby and blade < 2
		var rotation := Basis(Vector3.UP, blade * 2.40)
		var height: float = heights[blade]
		var phase := float(blade) / heights.size()
		var radius := 0.055 if curved else 0.14
		var reach := 0.28 + 0.19 * phase
		var width := 0.074 if curved else (0.112 if nearby else 0.13)
		var base := verts.size()
		for row in (2 if curved else 1):
			var y := 0.54 * row
			var z := radius + reach * y * y
			var half_width := width * (1.0 - 0.55 * y)
			for side in [-1.0, 1.0]:
				verts.append(rotation * Vector3(side * half_width, y * height, z))
				uvs.append(Vector2(0.5 + side * 0.5, y))
				uvs2.append(Vector2(phase, 0))
				norms.append(rotation * Vector3(side * 0.5, 0.3, 0.8).normalized())
		verts.append(rotation * Vector3(0.0, height, radius + reach))
		uvs.append(Vector2(0.5, 1.0))
		uvs2.append(Vector2(phase, 0))
		norms.append(rotation * Vector3(0.0, 0.3, 1.0).normalized())
		var faces := [0, 1, 2, 1, 3, 2, 2, 3, 4] if curved else [0, 1, 2]
		for index in faces:
			indices.append(base + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uvs2
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func update(delta: float) -> void:
	if m == null or not is_instance_valid(m.ant):
		return
	scan_timer -= delta
	if restyle_t > 0.0:
		restyle_t -= delta
		if restyle_t <= 0.0:
			for key in tiles:
				dirty[key] = true   # every tile again, at the new density
	var p := m.ant.global_position
	var ct := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if ct != last_tile or scan_timer <= 0.0:
		last_tile = ct
		scan_timer = 1.0
		rescan(p)
	var start := Time.get_ticks_usec()
	var built := 0
	# Behind a loading screen (main.gd settle_world) there is nothing to keep smooth: build much more each frame.
	var loading: bool = bool(m.get("loading"))
	var budget := BUDGET_USEC * (8 if loading else 1)
	var most := 24 if loading else 3
	while not wanted.is_empty() and built < most:
		var key: Vector3i = wanted.pop_front()
		if tiles.has(key):
			continue
		build_tile(key)
		built += 1
		if (Time.get_ticks_usec() - start) > budget:
			break
	# Tiles over ground that was just dug: one per frame, so digging never stalls.
	# (After a density change every tile is dirty: then a few go each frame, nearest first.)
	var redo := 1 if dirty.size() < 8 else 4
	while not dirty.is_empty() and built < 2 and redo > 0 and (Time.get_ticks_usec() - start) < BUDGET_USEC:
		redo -= 1
		var dkey: Vector3i = nearest_dirty(p)
		dirty.erase(dkey)
		if tiles.has(dkey):
			build_tile(dkey)

func nearest_dirty(p: Vector3) -> Vector3i:
	var best: Vector3i = dirty.keys()[0]
	if dirty.size() > 200:
		return best
	var best_d := INF
	for key: Vector3i in dirty:
		var d := Vector2((float(key.x) + 0.5) * TILE - p.x, (float(key.y) + 0.5) * TILE - p.z).length_squared() + float(key.z) * 400.0
		if d < best_d:
			best_d = d
			best = key
	return best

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
	var low := INF
	var high := -INF
	var ok := PackedByteArray()     # 0 = no grass, otherwise 1 + code (0 meadow, 1 dry, 2 swamp, 3 other, 4 forest)
	var dn := PackedFloat32Array()  # how thick the grass is here: bare patches are thin, glades are thick
	var tones := PackedFloat32Array()
	hs.resize(GRID * GRID)
	ok.resize(GRID * GRID)
	dn.resize(GRID * GRID)
	tones.resize(GRID * GRID)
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
			low = minf(low, hs[gi])
			high = maxf(high, hs[gi])
			var d := noise.get_noise_2d(x, z)
			tones[gi] = clampf(0.5 + d * 1.2, 0.0, 1.0)
			var kind := m.terrain.surface_kind(x, z)
			if (kind != Blocks.GRASS and kind != Blocks.MEADOW and kind != Blocks.DRY_GRASS) or not m.content.inland(x, z):
				continue
			if m.content.near_obstacle(x, z, 0.8):
				continue
			var glade := m.terrain.glade_at(x, z)
			if glade > 0.0:
				d = lerpf(d, 0.55, glade)
			if kind == Blocks.MEADOW:
				d = 0.5   # the hills are an even carpet
			var code := 0
			if kind == Blocks.DRY_GRASS:
				code = 1
			elif kind == Blocks.GRASS:
				var biome := m.terrain.biome_at(x, z)
				code = 2 if biome == Main.SWAMP else (4 if biome == Main.FOREST else 3)
			ok[gi] = 1 + code
			dn[gi] = smoothstep(-0.5, 0.35, d)
			any = true
	if not any:
		var old_inst = tiles.get(key)
		if old_inst != null and is_instance_valid(old_inst):
			(old_inst as MultiMeshInstance3D).queue_free()
		tiles[key] = null
		return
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
	var density := (NEAR_DENSITY if tier == 0 else FAR_DENSITY) * density_k
	var n := int(TILE * TILE * density)
	var buf := PackedFloat32Array()
	buf.resize(n * 16)
	var k := 0
	var width_scale := 1.0 if tier == 0 else 1.8
	# A shifted R2 sequence covers each tile evenly at any slider value.
	# Small jitter breaks the lattice. The sequence is independent of n,
	# so raising density adds tufts without moving the existing ones.
	var shift_x := rng.randf()
	var shift_z := rng.randf()
	for i in n:
		var lx := fposmod(shift_x + i * 0.754877666 + rng.randf() * 0.026, 1.0) * TILE
		var lz := fposmod(shift_z + i * 0.569840291 + rng.randf() * 0.026, 1.0) * TILE
		var gx := mini(int(lx / step + 0.5), GRID - 1)
		var gz := mini(int(lz / step + 0.5), GRID - 1)
		var gi := gx * GRID + gz
		if ok[gi] == 0:
			continue
		if rng.randf() > dn[gi]:
			continue   # thinner grass here
		var code := int(ok[gi]) - 1
		var style := 3 if code == 4 else (0 if code == 3 else code)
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
		elif code == 3 or code == 4:
			height *= 1.3   # forest grass is a little longer than the short hill turf
		var yaw := rng.randf() * TAU + cl * 3.0
		var tilt := rng.randf_range(-0.12, 0.12)
		var basis := Basis.from_euler(Vector3(tilt, yaw, rng.randf_range(-0.12, 0.12))) * Basis.from_scale(Vector3(width_scale * (0.85 + 0.3 * cl), height, height))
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
		var tone := lerpf(lerpf(tones[i0 * GRID + j0], tones[(i0 + 1) * GRID + j0], tx), lerpf(tones[i0 * GRID + j0 + 1], tones[(i0 + 1) * GRID + j0 + 1], tx), tz)
		var green_grass := style == 0 or style == 3
		var shade := lerpf(0.78, 1.06, tone) if green_grass else 1.0
		buf[o + 12] = br * (1.0 + (0.12 if green_grass else 0.2) * dryc) * wl_tint.r * shade
		buf[o + 13] = br * rng.randf_range(0.97, 1.04) * (1.0 - 0.04 * dryc) * wl_tint.g * shade
		buf[o + 14] = br * 0.95 * (1.0 - (0.25 if green_grass else 0.4) * dryc) * wl_tint.b * shade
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
	mm.mesh = tuft_meshes[tier]
	mm.instance_count = k
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mats[tier]
	mmi.cast_shadow = shadow_mode(tier)
	# Interpolated roots stay inside the grid's height range. Allow for
	# sinking, tall savanna blades and tufts pressed over by the ant.
	mmi.custom_aabb = AABB(Vector3(ox - 2.5, low - 2.0, oz - 2.5), Vector3(TILE + 5.0, high - low + 4.5, TILE + 5.0))
	root.add_child(mmi)
	tiles[key] = mmi
