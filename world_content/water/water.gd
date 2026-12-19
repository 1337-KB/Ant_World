class_name Water
extends Node3D

# Everything about water: the bodies of water, how they are drawn, drinking, and when they
# appear as the world streams. main.gd owns the world; this script asks it for what it needs.

var m: Main
var world: World
var water_mat: ShaderMaterial
var water_timer := 0.0
var water_source := {}          # the pool or pocket you are standing in, if any
var built_water: Array = []     # water bodies that have been drawn
var unbuilt_water: Array = []   # water bodies waiting for the ground around them to exist
var unbuilt_rivers: Array = []

func setup(main: Main) -> void:
	m = main
	world = main.world

const WATER_SHADER = """
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D wave_a : filter_linear_mipmap, repeat_enable;   // big, slow swells
uniform sampler2D wave_b : filter_linear_mipmap, repeat_enable;   // small ripples on top
uniform vec3 shallow_col = vec3(0.22, 0.37, 0.35);   // clear, slightly green
uniform vec3 deep_col = vec3(0.03, 0.08, 0.10);      // dark blue-green
uniform vec3 sky_col = vec3(0.58, 0.64, 0.68);       // soft, muted sky reflection
uniform float murk = 0.35;                           // how fast the water clouds with depth (lake_types.gd)
uniform vec4 wake = vec4(0.0); // origin in world space, age in seconds
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// How much water lies between the surface and whatever is behind it.
	float d = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	v.xyz /= v.w;
	float thick = max(0.0, VERTEX.z - v.z) / max(VIEW.z, 0.15);
	float deep = 1.0 - exp(-thick * murk);

	// Broad swells and smaller cross-ripples fade with distance to keep the surface from sparkling.
	float calm = 1.0 - smoothstep(18.0, 100.0, length(VERTEX));
	vec2 p = wpos.xz;
	vec2 na = texture(wave_a, p * 0.038 + vec2(TIME * 0.008, TIME * 0.005)).rg * 2.0 - 1.0;
	vec2 q = vec2(p.x * 0.085 + p.y * 0.018, p.y * 0.085 - p.x * 0.018);
	vec2 nb = texture(wave_b, q + vec2(-TIME * 0.012, TIME * 0.009)).rg * 2.0 - 1.0;
	nb = vec2(nb.x * 0.978 - nb.y * 0.207, nb.x * 0.207 + nb.y * 0.978);
	vec2 slope = (na * 0.65 + nb * 0.35) * (0.32 * calm + 0.025);
	// Expanding rings stay where the swimmer disturbed the surface.
	if (wake.w > 0.0 && abs(wpos.y - wake.y) < 0.4) {
		vec2 offset = p - wake.xz;
		float r = length(offset);
		float front = r - wake.w * 3.4;
		float envelope = (1.0 - smoothstep(0.0, 1.15, abs(front))) * (1.0 - smoothstep(0.25, 1.25, wake.w));
		slope += offset / max(r, 0.1) * sin(front * 14.0) * envelope * 0.19;
	}
	vec3 n_world = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;   // seen from underneath
	}
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);

	// Use the existing wave samples to break up the shallows and the
	// narrow band of froth where wavelets meet the bank or a rock.
	float crest = dot(na, vec2(0.65, 0.35)) + nb.y * 0.38;
	float froth = (1.0 - smoothstep(0.06, 0.48, thick)) * smoothstep(-0.08, 0.32, crest) * calm;
	vec3 lagoon = mix(shallow_col * (1.08 + 0.16 * crest), deep_col, deep);
	vec3 reflection = mix(sky_col * vec3(0.55, 0.72, 0.85), sky_col, fres);
	vec3 water = mix(lagoon, reflection, fres * 0.68);
	ALBEDO = mix(water, vec3(0.72, 0.85, 0.81), froth * 0.65);
	float shore = smoothstep(0.0, 0.095, thick);
	ALPHA = min(0.96, mix(0.14, 0.92, deep) + fres * 0.32 + froth * 0.42) * shore;
	ROUGHNESS = mix(0.14 + 0.07 * calm, 0.52, froth);
	SPECULAR = 0.5;
}
"""

