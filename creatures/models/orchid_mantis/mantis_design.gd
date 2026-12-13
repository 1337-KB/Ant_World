extends "res://creatures/models/sculpt/insect_design.gd"

# The orchid mantis (Hymenopus coronatus), sculpted from distance fields: the source the mantis is baked from. bake.gd
# turns it into orchid_mantis.scn, which is all the game loads (orchid_mantis_model.gd), so none of this runs in play.
# Change it, then bake again.
#
# Modelled from photographs of the late-instar nymph, the form the species is known for:
#   head      a triangle pointing down: two tall cone-shaped eyes at the top corners (pale, with a violet stripe, the
#             pseudopupil, which eye.gdshader draws where the eye faces you), the striped "crown" spike between them that
#             gives the species its name, three glossy simple eyes at its foot, dark brown streaks along the eyes' inner
#             rims, long dark antennae, and the jaws and palps at the bottom point
#   prothorax a short neck under a shield that widens into a diamond over the forelegs, with a green line down the middle
#   forelegs  broad, flat, pearly blades held folded in front: a long coxa; an almond-shaped femur with a groove between
#             two rows of spines, a fine comb on the inside and four big spines on the outside, plus three discoidal spines
#             near its base; and a tibia with its own comb, a hooked claw that folds into the groove, and a small dangling foot
#   legs      four walking legs, each femur carrying a petal: a long, soft paddle down its back edge, narrow at the hip and
#             broad toward the knee; thin, glassy grey-green tibiae and rust-tipped feet
#   abdomen   plump, slightly flattened segments that overlap like roof tiles, curled steeply up over the back, with a
#             faint lilac flush underneath and rust at the blunt tip
#   colour    warm cream-white, flushing pink at the base and rim of each petal and along the abdomen's sides, with a hint of
#             green on the back
# Model space: faces -Z, up +Y, feet on y = 0, the body about 1.2 units long and the legs spanning about 1.4, before the
# game's scale (orchid_mantis_model.gd SCALE). Parts on both sides are sculpted on the right (+X) and mirrored.

const Rig := preload("res://creatures/models/orchid_mantis/orchid_mantis_model.gd")

# Colours, sRGB.
const CREAM := Color(0.97, 0.93, 0.86)
const WHITE := Color(0.99, 0.97, 0.94)
const PETAL := Color(0.98, 0.92, 0.8)
const PINK := Color(0.97, 0.74, 0.8)
const LIME := Color(0.86, 0.91, 0.7)
const BROWN := Color(0.36, 0.22, 0.13)
const RUST := Color(0.74, 0.45, 0.26)
const DUSK := Color(0.86, 0.76, 0.8)
const MEMBRANE := Color(0.9, 0.8, 0.74)
const SHIN := Color(0.78, 0.83, 0.74)    # the walking legs' thin, glassy grey-green tibiae
const ANTENNA := Color(0.18, 0.15, 0.2)
const EYE_WHITE := Color(0.97, 0.96, 0.99)
const EYE_TIP := Color(0.8, 0.74, 0.95)
const OCELLUS := Color(0.95, 0.92, 0.6)

# The rest pose, right side. The head is sculpted around HEAD_DESIGN and moved by HEAD_SHIFT onto the neck.
const PRO_BASE := Vector3(0.0, 0.55, -0.25)
const PRO_TIP := Vector3(0.0, 0.75, -0.53)
const HEAD_DESIGN := Vector3(0.0, 0.8, -0.6)
const HEAD_SHIFT := PRO_TIP - HEAD_DESIGN
const HEAD_BASE := PRO_TIP
const EYE_BASE := Vector3(0.11, 0.875, -0.668)
const EYE_MID := Vector3(0.124, 0.93, -0.674)
const EYE_TOP := Vector3(0.162, 1.05, -0.686)
const CROWN_BASE := Vector3(0.0, 0.9, -0.668)
const CROWN_TOP := Vector3(0.0, 1.07, -0.676)
const CROWN_FLAT := 0.55     # the crown is a blade, this thin front to back
const SOCKET := Vector3(0.042, 0.915, -0.703)
# The forelegs stand either side of the head in the praying pose: coxa down from under the shield, femur up, its broad
# face to the front and its spined edge facing in, and the tibia folded down along that edge.
const ARM_ROOT := Vector3(0.05, 0.67, -0.44)
const ARM_TROCHANTER := Vector3(0.15, 0.41, -0.54)
const ARM_KNEE := Vector3(0.19, 0.78, -0.615)
const ARM_TIP := Vector3(0.128, 0.55, -0.605)
const MID_HIP := Vector3(0.105, 0.4, -0.08)
const HIND_HIP := Vector3(0.11, 0.4, 0.14)
# The abdomen: six segments, each a plump, slightly flattened barrel that swells toward its back edge, where it overlaps
# the next like a roof tile (ABD_TUCK is how much smaller each segment starts than it ends, LAP how far its front runs
# on under the one before), so only fine lines mark the segments.
const ABD_BASE := Vector3(0.0, 0.5, 0.19)
const ABD_LEN := [0.13, 0.15, 0.15, 0.145, 0.13, 0.11]
const ABD_W := [0.112, 0.13, 0.138, 0.134, 0.118, 0.09]
const ABD_H := [0.086, 0.098, 0.104, 0.1, 0.088, 0.07]
const ABD_TUCK := 0.95
const LAP := 0.055
const PAD_MESO := Vector3(0.055, 0.008, 0.09)
const PAD_META := Vector3(0.065, 0.008, 0.1)
# Walking legs: hip, resting foot tip, femur, tibia and tarsus lengths, petal width, femur radius, and which way the
# petal spreads from the femur: the middle pair's back and out, the hind pair's out to the side.
const WALK_LEGS := {
	"mid": [MID_HIP, Vector3(0.68, 0.0, -0.48), 0.4, 0.42, 0.19, 0.155, 0.028, Vector3(0.45, -0.25, 1.0)],
	"hind": [HIND_HIP, Vector3(0.7, 0.0, 0.64), 0.48, 0.5, 0.22, 0.18, 0.03, Vector3(1.0, -0.3, 0.15)],
}
const GAIT_PHASE := {"mid_R": 0.0, "hind_L": 0.0, "mid_L": 0.5, "hind_R": 0.5}

