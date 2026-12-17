class_name CentipedeModel
extends "res://creatures/models/sculpt/sculpt_rig.gd"

# Baked anatomy on the centipede's existing trail-following nodes. Every body section shares the
# same sculpted meshes, while its legs keep their own IK pose and place in the travelling gait.

const SCENE := "res://creatures/models/centipede/centipede.scn"
const NODE_Y := 0.55
const STRIDE := 0.32
const DUTY := 0.6
const LIFT := 0.12
const WAVE := 0.11

var segment_template: Node3D
var tail_template: Node3D
var leg_info: Array = []
var antennae: Array = []
var forcipules: Array[Node3D] = []
var ultimate: Array[Node3D] = []
var time := randf() * 10.0
var jaw_open := 0.0

func build_head(head: Node3D) -> void:
	load_body(head, SCENE, 1.0)
	leg_drop = body.get_meta("leg_drop")
	knee_out = body.get_meta("knee_out")
	leg_info = body.get_meta("legs")
	legs.clear()
	segment_template = body.get_node("segment")
	tail_template = body.get_node("tail")
	segment_template.hide()
	tail_template.hide()
	for side in ["R", "L"]:
		var chain: Array[Node3D] = []
		for k in 3:
			chain.append(body.find_child("antenna_%d_%s" % [k, side], true, false))
		antennae.append({"side": 1.0 if side == "R" else -1.0, "chain": chain})
		forcipules.append(body.find_child("forcipule_" + side, true, false))

func build_segment(node: Node3D, index: int, count: int) -> void:
	var section := segment_template.duplicate() as Node3D
	node.add_child(section)
	section.show()
	var along := float(index) / float(maxi(count - 1, 1))
	section.scale.x = 0.88 + 0.16 * sin(PI * along * 0.9) - 0.22 * pow(along, 3.0)
	for info: Dictionary in leg_info:
		var leg := info.duplicate()
		for bone in ["femur", "tibia", "tarsus"]:
			leg[bone] = section.find_child(info[bone + "_node"], true, false)
		var hip: Vector3 = info["hip"]
		var rest: Vector3 = info["rest"]
		var joints := solve_joints(hip, rest, info["l1"], info["l2"], info["l3"], leg_drop, knee_out)
		leg["rest_dirs"] = [(joints[0] - hip).normalized(), (joints[1] - joints[0]).normalized(),
			(rest - joints[1]).normalized()]
		leg["foot"] = rest
		leg["space"] = section   # its foot targets are in this section's space (foot_ground.gd)
		var pair := index * 2 + int(info["half"])
		leg["phase"] = fposmod(-float(pair) * WAVE + (0.5 if float(info["side"]) < 0.0 else 0.0), 1.0)
		legs.append(leg)
	if index == count - 1:
		var tail := tail_template.duplicate() as Node3D
		node.add_child(tail)
		tail.show()
		tail.scale.x = section.scale.x
		for side in ["R", "L"]:
			ultimate.append(tail.find_child("ultimate_" + side, true, false))
		segment_template.free()
		tail_template.free()
		segment_template = null
		tail_template = null
	step_legs(0.0, 0.0, false, STRIDE, DUTY, LIFT, 2.5)

func animate(delta: float, speed: float, bite_ready := 0.0) -> void:
	time += delta
	step_legs(speed, delta, speed > 0.01, STRIDE, DUTY, LIFT, 2.5, 0.0, 9.0)
	jaw_open = lerpf(jaw_open, bite_ready, minf(1.0, delta * (10.0 if bite_ready > jaw_open else 24.0)))
	for i in forcipules.size():
		var side := 1.0 if i == 0 else -1.0
		forcipules[i].rotation.y = -side * jaw_open * 0.42
	for antenna: Dictionary in antennae:
		var side: float = antenna["side"]
		var chain: Array = antenna["chain"]
		for k in chain.size():
			var joint: Node3D = chain[k]
			joint.rotation.y = side * sin(time * 1.9 + side * 0.7 - float(k) * 0.6) * (0.07 + float(k) * 0.025)
			joint.rotation.x = sin(time * 1.4 + side + float(k) * 0.5) * 0.045
	for i in ultimate.size():
		ultimate[i].rotation.y = sin(time * 2.2 + float(i) * PI) * 0.055 * clampf(speed / 2.5, 0.15, 1.0)
