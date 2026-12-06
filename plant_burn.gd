class_name PlantBurn
extends Node3D

# A bush or tree on fire. It is added as a child of the plant, so it goes when the plant's region
# is forgotten. Flames climb the plant, smoke pours off it and embers rain down and can start new
# fires. When it finishes the leaves are gone: a bush vanishes, a tree is left as a charred trunk,
# and the ground under it is blackened.

const BASE_TIME := 9.0
const EMBER_INTERVAL := 1.8

var spread_cb: Callable       # (position, reach_multiplier) -> void
var fire_cb: Callable         # (position, fuel) -> bool, a ground fire at the foot
var plant: Node3D
var height := 6.0
var radius := 1.5
var life := 0.0
var burn_time := BASE_TIME
var ember_t := 1.0
var seed_t := randf() * 100.0
var flames: Node3D     # flame_fx.gd
var embers: CPUParticles3D
var light: OmniLight3D
var finished := false

static var char_mat: StandardMaterial3D

func _ready() -> void:
	plant = get_parent() as Node3D
	measure()
	burn_time = BASE_TIME + height * 0.15
	var amt := clampi(int(height * 2.5), 18, 80)

	# The flames climb the whole plant: a wide body of flame round the leaves, rising above the top.
	flames = FlameFX.make(radius * 1.9, height * 1.15, clampi(int(radius * 2.0), 3, 6))
	flames.position.y = height * 0.1
	FlameFX.set_power(flames, 0.05)
	add_child(flames)

	embers = Effects.make(26, 2.6, 0.14, true,
		[Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.4, 0.08, 0.9), Color(0.8, 0.1, 0.02, 0.0)], [1.0, 0.8, 0.0])
	embers.direction = Vector3.UP
	embers.spread = 60.0
	embers.initial_velocity_min = 2.0
	embers.initial_velocity_max = 6.0
	embers.gravity = Vector3(1.2, -3.0, 0.4)
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(radius * 0.8, height * 0.3, radius * 0.8)
	embers.position.y = height * 0.5
	add_child(embers)

	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.omni_range = clampf(height * 1.2, 9.0, 30.0)
	light.light_energy = 3.0
	light.shadow_enabled = false
	light.position.y = height * 0.4
	add_child(light)

	# A ground fire at the foot hurts anything close and frightens animals away.
	if fire_cb.is_valid():
		fire_cb.call(plant.global_position + Vector3(0, 1.0, 0), 9.0)

# How tall and wide the plant is, from its parts.
func measure() -> void:
	var top := 2.0
	var wide := 1.0
	for c in plant.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh == null:
				continue
			var box := mi.mesh.get_aabb()
			top = maxf(top, mi.position.y + (box.position.y + box.size.y) * mi.scale.y)
			wide = maxf(wide, maxf(box.size.x * mi.scale.x, box.size.z * mi.scale.z) * 0.5)
	height = clampf(top, 2.0, 50.0)
	radius = clampf(wide, 1.0, 7.0)

func _physics_process(delta: float) -> void:
	if finished:
		return
	life += delta
	var ramp := clampf(life / 1.5, 0.05, 1.0)   # it takes a moment to catch
	var dying := clampf((burn_time - life) / 2.5, 0.25, 1.0)   # it dies down as the leaves run out
	FlameFX.set_power(flames, ramp * dying)
	light.light_energy = (2.6 + sin((life + seed_t) * 15.0) * 0.4 + randf() * 0.4) * ramp
	ember_t -= delta
	if ember_t <= 0.0:
		ember_t = EMBER_INTERVAL
		if spread_cb.is_valid():
			spread_cb.call(plant.global_position, 3.0)   # embers carry the fire well beyond its edge
	if life >= burn_time:
		finish()

static func charcoal() -> StandardMaterial3D:
	if char_mat == null:
		char_mat = StandardMaterial3D.new()
		char_mat.albedo_color = Color(0.04, 0.035, 0.03)
		char_mat.roughness = 1.0
	return char_mat

# Leaves and needles are spheres and cones; trunks and branches are cylinders.
func is_leafy(mi: MeshInstance3D) -> bool:
	if mi.has_meta("leafy"):
		return true
	if mi.mesh is SphereMesh:
		return true
	if mi.mesh is CylinderMesh:
		return (mi.mesh as CylinderMesh).top_radius < 0.05
	return false

func finish() -> void:
	finished = true
	embers.emitting = false
	light.visible = false
	var tw := create_tween()   # the last flames sink to a smoulder and go out
	tw.tween_method(func(v: float): FlameFX.set_power(flames, v), 0.25, 0.0, 3.0)
	tw.tween_callback(func(): flames.visible = false)
	var bare := true
	for c in plant.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if is_leafy(mi):
				if not mi.has_meta("full_scale"):
					mi.set_meta("full_scale", mi.scale)   # to grow back to (ground_cover.gd)
				mi.visible = false
			else:
				if not mi.has_meta("bark"):
					mi.set_meta("bark", mi.material_override)
				mi.material_override = charcoal()
				bare = false
	Effects.ash(plant.get_parent(), plant.global_position, clampf(radius * 1.6, 2.5, 7.0))
	plant.set_meta("bare", bare)
	if GroundCover.current != null:
		GroundCover.current.note_plant(plant, GroundCover.BURNT)   # it stays burnt (ground_cover.gd)
		GroundCover.current.burn(plant.global_position, clampf(radius, 1.5, 4.0))
	plant.set_meta("burnt", true)
	plant.set_meta("burning", false)
	Registry.remove(plant, "plants")
	if not bare:
		Registry.add(plant, "burnt_plants")   # a charred tree, waiting to grow back (ground_cover.gd)
	if bare:
		plant.get_tree().create_timer(5.0).timeout.connect(plant.queue_free)   # a bush burns away completely
	else:
		plant.get_tree().create_timer(5.0).timeout.connect(queue_free)