# Seamless noise textures for the ripples, made once.
func make_wave_tex(noise_seed: int, freq: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = 4.0
	t.noise = n
	return t

# ---------- Water surfaces ----------
# Water is not a solid shape. Each body follows its water line (locally sloping near swamp outlets), drawn only
# over ground that is actually open air with ground underneath. So it follows the real
# shape of the pool or cavity, and if you dig out the floor, the water drains away there.

var lake_mats := {}   # lake kind -> its water (lake_types.gd): the same ripples, its own colour and murk

func add_water_body(p: Dictionary) -> void:
	if water_mat == null:
		var shader := Shader.new()
		shader.code = WATER_SHADER
		water_mat = ShaderMaterial.new()
		water_mat.shader = shader
		water_mat.set_shader_parameter("wave_a", make_wave_tex(611, 0.02))
		water_mat.set_shader_parameter("wave_b", make_wave_tex(612, 0.035))
	var body := MeshInstance3D.new()
	body.material_override = water_mat
	if p.has("type"):   # lakes, and the swamp's standing water (bog)
		var kind := str(p["type"])
		if not lake_mats.has(kind):
			var lt := LakeTypes.of(p)
			var lm := water_mat.duplicate() as ShaderMaterial
			var sc: Color = lt["shallow"]
			var dc: Color = lt["deep"]
			lm.set_shader_parameter("shallow_col", Vector3(sc.r, sc.g, sc.b))
			lm.set_shader_parameter("deep_col", Vector3(dc.r, dc.g, dc.b))
			lm.set_shader_parameter("murk", float(lt["murk"]))
			lake_mats[kind] = lm
		body.material_override = lake_mats[kind]
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	p["mesh"] = body
	p["dirty"] = false
	p["built"] = true
	unbuilt_water.erase(p)
	unbuilt_rivers.erase(p)
	built_water.append(p)
	# A flood fill can span many frames. Give the lake a surface before
	# waiting for the shared budget, even if only part of its bed is loaded.
	if p.get("lake", false):
		var fill := float(p["stock"]) / float(p["stock_max"])
		var level := lerpf(float(p["floor"]), float(p["level0"]), fill)
		p["level_now"] = level
		if fill >= 0.03 and level - float(p["floor"]) >= 0.5:
			body.mesh = quick_lake_mesh(p, level)
	rebuild_water(p)

# Whether a cell is inside a swamp water body's own square (terrain.gd gen_marsh): each square draws only its own cells.
func marsh_owns(p: Dictionary, c: Vector2i) -> bool:
	var half := float(Terrain.MARSH_SQ) * 0.5
	var x0 := roundi(float(p["x"]) - half)
	var z0 := roundi(float(p["z"]) - half)
	return c.x >= x0 and c.x < x0 + Terrain.MARSH_SQ and c.y >= z0 and c.y < z0 + Terrain.MARSH_SQ

func body_level_at(p: Dictionary, x: float, z: float) -> float:
	var level := float(p.get("level_now", p["level0"]))
	if p.get("kind", "") == "marsh":
		return m.terrain.marsh_level_at(x, z) - (float(p["level0"]) - level)
	return level

func marsh_channel(x: float, z: float) -> bool:
	return m.terrain.streams != null and m.terrain.streams.near(x, z, 2.2)

# Open air at the water line, with ground below to hold the water.
func wet_floor(x: int, z: int, level: float, support: int) -> float:
	# Integer x and z leave only the vertical interpolation. Keep the
	# first solid crossing so the flood fill doesn't scan every bed twice.
	var y0 := floori(level)
	var above := world.get_density(x, y0 + 1, z)
	var here := world.get_density(x, y0, z)
	if lerpf(here, above, level - y0) > 0.0:
		return INF
	var floor_at_surface := here > 0.0
	for k in range(1, support + 1):
		var below := world.get_density(x, y0 - k, z)
		if below > 0.0:
			if floor_at_surface:
				return minf(level - 0.2, y0 + here / (here - above))
			return minf(level - 0.2, y0 - k + below / (below - here))
		if not floor_at_surface:
			here = below
	return INF

func add_wet_cell(c: Vector2i, level: float, support: int, queue: Array[Vector2i], floors: Dictionary) -> void:
	var bed := wet_floor(c.x, c.y, level, support)
	if is_finite(bed):
		queue.append(c)
		floors[c] = bed

# How many of the columns under a lake's bound have their ground generated (for drawing a big lake bit by bit).
func lake_loaded_cols(p: Dictionary) -> int:
	var seed_v: Vector2 = p["seed"]
	var bound: Vector2 = p["bound"]
	var lo := m.stream.col_of(Vector3(seed_v.x - bound.x, 0, seed_v.y - bound.y))
	var hi := m.stream.col_of(Vector3(seed_v.x + bound.x, 0, seed_v.y + bound.y))
	var n := 0
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			if m.stream.col_data.has(Vector2i(cx, cz)):
				n += 1
	return n

# True once the ground around one spot (its column and the ones beside it) has been generated.
func water_ready_near(pos: Vector3) -> bool:
	var c := m.stream.col_of(pos)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var cq := c + Vector2i(dx, dz)
			if m.stream.col_in_world(cq) and not m.stream.col_data.has(cq):
				return false
	return true

# True once the ground around a lake's whole bound has been generated.
func water_ground_ready(p: Dictionary) -> bool:
	var seed_v: Vector2 = p["seed"]
	var bound: Vector2 = p["bound"]
	var lo := m.stream.col_of(Vector3(seed_v.x - bound.x - 2.0, 0, seed_v.y - bound.y - 2.0))
	var hi := m.stream.col_of(Vector3(seed_v.x + bound.x + 2.0, 0, seed_v.y + bound.y + 2.0))
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cq := Vector2i(cx, cz)
			if m.stream.col_in_world(cq) and not m.stream.col_data.has(cq):
				return false
	return true

# A flat sheet of water drawn straight from the lake's shape, with no need for any ground data.
# It shows the moment the lake is in range, and is swapped for the exact water once the ground exists.
func quick_lake_mesh(p: Dictionary, level: float) -> ArrayMesh:
	var pts := m.terrain.lake_outline(p)
	var cx := float(p["x"])
	var cz := float(p["z"])
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.append(Vector3(cx, level, cz))
	norms.append(Vector3.UP)
	for q in pts:
		verts.append(Vector3(cx + (q.x - cx) * 0.9, level, cz + (q.y - cz) * 0.9))
		norms.append(Vector3.UP)
	var n := pts.size()
	for i in n:
		idx.append_array([0, 1 + i, 1 + (i + 1) % n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var out_mesh := ArrayMesh.new()
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out_mesh

const BUILD_SLICE_MS := 1.5   # a big lake's water is worked out a slice at a time, this long per frame, so it never hitches

# All water builds share one slice of each frame (BUILD_SLICE_MS). Each call adds the time used since the last
# one; once the frame's slice is spent, the build waits for a frame that still has room. Returns the new start time.
var slice_frame := -1
var slice_spent := 0.0
func _spend(start: int) -> void:
	if Engine.get_process_frames() != slice_frame:
		slice_frame = Engine.get_process_frames()
		slice_spent = 0.0
	slice_spent += (Time.get_ticks_usec() - start) / 1000.0

func slice_left() -> bool:
	return Engine.get_process_frames() != slice_frame or slice_spent < build_budget()

func build_budget() -> float:
	return BUILD_SLICE_MS * 4.0 if m != null and m.loading else BUILD_SLICE_MS

func _yield_if_late(start: int) -> int:
	_spend(start)
	while slice_spent >= build_budget():
		await get_tree().process_frame
		if Engine.get_process_frames() != slice_frame:
			slice_frame = Engine.get_process_frames()
			slice_spent = 0.0
	return Time.get_ticks_usec()

# Rebuilds a body of water from the ground around it. Runs across several frames for big lakes; if it is asked
# for again while already running, it simply runs once more when the current build finishes.
func rebuild_water(p: Dictionary) -> void:
	if p.get("rebuilding", false):
		p["again"] = true
		return
	p["rebuilding"] = true
	await _rebuild_water(p)
	_spend(int(p.get("slice", Time.get_ticks_usec())))   # the last stretch of the build counts against this frame too
	p["rebuilding"] = false
	if p.get("again", false) and p.has("mesh"):
		p["again"] = false
		rebuild_water(p)

func _rebuild_water(p: Dictionary) -> void:
	var slice := Time.get_ticks_usec()
	slice = await _yield_if_late(slice)   # waits here if other builds already used this frame's slice
	p["slice"] = slice
	var body0 = p.get("mesh")
	if body0 == null or not is_instance_valid(body0):
		return
	p["dirty"] = false
	var body: MeshInstance3D = p["mesh"]
	var fill := float(p["stock"]) / float(p["stock_max"])
	p["drawn_fill"] = fill   # what the surface shows, so refilling knows when it has risen enough to redraw
	var floor_y: float = p["floor"]
	var level := floor_y + (float(p["level0"]) - floor_y) * fill
	p["level_now"] = level
	if fill < 0.03 or level - floor_y < 0.5:
		body.mesh = null
		p["cells"] = {}
		return

	# A lake bigger than the ground generated around you (the far shore can be 300 units off) is drawn exactly where
	# its ground exists and as a plain sheet over the rest, and redrawn as more ground arrives. Waiting for the whole
	# lake's ground left you standing at the shore of an empty bed.
	var partial: bool = p.get("lake", false) and not water_ground_ready(p)
	var outline := PackedVector2Array()
	var loaded_columns := {}
	if partial:
		var loaded := lake_loaded_cols(p)
		p["built_cols"] = loaded
		if m.ant != null and water_ready_near(m.ant.global_position):
			p["near_col"] = m.stream.col_of(m.ant.global_position)   # drawn with the ground around you (ant_needs_water)
		p["dirty"] = true   # look again as the rest of the ground arrives (refresh_water)
		if loaded == 0:
			body.mesh = quick_lake_mesh(p, level)
			p["cells"] = {}
			return
		outline = m.terrain.lake_outline(p)

	var bound: Vector2 = p["bound"]
	var seed_v: Vector2 = p["seed"]
	var cx := roundi(seed_v.x)
	var cz := roundi(seed_v.y)
	var bx := ceili(bound.x)
	var bz := ceili(bound.y)
	var support := ceili(level - floor_y + 1.5)

	# Start from the middle and spread outward over every connected wet cell.
	var is_stream: bool = p.get("kind", "") == "stream"
	var queue: Array[Vector2i] = []
	var floors := {}
	var seen := {}
	var is_marsh: bool = p.get("kind", "") == "marsh"
	if is_marsh:
		# Swamp water starts from every low spot in its square (terrain.gd gen_marsh).
		for sv in p["seeds"]:
			var c: Vector2i = sv
			if seen.has(c):
				continue
			seen[c] = true
			if not marsh_channel(c.x, c.y):
				add_wet_cell(c, body_level_at(p, c.x, c.y), support, queue, floors)
	elif partial:
		# The middle may not be generated yet, so every wet cell inside the shore in generated ground starts the fill.
		var lo := m.stream.col_of(Vector3(seed_v.x - bound.x, 0, seed_v.y - bound.y))
		var hi := m.stream.col_of(Vector3(seed_v.x + bound.x, 0, seed_v.y + bound.y))
		var n_try := 0
		for qx in range(lo.x, hi.x + 1):
			for qz in range(lo.y, hi.y + 1):
				if not m.stream.col_data.has(Vector2i(qx, qz)):
					continue
				loaded_columns[Vector2i(qx, qz)] = true
				for ix in Chunk.SIZE:
					for iz in Chunk.SIZE:
						var c := Vector2i(qx * Chunk.SIZE + ix, qz * Chunk.SIZE + iz)
						if absi(c.x - cx) > bx or absi(c.y - cz) > bz:
							continue
						n_try += 1
						if n_try % 64 == 0:
							slice = await _yield_if_late(slice)
							p["slice"] = slice
						if not Geometry2D.is_point_in_polygon(Vector2(c), outline):
							continue
						seen[c] = true
						add_wet_cell(c, level, support, queue, floors)
	else:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var c := Vector2i(cx + dx, cz + dz)
				seen[c] = true
				add_wet_cell(c, level, support, queue, floors)
	var steps: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		if i % 24 == 0:
			slice = await _yield_if_late(slice)
			p["slice"] = slice
		for d in steps:
			var n: Vector2i = c + d
			if seen.has(n):
				continue
			seen[n] = true
			if absi(n.x - cx) > bx or absi(n.y - cz) > bz:
				continue
			if is_stream and not m.terrain.streams.owns(p, n.x, n.y):
				continue   # this water belongs to the next piece of the river
			if is_marsh and (not marsh_owns(p, n) or m.terrain.near_pool(float(n.x), float(n.y), 1.2)):
				continue   # pools and lakes have their own water
			if is_marsh and marsh_channel(n.x, n.y):
				continue   # the flowing river ribbon owns the channel
			add_wet_cell(n, body_level_at(p, n.x, n.y), support, queue, floors)

	if not is_instance_valid(body) or p.get("mesh") != body:
		return   # the water was put away while it was being built
	if queue.is_empty() and partial:
		body.mesh = quick_lake_mesh(p, level)   # nothing wet in the ground generated so far
		p["cells"] = {}
		return
	if queue.is_empty():
		body.mesh = null    # the floor was dug out, or the ground is not loaded yet
		p["cells"] = {}
		p["dirty"] = true   # try again next tick, so the water appears as soon as the ground is ready
		return

	p["cells"] = floors
	p["level_now"] = level

	# The surface covers every wet cell plus one ring of bank cells around them. The bank ring tucks
	# under the ground, so the waterline follows the real shore instead of a staircase of squares,
	# and the shader fades the water out where it meets the ground.
	var surface := {}
	for c in queue:
		surface[c] = true
	# On a gently sloping beach the real waterline lies well past the last whole wet square, so keep
	# spreading over squares where the ground is still just below the water line.
	var front: Array[Vector2i] = queue.duplicate()
	var tick := 0
	for round_i in 6:
		var next: Array[Vector2i] = []
		slice = await _yield_if_late(slice)
		p["slice"] = slice
		for c in front:
			tick += 1
			if tick % 48 == 0:
				slice = await _yield_if_late(slice)
				p["slice"] = slice
			for d in steps:
				var nb2: Vector2i = c + d
				if surface.has(nb2):
					continue
				if is_marsh and (not marsh_owns(p, nb2) or marsh_channel(nb2.x, nb2.y)):
					continue   # swamp water stays in its own square, so neighbours never draw the same spot twice
				var local_level := body_level_at(p, nb2.x, nb2.y)
				if world.sample_density(Vector3(nb2.x, local_level, nb2.y)) <= 0.0 and world.sample_density(Vector3(nb2.x, local_level - 1.5, nb2.y)) > 0.0:
					surface[nb2] = true
					next.append(nb2)
		if next.is_empty():
			break
		front = next
	# Then one more ring that tucks under the ground, so the water edge is the true line where the
	# ground meets the water and never the straight edge of a square.
	var ring := {}
	for c in surface:
		tick += 1
		if tick % 96 == 0:
			slice = await _yield_if_late(slice)
			p["slice"] = slice
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var nb3 := Vector2i(c.x + dx, c.y + dz)
				if is_marsh and (not marsh_owns(p, nb3) or marsh_channel(nb3.x, nb3.y)):
					continue
				if not surface.has(nb3):
					ring[nb3] = true
	for c in ring:
		surface[c] = true

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	if partial:
		# Over the ground not generated yet, a plain sheet inside the shore (drawn a hair lower, so where it meets
		# the exact water the exact water wins). It is replaced square by square as the ground arrives.
		var inner := PackedVector2Array()
		for q in outline:
			inner.append(Vector2(cx, cz) + (q - Vector2(cx, cz)) * 0.97)
		var lo := m.stream.col_of(Vector3(seed_v.x - bound.x, 0, seed_v.y - bound.y))
		var hi := m.stream.col_of(Vector3(seed_v.x + bound.x, 0, seed_v.y + bound.y))
		for qx in range(lo.x, hi.x + 1):
			for qz in range(lo.y, hi.y + 1):
				# Columns streamed in after the fill began need the temporary
				# sheet until the next build has actually sampled them.
				if loaded_columns.has(Vector2i(qx, qz)):
					continue
				slice = await _yield_if_late(slice)
				p["slice"] = slice
				for ix in range(0, Chunk.SIZE, 2):
					for iz in range(0, Chunk.SIZE, 2):
						var x0 := float(qx * Chunk.SIZE + ix)
						var z0 := float(qz * Chunk.SIZE + iz)
						if not Geometry2D.is_point_in_polygon(Vector2(x0 + 1.0, z0 + 1.0), inner):
							continue
						var b0 := verts.size()
						for corner: Vector2 in [Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)]:
							verts.append(Vector3(x0 + corner.x - 0.5, level - 0.03, z0 + corner.y - 0.5))
							norms.append(Vector3.UP)
						idx.append_array([b0, b0 + 1, b0 + 2, b0, b0 + 2, b0 + 3])
	for c in surface:
		tick += 1
		if tick % 256 == 0:
			slice = await _yield_if_late(slice)
			p["slice"] = slice
		# One quad per uninterrupted row. Keep the original cell grid for
		# swimming and the sloping marsh, where corner heights differ.
		if not is_marsh and surface.has(c - Vector2i.RIGHT):
			continue
		var last: Vector2i = c
		if not is_marsh:
			while surface.has(last + Vector2i.RIGHT):
				last += Vector2i.RIGHT
		var b0 := verts.size()
		for offset: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			var x: float = (last.x if offset.x > 0.0 else c.x) + offset.x
			var z: float = c.y + offset.y
			verts.append(Vector3(x, body_level_at(p, x, z), z))
		for k in 4:
			norms.append(Vector3.UP)
		idx.append_array([b0, b0 + 1, b0 + 2, b0, b0 + 2, b0 + 3])

	# Underground pockets keep a wall down to the ground where the water meets rock, so a
	# pocket you dig into reads as a body of water. Surface pools, lakes and the river skip
	# the walls: they poked up through the banks as pale jagged edges.
	for c in queue:
		if p.get("kind", "") != "pocket":
			break
		var f: float = floors[c]
		for dir in steps:
			var nb: Vector2i = c + dir
			if floors.has(nb):
				continue
			if world.sample_density(Vector3(nb.x, level, nb.y)) <= 0.0:
				continue
			var mid := Vector2(c) + Vector2(dir) * 0.5
			var perp := Vector2(dir.y, dir.x) * 0.5
			var p0 := mid - perp
			var p1 := mid + perp
			var w0 := verts.size()
			verts.append(Vector3(p0.x, f, p0.y))
			verts.append(Vector3(p1.x, f, p1.y))
			verts.append(Vector3(p1.x, level, p1.y))
			verts.append(Vector3(p0.x, level, p0.y))
			for k in 4:
				norms.append(Vector3(dir.x, 0, dir.y))
			idx.append_array([w0, w0 + 1, w0 + 2, w0, w0 + 2, w0 + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if not is_instance_valid(body) or p.get("mesh") != body:
		return   # the water was put away while it was being built
	body.mesh = mesh
	if p.get("kind", "") == "marsh" and m.swamp_life != null:
		m.swamp_life.decorate(p)   # duckweed and lily pads, once its water is known

func water_surface_at(pos: Vector3) -> float:
	var cell := Vector2i(roundi(pos.x), roundi(pos.z))
	for p in built_water:
		var seed_v: Vector2 = p["seed"]
		var bound: Vector2 = p["bound"]
		if absf(pos.x - seed_v.x) > bound.x + 2.0 or absf(pos.z - seed_v.y) > bound.y + 2.0:
			continue
		var cells: Dictionary = p.get("cells", {})
		if cells.is_empty() or not cells.has(cell):
			continue
		var level := body_level_at(p, pos.x, pos.z)
		if pos.y < level and pos.y > float(cells[cell]) - 1.0:
			return level
	var lv := long_river_level(pos)
	if pos.y < lv:
		return lv
	return -INF

# The long rivers (terrain/streams.gd, drawn by river_water.gd): their water level at pos, or -INF
# when pos is not over one. Worked out from the river's path, so it needs no water cells.
const RIVER_WET := 1.5   # the water reaches this far past the channel's half-width, up the bank
var river_source := {"kind": "long_river", "stock": 1.0e12, "stock_max": 1.0e12, "dirty": false}
func long_river_level(pos: Vector3) -> float:
	var st: Streams = m.terrain.streams
	if st == null:
		return -INF
	var sm := st.sample(pos.x, pos.z)
	if sm.is_empty() or float(sm["d"]) > float(sm["w"]) + RIVER_WET:
		return -INF
	var lv := float(sm["level"])
	if pos.y < lv - 9.0:
		return -INF   # far below, in a tunnel under the river
	return lv

func camera_underwater() -> bool:
	var pos := m.ant.camera.global_position
	var cell := Vector2i(roundi(pos.x), roundi(pos.z))
	for p in built_water:
		var seed_v: Vector2 = p["seed"]
		var bound: Vector2 = p["bound"]
		if absf(pos.x - seed_v.x) > bound.x + 2.0 or absf(pos.z - seed_v.y) > bound.y + 2.0:
			continue
		var cells: Dictionary = p.get("cells", {})
		if cells.is_empty() or not cells.has(cell):
			continue
		if pos.y < body_level_at(p, pos.x, pos.z) and pos.y > float(cells[cell]):
			return true
	return pos.y < long_river_level(pos)

func mark_water_dirty(point: Vector3, radius: float) -> void:
	for p in built_water:
		var seed_v: Vector2 = p["seed"]
		var bound: Vector2 = p["bound"]
		if absf(point.x - seed_v.x) > bound.x + radius or absf(point.z - seed_v.y) > bound.y + radius:
			continue
		if point.y < float(p["floor"]) - radius - 3.0 or point.y > float(p["level0"]) + radius + 3.0:
			continue
		p["dirty"] = true

const LAKE_REDRAW_COLS := 6   # a big lake drawn in part is redrawn when this many more of its columns exist

# Redraws flagged water a few times a second, not every frame.
func refresh_water(delta: float) -> void:
	water_timer -= delta
	if water_timer > 0.0:
		return
	water_timer = 0.25
	# Wait until the digging stops, so the dig itself stays smooth.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		return
	# One water body per tick, so several never rebuild in the same frame.
	for p in built_water:
		if p["dirty"] and not p.get("rebuilding", false):
			if p.get("lake", false) and not water_ground_ready(p) \
					and lake_loaded_cols(p) - int(p.get("built_cols", 0)) < LAKE_REDRAW_COLS \
					and not ant_needs_water(p):
				continue   # drawn as far as its ground goes; redrawn once a few more columns of it exist
			rebuild_water(p)
			return

# A big lake still being drawn bit by bit is redrawn at once when you reach a part of it whose ground has arrived
# since it was last drawn, so you can swim in straight away (main.gd will not let you walk into water not drawn yet).
func ant_needs_water(p: Dictionary) -> bool:
	if m.ant == null:
		return false
	var a := m.ant.global_position
	var seed_v: Vector2 = p["seed"]
	var bound: Vector2 = p["bound"]
	if absf(a.x - seed_v.x) > bound.x + 12.0 or absf(a.z - seed_v.y) > bound.y + 12.0:
		return false
	var c := m.stream.col_of(a)
	if p.get("near_col", Vector2i(1 << 30, 0)) == c or not water_ready_near(a):
		return false
	return true

# ---------- Drinking ----------

func find_water_source() -> Dictionary:
	var a := m.ant.global_position
	var st: Streams = m.terrain.streams
	if st != null:
		var sm := st.sample(a.x, a.z)
		if not sm.is_empty() and float(sm["d"]) < float(sm["w"]) + 4.0:
			var lv := float(sm["level"])
			if a.y < lv + 2.5 and a.y > lv - 6.0:
				river_source["stock"] = 1.0e12   # a river never runs dry
				return river_source
	for p in built_water:
		if float(p["stock"]) <= 0.0:
			continue
		var seed_v: Vector2 = p["seed"]
		var bound: Vector2 = p["bound"]
		if absf(a.x - seed_v.x) > bound.x + 3.0 or absf(a.z - seed_v.y) > bound.y + 3.0:
			continue
		match p["kind"]:
			"pool":
				var d := m.terrain.pool_dist(p, a.x, a.z)
				var rim: float = p["rim"]
				if d < float(p["radius"]) * 0.7 + 1.5 and a.y < rim + 2.5 and a.y > rim - float(p["depth"]) - 2.0:
					return p
				if near_water_cell(p, a):
					return p   # standing on the bank, within reach of the water
			"pocket":
				var pos: Vector3 = p["pos"]
				var r: Vector3 = p["radii"]
				var q := Vector3((a.x - pos.x) / r.x, (a.y - pos.y) / r.y, (a.z - pos.z) / r.z)
				if q.length() < 1.25 and a.y < float(p["level"]) + 1.5:
					return p
			"river":
				if m.terrain.edge_dist(a.x, a.z) < Main.RIVER_WIDTH and a.y < Main.RIVER_LEVEL + 1.5 and a.y > Main.RIVER_BED_Y - 1.0:
					return p
			"stream":
				if near_water_cell(p, a):
					return p   # in or beside one of the long rivers
			"marsh":
				if near_water_cell(p, a):
					return p   # in or beside the swamp's standing water
	return {}

# True when the ant stands within a few units of a cell that really holds water, so you can drink from the bank.
func near_water_cell(p: Dictionary, a: Vector3) -> bool:
	var cells: Dictionary = p.get("cells", {})
	if cells.is_empty():
		return false
	var level := body_level_at(p, a.x, a.z)
	if a.y > level + 2.5 or a.y < level - 6.0:
		return false
	var cx := roundi(a.x)
	var cz := roundi(a.z)
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			if cells.has(Vector2i(cx + dx, cz + dz)):
				return true
	return false

# Pools and pockets you drank from fill back up slowly, seeping in from the ground around them: an
# empty one is full again after REFILL_TIME. The surface is redrawn only when the level has risen
# enough to see. Rivers never run low in the first place.
const REFILL_TIME := 600.0
const REDRAW_STEP := 0.04     # redraw a refilling pool each time it rises this share of its depth
var refill_timer := 0.0

func refill(delta: float) -> void:
	refill_timer += delta
	if refill_timer < 1.0:
		return
	var dt := refill_timer
	refill_timer = 0.0
	for list in [built_water, unbuilt_water]:
		for p in list:
			var mx := float(p.get("stock_max", 0.0))
			var st := float(p.get("stock", 0.0))
			if mx <= 0.0 or st >= mx or p.get("kind", "") == "river":
				continue
			if not p.is_empty() and p == water_source and Settings.held(KEY_F):
				continue   # not while you are drinking from it
			st = minf(mx, st + mx / REFILL_TIME * dt)
			p["stock"] = st
			var drawn := float(p.get("drawn_fill", 1.0))
			if st / mx - drawn >= REDRAW_STEP or st >= mx:
				p["dirty"] = true

var wake := Vector4.ZERO

func update_wake(delta: float) -> void:
	if water_mat == null:
		return
	var previous := wake
	if wake.w > 0.0:
		wake.w += delta
		if wake.w >= 1.25:
			wake = Vector4.ZERO
	if m.ant.swimming and m.ant.velocity.length_squared() > 0.25 and wake.w == 0.0:
		var pos := m.ant.global_position
		var level := water_surface_at(pos - Vector3.UP * 0.4)
		if is_finite(level) and absf(level - pos.y) < 1.25:
			wake = Vector4(pos.x, level, pos.z, 0.001)
	if previous != wake:
		water_mat.set_shader_parameter("wake", wake)
		for mat: ShaderMaterial in lake_mats.values():
			mat.set_shader_parameter("wake", wake)

# Hold F at the water to fill your bar. The water gets lower as you drink.
func handle_water(delta: float) -> void:
	update_wake(delta)
	refill(delta)
	water_source = find_water_source()
	if water_source.is_empty():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or m.crafting.is_open or m.storage_ui.is_open or not Settings.held(KEY_F):
		return
	if m.ant.water >= m.ant.water_cap() - 0.01:
		m.show_message("Your water bar is full.")
		return
	var amount := minf(Main.DRINK_RATE * delta, minf(m.ant.water_cap() - m.ant.water, float(water_source["stock"])))
	m.ant.water += amount
	water_source["stock"] = float(water_source["stock"]) - amount
	water_source["dirty"] = true
	if float(water_source["stock"]) <= 0.0:
		m.show_message("This water is all gone.")


# Called as the world streams. Lakes are drawn at once from their shape; rivers and pockets wait for the ground.
func stream(center: Vector3) -> void:
	var candidates: Array = unbuilt_water.duplicate()
	if m.terrain.edge_dist(center.x, center.z) < 300.0:
		candidates = unbuilt_water + unbuilt_rivers
	# Nearest first: the swamp is open water all over, dozens of squares of it in reach at once, and the one you are
	# floating on must not wait behind ones far off.
	var here := Vector2(center.x, center.z)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["seed"] as Vector2).distance_squared_to(here) < (b["seed"] as Vector2).distance_squared_to(here))
	var water_built := 0
	for p in candidates:
		var seed_v: Vector2 = p["seed"]
		var is_lake: bool = p.get("lake", false)
		var reach := 420.0 if is_lake else 300.0
		if absf(seed_v.x - center.x) > reach or absf(seed_v.y - center.z) > reach:
			continue
		if is_lake:
			add_water_body(p)   # drawn at once from its shape, refined when the ground arrives
			water_built += 1
			if water_built >= 1:
				break   # one lake per update: building a big lake's water takes a while, so they are spread out
			continue
		if not slice_left():
			continue
		if p.get("kind", "") == "pocket" and int(m.stream.col_deep_from.get(m.stream.col_of(Vector3(seed_v.x, 0, seed_v.y)), Main.CY_MIN)) > Main.CY_MIN:
			continue   # the deep ground around an underground pool is not generated yet
		if water_ground_ready(p):
			add_water_body(p)
			water_built += 1
			if water_built >= 2:
				break
	for p in built_water:
		(p["mesh"] as MeshInstance3D).visible = true   # show the water at once, even before the ground around it is drawn

# Drops the bodies that are far behind you. They come back when you return.
func forget_far(here: Vector2, far: float) -> void:
	var done := 0
	for p in built_water.duplicate():
		var seed_v: Vector2 = p["seed"]
		# Match the square used by stream() so distant lakes aren't
		# discarded and rebuilt every tick near corners of the load range.
		if p.get("lake", false) and maxf(absf(seed_v.x - here.x), absf(seed_v.y - here.y)) <= 440.0:
			continue
		if seed_v.distance_to(here) <= far + 40.0:
			continue
		(p["mesh"] as MeshInstance3D).queue_free()
		p.erase("mesh")
		p.erase("cells")
		if m.swamp_life != null:
			m.swamp_life.forget(p)
		p["built"] = false
		p["dirty"] = false
		built_water.erase(p)
		if p["kind"] == "river":
			unbuilt_rivers.append(p)
		else:
			unbuilt_water.append(p)
		done += 1
		if done >= 4:
			break
