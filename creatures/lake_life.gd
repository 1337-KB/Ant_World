class_name LakeLife
extends RefCounted

# Freshwater plants on the lake bed. The content code still calls them by their old names:
#   kelp()         pondweed: a few long stems rising toward the light, with narrow wavy leaves along them
#   seagrass()     tape grass (eelgrass): a tuft of long, soft ribbon leaves
#   sea_cabbage()  water milfoil: a bushy clump of stems ringed with fine feathery leaves
# They sway in the current. Pondweed and milfoil are built once (a few variants) and shared.

const SWAY_SHADER := """
shader_type spatial;
render_mode cull_disabled;

uniform vec3 base_color : source_color = vec3(0.1, 0.35, 0.12);
uniform vec3 tip_color : source_color = vec3(0.35, 0.6, 0.2);
uniform bool use_vertex_color = false;   // the mesh carries its own (sRGB) colours
uniform float plant_height = 3.0;
uniform float amplitude = 0.4;
uniform float speed = 1.0;

varying float k;

void vertex() {
	k = clamp(VERTEX.y / plant_height, 0.0, 1.0);
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * speed + origin.x * 0.6 + origin.z * 0.45;
	float bend = k * k;
	VERTEX.x += sin(t + VERTEX.y * 0.9) * amplitude * bend;
	VERTEX.z += cos(t * 0.8 + VERTEX.y * 0.7) * amplitude * 0.6 * bend;
}

void fragment() {
	if (use_vertex_color) {
		ALBEDO = pow(COLOR.rgb, vec3(2.2));
	} else {
		ALBEDO = mix(base_color, tip_color, k);
	}
	ROUGHNESS = 0.6;
	BACKLIGHT = ALBEDO * 0.5;   // thin underwater leaves let the light through
}
"""

static var sway_shader: Shader

static func sway_material(base: Color, tip: Color, height: float, amp: float, speed: float) -> ShaderMaterial:
	if sway_shader == null:
		sway_shader = Shader.new()
		sway_shader.code = SWAY_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sway_shader
	mat.set_shader_parameter("base_color", Vector3(base.r, base.g, base.b))
	mat.set_shader_parameter("tip_color", Vector3(tip.r, tip.g, tip.b))
	mat.set_shader_parameter("plant_height", height)
	mat.set_shader_parameter("amplitude", amp)
	mat.set_shader_parameter("speed", speed)
	return mat

