extends Node

# How a rain shower looks (travel.gd decides when it rains and what the drops do).
#
#   The sky    Clouds roll in: the sunlight dims and the shadows go soft, the sky and haze turn grey,
#              and the far distance closes in (Atmosphere.wet). It all eases in and out over a few seconds.
#   The rain   A curtain of thin, fast streaks all round you, too many to count, so the air itself looks
#              wet. They follow the camera and only fall where the sky is open above you.
#   The drops  The big drops that can hit you are clear water, not plastic: you see the world bent through
#              them, with a bright rim and a highlight, and a faint streak trailing above as they fall.
#              Over a lake or river they burst on the water's surface, and under the water you see no rain.
#   Splashes   Each big drop bursts into a crown of droplets with a ripple ring spreading out, and small
#              rings keep popping up on the ground around you while it rains.

const STREAKS := 4200          # rain streaks in the air in a thunderstorm...
const RAIN_SHARE := 0.62       # ...and the share of them in ordinary rain
const STREAK_BOX := 34.0       # how wide an area round you they fill
const STREAK_FALL := 42.0      # how fast they fall
const STREAK_LEN := 1.25
const FADE_IN := 4.0           # seconds for the clouds to roll in...
const FADE_OUT := 6.0          # ...and to clear
const RINGS_EVERY := 0.05      # a small ripple ring pops up round you this often while it rains
const RING_R := 11.0

var m: Main
var wet := 0.0
var raining := false
var heavy := false             # a thunderstorm: more streaks, slanting harder
var streaks: GPUParticles3D
var streak_mat: ShaderMaterial
var ring_timer := 0.0

static var drop_mesh: SphereMesh
static var drop_mat: ShaderMaterial
static var trail_mesh: QuadMesh
static var trail_mat: ShaderMaterial
static var ring_mesh: QuadMesh
static var ring_mat: ShaderMaterial
static var bead_mesh: SphereMesh
static var bead_mat: StandardMaterial3D

func setup(main: Main) -> void:
	m = main
	make_streaks()

func _process(delta: float) -> void:
	if ring_mat != null:
		ring_mat.set_shader_parameter("now", Time.get_ticks_msec() / 1000.0)
	if m == null or m.ant == null:
		return
	wet = move_toward(wet, 1.0 if raining else 0.0, delta / (FADE_IN if raining else FADE_OUT))
	m.atmos.wet = smoothstep(0.0, 1.0, wet)
	var open: float = minf(m.atmos.openness, m.atmos.rain_open)   # under ground, or under a roof: no rain falling here
	var under := m.water.camera_underwater()   # under a lake or river you see no rain falling
	var strength := smoothstep(0.0, 1.0, wet) * open * (0.0 if under else 1.0)
	streaks.emitting = strength > 0.01
	streaks.amount_ratio = clampf(strength * (1.0 if heavy else RAIN_SHARE), 0.0, 1.0)
	streak_mat.set_shader_parameter("strength", strength)
	var cam := m.ant.camera.global_position
	streaks.global_position = cam + Vector3(0, 13.0, 0)
	# Small rings on the ground round you.
	if raining and open > 0.6 and wet > 0.5 and not under:
		ring_timer -= delta
		while ring_timer <= 0.0:
			ring_timer += RINGS_EVERY
			var a := randf() * TAU
			var r := sqrt(randf()) * RING_R
			var c := m.ant.global_position
			var top := Vector3(c.x + cos(a) * r, c.y + 25.0, c.z + sin(a) * r)
			var hit = land_from(top, 60.0)
			if hit != null:
				var at: Vector3 = surface_or(hit)   # on a lake or river the ring spreads on the water, not on its bed
				ring(at, randf_range(0.25, 0.5), randf_range(0.35, 0.55))

# Where rain falling straight down from `top` first lands: the ground, or anything solid on it (a cabin
# roof, a log, a rock), whichever it meets first. Null if nothing within `length`.
func land_from(top: Vector3, length: float):
	var hit = m.world.raycast(top, Vector3.DOWN, length, 0.5)
	var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * length)
	q.collision_mask = 1
	q.exclude = [m.ant.get_rid()]
	var r := m.get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty():
		var p: Vector3 = r["position"]
		if hit == null or p.y > (hit as Vector3).y:
			hit = p
	return hit

# Where rain landing at `hit` really lands: the water's surface if there is water over that spot.
func surface_or(hit: Vector3) -> Vector3:
	var lv := m.water.water_surface_at(hit + Vector3(0, 0.1, 0))
	if lv > hit.y:
		return Vector3(hit.x, lv, hit.z)
	return hit

