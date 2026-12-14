class_name FireflyModel
extends Node3D

# A common eastern firefly (Photinus pyralis) in flight, built in code. About 1.3 units long, facing -Z.
#
#   pronotum   the big shield that covers the head from above: pink with a black centre spot and
#              pale yellow edges
#   head       tucked under the shield, with large eyes and two thin antennae
#   elytra     soft, dark brown wing cases with narrow yellow edges, held up and out while it flies
#   wings      the clear, smoky hind wings that do the flying (they flap)
#   lantern    the last segments under the abdomen: pale yellow, glowing yellow-green
#
# Firefly.gd uses glow_mat (it pulses the glow) and calls flap() every frame: the hind wings beat about their
# hinges and the raised wing cases rock with them.

var glow_mat: StandardMaterial3D
var wings: Array[MeshInstance3D] = []
var elytra: Array[Node3D] = []      # the wing-case hinges, so they can rock in time with the beat
var elytra_rest: Array[Vector3] = []
var shell_mat: StandardMaterial3D
var soft_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
var wing_mat: StandardMaterial3D
var antennae: Array = []
var time := randf() * 10.0

const BROWN := Color(0.16, 0.12, 0.09)
const YELLOW := Color(0.9, 0.8, 0.38)
const PINK := Color(0.9, 0.42, 0.42)