# One upright ribbon, standing on the origin, as a tall plane with many rows so it can bend.
static func ribbon(parent: Node3D, width: float, height: float, rows: int, mat: Material, yaw: float, offset: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = Vector2(width, height)
	pm.subdivide_depth = rows
	pm.center_offset = Vector3(0, height * 0.5, 0)
	mi.mesh = pm
	mi.material_override = mat
	mi.rotation.y = yaw
	mi.position = offset
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

static var pondweed_meshes: Array = []
static var milfoil_meshes: Array = []

static func vc_material(height: float, amp: float, speed: float) -> ShaderMaterial:
	var mat := sway_material(Color.WHITE, Color.WHITE, height, amp, speed)
	mat.set_shader_parameter("use_vertex_color", true)
	return mat

static func hash1(x: float) -> float:
	return FloraModels.hash1(x)

# Pondweed: 3 to 5 thin stems rising from one spot, each with narrow, wavy-edged leaves along it,
# olive low down and fresher green toward the light. Built 1 tall, scaled to the plant's height.
static func pondweed_mesh(variant: int) -> ArrayMesh:
	var b := Flora.Builder.new()
	var stems := 3 + variant % 3
	for s in stems:
		var sa := float(s) * 2.1 + float(variant)
		var lean := Vector3(cos(sa), 0.0, sin(sa)) * 0.08
		var tall := 0.7 + 0.3 * hash1(float(s) * 3.7 + float(variant))
		var foot := Vector3(cos(sa) * 0.06, 0.0, sin(sa) * 0.06)
		var stem_c := Color(0.3, 0.3, 0.14)
		FloraModels.tube(b, [foot, foot + lean * 0.5 + Vector3(0, tall * 0.5, 0), foot + lean + Vector3(0, tall, 0)], 0.01, 0.006, stem_c, stem_c.lightened(0.1), 4, 6)
		var n := 13
		for i in n:
			var t := (float(i) + 0.7) / float(n)
			var at := foot + lean * t + Vector3(0, tall * t, 0)
			var la := sa + float(i) * PI * 0.9
			var dir := Vector3(cos(la), 0.9 - 0.3 * t, sin(la))
			var c0 := Color(0.22, 0.24, 0.1).lerp(Color(0.26, 0.36, 0.12), t)
			var c1 := c0.lerp(Color(0.4, 0.46, 0.18), 0.5)
			FloraModels.leaf(b, at, dir, 0.16 + 0.07 * hash1(float(i) + float(s) * 7.0), 0.032, FloraModels.LANCE, -0.15, 0.05, c0, c1, 0.05, 0.3, null, 6, 3)
	return b.build()

# Water milfoil: a clump of stems, each ringed every little way with whorls of four feathery leaves.
static func milfoil_mesh(variant: int) -> ArrayMesh:
	var b := Flora.Builder.new()
	var stems := 4 + variant % 3
	for s in stems:
		var sa := float(s) * 2.4 + float(variant) * 1.3
		var foot := Vector3(cos(sa), 0.0, sin(sa)) * 0.12
		var lean := Vector3(cos(sa), 0.0, sin(sa)) * 0.15
		var tall := 0.6 + 0.4 * hash1(float(s) * 2.3 + float(variant))
		var stem_c := Color(0.36, 0.26, 0.14)   # milfoil stems are often reddish
		FloraModels.tube(b, [foot, foot + lean * 0.4 + Vector3(0, tall * 0.5, 0), foot + lean + Vector3(0, tall, 0)], 0.008, 0.006, stem_c, stem_c.lerp(Color(0.3, 0.36, 0.14), 0.5), 4, 6)
		var whorls := 8
		for w in whorls:
			var t := (float(w) + 0.5) / float(whorls)
			var at := foot + lean * t * t + Vector3(0, tall * t, 0)
			var c := Color(0.2, 0.28, 0.1).lerp(Color(0.32, 0.42, 0.16), t)
			for k in 4:
				var ka := float(k) * TAU / 4.0 + float(w) * 0.7
				var d := Vector3(cos(ka), 0.35, sin(ka))
				var len := 0.09 * (1.0 - 0.4 * t)
				FloraModels.spike(b, at, d, len, 0.005, c, 3)
				# The fine thread-like segments along each leaf.
				for j in 3:
					var p := at + d.normalized() * len * (0.3 + 0.25 * float(j))
					var sd := d.cross(Vector3.UP).normalized()
					FloraModels.spike(b, p, sd + Vector3(0, 0.3, 0), len * 0.3, 0.003, c.lightened(0.05), 3)
					FloraModels.spike(b, p, -sd + Vector3(0, 0.3, 0), len * 0.3, 0.003, c.lightened(0.05), 3)
	return b.build()

# Pondweed (called kelp for the content code): rises most of the way to the surface.
static func kelp(parent: Node, pos: Vector3, max_height: float, rng: RandomNumberGenerator) -> Node3D:
	if pondweed_meshes.is_empty():
		for v in 4:
			pondweed_meshes.append(pondweed_mesh(v))
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var h := clampf(rng.randf_range(2.0, 5.5), 1.2, maxf(1.2, max_height))
	var mi := MeshInstance3D.new()
	mi.mesh = pondweed_meshes[rng.randi() % pondweed_meshes.size()]
	mi.material_override = vc_material(1.0, rng.randf_range(0.08, 0.14), rng.randf_range(0.6, 0.9))
	mi.scale = Vector3(h * 0.8, h, h * 0.8)
	mi.rotation.y = rng.randf() * TAU
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root

# Tape grass (called seagrass for the content code): long, soft ribbon leaves.
static func seagrass(parent: Node, pos: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var base := Color(0.12, 0.2, 0.08)
	var tip := Color(0.3, 0.42, 0.15).lerp(Color(0.38, 0.44, 0.2), rng.randf())
	for i in 14:
		var bh := rng.randf_range(0.9, 2.4)
		var mat := sway_material(base, tip, bh, rng.randf_range(0.25, 0.45), rng.randf_range(0.8, 1.2))
		ribbon(root, rng.randf_range(0.06, 0.1), bh, 8, mat, rng.randf() * PI,
			Vector3(rng.randf_range(-0.35, 0.35), 0.0, rng.randf_range(-0.35, 0.35)))
	return root

# Water milfoil (called sea_cabbage for the content code): a bushy clump about knee high to a fish.
static func sea_cabbage(parent: Node, pos: Vector3, rng: RandomNumberGenerator) -> Node3D:
	if milfoil_meshes.is_empty():
		for v in 3:
			milfoil_meshes.append(milfoil_mesh(v))
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var h := rng.randf_range(0.9, 1.8)
	var mi := MeshInstance3D.new()
	mi.mesh = milfoil_meshes[rng.randi() % milfoil_meshes.size()]
	mi.material_override = vc_material(1.0, rng.randf_range(0.06, 0.1), rng.randf_range(0.7, 1.0))
	mi.scale = Vector3(h * 1.3, h, h * 1.3)
	mi.rotation.y = rng.randf() * TAU
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root
