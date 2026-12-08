class_name WorldBar
extends MeshInstance3D

# A health bar that floats in the world, over a creature you hurt or over the queen. No numbers: the bar says it.
#
# A slim rounded bar, always facing you and drawn over everything. Under it a dark backing; the fill changes
# colour as the health drops; when it takes a hit, the part it lost stays as a pale strip for a moment and then
# drains away, so you can see how big the hit was.
#
# Two looks:
#   "creature"  green, through yellow, to red
#   "queen"     a warm amber, a little thicker, split into five segments, with a fine gold rim

const SHADER := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, blend_mix, shadows_disabled;

uniform float value = 1.0;      // health, 0..1
uniform float trail = 1.0;      // the pale strip of what was just lost, 0..1
uniform float aspect = 7.0;     // width over height of the bar
uniform float segments = 0.0;   // ticks dividing the bar (0 for none)
uniform vec4 fill_hi : source_color = vec4(0.45, 0.85, 0.35, 1.0);   // the fill when full...
uniform vec4 fill_lo : source_color = vec4(0.9, 0.22, 0.15, 1.0);    // ...and when nearly empty
uniform vec4 rim : source_color = vec4(0.0, 0.0, 0.0, 0.85);
uniform float fade = 1.0;

void vertex() {
	// Always face the camera, and keep a steady size on screen out to middle distance.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

// Signed distance to a rounded box (the pill).
float pill(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	vec2 hs = vec2(aspect * 0.5, 0.5);
	float px = fwidth(p.x) * 1.2;
	float outer = pill(p, hs, 0.5);
	if (outer > px) {
		discard;
	}
	float edge = 0.16;   // rim thickness, in bar heights
	float inner = pill(p, hs - vec2(edge), 0.5 - edge);
	float x = UV.x;      // 0..1 along the bar
	float v = clamp(value, 0.0, 1.0);
	vec3 col = vec3(0.06, 0.055, 0.05);   // the dark backing
	float a = 0.62;
	// The pale strip of what was just lost.
	if (x <= trail && x > v) {
		col = vec3(0.92, 0.86, 0.7);
		a = 0.9;
	}
	// The fill, with a soft light along its top and a little shade along its foot, so it reads as rounded.
	if (x <= v) {
		vec3 f = mix(fill_lo.rgb, fill_hi.rgb, smoothstep(0.15, 0.75, v));
		float y = UV.y;
		f *= mix(1.18, 0.78, y);
		f += vec3(0.12) * smoothstep(0.38, 0.0, abs(y - 0.25));
		col = f;
		a = 1.0;
	}
	// Segment ticks.
	if (segments > 0.5) {
		float s = fract(x * segments);
		float t = min(s, 1.0 - s) * aspect / segments;
		col = mix(col * 0.45, col, smoothstep(0.03, 0.07, t));
	}
	// The rim.
	float in_k = 1.0 - smoothstep(-px, px, inner);
	col = mix(rim.rgb, col, in_k);
	a = mix(rim.a, a, in_k);
	a *= 1.0 - smoothstep(-px, px, outer);
	ALBEDO = col;
	ALPHA = a * fade;
}
"""

static var shader: Shader

const HOLD := 0.6             # seconds the pale strip waits before it drains...
const DRAIN := 0.7            # ...and how fast it drains (bar lengths a second)

var mat := ShaderMaterial.new()
var shown := 1.0
var trail_v := 1.0
var hold_t := 0.0

# width and height in world units at the creature's own scale.
func setup(kind: String, width: float, height: float) -> void:
	if shader == null:
		shader = Shader.new()
		shader.code = SHADER
	mat.shader = shader
	var q := QuadMesh.new()
	q.size = Vector2(width, height)
	mesh = q
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.set_shader_parameter("aspect", width / height)
	if kind == "queen":
		mat.set_shader_parameter("segments", 5.0)
		mat.set_shader_parameter("fill_hi", Color(0.95, 0.68, 0.22))
		mat.set_shader_parameter("fill_lo", Color(0.85, 0.24, 0.12))
		mat.set_shader_parameter("rim", Color(0.32, 0.22, 0.08, 0.95))
	else:
		mat.set_shader_parameter("segments", 0.0)
		mat.set_shader_parameter("fill_hi", Color(0.5, 0.82, 0.32))
		mat.set_shader_parameter("fill_lo", Color(0.88, 0.2, 0.14))
	sorting_offset = 10.0

func set_value(frac: float) -> void:
	frac = clampf(frac, 0.0, 1.0)
	if frac < shown:
		hold_t = HOLD   # a hit: the lost part waits as a pale strip
		trail_v = maxf(trail_v, shown)
	else:
		trail_v = frac  # healing: no strip
	shown = frac
	mat.set_shader_parameter("value", shown)
	mat.set_shader_parameter("trail", trail_v)

func set_fade(f: float) -> void:
	mat.set_shader_parameter("fade", f)

func _process(delta: float) -> void:
	if trail_v > shown:
		hold_t -= delta
		if hold_t <= 0.0:
			trail_v = maxf(shown, trail_v - DRAIN * delta)
			mat.set_shader_parameter("trail", trail_v)
