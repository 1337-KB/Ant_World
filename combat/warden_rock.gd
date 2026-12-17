class_name WardenRock
extends Node3D

# A stone thrown by the Rufa Warden (creatures/red_ants/red_ant.gd). It is lobbed in an arc at where you will be
# when it lands, if you keep going the way you are, so changing direction or dashing makes it miss. It breaks on
# whatever it hits; if that is you, it hurts.

const GRAVITY := 18.0
const HIT_RADIUS := 1.1
const LIFE := 4.0
const DAMAGE := 16.0
const RADIUS := 0.45

var ant: Ant
var thrower: Node3D
var velocity := Vector3.ZERO
var age := 0.0
var spin := Vector3.ZERO

func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

# Sets off from `from` toward `target`, taking about `flight` seconds to land.
func launch(from: Vector3, target: Vector3, flight: float) -> void:
	global_position = from
	velocity = (target - from) / flight + Vector3(0, 0.5 * GRAVITY * flight, 0)
	spin = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))

func _ready() -> void:
	Smoothing.begin(self)   # drawn smoothly between physics steps (smoothing.gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var rock: Dictionary = RockMaker.pick(RADIUS, rng)
	var mi := MeshInstance3D.new()
	mi.mesh = rock["mesh"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.52, 0.48)
	mat.roughness = 0.95
	mi.material_override = mat
	add_child(mi)

func _physics_process(delta: float) -> void:
	age += delta
	if age > LIFE:
		queue_free()
		return
	velocity.y -= GRAVITY * delta
	var step := velocity * delta
	rotation += spin * delta
	if is_instance_valid(ant):
		var target := ant.global_position + ant.basis.y * 0.4
		if (global_position + step * 0.5).distance_to(target) < HIT_RADIUS:
			ant.take_damage(DAMAGE, thrower.global_position if is_instance_valid(thrower) else global_position)
			shatter()
			return
	# The ground, rocks and trunks stop it.
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step)
	q.collision_mask = 1
	var ex: Array[RID] = []
	if is_instance_valid(ant):
		ex.append(ant.get_rid())
	if is_instance_valid(thrower) and thrower is CollisionObject3D:
		ex.append((thrower as CollisionObject3D).get_rid())
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = hit["position"]
		shatter()
		return
	global_position += step

func shatter() -> void:
	Effects.dust(get_parent(), global_position, 0.8, Color(0.5, 0.46, 0.4))
	queue_free()
