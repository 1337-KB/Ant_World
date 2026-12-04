class_name Pheromone
extends Node3D

# A trail of scent an ant lays as it walks, so the way back is easy to find. It is drawn as one
# continuous ribbon of colored mist that always turns to face you, soft at its edges,
# shows at night, and thin out and fade away after a while like the real thing. Every ant has its own trail and its own color, so later
# other players' trails can be shown beside yours.
#
# Pheromone highways: like real ants, you move faster along a scent trail. Every time you walk a stretch
# of trail with laying on, it gets stronger (up to MAX_STRENGTH), lasts longer, glows brighter and wider,
# and speeds you up more. A trail nobody walks slowly fades away. So the first trip somewhere is slow
# exploring, and a route you use often becomes a fast road. Trails are saved with the game.

const SPACING := 0.25       # distance between trail points
const MAX_DROPS := 9000     # the oldest points are replaced after this many
const LIFETIME := 900.0     # seconds for one level of strength to fade away
const MAX_STRENGTH := 4.0   # a well-walked highway: lasts an hour without use
const REINFORCE_R := 2.2    # walking this close to an old trail strengthens it instead of laying a second line beside it
const REINFORCE_ADD := 0.6  # strength added each time you walk past
const PARALLEL := 0.6       # you must be walking roughly along the old trail (not across it) for it to count
const REINFORCE_GAP := 4.0  # a drop can be strengthened at most this often (seconds), so one pass counts once
const BOOST_R := 1.8        # how close to the trail you must be to get its speed
const BOOST_BASE := 0.15    # speed bonus on any fresh trail...
const BOOST_PER := 0.08     # ...plus this much for each level of strength (a full highway: +47%)
const CELL := 1.0           # the size of the grid used to find nearby drops quickly
const HALF_WIDTH := 0.45    # half the width of the mist ribbon
const ALPHA := 0.6          # how strong the mist is at its centre
const FADE_UPDATE := 0.5    # how often the fading is refreshed
const REBUILD_GAP := 0.08   # the ribbon is rebuilt at most this often
const BREAK_DIST := 4.0     # points farther apart than this are not joined (a teleport or a respawn)
const SEE_DISTANCE := 130.0 # farther than this is not drawn
const END_FADE := 1.5       # the mist thins out over this distance at each end of a trail

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform float half_width = 0.45;
uniform float see_distance = 130.0;
varying float cam_d;
varying float view_z;
varying float head;

void vertex() {
	// NORMAL holds the direction the trail runs. The ribbon is widened sideways to that and to the camera, so it never turns edge-on.
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tang = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 side = cross(tang, to_cam);
	float l = length(side);
	side = l > 0.001 ? side / l : vec3(0.0, 1.0, 0.0);
	if (dot(side, vec3(0.0, 1.0, 0.0)) < 0.0) {
		side = -side;   // the same way all along, so it never twists into a bow-tie
	}
	// Where the trail runs straight toward the camera the ribbon turns into thin spikes: fade it out there.
	head = 1.0 - smoothstep(0.7, 0.95, abs(dot(tang, to_cam)));
	float w = half_width * UV2.x;
	wp += side * (UV.x * 2.0 - 1.0) * w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	cam_d = length(CAMERA_POSITION_WORLD - wp);
	view_z = -(VIEW_MATRIX * vec4(wp, 1.0)).z;
}

// A hash that stays smooth for big inputs. (The old sin() hash broke into flat squares once the trail
// got long, because sin() of a big number loses its precision on graphics cards.)
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);   // smooth fade: no square cell edges
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + vec2(1.7, 9.2);   // each layer turned, so no grid lines up
		a *= 0.5;
	}
	return v;
}

