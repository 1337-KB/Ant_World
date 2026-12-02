class_name WormModel
extends RefCounted

# The tunnel worm, built in code for TunnelWorm.gd: a giant earthworm-like annelid. The worm keeps
# its own chain of segment nodes (they follow the path the head took); this builds the parts into the
# head node and those segment nodes.
#
#   body       soft, wet, glistening pinkish-brown skin, darker along the back, divided into many
#              fine rings (annuli), with rows of tiny bristles (setae) along the sides and belly
#   clitellum  the swollen, paler saddle band about a third of the way down the body
#   head       a rounded tip with the fleshy lip (prostomium) over the mouth
#   jaws       the one invented part: inside the mouth a ring of hooked amber jaws, like those of
#              bloodworms (Glycera), because the game's worm bites

const RING_COUNT := 7         # fine rings (annuli) on each segment node
const PINK := Color(0.66, 0.38, 0.34)
const DORSAL := Color(0.42, 0.22, 0.21)
const CLITELLUM := Color(0.85, 0.5, 0.4)

var skin_mat: StandardMaterial3D
var mouth_mat: StandardMaterial3D
var jaw_mat: StandardMaterial3D
var setae_mat: StandardMaterial3D
var jaws: Array = []

func _init() -> void:
	skin_mat = BugParts.soft(Color.WHITE, 0.3, 0.45, 0.7)
	mouth_mat = BugParts.soft(Color(0.3, 0.07, 0.08), 0.35, 0.3, 0.8)
	jaw_mat = BugParts.chitin(Color(0.62, 0.38, 0.12), 0.25, 0.7)
	setae_mat = BugParts.hair_mat(Color(0.85, 0.75, 0.6))

func skin_colour(a: float, swell: float) -> Color:
	var up := sin(a)
	var c := PINK.lerp(DORSAL, smoothstep(0.1, 0.9, up))
	c = c.lerp(CLITELLUM, swell)
	return c * lerpf(1.05, 0.95, up * 0.5 + 0.5)

func build_head(head: Node3D) -> void:
	BugParts.begin("worm_head")
	# A rounded front tip, the lip over the mouth, and the mouth itself.
	var hm := BugParts.shape(24, 30,
		func(t: float) -> Vector3: return Vector3(0, 0, lerpf(0.55, -0.72, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * clampf(t * 0.6 + 0.4, 0.0, 1.0)), 0.0)) if t > 0.0 else 1.0
			r *= 1.0 - 0.02 * pow(maxf(0.0, cos(t * PI * 2.0 * 4.0)), 6.0)   # fine rings
			return Vector2(0.62 * r, 0.52 * r),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var c := skin_colour(a, 0.0)
			var ring := pow(maxf(0.0, cos(t * PI * 2.0 * 4.0)), 6.0)
			return c * (1.0 - 0.2 * ring), 2.0)
	BugParts.add(head, hm, skin_mat)
	BugParts.add(head, BugParts.ellipsoid(0.36, 0.3, 0.14, Color.WHITE, 18, 8), mouth_mat, Vector3(0, -0.04, -0.66))
	var lip := BugParts.add(head, BugParts.ellipsoid(0.24, 0.12, 0.2, PINK * 1.1, 16, 8), skin_mat, Vector3(0, 0.25, -0.66))
	lip.rotation.x = -0.25
	# A ring of hooked jaws set inside the mouth.
	for k in 6:
		var a := float(k) / 6.0 * TAU + 0.3
		var base := Vector3(cos(a) * 0.27, sin(a) * 0.22 - 0.04, -0.6)
		var tip := Vector3(cos(a) * 0.12, sin(a) * 0.1 - 0.04, -0.86)
		var jaw := BugParts.add(head, BugParts.limb(base.distance_to(tip), [0.0, 0.06, 0.6, 0.04, 1.0, 0.006], Color.WHITE), jaw_mat)
		BugParts.place(jaw, base, tip)
		jaws.append({"node": jaw, "base": base, "tip": tip, "angle": a})

# One segment node: a ringed stretch of body (long enough to overlap its neighbours, so the worm reads
# as one tube), with the clitellum on the second and third.
func build_segment(node: Node3D, index: int, count: int) -> void:
	BugParts.begin("worm_seg_%d_%d" % [index, count])
	var taper := 1.0 - 0.07 * float(index)
	var swell := 1.0 if (index == 1 or index == 2) else 0.0
	var tail := index == count - 1
	var m := BugParts.shape(36, 28,
		func(t: float) -> Vector3: return Vector3(0, 0, lerpf(-0.55, 0.55 if not tail else 0.75, t)),
		func(t: float) -> Vector2:
			var r := taper
			if tail:
				r *= sqrt(maxf(1.0 - pow(t, 3.0), 0.0))   # the blunt tail end
			else:
				r *= lerpf(0.85, 1.0, sqrt(sin(PI * t)))
			r *= 1.0 + 0.06 * swell
			r *= 1.0 - 0.025 * pow(maxf(0.0, cos(t * PI * 2.0 * float(RING_COUNT))), 6.0)
			return Vector2(0.55 * r, 0.45 * r),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var ring := pow(maxf(0.0, cos(t * PI * 2.0 * float(RING_COUNT))), 6.0)
			return skin_colour(a, swell * 0.8) * (1.0 - 0.22 * ring), 2.0)
	BugParts.add(node, m, skin_mat)
	# Rows of tiny bristles along the lower sides.
	BugParts.hairs(node, 40, func(rng: RandomNumberGenerator) -> Array:
		var t := float(rng.randi_range(0, RING_COUNT - 1)) / float(RING_COUNT) + 0.07
		var a: float = [-0.25, -0.8, PI + 0.25, PI + 0.8][rng.randi_range(0, 3)]
		var p := Vector3(cos(a) * 0.55 * taper, sin(a) * 0.45 * taper, lerpf(-0.55, 0.55, t))
		return [p, Vector3(cos(a), sin(a), 0.6)], 0.04, 0.07, setae_mat, 1.5, index + 1)

# open: 0 closed .. 1 jaws flared wide (a bite).
func animate_jaws(open: float, time: float) -> void:
	for j: Dictionary in jaws:
		var a: float = j["angle"]
		var base: Vector3 = j["base"]
		var spread := 0.12 + 0.16 * open + 0.02 * sin(time * 3.0 + a)
		var tip := Vector3(cos(a) * spread, sin(a) * spread * 0.85 - 0.04, -0.86 - 0.08 * open)
		BugParts.place(j["node"], base, tip)