var crown_top_s := Vector3.ZERO
var pro_inv: Transform3D
var pro_len := 0.0
var pad_meso_inv: Transform3D
var pad_meta_inv: Transform3D
var coxa_inv: Transform3D
var femur_xf: Transform3D
var femur_inv: Transform3D
var tibia_xf: Transform3D
var tibia_inv: Transform3D
var coxa_len := 0.0
var femur_len := 0.0
var tibia_len := 0.0
var seg_origin := PackedVector3Array()
var seg_dorsal := PackedVector3Array()
var seg_inv: Array[Transform3D] = []
var legs := {}

func _init() -> void:
	crown_top_s = CROWN_TOP
	crown_top_s.z = CROWN_BASE.z + (CROWN_TOP.z - CROWN_BASE.z) / CROWN_FLAT
	var pro := Sculpt.frame(PRO_BASE, PRO_TIP - PRO_BASE, Vector3.UP)
	pro_inv = pro.affine_inverse()
	pro_len = PRO_BASE.distance_to(PRO_TIP)
	pad_meso_inv = Sculpt.frame(Vector3(0.062, 0.55, -0.06), Vector3(0.3, -0.12, 1.0), Vector3(0.45, 1.0, 0.0)).affine_inverse()
	pad_meta_inv = Sculpt.frame(Vector3(0.07, 0.553, 0.12), Vector3(0.35, -0.15, 1.0), Vector3(0.5, 1.0, 0.0)).affine_inverse()
	coxa_inv = Sculpt.frame(ARM_ROOT, ARM_TROCHANTER - ARM_ROOT, Vector3.FORWARD).affine_inverse()
	coxa_len = ARM_ROOT.distance_to(ARM_TROCHANTER)
	femur_xf = Sculpt.frame(ARM_TROCHANTER, ARM_KNEE - ARM_TROCHANTER, Vector3.RIGHT)   # local -Y: the spined inner edge
	femur_inv = femur_xf.affine_inverse()
	femur_len = ARM_TROCHANTER.distance_to(ARM_KNEE)
	tibia_xf = Sculpt.frame(ARM_KNEE, ARM_TIP - ARM_KNEE, Vector3.RIGHT)             # local +Y: the spined edge, facing the femur
	tibia_inv = tibia_xf.affine_inverse()
	tibia_len = ARM_KNEE.distance_to(ARM_TIP)
	# The abdomen's segments, each bent up from the last.
	var at := ABD_BASE
	var angle := 0.0
	for k in ABD_LEN.size():
		angle += float(Rig.CURL_STEP[k])
		var dir := Vector3(0.0, sin(angle), cos(angle))
		var dorsal := Vector3(0.0, cos(angle), -sin(angle))
		seg_origin.append(at)
		seg_dorsal.append(dorsal)
		seg_inv.append(Sculpt.frame(at, dir, dorsal).affine_inverse())
		at += dir * float(ABD_LEN[k])
	seg_origin.append(at)
	for key: String in WALK_LEGS:
		var def: Array = WALK_LEGS[key]
		var hip: Vector3 = def[0]
		var foot: Vector3 = def[1]
		var joints := Rig.leg_joints(hip, foot, def[2], def[3], def[4])
		var knee: Vector3 = joints[0]
		var u := (knee - hip).normalized()
		var want: Vector3 = def[7]
		var s := (want - u * want.dot(u)).normalized()
		legs[key] = {"hip": hip, "foot": foot, "knee": knee, "ankle": joints[1], "l1": def[2], "l2": def[3], "l3": def[4],
			"lobe": def[5], "radius": def[6], "side": s, "lobe_inv": Transform3D(Basis(u, s.cross(u), s), hip).affine_inverse()}
	for spec: Dictionary in specs():
		if spec.has("field"):
			add_occluder(spec["box"], spec["field"], spec.get("pair", false))

