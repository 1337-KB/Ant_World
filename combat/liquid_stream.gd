class_name LiquidStream
extends Node3D

# A spray of liquid: the acid spray (G) and the water douse (J).
#
# Not a solid jet: the liquid bursts out of the ant as a fan of drops, big and small, flying at different
# speeds so the spray stretches and spreads as it goes, with a fine mist hanging in the air just in front of
# the ant. The drops are lit little beads (not glowing sprites), so they catch the light like real liquid.
# Where the middle of the spray lands it splashes (abilities.gd), spread over the patch the fan covers.

const SPREAD := 15.0          # degrees: how wide the fan opens
const DROP_R := 0.034         # size of a drop (they are scaled 0.5 to 2.0 times this)

var drops: CPUParticles3D     # the fan of drops
var fine: CPUParticles3D      # a few smaller, faster drops, so the spray looks dense in the middle
var mist: CPUParticles3D      # the fine haze at the ant's mouth
var gravity := 4.0
var speed := 15.0
var reach := 10.0
var flight := 0.6             # seconds a drop takes to fly the whole reach
var on := false
var on_time := 0.0            # seconds since this burst of spraying started
var hit := Vector3.INF        # where the middle of the spray lands, or INF if it runs out in the air
var hit_normal := Vector3.UP
var hit_time := 0.0           # how long a drop takes to get there

# kind: "acid" or "water".
func setup(kind: String) -> void:
	top_level = true
	var col := Color(0.84, 0.82, 0.5) if kind == "acid" else Color(0.74, 0.84, 0.94)
	drops = make_drops(col, 180, DROP_R, 1.0)
	fine = make_drops(col, 160, DROP_R * 0.5, 0.75)
	mist = make_mist(col)
	for p in [drops, fine, mist]:
		add_child(p)

# A see-through, shiny bead material. Its colour (and fading) comes from the particle colour.
static func drop_material(col: Color) -> StandardMaterial3D:
	var dm := StandardMaterial3D.new()
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.vertex_color_use_as_albedo = true
	dm.albedo_color = Color(1, 1, 1, 1)
	dm.roughness = 0.12
	dm.metallic_specular = 0.7
	return dm

# stretch > 1 draws it drawn out along its flight (the particles turn their long axis along their velocity).
static func drop_mesh(col: Color, r: float, stretch: float = 1.0) -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0 * stretch
	sm.radial_segments = 8
	sm.rings = 5
	sm.material = drop_material(col)
	return sm

func make_drops(col: Color, count: int, r: float, alpha: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = 0.6
	p.local_coords = false
	p.emitting = false
	p.mesh = drop_mesh(col, r, 1.8)
	p.particle_flag_align_y = true   # each drop drawn out along the way it flies
	p.direction = Vector3(0, 0, -1)
	p.spread = SPREAD
	p.scale_amount_min = 0.5
	p.scale_amount_max = 2.0
	p.damping_min = 0.5
	p.damping_max = 2.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.04
	var c0 := Color(col.r, col.g, col.b, 0.0)
	var c1 := Color(col.r, col.g, col.b, 0.6 * alpha)
	var c2 := Color(col.r, col.g, col.b, 0.45 * alpha)
	p.color_ramp = Effects.ramp([c0, c1, c2, c2, Color(col.r, col.g, col.b, 0.0)])
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

# A faint haze right at the ant: it bursts out, slows almost at once and spreads, then fades.
func make_mist(col: Color) -> CPUParticles3D:
	var c0 := Color(col.r, col.g, col.b, 0.0)
	var c1 := Color(col.r, col.g, col.b, 0.1)
	var p := Effects.make(24, 0.4, 0.35, false, [c0, c1, Color(col.r, col.g, col.b, 0.03), c0], [0.4, 1.0, 1.8])
	p.emitting = false
	p.direction = Vector3(0, 0, -1)
	p.spread = SPREAD * 1.6
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.damping_min = 9.0
	p.damping_max = 14.0
	p.gravity = Vector3.ZERO
	return p

# How fast and far this spray goes. The drops fly about as far as the spray's reach.
func set_power(launch_speed: float, fall: float, max_reach: float) -> void:
	speed = launch_speed
	gravity = fall
	reach = max_reach
	flight = reach / speed
	for p in [drops, fine]:
		p.gravity = Vector3(0, -gravity, 0)
		p.lifetime = flight * 1.15
	drops.initial_velocity_min = speed * 0.62   # slow and fast drops together: the spray stretches as it flies
	drops.initial_velocity_max = speed * 1.08
	fine.initial_velocity_min = speed * 0.85
	fine.initial_velocity_max = speed * 1.1

# Called every frame. Returns where the middle of the spray lands (Vector3.INF if it does not reach anything).
func update(delta: float, spraying: bool, origin: Vector3, aim: Vector3, up_dir: Vector3, space: PhysicsDirectSpaceState3D, exclude: Array) -> Vector3:
	if spraying and not on:
		on_time = 0.0
	on = spraying
	if on:
		var t := Transform3D(Basis.looking_at(aim, up_dir), origin)
		for p in [drops, fine, mist]:
			(p as Node3D).global_transform = t   # aim first, so no drop starts from the wrong place
	for p in [drops, fine, mist]:
		(p as CPUParticles3D).emitting = on
	if not on:
		return Vector3.INF   # the drops already in the air fly on and land by themselves
	on_time += delta
	find_landing(origin, aim, space, exclude)
	# The first drops need a moment to get there.
	if hit != Vector3.INF and on_time >= hit_time:
		return hit
	return Vector3.INF

# Follows the arc of a middle-speed drop to where it first hits something solid.
func find_landing(origin: Vector3, aim: Vector3, space: PhysicsDirectSpaceState3D, exclude: Array) -> void:
	hit = Vector3.INF
	var v := aim * speed * 0.85
	var g := Vector3(0, -gravity, 0)
	const STEPS := 14
	var dt := flight / float(STEPS)
	var p := origin
	for i in range(1, STEPS + 1):
		var t := dt * float(i)
		var q := origin + v * t + g * (0.5 * t * t)
		var ray := PhysicsRayQueryParameters3D.create(p, q)
		ray.collision_mask = 1
		ray.exclude = exclude
		var res := space.intersect_ray(ray)
		if not res.is_empty():
			hit = res["position"]
			hit_normal = res["normal"]
			hit_time = t
			return
		p = q

# A spot somewhere in the patch the spray covers around where its middle lands, for splashes.
func scatter(point: Vector3, origin: Vector3) -> Vector3:
	var r := point.distance_to(origin) * tan(deg_to_rad(SPREAD)) * 0.7
	var a := randf() * TAU
	var off := Vector3(cos(a), 0.0, sin(a)) * r * sqrt(randf())
	return point + off - hit_normal * off.dot(hit_normal)
