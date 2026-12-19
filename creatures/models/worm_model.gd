class_name WormModel
extends RefCounted

# A continuous annelid with a dark dorsal vessel and a smooth copper saddle.
const PINK := Color(0.68, 0.34, 0.32)
const DORSAL := Color(0.39, 0.135, 0.17)
const CLITELLUM := Color(0.84, 0.46, 0.29)

var skin_mat: StandardMaterial3D
var mouth_mat: StandardMaterial3D
var jaw_mat: StandardMaterial3D
var jaws: Array = []

func _init() -> void:
	skin_mat = BugParts.soft(Color.WHITE, 0.37, 0.33, 0.42)
	mouth_mat = BugParts.soft(Color(0.3, 0.07, 0.08), 0.35, 0.3, 0.8)
	jaw_mat = BugParts.chitin(Color(0.62, 0.38, 0.12), 0.25, 0.7)

func skin_colour(a: float, swell: float) -> Color:
	var up := sin(a)
	var c := PINK.lerp(DORSAL, smoothstep(0.1, 0.9, up))
	c = c.lerp(Color(0.88, 0.58, 0.43), smoothstep(0.05, 0.85, -up))
	c = c.lerp(Color(0.26, 0.07, 0.105), smoothstep(0.94, 1.0, up) * 0.72)
	c = c.lerp(CLITELLUM, swell * smoothstep(-0.88, -0.1, up))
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
	# Hood the upper jaw with a low arch that blends into the head.
	var hood := BugParts.shape(14, 24,
		func(t: float) -> Vector3: return Vector3(0, 0.245 - 0.06 * t, -0.42 - 0.4 * t),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(0.0, 1.0 - t * t))
			return Vector2(0.37 * r, 0.105 * r),
		BugParts.one,
		func(t: float, a: float) -> Color: return DORSAL.lerp(PINK, 0.25 + 0.4 * t - 0.15 * sin(a)))
	BugParts.add(head, hood, skin_mat)
	# A ring of hooked jaws set inside the mouth.
	for k in 6:
		var a := float(k) / 6.0 * TAU + 0.3
		var base := Vector3(cos(a) * 0.27, sin(a) * 0.22 - 0.04, -0.6)
		var tip := Vector3(cos(a) * 0.12, sin(a) * 0.1 - 0.04, -0.86)
		var jaw := BugParts.add(head, BugParts.limb(base.distance_to(tip), [0.0, 0.06, 0.6, 0.04, 1.0, 0.006], Color.WHITE), jaw_mat)
		BugParts.place(jaw, base, tip)
		jaws.append({"node": jaw, "base": base, "tip": tip, "angle": a})

# open: 0 closed .. 1 jaws flared wide (a bite).
func animate_jaws(open: float, time: float) -> void:
	for j: Dictionary in jaws:
		var a: float = j["angle"]
		var base: Vector3 = j["base"]
		var spread := 0.12 + 0.16 * open + 0.02 * sin(time * 3.0 + a)
		var tip := Vector3(cos(a) * spread, sin(a) * spread * 0.85 - 0.04, -0.86 - 0.08 * open)
		BugParts.place(j["node"], base, tip)
