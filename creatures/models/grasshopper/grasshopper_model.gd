extends "res://creatures/models/sculpt/sculpt_rig.gd"

# The grasshopper in play (grasshopper.gd): loads its sculpted body (grasshopper.scn, baked by orchid_mantis/bake.gd from
# grasshopper_design.gd), dresses it in its materials (sculpt_rig.gd) and poses it.
#   legs         the four walking legs, placed by inverse kinematics from where their feet are (walk)
#   hind_femurs  the jumping legs' thighs, pivoting at the hips: right, left
#   hind_tibiae  their shins (with the feet), pivoting at the knees, which kick open on a hop
#   head         turns at the neck
# Every part is a pivot whose rest pose is the sculpted one, so a rotation of zero is the pose it was sculpted in.

const SCENE := "res://creatures/models/grasshopper/grasshopper.scn"
const STRIDE := 0.3           # how far a foot travels in one step, in the sculpt's units
const DUTY := 0.6             # share of a step a foot spends on the ground
const LIFT := 0.1
const FULL_SPEED := 2.0       # at this speed and above, the steps are full length

var head: Node3D
var crouch := 0.0             # how far the body is lowered between its feet, in the sculpt's units
var hind_femurs: Array[Node3D] = []
var hind_tibiae: Array[Node3D] = []

func build(parent: Node3D) -> void:
	load_body(parent, SCENE, 1.0)
	head = body.find_child("head", true, false)
	for side in ["R", "L"]:
		hind_femurs.append(body.find_child("hind_femur_" + side, true, false))
		hind_tibiae.append(body.find_child("hind_tibia_" + side, true, false))
	walk(0.0, 0.0, false)

# Steps the walking legs along at `speed` (world units a second); they settle back to where they stand when it stops.
func walk(speed: float, delta: float, moving: bool) -> void:
	step_legs(speed, delta, moving, STRIDE, DUTY, LIFT, FULL_SPEED, crouch)

# Lowers the body between the walking legs (crouch > 0), their feet staying where they are: the dip before a hop and the
# squash as it lands.
func set_crouch(amount: float) -> void:
	crouch = amount
	body.position.y = -amount * world
