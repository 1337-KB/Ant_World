class_name BeetleModel
extends Node3D

# A golden ground beetle (Carabus auratus), built in code. In the creature's own units it faces -Z
# with its feet on y = 0, about 3.4 units long.
#
#   elytra    the wing cases: metallic golden green, each with three broad lengthwise ridges and
#             fine grooves between, meeting in a straight dark seam down the back
#   pronotum  the shield behind the head: narrower than the elytra, with raised side edges
#   head      narrower again, with bulging eyes, long sickle-shaped jaws that cross, short palps and
#             two long orange 11-part antennae
#   legs      long, robust and orange, stepping in a tripod gait
#
# Beetle.gd moves `shell` (the elytra: it lifts them to rest, swells and spins them to roll) and
# `head` (pitch, hidden while rolling), so both are kept at the positions the old model used.

const STRIDE := 0.8
const DUTY := 0.55
const LIFT := 0.22

const GREEN := Color(0.6, 0.66, 0.2)        # metallic gold-green
const DARK := Color(0.09, 0.08, 0.06)
const ORANGE := Color(0.82, 0.42, 0.14)

var shell: Node3D
var head: Node3D
var metal_mat: StandardMaterial3D
var dark_mat: StandardMaterial3D
var leg_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
var legs: Array = []
var antennae: Array = []
var leg_nodes: Array = []
var phase := 0.0
var time := 0.0

func _ready() -> void:
	BugParts.begin("beetle")
	metal_mat = BugParts.chitin(GREEN, 0.3, 0.45, 0.75, 6.0)
	dark_mat = BugParts.chitin(DARK, 0.35, 0.4)
	leg_mat = BugParts.chitin(Color.WHITE, 0.4, 0.3)
	eye_mat = BugParts.eye(Color(0.04, 0.03, 0.02))
	build_body()
	build_head()
	build_legs()
	BugParts.end()
	time = randf() * 10.0
	animate(0.0, 0.0)

func build_body() -> void:
	# The elytra, in the shell pivot. Three broad ridges each side, fine grooves, a dark seam.
	shell = Node3D.new()
	shell.position = Vector3(0, 0.95, 0.15)
	add_child(shell)
	var el := BugParts.shape(44, 64,
		func(t: float) -> Vector3: return Vector3(0, -0.02 + 0.02 * sin(PI * t), lerpf(-0.95, 1.32, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.88 + 0.12, 0.0, 1.0)), 0.0))
			return Vector2(0.95 * r, 0.6 * r),
		func(t: float, a: float) -> float:
			var up := sin(a)
			if up < -0.1:
				return 1.0
			# Three broad raised ribs on each wing case (6 across the back), with grooves between.
			var x := cos(a)
			var rib := 0.5 + 0.5 * cos(x * PI * 6.0)
			return 1.0 + 0.018 * rib * smoothstep(-0.1, 0.4, up),
		func(t: float, a: float) -> Color:
			var up := sin(a)
			var x := cos(a)
			var c := Color(1, 1, 1)
			var groove := 1.0 - (0.5 + 0.5 * cos(x * PI * 6.0))
			c = c * lerpf(1.0, 0.86, groove * smoothstep(-0.1, 0.4, up))
			# Fine punctured lines between the ribs.
			c = c * (1.0 - 0.15 * pow(maxf(0.0, sin(x * PI * 18.0)), 8.0))
			if absf(x) < 0.03 and up > 0.0:
				c = Color(0.25, 0.25, 0.25)   # the seam where the wing cases meet
			if up < 0.0:
				c = c * 0.6
			return c, 2.25)
	BugParts.add(shell, el, metal_mat)

	# The underside (abdomen plates), dark.
	BugParts.add(self, BugParts.ellipsoid(0.78, 0.24, 1.05, Color.WHITE), dark_mat, Vector3(0, 0.62, 0.35))
	# Mesothorax, between the pronotum and the elytra.
	BugParts.add(self, BugParts.ellipsoid(0.32, 0.2, 0.22, Color.WHITE), dark_mat, Vector3(0, 0.78, -0.82))

	# The pronotum: a shield with raised side edges, narrower than the elytra.
	var pr := BugParts.shape(24, 40,
		func(t: float) -> Vector3: return Vector3(0, 0.86, lerpf(-0.72, -1.42, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)), 0.0))
			return Vector2(0.68 * r * lerpf(1.0, 0.86, t), 0.3 * r),
		func(_t: float, a: float) -> float:
			return 1.0 + 0.05 * smoothstep(0.8, 0.98, absf(cos(a))) * (1.0 if sin(a) > 0.0 else 0.0),
		func(_t: float, a: float) -> Color:
			var c := Color(1, 1, 1)
			if absf(cos(a)) < 0.05 and sin(a) > 0.0:
				c = Color(0.5, 0.5, 0.5)   # a faint midline groove
			if sin(a) < 0.0:
				c = c * 0.5
			return c, 2.6)
	BugParts.add(self, pr, metal_mat)

