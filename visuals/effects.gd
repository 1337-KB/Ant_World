class_name Effects
extends RefCounted

# Shared particle effects. Every fire, spray, dust cloud and impact in the game is built from the
# same soft round sprite, so they all look like part of one world instead of hard little balls.
#   additive = true  : the sprites add light together (fire, sparks, acid glow, magic).
#   additive = false : the sprites blend like smoke or dust.
# make() builds an emitter you can tweak; the other functions are ready-made one-shot effects.

static var soft: Texture2D
static var mats := {}

# ---------- Wisps of dust ----------
# Dust that hangs in the air (a sandstorm, a ceiling about to come down) is drawn as ragged, drifting
# wisps instead of round puffs: each sprite is torn up by two layers of moving noise, so no two look
# alike and none has a round edge; it fades where it meets the ground or a wall instead of cutting a
# hard line through it, fades away as it gets close to the camera, and fades in and out over its life.

static var wisp_shader: Shader
static var wisp_noise: NoiseTexture2D
static var acid_steam_shader: Shader

const ACID_STEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying float seed;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	seed = fract(float(INSTANCE_ID) * 0.6180339);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = 1.0 - smoothstep(0.15, 1.0, length(p));
	vec2 uv = UV * 0.65 + vec2(seed * 7.3, seed * 3.1);
	float broad = texture(noise_tex, uv + vec2(TIME * 0.05, TIME * -0.12)).r;
	float curl = texture(noise_tex, uv * 2.8 + vec2(TIME * -0.08, TIME * -0.18)).r;
	float density = smoothstep(0.2, 0.72, broad * 0.7 + curl * 0.3);
	ALBEDO = COLOR.rgb * mix(0.85, 1.12, curl);
	ALPHA = edge * density * COLOR.a;
}
"""

const WISP_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform vec4 tint : source_color = vec4(0.8, 0.66, 0.45, 0.35);
uniform float stretch = 1.0;     // the sprite's width over its height, so the noise is not squashed
uniform float drift = 0.04;      // how fast the noise slides across it
uniform float softness = 1.5;    // how far before a surface it fades out
uniform vec2 near_fade = vec2(0.8, 3.5);   // it fades out closer to the camera than this
varying float phase;
varying float seed;
void vertex() {
	// Face the camera, keeping the particle's size.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	phase = INSTANCE_CUSTOM.y;
	seed = fract(float(INSTANCE_ID) * 0.6180339);
}
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float edge = 1.0 - smoothstep(0.2, 1.0, length(c));
	vec2 nuv = UV * vec2(stretch, 1.0) * 0.45 + vec2(seed * 7.3, seed * 3.1);
	float n1 = texture(noise_tex, nuv + vec2(TIME * drift, 0.0)).r;
	float n2 = texture(noise_tex, nuv * 2.7 + vec2(-TIME * drift * 1.6, TIME * drift * 0.4)).r;
	float n = n1 * 0.62 + n2 * 0.38;
	float a = smoothstep(0.38, 0.78, n * (0.55 + 0.6 * edge)) * edge;
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 up = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene = -up.z / up.w;
	a *= clamp((scene + VERTEX.z) / softness, 0.0, 1.0);
	a *= smoothstep(near_fade.x, near_fade.y, -VERTEX.z);
	a *= sin(clamp(phase, 0.0, 1.0) * 3.14159);
	ALBEDO = tint.rgb * mix(0.82, 1.12, n2) * COLOR.rgb;
	NORMAL = vec3(0.0, 0.0, 1.0);   // lit like a cloud facing you: dark in a dark tunnel, bright in sun
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = a * tint.a * COLOR.a;
}
"""

# A material for wisps of the given colour (alpha = how thick). stretch: the sprite's width over height.
static func wisp_material(tint: Color, stretch: float = 1.0, drift: float = 0.04, softness: float = 1.5, near_fade: Vector2 = Vector2(0.8, 3.5)) -> ShaderMaterial:
	if wisp_shader == null:
		wisp_shader = Shader.new()
		wisp_shader.code = WISP_SHADER
		var nz := FastNoiseLite.new()
		nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		nz.frequency = 0.012
		nz.fractal_octaves = 4
		wisp_noise = NoiseTexture2D.new()
		wisp_noise.width = 256
		wisp_noise.height = 256
		wisp_noise.seamless = true
		wisp_noise.generate_mipmaps = true
		wisp_noise.noise = nz
	var mat := ShaderMaterial.new()
	mat.shader = wisp_shader
	mat.set_shader_parameter("noise_tex", wisp_noise)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("stretch", stretch)
	mat.set_shader_parameter("drift", drift)
	mat.set_shader_parameter("softness", softness)
	mat.set_shader_parameter("near_fade", near_fade)
	return mat