# ---------- The curtain of streaks ----------

func make_streaks() -> void:
	streaks = GPUParticles3D.new()
	streaks.amount = STREAKS
	streaks.lifetime = 0.75
	streaks.preprocess = 0.75
	streaks.local_coords = false
	streaks.top_level = true
	streaks.emitting = false
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streaks.visibility_aabb = AABB(Vector3(-STREAK_BOX, -40.0, -STREAK_BOX), Vector3(STREAK_BOX * 2.0, 50.0, STREAK_BOX * 2.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(STREAK_BOX * 0.5, 4.0, STREAK_BOX * 0.5)
	pm.direction = Vector3(0.06, -1.0, 0.03)   # a little slant, as if there were a breeze
	pm.spread = 1.5
	pm.initial_velocity_min = STREAK_FALL * 0.85
	pm.initial_velocity_max = STREAK_FALL * 1.1
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true   # each streak lies along its fall
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	streaks.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.022, STREAK_LEN)
	streak_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = STREAK_SHADER
	streak_mat.shader = sh
	q.material = streak_mat
	streaks.draw_pass_1 = q
	add_child(streaks)

const STREAK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float strength = 0.0;
void vertex() {
	// Turn round the up axis to face the camera, keeping the streak upright (it falls straight down).
	vec3 up = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(up, to_cam));
	float len = length(MODEL_MATRIX[1].xyz);
	vec3 wp = MODEL_MATRIX[3].xyz + side * VERTEX.x * length(MODEL_MATRIX[0].xyz) + up * VERTEX.y * len;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	// Thin and soft: brightest along its middle, fading out at both ends and both sides.
	float along = UV.y;
	float a = smoothstep(0.0, 0.35, along) * (1.0 - smoothstep(0.75, 1.0, along));
	a *= 1.0 - abs(UV.x * 2.0 - 1.0);
	// Streaks right in front of the camera are blurred and faint; far ones melt into the haze.
	float d = -VERTEX.z;
	a *= smoothstep(0.6, 3.0, d) * (1.0 - smoothstep(18.0, 30.0, d));
	ALBEDO = vec3(0.78, 0.82, 0.86);
	ALPHA = a * 0.32 * strength;
}
"""

# ---------- The big drops ----------

# A falling drop: clear water with the world bent through it, and a faint streak trailing above.
func make_drop() -> Node3D:
	if drop_mesh == null:
		drop_mesh = SphereMesh.new()
		drop_mesh.radius = 0.34
		drop_mesh.height = 0.62
		drop_mesh.radial_segments = 24
		drop_mesh.rings = 12
		drop_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = DROP_SHADER
		drop_mat.shader = sh
		trail_mesh = QuadMesh.new()
		trail_mesh.size = Vector2(0.42, 3.2)
		trail_mat = ShaderMaterial.new()
		var tsh := Shader.new()
		tsh.code = TRAIL_SHADER
		trail_mat.shader = tsh
	var drop := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = drop_mesh
	body.material_override = drop_mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drop.add_child(body)
	var trail := MeshInstance3D.new()
	trail.mesh = trail_mesh
	trail.material_override = trail_mat
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.position = Vector3(0, 1.75, 0)
	drop.add_child(trail)
	return drop

const DROP_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	// The world seen through the drop, bent the way a lens bends it (and a little upside down at the middle).
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 bend = -NORMAL.xy * 0.06 * (1.0 - facing * 0.4);
	vec3 seen = textureLod(screen_tex, SCREEN_UV + bend, 1.0).rgb;
	float fres = pow(1.0 - facing, 3.0);
	ALBEDO = vec3(0.0);
	EMISSION = seen * vec3(0.9, 0.96, 1.0) * (1.0 - fres * 0.6) + vec3(0.75, 0.85, 0.95) * fres * 0.35;
	ROUGHNESS = 0.03;
	SPECULAR = 0.9;
	ALPHA = 1.0;
}
"""

