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
	var built := 0
	for r in st.paths.size():
		var pts: PackedVector3Array = st.paths[r]
		var count := ceili(float(pts.size() - 1) / PIECE)
		for k in count:
			var key := Vector2i(r, k)
			var mid := pts[mini(k * PIECE + PIECE / 2, pts.size() - 1)]
			var d := Vector2(mid.x, mid.y).distance_to(here)
			if d < SHOW_R and not pieces.has(key) and built < 6:
				var mi := MeshInstance3D.new()
				mi.mesh = piece_mesh(st, r, k * PIECE, mini(k * PIECE + PIECE, pts.size() - 1))
				mi.material_override = mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
				pieces[key] = mi
				built += 1
			elif d > HIDE_R and pieces.has(key):
				(pieces[key] as Node).queue_free()
				pieces.erase(key)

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

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 deep_color : source_color = vec3(0.08, 0.32, 0.40);
uniform vec3 shallow_tint : source_color = vec3(0.55, 0.85, 0.82);
uniform vec3 foam_color : source_color = vec3(0.93, 0.97, 1.0);
uniform float clarity = 0.4;         // how fast light fades with depth (higher is murkier)

varying float speed;
varying float rapids;
varying float half_w;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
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

// The water's surface height at (across, along): long swells carried downstream, cross ripples and
// a little fine chop, all rougher in the rapids.
float surf(vec2 q, float t) {
	float along = q.y - t * speed;
	float h = 0.0;
	h += sin(along * 0.55 + q.x * 0.18) * 0.06;
	h += sin(along * 0.9 - q.x * 0.35 + 1.7) * 0.04;
	h += sin(along * 1.7 + q.x * 0.8 + t * 0.6) * 0.02;
	h += (noise(vec2(q.x * 0.45, along * 0.3)) - 0.5) * 0.10;
	h += (noise(vec2(q.x * 1.3 + 9.0, along * 0.9)) - 0.5) * 0.05;
	return h * (1.0 + rapids * 2.5);
}

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec2 q = UV;                       // x: units across from the middle, y: units along the river
	float t = TIME;
	float e = 0.12;
	float h0 = surf(q, t);
	float hx = surf(q + vec2(e, 0.0), t);
	float hy = surf(q + vec2(0.0, e), t);
	vec3 n = normalize(vec3(-(hx - h0) / e, -(hy - h0) / e, 1.0));
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;

	// How much water the eye looks through to reach the ground behind.
	float surface_depth = -VERTEX.z;
	float thick = max(linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX) - surface_depth, 0.0);
	// Look through the water bent by the ripples, unless that would show something in front of the water.
	vec2 bend = n.xy * 0.035 * clamp(thick * 0.5, 0.0, 1.0) / max(surface_depth * 0.05, 1.0);
	vec2 uv2 = SCREEN_UV + bend;
	float thick2 = linear_depth(uv2, INV_PROJECTION_MATRIX) - surface_depth;
	if (thick2 < 0.0) {
		uv2 = SCREEN_UV;
	} else {
		thick = thick2;
	}
	vec3 below = textureLod(screen_tex, uv2, 0.0).rgb;
	float absorb = 1.0 - exp(-thick * clarity);
	vec3 seen = mix(below * shallow_tint, deep_color, absorb);

	// White water: streaks carried downstream (more in the rapids), crests in the rapids, and a lapping
	// line where the water meets the bank or a stone.
	float along = q.y - t * speed;
	float streak = noise(vec2(q.x * 1.3, along * 0.35)) * 0.6 + noise(vec2(q.x * 3.1 + 4.0, along * 0.9)) * 0.4;
	float foam = smoothstep(0.8 - rapids * 0.45, 0.96, streak) * (0.25 + rapids * 1.2);
	float crest = sin(q.y * 0.9 + noise(vec2(q.x * 0.4, q.y * 0.1)) * 4.0);
	foam += rapids * smoothstep(0.6, 0.95, crest) * smoothstep(0.3, 0.7, noise(vec2(q.x * 0.8, along * 0.5))) * 0.9;
	float shore = 1.0 - smoothstep(0.0, 0.45, thick);
	foam += shore * smoothstep(0.35, 0.75, noise(vec2(q.x * 2.0, along * 1.2) + t * 0.3)) * 0.8;
	foam = clamp(foam, 0.0, 1.0);

	// The ground seen through the water is light passing out of it, so it goes in as emission; the
	// surface's own colour is kept dark so the sun and sky reflections sit on top.
	ALBEDO = mix(deep_color * 0.35 * absorb, foam_color, foam);
	EMISSION = seen * (1.0 - foam) * 0.92;
	ROUGHNESS = mix(0.04, 0.55, foam);
	SPECULAR = 0.65;
	ALPHA = 1.0;
}
"""
