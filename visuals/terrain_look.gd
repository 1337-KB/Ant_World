class_name TerrainLook
extends RefCounted

# The look of the ground. One shader gives every kind of earth its own surface detail, all drawn from
# two seamless noise textures projected onto the ground from three sides (so nothing stretches on
# slopes or cliffs):
#   grass and dry grass : fine blades with light-tipped highlights
#   stone               : cracked strata, dark in the cracks
#   dirt, clay, mounds  : pebbly, crumbly soil
#   gravel              : chunky stones
#   sand                : wind-shaped ripples, fine grains and sparse mineral glints
#   mud                 : dark and wet, so it shines
#   snow, chalk         : soft and smooth, snow glints
# The bumps catch the light because the shader tilts the surface normal where the detail rises and
# falls, so low sun rakes across every pebble. The surface mesher stores each vertex's material in the
# alpha channel of its colour (material number / 32), which is how the shader knows which earth it is on.
#
# To use real photographic textures later (from Poly Haven or ambientCG), add sampler uniforms for them
# here and mix them in where the noise samples are used.

const SHADER_CODE := """
shader_type spatial;
#include "res://visuals/region_tint.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;   // soft fractal noise
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;   // cell edges: cracks and pebbles
uniform float fade_start = 200.0;   // the detailed ground starts to thin out here...
uniform float fade_end = 262.0;     // ...and is gone here, where the distant land takes over
uniform float bump_height = 0.16;   // how tall the surface detail is, in world units
uniform float underground_soil = 0.0;
uniform vec3 contact_origin = vec3(0.0,-10000.0,0.0);
uniform vec3 contact_axis = vec3(0.0,0.0,-1.0);
// Woodlands (woodlands.gd): a map of the whole world giving each patch of woodland its own floor colour and a
// carpet of fallen leaves, needles, moss or petals. Off until the map is made.
uniform sampler2D wl_tint : hint_default_black, filter_linear, repeat_disable;   // rgb: floor colour / 2, a: how much carpet
uniform sampler2D wl_over : hint_default_black, filter_linear, repeat_disable;   // rgb: the carpet's colour
uniform float wl_half = 12000.0;
uniform float wl_on = 0.0;

varying vec3 wpos;
varying vec3 wnrm;
varying flat float mat_id;
varying vec4 fam;   // weights of the ground families: forest grass, dry grass, rock, sand (the rest is snow or earth)
varying vec4 dye;   // sprayed dye (painting.gd): its colour, and how much of it there is
varying vec4 sub;   // smooth shares inside a family (surface_mesher.gd): r mud in earth, g meadow in grass, a = present

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	mat_id = floor(COLOR.a * 32.0 + 0.5);
	fam = vec4(UV, UV2);
	dye = CUSTOM0;
	sub = CUSTOM1;
}

vec3 blend_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z + 0.0001);
}

float tri_grain(vec3 p, vec3 w) {
	// On level ground the side projections contribute less than half a percent.
	if (w.y > 0.995) {
		return texture(grain, p.xz).r;
	}
	return texture(grain, p.zy).r * w.x + texture(grain, p.xz).r * w.y + texture(grain, p.xy).r * w.z;
}

float tri_cells(vec3 p, vec3 w) {
	if (w.y > 0.995) {
		return texture(cells, p.xz).r;
	}
	return texture(cells, p.zy).r * w.x + texture(cells, p.xz).r * w.y + texture(cells, p.xy).r * w.z;
}

// The surface of one kind of earth at this spot: its colour, bump height, shininess and so on.
void surf(float view_distance, int id, vec3 base, vec3 wp, vec3 w, float g1, float g2, float g3, float c1, float c2,
		out vec3 o_albedo, out float o_h, out float o_rough, out float o_spec, out float o_ao, out float o_str) {
	float k = 1.0;          // brightness variation
	float h = g2;           // the height of the detail, 0 to 1
	float rough = 0.9;
	float spec = 0.15;
	float ao = 1.0;
	float strength = 1.0;

	if (id == 3) {
		// Forest floor: round cushions of moss, patches of dry leaves and scattered twigs on short olive turf,
		// with some of the local green left in the gaps. Everything is painted from noise, so it
		// costs almost nothing and never repeats in a way you can spot.
		float g4 = tri_grain(wp * 0.2, w);
		float moss_zone = smoothstep(0.38, 0.6, g1 * 0.65 + g4 * 0.35);
		float mound = smoothstep(0.0, 0.55, c1);   // 0 at the seams between cells, 1 in the middle: a cushion
		// Humus shows through the short turf in irregular pockets.
		float patch = smoothstep(0.3, 0.75, g1 * 0.55 + g4 * 0.45);
		float fine = tri_grain(wp * 6.0, w);
		float turf = smoothstep(0.22, 0.53, patch * 0.6 + g2 * 0.4);
		vec3 soil = mix(vec3(0.136, 0.063, 0.029), vec3(0.098, 0.191, 0.063), turf);
		vec3 moss = mix(vec3(0.048, 0.114, 0.049), vec3(0.224, 0.334, 0.078), mound * (0.35 + 0.65 * g2));
		float leaf_m = smoothstep(0.54, 0.64, g2 * 0.6 + g3 * 0.4) * 0.6;   // leaf litter in patches, not everywhere
		vec3 leaf_c = mix(vec3(0.34, 0.20, 0.09), vec3(0.46, 0.33, 0.19), g3);
		float twig_m = (1.0 - smoothstep(0.0, 0.035, c1)) * step(0.72, g2) * step(0.5, g3);   // rare, thin
		vec3 col = mix(soil, leaf_c, leaf_m * (1.0 - moss_zone * 0.85));
		col = mix(col, moss, moss_zone * (0.35 + 0.65 * mound));
		col = mix(col, vec3(0.40, 0.32, 0.23), twig_m);
		// One rotated, tapered leaf per occupied cell. Keep its outline inside
		// the cell and fade it out before the central vein becomes subpixel.
		float close_up = (1.0 - smoothstep(9.0, 26.0, view_distance)) * smoothstep(0.6, 0.9, wnrm.y);
		float leaf = 0.0;
		if (close_up > 0.0) {
			vec2 grid = wp.xz * 1.65;
			vec3 r = fract(floor(grid).xyx * vec3(0.1031, 0.1030, 0.0973));
			r += dot(r, r.yzx + 33.33);
			r = fract((r.xxy + r.yzz) * r.zyx);
			vec2 p = fract(grid) - 0.5 + (r.xy - 0.5) * 0.38;
			vec2 axis = normalize(r.yz - 0.4999);
			vec2 q = vec2(dot(p, axis), dot(p, vec2(-axis.y, axis.x))) / (0.15 + 0.13 * r.x);
			q.y += 0.09 * (q.x * q.x - 0.5);
			float edge = q.x * q.x + abs(q.y) * 2.65;
			leaf = close_up * smoothstep(0.44, 0.67, r.z + 0.36 * (g1 - 0.5));
			col *= 1.0 - 0.32 * leaf * (1.0 - smoothstep(0.95, 1.38, edge));
			leaf *= 1.0 - smoothstep(0.87, 1.04, edge);
			vec3 litter = mix(vec3(0.24, 0.079, 0.025), vec3(0.55, 0.31, 0.09), r.y);
			litter *= 0.78 + 0.28 * smoothstep(-0.04, 0.04, q.y) + 0.39 * (1.0 - smoothstep(0.0, 0.055, abs(q.y)));
			col = mix(col, litter, leaf);
		}
		col = mix(col, base * 0.85, 0.12);   // a little of the biome's own green
		base = col;
		k = 0.62 + 0.28 * g4 + 0.32 * fine + 0.16 * c2;
		h = moss_zone * mound * 0.5 + leaf_m * 0.1 + twig_m * 0.2 + g3 * 0.05 + fine * 0.035 + leaf * 0.065;
		ao = 0.93 + 0.07 * smoothstep(0.0, 0.5, c1);   // dark in the seams between moss cushions
		rough = 0.95;
		strength = 0.6;
	} else if (id == 13) {
		// Meadow turf, painted from the same palette as the blades (hill_grass.gd) so ground and blades read as one
		// surface: a flat mid green between the blade root and the blade body, with soft clump-sized patches of
		// lusher and sun-dried grass from two scales of noise. No streaks or fibres: close up the real blades carry
		// the detail, and the ground only has to be the colour you see between them.
		float macro = tri_grain(wp * 0.015, w);
		float patch = tri_grain(wp * 0.07 + 3.1, w);
		vec3 mid = vec3(0.12, 0.27, 0.05);
		vec3 lush = vec3(0.09, 0.26, 0.05);
		vec3 dry = vec3(0.20, 0.31, 0.07);
		vec3 turf = mix(lush, dry, smoothstep(0.35, 0.75, macro));
		turf = mix(mid, turf, 0.8);
		// Only a soft shade between clumps; the real blades carry the detail.
		float tuft = tri_cells(wp * 0.6, w);
		turf *= 0.82 + 0.3 * smoothstep(0.1, 0.9, tuft);
		turf *= 0.94 + 0.12 * patch;
		base = mix(turf, base * 0.9, 0.04);
		k = 1.0;
		h = patch * 0.1;
		rough = 0.85;
		spec = 0.1;
		strength = 0.2;
	} else if (id == 10) {
		// Savanna ground: sun-baked earth in big drifting patches of ochre, bleached straw and darker soil, with
		// dry cracks in the baked areas, scattered pale pebbles, dark specks and bits of straw.
		float g4 = tri_grain(wp * 0.2, w);
		float tone = smoothstep(0.3, 0.7, g4);
		vec3 ochre = vec3(1.12, 0.88, 0.62);
		vec3 straw = vec3(1.08, 1.05, 0.9);
		vec3 soil_d = vec3(0.74, 0.6, 0.44);
		base *= mix(soil_d, mix(ochre, straw, smoothstep(0.35, 0.8, g1)), smoothstep(0.1, 0.55, g4 + 0.25 * g1));
		float crack_zone = smoothstep(0.42, 0.62, g1);
		float crack = (1.0 - smoothstep(0.03, 0.13, c1 + 0.08 * (g2 - 0.5))) * crack_zone;
		float pebble = smoothstep(0.35, 0.5, c2) * step(0.72, g2);
		float fleck = step(0.86, g3) * 0.5 + step(0.93, g2) * 0.3;
		float dark_spk = step(0.9, 1.0 - g3) * step(0.5, g2) * 0.6;
		k = 0.88 + 0.22 * g2 + 0.08 * g3 - 0.55 * crack - 0.25 * dark_spk + 0.22 * fleck;
		base = mix(base, vec3(0.62, 0.56, 0.48) * (0.9 + 0.3 * g3), pebble * 0.85);
		h = g1 * 0.3 + g2 * 0.3 + pebble * 0.6 - crack * 1.2;
		ao = 1.0 - crack * 0.5;
		rough = 0.95;
		strength = 0.7;
	} else if (id == 2) {
		// Stone, the bare rock of the highlands: weathered grey rock in slabs, its colour wandering between
		// blue-grey and warm brown-grey from one outcrop to the next. On steep faces it is layered in beds (strata)
		// that run level round the hill; on the tops the joints split it into blocks. Rust stains run down from the
		// cracks, pale weathering rinds dull the exposed tops, and lichen (grey-green rosettes, the odd orange one)
		// and moss in the shaded cracks grow on whatever faces the sky.
		float up = smoothstep(0.55, 0.9, w.y);                        // how much this faces the sky
		float tone_patch = tri_grain(wp * 0.045 + vec3(3.0, 0.0, 11.0), w);
		vec3 cool_rock = vec3(0.86, 0.92, 1.0);
		vec3 warm_rock = vec3(1.06, 0.98, 0.88);
		base *= mix(cool_rock, warm_rock, smoothstep(0.3, 0.7, tone_patch));
		// Bedding planes on the steep faces: level bands of slightly different rock, wobbling a little.
		float bed_y = wp.y * 2.2 + (tri_grain(wp * 0.15, w) - 0.5) * 3.0;
		float bed = 0.5 + 0.5 * sin(bed_y);
		float bed_line = 1.0 - smoothstep(0.0, 0.12, abs(fract(bed_y / 6.2832) - 0.5) - 0.38);
		float steep = 1.0 - up;
		// Joints: the cell edges, big blocks with smaller fractures inside them.
		float joint = 1.0 - smoothstep(0.02, 0.13, c1);
		float fracture = (1.0 - smoothstep(0.02, 0.07, c2)) * 0.6;
		float crack = max(joint, fracture * (0.4 + 0.6 * g1));
		crack = max(crack, bed_line * steep * 0.8);
		// Rust running down from the cracks on the faces, and in patches.
		float rust = smoothstep(0.62, 0.9, tri_grain(vec3(wp.x * 0.6, wp.y * 0.12, wp.z * 0.6), w)) * (0.35 + 0.65 * steep);
		base = mix(base, base * vec3(1.25, 0.88, 0.62), rust * 0.45);
		// The pale weathered rind on exposed tops, rougher and lighter.
		float rind = smoothstep(0.45, 0.8, g1) * up;
		base = mix(base, base * vec3(1.12, 1.1, 1.06), rind * 0.5);
		// Lichen rosettes and moss.
		float lichen_n = tri_cells(wp * 3.4 + vec3(1.0, 2.0, 3.0), w);
		float lichen = smoothstep(0.55, 0.75, lichen_n) * smoothstep(0.35, 0.65, g1) * up * (1.0 - crack);
		float orange = step(0.82, tri_grain(wp * 0.7 + vec3(9.0, 0.0, 4.0), w));
		vec3 lichen_c = mix(vec3(0.62, 0.66, 0.46), vec3(0.85, 0.5, 0.16), orange);
		base = mix(base, lichen_c * (0.8 + 0.3 * g3), lichen * 0.75);
		float moss = crack * smoothstep(0.5, 0.75, g2) * up;
		base = mix(base, vec3(0.2, 0.27, 0.1), moss * 0.6);
		k = 0.72 + 0.22 * g2 + 0.1 * bed * steep - 0.45 * crack + 0.06 * g3;
		h = g2 * 0.45 + bed * steep * 0.3 + rind * 0.1 - crack * 1.3 + lichen * 0.08;
		ao = 1.0 - crack * 0.65;
		rough = mix(0.82, 0.95, rind);
		spec = 0.32;
		strength = 1.4;
	} else if (id == 7) {
		// Gravel: crushed stone, a mix of round pebbles and short rod-shaped chips, with pale dust between them.
		// Pebbles come from the cell pattern at two sizes. The rods are the same pattern stretched along one
		// direction (and again along the other), so some stones come out long and thin.
		float big = smoothstep(0.1, 0.4, c1);
		float small_p = smoothstep(0.1, 0.4, c2);
		float rod_a = smoothstep(0.1, 0.4, tri_cells(vec3(wp.x * 0.5, wp.y * 0.5, wp.z * 2.4), w));
		float rod_b = smoothstep(0.1, 0.4, tri_cells(vec3(wp.x * 2.4, wp.y * 0.5, wp.z * 0.5), w));
		float rods = mix(rod_a, rod_b, step(0.5, g2));          // some patches run one way, some the other
		float stones = max(max(big, small_p * 0.9), rods * 0.85);
		// Each stone gets its own shade, from near-white chalky ones to dark grey ones.
		float tone = tri_grain(wp * 3.0, w);
		float lum = dot(base, vec3(0.3, 0.59, 0.11));
		base = mix(base, vec3(lum) * vec3(0.98, 1.0, 1.02), 0.4);   // greyer, like the photo
		vec3 dust = base * vec3(1.02, 0.95, 0.82) * 0.72;          // brown grit in the gaps (paler read as snow from afar)
		vec3 stone_c = base * (0.55 + 0.75 * tone) * mix(vec3(0.92, 0.96, 1.04), vec3(1.06, 0.98, 0.9), step(0.5, tone));
		base = mix(dust * 0.75, stone_c, stones);
		// Scree in patches: some stretches are packed with stones, others mostly grit with a few lying on it.
		float scree = smoothstep(0.3, 0.7, g1);
		base = mix(base * 0.9, base, scree);
		k = 0.66 + 0.3 * stones * (0.5 + 0.6 * g3);
		h = stones * 1.1 + g3 * 0.15;
		ao = 0.55 + 0.45 * stones;                                  // dark in the gaps between stones
		rough = 0.88;
		strength = 1.3;
	} else if (id == 5) {
		// A shared wind direction keeps neighbouring ripples coherent across dune slopes.
		float drift = tri_grain(wp * 0.018 + vec3(17.0, 3.0, 5.0), w);
		float patches = tri_grain(wp * 0.09 + vec3(2.0, 7.0, 31.0), w);
		float bend = tri_grain(wp * 0.055 + vec3(5.0, 1.0, 9.0), w);
		float phase = (dot(wp.xz, vec2(0.92, 0.39)) + wp.y * 0.18) * 10.0;
		phase += (bend - 0.5) * 9.0 + (patches - 0.5) * 1.4;
		float resolved = 1.0 - smoothstep(0.5, 2.5, fwidth(phase));
		float exposure = smoothstep(0.25, 0.68, patches) * (0.55 + 0.45 * drift);
		float ripple = pow(0.5 + 0.5 * sin(phase), 3.0);
		float rip_amt = exposure * resolved;
		float trough = (1.0 - ripple) * rip_amt;
		vec3 hue = mix(vec3(1.06, 0.94, 0.78), vec3(1.03, 1.01, 0.94), smoothstep(0.25, 0.75, drift));
		base *= hue * (0.95 + 0.10 * patches);
		base *= 1.0 - 0.065 * trough;

		float fine = tri_grain(wp * 8.7 + vec3(0.3, 4.1, 7.1), w);
		float dust = tri_grain(wp * 21.3 + vec3(5.2, 1.9, 3.3), w);
		// Fade subpixel grit and ridges before they become crawling normal-map noise.
		float footprint = max(length(dFdx(wp)), length(dFdy(wp)));
		float grain_detail = 1.0 - smoothstep(0.025, 0.12, footprint);
		float grit = (fine - 0.5) * 0.65 + (dust - 0.5) * 0.35;
		float mineral = smoothstep(0.76, 0.86, dust) * smoothstep(0.58, 0.75, fine) * grain_detail;
		k = 0.92 + 0.08 * (g1 - 0.5) + grit * 0.12 * grain_detail + mineral * 0.08;
		h = ripple * rip_amt * 0.20 + grit * grain_detail * 0.035;
		ao = 1.0 - trough * 0.05;
		spec = 0.13 + mineral * 0.10;
		rough = 0.94 - mineral * 0.12;
		strength = 0.65;
	} else if (id == 6) {
		// Mud: wet, dark, soft and glossy. Mostly smooth slick with soft lumps and slumps, shallow puddles that
		// shine like glass, a green algae film and bits of rotting plant. Only a few small spots near the edges of
		// the wet zone have started to dry and crack. The sheen stays moderate: at a low sun a glossy riverbed lit up like metal.
		float g4 = tri_grain(wp * 0.12, w);
		float fine = tri_grain(wp * 6.0, w);
		float lump = smoothstep(0.0, 0.5, c1);                           // soft rounded mounds of mud
		float dry = smoothstep(0.66, 0.8, g4 * 0.7 + g1 * 0.3);          // a rare drier patch
		float pm = g4 * 0.45 + g2 * 0.3 + g3 * 0.25;                      // puddle map: three scales, so the shapes are not blobs
		float puddle = smoothstep(0.42, 0.62, pm) * (1.0 - dry);          // wide, soft edge: water seeps into the mud
		float rim = smoothstep(0.34, 0.46, pm) * (1.0 - smoothstep(0.46, 0.6, pm)) * (1.0 - dry);   // a dark saturated ring around each puddle
		float crack = (1.0 - smoothstep(0.02, 0.07, c1 + 0.05 * (g2 - 0.5))) * dry;
		vec3 slick = mix(vec3(0.075, 0.055, 0.038), vec3(0.15, 0.11, 0.07), lump * (0.3 + 0.7 * g3));
		vec3 mcol = mix(slick, vec3(0.24, 0.19, 0.13), dry);
		float algae = smoothstep(0.58, 0.74, g3 * 0.5 + g4 * 0.5);
		mcol = mix(mcol, vec3(0.11, 0.16, 0.06), algae * 0.5);
		mcol = mix(mcol, vec3(0.04, 0.03, 0.02), rim * 0.7);              // saturated, dark wet mud around the water
		mcol = mix(mcol, vec3(0.055, 0.07, 0.04), puddle * 0.85);         // standing water: dark olive, not blue
		mcol = mix(mcol, vec3(0.05, 0.035, 0.025), crack * 0.8);
		float debris = step(0.92, fine) * step(0.4, g2) * (1.0 - puddle);
		float stone = 0.0;   // no pale stone flecks: they read as wet gravel, not mud
		mcol = mix(mcol, vec3(0.06, 0.045, 0.03), debris * 0.7);
		mcol = mix(mcol, vec3(0.4, 0.38, 0.34), stone * 0.8);
		base = mix(base * 0.7, mcol, 0.9);
		k = 0.92 + 0.14 * fine;
		h = lump * 0.35 * (1.0 - puddle) + 0.15 * g2 - crack * 0.6 + stone * 0.3 + debris * 0.1;
		ao = 1.0 - crack * 0.4;
		rough = mix(mix(0.3, 0.8, dry), 0.12, puddle);
		spec = mix(mix(0.28, 0.1, dry), 0.35, puddle);   // a softer sheen, so it does not mirror the sky as grey-blue
		strength = 0.7;
	} else if (id == 9) {
		// Snow: wide soft drifts, wind-carved ridges that all run the same way, cool bluish hollows, warm lit crests,
		// and tiny ice crystals that catch the light as sparkles.
		float drift = tri_grain(wp * 0.03, w);                    // swells tens of units wide
		float mid = tri_grain(wp * 0.09, w);                      // humps a few units wide, so drifts show even close up
		float wind_n = tri_grain(vec3(wp.x * 0.07 + wp.z * 0.02, wp.y * 0.1, wp.z * 0.34 - wp.x * 0.1), w);
		float ridge_zone = smoothstep(0.5, 0.75, tri_grain(wp * 0.02 + vec3(7.0, 0.0, 3.0), w));   // ridges only in some places, not everywhere
		float ridge = smoothstep(0.7, 0.97, 1.0 - abs(wind_n * 2.0 - 1.0)) * ridge_zone;   // broad, soft ridges across the wind
		// The fine grain and the sparkles are smaller than a pixel a few steps away: fade them out by the size of the
		// pixel on the ground, or they turn into a coarse, blocky speckle (the snow's "grainy patches").
		float footprint = max(length(dFdx(wp)), length(dFdy(wp)));
		float fine_detail = 1.0 - smoothstep(0.03, 0.1, footprint);
		float glint_detail = 1.0 - smoothstep(0.012, 0.035, footprint);
		float fine = mix(0.5, tri_grain(wp * 7.0, w), fine_detail);
		float glint = step(0.955, tri_grain(wp * 15.0, w)) * glint_detail;
		float lit = smoothstep(0.25, 0.75, drift * 0.35 + mid * 0.4 + g1 * 0.2 + ridge * 0.25);
		vec3 cool = mix(vec3(0.84, 0.9, 1.0), vec3(1.0, 0.99, 0.96), lit);   // shaded hollows are blue, crests are warm white
		base *= cool;
		k = 0.78 + 0.13 * lit + 0.04 * g2 + 0.03 * fine - 0.02 * ridge + 0.18 * glint;   // hollows are visibly darker than crests     // a little under pure white, so it never glows
		// The drifts are shaded by colour (lit) more than by bumps: bump-mapped at full strength, the 8-bit noise
		// they come from shows its steps as a blocky, cross-hatched grain all over the snow.
		h = drift * 0.35 + mid * 0.3 + ridge * 0.12 + fine * 0.04;
		spec = mix(0.22, 1.0, glint);
		rough = mix(0.65, 0.1, glint);
		strength = 0.85;
	} else if (id == 8) {
		// Chalk: pale and powdery.
		k = 0.9 + 0.12 * g2;
		h = g2 * 0.35;
		rough = 0.95;
		strength = 0.7;
	} else if (id == 11 || id == 12) {
		// Termite mound: soil chewed into pellets and plastered on, then baked hard by the sun. Fine round pellets
		// all over; rain runnels washed down the flutes, paler where the fine dust has been carried off; faint bands
		// of each season's building round it; darker and damp in the seams between pellets; a pale, dusty crust on
		// whatever faces the sky. A dead mound (12) is the same, greyed.
		base = pow(base, vec3(1.5)) * 1.12;   // deeper and richer than plain soil: iron-red laterite, not dust
		float pellet = smoothstep(0.05, 0.6, tri_cells(wp * 2.3, w));
		float coarse = smoothstep(0.1, 0.7, c1);
		float runnel = tri_grain(vec3(wp.x * 1.7, wp.y * 0.07, wp.z * 1.7), w);
		float wash = smoothstep(0.45, 0.8, runnel);
		float band = 0.5 + 0.5 * sin(wp.y * 1.25 + g1 * 5.0);
		float up = smoothstep(0.35, 0.85, w.y);
		vec3 crust = base * vec3(1.14, 1.1, 1.04) + vec3(0.02, 0.018, 0.015);
		base = mix(base, crust, clamp(up * 0.45 + wash * 0.3, 0.0, 1.0));
		base *= mix(vec3(0.78, 0.74, 0.72), vec3(1.0), pellet);   // damp, darker seams
		k = 0.86 + 0.12 * g2 + 0.06 * band + 0.08 * coarse - 0.05 * (1.0 - wash) * (1.0 - up);
		h = pellet * 0.55 + coarse * 0.25 + wash * 0.12 + band * 0.08;
		ao = 0.82 + 0.18 * pellet;
		rough = 0.96;
		spec = 0.08;
		strength = 0.85;
	} else {
		// Dirt, clay, mound earth: packed dust. A fine, even grain, a few dark specks, and faint scrape marks
		// that all run the same way, like ground that has been walked on and dried.
		float fine = tri_grain(wp * 6.0, w);
		float streak_n = tri_grain(vec3(wp.x * 0.3 + wp.z * 0.1, wp.y * 0.3, wp.z * 2.6 - wp.x * 0.4), w);
		float streak = smoothstep(0.55, 0.75, streak_n);
		float pebble = smoothstep(0.35, 0.65, c2);
		float lum = dot(base, vec3(0.3, 0.59, 0.11));
		base = mix(base, vec3(lum) * vec3(1.06, 1.0, 0.92), 0.22);   // a little paler and greyer, like dust
		k = 0.84 + 0.2 * g3 + 0.12 * fine + 0.07 * streak + 0.06 * pebble;
		k -= 0.22 * step(0.93, fine);   // the odd dark speck
		h = fine * 0.45 + g3 * 0.3 + streak * 0.15 + pebble * 0.2;
		ao = 0.9 + 0.1 * g3;
		rough = 0.97;
		strength = 0.55;
	}

	if (underground_soil > 0.0 && (id == 1 || id == 2 || id == 4)) {
		float floor_share = smoothstep(0.45, 0.9, wnrm.y);
		float wall_share = 1.0 - floor_share;
		float mottling = tri_grain(wp * 0.13 + vec3(13.7, 5.2, 2.3), w);
		float grains = tri_grain(wp * 9.0 + vec3(4.1, 7.3, 12.6), w);
		float detail = 1.0 - smoothstep(0.025, 0.12, length(fwidth(wp)));
		float clods = smoothstep(0.12, 0.7, c2 + (g2 - 0.5) * 0.2);
		float layers = tri_grain(vec3(wp.x * 0.07, wp.y * 0.8, wp.z * 0.07), w);
		float minerals = smoothstep(0.7, 0.84, g3) * smoothstep(0.3, 0.65, c2);
		vec3 earth = mix(vec3(0.27, 0.18, 0.11), vec3(0.43, 0.31, 0.2), mottling);
		if (id == 4) {
			earth *= vec3(1.12, 0.94, 0.88);
		} else if (id == 2) {
			earth = mix(earth, base, 0.6);   // Deep stone stays distinguishable from soil.
		}
		earth *= 0.92 + 0.16 * layers;
		earth = mix(earth, vec3(0.47, 0.42, 0.33), minerals * 0.35);
		base = mix(base, earth, underground_soil);
		k = mix(k, 0.88 + 0.12 * g2 + 0.08 * clods * wall_share, underground_soil);
		float soil_height = g2 * 0.16 + layers * 0.08 * wall_share;
		soil_height += clods * mix(0.035, 0.18, wall_share) + minerals * 0.06;
		soil_height += (grains - 0.5) * 0.045 * detail;
		h = mix(h, soil_height, underground_soil);
		ao = mix(ao, 0.96 + 0.04 * clods, underground_soil);
		rough = mix(rough, 0.98, underground_soil);
		spec = mix(spec, 0.1, underground_soil);
		strength = mix(strength, mix(0.28, 0.55, wall_share), underground_soil);
	}

	o_albedo = base * k;
	o_h = h;
	o_rough = rough;
	o_spec = spec;
	o_ao = ao;
	o_str = strength;
}

// Which family a flat material id belongs to when it picks a variant inside a family: rock is stone, gravel or chalk.
bool is_rock(int id) {
	return id == 2 || id == 7 || id == 8;
}

void fragment() {
	// Fade into the distant land with a fine dither, so the detailed ground never pops.
	float vis = 1.0 - smoothstep(fade_start, fade_end, length(VERTEX));
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (vis < dither) {
		discard;
	}

	vec3 w = blend_weights(wnrm);
	float g1 = tri_grain(wpos * 0.08, w);   // patches a few units wide
	float g2 = tri_grain(wpos * 0.5, w);    // grain about the size of a pebble
	float g3 = tri_grain(wpos * 2.5, w);    // very fine: blades and specks
	float c1 = tri_cells(wpos * 0.35, w);   // large cells
	float c2 = tri_cells(wpos * 1.2, w);    // small cells

	int fid = int(mat_id + 0.5);   // the exact earth of this triangle: picks the variant within a family
	// Smooth family weights (forest grass, dry grass, rock, sand, snow or earth), interpolated across the triangle. Noise wobbles
	// them so the border between two kinds of ground wanders like a real edge instead of a stair-step line.
	float wd = max(0.0, 1.0 - (fam.x + fam.y + fam.z + fam.w));
	vec4 off = vec4(g2, g3, g1, c2) - 0.5;
	vec4 wv = clamp(fam + off * 0.45, 0.0, 1.0);
	float wd2 = clamp(wd + (g1 - 0.5) * 0.45, 0.0, 1.0);
	float tot = wv.x + wv.y + wv.z + wv.w + wd2;
	wv /= max(tot, 0.0001);
	wd2 /= max(tot, 0.0001);
	float ws[5] = float[5](wv.x, wv.y, wv.z, wv.w, wd2);
	// Sharpen a little so each kind keeps its own look over most of its area.
	float stot = 0.0;
	for (int i = 0; i < 5; i++) {
		ws[i] = smoothstep(0.12, 0.88, ws[i]);
		stot += ws[i];
	}
	// The last family is snow or earth. Snow is the only very bright ground, so the colour tells them apart.
	// The vertex colours are already blended across the border, so instead of a hard cut (which showed the
	// one-unit grid as a stair-step edge round pools in the snow) the two looks are mixed by how bright it is,
	// with the grain wobbling the line.
	float bright = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	float snow_w = smoothstep(0.5, 0.82, bright + (g1 - 0.5) * 0.25 + (g2 - 0.5) * 0.1);
	bool is_mud = sub.a > 0.5 ? sub.r > 0.5 : fid == 6;
	bool is_mound = fid == 11 || fid == 12;
	int rest_id = (snow_w > 0.5) ? 9 : (is_mud ? 6 : (is_mound ? fid : 1));
	int earth_id = is_mud ? 6 : 1;
	int rock_id = is_rock(fid) ? fid : 2;
	int dflt[5] = int[5](3, 10, rock_id, 5, rest_id);

	vec3 albedo = vec3(0.0);
	float h = 0.0;
	float rough = 0.0;
	float spec = 0.0;
	float ao = 0.0;
	float strength = 0.0;
	for (int i = 0; i < 5; i++) {
		float wi = ws[i] / max(stot, 0.0001);
		if (wi < 0.02) {
			continue;
		}
		int idi = dflt[i];
		// Two looks inside one family (dirt and mud, forest grass and meadow turf) are mixed by smooth shares
		// from the mesh, with the grain wobbling the line. Picking by the triangle's own earth (the old way,
		// kept for meshes without the shares) made a saw-tooth edge along the triangles round lakes and rivers.
		int alt_id = -1;
		float alt_k = 0.0;
		bool smooth_sub = sub.a > 0.5;
		if (i == 0) {
			if (smooth_sub) {
				float mk = smoothstep(0.3, 0.7, sub.g + (g1 - 0.5) * 0.35 + (g2 - 0.5) * 0.15);
				idi = mk > 0.5 ? 13 : 3;
				alt_id = mk > 0.5 ? 3 : 13;
				alt_k = mk > 0.5 ? 1.0 - mk : mk;
			} else if (fid == 13) {
				idi = 13;   // meadow turf instead of the forest floor
			}
		}
		if (i == 4 && smooth_sub && snow_w < 0.5 && !is_mound) {
			float mk = smoothstep(0.3, 0.7, sub.r + (g1 - 0.5) * 0.35 + (g2 - 0.5) * 0.15);
			idi = mk > 0.5 ? 6 : 1;
			alt_id = mk > 0.5 ? 1 : 6;
			alt_k = mk > 0.5 ? 1.0 - mk : mk;
		}
		vec3 a_i;
		float h_i;
		float r_i;
		float s_i;
		float o_i;
		float t_i;
		surf(length(VERTEX), idi, COLOR.rgb, wpos, w, g1, g2, g3, c1, c2, a_i, h_i, r_i, s_i, o_i, t_i);
		if (alt_id >= 0 && alt_k > 0.02) {
			vec3 a3;
			float h3;
			float r3;
			float s3;
			float o3;
			float t3;
			surf(length(VERTEX), alt_id, COLOR.rgb, wpos, w, g1, g2, g3, c1, c2, a3, h3, r3, s3, o3, t3);
			a_i = mix(a_i, a3, alt_k);
			h_i = mix(h_i, h3, alt_k);
			r_i = mix(r_i, r3, alt_k);
			s_i = mix(s_i, s3, alt_k);
			o_i = mix(o_i, o3, alt_k);
			t_i = mix(t_i, t3, alt_k);
		}
		if (i == 4 && snow_w > 0.02 && snow_w < 0.98) {
			// On the border of snow and earth, blend the two.
			vec3 a2;
			float h2;
			float r2;
			float s2;
			float o2;
			float t2;
			surf(length(VERTEX), snow_w > 0.5 ? earth_id : 9, COLOR.rgb, wpos, w, g1, g2, g3, c1, c2, a2, h2, r2, s2, o2, t2);
			float k = snow_w > 0.5 ? 1.0 - snow_w : snow_w;
			a_i = mix(a_i, a2, k);
			h_i = mix(h_i, h2, k);
			r_i = mix(r_i, r2, k);
			s_i = mix(s_i, s2, k);
			o_i = mix(o_i, o2, k);
			t_i = mix(t_i, t2, k);
		}
		albedo += a_i * wi;
		h += h_i * wi;
		rough += r_i * wi;
		spec += s_i * wi;
		ao += o_i * wi;
		strength += t_i * wi;
	}

	// How much of this spot is meadow turf (smooth across triangles when the mesh gives the shares).
	float meadow_amt = sub.a > 0.5 ? (ws[0] / max(stot, 0.0001)) * smoothstep(0.3, 0.7, sub.g) : (fid == 13 ? 1.0 : 0.0);
	if (meadow_amt > 0.01) {
		vec3 before = albedo;
		// Grass looks brighter and silkier at a low angle, as in a field seen from a distance.
		float graze = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
		albedo = mix(albedo, albedo * vec3(1.3, 1.35, 0.8) + vec3(0.03, 0.05, 0.0), graze * 0.65);
		// Far away the ground drifts toward the colour of the blade bodies, so thinned or missing grass still reads as full.
		float far_t = smoothstep(35.0, 75.0, length(VERTEX));
		albedo = mix(albedo, vec3(0.22, 0.40, 0.09) * (0.9 + 0.2 * g3), far_t * 0.7);
		albedo = mix(before, albedo, meadow_amt);
	}
	{
		// Woodlands: only on the top of grassy ground, never on tunnel walls or rock. Off (wl_on 0) until the map is made.
		vec2 wuv = wpos.xz / (2.0 * wl_half) + 0.5;
		vec4 wt = texture(wl_tint, wuv);
		vec3 wo = texture(wl_over, wuv).rgb;
		float top = clamp(fam.x + fam.y, 0.0, 1.0) * smoothstep(0.55, 0.85, wnrm.y) * wl_on;
		albedo = mix(albedo, albedo * wt.rgb * 2.0, top);
		// The carpet lies in drifts: thick in some places, thin or bare in others, each leaf-sized fleck a little different.
		float drift = smoothstep(0.42, 0.68, texture(grain, wpos.xz * 0.11 + 7.0).r * 0.65 + texture(grain, wpos.xz * 0.9).r * 0.35);
		float fleck = 0.75 + 0.5 * texture(grain, wpos.xz * 3.1).r;
		albedo = mix(albedo, wo * fleck, clamp(wt.a * drift * 1.4, 0.0, 0.9) * top);
		// The regional colour (region_tint.gdshaderinc), on grassy ground only, the same as on the blades.
		float grassy = clamp(fam.x + fam.y, 0.0, 1.0) * smoothstep(0.55, 0.85, wnrm.y);
		albedo = mix(albedo, rt_ground(albedo, wpos.xz), grassy);
	}
	if (dye.a > 0.004) {
		// Sprayed dye soaks into the ground: it follows the grain of the surface, thin and speckled at the
		// edge of a patch, deeper in the hollows of the texture.
		float speck = texture(grain, wpos.xz * 1.7 + wpos.y * 0.9).r * 0.6 + texture(grain, wpos.zy * 3.1 + wpos.x * 0.7).r * 0.4;
		float amt = smoothstep(0.05, 0.55, dye.a + (speck - 0.5) * 0.45);
		vec3 tint = pow(dye.rgb, vec3(2.2)) * (0.8 + 0.35 * speck) * mix(1.0, 0.85, h);
		albedo = mix(albedo, tint, amt * 0.92);
		rough = mix(rough, 0.9, amt);
	}
	// Soft contact under the thorax even in canopy shade or on Low.
	// Measure in 3D so the mark follows walls and falls away during jumps.
	vec3 rel = wpos - contact_origin;
	if (dot(rel,rel) < 1.44) {
		vec3 closest = rel - contact_axis * clamp(dot(rel,contact_axis), -0.42, 0.36);
		float contact = 1.0 - smoothstep(0.0,0.27,dot(closest,closest));
		albedo *= 1.0 - 0.48 * contact * contact;
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;

	// Bump mapping from the height: tilt the surface normal where the detail rises and falls.
	vec3 n = normalize(NORMAL);
	vec3 sx = dFdx(VERTEX);
	vec3 sy = dFdy(VERTEX);
	vec3 r1 = cross(sy, n);
	vec3 r2 = cross(n, sx);
	float det = dot(sx, r1);
	float hs = h * bump_height * strength;
	// (Fine derivatives: the default ones may be taken once per 2x2 block of pixels, which turned fine detail into a
	// blocky, grainy pattern, worst on the smooth white snow.)
	vec3 grad = sign(det) * (dFdxFine(hs) * r1 + dFdyFine(hs) * r2);
	NORMAL = normalize(abs(det) * n - grad);
}
"""

# Fills the shared ground material. main.gd owns the material; streaming.gd calls this once.
static func setup(mat: ShaderMaterial) -> void:
	var shader := Shader.new()
	shader.code = SHADER_CODE
	mat.shader = shader

	# Soft fractal noise, about four swells per tile.
	var grain_noise := FastNoiseLite.new()
	grain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grain_noise.frequency = 0.016
	grain_noise.fractal_octaves = 4
	grain_noise.seed = 11
	var grain := NoiseTexture2D.new()
	grain.noise = grain_noise
	grain.seamless = true
	grain.width = 256
	grain.height = 256

	# Cell edges: near zero along the borders between cells.
	var cell_noise := FastNoiseLite.new()
	cell_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	cell_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cell_noise.frequency = 0.023
	cell_noise.seed = 29
	var cells := NoiseTexture2D.new()
	cells.noise = cell_noise
	cells.seamless = true
	cells.width = 256
	cells.height = 256

	mat.set_shader_parameter("grain", grain)
	mat.set_shader_parameter("cells", cells)
	mat.set_shader_parameter("fade_start", Main.TERRAIN_FADE_START)
	mat.set_shader_parameter("fade_end", Main.TERRAIN_FADE_END)
