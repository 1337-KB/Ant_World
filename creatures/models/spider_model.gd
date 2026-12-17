class_name SpiderModel
extends Node3D

# A wolf spider (Lycosidae), built in code. In the creature's own units: it faces -Z and its feet
# stand on y = 0. About 3 units long in the body, legs spanning about 5.
#
#   cephalothorax  dark brown with a wide pale band down the middle
#   eyes           a row of four small eyes low on the face, two very large forward eyes above them,
#                  and two medium eyes further back on top (the wolf spider 4-2-2 pattern). They
#                  shine faintly, the way wolf spider eyes catch a torch at night.
#   chelicerae     two stout, hairy jaw bases with dark fangs, and short leg-like pedipalps
#   abdomen        grey-brown and hairy, with a dark heart-shaped mark and chevrons behind it
#   legs           eight long, stout, faintly banded legs: femur, patella-and-tibia, then metatarsus
#                  and tarsus, placed by inverse kinematics and stepping in an alternating gait
#                  (L1 R2 L3 R4 together, then the other four)

const STRIDE := 0.9
const DUTY := 0.6
const LIFT := 0.35

const BROWN := Color(0.24, 0.16, 0.1)
const PALE := Color(0.55, 0.43, 0.3)
const GREY := Color(0.33, 0.27, 0.21)

var shell_mat: StandardMaterial3D
var leg_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
var fang_mat: StandardMaterial3D
var hair_mat: StandardMaterial3D
var legs: Array = []
var palps: Array = []
var abdomen: Node3D
var front: Node3D
var phase := 0.0
var time := 0.0
# Set by the spider every frame for its pounce (spider.gd). In the model's own units.
var drop := 0.0      # how far the body is lowered toward the ground (negative: pushed up on straight legs)
var spread := 0.0    # feet splayed outward, as when it braces for a landing
var air := 0.0       # 0: feet planted on the ground, 1: legs off the ground, reaching ahead and down
var sag := 0.0       # the abdomen lagging behind the body's bounce

func _ready() -> void:
	BugParts.begin("spider")
	# Furry, not shiny: a rough surface with a soft bright edge, the way short hair catches the light.
	shell_mat = BugParts.chitin(Color.WHITE, 0.85, 0.0)
	shell_mat.rim = 0.6
	shell_mat.rim_tint = 0.85
	leg_mat = BugParts.chitin(Color.WHITE, 0.8, 0.0)
	leg_mat.rim = 0.5
	leg_mat.rim_tint = 0.85
	eye_mat = BugParts.eye(Color(0.02, 0.02, 0.02), Color(0.6, 0.7, 0.6), 0.05)
	fang_mat = BugParts.chitin(Color(0.08, 0.05, 0.04), 0.25, 0.6)
	hair_mat = BugParts.hair_mat(Color(0.55, 0.45, 0.33))
	front = Node3D.new()
	add_child(front)
	build_cephalothorax()
	build_abdomen()
	build_legs()
	BugParts.end()
	time = randf() * 10.0
	animate(0.0, 0.0)

