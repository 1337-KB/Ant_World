shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://creatures/models/sculpt/species.gdshaderinc"

// The ground beetle's polished shell, head and shield (beetle_model.gd): the sculpt's painted colours, with a species'
// colour change, under a metallic sheen and a thin clear coat. The same look the plain metal material gave.

uniform float metallic_amount : hint_range(0.0, 1.0) = 0.6;
uniform float roughness_amount : hint_range(0.0, 1.0) = 0.34;
uniform float clearcoat_amount : hint_range(0.0, 1.0) = 0.25;

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	ALBEDO = srgb_to_linear(species_colour(clamp(COLOR.rgb, 0.0, 1.0)));
	METALLIC = metallic_amount;
	ROUGHNESS = roughness_amount;
	SPECULAR = 0.5;
	CLEARCOAT = clearcoat_amount;
	CLEARCOAT_ROUGHNESS = 0.5;
}