# A white dot that fades smoothly to nothing at its edge.
static func soft_texture() -> Texture2D:
	if soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.6))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		soft = t
	return soft

static func material(additive: bool) -> StandardMaterial3D:
	var key := 1 if additive else 0
	if not mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = soft_texture()
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.disable_receive_shadows = true
		mats[key] = mat
	return mats[key]

static func ramp(colors: Array) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, colors[0])
	g.set_color(1, colors[colors.size() - 1])
	for i in range(1, colors.size() - 1):
		g.add_point(float(i) / float(colors.size() - 1), colors[i])
	return g

# A curve through the given values, evenly spaced from the start to the end of a particle's life.
static func curve(vals: Array) -> Curve:
	var c := Curve.new()
	c.clear_points()
	for i in vals.size():
		c.add_point(Vector2(float(i) / float(vals.size() - 1), float(vals[i])))
	return c

# A ready emitter. size is the sprite's width in world units; sizes is how it changes over life
# (for example [0.5, 1.0, 0.0] grows then shrinks to nothing).
static func make(amount: int, life: float, size: float, additive: bool, colors: Array, sizes: Array = [1.0, 0.0]) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = material(additive)
	p.mesh = quad
	p.color_ramp = ramp(colors)
	p.scale_amount_curve = curve(sizes)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

# Puts a finished one-shot emitter in the world and removes it when it has run its course. It plays out even where its
# region has gone to sleep (you walked off), instead of hanging frozen in the air until you come back.
static func fire_once(parent: Node, pos: Vector3, p: CPUParticles3D, linger: float) -> void:
	p.one_shot = true
	p.emitting = false
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true   # only once it is in place, or the burst can fire at the world's origin
	parent.get_tree().create_timer(linger).timeout.connect(p.queue_free)

# A rolling cloud of dust, in torn wisps. scale 1.0 is a footstep-sized cloud; a boss slam uses 2 or 3.
static func dust(parent: Node, pos: Vector3, power: float = 1.0, color: Color = Color(0.55, 0.47, 0.38)) -> void:
	var c0 := Color(color.r, color.g, color.b, 0.0)
	var c1 := Color(color.r, color.g, color.b, 0.55)
	var c2 := Color(color.r * 1.1, color.g * 1.1, color.b * 1.1, 0.0)
	var p := make(maxi(4, int(12.0 * power)), 1.6, 1.7 * power, false, [c0, c1, c2], [0.5, 1.0, 1.6])
	# Ragged wisps rather than round puffs (see "Wisps of dust" above), lit by what is around them.
	(p.mesh as QuadMesh).material = wisp_material(Color(1, 1, 1, 1), 1.0, 0.05, 0.3, Vector2(0.15, 0.9))
	p.explosiveness = 0.9
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.0 * power
	p.initial_velocity_max = 4.0 * power
	p.gravity = Vector3(0, 0.2, 0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.4 * power
	fire_once(parent, pos, p, 2.2)

# Fracture a low-detail stone once per shape. Duplicate the cached directions
# before cutting them so terrain boulders continue to use the original sphere.
static var fragments := {}

static func stone_fragment(flat: bool) -> ArrayMesh:
	if fragments.has(flat):
		return fragments[flat]
	var sphere := RockMaker.icosphere(1)
	var points: PackedVector3Array = sphere[0].duplicate()
	var indices: PackedInt32Array = sphere[1]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3127 if flat else 7849
	var axes := Vector3(0.094, 0.033, 0.06) if flat else Vector3(0.078, 0.068, 0.085)
	# The particle spin axis is vertical. Cant the fracture planes so the
	# fragments alternate between broad faces and narrow edges as they turn.
	var tilt := Basis(Vector3.FORWARD, 0.94 if flat else -0.63)
	var cut := Vector3(0.65, 0.72, -0.25).normalized()
	for i in points.size():
		var v := points[i] * rng.randf_range(0.82, 1.14)
		v -= cut * maxf(0.0, v.dot(cut) - 0.61)
		v.y = maxf(v.y, -0.68 + 0.18 * v.z)
		v.x += 0.26 * v.y
		points[i] = tilt * (v * axes)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, indices.size(), 3):
		var tone := rng.randf_range(0.78, 1.0)
		surface.set_color(Color(tone, tone, tone))
		for j in [0, 2, 1]:
			surface.add_vertex(points[indices[i + j]])
	surface.generate_normals()
	var mesh := surface.commit()
	fragments[flat] = mesh
	return mesh

