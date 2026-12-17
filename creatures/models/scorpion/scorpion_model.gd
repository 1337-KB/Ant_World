extends "res://creatures/models/sculpt/sculpt_rig.gd"

# The Sand Scorpion in play (scorpion.gd): loads its sculpted body (scorpion.scn, baked by orchid_mantis/bake.gd from
# scorpion_design.gd), dresses it in its materials (sculpt_rig.gd) and poses it.
#   arms     the pedipalps, pivoting where they leave the body: raised to threaten
#   fingers  the movable finger of each chela, hinged on its outer side: gapes open (open_claws)
#   tail     the five tail segments, each turning at its front joint; the tail is sculpted laid straight back, and
#            curl_tail() bends it up over the back
#   legs     the eight walking legs, placed by inverse kinematics from where their feet are (walk)
# Every part is a pivot whose rest pose is the sculpted one, so a rotation of zero is the pose it was sculpted in.

const SCENE := "res://creatures/models/scorpion/scorpion.scn"
const LEG_DROP := 0.45
const KNEE_OUT := 0.6
const STRIDE := 0.32
const DUTY := 0.65
const LIFT := 0.08
const FULL_SPEED := 3.0
const MAX_RATE := 6.0
const FINGER_OPEN := 0.55

var arms: Array[Node3D] = []
var fingers: Array[Node3D] = []
var tail: Array[Node3D] = []
var telson: Node3D

static func leg_joints(hip: Vector3, foot: Vector3, l1: float, l2: float, l3: float) -> Array:
	return solve_joints(hip, foot, l1, l2, l3, LEG_DROP, KNEE_OUT)

func build(parent: Node3D) -> void:
	leg_drop = LEG_DROP
	knee_out = KNEE_OUT
	load_body(parent, SCENE, 1.0)
	for side in ["R", "L"]:
		arms.append(body.find_child("palp_" + side, true, false))
		fingers.append(body.find_child("finger_" + side, true, false))
	for i in 5:
		tail.append(body.find_child("tail%d" % (i + 1), true, false))
	telson = body.find_child("telson", true, false)
	walk(0.0, 0.0, false)

func walk(speed: float, delta: float, moving: bool) -> void:
	step_legs(speed, delta, moving, STRIDE, DUTY, LIFT, FULL_SPEED, 0.0, MAX_RATE)

func open_claws(open: float) -> void:
	for i in fingers.size():
		fingers[i].rotation.y = (1.0 if i == 0 else -1.0) * FINGER_OPEN * open

# Bends the tail: one angle per segment joint (radians; negative curls it up and forward over the back), the sixth for
# the telson; `sway` swings it to one side at the root.
func curl_tail(angles: Array, sway: float = 0.0) -> void:
	for i in tail.size():
		tail[i].rotation = Vector3(float(angles[i]), sway if i == 0 else 0.0, 0.0)
	if telson != null and angles.size() > 5:
		telson.rotation.x = float(angles[5])
