class_name Graphics
extends RefCounted

# Picture quality in one place. Three levels, cycled with the minus key (-) while playing:
#   0 Low    : the plain look, the lightest on your computer.
#   1 Medium : edge smoothing, nearby shadows, bloom, floating dust and pollen.
#   2 High   : depth-of-field blur, reflections, soft shadows and FXAA edge smoothing.
# If the game runs slowly, press minus to step down a level. Set DEFAULT_QUALITY for the level you start at.
#
# What each effect does, in plain terms:
#   Ambient occlusion (SSAO): darkens creases, tunnel corners and the places where things touch the ground.
#   Bounced light (SSIL):     a lit surface tints the shaded surfaces beside it, like sunlit grass glowing green on a rock.
#   Reflections (SSR):        shiny things such as water and beetle shells mirror what is around them.
#   Depth of field:           the far distance goes slightly soft, like a macro photo, which suits a tiny ant.
#   Shadow splits:            shadows near you get more detail than shadows far away.
#   FXAA:                     smooths jagged edges in a screen-space pass.

const DEFAULT_QUALITY := 1
const NAMES := ["Low", "Medium", "High"]
# Bounced light is the effect most likely to smear very bright pixels (fireflies, glowing mushrooms) into white dots on High, and it
# is also very expensive. Set this to true to get it back.
const HIGH_BOUNCED_LIGHT := false
# The floating dust and pollen around you. Set to false to remove it.
const SHOW_DUST := true
const RENDER_SCALE := [0.67, 0.8, 1.0]   # share of the screen size the 3D picture is drawn at, for Low, Medium and High

static var globals_added := false   # the shader global may only be created once per run
var m: Main
var quality := DEFAULT_QUALITY
var attributes: CameraAttributesPractical
var motes: GPUParticles3D

func setup(main: Main) -> void:
	m = main
	# The grass shader reads where you are, so blades can lean away as you walk through them.
	if not globals_added:
		globals_added = true
		RenderingServer.global_shader_parameter_add("ant_pos", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0.0, -1000.0, 0.0))
		RenderingServer.global_shader_parameter_add("ant_fwd", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0.0, 0.0, -1.0))

# Call once the ant and its camera exist.
func start() -> void:
	attributes = CameraAttributesPractical.new()
	m.ant.camera.attributes = attributes
	make_motes()
	apply()

# How big the 3D picture is drawn: the Sharpness setting (settings.gd) once there is one, else the level's own.
func draw_scale(q: int) -> float:
	if m.settings != null:
		return lerpf(Settings.SCALE_MIN, 1.0, float(m.settings.get_value("render_scale")))
	return RENDER_SCALE[q]

func cycle() -> void:
	quality = (quality + 1) % NAMES.size()
	apply()
	# Changing edge smoothing, render size and upscaling in one frame can leave stale pixels (white dots with a dark centre)
	# until the next change, so the settings are applied a second time shortly after, with the screen settled.
	m.get_tree().create_timer(0.4).timeout.connect(apply_settled)
	m.show_message("Graphics: %s (drawn at %d%% size)" % [NAMES[quality], int(draw_scale(quality) * 100.0)])
	if m.settings != null:
		m.settings.values["quality"] = quality
		m.settings.save_file()

# Test helper (F4): switches the picture effects off one at a time, each press on top of the last, and says which one
# was just switched off. Use it to find which effect causes a picture glitch: the press where the glitch disappears
# names the cause. After the last one the next press puts everything back.
const PROBES := ["floating dust", "depth of field", "edge smoothing (FXAA)", "reflections", "ambient occlusion", "glow and bloom",
		"headlamp shadows", "soft directional shadows", "4 shadow slices", "fireflies", "FSR scaling mode"]
var probe_step := 0

