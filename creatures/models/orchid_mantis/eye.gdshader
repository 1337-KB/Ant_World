shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://creatures/models/sculpt/species.gdshaderinc"

// A mantis's compound eye. The dark patch is the pseudopupil: the facets that point straight at you swallow the light,
// so it shows wherever the eye faces the viewer, and it seems to follow you round. The orchid mantis's eyes are tall
// cones, so on them it is a violet stripe running up the eye (stripe 1): only how far the eye turns toward you around its
// long axis counts, not how it tapers along it. The green mantis's round eyes show a small dark dot (stripe 0).

uniform vec3 pupil_color : source_color = vec3(0.22, 0.14, 0.44);
uniform float pupil_edge : hint_range(0.0, 1.0) = 0.955;   // how far round the eye the pseudopupil reaches (cosine)
uniform vec3 eye_axis = vec3(0.0, 1.0, 0.0);                  // the eyes' long axis, in the part's own space
uniform float stripe : hint_range(0.0, 1.0) = 1.0;            // 1: a stripe along the axis (tall eyes); 0: a round dot
uniform float world_scale = 1.0;

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	vec3 base = srgb_to_linear(species_colour(clamp(COLOR.rgb, 0.0, 1.0)));
	vec3 axis = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * eye_axis);
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	vec3 n_across = n - axis * dot(n, axis);
	vec3 v_across = v - axis * dot(v, axis);
	float seen = length(v_across);   // looking straight down the axis there is no stripe to see
	float across = dot(n_across / max(length(n_across), 1e-4), v_across / max(seen, 1e-4));
	// Round eyes (stripe 0): a dot wherever the eye faces you, from any side.
	float facing = mix(dot(n, v), across, stripe);
	float pupil = smoothstep(pupil_edge, mix(pupil_edge, 1.0, 0.7), facing) * mix(1.0, smoothstep(0.15, 0.4, seen), stripe);
	ALBEDO = mix(base, srgb_to_linear(pupil_color), pupil * 0.9);
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = 0.2;
	SPECULAR = 0.55;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.06;
	SSS_STRENGTH = 0.35;
	RIM = 0.25;
	RIM_TINT = 0.5;
}
