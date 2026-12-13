extends "res://creatures/models/sculpt/insect_design.gd"

# The pseudoscorpion of the highlands: a book scorpion (Chelifer cancroides), sculpted from distance fields from
# photographs. orchid_mantis/bake.gd bakes it ("-- pseudoscorpion") into pseudoscorpion.scn, which
# pseudoscorpion_model.gd loads in play, so none of this runs in play. Change it, then bake again.
#   carapace    the shield over the front of the body (the prosoma), dark chestnut and finely granular, narrowing to a
#               rounded front with a small black eye at each corner and two furrows across it; underneath, the coxae
#               the legs turn in
#   chelicerae  the little jaws under its front edge, each a pale pincer
#   abdomen     the opisthosoma: a broad, flattened oval of eleven tergites, each split down the middle, dark plates on
#               pale amber membrane, so the back is banded; paler plates underneath
#   pedipalps   the "claws": long, glossy and red-brown, a knobbly trochanter, then a slender femur and a club-shaped
#               patella each on a narrow stalk, then the chela, a swollen hand with two long curved fingers, the outer
#               one hinged so it opens. Long sensory hairs stand out from the hand and fingers.
#   legs        eight slender, pale amber legs, the front two pairs reaching forward and the back two back
# Model space: faces -Z, up +Y, feet on y = 0, about 1.6 units long without the pedipalps: its size in play. Parts on
# both sides are sculpted on the right (+X) and mirrored.

const Rig := preload("res://creatures/models/pseudoscorpion/pseudoscorpion_model.gd")

# Colours, sRGB.
const CARAPACE := Color(0.25, 0.12, 0.06)
const GRANULE := Color(0.38, 0.2, 0.1)
const PLATE := Color(0.3, 0.16, 0.08)
const MEMBRANE := Color(0.72, 0.54, 0.33)
const UNDER := Color(0.62, 0.45, 0.28)
const PALP := Color(0.37, 0.11, 0.05)
const PALP_DARK := Color(0.14, 0.035, 0.02)
const LEG := Color(0.74, 0.57, 0.37)
const LEG_DARK := Color(0.5, 0.34, 0.2)
const EYE_COL := Color(0.05, 0.04, 0.035)
const CHELICERA := Color(0.84, 0.68, 0.46)
const HAIR := Color(0.9, 0.82, 0.68)

# Carapace: its back edge, the two furrows across it, and its eyes (snapped onto it).
const CARA_BACK := -0.1
const FURROWS := [-0.37, -0.23]
const EYE_GUESS := Vector3(0.09, 0.41, -0.545)
const EYE_R := 0.021
# Abdomen: from under the back of the carapace to its tip.
const ABD_Z := Vector2(-0.16, 0.98)
const TERGITES := 11
# The pedipalp, held out to the side and forward: where it turns on the body (its coxa), the trochanter's knob, then the
# ends of the femur, patella and hand.
const PALP_BASE := Vector3(0.12, 0.3, -0.52)
const TROCHANTER := Vector3(0.165, 0.315, -0.545)
const FEMUR_A := Vector3(0.2, 0.32, -0.56)
const FEMUR_B := Vector3(0.625, 0.43, -0.8)
const PATELLA_B := Vector3(0.6475, 0.376, -1.246)
const HAND_B := Vector3(0.59, 0.357, -1.56)
# Walking legs: hip, resting foot tip, femur, tibia and tarsus lengths, femur radius.
const LEGS := {
	"l1": [Vector3(0.15, 0.27, -0.45), Vector3(0.56, 0.0, -0.88), 0.32, 0.32, 0.18, 0.024],
	"l2": [Vector3(0.19, 0.27, -0.34), Vector3(0.68, 0.0, -0.46), 0.34, 0.34, 0.18, 0.025],
	"l3": [Vector3(0.21, 0.26, -0.23), Vector3(0.68, 0.0, 0.12), 0.38, 0.38, 0.2, 0.027],
	"l4": [Vector3(0.21, 0.25, -0.12), Vector3(0.6, 0.0, 0.62), 0.42, 0.42, 0.22, 0.029],
}
const GAIT_PHASE := {"l1_R": 0.0, "l2_L": 0.0, "l3_R": 0.0, "l4_L": 0.0, "l1_L": 0.5, "l2_R": 0.5, "l3_L": 0.5, "l4_R": 0.5}

