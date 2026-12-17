class_name PoisonShot
extends Node3D

# A glob of acid spat by the Elder Centipede. It arcs through the air to the spot where you were
# standing when it was spat, and leaves a puddle there. Move and it lands behind you.
#
# The glob is a wet, glossy lump of liquid, not a glowing ball: a main blob with two smaller lumps
# clinging to it, so its outline is never a clean circle. It stretches along the way it flies and
# wobbles as it goes, sheds drips that fall away under it, and trails a faint sickly vapour. Where it
# lands it bursts into a crown of drops (Effects.poison_splash) and spreads into a puddle.

const FLIGHT_TIME := 1.0
const ARC_HEIGHT := 4.0
const COLOR := Color(0.46, 0.56, 0.14)       # bile green, a little yellow
const SIZE := 0.36

static var glob_mat: StandardMaterial3D

var ant: Ant
var from := Vector3.ZERO
var to := Vector3.ZERO
var age := 0.0
var blob: Node3D          # turns to face the way it flies
var lumps: Array = []     # the main blob and the two smaller ones, each with its own wobble
var drips: CPUParticles3D
var vapour: CPUParticles3D
var last := Vector3.ZERO
var seed := 0.0

static func material() -> StandardMaterial3D:
	if glob_mat == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(COLOR.r, COLOR.g, COLOR.b, 0.82)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.08
		m.metallic_specular = 0.75
		m.rim_enabled = true          # a bright wet edge against the sky
		m.rim = 0.45
		m.rim_tint = 0.2
		m.emission_enabled = true     # only a little, so it can still be seen coming in a dark tunnel
		m.emission = COLOR
		m.emission_energy_multiplier = 0.12
		glob_mat = m
	return glob_mat

# It finishes its flight even where its region has gone to sleep (you walked off), instead of hanging in the air.
func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready() -> void:
	Smoothing.begin(self)   # drawn smoothly between physics steps (smoothing.gd)
	seed = randf() * 10.0
	blob = Node3D.new()
	add_child(blob)
	# The main blob and two smaller lumps stuck to its sides and back.
	for spec in [[Vector3.ZERO, 1.0], [Vector3(0.22, -0.18, 0.05), 0.55], [Vector3(-0.15, -0.3, -0.12), 0.42]]:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = SIZE * float(spec[1])
		sm.height = SIZE * 2.0 * float(spec[1])
		sm.radial_segments = 14
		sm.rings = 8
		mi.mesh = sm
		mi.material_override = material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = (spec[0] as Vector3) * SIZE * 2.0
		blob.add_child(mi)
		lumps.append(mi)
	drips = make_drips()
	add_child(drips)
	vapour = make_vapour()
	add_child(vapour)
	global_position = from
	last = from

# Drops shaken off the glob as it flies; they fall away under it.
func make_drips() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 26
	p.lifetime = 0.7
	p.local_coords = false
	p.mesh = LiquidStream.drop_mesh(COLOR, 0.05, 1.6)
	p.particle_flag_align_y = true
	p.color_ramp = Effects.ramp([Color(COLOR.r, COLOR.g, COLOR.b, 0.85), Color(COLOR.r, COLOR.g, COLOR.b, 0.6), Color(COLOR.r, COLOR.g, COLOR.b, 0.0)])
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = SIZE * 0.7
	p.direction = Vector3.DOWN
	p.spread = 35.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0, -14.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

# A faint, sickly haze left hanging along its path.
func make_vapour() -> CPUParticles3D:
	var c := Color(0.62, 0.72, 0.3)
	var p := Effects.make(18, 0.9, 0.75, false, [Color(c.r, c.g, c.b, 0.0), Color(c.r, c.g, c.b, 0.22), Color(c.r, c.g, c.b, 0.0)], [0.4, 1.0, 1.6])
	(p.mesh as QuadMesh).material = Effects.wisp_material(Color(1, 1, 1, 1), 1.0, 0.06, 0.3, Vector2(0.15, 0.9))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = SIZE * 0.5
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.3
	p.gravity = Vector3(0, 0.15, 0)
	return p

func _physics_process(delta: float) -> void:
	age += delta
	var u := clampf(age / FLIGHT_TIME, 0.0, 1.0)
	var p := from.lerp(to, u)
	p.y += sin(u * PI) * ARC_HEIGHT
	global_position = p
	# Stretch along the way it flies, and wobble like a lump of liquid.
	var vel := p - last
	last = p
	if vel.length() > 0.0001:
		var d := vel.normalized()
		var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
		blob.global_basis = Basis(side, d, side.cross(d))   # the blob's Y points along its flight
	var w := sin(age * 19.0 + seed) * 0.12
	var w2 := sin(age * 13.0 + seed * 2.0) * 0.08
	blob.scale = Vector3(0.88 - w, 1.28 + w * 1.6, 0.88 + w2)
	for i in range(1, lumps.size()):
		(lumps[i] as Node3D).scale = Vector3.ONE * (1.0 + sin(age * 15.0 + float(i) * 2.1 + seed) * 0.15)
	if u >= 1.0:
		land()

func land() -> void:
	set_physics_process(false)
	Effects.poison_splash(get_parent(), to)
	var puddle := PoisonPuddle.new()
	puddle.ant = ant
	get_parent().add_child(puddle)
	puddle.global_position = to
	# The glob is gone, but its drips and haze finish falling and fading where they are.
	blob.queue_free()
	drips.emitting = false
	vapour.emitting = false
	get_tree().create_timer(1.0).timeout.connect(queue_free)
