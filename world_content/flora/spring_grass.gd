class_name SpringGrass
extends Node3D

# A spring grass blade: a tall blade of grass bent right over by the weight of a big dew drop at its tip,
# which rests near the ground. Step onto the drop and press Space: you knock the drop off, the blade
# snaps upright and flings you far through the air (you steer a little while you fly, and you get a
# sip of the dew). Then a new drop slowly gathers and bends the blade back down, ready again.
#
# The blade is one shared mesh, bent in the shader: `bend` 1 is bowed over to the ground, 0 is upright.
# Springs (managers/springs.gd) checks for the ant near a tip and does the launch.

const LENGTH := 4.6          # the blade, from root to tip
const ARC := 2.9             # how far round (radians) the blade curls when fully bent
const REST_BEND := 0.12      # how bent it stays once the drop is gone
const SNAP_TIME := 1.6       # the blade wobbles upright for this long...
const REGROW_TIME := 9.0     # ...then a new drop gathers and bends it back down over this long
const DROP_R := 0.34

enum {READY, SNAP, REGROW}

var state := READY
var timer := 0.0
var bend := 1.0
var biome := 0
var blade: MeshInstance3D
var drop: MeshInstance3D

static var blade_mesh: ArrayMesh
static var drop_mesh: SphereMesh
static var drop_mat: StandardMaterial3D
static var mats := {}
static var shader: Shader

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://visuals/region_tint.gdshaderinc"

instance uniform float bend = 1.0;
uniform float blade_len = 4.6;
uniform float arc = 2.9;
uniform vec3 base_col : source_color = vec3(0.2, 0.36, 0.1);
uniform vec3 tip_col : source_color = vec3(0.5, 0.66, 0.24);

varying float t;
varying vec2 gxz;

void vertex() {
	t = clamp(VERTEX.y / blade_len, 0.0, 1.0);
	// A little sway in the wind, more toward the tip.
	vec3 o = MODEL_MATRIX[3].xyz;
	gxz = o.xz;
	float a = bend * arc + sin(TIME * 1.7 + o.x * 0.3 + o.z * 0.2) * 0.04 * (1.0 - bend * 0.7);
	float phi = a * t;
	if (abs(a) > 0.0005) {
		float r = blade_len / a;
		VERTEX = vec3(VERTEX.x, r * sin(phi), -r * (1.0 - cos(phi)));
	}
	NORMAL = vec3(0.0, sin(phi), cos(phi)) * sign(NORMAL.z + 0.0001);
}