void fragment() {
	// A low ground mist along the trail. It drifts along the trail toward home (UV2.y is +1 or -1:
	// which way home is), faster and denser on a well-walked highway.
	float across = UV.x * 2.0 - 1.0;
	float dense = clamp((UV2.x - 0.6) / 1.6, 0.0, 1.0);   // 0 a fresh trail, 1 a full highway
	float speed = (0.35 + 0.7 * dense) * UV2.y;
	float s = UV.y * 0.4;
	float t = mod(TIME, 2000.0);   // kept small, for the same reason as the hash
	vec2 q = vec2(across * 0.8, s - t * speed);
	float warp = fbm(q * 1.2);
	float n = fbm(vec2(across * 1.3 + warp * 1.1, s * 1.5 - t * speed * 1.5));
	float n2 = fbm(vec2(across * 2.4, s * 3.0 - t * speed * 2.2) + 4.0);
	float mist = n * 0.75 + n2 * 0.35;
	// Thickest along the middle, fading smoothly to nothing at both edges (no flat strip with hard sides).
	float body = exp(-across * across * 3.2) - exp(-3.2);
	body /= 1.0 - exp(-3.2);
	// Wisps, not blobs: the noise only thins the mist out, over a wide soft range, so nothing has a hard edge.
	// A fresh trail is a thin, broken thread; a highway is a fuller band of fog.
	float thin = mix(0.35, 0.15, dense);
	float shape = body * smoothstep(thin, thin + 0.55, mist * (0.7 + body * 0.5));
	// Soft where it meets the ground.
	float scene_d = texture(depth_tex, SCREEN_UV).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_d, 1.0);
	float scene_z = -sv.z / sv.w;
	float soft = clamp((scene_z - view_z) / 1.0, 0.0, 1.0);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), 0.25 * shape);   // a little paler where it's thick, like light in fog
	ALPHA = clamp(COLOR.a * 1.1 * shape * (0.5 + 0.5 * mist) * soft * head * (1.0 - smoothstep(see_distance - 25.0, see_distance, cam_d)), 0.0, 1.0);
}
"""

var ant: Ant
var trail_color := Color(0.3, 1.0, 0.25)
var home_at: Callable          # (position) -> where home is from there (your queen or nearest outpost): the mist drifts that way
var laying := false

var drops_pos := PackedVector3Array()
var drops_time := PackedFloat32Array()
var drops_brk := PackedByteArray()   # 1 where a new stretch of trail starts (after the trail was switched off and on)
var drops_str := PackedFloat32Array()   # each drop's strength when it was last walked
var drops_stroke := PackedInt32Array()  # which stretch of laying each drop came from
var stroke := 0                # goes up each time the trail is switched on (and after a respawn or teleport)
var cells := {}                # Vector2i -> Array of drop slots in that grid square
var clock := 0.0               # game seconds since this trail started (saved), used for fading
var boost := 0.0               # the speed bonus where the ant is right now (0 = off the trail)
var level_here := 0.0          # the strength of the trail under the ant
var next_slot := 0
var count := 0
var last_pos := Vector3(INF, INF, INF)
var break_next := true
var fade_timer := 0.0
var rebuild_timer := 0.0
var dirty := false
var built_at := Vector3(INF, INF, INF)   # where the ant was when the ribbon was last rebuilt
var mi: MeshInstance3D
var amesh: ArrayMesh

func _ready() -> void:
	drops_pos.resize(MAX_DROPS)
	drops_time.resize(MAX_DROPS)
	drops_brk.resize(MAX_DROPS)
	drops_str.resize(MAX_DROPS)
	drops_stroke.resize(MAX_DROPS)
	amesh = ArrayMesh.new()
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("half_width", HALF_WIDTH)
	mi = MeshInstance3D.new()
	mi.mesh = amesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4000.0
	# No visibility range here: it is measured to the middle of the whole trail mesh, which sits at the middle
	# of the world, so the trail vanished as soon as you were more than SEE_DISTANCE from there. The shader fades
	# it with distance instead, and refresh() leaves out the far parts.
	mat.set_shader_parameter("see_distance", SEE_DISTANCE)
	add_child(mi)
	top_level = true

func toggle() -> bool:
	laying = not laying
	stroke += 1
	last_pos = Vector3(INF, INF, INF)
	break_next = true
	return laying

func now() -> float:
	return clock

# How strong drop i is now: its strength when last walked, less what has faded since.
func level(i: int) -> float:
	return drops_str[i] - (clock - drops_time[i]) / LIFETIME

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

# The live drop nearest to p within r, or -1. skip_fresh leaves out the drops you have just laid on this
# stretch (so a new trail is not mistaken for an old one you are walking again).
func nearest(p: Vector3, r: float, skip_fresh: bool = false) -> int:
	var c := cell_of(p)
	var best := -1
	var best_d := r * r
	var span := ceili(r / CELL)
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var list = cells.get(c + Vector2i(dx, dz))
			if list == null:
				continue
			for i: int in list:
				var d := drops_pos[i].distance_squared_to(p)
				if skip_fresh and drops_stroke[i] == stroke and clock - drops_time[i] < 20.0:
					continue
				if d < best_d and level(i) > 0.0:
					best_d = d
					best = i
	return best

func _process(delta: float) -> void:
	if ant == null:
		return
	clock += delta
	# How much the trail under the ant speeds it up (only when walking on a surface, not swimming or flying).
	var target := 0.0
	level_here = 0.0
	if ant.attached and not ant.swimming and count > 0:
		var near := nearest(ant.global_position - ant.global_transform.basis.y * 0.35, BOOST_R)
		if near >= 0:
			level_here = clampf(level(near), 0.0, MAX_STRENGTH)
			target = BOOST_BASE + BOOST_PER * level_here
	boost = move_toward(boost, target, delta * (0.8 if target > boost else 1.5))
	ant.trail_boost = 1.0 + boost
	if laying:
		# Points go just under the ant, on whatever surface it is walking on (floor, wall or ceiling).
		var p := ant.global_position - ant.global_transform.basis.y * 0.35
		if p.distance_to(last_pos) >= SPACING:
			if p.distance_to(last_pos) > BREAK_DIST:
				stroke += 1   # a jump, a fling or a respawn: a new stretch
			var walk_dir := (p - last_pos).normalized() if last_pos.x < INF else Vector3.ZERO
			last_pos = p
			add_drop(p, walk_dir)
	if ant.global_position.distance_to(built_at) > 20.0:
		built_at = ant.global_position
		dirty = true   # walked a fair way: bring the trail ahead into view
	fade_timer -= delta
	if fade_timer <= 0.0:
		fade_timer = FADE_UPDATE
		dirty = true
	rebuild_timer -= delta
	if dirty and rebuild_timer <= 0.0:
		rebuild_timer = REBUILD_GAP
		dirty = false
		refresh()

# The direction the trail runs at drop i (from its neighbours on the same stretch), or zero.
func tangent(i: int) -> Vector3:
	var a := drops_pos[i]
	var t := Vector3.ZERO
	var j := (i + 1) % MAX_DROPS
	if j != next_slot and drops_brk[j] == 0 and drops_pos[j].distance_to(a) < BREAK_DIST:
		t += drops_pos[j] - a
	var h := (i + MAX_DROPS - 1) % MAX_DROPS
	if i != next_slot and drops_brk[i] == 0 and drops_pos[h].distance_to(a) < BREAK_DIST:
		t += a - drops_pos[h]
	return t.normalized() if t.length() > 0.0001 else Vector3.ZERO

func add_drop(p: Vector3, walk_dir: Vector3 = Vector3.ZERO) -> void:
	# Walking along an old trail strengthens it instead of laying a second line beside it.
	# Crossing it does not count: you lay your own line over it.
	var old := nearest(p, REINFORCE_R, true)
	if old >= 0 and walk_dir != Vector3.ZERO:
		var tan := tangent(old)
		if tan != Vector3.ZERO and absf(tan.dot(walk_dir)) < PARALLEL:
			old = -1
	if old >= 0:
		if clock - drops_time[old] >= REINFORCE_GAP:
			# At least fully visible again, then stronger (wider and brighter) each pass.
			drops_str[old] = minf(MAX_STRENGTH, maxf(level(old), 1.0) + REINFORCE_ADD)
			drops_time[old] = clock
			dirty = true
		break_next = false
		return
	put_drop(p, 1.0, 1 if break_next else 0, clock)
	break_next = false

func put_drop(p: Vector3, strength: float, brk: int, t: float) -> void:
	if count == MAX_DROPS:
		# The ring is full: the oldest drop gives up its slot.
		var oc := cell_of(drops_pos[next_slot])
		var ol = cells.get(oc)
		if ol != null:
			ol.erase(next_slot)
			if ol.is_empty():
				cells.erase(oc)
	drops_pos[next_slot] = p
	drops_time[next_slot] = t
	drops_brk[next_slot] = brk
	drops_str[next_slot] = strength
	drops_stroke[next_slot] = stroke
	var c := cell_of(p)
	if not cells.has(c):
		cells[c] = []
	cells[c].append(next_slot)
	next_slot = (next_slot + 1) % MAX_DROPS
	count = mini(count + 1, MAX_DROPS)
	dirty = true

# Rebuilds the ribbon from the oldest point to the newest, fading and thinning the old stretches.
func refresh() -> void:
	amesh.clear_surfaces()
	if count < 2:
		return
	var start := 0 if count < MAX_DROPS else next_slot
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	var run := 0.0
	var prev_tan := Vector3.FORWARD
	var joined: Array[bool] = []
	var here := ant.global_position if ant != null else Vector3.ZERO
	var lim := (SEE_DISTANCE + 10.0) * (SEE_DISTANCE + 10.0) if ant != null else INF
	for k in count:
		var i := (start + k) % MAX_DROPS
		var p := drops_pos[i]
		var lv := clampf(level(i), 0.0, MAX_STRENGTH)
		var life := clampf(lv, 0.0, 1.0)
		var highway := clampf((lv - 1.0) / (MAX_STRENGTH - 1.0), 0.0, 1.0)   # 0 for a fresh trail, 1 for a full highway
		var connected := false
		if k + 1 < count:
			var j := (i + 1) % MAX_DROPS
			var d := drops_pos[j] - p
			connected = drops_brk[j] == 0 and d.length() < BREAK_DIST and d.length() > 0.0001 and p.distance_squared_to(here) < lim
			if connected:
				prev_tan = d.normalized()
		if k > 0 and joined.size() > 0 and joined[k - 1]:
			run += p.distance_to(drops_pos[(i + MAX_DROPS - 1) % MAX_DROPS])
		else:
			run = 0.0   # each separate stretch of trail starts its own count
		var tc := trail_color.lerp(Color(1.0, 1.0, 0.85), highway * 0.15)
		var col := Color(tc.r, tc.g, tc.b, minf(1.0, ALPHA * life * (1.0 + 0.25 * highway)))
		var wid := (0.6 + 0.4 * life) * (1.0 + 1.2 * highway)
		var up := p + Vector3.UP * (0.15 + 0.5 * wid * HALF_WIDTH)   # a wider mist sits a little higher, so it lies on the ground, not in it
		for sidx in 2:
			verts.append(up)
			norms.append(prev_tan)
			cols.append(col)
			uvs.append(Vector2(float(sidx), run))
			uv2s.append(Vector2(wid, 1.0))
		joined.append(connected)
	# Which way home is along each joined stretch: the mist drifts toward whichever end is nearer home.
	var k0 := 0
	while k0 < count:
		var k1 := k0
		while k1 < count - 1 and joined[k1]:
			k1 += 1
		if k1 > k0:
			var a_pos := verts[k0 * 2]
			var b_pos := verts[k1 * 2]
			var home: Vector3 = home_at.call(a_pos) if home_at.is_valid() else Vector3.ZERO
			var dir := 1.0 if b_pos.distance_to(home) < a_pos.distance_to(home) else -1.0
			var total := uvs[k1 * 2].y
			for k in range(k0, k1 + 1):
				uv2s[k * 2] = Vector2(uv2s[k * 2].x, dir)
				uv2s[k * 2 + 1] = Vector2(uv2s[k * 2 + 1].x, dir)
				# Thin the mist out over the first and last stretch, so a trail never ends in a flat cut.
				var run_k := uvs[k * 2].y
				var e := smoothstep(0.0, END_FADE, minf(run_k, total - run_k))
				for sidx in 2:
					var c := cols[k * 2 + sidx]
					c.a *= e
					cols[k * 2 + sidx] = c
		k0 = k1 + 1
	for k in count - 1:
		if not joined[k]:
			continue
		var a := k * 2
		idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
	if idx.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

# The drops that are still fresh, as map positions (x, z).
func flat_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in count:
		if level(i) > 0.0:
			out.append(Vector2(drops_pos[i].x, drops_pos[i].z))
	return out

func clear_trail() -> void:
	count = 0
	next_slot = 0
	break_next = true
	cells.clear()
	amesh.clear_surfaces()

# ---------- Saving ----------

# The live drops, oldest first, with how strong each still is.
func save_state() -> Dictionary:
	var pos := PackedVector3Array()
	var lv := PackedFloat32Array()
	var brk := PackedByteArray()
	var start := 0 if count < MAX_DROPS else next_slot
	var gap := false
	for k in count:
		var i := (start + k) % MAX_DROPS
		var l := level(i)
		if l <= 0.02:
			gap = true
			continue
		pos.append(drops_pos[i])
		lv.append(l)
		brk.append(1 if (drops_brk[i] == 1 or gap) else 0)
		gap = false
	return {"pos": pos, "level": lv, "brk": brk, "laying": laying}

func restore_state(d: Dictionary) -> void:
	clear_trail()
	clock = 0.0
	var pos: PackedVector3Array = d.get("pos", PackedVector3Array())
	var lv: PackedFloat32Array = d.get("level", PackedFloat32Array())
	var brk: PackedByteArray = d.get("brk", PackedByteArray())
	stroke = 1
	for i in mini(pos.size(), MAX_DROPS):
		put_drop(pos[i], lv[i], brk[i] if i < brk.size() else 0, 0.0)
	stroke = 2
	laying = bool(d.get("laying", false))
	break_next = true
	last_pos = Vector3(INF, INF, INF)
	dirty = true
