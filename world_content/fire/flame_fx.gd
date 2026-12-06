class_name FlameFX
extends RefCounted

# Flames and smoke drawn by a shader rather than by soft round puffs, so a fire has real flame shapes: a white-hot
# core low down, yellow and orange tongues that lick upward and tear off at the tips, a deep red edge, and dark
# wisps of smoke above, lit orange from below where they leave the flames.
#
# A flame is a few upright cards that always turn to face the camera (only around the vertical axis). Each card
# runs its own swirling noise, pushed upward over time and twisted by a second noise, so the tongues rise, sway and
# split. Several cards side by side, each with its own seed, make a fire look full from every side.
#
#   var f := FlameFX.make(width, height, cards)   # a Node3D; put it where the fire's base is
#   FlameFX.set_power(f, 0..1)                    # how strongly it burns: low is a smouldering flicker
#
# The cards add their light to what is behind them (no sorting problems, and they glow in the bloom), and the
# smoke is drawn over them by its own cards.

const FLAME_SHADER := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform float seed = 0.0;
instance uniform float power = 1.0;
uniform float speed = 1.0;
uniform float brightness = 0.85;
uniform vec2 wind = vec2(0.12, 0.0);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	// Stand upright and turn to face the camera around the vertical axis, keeping the card's own size.
	vec2 sc = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 fwd = normalize(cross(right, vec3(0.0, 1.0, 0.0)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * sc.x, 0.0), vec4(0.0, sc.y, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float y = 1.0 - UV.y;            // 0 at the base, 1 at the top of the card
	float x = UV.x - 0.5;
	float t = TIME * speed;
	vec2 p = vec2(x * 2.6, y * 1.7) + vec2(seed * 7.3, 0.0);
	// The flame body is pushed upward and twisted by a slower noise, so the tongues swirl as they rise.
	vec2 q = vec2(fbm(p * 1.3 + vec2(0.0, -t * 0.9)), fbm(p * 1.3 + vec2(5.2, -t * 0.9)));
	float n = fbm(p * 2.1 + (q - 0.5) * 1.6 + vec2(0.0, -t * 2.3));
	float lean = (q.x - 0.5) * 0.42 * y + wind.x * y * y;
	float h = clamp(power, 0.05, 1.0);
	float yy = y / mix(0.35, 1.0, h);  // a weak fire is a short one
	float w = mix(0.5, 0.05, clamp(pow(yy, 1.1), 0.0, 1.0));
	float body = 1.0 - smoothstep(w * 0.15, w, abs(x - lean));
	float heat = body * (1.05 - yy * 0.75) + (n - 0.5) * 1.7 - yy * 0.1;
	heat *= smoothstep(0.0, 0.16, y) * smoothstep(0.5, 0.34, abs(x)) * (1.0 - smoothstep(0.72, 0.97, y));
	// Hot to cool: white-yellow core, yellow, orange, deep red edge.
	vec3 col = vec3(0.55, 0.06, 0.01);
	col = mix(col, vec3(1.0, 0.36, 0.04), smoothstep(0.18, 0.42, heat));
	col = mix(col, vec3(1.0, 0.72, 0.22), smoothstep(0.42, 0.7, heat));
	col = mix(col, vec3(1.0, 0.93, 0.7), smoothstep(0.8, 1.15, heat));
	float a = smoothstep(0.08, 0.42, heat);   // a wide soft edge, so the tongues look like glowing gas, not cut-outs
	// Fade out where the card meets the ground or a wall, so there is no hard line along its foot.
	float dz = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	a *= clamp((VERTEX.z - behind.z / behind.w) / 0.5, 0.0, 1.0);
	ALBEDO = col * brightness * mix(0.6, 1.0, h);
	ALPHA = a;   // added light is colour times this; on a see-through picture (item_icons.gd) it also builds up cover
}
"""

const SMOKE_SHADER := """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float seed = 0.0;
instance uniform float power = 1.0;
uniform float speed = 1.0;
uniform float thickness = 0.7;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	vec2 sc = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 fwd = normalize(cross(right, vec3(0.0, 1.0, 0.0)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * sc.x, 0.0), vec4(0.0, sc.y, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float y = 1.0 - UV.y;
	float x = UV.x - 0.5;
	float t = TIME * speed;
	vec2 p = vec2(x * 2.0, y * 1.4) + vec2(seed * 3.7, 0.0);
	vec2 q = vec2(fbm(p * 1.1 + vec2(0.0, -t * 0.35)), fbm(p * 1.1 + vec2(3.1, -t * 0.35)));
	float n = fbm(p * 1.8 + (q - 0.5) * 2.4 + vec2(0.0, -t * 0.8));
	// Wisps: thin curling bands of smoke that spread as they rise and fade out at the top.
	float lean = (q.x - 0.5) * 0.6 * y;
	float spread = mix(0.16, 0.46, y);
	float band = 1.0 - smoothstep(spread * 0.4, spread, abs(x - lean));
	float wisp = smoothstep(0.48, 0.68, n) * band;
	float a = wisp * smoothstep(0.0, 0.22, y) * (1.0 - smoothstep(0.6, 1.0, y)) * thickness * clamp(power, 0.0, 1.0);
	// Lit orange by the flames at the bottom, dark grey higher up.
	vec3 col = mix(vec3(0.2, 0.055, 0.012), vec3(0.018, 0.016, 0.015), smoothstep(0.05, 0.5, y));
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

static var _flame_mat: ShaderMaterial
static var _smoke_mat: ShaderMaterial
static var _quad: QuadMesh

static func flame_mat() -> ShaderMaterial:
	if _flame_mat == null:
		var sh := Shader.new()
		sh.code = FLAME_SHADER
		_flame_mat = ShaderMaterial.new()
		_flame_mat.shader = sh
	return _flame_mat

static func smoke_mat() -> ShaderMaterial:
	if _smoke_mat == null:
		var sh := Shader.new()
		sh.code = SMOKE_SHADER
		_smoke_mat = ShaderMaterial.new()
		_smoke_mat.shader = sh
	return _smoke_mat

static func quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(1, 1)
		_quad.center_offset = Vector3(0, 0.5, 0)   # the card stands on its base
	return _quad

# A fire's flames and smoke, `width` across and `height` tall, from `cards` flame cards spread over the width.
static func make(width: float, height: float, cards: int = 3, smoky: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "Flames"
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	if smoky:
		for i in 2:
			var s := MeshInstance3D.new()
			s.mesh = quad()
			s.material_override = smoke_mat()
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s.position = Vector3(rng.randf_range(-0.15, 0.15) * width, height * 0.35, rng.randf_range(-0.15, 0.15) * width)
			s.scale = Vector3(width * 1.5, height * 2.2, 1.0)
			s.set_instance_shader_parameter("seed", rng.randf() * 100.0)
			s.set_meta("base_h", height * 2.2)
			s.set_meta("smoke", true)
			root.add_child(s)
	for i in cards:
		var f := MeshInstance3D.new()
		f.mesh = quad()
		f.material_override = flame_mat()
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spread := 0.0 if cards == 1 else (float(i) / float(cards - 1) - 0.5)
		var a := rng.randf() * TAU
		f.position = Vector3(spread * width * 0.45 + cos(a) * width * 0.06, -0.12 * height, sin(a) * width * 0.08)   # the soft base sinks into the ground
		var hh := height * rng.randf_range(0.9, 1.15) * (1.0 - absf(spread) * 0.35)   # taller in the middle
		f.scale = Vector3(width * rng.randf_range(0.7, 0.9), hh, 1.0)
		f.set_instance_shader_parameter("seed", rng.randf() * 100.0)
		f.set_meta("base_h", hh)
		root.add_child(f)
	return root

# How strongly it burns, 0 to 1. The flames shrink and dim and the smoke thins as it dies down.
static func set_power(root: Node3D, p: float) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).set_instance_shader_parameter("power", p)