static func debris(parent: Node, pos: Vector3, color: Color, count: int = 14, power: float = 1.0, flat := false) -> void:
	var p := CPUParticles3D.new()
	p.amount = count
	# Ballistic flight lasts up to 2*v/g. Keep high bursts from disappearing
	# at their apex, and keep large fragments close to the impact.
	var speed := minf(8.0 * power, 15.0)
	p.lifetime = maxf(1.1, speed * 0.1 + 0.15)
	p.explosiveness = 1.0
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 65.0
	p.initial_velocity_min = speed * 0.375
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -20.0, 0)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.particle_flag_rotate_y = true
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = 0.48 * power
	p.scale_amount_max = 1.45 * power
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	p.material_override = mat
	p.mesh = stone_fragment(flat)
	fire_once(parent, pos, p, p.lifetime + 0.5)

# Where a rock lands or a boss slams: a dust ring and flying stone.
static func impact(parent: Node, pos: Vector3, power: float = 1.0, color: Color = Color(0.5, 0.44, 0.38)) -> void:
	dust(parent, pos + Vector3(0, 0.2, 0), power, color.lightened(0.15))
	debris(parent, pos + Vector3(0, 0.3, 0), color, int(10.0 * power) + 4, power)

# A ring of dust thrown outward across the ground, for a slam that hits a wide area (a boss
# erupting from the ground, a sweep, a stomp). Torn, lit wisps like dust() (not round puffs) that
# roll outward low along the ground and spread as they slow, with a lighter haze kicked up behind.
static func shockwave(parent: Node, pos: Vector3, radius: float, color: Color = Color(0.6, 0.52, 0.42)) -> void:
	var c0 := Color(color.r, color.g, color.b, 0.0)
	var c1 := Color(color.r, color.g, color.b, 0.6)
	var c2 := Color(color.r * 1.08, color.g * 1.08, color.b * 1.08, 0.0)
	# The rolling front: low, wide wisps pushed out from the middle.
	var p := make(int(clampf(radius * 6.0, 18.0, 70.0)), 1.7, 1.9, false, [c0, c1, c2], [0.45, 1.0, 1.7])
	(p.mesh as QuadMesh).size = Vector2(2.4, 1.5)
	(p.mesh as QuadMesh).material = wisp_material(Color(1, 1, 1, 1), 1.6, 0.06, 0.4, Vector2(0.15, 0.9))
	p.explosiveness = 0.95
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius * 0.7
	p.emission_ring_inner_radius = radius * 0.35
	p.emission_ring_height = 0.2
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.1
	p.radial_accel_min = 2.5
	p.radial_accel_max = 5.0
	p.damping_min = 1.2
	p.damping_max = 2.2
	p.gravity = Vector3(0, -0.2, 0)
	fire_once(parent, pos + Vector3(0, 0.45, 0), p, 2.4)
	# A thinner haze thrown higher from the middle, where the ground broke.
	var h := make(int(clampf(radius * 2.5, 8.0, 26.0)), 2.0, 1.6, false,
		[c0, Color(color.r, color.g, color.b, 0.35), c2], [0.4, 1.0, 1.8])
	(h.mesh as QuadMesh).material = wisp_material(Color(1, 1, 1, 1), 1.0, 0.05, 0.4, Vector2(0.15, 0.9))
	h.explosiveness = 0.8
	h.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	h.emission_sphere_radius = radius * 0.3
	h.direction = Vector3.UP
	h.spread = 40.0
	h.initial_velocity_min = 1.0
	h.initial_velocity_max = 3.0
	h.damping_min = 1.5
	h.damping_max = 2.5
	h.gravity = Vector3(0, 0.15, 0)
	fire_once(parent, pos + Vector3(0, 0.6, 0), h, 2.4)
	debris(parent, pos + Vector3(0, 0.3, 0), color.darkened(0.25), 16, 1.2)