void fragment() {
	float rib = 1.0 - smoothstep(0.0, 0.12, abs(UV.x * 2.0 - 1.0));
	vec3 col = mix(base_col, tip_col, smoothstep(0.0, 0.9, t));
	col = mix(col, col * 1.35, rib * 0.6);
	col *= 0.85 + 0.15 * smoothstep(0.0, 0.3, 1.0 - abs(UV.x * 2.0 - 1.0));
	ALBEDO = rt_ground(col, gxz);
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
	BACKLIGHT = col * 0.5;
}
"""

# Blade colours by biome: forest, desert, highlands, tundra, swamp, savanna, plains.
const COLOURS := [
	[Color(0.18, 0.34, 0.1), Color(0.46, 0.64, 0.22)],
	[Color(0.45, 0.42, 0.25), Color(0.75, 0.68, 0.42)],
	[Color(0.24, 0.34, 0.14), Color(0.52, 0.6, 0.3)],
	[Color(0.4, 0.4, 0.28), Color(0.78, 0.76, 0.6)],
	[Color(0.14, 0.28, 0.1), Color(0.36, 0.52, 0.2)],
	[Color(0.5, 0.44, 0.2), Color(0.86, 0.76, 0.42)],
	[Color(0.2, 0.38, 0.1), Color(0.52, 0.7, 0.24)],
]

func _ready() -> void:
	Registry.add(self, "springs")
	setup_shared()
	blade = MeshInstance3D.new()
	blade.mesh = blade_mesh
	blade.material_override = material(biome)
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade.extra_cull_margin = LENGTH
	blade.visibility_range_end = Main.GRASS_FADE_END
	blade.visibility_range_end_margin = 10.0
	blade.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(blade)
	drop = MeshInstance3D.new()
	drop.mesh = drop_mesh
	drop.material_override = drop_mat
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drop.visibility_range_end = Main.GRASS_FADE_END
	add_child(drop)
	apply_bend()
	set_process(false)

static func setup_shared() -> void:
	if blade_mesh != null:
		return
	shader = Shader.new()
	shader.code = SHADER
	# A straight blade standing along +Y: a strip that narrows to a point, with a shallow groove down the middle.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 18
	for i in rows + 1:
		var u := float(i) / float(rows)
		var half := 0.5 * (1.0 - pow(u, 2.2)) * (0.7 + 0.3 * sqrt(minf(u * 8.0, 1.0))) + 0.004
		for k in 3:
			var x := (float(k) - 1.0) * half
			st.set_uv(Vector2(float(k) * 0.5, u))
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(Vector3(x, u * LENGTH, -0.03 if k == 1 else 0.0))
	for i in rows:
		for k in 2:
			var a := i * 3 + k
			st.add_index(a); st.add_index(a + 3); st.add_index(a + 1)
			st.add_index(a + 1); st.add_index(a + 3); st.add_index(a + 4)
	blade_mesh = st.commit()
	drop_mesh = SphereMesh.new()
	drop_mesh.radius = DROP_R
	drop_mesh.height = DROP_R * 1.8
	drop_mesh.radial_segments = 14
	drop_mesh.rings = 7
	drop_mat = StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.82, 0.92, 1.0, 0.4)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.roughness = 0.02
	drop_mat.metallic_specular = 1.0
	drop_mat.rim_enabled = true
	drop_mat.rim = 1.0
	drop_mat.emission_enabled = true
	drop_mat.emission = Color(0.5, 0.7, 0.9)
	drop_mat.emission_energy_multiplier = 0.25   # a little sparkle so you can spot it

static func material(b: int) -> ShaderMaterial:
	b = clampi(b, 0, COLOURS.size() - 1)
	if mats.has(b):
		return mats[b]
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("blade_len", LENGTH)
	m.set_shader_parameter("arc", ARC)
	m.set_shader_parameter("base_col", COLOURS[b][0])
	m.set_shader_parameter("tip_col", COLOURS[b][1])
	mats[b] = m
	return m

# Where the blade's tip is, in the blade's own space, for a given bend (the same curve the shader draws).
static func tip_at(b: float) -> Vector3:
	var a := b * ARC
	if absf(a) < 0.0005:
		return Vector3(0, LENGTH, 0)
	var r := LENGTH / a
	return Vector3(0, r * sin(a), -r * (1.0 - cos(a)))

# Where the dew drop sits, in the world.
func tip_world() -> Vector3:
	return global_transform * (tip_at(bend) + Vector3(0, DROP_R * 0.6, 0))

func ready_to_launch() -> bool:
	return state == READY

func apply_bend() -> void:
	blade.set_instance_shader_parameter("bend", bend)
	drop.position = tip_at(bend) + Vector3(0, DROP_R * 0.6, 0)

# The ant knocked the drop off: the blade snaps up.
func release() -> void:
	state = SNAP
	timer = 0.0
	drop.visible = false
	set_process(true)

func _process(delta: float) -> void:
	timer += delta
	if state == SNAP:
		# A springy whip upright, wobbling and settling.
		var w := exp(-3.2 * timer) * cos(11.0 * timer)
		bend = REST_BEND + (1.0 - REST_BEND) * w
		if timer >= SNAP_TIME:
			state = REGROW
			timer = 0.0
			drop.visible = true
	elif state == REGROW:
		# The new drop swells and its weight bows the blade back down.
		var f := clampf(timer / REGROW_TIME, 0.0, 1.0)
		var e := f * f * (3.0 - 2.0 * f)
		bend = lerpf(REST_BEND, 1.0, e)
		drop.scale = Vector3.ONE * lerpf(0.25, 1.0, sqrt(f))
		if f >= 1.0:
			state = READY
			drop.scale = Vector3.ONE
			set_process(false)
	apply_bend()
