class_name Springs
extends Node

# Launches the ant from spring grass blades (world_content/spring_grass.gd). Runs after the ant has moved
# each physics frame, so the launch replaces the ant's own little jump.

const REACH := 1.3            # how close to the dew drop the ant must be
const LAUNCH_FORWARD := 21.0  # speed forward, the way the ant is facing
const LAUNCH_UP := 21.0       # speed up (peaks about 11 units high)
const SPRINT_BONUS := 1.2     # running into it sends you further
const DEW_SIP := 8.0          # water you get from the drop

var m: Main
var near: SpringGrass = null   # the blade whose drop the ant is standing at, if any
var hint := ""

func setup(main: Main) -> void:
	m = main
	process_physics_priority = 10

func _physics_process(_delta: float) -> void:
	var ant := m.ant
	near = null
	hint = ""
	if ant == null or ant.controls_locked:
		return
	var p := ant.global_position
	var best := REACH * REACH
	for s in Registry.of("springs"):
		var sg := s as SpringGrass
		if sg == null or not sg.ready_to_launch():
			continue
		var d := sg.tip_world().distance_squared_to(p)
		if d < best:
			best = d
			near = sg
	if near == null:
		return
	hint = "[Space] spring off the grass blade"
	if ant.attached and Input.is_key_pressed(KEY_SPACE) and ant.webbed_time <= 0.0:
		launch(near)

func launch(sg: SpringGrass) -> void:
	var ant := m.ant
	var fwd := Vector3(-ant.global_transform.basis.z.x, 0.0, -ant.global_transform.basis.z.z)
	if fwd.length() < 0.1:
		fwd = -sg.global_transform.basis.z
	fwd = fwd.normalized()
	var k := SPRINT_BONUS if ant.sprinting else 1.0
	ant.velocity = fwd * LAUNCH_FORWARD * k + Vector3.UP * LAUNCH_UP * k
	ant.detach_timer = 0.4
	ant.flung = true
	ant.set_carried("water", minf(ant.carry_cap("water"), ant.carried("water") + DEW_SIP))
	sg.release()
	near = null
	hint = ""
