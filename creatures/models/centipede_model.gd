class_name CentipedeModel
extends RefCounted

# A giant redheaded centipede (Scolopendra heros), built in code for Centipede.gd. The centipede
# keeps its own chain of segment nodes (they follow the path the head took), so this builds the
# parts into those nodes and animates the legs.
#
#   head         a rusty-red, flattened head plate with four small eyes (ocelli) on each side and two
#                long tapering antennae
#   forcipules   the venom claws: the first pair of legs turned into big curved pincers under the head
#   body         flat, glossy blue-black back plates (tergites) with paler rear edges, over soft
#                grey-blue joints; each of the creature's segment nodes carries two plates and two
#                pairs of yellow legs
#   last legs    the ultimate legs: long, thick and pointing straight back like a second pair of
#                antennae
#
# The legs step in a wave that runs from the head to the tail (a metachronal gait), each leg placed by
# inverse kinematics on the ground under its segment.

const NODE_Y := 0.55          # the segment nodes sit this high: the ground is at -NODE_Y in their space
const STRIDE := 0.32
const DUTY := 0.6
const LIFT := 0.12
const WAVE := 0.11            # gait phase difference between neighbouring leg pairs

const RED := Color(0.62, 0.17, 0.06)
const BLACK := Color(0.1, 0.11, 0.15)
const YELLOW := Color(0.92, 0.66, 0.18)

var plate_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var leg_mat: StandardMaterial3D
var soft_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
var fang_mat: StandardMaterial3D
var legs: Array = []          # each leg dictionary also holds "index" (leg pair number from the head)
var antennae: Array = []
var time := randf() * 10.0
var phase := 0.0

func _init() -> void:
	plate_mat = BugParts.chitin(Color.WHITE, 0.25, 0.6, 0.15, 6.0)
	head_mat = BugParts.chitin(Color.WHITE, 0.3, 0.5)
	leg_mat = BugParts.chitin(Color.WHITE, 0.4, 0.3)
	soft_mat = BugParts.soft(Color(0.42, 0.44, 0.5), 0.5, 0.2)
	eye_mat = BugParts.eye(Color(0.05, 0.04, 0.04))
	fang_mat = BugParts.chitin(Color.WHITE, 0.25, 0.7)

func build_head(head: Node3D) -> void:
	BugParts.begin("centipede_head")
	var hm := BugParts.shape(20, 28,
		func(t: float) -> Vector3: return Vector3(0, 0.0, lerpf(0.28, -0.5, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.9 + 0.06, 0.0, 1.0)), 0.0))
			return Vector2(0.5 * r * lerpf(1.0, 0.8, t), 0.17 * r),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var c := RED * lerpf(1.0, 1.2, t)
			return c * (0.6 if sin(a) < 0.0 else 1.0), 2.5)
	BugParts.add(head, hm, head_mat)
	for side in [-1.0, 1.0]:
		# Four tiny eyes in a cluster on each side.
		for k in 4:
			var p := Vector3(side * (0.3 + 0.04 * float(k % 2)), 0.09, -0.3 + 0.05 * float(k / 2))
			BugParts.add(head, BugParts.ellipsoid(0.028, 0.025, 0.028, Color.WHITE, 10, 6), eye_mat, p)
		# Forcipules: big curved venom claws under the head.
		var claw := BugParts.shape(16, 10,
			func(t: float) -> Vector3: return Vector3(-side * 0.3 * pow(t, 1.6), -0.03 * t, -0.5 * t),
			func(t: float) -> Vector2:
				var w := lerpf(0.12, 0.015, pow(t, 0.75))
				return Vector2(w, w * 0.7),
			BugParts.one, func(t: float, _a: float) -> Color: return RED.lerp(Color(0.1, 0.06, 0.05), smoothstep(0.55, 0.95, t)), 2.2)
		BugParts.add(head, claw, fang_mat, Vector3(side * 0.3, -0.13, -0.12))
		# Antennae: long, tapering, many small segments.
		var root := Node3D.new()
		root.position = Vector3(side * 0.16, 0.04, -0.48)
		head.add_child(root)
		var segs: Array = []
		var lens: Array = []
		for k in 18:
			var l := 0.085 - 0.002 * float(k)
			var r := lerpf(0.035, 0.014, float(k) / 17.0)
			segs.append(BugParts.add(root, BugParts.limb(l, [0.0, r, 1.0, r * 0.9], YELLOW * (0.85 if k % 2 == 0 else 1.0)), leg_mat))
			lens.append(l)
		antennae.append({"side": side, "segs": segs, "lens": lens})

