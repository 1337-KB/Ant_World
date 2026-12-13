class_name DragonflyModel
extends Node3D

# A common green darner (Anax junius), built in code. Faces -Z, about 6.2 units long, wingspan about 7.
#
#   head      dominated by two huge green compound eyes that meet on top, a green face with a dark
#             "bull's-eye" spot on a blue forehead, and tiny bristle antennae
#   thorax    short, thick and green, tilted back, with the legs folded forward beneath it
#   abdomen   long and slender like a darning needle: green first segment, bright blue middle
#             segments, then darker toward the tip, with a black stripe along the top that widens
#             toward the end, and a pair of claspers at the tip
#   wings     four long clear wings with a network of dark veins, a dark leading edge and a dark
#             pterostigma near each tip; the hind wings are broader at the base
#
# Dragonfly.gd flaps the wing pivots (rotation.z) listed in `wings`.

const WING_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_always;
uniform vec4 tint : source_color = vec4(0.88, 0.92, 0.95, 0.14);
uniform vec4 vein : source_color = vec4(0.1, 0.1, 0.09, 0.85);
uniform vec4 stigma : source_color = vec4(0.32, 0.22, 0.1, 0.95);
uniform float amber = 0.0;
void fragment() {
	// UV.x runs from the wing root to the tip, UV.y from the leading edge to the trailing edge.
	vec2 uv = UV;
	float lines = abs(fract(uv.y * 6.0 + uv.x * 0.7) - 0.5);
	float v = (1.0 - smoothstep(0.0, 0.05, lines)) * 0.75;
	float cross = abs(fract(uv.x * 34.0 + uv.y * 4.0) - 0.5);
	v = max(v, (1.0 - smoothstep(0.0, 0.045, cross)) * 0.5);
	v = max(v, 1.0 - smoothstep(0.0, 0.045, uv.y));   // the costa, the thick leading edge
	v = max(v, (1.0 - smoothstep(0.0, 0.03, abs(uv.x - 0.48))) * step(uv.y, 0.25) * 0.8);   // the nodus
	vec4 col = mix(tint, vein, v);
	float st = step(0.83, uv.x) * step(uv.x, 0.9) * step(uv.y, 0.09);
	col = mix(col, stigma, st);
	col.rgb = mix(col.rgb, vec3(0.75, 0.6, 0.3), amber * (1.0 - smoothstep(0.0, 0.25, uv.x)) * (1.0 - v));
	ALBEDO = col.rgb;
	ALPHA = col.a;
	ROUGHNESS = 0.12;
	SPECULAR = 0.9;
	RIM = 0.4;
}
"""

const GREEN := Color(0.32, 0.62, 0.28)
const BLUE := Color(0.18, 0.48, 0.82)
const DARK := Color(0.07, 0.08, 0.07)

var wings: Array = []         # each: {"node": Node3D, "side": float}
var shell_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
static var wing_shader: Shader
static var wing_mats := {}    # hind wing or not -> the shared wing material
static var wing_meshes := {}  # "side:hind" -> the shared wing mesh, so a new dragonfly builds none

func _ready() -> void:
	BugParts.begin("dragonfly")
	shell_mat = BugParts.chitin(Color.WHITE, 0.32, 0.45, 0.1)
	eye_mat = BugParts.eye(Color(0.25, 0.55, 0.35), Color(0.1, 0.4, 0.25), 0.25)
	eye_mat.normal_enabled = true
	eye_mat.normal_texture = BugParts.scales()
	eye_mat.normal_scale = 0.35
	eye_mat.uv1_triplanar = true
	eye_mat.uv1_scale = Vector3.ONE * 6.0
	build_head()
	build_thorax()
	build_abdomen()
	BugParts.end()
	build_wings()

func build_head() -> void:
	# Two huge eyes meeting along the top of the head.
	for side in [-1.0, 1.0]:
		var e := BugParts.add(self, BugParts.ellipsoid(0.42, 0.5, 0.44, Color.WHITE, 24, 16), eye_mat, Vector3(side * 0.28, 0.12, -1.42))
		e.rotation.z = side * -0.25
	# The face below the eyes: green, with a blue forehead and a dark spot.
	BugParts.add(self, BugParts.ellipsoid(0.3, 0.28, 0.2, GREEN * 1.2), shell_mat, Vector3(0, -0.08, -1.66))
	BugParts.add(self, BugParts.ellipsoid(0.2, 0.12, 0.12, BLUE), shell_mat, Vector3(0, 0.18, -1.72))
	BugParts.add(self, BugParts.ellipsoid(0.06, 0.05, 0.03, DARK), shell_mat, Vector3(0, 0.2, -1.83))
	BugParts.add(self, BugParts.ellipsoid(0.16, 0.12, 0.12, Color(0.55, 0.6, 0.3)), shell_mat, Vector3(0, -0.3, -1.66))   # mouthparts
	for side in [-1.0, 1.0]:
		var ant := BugParts.add(self, BugParts.limb(0.22, [0.0, 0.025, 1.0, 0.008], DARK), shell_mat)
		BugParts.place(ant, Vector3(side * 0.08, 0.28, -1.75), Vector3(side * 0.16, 0.44, -1.9))

func build_thorax() -> void:
	# Short, thick, green, tilted back, with two dark stripes on each side.
	var th := BugParts.shape(26, 26,
		func(t: float) -> Vector3: return Vector3(0, 0.05 + 0.12 * t, lerpf(-1.12, 0.32, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)), 0.0))
			return Vector2(0.5 * r, 0.55 * r),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var x := absf(cos(a))
			var stripe := (1.0 - smoothstep(0.02, 0.06, absf(t - 0.42 - 0.15 * sin(a)))) + (1.0 - smoothstep(0.02, 0.05, absf(t - 0.7 - 0.1 * sin(a))))
			var c := GREEN.lerp(DARK, clampf(stripe, 0.0, 1.0) * smoothstep(0.5, 0.8, x))
			return c * (0.7 if sin(a) < -0.3 else 1.0), 2.0)
	BugParts.add(self, th, shell_mat)
	# Legs folded forward under the thorax, dark and spiny.
	for i in 3:
		for side in [-1.0, 1.0]:
			var a := Vector3(side * 0.15, -0.38, -0.85 + 0.25 * float(i))
			var k := a + Vector3(side * 0.28, -0.25, -0.1)
			var f := k + Vector3(-side * 0.05, -0.1, -0.5)
			var s1 := BugParts.add(self, BugParts.limb(a.distance_to(k), [0.0, 0.05, 1.0, 0.035], DARK), shell_mat)
			BugParts.place(s1, a, k)
			var s2 := BugParts.add(self, BugParts.limb(k.distance_to(f), [0.0, 0.035, 1.0, 0.015], DARK, DARK, 0, 3), shell_mat)
			BugParts.place(s2, k, f)

func build_abdomen() -> void:
	# Ten slender segments: green, then bright blue, then darker toward the tip, with a black stripe on top.
	var ab := BugParts.shape(120, 18,
		func(t: float) -> Vector3: return Vector3(0, 0.1 - 0.12 * t, lerpf(0.25, 4.65, t)),
		func(t: float) -> Vector2:
			var r := lerpf(0.3, 0.15, smoothstep(0.0, 0.25, t)) * (1.0 + 0.15 * smoothstep(0.8, 1.0, t))
			r *= sqrt(clampf((1.0 - t) * 40.0, 0.0, 1.0))
			var seg := fposmod(t * 10.0, 1.0)
			r *= 1.0 - 0.08 * (1.0 - smoothstep(0.0, 0.1, seg))   # a narrow joint at each segment
			return Vector2(r, r * 1.05),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var seg := floori(t * 10.0)
			var c := GREEN
			if seg >= 1 and seg <= 5:
				c = BLUE
			elif seg >= 6:
				c = GREEN.lerp(DARK, 0.4 + 0.08 * float(seg - 6))
			# The black stripe along the top, widening toward the tip.
			var width := lerpf(0.2, 0.75, t)
			if absf(cos(a)) < width and sin(a) > 0.0:
				c = c.lerp(DARK, 0.85)
			if fposmod(t * 10.0, 1.0) < 0.06:
				c = DARK   # the joint rings
			return c * (0.75 if sin(a) < -0.4 else 1.0), 2.0)
	BugParts.add(self, ab, shell_mat)
	for side in [-1.0, 1.0]:
		var cl := BugParts.add(self, BugParts.limb(0.32, [0.0, 0.05, 1.0, 0.01], DARK), shell_mat)
		BugParts.place(cl, Vector3(side * 0.05, -0.42, 4.6), Vector3(side * 0.12, -0.46, 4.9))

# A wing as a fine grid, with UVs for the vein shader. Its origin is the hinge; it reaches out along X.
static func wing_mesh(side: float, span: float, chord_base: float, chord_mid: float, sweep: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 28
	var nv := 6
	for i in nu + 1:
		var u := float(i) / float(nu)
		var chord := lerpf(chord_base, chord_mid, smoothstep(0.0, 0.3, u)) * sqrt(maxf(1.0 - pow(u, 4.0), 0.0))
		chord = maxf(chord, 0.03)
		var lead := -0.12 + sweep * u * u
		for j in nv + 1:
			var v := float(j) / float(nv)
			st.set_uv(Vector2(u, v))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(side * span * u, 0.02 * sin(PI * u), lead + chord * v))
	for i in nu:
		for j in nv:
			var a := i * (nv + 1) + j
			var b := a + 1
			var c := a + nv + 1
			var d := c + 1
			st.add_index(a); st.add_index(c); st.add_index(b)
			st.add_index(b); st.add_index(c); st.add_index(d)
	return st.commit()

func build_wings() -> void:
	if wing_shader == null:
		wing_shader = Shader.new()
		wing_shader.code = WING_SHADER
	for hind in [false, true]:
		if not wing_mats.has(hind):
			var shared := ShaderMaterial.new()
			shared.shader = wing_shader
			shared.set_shader_parameter("amber", 0.35 if hind else 0.15)
			wing_mats[hind] = shared
		var mat: ShaderMaterial = wing_mats[hind]
		for side in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.position = Vector3(side * 0.28, 0.42, -0.6 if not hind else 0.05)
			add_child(pivot)
			var key := "%d:%s" % [int(side), str(hind)]
			if not wing_meshes.has(key):
				var span := 3.3 if not hind else 3.2
				wing_meshes[key] = wing_mesh(side, span, 0.6 if not hind else 1.05, 0.75 if not hind else 0.82, 0.15)
			var w := MeshInstance3D.new()
			w.mesh = wing_meshes[key]
			w.material_override = mat
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(w)
			wings.append({"node": pivot, "side": side})

func animate(delta: float) -> void:
	# For the viewer only: Dragonfly.gd flaps the wings itself.
	var flap := sin(Time.get_ticks_msec() / 1000.0 * 40.0) * 0.4
	for w: Dictionary in wings:
		(w["node"] as Node3D).rotation.z = flap * float(w["side"])
