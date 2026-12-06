class_name Waterfall
extends Node3D

# The water pouring over a river's step down (a "dip", see terrain/streams.gd): a curved sheet of
# falling water across the channel, white foam where it lands and a little drifting spray.
# Placed at the lip, facing downstream (+Z of this node is downstream).

var width := 5.0     # half-width of the channel at the lip
var drop := 3.0      # height from the upper water to the lower water

static var shader: Shader

func _ready() -> void:
	if shader == null:
		shader = Shader.new()
		shader.code = SHEET_SHADER
	var mi := MeshInstance3D.new()
	mi.mesh = sheet_mesh()
	var sm := ShaderMaterial.new()
	sm.shader = shader
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	add_child(mi)
	add_child(foam())

func throw() -> float:
	return 0.9 * sqrt(drop) + 0.4   # how far out the water lands from the lip

func sheet_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const NX := 14
	const NY := 10
	var grid: Array = []
	for j in NY + 1:
		var t := float(j) / NY                 # 0 at the lip, 1 at the bottom
		var row: Array = []
		for i in NX + 1:
			var a := float(i) / NX
			var x := (a * 2.0 - 1.0) * (width + 0.2)
			var bow := 0.25 * (1.0 - pow(a * 2.0 - 1.0, 2.0))   # the middle shoots out a little further
			var z := (throw() + bow) * sqrt(t) + 0.05
			var y := -t * (drop + 0.5) + 0.04
			row.append([Vector3(x, y, z), Vector2(a * width * 0.5, t * drop * 0.6)])
		grid.append(row)
	for j in NY:
		for i in NX:
			var q := [grid[j][i], grid[j + 1][i], grid[j + 1][i + 1], grid[j][i + 1]]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_uv(q[k][1])
				st.add_vertex(q[k][0])
	st.generate_normals()
	return st.commit()

func foam() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = int(clampf(width * 8.0, 24.0, 80.0))
	p.lifetime = 1.4
	p.position = Vector3(0, -drop + 0.1, throw())
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(width, 0.1, 0.5)
	p.direction = Vector3(0, 1, 0.6)
	p.spread = 35.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0, -3.5, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.95, 0.98, 1.0, 0.55)
	m.albedo_texture = soft_dot()
	q.material = m
	p.mesh = q
	p.visibility_range_end = 160.0
	return p

static var dot_tex: ImageTexture
static func soft_dot() -> ImageTexture:
	if dot_tex != null:
		return dot_tex
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 1.5))
	dot_tex = ImageTexture.create_from_image(img)
	return dot_tex

const SHEET_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * 1.8;
	// Long streaks rushing down, broken up by a second, faster layer.
	float s1 = noise(vec2(uv.x * 7.0, uv.y * 1.2 - t));
	float s2 = noise(vec2(uv.x * 15.0 + 3.0, uv.y * 2.5 - t * 1.6));
	float streak = smoothstep(0.35, 0.9, s1 * 0.6 + s2 * 0.5);
	float fall = clamp(UV.y / 1.8, 0.0, 1.0);
	vec3 deep = vec3(0.30, 0.52, 0.62);
	vec3 white = vec3(0.92, 0.96, 1.0);
	ALBEDO = mix(deep, white, clamp(streak * 0.8 + fall * 0.5, 0.0, 1.0));
	ROUGHNESS = 0.15;
	ALPHA = clamp(0.45 + streak * 0.45 + fall * 0.2, 0.0, 0.92);
}
"""