# Builds one of the creature's segment nodes: two back plates, the soft joint, and two pairs of legs.
# The last node also gets the long backward-pointing ultimate legs.
func build_segment(node: Node3D, index: int, count: int) -> void:
	BugParts.begin("centipede_seg_%d_%d" % [index, count])
	var taper := 1.0 - 0.025 * float(index)
	var first := index == 0
	var last := index == count - 1
	for half in 2:
		var z0 := -0.39 + 0.39 * float(half)
		var tm := BugParts.shape(12, 30,
			func(t: float) -> Vector3: return Vector3(0, 0.02 + 0.02 * t, lerpf(z0 - 0.08, z0 + 0.47, t)),
			func(t: float) -> Vector2:
				var r := pow(maxf(sin(PI * clampf(t * 0.8 + 0.1, 0.0, 1.0)), 0.0), 0.3)
				return Vector2(0.56 * taper * r, 0.15 * r),
			BugParts.one,
			func(t: float, a: float) -> Color:
				var c := RED if first and half == 0 else BLACK
				if t > 0.82:
					c = c.lerp(Color(0.35, 0.33, 0.3), (t - 0.82) * 3.0)   # paler rear edge
				if sin(a) < -0.2:
					c = Color(0.55, 0.45, 0.25)   # the sternite below is yellowish
				return c, 3.0)
		BugParts.add(node, tm, plate_mat)
	# The soft joint underneath, joining this node to the next.
	BugParts.add(node, BugParts.ellipsoid(0.42 * taper, 0.13, 0.48, Color.WHITE, 14, 8), soft_mat, Vector3(0, -0.02, 0.0))
	# Two pairs of legs. They lean further back toward the tail.
	for half in 2:
		var pair := index * 2 + half
		for side in [-1.0, 1.0]:
			var hip := Vector3(side * 0.46 * taper, -0.06, -0.2 + 0.4 * float(half))
			var back := -0.15 - 0.03 * float(index)
			var out := Vector3(cos(back) * side, 0.0, -sin(back))
			var leg := BugParts.make_leg(node, leg_mat, hip, out, [0.36, 0.36, 0.22],
				[[0.0, 0.05, 1.0, 0.04], [0.0, 0.04, 1.0, 0.032], [0.0, 0.03, 1.0, 0.015]],
				{"col": YELLOW, "alt": YELLOW * 0.82, "bands": 0},
				{"ground": -NODE_Y, "reach": 0.82, "drop": 0.6, "up": 1.0, "outward": 0.9, "side": side,
				 "phase": fposmod(-float(pair) * WAVE + (0.5 if side < 0.0 else 0.0), 1.0)})
			leg["index"] = pair
			legs.append(leg)
	if last:
		for side in [-1.0, 1.0]:
			var ul := BugParts.add(node, BugParts.limb(1.0, [0.0, 0.07, 0.3, 0.065, 1.0, 0.03], YELLOW * 0.9, YELLOW * 0.7, 0, 5, 16, 9), leg_mat)
			BugParts.place(ul, Vector3(side * 0.3, -0.04, 0.35), Vector3(side * 0.62, -0.1, 1.3))

# speed: how fast the centipede moves (units per second). hide_legs: while coiled or burrowed.
func animate(delta: float, speed: float) -> void:
	time += delta
	var drive := clampf(speed / 2.5, 0.0, 1.0)
	phase += delta * BugParts.step_rate(speed, STRIDE, DUTY, 9.0)
	BugParts.gait(legs, phase, drive, DUTY, STRIDE, LIFT, delta)
	for an: Dictionary in antennae:
		var side: float = an["side"]
		var yaw := 0.35 + sin(time * 2.1 + side) * 0.15
		var pitch := 0.1 + sin(time * 1.5 + side * 1.7) * 0.08
		BugParts.chain(an["segs"], an["lens"], Vector3.ZERO, yaw, pitch, side, -0.02, 0.02)