func build_head() -> void:
	head = Node3D.new()
	head.position = Vector3(0, 0.75, -1.35)
	add_child(head)
	var hm := BugParts.shape(20, 28,
		func(t: float) -> Vector3: return Vector3(0, 0.02 - 0.06 * t, lerpf(0.05, -0.62, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.9 + 0.08, 0.0, 1.0)), 0.0))
			return Vector2(0.42 * r * lerpf(1.0, 0.75, t), 0.25 * r),
		BugParts.one, func(_t: float, a: float) -> Color: return Color(1, 1, 1) * (0.55 if sin(a) < 0.0 else 1.0), 2.3)
	BugParts.add(head, hm, metal_mat)
	for side in [-1.0, 1.0]:
		# Bulging eyes.
		var e := BugParts.add(head, BugParts.ellipsoid(0.11, 0.12, 0.13, Color.WHITE), eye_mat, Vector3(side * 0.36, 0.05, -0.3))
		e.rotation.y = side * 0.3
		# Sickle jaws that cross at the tips.
		var jaw := BugParts.shape(14, 10,
			func(t: float) -> Vector3: return Vector3(-side * 0.22 * pow(t, 1.8), -0.01 * t, -0.42 * t),
			func(t: float) -> Vector2:
				var w := lerpf(0.085, 0.012, pow(t, 0.8))
				return Vector2(w, w * 0.5),
			BugParts.one, func(t: float, _a: float) -> Color: return Color(0.6, 0.35, 0.2).lerp(Color(0.15, 0.1, 0.08), t), 2.4)
		BugParts.add(head, jaw, dark_mat, Vector3(side * 0.17, -0.08, -0.55), Vector3(0, side * 0.15, 0))
		# Palps.
		var palp := BugParts.add(head, BugParts.limb(0.22, [0.0, 0.03, 1.0, 0.022], ORANGE, ORANGE * 0.8, 0, 2), leg_mat)
		BugParts.place(palp, Vector3(side * 0.12, -0.12, -0.55), Vector3(side * 0.22, -0.24, -0.72))
		# Antennae: 11 orange segments, from between the eye and the jaw.
		var root := Node3D.new()
		root.position = Vector3(side * 0.3, 0.02, -0.5)
		head.add_child(root)
		var segs: Array = []
		var lens: Array = []
		for k in 11:
			var l := 0.24 if k == 0 else (0.1 if k == 1 else 0.15)
			var r := 0.035 if k == 0 else 0.025
			segs.append(BugParts.add(root, BugParts.limb(l, [0.0, r, 1.0, r * 0.85], ORANGE * (0.9 if k > 3 else 1.1)), leg_mat))
			lens.append(l)
		antennae.append({"side": side, "segs": segs, "lens": lens})

func build_legs() -> void:
	var hips := [Vector3(0.3, 0.6, -1.0), Vector3(0.36, 0.58, -0.55), Vector3(0.4, 0.58, -0.08)]
	var lens := [[0.7, 0.66, 0.46], [0.76, 0.76, 0.5], [0.9, 0.95, 0.6]]
	var angles := [0.75, -0.1, -0.8]
	for i in 3:
		for side in [-1.0, 1.0]:
			var h: Vector3 = hips[i]
			var hip := Vector3(h.x * side, h.y, h.z)
			var a: float = angles[i]
			var out := Vector3(cos(a) * side, 0.0, -sin(a))
			var phase_v := 0.0 if ((i == 0 and side > 0) or (i == 1 and side < 0) or (i == 2 and side > 0)) else 0.5
			var leg := BugParts.make_leg(self, leg_mat, hip, out, lens[i],
				[[0.0, 0.07, 0.4, 0.09, 1.0, 0.06], [0.0, 0.05, 1.0, 0.06], [0.0, 0.04, 1.0, 0.025]],
				{"col": ORANGE, "alt": ORANGE * 0.85, "bands": 0},
				{"ground": 0.0, "reach": 0.8, "drop": 0.45, "up": 1.0, "outward": 0.8, "phase": phase_v, "side": side, "foot_beads": 5})
			legs.append(leg)
			leg_nodes.append_array([leg["upper"], leg["lower"], leg["foot_mesh"]])
			var cx := BugParts.add(self, BugParts.ellipsoid(0.1, 0.09, 0.14, Color.WHITE), dark_mat, (hip + Vector3(0, 0.0, 0)) * Vector3(0.7, 1.0, 1.0))
			leg_nodes.append(cx)

func set_legs_visible(on: bool) -> void:
	for n: Node3D in leg_nodes:
		n.visible = on

func animate(delta: float, speed: float) -> void:
	time += delta
	var drive := clampf(speed / 2.0, 0.0, 1.0)
	phase += delta * BugParts.step_rate(speed, STRIDE, DUTY, 7.0)
	BugParts.gait(legs, phase, drive, DUTY, STRIDE, LIFT, delta)
	for an: Dictionary in antennae:
		var side: float = an["side"]
		var yaw := 0.45 + sin(time * 1.9 + side) * 0.12
		var pitch := 0.25 + sin(time * 1.3 + side * 2.0) * 0.08
		BugParts.chain(an["segs"], an["lens"], Vector3.ZERO, yaw, pitch, side, -0.04, 0.03)
