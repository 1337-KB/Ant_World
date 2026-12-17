class_name WebShot
extends Node3D

# A glob of web spat by the Broodmother Spider. It flies straight at where you were standing when
# it was fired, so moving sideways or dashing dodges it. If it hits you, you are stuck in place
# for a few seconds (you can still look around, spray and throw things, but not walk).

const SPEED := 17.0
const LIFE := 3.5
const HIT_RADIUS := 1.4
const STUCK_SECONDS := 5.0

var ant: Ant
var velocity := Vector3.ZERO
var age := 0.0
var look: MeshInstance3D

# It finishes its flight even where its region has gone to sleep (you walked off), instead of hanging in the air.
func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready() -> void:
	Smoothing.begin(self)   # drawn smoothly between physics steps (smoothing.gd)
	# A loose tangle of silk with strands streaming out behind (web_look.gd), turned to face where it flies.
	look = WebLook.instance(WebLook.bolus_mesh())
	add_child(look)
	if velocity.length_squared() > 0.01:
		look.basis = Basis.looking_at(velocity.normalized(), Vector3.UP if absf(velocity.normalized().y) < 0.95 else Vector3.RIGHT)

func _physics_process(delta: float) -> void:
	age += delta
	if age > LIFE:
		queue_free()
		return
	var step := velocity * delta
	# Solid ground, rocks and trunks stop it.
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step)
	q.collision_mask = 1
	if ant != null:
		q.exclude = [ant.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		queue_free()
		return
	global_position += step
	look.rotate_object_local(Vector3(0, 0, 1), delta * 5.0)   # the tangle tumbles as it flies
	if is_instance_valid(ant):
		var target := ant.global_position + ant.basis.y * 0.4
		if global_position.distance_to(target) < HIT_RADIUS:
			ant.web_up(STUCK_SECONDS)
			queue_free()
