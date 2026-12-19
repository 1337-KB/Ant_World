class_name RiverWater
extends Node3D

# The water of the long rivers (terrain/streams.gd). It is drawn straight from each river's path, a
# ribbon from bank to bank at each stretch's water level, so it appears the moment you are near and
# never waits for the ground. The water visibly flows downstream: streaks and ripples run along the
# river, faster in the rapids above each drop, with white water at the edges and in the rapids.
# Swimming, drinking and the current use the same path (water.gd long_river_level, rafting.gd).

const PIECE := 20          # path points per piece of water (about 120 units)
const SHOW_R := 520.0      # pieces closer than this are drawn...
const HIDE_R := 700.0      # ...and dropped again past this
const EDGE := 1.7          # the ribbon runs this far past the half-width, up to the bank, so no gap shows

var m: Main
var pieces := {}           # Vector2i(river, piece) -> MeshInstance3D
var mat: ShaderMaterial
var timer := 0.0

func setup(main: Main) -> void:
	m = main
	var sh := Shader.new()
	sh.code = SHADER
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = -2   # under the foam round the rocks (river_life.gd)

func _process(delta: float) -> void:
	timer -= delta
	if timer > 0.0 or m == null or m.terrain.streams == null:
		return
	timer = 0.4
	var st: Streams = m.terrain.streams
	var here := Vector2(m.ant.global_position.x, m.ant.global_position.z)
	var pending: Array[Vector2i] = []
	var distances := {}
	for r in st.paths.size():
		var pts: PackedVector3Array = st.paths[r]
		var count := ceili(float(pts.size() - 1) / PIECE)
		for k in count:
			var key := Vector2i(r, k)
			var mid := pts[mini(k * PIECE + PIECE / 2, pts.size() - 1)]
			var d := Vector2(mid.x, mid.y).distance_to(here)
			if d < SHOW_R and not pieces.has(key):
				pending.append(key)
				distances[key] = d
			elif d > HIDE_R and pieces.has(key):
				(pieces[key] as Node).queue_free()
				pieces.erase(key)
	# Build the visible bank first even when its river is last in the map.
	pending.sort_custom(func(a: Vector2i, b: Vector2i): return distances[a] < distances[b])
	for i in mini(6, pending.size()):
		var key := pending[i]
		var first := key.y * PIECE
		var mi := MeshInstance3D.new()
		mi.mesh = piece_mesh(st, key.x, first, mini(first + PIECE, st.paths[key.x].size() - 1))
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		pieces[key] = mi

# One piece of river: quads between path points a..b, split at the dips so each stretch keeps its own level.
func piece_mesh(st: Streams, r: int, a: int, b: int) -> ArrayMesh:
	var pts: PackedVector3Array = st.paths[r]
	var wl: PackedFloat32Array = st.widths[r]
	var stv := SurfaceTool.new()
	stv.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Cross-sections: [left, right, s, w, level, speed, rapids]
	var rows: Array = []
	for i in range(a, b + 1):
		var row := section(st, r, i, pts[i].z)
		if i > a:
			# A dip between the previous point and this one: end the upper water at the lip and start the lower there.
			var s0 := pts[i - 1].z
			for dp in st.dips:
				if int(dp["river"]) == r and float(dp["s"]) > s0 and float(dp["s"]) <= pts[i].z:
					var t := (float(dp["s"]) - s0) / (pts[i].z - s0)
					rows.append(lerp_section(st, r, i - 1, t, float(dp["top"])))
					rows.append({"break": true})
					rows.append(lerp_section(st, r, i - 1, t, float(dp["bottom"])))
		rows.append(row)
	for j in rows.size() - 1:
		var p: Dictionary = rows[j]
		var q: Dictionary = rows[j + 1]
		if p.has("break") or q.has("break"):
			continue
		quad(stv, p, q)
	stv.generate_tangents()
	return stv.commit()