# A quick puff where a creature is hit. Pale for most; pass the creature's blood or sap colour.
static func hit_puff(parent: Node, pos: Vector3, color: Color = Color(0.9, 0.85, 0.7)) -> void:
	var p := make(7, 0.5, 0.6, false, [Color(color.r, color.g, color.b, 0.0), Color(color.r, color.g, color.b, 0.5), Color(color.r, color.g, color.b, 0.0)], [0.6, 1.0, 1.4])
	(p.mesh as QuadMesh).material = wisp_material(Color(1, 1, 1, 1), 1.0, 0.05, 0.3, Vector2(0.15, 0.9))   # a wisp, not a glowing ball
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3.ZERO
	fire_once(parent, pos, p, 0.8)

# A bigger burst when something dies, with a few sparks.
static func death_puff(parent: Node, pos: Vector3, size: float = 1.0) -> void:
	dust(parent, pos, 0.8 * size, Color(0.6, 0.55, 0.45))
	var p := make(int(12.0 * size) + 4, 0.8, 0.22, true, [Color(1.0, 0.9, 0.5, 1.0), Color(1.0, 0.5, 0.15, 0.0)], [1.0, 0.0])
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0 * size
	p.gravity = Vector3(0, -6.0, 0)
	fire_once(parent, pos + Vector3(0, 0.3, 0), p, 1.2)

# Acid hitting the ground: a spatter of drops, then it fizzes.
static func acid_splash(parent: Node, pos: Vector3) -> void:
	var col := Color(0.86, 0.84, 0.52)
	# A little spatter of drops thrown off where the jet lands.
	var sp := CPUParticles3D.new()
	sp.amount = 12
	sp.lifetime = 0.5
	sp.local_coords = false
	sp.mesh = LiquidStream.drop_mesh(col, 0.04, 1.5)
	sp.particle_flag_align_y = true
	sp.color_ramp = ramp([Color(col.r, col.g, col.b, 0.75), Color(col.r, col.g, col.b, 0.0)])
	sp.explosiveness = 1.0
	sp.direction = Vector3.UP
	sp.spread = 65.0
	sp.initial_velocity_min = 1.5
	sp.initial_velocity_max = 4.0
	sp.gravity = Vector3(0, -9.8, 0)
	sp.scale_amount_min = 0.5
	sp.scale_amount_max = 1.6
	fire_once(parent, pos + Vector3(0, 0.05, 0), sp, 0.8)
	# It fizzes: tiny bubbles swell on the wet spot and pop.
	var fz := CPUParticles3D.new()
	fz.amount = 7
	fz.lifetime = 0.55
	fz.local_coords = false
	fz.mesh = LiquidStream.drop_mesh(Color(0.95, 0.94, 0.8), 0.035)
	fz.color_ramp = ramp([Color(0.95, 0.94, 0.8, 0.0), Color(0.95, 0.94, 0.8, 0.7), Color(0.95, 0.94, 0.8, 0.0)])
	fz.scale_amount_curve = curve([0.2, 1.0, 1.3, 0.0])
	fz.explosiveness = 0.5
	fz.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fz.emission_sphere_radius = 0.28
	fz.direction = Vector3.UP
	fz.spread = 20.0
	fz.initial_velocity_min = 0.05
	fz.initial_velocity_max = 0.25
	fz.gravity = Vector3.ZERO
	fire_once(parent, pos + Vector3(0, 0.03, 0), fz, 0.9)