const TRAIL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
void vertex() {
	// Upright, turned to face the camera.
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 to_cam = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(up, to_cam));
	vec3 wp = MODEL_MATRIX[3].xyz + side * VERTEX.x + up * VERTEX.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	// Strongest just above the drop, thinning to nothing at the top; narrow and soft at the sides.
	float along = 1.0 - UV.y;
	float x = abs(UV.x * 2.0 - 1.0);
	float width = mix(0.75, 0.15, along);
	float a = (1.0 - smoothstep(width * 0.4, width, x)) * pow(1.0 - along, 1.6) * smoothstep(0.0, 0.05, along);
	ALBEDO = vec3(0.85, 0.9, 0.95);
	ALPHA = a * 0.35;
}
"""

# ---------- Splashes ----------

# A big drop hitting the ground: a crown of droplets thrown up and out, a spray, and a ripple ring.
func splash(pos: Vector3) -> void:
	if bead_mesh == null:
		bead_mesh = SphereMesh.new()
		bead_mesh.radius = 0.035
		bead_mesh.height = 0.22            # long and thin: flying water is stretched along its path
		bead_mesh.radial_segments = 6
		bead_mesh.rings = 3
		bead_mat = StandardMaterial3D.new()
		bead_mat.albedo_color = Color(0.9, 0.95, 1.0, 0.55)
		bead_mat.emission_enabled = true
		bead_mat.emission = Color(0.55, 0.6, 0.65)   # catches the grey daylight, so it never looks like a dark bead
		bead_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bead_mat.roughness = 0.05
		bead_mat.metallic_specular = 0.9
		bead_mesh.material = bead_mat
	# The crown: droplets flung up and out all round, falling back.
	var crown := CPUParticles3D.new()
	crown.mesh = bead_mesh
	crown.amount = 28
	crown.lifetime = 0.7
	crown.explosiveness = 1.0
	crown.one_shot = true
	crown.local_coords = false
	crown.direction = Vector3.UP
	crown.spread = 55.0
	crown.initial_velocity_min = 2.5
	crown.initial_velocity_max = 5.5
	crown.gravity = Vector3(0, -16.0, 0)
	crown.scale_amount_min = 0.4
	crown.scale_amount_max = 1.2
	crown.particle_flag_align_y = true   # stretched along their flight, like real flying water
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 1.0))
	sc.add_point(Vector2(0.75, 0.8))
	sc.add_point(Vector2(1.0, 0.0))
	crown.scale_amount_curve = sc
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Effects.fire_once(m, pos + Vector3(0, 0.12, 0), crown, 1.0)
	# A low spray of fine mist.
	var mist := Effects.make(8, 0.55, 0.5, false, [Color(0.85, 0.9, 0.95, 0.0), Color(0.85, 0.9, 0.95, 0.16), Color(0.85, 0.9, 0.95, 0.0)], [0.5, 1.0, 1.5])
	mist.explosiveness = 1.0
	mist.direction = Vector3.UP
	mist.spread = 85.0
	mist.initial_velocity_min = 0.8
	mist.initial_velocity_max = 2.0
	mist.gravity = Vector3(0, -1.0, 0)
	Effects.fire_once(m, pos + Vector3(0, 0.2, 0), mist, 0.8)
	ring(pos, 1.6, 0.7)

# A ripple ring spreading out on the ground and fading.
func ring(pos: Vector3, size: float, life: float) -> void:
	if ring_mesh == null:
		ring_mesh = QuadMesh.new()
		ring_mesh.size = Vector2(2.0, 2.0)
		ring_mesh.orientation = PlaneMesh.FACE_Y
		ring_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = RING_SHADER
		ring_mat.shader = sh
	var mi := MeshInstance3D.new()
	mi.mesh = ring_mesh
	mi.material_override = ring_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(mi)
	mi.global_position = pos + Vector3(0, 0.04, 0)
	mi.scale = Vector3(size, 1.0, size)
	mi.set_instance_shader_parameter("born", Time.get_ticks_msec() / 1000.0)
	mi.set_instance_shader_parameter("life", life)
	get_tree().create_timer(life).timeout.connect(mi.queue_free)

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float now = 0.0;
instance uniform float born = 0.0;
instance uniform float life = 0.6;
void fragment() {
	float k = clamp((now - born) / life, 0.0, 1.0);
	float r = length(UV * 2.0 - 1.0);
	float edge = mix(0.12, 0.95, sqrt(k));            // the ring spreads fast, then slows
	float w = mix(0.05, 0.12, k);
	float a = 1.0 - smoothstep(0.0, w, abs(r - edge));
	a += 0.35 * (1.0 - smoothstep(0.0, w, abs(r - edge * 0.62))) * (1.0 - k);   // a fainter inner ring
	ALBEDO = vec3(0.85, 0.9, 0.95);
	ALPHA = clamp(a * (1.0 - k) * 0.55, 0.0, 1.0);
}
"""