func section(st: Streams, r: int, i: int, s: float) -> Dictionary:
	var pts: PackedVector3Array = st.paths[r]
	var wl: PackedFloat32Array = st.widths[r]
	var i0 := clampi(i - 1, 0, pts.size() - 1)
	var i1 := clampi(i + 1, 0, pts.size() - 1)
	var t := Vector2(pts[i1].x - pts[i0].x, pts[i1].y - pts[i0].y).normalized()
	var side := Vector2(-t.y, t.x)
	return make_row(st, r, Vector2(pts[i].x, pts[i].y), side, s, wl[i], st.level_at(r, s))

func lerp_section(st: Streams, r: int, i: int, t: float, level: float) -> Dictionary:
	var pts: PackedVector3Array = st.paths[r]
	var wl: PackedFloat32Array = st.widths[r]
	var j := mini(i + 1, pts.size() - 1)
	var c := Vector2(pts[i].x, pts[i].y).lerp(Vector2(pts[j].x, pts[j].y), t)
	var tan := Vector2(pts[j].x - pts[i].x, pts[j].y - pts[i].y).normalized()
	return make_row(st, r, c, Vector2(-tan.y, tan.x), lerpf(pts[i].z, pts[j].z, t), lerpf(wl[i], wl[j], t), level)

func make_row(st: Streams, r: int, c: Vector2, side: Vector2, s: float, w: float, level: float) -> Dictionary:
	var sm := {"river": r, "s": s, "w": w, "d": 0.0, "tangent": Vector3(side.y, 0.0, -side.x)}
	var speed := st.flow_at(sm).length()
	var rapids := st.rapids_at(r, s)
	var half := w + EDGE
	if st.is_tributary(r):
		# Both confluences and any intermediate crossings tuck under the major river.
		var primary := st.sample(c.x, c.y, true)
		if not primary.is_empty():
			var overlap := float(primary["w"]) + half + Streams.STEP
			level -= 0.02 * (1.0 - smoothstep(overlap, overlap + 12.0, float(primary["d"])))
	return {"l": Vector3(c.x - side.x * half, level, c.y - side.y * half), "r": Vector3(c.x + side.x * half, level, c.y + side.y * half),
		"s": s, "w": w, "speed": speed, "rapids": rapids}

func quad(stv: SurfaceTool, p: Dictionary, q: Dictionary) -> void:
	var verts := [
		[p["l"], -float(p["w"]) - EDGE, p], [p["r"], float(p["w"]) + EDGE, p],
		[q["r"], float(q["w"]) + EDGE, q], [q["l"], -float(q["w"]) - EDGE, q]]
	for k in [0, 2, 1, 0, 3, 2]:
		var v: Array = verts[k]
		var row: Dictionary = v[2]
		stv.set_uv(Vector2(float(v[1]), float(row["s"])))
		stv.set_uv2(Vector2(float(row["w"]), 0.0))
		stv.set_color(Color(float(row["speed"]) / 16.0, float(row["rapids"]), 0.0, 1.0))
		stv.set_normal(Vector3.UP)
		stv.add_vertex(v[0])