func _ready() -> void:
	BugParts.begin("firefly")
	shell_mat = BugParts.chitin(Color.WHITE, 0.55, 0.15)
	soft_mat = BugParts.soft(Color.WHITE, 0.5, 0.2)
	eye_mat = BugParts.eye(Color(0.06, 0.05, 0.05))
	# The hind wings: pale smoky gold and fairly solid, faintly lit by the lantern beneath them, so you can see
	# them beat even at night. (Nearly clear wings were invisible in the dark, so they looked still.)
	wing_mat = BugParts.membrane(Color(0.86, 0.82, 0.62), 1.0)
	wing_mat.emission_enabled = true
	wing_mat.emission = Color(0.42, 0.48, 0.18)
	wing_mat.emission_energy_multiplier = 0.7
	glow_mat = StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.92, 0.95, 0.55)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(0.7, 1.0, 0.2)
	glow_mat.emission_energy_multiplier = 2.0
	glow_mat.roughness = 0.4

	# Abdomen: dark segments, then the glowing lantern segments at the end (underneath and the tip).
	var ab := BugParts.shape(30, 22,
		func(t: float) -> Vector3: return Vector3(0, -0.05 - 0.04 * t, lerpf(0.05, 0.78, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.85 + 0.12, 0.0, 1.0)), 0.0))
			r *= 1.0 - 0.04 * pow(maxf(0.0, cos(t * PI * 2.0 * 4.0)), 8.0)
			return Vector2(0.2 * r, 0.14 * r),
		BugParts.one,
		func(t: float, _a: float) -> Color: return BROWN * 1.6 if t < 0.55 else YELLOW, 2.0)
	BugParts.add(self, ab, soft_mat)
	# The lantern: a glowing shell over the underside of the last segments.
	var lantern := BugParts.shape(16, 22,
		func(t: float) -> Vector3: return Vector3(0, -0.09 - 0.03 * t, lerpf(0.42, 0.8, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.7 + 0.3, 0.0, 1.0)), 0.0))
			return Vector2(0.205 * r, 0.13 * r),
		BugParts.one, func(_t: float, _a: float) -> Color: return Color.WHITE, 2.0)
	BugParts.add(self, lantern, glow_mat)

	# Thorax under the shield, and the head tucked under its front edge.
	BugParts.add(self, BugParts.ellipsoid(0.2, 0.13, 0.18, BROWN), shell_mat, Vector3(0, -0.02, -0.05))
	BugParts.add(self, BugParts.ellipsoid(0.12, 0.1, 0.1, BROWN), shell_mat, Vector3(0, -0.08, -0.33))
	for side in [-1.0, 1.0]:
		BugParts.add(self, BugParts.ellipsoid(0.07, 0.08, 0.08, Color.WHITE), eye_mat, Vector3(side * 0.1, -0.08, -0.36))
		var root := Node3D.new()
		root.position = Vector3(side * 0.04, -0.05, -0.42)
		add_child(root)
		var segs: Array = []
		var lens: Array = []
		for k in 11:
			segs.append(BugParts.add(root, BugParts.limb(0.045, [0.0, 0.014, 1.0, 0.012], BROWN * 1.3), shell_mat))
			lens.append(0.045)
		antennae.append({"side": side, "segs": segs, "lens": lens})

	# The pronotum shield: pink with a black centre spot, pale edges, covering the head from above.
	var pr := BugParts.shape(18, 30,
		func(t: float) -> Vector3: return Vector3(0, 0.07 - 0.07 * t * t, lerpf(0.02, -0.44, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.75 + 0.25, 0.0, 1.0)), 0.0))
			return Vector2(0.27 * r, 0.06 * r),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var x := absf(cos(a))
			if sin(a) < 0.0:
				return BROWN
			if x > 0.72 or t > 0.82:
				return YELLOW
			if pow(x / 0.2, 2.0) + pow((t - 0.45) / 0.17, 2.0) < 1.0:
				return Color(0.08, 0.06, 0.06)   # the round black centre spot
			return PINK, 2.0)
	BugParts.add(self, pr, shell_mat)

	# Elytra: held up and out in flight, dark with yellow outer edges.
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(side * 0.06, 0.05, 0.03)
		hinge.rotation = Vector3(-0.35, side * 0.35, side * 0.6)
		add_child(hinge)
		elytra.append(hinge)
		elytra_rest.append(hinge.rotation)
		var el := BugParts.shape(20, 16,
			func(t: float) -> Vector3: return Vector3(side * 0.1, 0.0, lerpf(0.0, 0.72, t)),
			func(t: float) -> Vector2:
				var r := sqrt(maxf(sin(PI * clampf(t * 0.85 + 0.15, 0.0, 1.0)), 0.0))
				return Vector2(0.11 * r, 0.03 * r),
			BugParts.one,
			func(_t: float, a: float) -> Color:
				return YELLOW if (cos(a) * side > 0.75) else BROWN * 1.2, 2.0)
		BugParts.add(hinge, el, shell_mat)

	# Hind wings: clear and smoky with dark veins near the front edge. Each mesh's origin is its hinge.
	for side in [-1.0, 1.0]:
		var outline := PackedVector2Array()
		for k in 20:
			var u := float(k) / 19.0 * PI
			outline.append(Vector2(side * (0.03 + 0.7 * sin(u) * (0.55 + 0.45 * sin(u * 0.5))), lerpf(-0.08, 0.32, 0.5 - 0.5 * cos(u)) + 0.12 * sin(u) * sin(u)))
		var mesh := BugParts.sheet(outline, func(p: Vector2) -> Color:
			var vein := 1.0 - smoothstep(0.0, 0.05, absf(p.y + 0.02 - 0.1 * absf(p.x)))
			return Color(0.8, 0.76, 0.6, 0.6).lerp(Color(0.3, 0.24, 0.18, 0.95), vein))
		var w := MeshInstance3D.new()
		w.mesh = mesh
		w.material_override = wing_mat
		w.position = Vector3(side * 0.08, 0.04, 0.0)
		add_child(w)
		wings.append(w)

	# Legs, folded under the body in flight. (Built inside the shared-mesh block too: they are the same on every
	# firefly, and making them afresh for each one was most of the cost of a firefly appearing.)
	var leg_mat := BugParts.chitin(Color.WHITE, 0.6, 0.0)
	for i in 3:
		for side in [-1.0, 1.0]:
			var a := Vector3(side * 0.08, -0.1, -0.15 + 0.12 * float(i))
			var k := a + Vector3(side * 0.2, -0.05, 0.05 + 0.05 * float(i))
			var f := k + Vector3(side * 0.05, -0.18, 0.12)
			var s1 := BugParts.add(self, BugParts.limb(a.distance_to(k), [0.0, 0.025, 1.0, 0.02], BROWN * 1.4), leg_mat)
			BugParts.place(s1, a, k)
			var s2 := BugParts.add(self, BugParts.limb(k.distance_to(f), [0.0, 0.02, 1.0, 0.012], BROWN * 1.4), leg_mat)
			BugParts.place(s2, k, f)
	BugParts.end()

# One beat of the wings at time t. The hind wings sweep well up and down (faster on the downstroke), and the
# wing cases, held up and out, rock a little with each beat the way a real firefly's do.
const BEAT := 52.0      # radians per second: about 8 beats a second
const SWEEP := 0.85     # how far each wing swings up and down (radians)
func flap(t: float) -> void:
	var s := sin(t * BEAT)
	var beat := s * SWEEP + 0.12 * sin(t * BEAT * 2.0)   # a quicker downstroke
	if wings.size() == 2:
		wings[0].rotation.z = beat
		wings[1].rotation.z = -beat
	for i in elytra.size():
		var side := -1.0 if i == 0 else 1.0
		var r: Vector3 = elytra_rest[i]
		elytra[i].rotation = Vector3(r.x, r.y, r.z + side * s * 0.14)

func animate(delta: float) -> void:
	time += delta
	for an: Dictionary in antennae:
		var side: float = an["side"]
		BugParts.chain(an["segs"], an["lens"], Vector3.ZERO, 0.4 + sin(time * 2.0 + side) * 0.1, 0.25, side, -0.03, 0.02)
