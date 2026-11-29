class_name Pheromone
extends Node3D

# A trail of scent an ant lays as it walks, so the way back is easy to find. It is drawn as one
# continuous ribbon of colored mist that always turns to face you, soft at its edges,
# shows at night, and thin out and fade away after a while like the real thing. Every ant has its own trail and its own color, so later
# other players' trails can be shown beside yours.

const SPACING := 0.25       # distance between trail points
const MAX_DROPS := 9000     # the oldest points are replaced after this many
const LIFETIME := 900.0     # seconds until the trail has faded away
const HALF_WIDTH := 0.2     # half the width of the mist ribbon
const ALPHA := 0.55         # how strong the mist is at its centre
const FADE_UPDATE := 0.5    # how often the fading is refreshed
const REBUILD_GAP := 0.08   # the ribbon is rebuilt at most this often
const BREAK_DIST := 4.0     # points farther apart than this are not joined (a teleport or a respawn)
const SEE_DISTANCE := 130.0 # farther than this is not drawn

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float half_width = 0.2;
void vertex() {
	// NORMAL holds the direction the trail runs. The ribbon is widened sideways to that and to the camera, so it never turns edge-on.
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tang = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 side = cross(tang, to_cam);
	float l = length(side);
	side = l > 0.001 ? side / l : vec3(0.0, 1.0, 0.0);
	float w = half_width * UV2.x;
	wp += side * (UV.x * 2.0 - 1.0) * w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}
void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float soft = pow(clamp(edge, 0.0, 1.0), 1.6);
	float wisp = 0.88 + 0.12 * sin(UV.y * 3.0 + TIME * 0.6);
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * soft * wisp;
}
"""

var ant: Ant
var trail_color := Color(0.3, 1.0, 0.25)
var laying := false

var drops_pos := PackedVector3Array()
var drops_time := PackedFloat32Array()
var drops_brk := PackedByteArray()   # 1 where a new stretch of trail starts (after the trail was switched off and on)
var next_slot := 0
var count := 0
var last_pos := Vector3(INF, INF, INF)
var break_next := true
var fade_timer := 0.0
var rebuild_timer := 0.0
var dirty := false
var mi: MeshInstance3D
var amesh: ArrayMesh

func _ready() -> void:
	drops_pos.resize(MAX_DROPS)
	drops_time.resize(MAX_DROPS)
	drops_brk.resize(MAX_DROPS)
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
	mi.visibility_range_end = SEE_DISTANCE
	mi.visibility_range_end_margin = 20.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(mi)
	top_level = true

func toggle() -> bool:
	laying = not laying
	last_pos = Vector3(INF, INF, INF)
	break_next = true
	return laying

func now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _process(delta: float) -> void:
	if ant == null:
		return
	if laying:
		# Points go just under the ant, on whatever surface it is walking on (floor, wall or ceiling).
		var p := ant.global_position - ant.global_transform.basis.y * 0.35
		if p.distance_to(last_pos) >= SPACING:
			last_pos = p
			add_drop(p)
	fade_timer -= delta
	if fade_timer <= 0.0:
		fade_timer = FADE_UPDATE
		dirty = true
	rebuild_timer -= delta
	if dirty and rebuild_timer <= 0.0:
		rebuild_timer = REBUILD_GAP
		dirty = false
		refresh()

func add_drop(p: Vector3) -> void:
	drops_pos[next_slot] = p
	drops_time[next_slot] = now()
	drops_brk[next_slot] = 1 if break_next else 0
	break_next = false
	next_slot = (next_slot + 1) % MAX_DROPS
	count = mini(count + 1, MAX_DROPS)
	dirty = true

# Rebuilds the ribbon from the oldest point to the newest, fading and thinning the old stretches.
func refresh() -> void:
	amesh.clear_surfaces()
	if count < 2:
		return
	var t := now()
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
	for k in count:
		var i := (start + k) % MAX_DROPS
		var p := drops_pos[i]
		var life := clampf(1.0 - (t - drops_time[i]) / LIFETIME, 0.0, 1.0)
		var connected := false
		if k + 1 < count:
			var j := (i + 1) % MAX_DROPS
			var d := drops_pos[j] - p
			connected = drops_brk[j] == 0 and d.length() < BREAK_DIST and d.length() > 0.0001
			if connected:
				prev_tan = d.normalized()
		if k > 0:
			run += p.distance_to(drops_pos[(i + MAX_DROPS - 1) % MAX_DROPS])
		var up := p + Vector3.UP * 0.3
		var col := Color(trail_color.r, trail_color.g, trail_color.b, ALPHA * life)
		var wid := 0.6 + 0.4 * life
		for sidx in 2:
			verts.append(up)
			norms.append(prev_tan)
			cols.append(col)
			uvs.append(Vector2(float(sidx), run))
			uv2s.append(Vector2(wid, 0.0))
		joined.append(connected)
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
	var t := now()
	for i in count:
		if t - drops_time[i] < LIFETIME:
			out.append(Vector2(drops_pos[i].x, drops_pos[i].z))
	return out

func clear_trail() -> void:
	count = 0
	next_slot = 0
	break_next = true
	amesh.clear_surfaces()