var eye := Vector3.ZERO
var abd_t := PackedFloat32Array()
var abd := PackedVector3Array()    # along the abdomen: half-width, top, bottom
var fdir := Vector3.ZERO           # along the femur
var pdir := Vector3.ZERO           # along the patella
var chela_xf: Transform3D          # the hand's frame: +Z along it from the patella, +X across it toward the inner side
var chela_inv: Transform3D
var hand_len := 0.0
var fixed_path := PackedVector3Array()     # the fingers, in model space
var movable_path := PackedVector3Array()
var hinge := Vector3.ZERO          # where the movable finger turns
var legs := {}

func _init() -> void:
	for s: Array in [[0.0, Vector3(0.21, 0.38, 0.25)], [0.15, Vector3(0.28, 0.435, 0.215)], [0.5, Vector3(0.345, 0.5, 0.195)],
			[0.72, Vector3(0.32, 0.49, 0.205)], [0.88, Vector3(0.24, 0.45, 0.235)], [0.97, Vector3(0.13, 0.41, 0.275)],
			[1.0, Vector3(0.06, 0.385, 0.3)]]:
		abd_t.append(s[0])
		abd.append(s[1])
	fdir = (FEMUR_B - FEMUR_A).normalized()
	pdir = (PATELLA_B - FEMUR_B).normalized()
	chela_xf = Sculpt.frame(PATELLA_B, HAND_B - PATELLA_B, Vector3.UP)
	chela_inv = chela_xf.affine_inverse()
	hand_len = PATELLA_B.distance_to(HAND_B)
	# The fingers, close together like tweezers and curving inward as a pair so their tips hook in: the fixed one on the
	# inner side, the movable one on the outer side.
	var fixed := PackedVector3Array()
	for c: Vector3 in [Vector3(0.022, -0.004, -0.04), Vector3(0.026, -0.008, 0.08), Vector3(0.03, -0.012, 0.22),
			Vector3(0.04, -0.018, 0.36), Vector3(0.05, -0.024, 0.44)]:
		fixed.append(chela_xf * (c + Vector3(0.0, 0.0, hand_len)))
	fixed_path = Sculpt.spline(fixed, 0.006)
	var movable := PackedVector3Array()
	for c: Vector3 in [Vector3(-0.026, 0.0, -0.05), Vector3(-0.032, -0.004, 0.07), Vector3(-0.016, -0.01, 0.21),
			Vector3(0.026, -0.016, 0.35), Vector3(0.062, -0.022, 0.43)]:
		movable.append(chela_xf * (c + Vector3(0.0, 0.0, hand_len)))
	movable_path = Sculpt.spline(movable, 0.006)
	hinge = movable[0]
	for key: String in LEGS:
		var def: Array = LEGS[key]
		var joints := Rig.leg_joints(def[0], def[1], def[2], def[3], def[4])
		legs[key] = {"hip": def[0], "foot": def[1], "knee": joints[0], "ankle": joints[1], "l1": def[2], "l2": def[3],
			"l3": def[4], "radius": def[5]}
	eye = snap_to(carapace_d, EYE_GUESS)
	for spec: Dictionary in specs():
		if spec.has("field"):
			add_occluder(spec["box"], spec["field"], spec.get("pair", false))

# The nearest point to p on the surface of `field`.
func snap_to(field: Callable, p: Vector3) -> Vector3:
	var q := p
	for i in 12:
		var g := Sculpt.gradient(field, q, 0.002)
		var gl2 := g.length_squared()
		if gl2 < 1e-12:
			break
		var d: float = field.call(q)
		q -= g * (d / gl2)
	return q

# ---------- The parts ----------

