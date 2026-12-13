class_name WebPatch
extends Node3D

# A patch of web lying on the ground, left by the Broodmother's web curtain. Walk into it and you
# are stuck for a couple of seconds. Jump over it, or go through a gap in the line. It rots away.

const RADIUS := 1.7
const LIFE := 9.0
const STUCK_SECONDS := 2.5

var ant: Ant
var age := 0.0
var life := LIFE
var look: MeshInstance3D

# It rots away on time even where its region has gone to sleep (you walked off).
func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready() -> void:
	# A sheet of threads on the ground (web_look.gd), each patch a slightly different web.
	look = WebLook.instance(WebLook.sheet_mesh(randi() % 3))
	look.scale = Vector3(RADIUS, RADIUS * 0.8, RADIUS)
	look.rotation.y = randf() * TAU
	add_child(look)

func _physics_process(delta: float) -> void:
	age += delta
	if age > life:
		queue_free()
		return
	WebLook.fade(look, (life - age) / 2.0)   # thins away over its last two seconds
	if is_instance_valid(ant):
		var off := ant.global_position - global_position
		if Vector2(off.x, off.z).length() < RADIUS and off.y > -1.5 and off.y < 0.9 and ant.webbed_time <= 0.0:
			ant.web_up(STUCK_SECONDS)
			queue_free()