func build_cephalothorax() -> void:
	# Domed and highest toward the eyes, with a pale central band.
	var mesh := BugParts.shape(30, 28,
		func(t: float) -> Vector3: return Vector3(0, 0.98 + 0.08 * sin(PI * clampf(t * 1.3, 0.0, 1.0)), lerpf(0.05, -1.3, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.95 + 0.03, 0.0, 1.0)), 0.0))
			var w := 0.56 * r * lerpf(1.0, 0.7, smoothstep(0.55, 1.0, t))
			return Vector2(w, 0.34 * r),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var up := sin(a)
			var band := 1.0 - smoothstep(0.22, 0.42, absf(cos(a)))
			band *= smoothstep(0.1, 0.4, up)
			var c := BROWN.lerp(PALE, band * 0.9)
			# Faint dark lines radiating from the middle of the carapace.
			c *= 1.0 - 0.18 * maxf(0.0, sin(a * 8.0 + t * 2.0)) * smoothstep(0.3, 0.7, up) * (1.0 - band)
			return c * lerpf(0.7, 1.0, up * 0.5 + 0.5), 2.2)
	BugParts.add(front, mesh, shell_mat)
	# Short hairs all over it.
	BugParts.hairs(front, 160, func(rng: RandomNumberGenerator) -> Array:
		var t := rng.randf_range(0.05, 0.95)
		var a := rng.randf_range(0.15, PI - 0.15)
		var r := sqrt(sin(PI * t))
		var w := 0.56 * r * lerpf(1.0, 0.7, smoothstep(0.55, 1.0, t))
		var p := Vector3(cos(a) * w, 0.98 + 0.08 * sin(PI * clampf(t * 1.3, 0.0, 1.0)) + sin(a) * 0.34 * r, lerpf(0.05, -1.3, t))
		return [p, Vector3(cos(a), sin(a), 0.8)], 0.05, 0.11, hair_mat, 1.2, 3)

	# Eyes: four small in a row low on the face, two very large above, two medium behind on top.
	var eyes := [
		[Vector3(-0.17, 0.98, -1.29), 0.045], [Vector3(-0.06, 0.96, -1.31), 0.045],
		[Vector3(0.06, 0.96, -1.31), 0.045], [Vector3(0.17, 0.98, -1.29), 0.045],
		[Vector3(-0.12, 1.13, -1.24), 0.1], [Vector3(0.12, 1.13, -1.24), 0.1],
		[Vector3(-0.2, 1.27, -1.04), 0.075], [Vector3(0.2, 1.27, -1.04), 0.075],
	]
	for e: Array in eyes:
		var r: float = e[1]
		BugParts.add(front, BugParts.ellipsoid(r, r, r * 0.8, Color.WHITE, 14, 8), eye_mat, e[0])

	# Chelicerae: two stout bulging jaw bases under the eyes, with curved dark fangs.
	for side in [-1.0, 1.0]:
		var ch := BugParts.add(front, BugParts.ellipsoid(0.13, 0.2, 0.13, BROWN * 1.1, 14, 10), shell_mat, Vector3(side * 0.12, 0.78, -1.33))
		ch.rotation.x = 0.35
		var fang := BugParts.add(front, BugParts.limb(0.16, [0.0, 0.035, 1.0, 0.006], Color.WHITE), fang_mat)
		BugParts.place(fang, Vector3(side * 0.12, 0.6, -1.42), Vector3(side * 0.02, 0.52, -1.5))
		# Pedipalps: short leg-like feelers either side of the jaws.
		var palp := Node3D.new()
		palp.position = Vector3(side * 0.22, 0.82, -1.25)
		front.add_child(palp)
		var p1 := BugParts.add(palp, BugParts.limb(0.32, [0.0, 0.045, 1.0, 0.04], BROWN * 1.3), leg_mat)
		var p2 := BugParts.add(palp, BugParts.limb(0.28, [0.0, 0.04, 1.0, 0.035], BROWN * 1.2, PALE), leg_mat)
		palps.append({"node": palp, "a": p1, "b": p2, "side": side})

func build_abdomen() -> void:
	abdomen = Node3D.new()
	abdomen.position = Vector3(0, 1.02, 0.12)
	add_child(abdomen)
	# The pedicel: the thin waist between the two body parts.
	BugParts.add(self, BugParts.limb(0.22, [0.0, 0.09, 1.0, 0.1], BROWN * 0.8), shell_mat, Vector3(0, 0.98, 0.18))
	var mesh := BugParts.shape(40, 30,
		func(t: float) -> Vector3: return Vector3(0, 0.02 * sin(PI * t) - 0.06 * t, lerpf(0.0, 1.75, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t, 0.0, 1.0)), 0.0)) * lerpf(1.0, 0.85, t)
			return Vector2(0.7 * r, 0.58 * r),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var up := sin(a)
			var x := cos(a)
			var c := GREY
			# The dark heart mark in front, then a row of chevrons fading toward the spinnerets.
			var heart := (1.0 - smoothstep(0.1, 0.18 + 0.12 * sin(PI * clampf(t * 2.2, 0.0, 1.0)), absf(x))) * (1.0 - smoothstep(0.35, 0.5, t))
			var chev := 0.0
			if t > 0.4:
				var v := fposmod(t * 7.0 + absf(x) * 2.2, 1.0)
				chev = (1.0 - smoothstep(0.0, 0.25, absf(v - 0.5))) * (1.0 - smoothstep(0.3, 0.6, absf(x)))
			var mark := maxf(heart, chev * 0.8) * smoothstep(0.3, 0.7, up)
			c = c.lerp(BROWN * 0.42, mark)
			# Pale edges either side of the mark, and a paler belly.
			c = c.lerp(PALE, smoothstep(0.35, 0.55, absf(x)) * smoothstep(0.2, 0.6, up) * 0.4)
			if up < -0.3:
				c = c.lerp(PALE * 0.9, 0.5)
			return c)
	BugParts.add(abdomen, mesh, shell_mat)
	BugParts.hairs(abdomen, 380, func(rng: RandomNumberGenerator) -> Array:
		var t := rng.randf_range(0.04, 0.97)
		var a := rng.randf_range(-0.4, PI + 0.4)
		var r := sqrt(sin(PI * t)) * lerpf(1.0, 0.85, t)
		var p := Vector3(cos(a) * 0.7 * r, 0.02 * sin(PI * t) - 0.06 * t + sin(a) * 0.58 * r, 1.75 * t)
		return [p, Vector3(cos(a), sin(a), 1.0)], 0.06, 0.13, hair_mat, 2.2, 5)
	# Spinnerets at the tip.
	for side in [-1.0, 1.0]:
		var sp := BugParts.add(abdomen, BugParts.limb(0.12, [0.0, 0.035, 1.0, 0.02], BROWN), shell_mat)
		BugParts.place(sp, Vector3(side * 0.04, -0.12, 1.66), Vector3(side * 0.06, -0.16, 1.78))