# ---------- The parts ----------

# Each part: its name, pivot (where it turns), parent part, field, paint, search box and grid spacing, and any tubes.
# "pair" parts are the right side; bake.gd makes the left from them.
func specs() -> Array:
	var list := []
	list.append({"name": "thorax", "pivot": Vector3.ZERO, "parent": "", "field": thorax_field, "look": thorax_look,
		"box": AABB(Vector3(-0.17, 0.34, -0.33), Vector3(0.34, 0.31, 0.64)), "h": 0.0065})
	list.append({"name": "pro", "pivot": PRO_BASE, "parent": "", "field": pro_field, "look": pro_look,
		"box": box_of([PRO_BASE, PRO_TIP], 0.13), "h": 0.0055})
	list.append({"name": "head", "pivot": HEAD_BASE, "parent": "pro", "field": head_field, "look": head_look,
		"box": AABB(Vector3(-0.24, 0.68, -0.78), Vector3(0.48, 0.42, 0.2)).merge(AABB(Vector3(-0.24, 0.68, -0.78) + HEAD_SHIFT, Vector3(0.48, 0.42, 0.2))), "h": 0.0038, "extras": head_extras})
	list.append({"name": "coxa", "pivot": ARM_ROOT, "parent": "pro", "pair": true, "field": coxa_field, "look": coxa_look,
		"box": box_of([ARM_ROOT, ARM_TROCHANTER], 0.07), "h": 0.0045})
	list.append({"name": "femur", "pivot": ARM_TROCHANTER, "parent": "coxa", "pair": true, "field": femur_field,
		"look": femur_look, "box": box_of([ARM_TROCHANTER, ARM_KNEE], 0.075), "h": 0.004, "extras": femur_extras})
	list.append({"name": "tibia", "pivot": ARM_KNEE, "parent": "femur", "pair": true, "field": tibia_field,
		"look": tibia_look, "box": box_of([ARM_KNEE, ARM_TIP], 0.06), "h": 0.004, "extras": tibia_extras})
	for k in ABD_LEN.size():
		var spec := {"name": "abd%d" % k, "pivot": seg_origin[k], "parent": "" if k == 0 else "abd%d" % (k - 1),
			"field": segment_field.bind(k), "look": segment_look.bind(k),
			"box": box_of([seg_origin[k], seg_origin[k + 1]], float(ABD_W[k]) * 1.25 + 0.05), "h": 0.0065}
		if k == ABD_LEN.size() - 1:
			spec["extras"] = cerci
		list.append(spec)
	for key: String in ["mid", "hind"]:
		var leg: Dictionary = legs[key]
		var hip: Vector3 = leg["hip"]
		var knee: Vector3 = leg["knee"]
		var reach: Vector3 = leg["side"] * float(leg["lobe"]) * 1.1
		list.append({"name": key + "_femur", "pivot": hip, "parent": "", "pair": true,
			"field": walk_femur_field.bind(key), "look": walk_femur_look.bind(key),
			"box": box_of([hip, knee, hip + reach, knee + reach], 0.05 + float(leg["lobe"]) * 0.35), "h": 0.005})
		list.append({"name": key + "_tibia", "pivot": knee, "parent": "", "pair": true,
			"field": walk_tibia_field.bind(key), "look": walk_tibia_look.bind(key),
			"box": box_of([knee, leg["ankle"]], 0.04), "h": 0.005})
		list.append({"name": key + "_tarsus", "pivot": leg["ankle"], "parent": "", "pair": true,
			"extras": tarsus_extras.bind(key)})
	return list

# How each abdomen segment bends at rest (the rig curls it from here), and the materials as they are by default.
func curl() -> Array:
	return Rig.CURL_STEP

func look() -> Dictionary:
	return {}

# What the walking legs need in play: where each hip is, where its foot rests, its lengths and its step in the gait.
func leg_meta() -> Array:
	var out := []
	for key: String in ["mid", "hind"]:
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

# ---------- Thorax: the mesothorax and metathorax, the walking legs' coxae and the wing pads ----------

