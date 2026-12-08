class_name MeadowGrass
extends RefCounted

# Short grass for the rolling hills of the plains. Every tuft is one flat card painted with a clump of blades,
# and the card always turns to face the camera (only around the vertical axis, so it never lies down). That is
# the same idea as the leaf cards on the trees: one cheap quad looks like a lot of blades. Far cards shrink away
# smoothly, and the ground shader (terrain_look.gd, meadow turf) supplies the carpet of green underneath them.
#
# content.gd calls add_cards() for each grass spot on the plains while a region is built, then build() once.

const CARDS_PER_SPOT := 10
const FADE_START := 40.0
const FADE_END := 65.0

static var mat: ShaderMaterial
static var quad: ArrayMesh

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://visuals/region_tint.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float fade_start = 40.0;
uniform float fade_end = 65.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);
varying float tip;
varying vec4 tint;
varying vec2 gxz;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	gxz = origin.xz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 to = cam - origin;
	float dist = length(to);
	to.y = 0.0;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to + vec3(0.0001, 0.0, 0.0)));   // the card turns to face you, staying upright
	float fade = 1.0 - smoothstep(fade_start, fade_end, dist);
	tip = 1.0 - UV.y;
	float gust = sin(dot(origin.xz, wind_dir) * 0.09 - TIME * 0.9) * 0.5 + 0.5;
	float bend = (0.1 + 0.22 * gust) * sin(TIME * 1.6 + origin.x * 0.6 + origin.z * 0.45) * tip * tip * sy;
	vec3 world = origin + right * VERTEX.x * sx * fade + vec3(0.0, 1.0, 0.0) * VERTEX.y * sy * fade + vec3(wind_dir.x, 0.0, wind_dir.y) * bend * fade;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	tint = COLOR;
}

void fragment() {
	vec4 t = texture(tex, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALBEDO = rt_ground(t.rgb * tint.rgb, gxz);
	ROUGHNESS = 0.9;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);   // lit like the ground, so the cards blend into it
	BACKLIGHT = ALBEDO * 0.25;
}
"""

# One tuft painted once: about eighteen tapering, slightly curved blades, dark at the root and bright at the tip.
static func make_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9091
	var n := 128
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.42, 0.08, 0.0))   # clear texels keep a green colour, so the soft edges never darken to black
	for b in 18:
		var x0 := rng.randf_range(10.0, float(n) - 10.0)
		var tip_y := rng.randf_range(0.45, 1.0) * float(n - 4)
		var lean := rng.randf_range(-26.0, 26.0)
		var bright := rng.randf_range(0.85, 1.15)
		var steps := int(tip_y)
		for y in steps:
			var t := float(y) / tip_y
			var x := x0 + lean * t * t
			var half := lerpf(3.2, 0.35, t)
			var col := Color(0.10, 0.27, 0.04).lerp(Color(0.46, 0.64, 0.17), pow(t, 0.8))
			col = Color(col.r * bright, col.g * bright, col.b * bright, 1.0)
			for px in range(int(floor(x - half)), int(ceil(x + half)) + 1):
				if px >= 0 and px < n and absf(float(px) + 0.5 - x) <= half:
					img.set_pixel(px, n - 1 - y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func setup() -> void:
	if mat != null:
		return
	var shader := Shader.new()
	shader.code = SHADER
	mat = ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tex", make_texture())
	mat.set_shader_parameter("fade_start", FADE_START)
	mat.set_shader_parameter("fade_end", FADE_END)
	# A unit card: one wide, one tall, standing on its bottom edge.
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	quad = ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

# Scatters a few tufts around one grass spot. `buckets` is the job's "meadow" dictionary: region key -> lists.
static func add_cards(buckets: Dictionary, m: Main, cx: float, cz: float, rng: RandomNumberGenerator) -> void:
	for i in CARDS_PER_SPOT:
		var x := cx + rng.randf_range(-3.2, 3.2)
		var z := cz + rng.randf_range(-3.2, 3.2)
		var k := m.terrain.surface_kind(x, z)
		if k != Blocks.MEADOW and k != Blocks.GRASS:
			continue
		var width := rng.randf_range(0.8, 1.3)
		var height := rng.randf_range(0.7, 1.05)   # short grass, plus the part sunk below ground (see below)
		var base := Vector3(x, m.terrain.ground_height(x, z) - 0.3, z)   # sunk: the drawn ground is a little lower or higher than the exact height, and a card that sits too high floats in bands along the slope
		var key := m.stream.region_key(x, z)
		if not buckets.has(key):
			buckets[key] = {"xf": [], "pos": [], "tint": []}
		buckets[key]["xf"].append(Transform3D(Basis.from_scale(Vector3(width, height, 1.0)), base))
		buckets[key]["pos"].append(base)
		var br := rng.randf_range(0.85, 1.12)
		buckets[key]["tint"].append(Color(br, br * rng.randf_range(0.97, 1.05), br * 0.95, 1.0))

# Turns the collected tufts into one MultiMesh per region.
static func build(buckets: Dictionary, m: Main) -> void:
	if buckets.is_empty():
		return
	setup()
	for key in buckets:
		var xforms: Array = buckets[key]["xf"]
		var positions: Array = buckets[key]["pos"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
			mm.set_instance_color(i, buckets[key]["tint"][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 3.0
		m.stream.region_node(key).add_child(mmi)
		var hidden := []
		hidden.resize(positions.size())
		hidden.fill(0)
		m.stream.decor_sets.append({"mm": mm, "pos": positions, "hidden": hidden, "rect": m.stream.region_rect(key)})
		m.content.recheck_dug_decor(m.stream.decor_sets[m.stream.decor_sets.size() - 1])