# The Elder Centipede's acid glob bursting on the ground: a crown of thick drops flung up and out,
# a quick sickly puff, and a few bubbles where it hit.
static func poison_splash(parent: Node, pos: Vector3) -> void:
	var col := Color(0.46, 0.56, 0.14)
	var sp := CPUParticles3D.new()
	sp.amount = 30
	sp.lifetime = 0.75
	sp.local_coords = false
	sp.mesh = LiquidStream.drop_mesh(col, 0.07, 1.6)
	sp.particle_flag_align_y = true
	sp.color_ramp = ramp([Color(col.r, col.g, col.b, 0.9), Color(col.r, col.g, col.b, 0.7), Color(col.r, col.g, col.b, 0.0)])
	sp.explosiveness = 1.0
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.3
	sp.direction = Vector3.UP
	sp.spread = 70.0
	sp.initial_velocity_min = 2.5
	sp.initial_velocity_max = 6.5
	sp.gravity = Vector3(0, -16.0, 0)
	sp.scale_amount_min = 0.5
	sp.scale_amount_max = 1.8
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire_once(parent, pos + Vector3(0, 0.1, 0), sp, 1.0)
	var c := Color(0.62, 0.72, 0.3)
	var v := make(8, 1.2, 1.4, false, [Color(c.r, c.g, c.b, 0.0), Color(c.r, c.g, c.b, 0.3), Color(c.r, c.g, c.b, 0.0)], [0.4, 1.0, 1.7])
	(v.mesh as QuadMesh).material = wisp_material(Color(1, 1, 1, 1), 1.0, 0.06, 0.3, Vector2(0.15, 0.9))
	v.explosiveness = 0.9
	v.spread = 60.0
	v.direction = Vector3.UP
	v.initial_velocity_min = 0.6
	v.initial_velocity_max = 1.8
	v.damping_min = 1.5
	v.damping_max = 2.5
	v.gravity = Vector3(0, 0.2, 0)
	fire_once(parent, pos + Vector3(0, 0.4, 0), v, 1.6)