func thorax_field(p: Vector3) -> float:
	var q := Vector3(absf(p.x), p.y, p.z)
	var d := Sculpt.ellipsoid(p - Vector3(0.0, 0.5, -0.12), Vector3(0.095, 0.085, 0.15))
	d = Sculpt.smin(d, Sculpt.ellipsoid(p - Vector3(0.0, 0.505, 0.09), Vector3(0.106, 0.09, 0.145)), 0.05)
	d = Sculpt.smin(d, Sculpt.round_cone(p, Vector3(0.0, 0.515, -0.2), PRO_BASE, 0.06, 0.05), 0.03)
	d = Sculpt.smin(d, Sculpt.round_cone(p, Vector3(0.0, 0.5, 0.14), ABD_BASE + Vector3(0.0, 0.0, 0.02), 0.075, 0.07), 0.03)
	d = Sculpt.smin(d, Sculpt.ellipsoid(pad_meso_inv * q, PAD_MESO), 0.01)
	d = Sculpt.smin(d, Sculpt.ellipsoid(pad_meta_inv * q, PAD_META), 0.01)
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.045, 0.47, -0.1), MID_HIP, 0.036, 0.03), 0.025)
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.05, 0.47, 0.1), HIND_HIP, 0.038, 0.032), 0.025)
	return d

func thorax_look(p: Vector3, n: Vector3) -> Array:
	var q := Vector3(absf(p.x), p.y, p.z)
	var c := CREAM.lerp(LIME, smoothstep(0.3, 0.9, n.y) * 0.3)
	var meso := pad_meso_inv * q
	var meta := pad_meta_inv * q
	var pad := minf(Sculpt.ellipsoid(meso, PAD_MESO), Sculpt.ellipsoid(meta, PAD_META))
	if pad < 0.004:
		# The wing pads: pink toward their tips, with faint veins.
		var local := meso if Sculpt.ellipsoid(meso, PAD_MESO) < Sculpt.ellipsoid(meta, PAD_META) else meta
		var vein := pow(absf(cos(local.x * 70.0)), 16.0)
		c = WHITE.lerp(PINK, smoothstep(0.0, 0.09, local.z) * 0.7).darkened(0.06 * vein)
	var coxa := minf(Sculpt.round_cone(q, Vector3(0.045, 0.47, -0.1), MID_HIP, 0.036, 0.03),
		Sculpt.round_cone(q, Vector3(0.05, 0.47, 0.1), HIND_HIP, 0.038, 0.032))
	c = c.lerp(PINK, (1.0 - smoothstep(0.0, 0.01, coxa)) * smoothstep(0.46, 0.41, p.y) * 0.4)
	c = c.darkened(0.08 * smoothstep(0.2, 0.9, -n.y))
	return [shade(c, p, 0.04), CUTICLE]

# ---------- Prothorax ----------

func pro_field(p: Vector3) -> float:
	var q := pro_inv * p
	q.x = absf(q.x)
	var d := Sculpt.round_cone(q, Vector3.ZERO, Vector3(0.0, 0.0, pro_len), 0.057, 0.048)
	# The pronotum: a thin shield, widest over the coxae (the supracoxal dilation), narrower toward the body.
	var shield := Sculpt.ellipsoid(q - Vector3(0.0, 0.03, 0.66 * pro_len), Vector3(0.105, 0.018, 0.11))
	shield = Sculpt.smin(shield, Sculpt.ellipsoid(q - Vector3(0.0, 0.032, 0.3 * pro_len), Vector3(0.062, 0.017, 0.14)), 0.05)
	d = Sculpt.smin(d, shield, 0.025)
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, -0.024, 0.66 * pro_len), Vector3(0.06, 0.034, 0.08)), 0.02)
	return d

func pro_look(p: Vector3, _n: Vector3) -> Array:
	var q := pro_inv * p
	var ax := absf(q.x)
	var c := CREAM
	c = c.lerp(LIME, smoothstep(0.0, 0.035, q.y) * (1.0 - smoothstep(0.006, 0.016, ax)) * 0.6)   # green line down the back
	c = c.lerp(PINK, smoothstep(0.055, 0.105, ax) * smoothstep(-0.01, 0.02, q.y) * 0.65)             # the shield's pink rim
	return [shade(c, p, 0.03), CUTICLE]

# ---------- Head ----------

