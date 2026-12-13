shader_type spatial;
render_mode cull_back, depth_draw_always, diffuse_burley, specular_schlick_ggx;

// The skin the orchid mantis sheds when it molts (orchid_mantis_model.gd shed_skin()): the nymph's own body, emptied
// into a dry, papery husk. It is see-through where you look straight at it and denser at its edges, faded to straw with
// amber at the joints, and the thorax and neck are split open along the back where the adult climbed out.

uniform vec3 straw : source_color = vec3(0.93, 0.86, 0.72);
uniform vec3 amber : source_color = vec3(0.78, 0.55, 0.3);
uniform float split = 0.0;          // 1 on the parts torn open along the back
uniform float split_width = 0.03;   // half-width of the tear, in the sculpt's units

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
	if (split > 0.5 && obj_nrm.y > 0.35) {
		float wobble = sin(obj_pos.z * 160.0) * 0.003 + sin(obj_pos.z * 410.0) * 0.0015;   // a ragged tear
		if (abs(obj_pos.x + wobble) < split_width) {
			discard;
		}
	}
	vec3 own = srgb_to_linear(clamp(COLOR.rgb, 0.0, 1.0));
	float grey = dot(own, vec3(0.3, 0.59, 0.11));
	vec3 c = mix(vec3(grey), own, 0.3) * straw;
	c = mix(c, amber, (1.0 - COLOR.a) * 0.6);     // darker where the body was creased (its baked occlusion)
	float facing = abs(dot(NORMAL, VIEW));
	ALBEDO = c;
	ALPHA = mix(0.88, 0.32, facing);
	ROUGHNESS = 0.55;
	SPECULAR = 0.45;
	RIM = 0.3;
	RIM_TINT = 0.6;
	BACKLIGHT = c * 0.5;
}