func specs() -> Array:
	var list := []
	list.append({"name": "prosoma", "pivot": Vector3.ZERO, "parent": "", "field": prosoma_field, "look": prosoma_look,
		"box": AABB(Vector3(-0.3, 0.18, -0.72), Vector3(0.6, 0.32, 0.66)), "h": 0.0048, "extras": chelicerae})
	list.append({"name": "opisthosoma", "pivot": Vector3(0.0, 0.35, ABD_Z.x), "parent": "", "field": abdomen_field,
		"look": abdomen_look, "box": AABB(Vector3(-0.37, 0.14, ABD_Z.x - 0.06), Vector3(0.74, 0.42, ABD_Z.y - ABD_Z.x + 0.12)),
		"h": 0.0065})
	list.append({"name": "palp", "pivot": PALP_BASE, "parent": "", "pair": true, "field": palp_field, "look": palp_look,
		"box": box_of([PALP_BASE, TROCHANTER, FEMUR_A, FEMUR_B], 0.07), "h": 0.0048})
	list.append({"name": "patella", "pivot": FEMUR_B, "parent": "palp", "pair": true, "field": patella_field,
		"look": palp_look, "box": box_of([FEMUR_B, PATELLA_B], 0.08), "h": 0.0048})
	list.append({"name": "chela", "pivot": PATELLA_B, "parent": "patella", "pair": true, "field": hand_field,
		"look": hand_look, "box": box_of([PATELLA_B, HAND_B], 0.11), "h": 0.004, "extras": chela_extras})
	list.append({"name": "finger", "pivot": hinge, "parent": "chela", "pair": true, "extras": finger_extras})
	for key: String in ["l1", "l2", "l3", "l4"]:
		var leg: Dictionary = legs[key]
		list.append({"name": key + "_femur", "pivot": leg["hip"], "parent": "", "pair": true, "extras": leg_femur.bind(key)})
		list.append({"name": key + "_tibia", "pivot": leg["knee"], "parent": "", "pair": true, "extras": leg_tibia.bind(key)})
		list.append({"name": key + "_tarsus", "pivot": leg["ankle"], "parent": "", "pair": true, "extras": leg_tarsus.bind(key)})
	return list

# How the pseudoscorpion's materials differ from the defaults: a waxy shell that light passes through amber, a fine
# grain for so small an animal, and smooth, glossy red-brown pedipalps that glow red against the light.
func look() -> Dictionary:
	return {
		"cuticle": {"transmit_color": Color(0.9, 0.56, 0.28), "pearl": 0.0, "sheen": 0.08, "inner_light": 0.04,
			"sss_strength": 0.4, "transmit_boost": 0.25, "roughness": 0.6, "clearcoat_amount": 0.15, "micro_scale": 16.0},
		"gloss": {"transmit_color": Color(0.85, 0.22, 0.08), "sss_strength": 0.3, "roughness": 0.2, "clearcoat_amount": 0.8,
			"micro_strength": 0.15},
	}

# What the walking legs need in play: where each hip is, where its foot rests, its lengths and its step in the gait.
func leg_meta() -> Array:
	var out := []
	for key: String in ["l1", "l2", "l3", "l4"]:
		var leg: Dictionary = legs[key]
		for side: String in ["R", "L"]:
			var m := -1.0 if side == "L" else 1.0
			var hip: Vector3 = leg["hip"]
			var foot: Vector3 = leg["foot"]
			out.append({"name": key + "_" + side, "femur_node": key + "_femur_" + side, "tibia_node": key + "_tibia_" + side,
				"tarsus_node": key + "_tarsus_" + side, "hip": Vector3(hip.x * m, hip.y, hip.z),
				"rest": Vector3(foot.x * m, foot.y, foot.z), "l1": leg["l1"], "l2": leg["l2"], "l3": leg["l3"],
				"phase": GAIT_PHASE[key + "_" + side]})
	return out

# ---------- The prosoma: the carapace over it, the coxae under it ----------

# The carapace: narrow and rounded in front, broad and straight-edged behind, a low dome.
func carapace_d(q: Vector3) -> float:
	var d := Sculpt.ellipsoid(q - Vector3(0.0, 0.37, -0.52), Vector3(0.11, 0.065, 0.12))
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.385, -0.36), Vector3(0.19, 0.07, 0.18)), 0.1)
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.395, -0.2), Vector3(0.24, 0.072, 0.13)), 0.1)
	return Sculpt.smax(d, q.z - CARA_BACK, 0.03)

# Underneath: the sternal plates and the coxae of the legs and pedipalps.
func coxae_d(q: Vector3) -> float:
	var d := Sculpt.ellipsoid(q - Vector3(0.0, 0.3, -0.33), Vector3(0.16, 0.06, 0.24))
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.085, 0.3, -0.5), Vector3(0.06, 0.045, 0.075)), 0.03)
	for key: String in LEGS:
		var hip: Vector3 = LEGS[key][0]
		d = Sculpt.smin(d, Sculpt.ellipsoid(q - hip, Vector3(0.05, 0.04, 0.042)), 0.03)
	return d

func eye_d(q: Vector3) -> float:
	return Sculpt.sphere(q, eye, EYE_R)

func prosoma_field(p: Vector3) -> float:
	var q := Vector3(absf(p.x), p.y, p.z)
	var d := carapace_d(q)
	for f: float in FURROWS:
		d += 0.005 * exp(-pow((q.z - f) / 0.01, 2.0)) * smoothstep(0.37, 0.41, q.y)
	d = Sculpt.smin(d, coxae_d(q), 0.04)
	return Sculpt.smin(d, eye_d(q), 0.008)