func head_capsule(q: Vector3) -> float:
	var d := Sculpt.ellipsoid(q - Vector3(0.0, 0.885, -0.655), Vector3(0.122, 0.058, 0.052))    # vertex and back of the head
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.835, -0.69), Vector3(0.078, 0.075, 0.04)), 0.03)   # face
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.772, -0.704), Vector3(0.05, 0.034, 0.03)), 0.02)   # clypeus
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.735, -0.71), Vector3(0.034, 0.024, 0.021)), 0.012)  # labrum
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.022, 0.716, -0.704), Vector3(0.02, 0.026, 0.018)), 0.01)  # jaws
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.095, 0.862, -0.664), Vector3(0.035, 0.752, -0.69), 0.036, 0.022), 0.03)  # cheeks
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.0, 0.845, -0.64), HEAD_DESIGN, 0.035, 0.03), 0.02)   # neck
	return Sculpt.smin(d, Sculpt.sphere(q, SOCKET, 0.016), 0.008)

func eye_d(q: Vector3) -> float:
	return Sculpt.smin(Sculpt.round_cone(q, EYE_BASE, EYE_MID, 0.05, 0.052), Sculpt.round_cone(q, EYE_MID, EYE_TOP, 0.052, 0.006), 0.02)

func crown_d(q: Vector3) -> float:
	var c := q
	c.z = CROWN_BASE.z + (q.z - CROWN_BASE.z) / CROWN_FLAT
	return Sculpt.round_cone(c, CROWN_BASE, crown_top_s, 0.03, 0.005) * CROWN_FLAT

func ocelli_d(q: Vector3) -> float:
	return minf(Sculpt.sphere(q, Vector3(0.0, 0.905, -0.713), 0.011), Sculpt.sphere(q, Vector3(0.023, 0.926, -0.706), 0.0105))

func head_field(p: Vector3) -> float:
	var q := p - HEAD_SHIFT
	q.x = absf(q.x)
	var d := Sculpt.smin(head_capsule(q), crown_d(q), 0.012)
	d = Sculpt.smin(d, eye_d(q), 0.014)
	return minf(d, ocelli_d(q))

func head_look(p: Vector3, n: Vector3) -> Array:
	var q := p - HEAD_SHIFT
	q.x = absf(q.x)
	var de := eye_d(q)
	var dc := head_capsule(q)
	var dk := crown_d(q)
	var dz := ocelli_d(q)
	var nearest := minf(minf(de, dc), minf(dk, dz))
	if dz <= nearest + 0.0015:
		return [OCELLUS, GLOSS]
	if de <= nearest + 0.0025:
		var t := clampf((q.y - EYE_BASE.y) / (EYE_TOP.y - EYE_BASE.y), 0.0, 1.0)
		return [EYE_WHITE.lerp(EYE_TIP, smoothstep(0.55, 1.0, t)), EYE]
	var c := CREAM
	if dk <= nearest + 0.002:
		# The crown: a dark brown stripe down its front.
		var stripe := (1.0 - smoothstep(0.006, 0.011, q.x)) * smoothstep(0.1, 0.5, -n.z) * smoothstep(0.915, 0.945, q.y)
		c = c.lerp(BROWN, stripe * 0.9)
	else:
		# Dark brown streaks along the eyes' inner rims, a pink flush on the cheeks, rust at the jaws.
		var t := clampf((q.y - EYE_BASE.y) / (EYE_TOP.y - EYE_BASE.y), 0.0, 1.0)
		var axis_x := lerpf(EYE_BASE.x, EYE_TOP.x, t)
		var rim := (1.0 - smoothstep(0.003, 0.014, de)) * smoothstep(0.88, 0.92, q.y) * smoothstep(0.0, 0.025, axis_x - q.x)
		c = c.lerp(BROWN, rim * 0.85)
		c = c.lerp(PINK, smoothstep(0.86, 0.78, q.y) * smoothstep(0.03, 0.08, q.x) * 0.35)
		c = c.lerp(RUST, smoothstep(0.72, 0.7, q.y) * 0.6)
	return [shade(c, p, 0.025), CUTICLE]