# A drop striking a pool: a hollow crown rises, falls outward into ripples, and rebounds in the middle.
static func acid_bomb_splash(parent: Node, pos: Vector3, radius: float) -> void:
	poison_splash(parent, pos)   # keep the airborne drops and lingering green vapour
	acid_bomb_heat(parent, pos, radius)
	var splash := Node3D.new()
	splash.name = "AcidSplash"
	splash.process_mode = Node.PROCESS_MODE_PAUSABLE
	parent.add_child(splash)
	splash.global_position = pos + Vector3(0, 0.06, 0)
	var liquid := StandardMaterial3D.new()
	liquid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	liquid.albedo_color = Color(0.52, 0.73, 0.19, 0.82)
	liquid.roughness = 0.1
	liquid.metallic_specular = 0.8
	liquid.emission_enabled = true
	liquid.emission = Color(0.3, 1.0, 0.035)
	liquid.emission_energy_multiplier = 0.45
	liquid.clearcoat_enabled = true
	liquid.clearcoat = 0.8
	liquid.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := ImmediateMesh.new()
	animate_acid_crown(0.0, mesh, radius)
	var crown := MeshInstance3D.new()
	crown.mesh = mesh
	crown.material_override = liquid
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crown.rotation.y = randf() * TAU
	splash.add_child(crown)
	var rise := splash.create_tween()
	rise.tween_method(animate_acid_crown.bind(mesh, radius), 0.0, 1.0, 0.65)
	var fade := splash.create_tween()
	fade.tween_interval(0.4)
	fade.tween_property(liquid, "albedo_color:a", 0.0, 0.28)
	var droplets := CPUParticles3D.new()
	droplets.amount = 24
	droplets.lifetime = 0.85
	droplets.mesh = LiquidStream.drop_mesh(Color.WHITE, 0.075, 1.4)
	droplets.particle_flag_align_y = true
	droplets.color_ramp = ramp([Color(0.6, 0.82, 0.24, 0.9), Color(0.6, 0.82, 0.24, 0.65), Color(0.6, 0.82, 0.24, 0.0)])
	droplets.emission_shape = CPUParticles3D.EMISSION_SHAPE_DIRECTED_POINTS
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in 12:
		var angle := TAU * float(i) / 12.0 + crown.rotation.y
		var outward := Vector3(cos(angle), 0, sin(angle))
		points.append(outward * radius * 0.27 + Vector3.UP * 1.2)
		normals.append((outward + Vector3.UP * 0.9).normalized())
	droplets.emission_points = points
	droplets.emission_normals = normals
	droplets.direction = Vector3.UP
	droplets.spread = 12.0
	droplets.explosiveness = 1.0
	droplets.initial_velocity_min = 2.2
	droplets.initial_velocity_max = 4.0
	droplets.gravity = Vector3(0, -11, 0)
	droplets.emitting = false
	splash.add_child(droplets)
	var shed := splash.create_tween()
	shed.tween_interval(0.17)
	shed.tween_callback(func():
		droplets.one_shot = true
		droplets.emitting = true)
	# The rebound jet follows the crown, rather than swelling into an explosion sphere.
	var jet := MeshInstance3D.new()
	var column := ImmediateMesh.new()
	var profile := PackedFloat32Array([0.38, 0.29, 0.21, 0.15, 0.11, 0.09, 0.12, 0.1, 0.0])
	for band in 8:
		column.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 33:
			var angle := TAU * float(i) / 32.0
			for row in [band, band + 1]:
				var y := float(row) / 8.0
				var slope := (profile[maxi(0, row - 1)] - profile[mini(8, row + 1)]) * 4.0
				column.surface_set_normal(Vector3(cos(angle), slope, sin(angle)).normalized())
				column.surface_add_vertex(Vector3(cos(angle) * profile[row] + sin(y * PI) * 0.06, y, sin(angle) * profile[row]))
		column.surface_end()
	jet.mesh = column
	jet.material_override = liquid.duplicate()
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var jet_root := Node3D.new()
	splash.add_child(jet_root)
	jet_root.add_child(jet)
	jet_root.scale = Vector3(0.5, 0.01, 0.5)
	var bead := MeshInstance3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.14
	drop.height = 0.32
	bead.mesh = drop
	bead.material_override = jet.material_override
	bead.visible = false
	splash.add_child(bead)
	var separation := splash.create_tween()
	separation.tween_interval(0.36)
	separation.tween_callback(bead.show)
	separation.tween_method(func(t: float):
		bead.position = Vector3(t * 0.35, 1.55 + 2.6 * t - 5.5 * t * t, 0)
		bead.scale = Vector3(1.0, 1.0 + absf(2.6 - 11.0 * t) * 0.07, 1.0),
		0.0, 0.65, 0.65)
	separation.tween_callback(bead.hide)
	var rebound := splash.create_tween()
	rebound.tween_interval(0.22)
	rebound.tween_property(jet_root, "scale", Vector3(0.8, 1.55, 0.8), 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	rebound.tween_property(jet_root, "scale", Vector3(1.3, 0.01, 1.3), 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	rebound.tween_callback(jet_root.hide)
	for i in 3:
		var ripple := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.99
		ring.outer_radius = 1.01
		ring.rings = 64
		ring.ring_segments = 8
		ripple.mesh = ring
		var ripple_mat := liquid.duplicate() as StandardMaterial3D
		ripple_mat.albedo_color = Color(0.68, 0.83, 0.36, 0.4 - float(i) * 0.08)
		ripple_mat.emission_energy_multiplier = 0.15
		ripple.material_override = ripple_mat
		ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ripple.position.y = float(i) * 0.012
		ripple.scale = Vector3(0.3, 0.5, 0.3)
		ripple.visible = false
		splash.add_child(ripple)
		var rings := splash.create_tween()
		rings.tween_interval(0.06 + float(i) * 0.16)
		rings.tween_callback(ripple.show)
		var reach := radius * (1.0 - float(i) * 0.09)
		rings.tween_property(ripple, "scale", Vector3(reach, 0.35, reach), 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		rings.parallel().tween_property(ripple_mat, "albedo_color:a", 0.0, 0.85)
	parent.get_tree().create_timer(1.4).timeout.connect(splash.queue_free)

static func animate_acid_crown(phase: float, mesh: ImmediateMesh, radius: float) -> void:
	mesh.clear_surfaces()
	var expansion := 1.0 - pow(1.0 - phase, 2.0)
	var base := 0.2 + radius * 0.37 * expansion
	var lift := sin(PI * pow(phase, 0.7)) * 1.35
	for band in 8:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 193:
			var angle := TAU * float(i) / 192.0
			var fingers := pow(0.5 + 0.5 * sin(angle * 12.0 + sin(angle * 3.0) * 0.5), 2.0)
			var uneven := 1.0 + sin(angle * 5.0 + phase * 4.0) * 0.08
			for row in [band, band + 1]:
				var t := float(row) / 8.0
				var flare := radius * (0.08 + phase * 0.16)
				var radial := base + flare * t * t
				var height := lift * (sin(t * PI * 0.6) + fingers * 0.32 * pow(t, 4.0)) * uneven
				# The rim turns outward and falls before the foot of the sheet settles.
				height -= phase * phase * 0.65 * pow(t, 5.0)
				var dr := maxf(0.01, 2.0 * flare * t)
				var dh := lift * (PI * 0.6 * cos(t * PI * 0.6) + fingers * 1.28 * pow(t, 3.0)) * uneven - phase * phase * 3.25 * pow(t, 4.0)
				mesh.surface_set_normal(Vector3(cos(angle) * dh, -dr, sin(angle) * dh).normalized())
				mesh.surface_add_vertex(Vector3(cos(angle) * radial, maxf(0.015, height), sin(angle) * radial))
		mesh.surface_end()

static func acid_bomb_heat(parent: Node, pos: Vector3, radius: float) -> void:
	var light := OmniLight3D.new()
	light.name = "AcidBlastLight"
	light.light_color = Color(0.45, 1.0, 0.08)
	light.light_energy = 2.2
	light.omni_range = radius * 1.4
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = pos + Vector3.UP
	var cooling := light.create_tween()
	cooling.tween_property(light, "light_energy", 0.4, 0.3)
	cooling.tween_property(light, "light_energy", 0.0, 1.4)
	cooling.tween_callback(light.queue_free)
	# A soft additive halo remains visible even when the player's graphics preset disables bloom.
	var halo := make(3, 0.5, radius * 0.85, true,
		[Color(0.35, 1.0, 0.03, 0.16), Color(0.25, 0.85, 0.02, 0.06), Color(0.2, 0.7, 0.0, 0.0)],
		[0.35, 1.0, 1.25])
	halo.name = "AcidBlastGlow"
	halo.explosiveness = 1.0
	halo.initial_velocity_min = 0.0
	halo.initial_velocity_max = 0.2
	halo.gravity = Vector3.ZERO
	fire_once(parent, pos + Vector3(0, 0.45, 0), halo, 0.9)
	# Unlike ground dust, hot steam must stay readable without a depth texture or nearby geometry.
	if acid_steam_shader == null:
		acid_steam_shader = Shader.new()
		acid_steam_shader.code = ACID_STEAM_SHADER
	if wisp_noise == null:
		wisp_material(Color.WHITE)
	var steam_material := ShaderMaterial.new()
	steam_material.shader = acid_steam_shader
	steam_material.set_shader_parameter("noise_tex", wisp_noise)
	var steam := make(22, 2.2, 1.8, false,
		[Color(0.55, 0.95, 0.25, 0.0), Color(0.7, 0.95, 0.5, 0.36),
		Color(0.82, 0.94, 0.72, 0.22), Color(0.87, 0.96, 0.82, 0.0)],
		[0.3, 0.8, 1.2, 1.6])
	steam.name = "AcidHotSteam"
	(steam.mesh as QuadMesh).material = steam_material
	steam.explosiveness = 0.6
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	steam.emission_sphere_radius = radius * 0.2
	steam.direction = Vector3.UP
	steam.spread = 22.0
	steam.initial_velocity_min = 0.9
	steam.initial_velocity_max = 1.8
	steam.gravity = Vector3(0, 0.4, 0)
	steam.damping_min = 0.3
	steam.damping_max = 0.65
	steam.angle_min = -180.0
	steam.angle_max = 180.0
	fire_once(parent, pos + Vector3(0, 0.55, 0), steam, 4.0)

# Water hitting something: a crown of drops flung up and out.
static func water_splash(parent: Node, pos: Vector3) -> void:
	var col := Color(0.75, 0.85, 0.95)
	var sp := CPUParticles3D.new()
	sp.amount = 18
	sp.lifetime = 0.6
	sp.local_coords = false
	sp.mesh = LiquidStream.drop_mesh(col, 0.045, 1.5)
	sp.particle_flag_align_y = true
	sp.color_ramp = ramp([Color(col.r, col.g, col.b, 0.7), Color(col.r, col.g, col.b, 0.55), Color(col.r, col.g, col.b, 0.0)])
	sp.explosiveness = 1.0
	sp.direction = Vector3.UP
	sp.spread = 55.0
	sp.initial_velocity_min = 2.2
	sp.initial_velocity_max = 5.0
	sp.gravity = Vector3(0, -11.0, 0)
	sp.scale_amount_min = 0.5
	sp.scale_amount_max = 1.7
	fire_once(parent, pos + Vector3(0, 0.05, 0), sp, 0.9)

# A wet patch where a jet keeps landing: darker ground (water), or a darker, faintly yellow etched spot (acid).
# It dries away over a few seconds.
static var wet_tex: Texture2D
static var wet_mats := {}
static func wet_spot(parent: Node, pos: Vector3, acid: bool, normal: Vector3 = Vector3.UP) -> void:
	if wet_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0.0))   # set both ends before adding the middle point (indices shift)
		g.add_point(0.5, Color(1, 1, 1, 0.8))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		wet_tex = t
	if not wet_mats.has(acid):
		var wm := StandardMaterial3D.new()
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wm.albedo_texture = wet_tex
		# Damp ground: darker and a little glossy. Acid leaves a faint yellow-brown etch.
		wm.albedo_color = Color(0.3, 0.27, 0.12, 0.5) if acid else Color(0.08, 0.09, 0.1, 0.42)
		wm.roughness = 1.0
		wm.metallic_specular = 0.0   # no shine: on a see-through surface it shows even where the patch has faded out
		wm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		wm.render_priority = -1
		wet_mats[acid] = wm
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	var r := randf_range(0.55, 0.85)
	pm.size = Vector2(r, r)
	mi.mesh = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = (wet_mats[acid] as StandardMaterial3D).duplicate()
	parent.add_child(mi)
	# Lie flat on whatever it landed on, a hair above it.
	var n := normal.normalized() if normal.length() > 0.01 else Vector3.UP
	var side := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	var basis := Basis(side, n, side.cross(n)).rotated(n, randf() * TAU)
	mi.global_transform = Transform3D(basis, pos + n * 0.015)
	var tw := mi.create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 2.5 if acid else 3.5)
	tw.tween_callback(mi.queue_free)

