shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://creatures/models/sculpt/species.gdshaderinc"

// The orchid mantis's cuticle: pearly, waxy and a little translucent. Light soaks into it (subsurface scattering) and
// shines pink through its thin parts, the leg petals and the edges of the abdomen. Colour and ambient occlusion come
// from the vertex colours baked by sculpt.gd (colour in sRGB, occlusion in alpha). A fine wrinkled grain is bumped in
// from a height map projected from three sides in the part's own space, so it stays put on the animal.

uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float specular_level : hint_range(0.0, 1.0) = 0.35;
uniform float sss_strength : hint_range(0.0, 1.0) = 0.5;
uniform vec3 transmit_color : source_color = vec3(1.0, 0.62, 0.74);
uniform float transmit_depth = 0.06;       // world units: set from the animal's size
uniform float transmit_boost : hint_range(0.0, 1.0) = 0.35;
uniform float sheen : hint_range(0.0, 1.0) = 0.3;
uniform float pearl : hint_range(0.0, 1.0) = 0.12;
uniform float clearcoat_amount : hint_range(0.0, 1.0) = 0.25;
// Light scattered inside the waxy cuticle glows back out even on the shaded side, so the animal never turns flat grey.
uniform float inner_light : hint_range(0.0, 0.5) = 0.08;
uniform sampler2D micro : filter_linear_mipmap, repeat_enable;
uniform float micro_scale = 11.0;
uniform float micro_strength = 0.6;
uniform float world_scale = 1.0;
uniform vec3 tint : source_color = vec3(1.0);

varying vec3 obj_pos;
varying vec3 obj_nrm;

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
}

void fragment() {
	vec3 base = srgb_to_linear(species_colour(clamp(COLOR.rgb, 0.0, 1.0))) * tint;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// Pearl: a faint shift toward pink and lilac where the surface turns away from you.
	base = mix(base, base * vec3(1.03, 0.93, 1.07), pow(1.0 - facing, 3.0) * pearl);
	ALBEDO = base;
	EMISSION = base * mix(vec3(1.0), transmit_color, 0.5) * inner_light * COLOR.a;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = roughness;
	SPECULAR = specular_level;
	SSS_STRENGTH = sss_strength;
	SSS_TRANSMITTANCE_COLOR = vec4(transmit_color, 1.0);
	SSS_TRANSMITTANCE_DEPTH = transmit_depth;
	SSS_TRANSMITTANCE_BOOST = transmit_boost;
	RIM = sheen;
	RIM_TINT = 0.6;
	CLEARCOAT = clearcoat_amount;
	CLEARCOAT_ROUGHNESS = 0.28;
	// The grain: a bump from the height map, without tangents (Mikkelsen's surface gradient).
	vec3 w = pow(abs(obj_nrm), vec3(4.0));
	w /= (w.x + w.y + w.z + 1e-5);
	float h = texture(micro, obj_pos.zy * micro_scale).r * w.x + texture(micro, obj_pos.xz * micro_scale).r * w.y
		+ texture(micro, obj_pos.xy * micro_scale).r * w.z;
	h *= micro_strength * 0.0025 * world_scale;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad);
}