func build_legs() -> void:
	# Hips round the edge of the cephalothorax, front to back. Lengths: femur, patella+tibia, metatarsus+tarsus.
	var hips_z := [-0.98, -0.66, -0.34, -0.05]
	var lens := [[1.05, 1.05, 0.95], [0.95, 0.95, 0.85], [0.88, 0.85, 0.8], [1.12, 1.12, 1.12]]
	var angles := [0.95, 0.32, -0.3, -0.95]   # where each pair reaches: forward ... backward
	for i in 4:
		for side in [-1.0, 1.0]:
			var hip := Vector3(side * 0.45, 0.88, float(hips_z[i]))
			var a: float = angles[i]
			var out := Vector3(cos(a) * side, 0.0, -sin(a))
			# Alternating tetrapod gait: L1 R2 L3 R4 step together, then R1 L2 R3 L4.
			var group := (i % 2) if side < 0.0 else ((i + 1) % 2)
			var leg := BugParts.make_leg(self, leg_mat, hip, out, lens[i],
				[[0.0, 0.085, 0.5, 0.095, 1.0, 0.075], [0.0, 0.075, 1.0, 0.06], [0.0, 0.055, 1.0, 0.03]],
				{"col": BROWN * 1.35, "alt": BROWN * 0.85, "bands": 2},
				{"ground": 0.0, "reach": 0.74, "drop": 1.0, "up": 1.6, "outward": 0.45, "phase": 0.5 * float(group), "side": side, "foot_beads": 2})
			legs.append(leg)
			# Coxa: a short stub joining the leg to the body.
			var cx := BugParts.add(self, BugParts.limb(0.18, [0.0, 0.1, 1.0, 0.09], BROWN), leg_mat)
			BugParts.place(cx, Vector3(side * 0.3, 0.86, float(hips_z[i])), hip)
	# Hairs on the legs, as spines along the upper and lower segments.
	for leg: Dictionary in legs:
		for part: String in ["upper", "lower"]:
			var mesh_node: MeshInstance3D = leg[part]
			var length := float(leg["l1"]) if part == "upper" else float(leg["l2"])
			BugParts.hairs(mesh_node, 14, func(rng: RandomNumberGenerator) -> Array:
				var t := rng.randf_range(0.1, 0.9)
				var a := rng.randf_range(0.0, TAU)
				return [Vector3(cos(a) * 0.07, sin(a) * 0.07, -length * t), Vector3(cos(a), sin(a), 0.9)], 0.08, 0.15, hair_mat, 1.4, 11)

# speed: how fast the spider moves, in its own units per second.
func animate(delta: float, speed: float) -> void:
	time += delta
	var drive := clampf(speed / 2.0, 0.0, 1.0)
	phase += delta * BugParts.step_rate(speed, STRIDE, DUTY, 5.0)
	BugParts.gait(legs, phase, drive, DUTY, STRIDE, LIFT, delta, self if air < 0.01 else null)
	# The body sinks or rises while the feet stay where they are on the ground (or leave it, in a leap).
	position.y = -drop
	if absf(drop) > 0.001 or spread > 0.001 or air > 0.001:
		for leg: Dictionary in legs:
			var f: Vector3 = leg["foot"]
			var rest: Vector3 = leg["rest"]
			var planted := Vector3(f.x * (1.0 + spread), f.y + drop, f.z * (1.0 + spread * 0.4))
			# In the air the legs reach out ahead and down, ready to take the landing.
			var hang := Vector3(rest.x * 0.92, rest.y - 0.15 + drop, rest.z * 0.95 - 0.25)
			BugParts.solve(leg, planted.lerp(hang, air))
	# The body bobs a little with the steps; the abdomen sways and lags.
	front.position.y = sin(phase * TAU * 2.0) * 0.02 * drive
	abdomen.rotation.x = sin(phase * TAU * 2.0 + 0.8) * 0.03 * drive + sin(time * 0.9) * 0.015 + sag
	abdomen.rotation.y = sin(phase * TAU + 0.5) * 0.04 * drive
	# Palps tap and wave.
	for p: Dictionary in palps:
		var side: float = p["side"]
		var a := Vector3.ZERO
		var lift := 0.35 + sin(time * 2.6 + side * 1.5) * 0.15
		var knee := a + Vector3(side * 0.12, lift * 0.4, -0.28)
		var tip := knee + Vector3(side * 0.05, -0.3 - lift * 0.2, -0.12)
		BugParts.place(p["a"], a, knee)
		BugParts.place(p["b"], knee, tip)