func prosoma_look(p: Vector3, n: Vector3) -> Array:
	var q := Vector3(absf(p.x), p.y, p.z)
	if eye_d(q) < 0.003:
		return [EYE_COL, GLOSS]
	var c := CARAPACE.lerp(GRANULE, smoothstep(0.15, 0.6, noise.get_noise_3dv(q * 80.0)) * 0.6)   # the granules
	for f: float in FURROWS:
		c = c.darkened(0.3 * exp(-pow((q.z - f) / 0.012, 2.0)))
	c = c.lerp(CARAPACE.lightened(0.12), (1.0 - smoothstep(0.004, 0.014, absf(q.x))) * 0.5)        # a pale line down the middle
	c = c.lerp(UNDER, smoothstep(-0.05, -0.6, n.y) * smoothstep(0.34, 0.3, q.y))                  # the paler coxae beneath
	return [shade(c, p, 0.06), CUTICLE]

# The chelicerae: a stubby pale hand under the front edge on each side, with two small fingers hooking inward.
func chelicerae(part: Sculpt.Part) -> void:
	for side: float in [1.0, -1.0]:
		var base := Vector3(0.036 * side, 0.335, -0.59)
		var tip := base + Vector3(0.004 * side, -0.008, -0.085)
		var path := Sculpt.spline(PackedVector3Array([base, base.lerp(tip, 0.5), tip]), 0.006)
		var radii := PackedFloat32Array()
		var colors := PackedColorArray()
		for i in path.size():
			var t := float(i) / float(path.size() - 1)
			radii.append(lerpf(0.026, 0.02, t))
			colors.append(CHELICERA.darkened(0.15 * (1.0 - t)))
		Sculpt.tube(part, CUTICLE, path, radii, colors, 8, occluder, REACH)
		for k: float in [0.0, 1.0]:
			var root := tip + Vector3(0.008 * side * (1.0 - 2.0 * k), 0.006 - 0.012 * k, 0.0)
			var finger := Sculpt.spline(PackedVector3Array([root, root + Vector3(0.0, 0.0, -0.035),
				root + Vector3(-0.016 * side, 0.0, -0.05)]), 0.004)
			var fr := PackedFloat32Array()
			var fc := PackedColorArray()
			for i in finger.size():
				var t := float(i) / float(finger.size() - 1)
				fr.append(lerpf(0.011, 0.002, t))
				fc.append(CHELICERA.lerp(PALP_DARK, smoothstep(0.4, 1.0, t)))
			Sculpt.tube(part, GLOSS, finger, fr, fc, 6, occluder, REACH)

# ---------- The abdomen ----------

func abdomen_field(p: Vector3) -> float:
	var t := (p.z - ABD_Z.x) / (ABD_Z.y - ABD_Z.x)
	var s := through(clampf(t, 0.0, 1.0), abd_t, abd)
	var yc := (s.y + s.z) * 0.5
	var b := (s.y - s.z) * 0.5
	var q := Vector2(p.x, p.y - yc)
	var d := ellipse(q, Vector2(s.x, b))
	var length := ABD_Z.y - ABD_Z.x
	d = Sculpt.smax(d, -t * length - 0.04, 0.05)
	d = Sculpt.smax(d, (t - 1.0) * length, 0.05)
	# The grooves between the plates, each plate's back edge standing a little proud over the next, and the split down
	# the middle of the back.
	var seg := fposmod(clampf(t, 0.0, 1.0) * float(TERGITES), 1.0)
	var top := smoothstep(-0.5, -0.05, q.y / b)
	d += 0.0055 * (1.0 - smoothstep(0.0, 0.1, minf(seg, 1.0 - seg))) * top
	d -= 0.0035 * smoothstep(0.55, 0.85, seg) * (1.0 - smoothstep(0.86, 0.95, seg)) * top
	d += 0.003 * exp(-pow(p.x / 0.008, 2.0)) * smoothstep(0.2, 0.6, q.y / b)
	return d * 0.9