func head_extras(part: Sculpt.Part) -> void:
	for side: float in [1.0, -1.0]:
		var s := Vector3(0.042 * side, 0.922, -0.712) + HEAD_SHIFT
		var controls := PackedVector3Array([s, s + Vector3(0.004 * side, 0.05, -0.012), s + Vector3(0.022 * side, 0.24, -0.05),
			s + Vector3(0.07 * side, 0.53, -0.12), s + Vector3(0.15 * side, 0.8, -0.25), s + Vector3(0.25 * side, 0.96, -0.43)])
		var path := Sculpt.spline(controls, 0.008)
		var lengths := along(path)
		var radii := PackedFloat32Array()
		var colors := PackedColorArray()
		for i in path.size():
			var l := lengths[i]
			if l < 0.035:      # the stout, pale scape
				radii.append(0.0095)
				colors.append(CREAM)
			else:
				var t := clampf((l - 0.035) / (lengths[lengths.size() - 1] - 0.035), 0.0, 1.0)
				radii.append(lerpf(0.0058, 0.0022, t))
				colors.append(ANTENNA.lightened(0.1 * pow(absf(sin(l * 105.0)), 8.0)))   # faint rings at each segment
		Sculpt.tube(part, CUTICLE, path, radii, colors, 6, occluder, REACH)
		# Palps at the mouth: a longer maxillary pair and a short labial pair.
		var maxilla := Vector3(0.036 * side, 0.735, -0.712) + HEAD_SHIFT
		beaded(part, PackedVector3Array([maxilla, maxilla + Vector3(0.014 * side, -0.03, -0.022),
			maxilla + Vector3(0.018 * side, -0.065, -0.03), maxilla + Vector3(0.014 * side, -0.095, -0.022)]), 0.0075, 4, CREAM, PINK, 0.8)
		var labium := Vector3(0.014 * side, 0.712, -0.716) + HEAD_SHIFT
		beaded(part, PackedVector3Array([labium, labium + Vector3(0.008 * side, -0.025, -0.018),
			labium + Vector3(0.01 * side, -0.05, -0.02)]), 0.0065, 3, CREAM, PINK, 0.8)

# ---------- Forelegs ----------

func coxa_field(p: Vector3) -> float:
	var q := coxa_inv * p
	q.x *= 1.8    # a flat blade
	var d := Sculpt.round_cone(q, Vector3.ZERO, Vector3(0.0, 0.0, coxa_len), 0.04, 0.031) / 1.8
	return Sculpt.smin(d, Sculpt.ellipsoid(p - ARM_TROCHANTER, Vector3(0.024, 0.026, 0.022)), 0.016)

func coxa_look(p: Vector3, n: Vector3) -> Array:
	var c := CREAM.lerp(PINK, smoothstep(0.2, 0.9, -n.x) * 0.45)    # the inner face flushes pink
	return [shade(c, p, 0.03), CUTICLE]

func femur_field(p: Vector3) -> float:
	var q := femur_inv * p
	# A broad blade shaped like an almond, thin front to back, its inner (spined) edge straight and its outer edge bowed.
	var flat := Vector3(q.x * 2.6, q.y, q.z)
	var d := Sculpt.round_cone(flat, Vector3.ZERO, Vector3(0.0, 0.0, femur_len), 0.045, 0.03) / 2.6
	d = Sculpt.smin(d, Sculpt.ellipsoid(flat - Vector3(0.0, 0.022, 0.45 * femur_len), Vector3(0.056, 0.058, 0.4 * femur_len)) / 2.6, 0.03)
	# The groove the tibia folds into, between the two rows of spines.
	d = Sculpt.smax(d, -Sculpt.capsule(q, Vector3(0.0, -0.047, 0.12 * femur_len), Vector3(0.0, -0.034, 0.92 * femur_len), 0.007), 0.006)
	return Sculpt.smin(d, Sculpt.ellipsoid(p - ARM_KNEE, Vector3(0.019, 0.02, 0.015)), 0.014)

func femur_look(p: Vector3, n: Vector3) -> Array:
	var q := femur_inv * p
	var t := clampf(q.z / femur_len, 0.0, 1.0)
	var c := WHITE.lerp(PINK, (1.0 - smoothstep(0.0, 0.4, t)) * 0.45)
	c = c.lerp(PINK, smoothstep(-0.02, -0.05, q.y) * 0.3)    # pink along the spined edge
	c = c.lerp(RUST, (1.0 - smoothstep(0.015, 0.04, p.distance_to(ARM_KNEE))) * 0.45)
	return [shade(c, p, 0.025), CUTICLE]

func femur_extras(part: Sculpt.Part) -> void:
	# The fine comb along the front of the groove: long and short spines in turn, like a saw.
	for i in 19:
		var z := (0.14 + 0.78 * float(i) / 18.0) * femur_len
		var length := 0.042 if i % 2 == 0 else 0.026
		add_spine(part, femur_xf, femur_field, Vector3(-0.008, 0.0, z), Vector3(-0.12, -0.84, 0.53), length, 0.0058, WHITE, BROWN)
	# Four big spines along the back of the groove.
	for z: float in [0.3, 0.47, 0.63, 0.78]:
		add_spine(part, femur_xf, femur_field, Vector3(0.008, 0.0, z * femur_len), Vector3(0.28, -0.82, 0.5), 0.062, 0.009, WHITE, BROWN)
	# Three discoidal spines near the base.
	for z: float in [0.1, 0.15, 0.2]:
		add_spine(part, femur_xf, femur_field, Vector3(0.0, 0.0, z * femur_len), Vector3(-0.45, -0.85, 0.25), 0.04, 0.008, WHITE, BROWN)

