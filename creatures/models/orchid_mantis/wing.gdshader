shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// The adult orchid mantis's wings (orchid_mantis_model.gd builds the meshes). Thin, pearly membranes that light shines
// through, with their veins drawn here rather than modelled.
//   forewing  UV: x along the wing from the hinge to the tip, y across it from the leading edge. A long, leathery blade:
//             cream with a green blush at the hinge, pink toward the back edge, a rust spot partway along the front
//             edge and a rust tip, crossed by long veins and fine cross-veins.
//   hindwing  UV: x the angle round the fan from its leading edge, y out from the hinge; UV2.x is the distance out. A broad
//             fan that pleats shut under the forewing ("open" per wing, 0 to 1): pale pink deepening to rose at the rim,
//             with veins running out like the ribs of a fan.

uniform float fan = 0.0;                 // 1 for a hindwing
uniform float fan_angle = 1.9;           // radians the hindwing spans when fully open
uniform vec3 cream : source_color = vec3(0.96, 0.94, 0.88);
uniform vec3 blush : source_color = vec3(0.97, 0.74, 0.8);
uniform vec3 green : source_color = vec3(0.84, 0.9, 0.7);
uniform vec3 rust : source_color = vec3(0.74, 0.45, 0.26);
uniform float see_through : hint_range(0.0, 1.0) = 0.6;
instance uniform float open = 1.0;

varying vec2 wing_uv;

// A soft line every 1/count along x, width as a share of the gap.
float lines(float x, float count, float width) {
	float d = abs(fract(x * count) - 0.5) * 2.0;
	float aa = fwidth(x * count) * 2.0;
	return smoothstep(1.0 - width - aa, 1.0 - width * 0.3, d);
}

void vertex() {
	wing_uv = UV;
	if (fan > 0.5) {
		// Folded, the fan closes up into pleats; open, it spreads flat with a faint ripple.
		float a = UV.x * fan_angle * mix(0.05, 1.0, open);
		float r = UV2.x;
		float pleat = sin(UV.x * 3.14159 * 14.0) * r * mix(0.045, 0.006, open);
		VERTEX = vec3(-sin(a) * r, pleat, cos(a) * r);
		float slope = cos(UV.x * 3.14159 * 14.0) * mix(0.6, 0.08, open);
		vec3 across = vec3(-cos(a), 0.0, -sin(a));
		NORMAL = normalize(vec3(0.0, 1.0, 0.0) - across * slope);
	}
}

void fragment() {
	vec3 c;
	float veins;
	if (fan > 0.5) {
		float around = wing_uv.x;
		float outward = wing_uv.y;
		c = mix(cream, blush, smoothstep(0.25, 1.0, outward) * 0.75);
		c = mix(c, rust, smoothstep(0.82, 0.97, outward) * (1.0 - smoothstep(0.0, 0.22, around)) * 0.7);   // the rusty apex
		veins = lines(around, 14.0, 0.12) * smoothstep(0.08, 0.2, outward);
		veins = max(veins, lines(outward, 9.0, 0.06) * 0.35);
	} else {
		float along = wing_uv.x;
		float across = wing_uv.y + 0.04 * sin(along * 5.0);
		c = mix(cream, green, (1.0 - smoothstep(0.0, 0.2, along)) * 0.6);
		c = mix(c, blush, smoothstep(0.55, 1.0, wing_uv.y) * 0.4);
		vec2 spot = vec2((along - 0.56) / 0.07, (wing_uv.y - 0.2) / 0.16);
		c = mix(c, rust, (1.0 - smoothstep(0.6, 1.0, length(spot))) * 0.75);
		c = mix(c, rust, smoothstep(0.9, 1.0, along) * 0.6);
		veins = lines(across, 7.0, 0.1) * smoothstep(0.02, 0.08, along);
		veins = max(veins, lines(along, 46.0, 0.08) * 0.3 * smoothstep(0.1, 0.25, wing_uv.y));
	}
	c *= 1.0 - 0.16 * veins;
	ALBEDO = c;
	ROUGHNESS = 0.36;
	SPECULAR = 0.35;
	RIM = 0.25;
	RIM_TINT = 0.5;
	CLEARCOAT = 0.25;
	CLEARCOAT_ROUGHNESS = 0.3;
	// Light coming through from the far side, a little rosier, and dimmed by the veins.
	BACKLIGHT = c * vec3(1.0, 0.86, 0.9) * see_through * (1.0 - 0.5 * veins);
	EMISSION = c * 0.05;
}