# The cloud of steam when a fire goes out.
static func steam(parent: Node, pos: Vector3) -> void:
	var p := make(18, 1.6, 1.3, false, [Color(0.9, 0.9, 0.9, 0.0), Color(0.9, 0.9, 0.9, 0.4), Color(0.9, 0.9, 0.9, 0.0)], [0.5, 1.0, 1.8])
	(p.mesh as QuadMesh).material = wisp_material(Color(1, 1, 1, 1), 1.0, 0.08, 0.3, Vector2(0.15, 0.9))   # torn wisps, not round puffs
	p.explosiveness = 0.6
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.5
	p.gravity = Vector3(0, 0.8, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	fire_once(parent, pos + Vector3(0, 0.4, 0), p, 2.2)

# ---------- Burnt ground ----------
static var ash_tex: Texture2D

static func ash_texture() -> Texture2D:
	if ash_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.035, 0.03, 0.025, 0.95))
		g.set_color(1, Color(0.04, 0.035, 0.03, 0.0))
		g.add_point(0.55, Color(0.045, 0.04, 0.032, 0.8))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 128
		t.height = 128
		ash_tex = t
	return ash_tex

# A dark scorch mark painted onto whatever ground is there (a decal follows slopes and holes).
# It lingers for `life` seconds, then fades.
static func ash(parent: Node, pos: Vector3, radius: float, life: float = 240.0) -> void:
	var d := Decal.new()
	d.texture_albedo = ash_texture()
	d.size = Vector3(radius * 2.0, 10.0, radius * 2.0)
	d.distance_fade_enabled = true
	d.distance_fade_begin = 90.0
	d.distance_fade_length = 30.0
	parent.add_child(d)
	d.global_position = pos
	d.rotation.y = randf() * TAU
	var tw := d.create_tween()
	tw.tween_interval(life)
	tw.tween_property(d, "modulate:a", 0.0, 40.0)
	tw.tween_callback(d.queue_free)