func probe() -> void:
	probe_step += 1
	apply()   # start again from the normal settings for this level
	m.atmos.env.glow_enabled = true
	for c in Registry.of("creatures"):
		if c is Firefly:
			(c as Firefly).visible = true
	if probe_step > PROBES.size():
		probe_step = 0
		m.show_message("Effects back to normal")
		return
	var vp := m.get_viewport()
	for i in probe_step:
		match i:
			0:
				if motes != null:
					motes.visible = false
			1: attributes.dof_blur_far_enabled = false
			2:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			3: m.atmos.env.ssr_enabled = false
			4: m.atmos.env.ssao_enabled = false
			5: m.atmos.env.glow_enabled = false
			6: m.atmos.headlamp.shadow_enabled = false
			7:
				m.atmos.sun.light_angular_distance = 0.0
				m.atmos.moon.light_angular_distance = 0.0
			8:
				m.atmos.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				m.atmos.moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			9:
				for c in Registry.of("creatures"):
					if c is Firefly:
						(c as Firefly).visible = false
			10: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	m.show_message("Switched off so far: " + ", ".join(PROBES.slice(0, probe_step)))

func apply_settled() -> void:
	apply()
	var vp := m.get_viewport()
	# Nudge the render size by a hair and back, which makes the engine rebuild its picture buffers from scratch.
	vp.scaling_3d_scale = draw_scale(quality) * 0.99
	await m.get_tree().process_frame
	vp.scaling_3d_scale = draw_scale(quality)