const SHADER := """
shader_type spatial;
// Opaque to the renderer, but it shows what lies under it: the ground below is read from the screen,
// bent by the ripples and tinted by how much water the light passes through. Shallow edges are clear,
// the middle of the channel deepens to blue-green, and grazing views turn into reflections of the sky.
render_mode blend_mix, cull_disabled, depth_draw_always, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 deep_color : source_color = vec3(0.045, 0.26, 0.32);
uniform vec3 shoal_color : source_color = vec3(0.19, 0.52, 0.46);
uniform vec3 shallow_tint : source_color = vec3(0.55, 0.85, 0.82);
uniform vec3 foam_color : source_color = vec3(0.93, 0.97, 1.0);
uniform float clarity = 0.32;

varying float speed;
varying float rapids;
varying float half_w;

// A hash that stays smooth for big inputs (the river's "along" coordinate runs into the thousands,
// and the usual sin() hash turns blocky there on graphics cards).
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);   // smoother fade: no creases in the ripples
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	speed = COLOR.r * 16.0;
	rapids = COLOR.g;
	half_w = UV2.x;
}

// FLOW: the surface pattern is not slid along as one sheet (that is what made it look like thin sheets
// sliding over each other). It is carried by the current the way Valve's Left 4 Dead 2 / Portal 2 water
// is: each point's pattern is pushed downstream for a short cycle, then fades out while a second copy,
// half a cycle behind, fades in from a fresh start. Each spot runs its cycle at its own moment (a slow
// noise offsets it), so nothing pulses all at once. And the current is fastest mid-channel and slow at
// the banks, so the pattern shears and stretches like real water instead of moving as one piece.
const float CYCLE = 1.6;        // seconds from a pattern being born to it fading out

// The still pattern of the water: long ridges lying along the current, rounder chop on top, choppier in rapids.
float pattern(vec2 q) {
	float h = 0.0;
	h += (noise(vec2(q.x * 0.35, q.y * 0.12)) - 0.5) * 0.14;   // long, slow swells
	h += (noise(vec2(q.x * 0.9 + 3.1, q.y * 0.35)) - 0.5) * 0.08;  // ridges stretched by the current
	h += (noise(vec2(q.x * 2.1 + 7.7, q.y * 1.2)) - 0.5) * 0.04;   // fine chop
	h += (noise(vec2(q.x * 4.3 + 1.3, q.y * 3.1)) - 0.5) * 0.015;
	return h * (1.0 + rapids * 2.5);
}

// How fast the water moves at this point across the channel: full in the middle, a third at the banks.
float local_speed(float across) {
	float r = clamp(abs(across) / max(half_w, 1.0), 0.0, 1.0);
	return speed * (1.0 - 0.65 * r * r);
}

// One copy of the flowing pattern: where the pattern now under this point started, given the phase.
vec2 carried(vec2 q, float phase, float cycle_no, float sp) {
	vec2 jump = vec2(0.37, 13.21) * cycle_no;   // each new cycle starts from a different part of the pattern
	return q - vec2(0.0, sp * phase * CYCLE) + jump;
}

// Height of the flowing surface, blended from the two copies.
float surf(vec2 q, float t) {
	float sp = local_speed(q.x);
	float off = noise(q * vec2(0.08, 0.03)) * 2.0;   // each spot cycles at its own moment
	float c0 = t / CYCLE + off;
	float c1 = c0 + 0.5;
	float p0 = fract(c0);
	float p1 = fract(c1);
	float w0 = 1.0 - abs(1.0 - 2.0 * p0);   // each copy is strongest mid-cycle, gone at its restart
	float w1 = 1.0 - abs(1.0 - 2.0 * p1);
	float h0 = pattern(carried(q, p0, floor(c0), sp));
	float h1 = pattern(carried(q, p1, floor(c1), sp));
	return (h0 * w0 + h1 * w1) / max(w0 + w1, 0.001);
}

// The same flow for the white streaks, so foam rides the current too.
float streaks(vec2 q, float t) {
	float sp = local_speed(q.x);
	float off = noise(q * vec2(0.08, 0.03) + 5.0) * 2.0;
	float c0 = t / (CYCLE * 1.5) + off;
	float c1 = c0 + 0.5;
	float p0 = fract(c0);
	float p1 = fract(c1);
	float w0 = 1.0 - abs(1.0 - 2.0 * p0);
	float w1 = 1.0 - abs(1.0 - 2.0 * p1);
	vec2 a = q - vec2(0.0, sp * p0 * CYCLE * 1.5) + vec2(0.71, 7.3) * floor(c0);
	vec2 b = q - vec2(0.0, sp * p1 * CYCLE * 1.5) + vec2(0.71, 7.3) * floor(c1);
	float sa = noise(vec2(a.x * 1.3, a.y * 0.3)) * 0.6 + noise(vec2(a.x * 3.1 + 4.0, a.y * 0.8)) * 0.4;
	float sb = noise(vec2(b.x * 1.3, b.y * 0.3)) * 0.6 + noise(vec2(b.x * 3.1 + 4.0, b.y * 0.8)) * 0.4;
	return (sa * w0 + sb * w1) / max(w0 + w1, 0.001);
}

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec2 q = UV;                       // x: units across from the middle, y: units along the river
	float t = mod(TIME, 3600.0);       // kept small so the pattern stays smooth in long sessions
	float e = 0.12;
	float h0 = surf(q, t);
	float hx = surf(q + vec2(e, 0.0), t);
	float hy = surf(q + vec2(0.0, e), t);
	vec3 n = normalize(vec3(-(hx - h0) / e, -(hy - h0) / e, 1.0));
	NORMAL_MAP = n * 0.5 + 0.5;
	float detail = 1.0 - smoothstep(25.0, 125.0, length(VERTEX));
	NORMAL_MAP_DEPTH = mix(0.22, 1.0, detail);

	// How much water the eye looks through to reach the ground behind.
	float surface_depth = -VERTEX.z;
	float thick = max(linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX) - surface_depth, 0.0);
	// Look through the water bent by the ripples, unless that would show something in front of the water.
	vec2 bend = n.xy * 0.035 * clamp(thick * 0.5, 0.0, 1.0) / max(surface_depth * 0.05, 1.0);
	vec2 uv2 = clamp(SCREEN_UV + bend * detail, vec2(0.001), vec2(0.999));
	float thick2 = linear_depth(uv2, INV_PROJECTION_MATRIX) - surface_depth;
	if (thick2 < 0.0) {
		uv2 = SCREEN_UV;
	} else {
		thick = thick2;
	}
	vec3 below = textureLod(screen_tex, uv2, 0.0).rgb;
	float path = thick / max(0.15, VIEW.z);
	float absorb = 1.0 - exp(-path * clarity);
	float channel = 1.0 - smoothstep(0.35, 1.0, abs(q.x) / max(half_w, 1.0));
	vec3 tint = mix(shoal_color, deep_color, smoothstep(0.6, 5.8, path) * (0.55 + 0.45 * channel));
	vec3 seen = mix(below * mix(vec3(1.0), shallow_tint, absorb), tint, absorb);

	// White water: streaks carried downstream (more in the rapids), crests in the rapids, and a lapping
	// line where the water meets the bank or a stone.
	float streak = streaks(q, t);
	float foam = smoothstep(0.8 - rapids * 0.39, 0.96, streak) * (0.25 + rapids * 0.92);
	if (rapids > 0.0) {
		float crest = sin(q.y * 0.9 + noise(vec2(q.x * 0.4, q.y * 0.1)) * 4.0);
		foam += rapids * smoothstep(0.6, 0.95, crest) * smoothstep(0.3, 0.7, streaks(q * vec2(0.6, 1.6) + vec2(20.0, 0.0), t)) * 0.72;
	}
	float shore = 1.0 - smoothstep(0.05, 0.6, thick);
	if (shore > 0.0) {
		foam += shore * smoothstep(0.4, 0.73, streaks(q * vec2(1.5, 4.0) + vec2(40.0, 0.0), t * 1.3)) * 0.78;
	}
	foam += smoothstep(0.66, 0.9, streak) * channel * detail * 0.09;
	foam = clamp(foam, 0.0, 1.0);

	// The ground seen through the water is light passing out of it, so it goes in as emission; the
	// surface's own colour is kept dark so the sun and sky reflections sit on top.
	ALBEDO = mix(deep_color * 0.35 * absorb, foam_color, foam);
	EMISSION = seen * (1.0 - foam) * 0.92;
	ROUGHNESS = mix(0.18 - 0.09 * detail, 0.55, foam);
	SPECULAR = 0.65;
	ALPHA = 1.0;
}
"""