func tibia_field(p: Vector3) -> float:
	var q := tibia_inv * p
	var flat := Vector3(q.x * 1.7, q.y, q.z)
	return Sculpt.round_cone(flat, Vector3.ZERO, Vector3(0.0, 0.0, tibia_len), 0.03, 0.019) / 1.7

func tibia_look(p: Vector3, n: Vector3) -> Array:
	var c := WHITE.lerp(PINK, smoothstep(0.2, 0.9, -n.x) * 0.35)
	return [shade(c, p, 0.025), CUTICLE]

func tibia_extras(part: Sculpt.Part) -> void:
	# The tibia's comb, along the edge that closes on the femur.
	for i in 13:
		var z := (0.18 + 0.72 * float(i) / 12.0) * tibia_len
		var length := 0.026 if i % 2 == 0 else 0.017
		add_spine(part, tibia_xf, tibia_field, Vector3(0.0, 0.0, z), Vector3(0.0, 0.82, 0.57), length, 0.005, WHITE, BROWN)
	# The hooked claw at its tip, curling back toward the femur.
	var hook := PackedVector3Array()
	for local: Vector3 in [Vector3(0.0, 0.004, tibia_len - 0.006), Vector3(0.0, 0.022, tibia_len + 0.012),
			Vector3(0.0, 0.043, tibia_len + 0.006), Vector3(0.0, 0.056, tibia_len - 0.012)]:
		hook.append(tibia_xf * local)
	var path := Sculpt.spline(hook, 0.004)
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := float(i) / float(path.size() - 1)
		radii.append(lerpf(0.012, 0.0, t))
		colors.append(WHITE.lerp(BROWN, smoothstep(0.3, 1.0, t)))
	Sculpt.tube(part, GLOSS, path, radii, colors, 7, occluder, REACH)
	# The small foot (tarsus) that dangles from the tibia's end.
	var start := tibia_xf * Vector3(0.0, -0.012, tibia_len * 0.86)
	var tip := beaded(part, PackedVector3Array([start, start + Vector3(0.004, -0.03, -0.012), start + Vector3(0.008, -0.065, -0.025),
		start + Vector3(0.01, -0.095, -0.03), start + Vector3(0.011, -0.12, -0.028)]), 0.0075, 5, CREAM, RUST, 0.65)
	claws(part, tip, Vector3(0.0, -1.0, -0.4), 0.018, RUST, BROWN)

# ---------- Abdomen ----------

func segment_field(p: Vector3, k: int) -> float:
	var q := seg_inv[k] * p
	var length: float = ABD_LEN[k]
	var u := clampf(q.z / length, 0.0, 1.0)
	var grow := lerpf(ABD_TUCK, 1.0, u * u * (3.0 - 2.0 * u))
	var w: float = ABD_W[k] * grow
	# A little flatter on the back than underneath.
	var h: float = ABD_H[k] * grow * (0.86 if q.y > 0.0 else 1.0)
	var across := pow(pow(absf(q.x) / w, 2.1) + pow(absf(q.y) / h, 2.1), 1.0 / 2.1)
	var barrel := (across - 1.0) * minf(w, h)
	var last := k == ABD_LEN.size() - 1
	return Sculpt.smax(barrel, maxf(-(q.z + LAP), q.z - length), 0.05 if last else 0.03)

func segment_look(p: Vector3, n: Vector3, k: int) -> Array:
	var q := seg_inv[k] * p
	var length: float = ABD_LEN[k]
	var w: float = ABD_W[k]
	var c := CREAM.lerp(PINK, smoothstep(0.55, 1.0, absf(q.x) / w) * 0.4)
	c = c.lerp(DUSK, smoothstep(-0.2, -0.8, n.dot(seg_dorsal[k])) * 0.35)     # a faint lilac flush underneath
	c = c.lerp(MEMBRANE, (1.0 - smoothstep(-0.005, 0.02, q.z)) * 0.6)          # the soft skin between segments
	c = c.darkened(0.12 * (1.0 - smoothstep(0.0, 0.012, absf(q.z - 0.004))))   # the fine line where it tucks under
	c = c.lightened(0.05 * smoothstep(length - 0.03, length, q.z))             # each segment's lighter back edge
	if k == ABD_LEN.size() - 1:
		# The blunt tip, blotched with rust.
		var ring := smoothstep(length - 0.03, length - 0.005, q.z) * mottle(p * 2.0, 0.6)
		c = c.lerp(RUST, clampf(ring, 0.0, 1.0) * 0.55)
	return [shade(c, p, 0.04), CUTICLE]