func abdomen_look(p: Vector3, _n: Vector3) -> Array:
	var t := clampf((p.z - ABD_Z.x) / (ABD_Z.y - ABD_Z.x), 0.0, 1.0)
	var s := through(t, abd_t, abd)
	var v := (p.y - (s.y + s.z) * 0.5) / ((s.y - s.z) * 0.5)    # -1 underneath to 1 on top
	var seg := fposmod(t * float(TERGITES), 1.0)
	var plate := smoothstep(0.1, 0.2, seg) * (1.0 - smoothstep(0.74, 0.86, seg))    # 1 on a plate, 0 on the membrane
	var top := smoothstep(-0.4, 0.0, v)        # the tergites cover the back and upper sides
	var c := MEMBRANE.darkened(0.12 * pow(absf(sin(p.y * 260.0)), 6.0) * (1.0 - top))   # the sides finely wrinkled
	var tergite := PLATE.lerp(GRANULE, smoothstep(0.2, 0.65, noise.get_noise_3dv(p * 70.0)) * 0.35)
	tergite = tergite.lightened(0.12 * smoothstep(0.75, 0.2, absf(p.x) / maxf(s.x, 0.01)))   # each half paler inside
	c = c.lerp(tergite, plate * top)
	c = c.lerp(MEMBRANE.darkened(0.15), (1.0 - smoothstep(0.006, 0.014, absf(p.x))) * top * plate * 0.85)   # the split
	var under := 1.0 - smoothstep(-0.75, -0.35, v)
	c = c.lerp(UNDER.lerp(UNDER.darkened(0.3), plate), under)                    # the sternites, paler
	return [shade(c, p, 0.05), CUTICLE]

# ---------- The pedipalps ----------

func palp_field(p: Vector3) -> float:
	var d := Sculpt.ellipsoid(p - TROCHANTER, Vector3(0.05, 0.042, 0.048))
	d = Sculpt.smin(d, Sculpt.round_cone(p, PALP_BASE, TROCHANTER, 0.032, 0.038), 0.02)
	d = Sculpt.smin(d, Sculpt.round_cone(p, FEMUR_A, FEMUR_A + fdir * 0.07, 0.025, 0.022), 0.02)          # the stalk
	return Sculpt.smin(d, Sculpt.round_cone(p, FEMUR_A + fdir * 0.065, FEMUR_B - fdir * 0.015, 0.03, 0.038), 0.02)

func patella_field(p: Vector3) -> float:
	var d := Sculpt.sphere(p, FEMUR_B, 0.03)
	d = Sculpt.smin(d, Sculpt.round_cone(p, FEMUR_B + pdir * 0.01, FEMUR_B + pdir * 0.085, 0.022, 0.02), 0.015)   # stalk
	return Sculpt.smin(d, Sculpt.round_cone(p, FEMUR_B + pdir * 0.08, PATELLA_B - pdir * 0.035, 0.026, 0.05), 0.03)

func palp_look(p: Vector3, _n: Vector3) -> Array:
	var c := PALP.darkened(0.12 * smoothstep(0.3, 0.7, noise.get_noise_3dv(p * 30.0)))
	# Darker at the joints and stalks.
	var joint := 1.0 - smoothstep(0.03, 0.07, minf(p.distance_to(FEMUR_A), p.distance_to(FEMUR_B)))
	return [shade(c.darkened(0.3 * joint), p, 0.05), GLOSS]

# The hand: a short stalk, then swollen like an egg, narrowing into the fingers.
func hand_field(p: Vector3) -> float:
	var q := chela_inv * p
	var d := Sculpt.round_cone(q, Vector3(0.0, 0.0, 0.005), Vector3(0.0, 0.0, 0.06), 0.03, 0.034)
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.004, 0.0, 0.19), Vector3(0.086, 0.074, 0.15)), 0.03)
	return Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.0, -0.004, 0.25), Vector3(0.0, -0.006, hand_len), 0.06, 0.045), 0.04)

func hand_look(p: Vector3, _n: Vector3) -> Array:
	var q := chela_inv * p
	var c := PALP.darkened(0.12 + 0.1 * smoothstep(0.15, 0.32, q.z))
	c = c.darkened(0.1 * smoothstep(0.3, 0.7, noise.get_noise_3dv(p * 30.0)))
	return [shade(c, p, 0.04), GLOSS]

