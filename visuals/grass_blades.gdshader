shader_type spatial;
render_mode cull_disabled;

// Grass blades that stand still, each a little different from its neighbours, and lean away from you as you pass
// through them.
global uniform vec3 ant_pos;
global uniform vec3 ant_fwd;
const float BODY_BACK = 0.6;    // how far your body reaches behind and ahead of your middle
const float BODY_FRONT = 0.7;
const float PRESS_NEAR = 0.3;   // blades rooted this close to your body lie nearly flat...
const float PRESS_FAR = 0.9;    // ...easing back up by this far out
const float PRESS_ANGLE = 1.05; // how far over (radians) a fully pressed blade lies
uniform float fade_start = 50.0;
uniform float fade_end = 78.0;
varying float tip;
varying float rnd;
varying vec2 kind;   // x: dry (golden savanna grass), y: dark (swamp)
varying float dist;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	tip = UV.y;
	kind = COLOR.rg;
	vec3 origin = MODEL_MATRIX[3].xyz;
	dist = length(origin - INV_VIEW_MATRIX[3].xyz);
	rnd = hash21(origin.xz * 0.7);
	VERTEX.x *= mix(0.65, 1.35, hash21(origin.xz * 1.9 + 3.0));   // some blades are slimmer than others

	// Blades rooted under or right beside your body are pressed flat, out from under you, so none pokes
	// through you; blades a little further off lean away as you pass. Neither happens when you are well
	// above them (up a tree) or below them (in a tunnel).
	mat3 M = mat3(MODEL_MATRIX);
	vec3 s2 = vec3(dot(M[0], M[0]), dot(M[1], M[1]), dot(M[2], M[2]));
	vec3 w = M * VERTEX;   // this point of the blade, from its root, in world space
	float level = (1.0 - smoothstep(1.5, 4.0, ant_pos.y - origin.y)) * (1.0 - smoothstep(0.8, 2.0, origin.y - ant_pos.y));
	// The nearest point of your body: a short line from your tail to your head.
	vec2 fwd = length(ant_fwd.xz) > 0.01 ? normalize(ant_fwd.xz) : vec2(0.0, -1.0);
	vec2 rel = origin.xz - ant_pos.xz;
	float along = clamp(dot(rel, fwd), -BODY_BACK, BODY_FRONT);
	vec2 off = rel - fwd * along;
	float d_body = length(off);
	vec2 out_dir = d_body > 0.01 ? off / d_body : vec2(-fwd.y, fwd.x) * (rnd > 0.5 ? 1.0 : -1.0);
	float press = (1.0 - smoothstep(PRESS_NEAR, PRESS_FAR, d_body)) * level;
	if (press > 0.0) {
		// Tip the whole blade over about its root, away from your body, curling the top a little further.
		vec3 dir = vec3(out_dir.x, 0.0, out_dir.y);
		vec3 axis = normalize(cross(vec3(0.0, 1.0, 0.0), dir));
		float ang = press * (PRESS_ANGLE + 0.2 * tip);
		w = w * cos(ang) + cross(axis, w) * sin(ang) + axis * dot(axis, w) * (1.0 - cos(ang));
	}
	vec2 away = origin.xz - ant_pos.xz;
	float d = length(away);
	float touch = (1.0 - smoothstep(0.6, 3.2, d)) * level * (1.0 - press);
	if (d > 0.01) {
		w += vec3(away.x, 0.0, away.y) / d * touch * 0.9 * tip * tip;
	}
	w.y -= touch * 0.15 * tip * tip * tip;   // a bent blade is a little lower

	// Back into the blade's own space, because each blade is rotated and stretched.
	VERTEX = (transpose(M) * w) / s2;
}

void fragment() {
	// Blades thin out with a fine dither toward the edge of the grass, so it never pops in.
	if (hash21(FRAGCOORD.xy) > 1.0 - smoothstep(fade_start, fade_end, dist)) {
		discard;
	}
	float rnd2 = hash21(vec2(rnd * 91.7, rnd * 13.3 + 4.0));
	// Green grass: deep at the root, yellow-green at the tip, a few blades more golden.
	vec3 g_root = mix(vec3(0.07, 0.26, 0.06), vec3(0.12, 0.34, 0.08), rnd);
	vec3 g_tip = mix(vec3(0.38, 0.60, 0.14), vec3(0.62, 0.70, 0.20), rnd2);
	vec3 green = mix(g_root, g_tip, smoothstep(0.0, 1.0, tip));
	// Savanna grass: dark at the root, rich gold in the middle, pale straw at the tip. Each blade leans toward
	// reddish tan, sun-bleached straw or a last bit of olive, so a field is never one colour.
	vec3 d_root = vec3(0.26, 0.19, 0.08);
	vec3 d_mid = mix(mix(vec3(0.70, 0.52, 0.18), vec3(0.58, 0.34, 0.14), smoothstep(0.55, 1.0, rnd)), vec3(0.55, 0.55, 0.20), smoothstep(0.88, 1.0, rnd2));
	vec3 d_tip = mix(vec3(0.95, 0.84, 0.52), vec3(0.85, 0.66, 0.34), rnd2);
	vec3 dry = mix(mix(d_root, d_mid, smoothstep(0.0, 0.5, tip)), d_tip, smoothstep(0.5, 1.0, tip));
	vec3 base = mix(green, dry, kind.x);
	base = mix(base, base * vec3(0.5, 0.65, 0.55), kind.y);
	ALBEDO = base;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	BACKLIGHT = base * 0.8 * tip;   // sunlight glows through the blades from behind
}
