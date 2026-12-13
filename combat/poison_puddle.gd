class_name PoisonPuddle
extends Node3D

# A puddle of acid on the ground. Standing in it hurts every second. It dries up after a while.
# Jumping does not help: get out of it.
#
# It looks like spilt liquid, not a flat disc: an uneven, lobed edge with a few stray splashes around
# it, darker and deeper in the middle and paler at the rim, with a wet shine that ripples slowly. It
# spreads out from where the glob hit, bubbles and gives off a faint vapour while it lasts, then
# shrinks and fades as it dries. It hurts only as far as it has spread.

const RADIUS := 2.8
const LIFE := 6.0
const DPS := 7.0
const SPREAD_TIME := 0.3
const DRY_TIME := 1.2      # the last part of its life, when it shrinks away

const SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float seed = 0.0;
uniform float grow = 1.0;    // 0 to 1 as it spreads out, back down as it dries
uniform float fade = 1.0;
uniform vec3 deep : source_color = vec3(0.14, 0.19, 0.04);
uniform vec3 rim : source_color = vec3(0.4, 0.47, 0.13);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	vec2 dir = c / max(r, 0.0001);
	// A lobed outline: how far the liquid reaches changes with direction.
	float reach = (0.6 + 0.36 * fbm(dir * 1.7 + seed * 13.0)) * grow;
	float d = r - reach;
	float body = 1.0 - smoothstep(-0.02, 0.0, d);
	// A few stray splashes just outside the edge.
	float splash = step(0.74, fbm(c * 7.0 + seed * 5.0)) * (1.0 - smoothstep(reach, reach * 1.3, r)) * step(0.0, d);
	float a = max(body, splash);
	if (a < 0.02) {
		discard;
	}
	float depth = clamp(-d / max(reach, 0.05) * 2.5, 0.0, 1.0);   // deeper towards the middle
	vec3 col = mix(rim, deep, depth);
	ALBEDO = col;
	EMISSION = col * 0.05;    // just enough to be seen in a dark tunnel
	// A slow ripple across the wet surface.
	vec2 rp = c * 4.0 + vec2(TIME * 0.35, -TIME * 0.25) + seed;
	float e = 0.05;
	float nx = noise(rp + vec2(e, 0.0)) - noise(rp - vec2(e, 0.0));
	float ny = noise(rp + vec2(0.0, e)) - noise(rp - vec2(0.0, e));
	NORMAL_MAP = vec3(0.5 + nx * 1.6, 0.5 + ny * 1.6, 1.0);
	ROUGHNESS = 0.05;
	SPECULAR = 0.7;
	ALPHA = a * fade * mix(0.42, 0.82, depth);   // thin at the edge, so the ground shows through
}
"""
static var shader: Shader

var ant: Ant
var age := 0.0
var mat: ShaderMaterial
var bubbles: CPUParticles3D
var vapour: CPUParticles3D

# It dries up on time even where its region has gone to sleep (you walked off).
func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready() -> void:
	if shader == null:
		shader = Shader.new()
		shader.code = SHADER
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(RADIUS * 2.3, RADIUS * 2.3)   # room for the lobes and stray splashes
	mat = ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("seed", randf() * 10.0)
	mat.set_shader_parameter("grow", 0.0)
	mat.render_priority = -1
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.06
	mi.rotation.y = randf() * TAU
	add_child(mi)
	bubbles = make_bubbles()
	add_child(bubbles)
	vapour = make_vapour()
	add_child(vapour)

# Little bubbles that swell on the surface and pop.
func make_bubbles() -> CPUParticles3D:
	var c := Color(0.78, 0.86, 0.45)
	var p := CPUParticles3D.new()
	p.amount = 16
	p.lifetime = 0.7
	p.local_coords = false
	p.mesh = LiquidStream.drop_mesh(c, 0.06)
	p.color_ramp = Effects.ramp([Color(c.r, c.g, c.b, 0.0), Color(c.r, c.g, c.b, 0.75), Color(c.r, c.g, c.b, 0.0)])
	p.scale_amount_curve = Effects.curve([0.2, 1.0, 1.4, 0.0])
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(RADIUS * 0.55, 0.01, RADIUS * 0.55)   # flat on the surface
	p.direction = Vector3.UP
	p.spread = 10.0
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.15
	p.gravity = Vector3.ZERO
	p.position.y = 0.08
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

# A faint sickly haze rising off it.
func make_vapour() -> CPUParticles3D:
	var c := Color(0.62, 0.72, 0.3)
	var p := Effects.make(10, 2.2, 1.6, false, [Color(c.r, c.g, c.b, 0.0), Color(c.r, c.g, c.b, 0.16), Color(c.r, c.g, c.b, 0.0)], [0.5, 1.0, 1.6])
	(p.mesh as QuadMesh).material = Effects.wisp_material(Color(1, 1, 1, 1), 1.0, 0.05, 0.4, Vector2(0.15, 0.9))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = RADIUS * 0.6
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.5
	p.gravity = Vector3(0, 0.1, 0)
	p.position.y = 0.3
	return p

func _physics_process(delta: float) -> void:
	age += delta
	if age > LIFE:
		queue_free()
		return
	# Spreads out quickly, then shrinks and fades as it dries.
	var spread := ease(clampf(age / SPREAD_TIME, 0.0, 1.0), 0.4)
	var dry := clampf((LIFE - age) / DRY_TIME, 0.0, 1.0)
	var grow := spread * lerpf(0.45, 1.0, dry)
	mat.set_shader_parameter("grow", grow)
	mat.set_shader_parameter("fade", dry)
	if age > LIFE - DRY_TIME:
		bubbles.emitting = false
		vapour.emitting = false
	if is_instance_valid(ant):
		var off := ant.global_position - global_position
		if Vector2(off.x, off.z).length() < RADIUS * maxf(grow, 0.3) and absf(off.y) < 1.5:   # it hurts only where it has reached
			ant.take_damage(DPS * delta)