# A finger along a path: tapering to a sharp, dark point, with a row of small teeth along the edge that faces the other
# finger and a few long sensory hairs.
func finger(part: Sculpt.Part, path: PackedVector3Array, inward: float, hairs: Array) -> void:
	var lengths := along(path)
	var total := lengths[lengths.size() - 1]
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / total
		radii.append(lerpf(0.024, 0.0035, pow(t, 1.1)))
		colors.append(PALP.darkened(0.15).lerp(PALP_DARK, smoothstep(0.55, 1.0, t)))
	Sculpt.tube(part, GLOSS, path, radii, colors, 10, occluder, REACH)
	var across := chela_xf.basis.x * inward
	for k in 9:
		var t := 0.18 + 0.075 * float(k)
		var i := int(t * float(path.size() - 1))
		var r := radii[i]
		var at := path[i] + across * r * 0.7
		Sculpt.spine(part, GLOSS, at, at + (across + chela_xf.basis.z * 0.4).normalized() * 0.012, 0.004, PALP_DARK, PALP_DARK,
			occluder, REACH, 4)
	for h: Vector2 in hairs:
		var i := int(h.x * float(path.size() - 1))
		var out := (chela_xf.basis.y * 0.6 - across + chela_xf.basis.z * 0.3).normalized()
		var at := path[i] + out * radii[i] * 0.8
		Sculpt.spine(part, CUTICLE, at, at + out * h.y, 0.003, HAIR, HAIR.darkened(0.25), occluder, REACH, 4)

func chela_extras(part: Sculpt.Part) -> void:
	finger(part, fixed_path, -1.0, [Vector2(0.15, 0.12), Vector2(0.4, 0.1), Vector2(0.62, 0.09)])
	# Sensory hairs on the hand.
	for h: Vector3 in [Vector3(-0.04, 0.12, 0.11), Vector3(-0.05, 0.2, 0.13), Vector3(0.03, 0.26, 0.1)]:
		add_spine(part, chela_xf, hand_field, Vector3(h.x, 0.0, h.y), Vector3(h.x * 6.0, 1.0, 0.5).normalized(), h.z, 0.003,
			HAIR, HAIR.darkened(0.25))

func finger_extras(part: Sculpt.Part) -> void:
	finger(part, movable_path, 1.0, [Vector2(0.2, 0.11), Vector2(0.5, 0.1)])

# ---------- Walking legs: slender, so they are tubes ----------

func leg_femur(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var hip: Vector3 = leg["hip"]
	var knee: Vector3 = leg["knee"]
	var r: float = leg["radius"]
	var path := Sculpt.spline(PackedVector3Array([hip, hip.lerp(knee, 0.5) + Vector3(0.0, 0.006, 0.0), knee]), 0.008)
	var lengths := along(path)
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / lengths[lengths.size() - 1]
		radii.append(r * lerpf(1.0, 0.8, t) * (1.0 + 0.12 * sin(PI * t)))
		colors.append(LEG.lerp(LEG_DARK, maxf(1.0 - smoothstep(0.0, 0.12, t), smoothstep(0.88, 1.0, t)) * 0.6))
	Sculpt.tube(part, CUTICLE, path, radii, colors, 8, occluder, REACH)

func leg_tibia(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var knee: Vector3 = leg["knee"]
	var ankle: Vector3 = leg["ankle"]
	var r: float = leg["radius"]
	var path := Sculpt.spline(PackedVector3Array([knee, knee.lerp(ankle, 0.5), ankle]), 0.008)
	var lengths := along(path)
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / lengths[lengths.size() - 1]
		radii.append(r * lerpf(0.8, 0.6, t) * (1.0 + 0.1 * exp(-pow((t - 0.3) / 0.05, 2.0))))   # with the patella's joint
		colors.append(LEG.lerp(LEG_DARK, maxf(exp(-pow((t - 0.3) / 0.04, 2.0)), smoothstep(0.9, 1.0, t)) * 0.5))
	Sculpt.tube(part, CUTICLE, path, radii, colors, 7, occluder, REACH)
	# A few fine hairs.
	var dir := (ankle - knee).normalized()
	var out := dir.cross(Vector3.UP).normalized()
	for k in 3:
		var at := knee.lerp(ankle, 0.45 + 0.18 * float(k)) + Vector3.UP * r * 0.55
		Sculpt.spine(part, CUTICLE, at, at + (Vector3.UP + dir * 0.8 + out * 0.3 * float(k - 1)).normalized() * 0.045, 0.0025,
			HAIR, HAIR, occluder, REACH, 3)

func leg_tarsus(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var ankle: Vector3 = leg["ankle"]
	var foot: Vector3 = leg["foot"]
	var r: float = leg["radius"]
	var tip := beaded(part, PackedVector3Array([ankle, ankle.lerp(foot, 0.5) + Vector3(0.0, 0.004, 0.0), foot]), r * 0.55, 2,
		LEG, LEG_DARK, 0.75)
	claws(part, tip, (foot - ankle).normalized() + Vector3(0.0, -0.5, 0.0), 0.03, LEG_DARK, PALP_DARK)