func apply() -> void:
	var env := m.atmos.env
	var sun := m.atmos.sun
	var vp := m.get_viewport()
	var q := quality

	# Smooth edges and no banding in the sky gradient.
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q >= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_debanding = true

	# Drawing fewer pixels is the biggest single saving when the graphics card is the slow part. The picture is drawn
	# smaller and stretched back up with FSR, which keeps edges sharp. High draws at full size.
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	vp.scaling_3d_scale = draw_scale(q)

	# Shadows: more detail close up, and soft edges on the higher levels.
	RenderingServer.directional_shadow_atlas_set_size([1024, 1024, 8192][q], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		[RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if q < 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.06   # the first slice covers only what is right around you
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.5
	sun.directional_shadow_blend_splits = q > 1   # blending the shadow slices costs extra on every pixel, so only High
	sun.directional_shadow_fade_start = 0.85
	# How far shadows reach. Every slice is the whole wood drawn once more, so the lower levels keep them nearer.
	sun.directional_shadow_max_distance = [24.0, 42.0, 150.0][q]
	sun.light_angular_distance = 0.0 if q < 2 else 0.5   # the sun is a disc, not a point, so shadow edges soften with distance

	var moon := m.atmos.moon
	moon.directional_shadow_mode = sun.directional_shadow_mode
	moon.directional_shadow_split_1 = 0.06
	moon.directional_shadow_split_2 = 0.2
	moon.directional_shadow_split_3 = 0.5
	moon.directional_shadow_blend_splits = q > 1
	moon.directional_shadow_fade_start = 0.85
	moon.directional_shadow_max_distance = [24.0, 42.0, 120.0][q]
	moon.light_angular_distance = 0.0 if q < 2 else 0.7

	# Your headlamp's shadows redraw the scene several extra times a frame, so only the top level has them.
	if m.atmos.headlamp != null:
		m.atmos.headlamp.shadow_enabled = q >= 2

	# Reserve the screen-space occlusion pass for High.
	env.ssao_enabled = q >= 2
	if q >= 2:
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.5
	env.ssao_power = 1.8
	env.ssao_detail = 0.6 if q > 1 else 0.0
	env.ssao_light_affect = 0.15

	# Bounced light and reflections (High only).
	env.ssil_enabled = q >= 2 and HIGH_BOUNCED_LIGHT
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9
	env.ssr_enabled = q >= 2
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.2

	# A little more bloom on bright things, and a slightly richer picture.
	env.glow_enabled = q > 0
	env.glow_bloom = 0.04 if q > 0 else 0.0
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 4.0   # a very bright pixel can no longer swamp the glow blur
	env.tonemap_white = 6.0
	# Atmosphere keeps the same colour grade across all three quality levels.

	# Depth of field: the far distance goes soft. Nothing near you is blurred, so the ant stays crisp.
	attributes.dof_blur_far_enabled = q >= 2
	attributes.dof_blur_far_distance = 45.0
	attributes.dof_blur_far_transition = 110.0
	attributes.dof_blur_amount = 0.08
	attributes.dof_blur_near_enabled = false

	if motes != null:
		motes.visible = q >= 1

	# Tree leaves, by far the most work for the graphics card in a wood (trees.gd): where the full set of leaf cards
	# gives way to the lite set, and how far leaves cast shadows. Trees placed from now on use these.
	Trees.leaf_lod = [24.0, 34.0, Trees.LEAF_LOD][q]
	# Ground casting shadows only near you (streaming.gd ground_shadow_cols).
	if m.stream != null:
		m.stream.ground_shadow_cols = [2.5, 3.5, 99.0][q]
		m.stream.update_ground_shadows()
	# The light-catching mist (atmosphere.gd volumetric_ok): off on Low, a coarser grid on Medium.
	RenderingServer.environment_set_volumetric_fog_volume_size([64, 48, 64][q], [64, 48, 64][q])
	# How soon the simpler versions of a mesh take over (in pixels of error allowed): the tree wood above all.
	vp.mesh_lod_threshold = [8.0, 5.0, 1.0][q]
	Trees.shade_end = [36.0, 54.0, 0.0][q]

# Dust and pollen drifting in the air around you. They ride along with the camera.
func make_motes() -> void:
	if not SHOW_DUST:
		return   # never even created, so nothing can bring it back
	motes = GPUParticles3D.new()
	motes.amount = 220
	motes.lifetime = 16.0
	motes.preprocess = 16.0   # already floating when the game starts
	motes.local_coords = false
	motes.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 40, 80))
	motes.position = Vector3(0, 1.5, 0)

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 9, 22)
	pm.direction = Vector3(1, 0.15, 0.4)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3(0.05, 0.0, 0.02)   # a faint breeze, no falling
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.5
	pm.turbulence_noise_scale = 3.0
	# Fade in, hang there, fade out, so they never pop.
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0))
	grad.set_color(1, Color(1, 1, 1, 0))
	grad.add_point(0.2, Color(1, 1, 1, 1))
	grad.add_point(0.8, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	motes.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float light = 0.0;
void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = mat4(vec4(size,0.,0.,0.),vec4(0.,size,0.,0.),vec4(0.,0.,size,0.),VIEW_MATRIX * MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = dot(p,p);
	float core = 1.0 - smoothstep(0.0,0.24,r);
	ALBEDO = vec3(1.0,0.73,0.31) * (1.0 + core);
	ALPHA = COLOR.a * light * smoothstep(0.8,3.0,-VERTEX.z) * (1.0 - smoothstep(0.0,1.0,r)) * (0.36 + 0.64 * core);
}
"""
	quad.material = mat
	motes.draw_pass_1 = quad
	m.ant.camera.add_child(motes)

# Each frame: motes only drift by day and out in the open, never underground or at night.
func update(_delta: float) -> void:
	var visible := m.ant.is_visible_in_tree() and m.ant.riding == null and not m.ant.swimming
	m.material.set_shader_parameter("contact_origin", m.ant.global_position if visible else Vector3(0,-10000,0))
	m.material.set_shader_parameter("contact_axis", -m.ant.global_basis.z.normalized())
	RenderingServer.global_shader_parameter_set("ant_pos", m.ant.global_position)
	RenderingServer.global_shader_parameter_set("ant_fwd", -m.ant.global_transform.basis.z)   # grass is pressed flat along your body
	if motes == null:
		return
	var h := sin(m.atmos.day_time * TAU)
	var strength := smoothstep(0.55, 0.95, m.atmos.openness) * smoothstep(0.0, 0.24, h)
	strength *= 1.0 - maxf(m.atmos.wet, maxf(m.atmos.dust, m.atmos.snow_fall))
	motes.emitting = strength > 0.01
	(motes.draw_pass_1.material as ShaderMaterial).set_shader_parameter("light", strength)
