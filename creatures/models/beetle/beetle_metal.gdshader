shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://creatures/models/sculpt/species.gdshaderinc"

// A negative index leaves the head and shield free of wing markings.
instance uniform int wing_case = -1;
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

uniform float metallic_amount : hint_range(0.0, 1.0) = 0.6;
uniform float roughness_amount : hint_range(0.0, 1.0) = 0.34;
uniform float clearcoat_amount : hint_range(0.0, 1.0) = 0.25;

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	vec3 pigment = species_colour(clamp(COLOR.rgb, 0.0, 1.0));
	METALLIC = metallic_amount;
	ROUGHNESS = roughness_amount;
	if (wing_case >= 0) {
		vec2 p = vec2(abs(local_pos.x), local_pos.z - 0.1);
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		float top = smoothstep(-0.1, 0.15, local_pos.y);
		float width = sqrt(max(0.04, 1.0 - p.y * p.y * 0.66));
		float across = p.x / width;
		// Small punctures follow the taper of each wing. Fade below pixel size.
		vec2 cell = vec2(across * 9.4, p.y * 13.0);
		float detail = 1.0 - smoothstep(0.18, 0.75, length(fwidth(cell)));
		float pits = (1.0 - smoothstep(0.06, 0.22, length(fract(cell) - 0.5))) * detail * top;
		pigment *= 1.0 - 0.24 * pits;
		ROUGHNESS += 0.18 * pits;
		if (wing_case == 0 || wing_case == 1) {
			vec3 flash = wing_case == 0 ? vec3(0.045, 0.65, 0.4) : vec3(0.15, 0.4, 0.85);
			pigment = mix(pigment, flash, rim * 0.8);
		} else if (wing_case == 2) {
			pigment *= vec3(1.28, 0.88, 0.78) * (1.0 - 0.4 * smoothstep(0.59, 0.87, across));
		} else if (wing_case == 3) {
			pigment *= vec3(0.65, 0.78, 1.18);
			ROUGHNESS = 0.21 + 0.14 * pits;
		} else if (wing_case == 4) {
			pigment *= 1.0 - 0.28 * pits;
			ROUGHNESS = 0.72;
			METALLIC = 0.08;
		} else if (wing_case == 5) {
			// Broken ivory crescents mirrored on the two wing cases.
			float hook = abs(p.y - 0.18 + 0.38 * smoothstep(0.31, 0.56, across));
			float band = max(hook - 0.055, abs(across - 0.52) - 0.27);
			float spots = min(length(p - vec2(0.44, -0.66)), length(p - vec2(0.34, 0.77))) - 0.09;
			float mark = 1.0 - smoothstep(-0.012, 0.012, min(spots, band));
			pigment = mix(pigment, vec3(0.97, 0.84, 0.56), mark * top);
		}
	}
	ALBEDO = srgb_to_linear(pigment);
	SPECULAR = 0.5;
	CLEARCOAT = wing_case == 4 ? 0.03 : clearcoat_amount;
	CLEARCOAT_ROUGHNESS = 0.5;
}