func cerci(part: Sculpt.Part) -> void:
	var k := ABD_LEN.size() - 1
	var xf := seg_inv[k].affine_inverse()
	var length: float = ABD_LEN[k]
	for side: float in [1.0, -1.0]:
		var base := xf * Vector3(0.028 * side, 0.026, length - 0.012)
		var tip := xf * Vector3(0.05 * side, 0.06, length + 0.03)
		Sculpt.spine(part, CUTICLE, base, tip, 0.012, CREAM, RUST, occluder, REACH, 6)

# ---------- Walking legs ----------

func walk_femur_field(p: Vector3, key: String) -> float:
	var leg: Dictionary = legs[key]
	var hip: Vector3 = leg["hip"]
	var knee: Vector3 = leg["knee"]
	var radius: float = leg["radius"]
	var d := Sculpt.round_cone(p, hip, knee, radius, radius * 0.72)
	d = Sculpt.smin(d, Sculpt.sphere(p, knee, radius * 0.8), 0.015)
	# The petal: a long paddle down the femur's back edge, thick and soft along the femur and thinning to its rim, gently
	# cupped.
	var q: Vector3 = (leg["lobe_inv"] as Transform3D) * p
	var r: float = leg["lobe"]
	var across := clampf(q.z / r, 0.0, 1.0)
	var lift := q.y - 0.28 * q.z * q.z / r
	var slab := absf(lift) - lerpf(0.021, 0.009, across)
	return Sculpt.smin(d, Sculpt.smax(petal_outline(q, leg["l1"], r), slab, 0.012), 0.022)

# The petal seen flat (x along the femur, z out across the petal): narrow at the hip, broadest toward the knee and
# rounded at the end, like a flower's petal.
static func petal_outline(q: Vector3, l1: float, r: float) -> float:
	var broad := (Vector2((q.x - 0.6 * l1) / (0.46 * l1), (q.z - 0.47 * r) / (0.55 * r)).length() - 1.0) * minf(0.46 * l1, 0.55 * r)
	var narrow := (Vector2((q.x - 0.25 * l1) / (0.28 * l1), (q.z - 0.22 * r) / (0.3 * r)).length() - 1.0) * minf(0.28 * l1, 0.3 * r)
	return Sculpt.smin(broad, narrow, 0.04)

func walk_femur_look(p: Vector3, _n: Vector3, key: String) -> Array:
	var leg: Dictionary = legs[key]
	var q: Vector3 = (leg["lobe_inv"] as Transform3D) * p
	var r: float = leg["lobe"]
	var l1: float = leg["l1"]
	var across := clampf(q.z / r, 0.0, 1.2)
	var c := PETAL
	# Faint veins fanning out from the femur, a pink flush at the base and around the rim, and the femur itself whiter.
	var vein := pow(absf(cos(atan2(q.z, q.x - 0.15 * l1) * 9.0)), 24.0) * smoothstep(0.15, 0.5, across)
	c = c.darkened(0.05 * vein)
	c = c.lerp(PINK, (1.0 - smoothstep(0.08, 0.42, q.x / l1)) * 0.6)
	c = c.lerp(PINK, smoothstep(0.75, 1.05, across) * 0.45)
	c = c.lerp(WHITE, (1.0 - smoothstep(0.0, 0.16, across)) * 0.5)
	c = c.lerp(PINK, (1.0 - smoothstep(0.02, 0.05, p.distance_to(leg["knee"]))) * 0.5)
	return [shade(c, p, 0.03), CUTICLE]

func walk_tibia_field(p: Vector3, key: String) -> float:
	var leg: Dictionary = legs[key]
	var radius: float = leg["radius"]
	var d := Sculpt.round_cone(p, leg["knee"], leg["ankle"], radius * 0.5, radius * 0.38)
	return Sculpt.smin(d, Sculpt.sphere(p, leg["ankle"], radius * 0.46), 0.01)

func walk_tibia_look(p: Vector3, _n: Vector3, key: String) -> Array:
	var leg: Dictionary = legs[key]
	var c := SHIN
	c = c.lerp(PINK, (1.0 - smoothstep(0.015, 0.05, p.distance_to(leg["knee"]))) * 0.55)
	c = c.lerp(RUST, (1.0 - smoothstep(0.01, 0.035, p.distance_to(leg["ankle"]))) * 0.45)
	return [shade(c, p, 0.03), CUTICLE]

func tarsus_extras(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var ankle: Vector3 = leg["ankle"]
	var foot: Vector3 = leg["foot"]
	var mid := ankle.lerp(foot, 0.5) + Vector3(0.0, 0.012, 0.0)   # arched a little between the ankle and the claws
	var tip := beaded(part, PackedVector3Array([ankle, mid, foot]), float(leg["radius"]) * 0.34, 5, SHIN, RUST, 0.7)
	claws(part, tip, (foot - ankle).normalized() + Vector3(0.0, -0.6, 0.0), 0.022, RUST, BROWN)
