class_name AcidBomb
extends Node3D

const BLAST_RADIUS := 6.0
const DAMAGE := 40.0
const BOSS_DAMAGE := 15.0     # bosses shrug most of it off (their own armor and stun rules still apply on top)
const RELOAD := 4.0           # seconds between throws (abilities.gd), so bombs cannot be spammed
const FUSE := 3.0
const CONTACT_RADIUS := RockShot.HIT_RADIUS
const STEP := 0.25
const COLOR := Color("9bd14a")

var world: World
var thrower: Ant
var velocity := Vector3.ZERO
var age := 0.0
var exploded := false
var shell: MeshInstance3D
var trail: CPUParticles3D

func _ready() -> void:
	Smoothing.begin(self)   # drawn smoothly between physics steps (smoothing.gd)
	shell = build_model()
	add_child(shell)
	trail = Effects.make(20, 0.45, 0.1, false,
		[Color(COLOR, 0.75), Color(COLOR, 0.0)], [1.0, 0.2])
	trail.direction = Vector3.DOWN
	trail.spread = 40.0
	trail.gravity = Vector3(0, -6, 0)
	add_child(trail)

static func build_model() -> MeshInstance3D:
	var model := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.26
	sphere.height = 0.52
	sphere.radial_segments = 16
	sphere.rings = 8
	model.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR
	mat.roughness = 0.18
	mat.emission_enabled = true
	mat.emission = COLOR
	mat.emission_energy_multiplier = 0.3
	model.material_override = mat
	var neck := MeshInstance3D.new()
	var cap := CylinderMesh.new()
	cap.top_radius = 0.07
	cap.bottom_radius = 0.12
	cap.height = 0.18
	neck.mesh = cap
	neck.position.y = 0.27
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color("514c28")
	neck.material_override = cap_mat
	model.add_child(neck)
	return model

func _physics_process(delta: float) -> void:
	if exploded:
		return
	age += delta
	velocity.y -= RockShot.GRAVITY * delta
	var from := global_position
	var end := from + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from, end, 1)
	if is_instance_valid(thrower):
		query.exclude = [thrower.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		end = hit["position"]
	var steps := maxi(1, ceili(from.distance_to(end) / STEP))
	for i in range(1, steps + 1):
		global_position = from.lerp(end, float(i) / steps)
		if world != null and world.sample_density(global_position) > 0.0:
			explode()
			return
		for node in Registry.nearby("creatures", global_position, CONTACT_RADIUS):
			var creature := node as Creature
			if creature == null or not creature.active or creature.health <= 0.0:
				continue
			if global_position.distance_to(creature.hit_center()) <= CONTACT_RADIUS + creature.hit_radius:
				explode()
				return
	if not hit.is_empty() or age >= FUSE:
		explode()
		return
	shell.rotate_x(delta * 9.0)
	shell.rotate_z(delta * 5.0)

func explode() -> void:
	if exploded:
		return
	exploded = true
	set_physics_process(false)
	# Damage can remove creatures from the registry; every creature in the blast still gets one hit.
	for node in Registry.nearby("creatures", global_position, BLAST_RADIUS).duplicate():
		var creature := node as Creature
		if not is_instance_valid(creature) or not creature.active or creature.health <= 0.0:
			continue
		if global_position.distance_to(creature.hit_center()) <= BLAST_RADIUS + creature.hit_radius:
			creature.acid_hit_ms = Time.get_ticks_msec()
			var dmg := BOSS_DAMAGE if creature.is_boss else DAMAGE
			if is_instance_valid(thrower):
				thrower.damage_creature(creature, dmg)
			else:
				creature.take_damage(dmg)
	Effects.acid_bomb_splash(get_parent(), global_position, BLAST_RADIUS)
	shell.hide()
	trail.emitting = false
	get_tree().create_timer(0.6).timeout.connect(queue_free)
