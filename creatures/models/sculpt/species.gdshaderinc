// A species' colour change (creature_kinds.gd recolour), worked out here from the painted vertex colours instead of
// rewriting the mesh, so a new species costs nothing to make and keeps its distance detail levels. Coloured parts turn
// round the colour wheel (or all take one hue) and get paler, darker, duller or richer; greys, blacks and whites only
// get lighter or darker. Off (the kind's own colours) unless species_on is set.

uniform bool species_on = false;
uniform float species_hue = 0.0;              // added round the wheel (0 to 1)
uniform float species_to_hue = -1.0;          // 0 to 1: every coloured part takes this hue instead
uniform float species_sat = 1.0;
uniform float species_val = 1.0;
uniform vec2 species_band = vec2(-1.0, 2.0);  // only hues in this range change (x below 0: every hue)

vec3 species_rgb_to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 species_hsv_to_rgb(vec3 c) {
	vec4 k = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + k.xyz) * 6.0 - k.www);
	return c.z * mix(k.xxx, clamp(p - k.xxx, 0.0, 1.0), c.y);
}

// `c` is a painted vertex colour as stored (sRGB), before it is turned into linear light.
vec3 species_colour(vec3 c) {
	if (!species_on) {
		return c;
	}
	vec3 hsv = species_rgb_to_hsv(c);
	float colourful = clamp(hsv.y * 1.8, 0.0, 1.0);
	float k = 1.0;
	if (species_band.x >= 0.0) {
		k = smoothstep(species_band.x - 0.04, species_band.x, hsv.x) * (1.0 - smoothstep(species_band.y, species_band.y + 0.04, hsv.x)) * colourful;
		if (k <= 0.0) {
			return c;
		}
	}
	float h = hsv.x;
	if (species_to_hue >= 0.0) {
		h = fract(h + (mod(species_to_hue - h + 0.5, 1.0) - 0.5) * colourful * k);   // the short way round
	} else {
		h = fract(h + species_hue * colourful * k);
	}
	float s = clamp(hsv.y * mix(1.0, species_sat, k), 0.0, 1.0);
	float v = clamp(hsv.z * mix(1.0, species_val, k), 0.0, 1.0);
	return species_hsv_to_rgb(vec3(h, s, v));
}
