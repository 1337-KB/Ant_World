extends "res://creatures/models/sculpt/sculpt_rig.gd"

# The pseudoscorpion in play (biome_hunter.gd): loads its sculpted body (pseudoscorpion.scn, baked by
# orchid_mantis/bake.gd from pseudoscorpion_design.gd), dresses it in its materials (sculpt_rig.gd) and poses it.
#   arms     the pedipalps, pivoting where they leave the body: raised to threaten
#   fingers  the movable finger of each chela, hinged on its outer side: gapes open (open_claws)
#   legs     the eight walking legs, placed by inverse kinematics from where their feet are (walk)
# Every part is a pivot whose rest pose is the sculpted one, so a rotation of zero is the pose it was sculpted in.

const SCENE := "res://creatures/models/pseudoscorpion/pseudoscorpion.scn"
const LEG_DROP := 0.4         # its feet's last segments slope down steeply
const KNEE_OUT := 0.7         # and its knees stand up and well out, like a spider's
const STRIDE := 0.3           # how far a foot travels in one step, in the sculpt's units
const DUTY := 0.65            # share of a step a foot spends on the ground
const LIFT := 0.07
const FULL_SPEED := 3.0       # at this speed and above, the steps are full length
const MAX_RATE := 6.0         # steps a second when it scuttles at full speed
const FINGER_OPEN := 0.5      # how far the movable fingers swing open (radians)

var arms: Array[Node3D] = []
var fingers: Array[Node3D] = []

# Where a leg's knee and ankle go so its foot tip lands on `foot`, as a pseudoscorpion's legs bend (sculpt_rig.gd
# solve_joints). The design uses this for the rest pose, so the sculpted legs and the legs in play are placed the same way.
static func leg_joints(hip: Vector3, foot: Vector3, l1: float, l2: float, l3: float) -> Array:
	return solve_joints(hip, foot, l1, l2, l3, LEG_DROP, KNEE_OUT)

func build(parent: Node3D) -> void:
	leg_drop = LEG_DROP
	knee_out = KNEE_OUT
	load_body(parent, SCENE, 1.0)
	for side in ["R", "L"]:
		arms.append(body.find_child("palp_" + side, true, false))
		fingers.append(body.find_child("finger_" + side, true, false))
	walk(0.0, 0.0, false)

# Steps the walking legs along at `speed` (world units a second); they settle back to where they stand when it stops.
func walk(speed: float, delta: float, moving: bool) -> void:
	step_legs(speed, delta, moving, STRIDE, DUTY, LIFT, FULL_SPEED, 0.0, MAX_RATE)

# How far the chelae gape: 0 shut, 1 wide open. Each movable finger swings out to its own side.
func open_claws(open: float) -> void:
	for i in fingers.size():
		fingers[i].rotation.y = (-1.0 if i == 0 else 1.0) * FINGER_OPEN * open
