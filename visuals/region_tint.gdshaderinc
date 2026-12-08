// Regional colour (included by the ground, grass, plant and leaf shaders).
// Slow drifts across the land: stretches of deep lush green, stretches of drier, golden ground, and here and
// there a run of woods where some trees have turned yellow, orange or red. Worked out from a few long waves,
// the same in every shader, so ground, grass, plants and trees always agree. Around the spawn it is off, out to
// about 700 units it is faint, and from about 1800 it is full. It sits on top of each woodland's own look.

const vec2 RT_START = vec2(8.0, 8.0);   // Main.STORAGE_XZ

float rt_amount(vec2 p) {
	float d = length(p - RT_START);
	return smoothstep(180.0, 700.0, d) * 0.5 + smoothstep(1300.0, 1800.0, d) * 0.5;
}

// Smooth value noise, for the slow drifts below.
float rt_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float rt_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rt_hash(i), rt_hash(i + vec2(1.0, 0.0)), f.x), mix(rt_hash(i + vec2(0.0, 1.0)), rt_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// x: lush (+) or dry (-), y: how autumnal, both about -1 to 1. Patches a few hundred to a thousand units across.
vec2 rt_field(vec2 p) {
	vec2 q = p / 900.0;
	float a = rt_noise(q + vec2(3.7, 1.9)) * 0.65 + rt_noise(q * 2.3 + vec2(-5.1, 8.3)) * 0.35;
	float b = rt_noise(q * 0.8 + vec2(11.3, -4.2)) * 0.7 + rt_noise(q * 2.1 + vec2(2.9, 6.6)) * 0.3;
	return vec2(a, b) * 2.0 - 1.0;
}

// How green a colour is: only green growth shifts, so flowers, bark and soil keep their colours.
float rt_green(vec3 c) {
	return clamp((c.g - max(c.r, c.b)) * 10.0, 0.0, 1.0);
}

// Turf and grass blades.
vec3 rt_ground(vec3 col, vec2 p) {
	float amt = rt_amount(p);
	if (amt <= 0.0) {
		return col;
	}
	vec2 f = rt_field(p);
	float lush = smoothstep(0.1, 0.8, f.x) * amt;
	float dry = smoothstep(0.1, 0.8, -f.x) * amt;
	col *= mix(vec3(1.0), vec3(0.8, 0.95, 0.76), lush);                        // deeper, bluer green
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(l) * vec3(1.32, 1.12, 0.62), dry * 0.55);                // toward straw
	return col;
}

// Leaves of trees and bushes: the same drift, a little weaker, and where the woods turn, some plants
// (picked by where they stand) go yellow, orange or red. can_turn 0 for evergreens.
vec3 rt_leaf(vec3 col, vec2 p, vec2 plant, float can_turn) {
	float amt = rt_amount(p);
	if (amt <= 0.0) {
		return col;
	}
	float g = rt_green(col);
	vec3 shifted = rt_ground(col, p);
	col = mix(col, mix(col, shifted, 0.7), g);
	vec2 f = rt_field(plant);
	float turn = smoothstep(0.3, 0.75, f.y) * amt * can_turn;
	float h = fract(sin(dot(floor(plant * 0.5), vec2(12.9898, 78.233))) * 43758.5453);
	if (turn > 0.0 && h > 0.3) {
		float l = dot(col, vec3(0.3, 0.59, 0.11));
		vec3 autumn = h > 0.75 ? vec3(l * 1.9, l * 0.62, l * 0.32) : (h > 0.52 ? vec3(l * 2.0, l * 1.05, l * 0.28) : vec3(l * 1.75, l * 1.55, l * 0.35));
		col = mix(col, autumn, turn * g * smoothstep(0.3, 0.6, h + 0.2));
	}
	return col;
}
