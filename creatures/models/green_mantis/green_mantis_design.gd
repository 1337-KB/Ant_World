extends "res://creatures/models/sculpt/insect_design.gd"

# The green praying mantis (the African green mantis, Sphodromantis viridis, a mantis of savanna and scrub), sculpted from
# distance fields: the source the small savanna mantises are baked from. orchid_mantis/bake.gd turns it into
# green_mantis.scn (run it with "-- green"), which is all the game loads (orchid_mantis_model.gd), so none of this runs
# in play. Change it, then bake again.
#
# Modelled from photographs of the adult female:
#   head      a broad triangle: two big, bulging oval eyes at the top corners (pale green, each with the small dark
#             pseudopupil eye.gdshader draws where the eye faces you), three tiny simple eyes between the long, fine
#             antennae, and the jaws and palps at the bottom point
#   prothorax long and slender, held raised, widening a little at the front where the forelegs hang from it, with pale
#             edges
#   forelegs  raptorial: a long coxa with a dark, pale-ringed eyespot on its inner face; a stout femur with a groove
#             between two rows of spines; a tibia with its own row of spines and a hooked claw that folds into the
#             groove; and a small foot
#   legs      four long, thin walking legs
#   wings     the leathery forewings folded over the back like a long leaf, paler along their front edge, each with a
#             small white spot (the stigma) and veins running back along it
#   abdomen   long and broad, mostly under the wings, pale yellow-green underneath, its tip showing past them
# Model space: faces -Z, up +Y, feet on y = 0, about 1.5 units from the jaws to the tip of the abdomen, before the game's
# scale (orchid_mantis_model.gd SCALE). Parts on both sides are sculpted on the right (+X) and mirrored.

const Rig := preload("res://creatures/models/orchid_mantis/orchid_mantis_model.gd")

# Colours, sRGB.
const LEAF := Color(0.44, 0.64, 0.22)
const PALE := Color(0.74, 0.8, 0.46)
const WING := Color(0.37, 0.57, 0.19)
const LEG := Color(0.5, 0.68, 0.28)
const EYE_GREEN := Color(0.58, 0.72, 0.34)
const SPOT := Color(0.96, 0.95, 0.86)
const DARK := Color(0.13, 0.1, 0.08)
const TAN := Color(0.7, 0.58, 0.3)
const ANTENNA := Color(0.36, 0.42, 0.22)
const OCELLUS := Color(0.86, 0.82, 0.52)

# The rest pose, right side.
const PRO_BASE := Vector3(0.0, 0.5, -0.17)
const PRO_TIP := Vector3(0.0, 0.73, -0.63)
const HEAD_C := Vector3(0.0, 0.765, -0.672)        # the middle of the head
const EYE_C := HEAD_C + Vector3(0.07, 0.026, -0.006)
const EYE_R := Vector3(0.034, 0.05, 0.037)
# The forelegs, folded in the praying pose: the coxa hangs from the front of the prothorax, the femur reaches forward
# and up beside the jaws with its spined edge facing in, and the tibia folds back down along it.
const ARM_ROOT := Vector3(0.028, 0.665, -0.53)
const ARM_TROCHANTER := Vector3(0.075, 0.435, -0.6)
const ARM_KNEE := Vector3(0.085, 0.665, -0.735)
const ARM_TIP := Vector3(0.058, 0.48, -0.695)
const MID_HIP := Vector3(0.042, 0.42, -0.08)
const HIND_HIP := Vector3(0.05, 0.415, 0.12)
# The abdomen: six plump, deep segments lying back under the wings, each tucked under the one before (TUCK, LAP), a
# little flatter on top (TOP) where the wings lie.
const ABD_BASE := Vector3(0.0, 0.46, 0.15)
const ABD_LEN := [0.1, 0.11, 0.11, 0.105, 0.095, 0.085]
const ABD_W := [0.056, 0.075, 0.085, 0.082, 0.068, 0.046]
const ABD_H := [0.05, 0.07, 0.08, 0.078, 0.066, 0.046]
const ABD_TUCK := 0.95
const ABD_TOP := 0.85
const LAP := 0.045
const ABD_BEND := [0.06, 0.0, -0.03, -0.05, -0.06, -0.06]   # each segment's bend at rest: arched, the tip a little low
const CURL_STEP := [0.03, 0.05, 0.06, 0.06, 0.05, 0.05]     # how far each bends as the mantis curls its abdomen up
# The forewings, folded over the back like a roof: they start on the thorax (WING_FROM) and reach just past the tip of
# the abdomen (WING_TO), clear its top and sides by WING_GAP, and behind the hind legs reach WING_ROUND radians round
# from the ridge and on down its sides, so only the pale underside of the abdomen shows beneath them.
const WING_FROM := -0.085
const WING_TO := 0.8
const WING_GAP := 0.012
const WING_ROUND := 2.35
const WING_TIP := 0.7      # how far along the wing its rounded tip begins
const WING_BASE := 0.07    # and how far its rounded base reaches
const WING_T := 0.0056     # half the wing's thickness
# Walking legs: hip, resting foot tip, femur, tibia and tarsus lengths, femur radius.
const WALK_LEGS := {
	"mid": [MID_HIP, Vector3(0.4, 0.0, -0.52), 0.36, 0.36, 0.17, 0.017],
	"hind": [HIND_HIP, Vector3(0.46, 0.0, 0.76), 0.46, 0.48, 0.2, 0.018],
}
const GAIT_PHASE := {"mid_R": 0.0, "hind_L": 0.0, "mid_L": 0.5, "hind_R": 0.5}

var pro_inv: Transform3D
var pro_len := 0.0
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
var tent_z := PackedFloat32Array()   # stations along the body where the wings' roof is fitted to what it covers
var tent := PackedVector3Array()     # at each: the height of the middle of what it covers, its half-width and half-height
var legs := {}

func _init() -> void:
	var pro := Sculpt.frame(PRO_BASE, PRO_TIP - PRO_BASE, Vector3.UP)
	pro_inv = pro.affine_inverse()
	pro_len = PRO_BASE.distance_to(PRO_TIP)
	coxa_inv = Sculpt.frame(ARM_ROOT, ARM_TROCHANTER - ARM_ROOT, Vector3.FORWARD).affine_inverse()
	coxa_len = ARM_ROOT.distance_to(ARM_TROCHANTER)
	femur_xf = Sculpt.frame(ARM_TROCHANTER, ARM_KNEE - ARM_TROCHANTER, Vector3.RIGHT)   # local -Y: the spined inner edge
	femur_inv = femur_xf.affine_inverse()
	femur_len = ARM_TROCHANTER.distance_to(ARM_KNEE)
	tibia_xf = Sculpt.frame(ARM_KNEE, ARM_TIP - ARM_KNEE, Vector3.RIGHT)             # local +Y: the spined edge, facing the femur
	tibia_inv = tibia_xf.affine_inverse()
	tibia_len = ARM_KNEE.distance_to(ARM_TIP)
	var at := ABD_BASE
	var angle := 0.0
	for k in ABD_LEN.size():
		angle += float(ABD_BEND[k])
		var dir := Vector3(0.0, sin(angle), cos(angle))
		var dorsal := Vector3(0.0, cos(angle), -sin(angle))
		seg_origin.append(at)
		seg_dorsal.append(dorsal)
		seg_inv.append(Sculpt.frame(at, dir, dorsal).affine_inverse())
		at += dir * float(ABD_LEN[k])
	seg_origin.append(at)
	# The wings' roof covers the back of the thorax, then the abdomen: where each segment meets the next, the bigger
	# of the two there (the end of one, or the tucked-in start of the next), and the rounded tip.
	tent_z.append(WING_FROM)
	tent.append(Vector3(0.47, 0.0386, 0.0386))
	tent_z.append(seg_origin[0].z - LAP)
	tent.append(Vector3(0.468, float(ABD_W[0]) * ABD_TUCK, 0.046))
	for k in range(1, ABD_LEN.size()):
		tent_z.append(seg_origin[k].z)
		tent.append(Vector3(seg_origin[k].y, maxf(ABD_W[k - 1], ABD_W[k] * ABD_TUCK),
			maxf(ABD_H[k - 1], ABD_H[k] * ABD_TUCK) * ABD_TOP))
	var last := ABD_LEN.size() - 1
	tent_z.append(seg_origin[last].z + float(ABD_LEN[last]) * 0.6)
	tent.append(Vector3(lerpf(seg_origin[last].y, seg_origin[last + 1].y, 0.6), float(ABD_W[last]) * 0.92,
		float(ABD_H[last]) * 0.92 * ABD_TOP))
	tent_z.append(seg_origin[last + 1].z)
	tent.append(Vector3(seg_origin[last + 1].y, float(ABD_W[last]) * 0.6, float(ABD_H[last]) * 0.6 * ABD_TOP))
	for key: String in WALK_LEGS:
		var def: Array = WALK_LEGS[key]
		var joints := Rig.leg_joints(def[0], def[1], def[2], def[3], def[4])
		legs[key] = {"hip": def[0], "foot": def[1], "knee": joints[0], "ankle": joints[1], "l1": def[2], "l2": def[3],
			"l3": def[4], "radius": def[5]}
	for spec: Dictionary in specs():
		if spec.has("field"):
			add_occluder(spec["box"], spec["field"], spec.get("pair", false))

# ---------- The parts ----------

# Each part: its name, pivot (where it turns), parent part, field, paint, search box and grid spacing, and any tubes.
# "pair" parts are the right side; bake.gd makes the left from them.
func specs() -> Array:
	var list := []
	list.append({"name": "thorax", "pivot": Vector3.ZERO, "parent": "", "field": thorax_field, "look": thorax_look,
		"box": AABB(Vector3(-0.1, 0.38, -0.26), Vector3(0.2, 0.17, 0.46)), "h": 0.004})
	list.append({"name": "wings", "pivot": Vector3.ZERO, "parent": "", "field": wing_field, "look": wing_look,
		"box": AABB(Vector3(-0.13, 0.38, WING_FROM - 0.02), Vector3(0.26, 0.24, WING_TO - WING_FROM + 0.04)), "h": 0.003})
	list.append({"name": "pro", "pivot": PRO_BASE, "parent": "", "field": pro_field, "look": pro_look,
		"box": box_of([PRO_BASE, PRO_TIP], 0.07), "h": 0.0035})
	list.append({"name": "head", "pivot": PRO_TIP, "parent": "pro", "field": head_field, "look": head_look,
		"box": box_of([HEAD_C + Vector3(-0.13, -0.13, -0.08), HEAD_C + Vector3(0.13, 0.1, 0.08), PRO_TIP], 0.02), "h": 0.0026,
		"extras": head_extras})
	list.append({"name": "coxa", "pivot": ARM_ROOT, "parent": "pro", "pair": true, "field": coxa_field, "look": coxa_look,
		"box": box_of([ARM_ROOT, ARM_TROCHANTER], 0.05), "h": 0.0032})
	list.append({"name": "femur", "pivot": ARM_TROCHANTER, "parent": "coxa", "pair": true, "field": femur_field,
		"look": femur_look, "box": box_of([ARM_TROCHANTER, ARM_KNEE], 0.05), "h": 0.003, "extras": femur_extras})
	list.append({"name": "tibia", "pivot": ARM_KNEE, "parent": "femur", "pair": true, "field": tibia_field,
		"look": tibia_look, "box": box_of([ARM_KNEE, ARM_TIP], 0.035), "h": 0.0026, "extras": tibia_extras})
	for k in ABD_LEN.size():
		var spec := {"name": "abd%d" % k, "pivot": seg_origin[k], "parent": "" if k == 0 else "abd%d" % (k - 1),
			"field": segment_field.bind(k), "look": segment_look.bind(k),
			"box": box_of([seg_origin[k], seg_origin[k + 1]], float(ABD_W[k]) * 1.2 + LAP + 0.02), "h": 0.0045}
		if k == ABD_LEN.size() - 1:
			spec["extras"] = cerci
		list.append(spec)
	for key: String in ["mid", "hind"]:
		var leg: Dictionary = legs[key]
		list.append({"name": key + "_femur", "pivot": leg["hip"], "parent": "", "pair": true, "extras": walk_femur.bind(key)})
		list.append({"name": key + "_tibia", "pivot": leg["knee"], "parent": "", "pair": true, "extras": walk_tibia.bind(key)})
		list.append({"name": key + "_tarsus", "pivot": leg["ankle"], "parent": "", "pair": true, "extras": walk_tarsus.bind(key)})
	return list

# How far each abdomen segment bends as the mantis curls its abdomen up (the rig's curl), and how the green mantis's
# materials differ from the orchid's defaults: a leafy green that light shines through, no pearl, and small round pupils.
func curl() -> Array:
	return CURL_STEP

func look() -> Dictionary:
	return {
		"cuticle": {"transmit_color": Color(0.62, 0.84, 0.3), "pearl": 0.0, "sheen": 0.12, "inner_light": 0.04,
			"sss_strength": 0.4, "transmit_boost": 0.3, "roughness": 0.56, "clearcoat_amount": 0.18},
		"eye": {"pupil_color": Color(0.06, 0.08, 0.04), "stripe": 0.0, "pupil_edge": 0.982},
	}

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

# ---------- Thorax: the mesothorax and metathorax and the walking legs' coxae ----------

func thorax_field(p: Vector3) -> float:
	var q := Vector3(absf(p.x), p.y, p.z)
	var d := Sculpt.round_cone(p, Vector3(0.0, 0.47, -0.2), Vector3(0.0, 0.47, 0.16), 0.036, 0.044)
	d = Sculpt.smin(d, Sculpt.round_cone(p, Vector3(0.0, 0.475, -0.21), PRO_BASE, 0.034, 0.03), 0.03)
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.02, 0.455, -0.08), MID_HIP, 0.022, 0.019), 0.02)
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.022, 0.455, 0.1), HIND_HIP, 0.024, 0.02), 0.02)
	return d

func thorax_look(p: Vector3, n: Vector3) -> Array:
	var c := LEAF.lerp(PALE, smoothstep(0.1, -0.7, n.y) * 0.6)    # paler underneath
	return [shade(c, p, 0.04), CUTICLE]

# ---------- The forewings, folded over the back like a roof ----------

# The roof at z: the height of the middle of what it covers there, and that thing's half-width and half-height, smoothly
# through the stations set in _init().
func tent_at(z: float) -> Vector3:
	var n := tent_z.size()
	if z <= tent_z[0]:
		return tent[0]
	if z >= tent_z[n - 1]:
		return tent[n - 1]
	var i := 0
	while z > tent_z[i + 1]:
		i += 1
	var span := tent_z[i + 1] - tent_z[i]
	var t := (z - tent_z[i]) / span
	var m0 := (tent[i + 1] - tent[maxi(i - 1, 0)]) / (tent_z[i + 1] - tent_z[maxi(i - 1, 0)]) * span
	var m1 := (tent[mini(i + 2, n - 1)] - tent[i]) / (tent_z[mini(i + 2, n - 1)] - tent_z[i]) * span
	var t2 := t * t
	var t3 := t2 * t
	return tent[i] * (2.0 * t3 - 3.0 * t2 + 1.0) + m0 * (t3 - 2.0 * t2 + t) + tent[i + 1] * (3.0 * t2 - 2.0 * t3) + m1 * (t3 - t2)

# Where p lies on the folded wings: how far round from the ridge it is (radians round the roof's top, then down its
# straight sides as far again as the roof's mean radius per radian), how far along them (0 where they start on the
# thorax, 1 at the tip), and how far round they reach there: only over the top of the thorax, where the walking legs
# come out from under them, then sweeping down the abdomen's sides behind the hind legs, and rounding off to the tip.
func wing_place(p: Vector3) -> Vector3:
	var t := tent_at(p.z)
	var r := Vector2(t.y + WING_GAP, t.z + WING_GAP)
	var q := Vector2(absf(p.x), p.y - t.x)
	var around := atan2(q.x / r.x, maxf(q.y, 0.0) / r.y) - minf(q.y, 0.0) / ((r.x + r.y) * 0.5)
	var u := (p.z - WING_FROM) / (WING_TO - WING_FROM)
	var reach := wing_reach(u)
	if u > WING_TIP:
		reach = WING_ROUND * sqrt(maxf(1.0 - pow((u - WING_TIP) / (1.0 - WING_TIP), 2.0), 0.0))
	elif u < WING_BASE:
		reach = wing_reach(WING_BASE) * sqrt(maxf(1.0 - pow((WING_BASE - u) / WING_BASE, 2.0), 0.0))
	return Vector3(around, u, reach)

func wing_reach(u: float) -> float:
	return WING_ROUND * (0.5 + 0.35 * smoothstep(0.0, 0.22, u) + 0.15 * smoothstep(0.28, 0.42, u))

# The roof: a low, rounded top over what it covers, whose sides then hang straight down.
func wing_field(p: Vector3) -> float:
	var t := tent_at(p.z)
	var r := Vector2(t.y + WING_GAP, t.z + WING_GAP)
	var q := Vector2(absf(p.x), p.y - t.x)
	var roof: float
	if q.y >= 0.0:
		var k0 := (q / r).length()
		var k1 := (q / (r * r)).length()
		roof = k0 * (k0 - 1.0) / maxf(k1, 1e-9)
	else:
		roof = q.x - r.x
	var sheet := absf(roof) - WING_T
	# The outline, unrolled round the roof (distances round it are radians times the roof's mean radius): rounded where
	# the wings start on the thorax and at their tip.
	var place := wing_place(p)
	var radius := (r.x + r.y) * 0.5
	var length := WING_TO - WING_FROM
	var outline: float
	if place.y > WING_TIP:
		var e := Vector2(place.x / WING_ROUND, (place.y - WING_TIP) / (1.0 - WING_TIP))
		outline = (e.length() - 1.0) * minf(WING_ROUND * radius, (1.0 - WING_TIP) * length)
	elif place.y < WING_BASE:
		var front := wing_reach(WING_BASE)
		var e := Vector2(place.x / front, (WING_BASE - place.y) / WING_BASE)
		outline = (e.length() - 1.0) * minf(front * radius, WING_BASE * length)
	else:
		outline = (place.x - place.z) * radius
	return Sculpt.smax(outline, sheet, 0.004)

func wing_look(p: Vector3, n: Vector3) -> Array:
	var place := wing_place(p)
	var across := clampf(place.x / maxf(place.z, 0.05), 0.0, 1.2)   # 0 on the ridge, 1 at the wing's lower edge
	var u := place.y
	var c := WING
	# Folded, each wing's front part lies down the side: a brighter, leathery green. The part along the ridge is a
	# little darker, with a net of veins.
	c = c.lerp(LEAF.lightened(0.1), smoothstep(0.45, 0.8, across) * 0.6)
	var veins := pow(absf(sin(place.x * 25.0 + u * 6.0)), 16.0) + pow(absf(sin(u * 90.0 + place.x * 3.0)), 24.0) * 0.6
	c = c.darkened(0.1 * minf(veins, 1.0) * (1.0 - smoothstep(0.5, 0.8, across)) * smoothstep(0.03, 0.12, u))
	# The pale lower edge, and a pale vein running back along the side to the white stigma, a third of the way back.
	c = c.lerp(PALE, smoothstep(0.9, 0.98, across) * 0.7)
	var vein := 1.0 - smoothstep(0.012, 0.03, absf(across - 0.62))
	c = c.lerp(PALE, vein * (1.0 - smoothstep(0.3, 0.42, u)) * smoothstep(0.02, 0.08, u) * 0.55)
	var spot := Vector2((across - 0.62) / 0.06, (u - 0.36) / 0.035).length()
	c = c.lerp(SPOT, 1.0 - smoothstep(0.7, 1.0, spot))
	# Where the right wing lies over the left: a fine line along the ridge.
	c = c.darkened(0.22 * (1.0 - smoothstep(0.015, 0.04, place.x)))
	c = c.lerp(PALE, smoothstep(0.2, 0.8, -n.y) * 0.25)        # the inner face paler
	return [shade(c, p, 0.03), CUTICLE]

# ---------- Prothorax ----------

func pro_field(p: Vector3) -> float:
	var q := pro_inv * p
	q.x = absf(q.x)
	var d := Sculpt.round_cone(q, Vector3.ZERO, Vector3(0.0, 0.0, pro_len), 0.033, 0.024)
	# The supracoxal dilation: a flat widening near the front, where the forelegs hang from it.
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.004, 0.8 * pro_len), Vector3(0.046, 0.019, 0.085)), 0.03)
	# A low ridge down the middle of the back.
	return Sculpt.smin(d, Sculpt.capsule(q, Vector3(0.0, 0.026, 0.1 * pro_len), Vector3(0.0, 0.02, 0.92 * pro_len), 0.008), 0.012)

func pro_look(p: Vector3, n: Vector3) -> Array:
	var q := pro_inv * p
	var ax := absf(q.x)
	var c := LEAF
	c = c.lerp(PALE, smoothstep(0.03, 0.044, ax) * 0.75)                   # pale edges on the widening
	c = c.lerp(PALE, smoothstep(0.1, -0.7, n.dot(pro_inv.basis.inverse() * Vector3.UP)) * 0.45)
	c = c.lightened(0.06 * (1.0 - smoothstep(0.002, 0.008, ax)) * smoothstep(0.015, 0.025, q.y))   # the ridge
	return [shade(c, p, 0.035), CUTICLE]

# ---------- Head ----------

func head_capsule(q: Vector3) -> float:
	# A broad triangle: the vertex runs straight across between the eyes, the cheeks taper down beneath them to the jaws.
	var d := Sculpt.ellipsoid(q - (HEAD_C + Vector3(0.0, 0.022, 0.01)), Vector3(0.075, 0.036, 0.03))      # vertex
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - (HEAD_C + Vector3(0.0, -0.012, -0.012)), Vector3(0.058, 0.05, 0.028)), 0.03)  # face
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - (HEAD_C + Vector3(0.042, -0.034, -0.012)), Vector3(0.026, 0.042, 0.025)), 0.025)  # cheek
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - (HEAD_C + Vector3(0.0, -0.064, -0.025)), Vector3(0.034, 0.022, 0.018)), 0.02)  # clypeus
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - (HEAD_C + Vector3(0.0, -0.088, -0.029)), Vector3(0.022, 0.016, 0.014)), 0.012)  # labrum
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - (HEAD_C + Vector3(0.015, -0.1, -0.027)), Vector3(0.013, 0.017, 0.012)), 0.01)  # jaws
	d = Sculpt.smin(d, Sculpt.round_cone(q, HEAD_C + Vector3(0.0, 0.004, 0.026), PRO_TIP, 0.026, 0.022), 0.02)   # neck
	return d

func eye_d(q: Vector3) -> float:
	return Sculpt.ellipsoid(q - EYE_C, EYE_R)

func ocelli_d(q: Vector3) -> float:
	return minf(Sculpt.sphere(q, HEAD_C + Vector3(0.0, 0.048, -0.022), 0.0075),
		Sculpt.sphere(q, HEAD_C + Vector3(0.016, 0.056, -0.017), 0.0068))

func head_field(p: Vector3) -> float:
	var q := Vector3(absf(p.x), p.y, p.z)
	var d := Sculpt.smin(head_capsule(q), eye_d(q), 0.016)
	return minf(d, ocelli_d(q))

func head_look(p: Vector3, n: Vector3) -> Array:
	var q := Vector3(absf(p.x), p.y, p.z)
	var de := eye_d(q)
	var dc := head_capsule(q)
	var dz := ocelli_d(q)
	var nearest := minf(minf(de, dc), dz)
	if dz <= nearest + 0.001:
		return [OCELLUS, GLOSS]
	if de <= nearest + 0.002:
		var below := smoothstep(0.0, -0.04, q.y - EYE_C.y)
		return [EYE_GREEN.darkened(0.15 * below), EYE]
	var c := LEAF.lerp(PALE, smoothstep(-0.03, -0.075, q.y - HEAD_C.y) * 0.55)    # the lower face paler
	c = c.lerp(TAN, smoothstep(-0.088, -0.1, q.y - HEAD_C.y) * 0.8)                 # the jaws
	c = c.lerp(DARK, smoothstep(-0.104, -0.114, q.y - HEAD_C.y) * 0.7)              # their dark tips
	return [shade(c, p, 0.025), CUTICLE]

func head_extras(part: Sculpt.Part) -> void:
	for side: float in [1.0, -1.0]:
		var s := HEAD_C + Vector3(0.019 * side, 0.04, -0.036)
		var controls := PackedVector3Array([s, s + Vector3(0.004 * side, 0.04, -0.014), s + Vector3(0.03 * side, 0.18, -0.06),
			s + Vector3(0.08 * side, 0.33, -0.08), s + Vector3(0.15 * side, 0.45, -0.05)])
		var path := Sculpt.spline(controls, 0.006)
		var lengths := along(path)
		var radii := PackedFloat32Array()
		var colors := PackedColorArray()
		for i in path.size():
			var l := lengths[i]
			if l < 0.025:      # the stout scape
				radii.append(0.0065)
				colors.append(LEAF)
			else:
				var t := clampf((l - 0.025) / (lengths[lengths.size() - 1] - 0.025), 0.0, 1.0)
				radii.append(lerpf(0.004, 0.0015, t))
				colors.append(LEAF.lerp(ANTENNA, smoothstep(0.0, 0.5, t)))
		Sculpt.tube(part, CUTICLE, path, radii, colors, 6, occluder, REACH)
		# Palps at the mouth.
		var maxilla := HEAD_C + Vector3(0.026 * side, -0.092, -0.03)
		beaded(part, PackedVector3Array([maxilla, maxilla + Vector3(0.01 * side, -0.022, -0.016),
			maxilla + Vector3(0.013 * side, -0.048, -0.02), maxilla + Vector3(0.01 * side, -0.07, -0.014)]), 0.0055, 4, PALE, TAN, 0.8)

# ---------- Forelegs ----------

func coxa_field(p: Vector3) -> float:
	var q := coxa_inv * p
	q.x *= 1.45   # a little flattened
	var d := Sculpt.round_cone(q, Vector3.ZERO, Vector3(0.0, 0.0, coxa_len), 0.03, 0.023) / 1.45
	return Sculpt.smin(d, Sculpt.ellipsoid(p - ARM_TROCHANTER, Vector3(0.02, 0.021, 0.018)), 0.014)

func coxa_look(p: Vector3, n: Vector3) -> Array:
	var q := coxa_inv * p
	var c := LEAF.lerp(PALE, smoothstep(0.2, 0.9, -n.x) * 0.3)
	# The eyespot on the inner face near the top: a dark spot in a pale ring.
	var spot := Vector2(q.y / 0.012, (q.z - 0.06) / 0.014).length() if n.x < -0.2 else 9.0
	c = c.lerp(PALE.lightened(0.3), 1.0 - smoothstep(1.0, 1.4, spot))
	c = c.lerp(DARK, 1.0 - smoothstep(0.6, 0.85, spot))
	return [shade(c, p, 0.03), CUTICLE]

func femur_field(p: Vector3) -> float:
	var q := femur_inv * p
	# Stout and a little flattened, swelling in the middle, with the groove the tibia folds into along its inner edge.
	var flat := Vector3(q.x * 1.6, q.y, q.z)
	var d := Sculpt.round_cone(flat, Vector3.ZERO, Vector3(0.0, 0.0, femur_len), 0.032, 0.022) / 1.6
	d = Sculpt.smin(d, Sculpt.ellipsoid(flat - Vector3(0.0, 0.008, 0.45 * femur_len), Vector3(0.04, 0.04, 0.36 * femur_len)) / 1.6, 0.02)
	d = Sculpt.smax(d, -Sculpt.capsule(q, Vector3(0.0, -0.034, 0.14 * femur_len), Vector3(0.0, -0.026, 0.9 * femur_len), 0.0055), 0.005)
	return Sculpt.smin(d, Sculpt.ellipsoid(p - ARM_KNEE, Vector3(0.016, 0.017, 0.014)), 0.012)

func femur_look(p: Vector3, n: Vector3) -> Array:
	var q := femur_inv * p
	var c := LEAF.lerp(PALE, smoothstep(-0.012, -0.03, q.y) * 0.5)    # paler along the spined edge
	return [shade(c, p, 0.03), CUTICLE]

func femur_extras(part: Sculpt.Part) -> void:
	# The inner row: long and short spines in turn.
	for i in 13:
		var z := (0.2 + 0.7 * float(i) / 12.0) * femur_len
		var length := 0.024 if i % 2 == 0 else 0.015
		add_spine(part, femur_xf, femur_field, Vector3(-0.006, 0.0, z), Vector3(-0.12, -0.84, 0.53), length, 0.0042, PALE, DARK)
	# Four bigger spines along the outer row.
	for z: float in [0.35, 0.52, 0.68, 0.82]:
		add_spine(part, femur_xf, femur_field, Vector3(0.006, 0.0, z * femur_len), Vector3(0.28, -0.82, 0.5), 0.032, 0.0058, PALE, DARK)
	# Three discoidal spines near the base.
	for z: float in [0.12, 0.17, 0.22]:
		add_spine(part, femur_xf, femur_field, Vector3(0.0, 0.0, z * femur_len), Vector3(-0.45, -0.85, 0.25), 0.026, 0.0055, PALE, DARK)

func tibia_field(p: Vector3) -> float:
	var q := tibia_inv * p
	var flat := Vector3(q.x * 1.4, q.y, q.z)
	return Sculpt.round_cone(flat, Vector3.ZERO, Vector3(0.0, 0.0, tibia_len), 0.019, 0.013) / 1.4

func tibia_look(p: Vector3, n: Vector3) -> Array:
	var c := LEAF.lerp(PALE, smoothstep(0.2, 0.9, -n.x) * 0.3)
	return [shade(c, p, 0.03), CUTICLE]

func tibia_extras(part: Sculpt.Part) -> void:
	# The tibia's row of spines, along the edge that closes on the femur.
	for i in 9:
		var z := (0.22 + 0.66 * float(i) / 8.0) * tibia_len
		add_spine(part, tibia_xf, tibia_field, Vector3(0.0, 0.0, z), Vector3(0.0, 0.82, 0.57), 0.017 if i % 2 == 0 else 0.011, 0.0035, PALE, DARK)
	# The hooked claw at its tip.
	var hook := PackedVector3Array()
	for local: Vector3 in [Vector3(0.0, 0.003, tibia_len - 0.005), Vector3(0.0, 0.016, tibia_len + 0.009),
			Vector3(0.0, 0.031, tibia_len + 0.004), Vector3(0.0, 0.041, tibia_len - 0.009)]:
		hook.append(tibia_xf * local)
	var path := Sculpt.spline(hook, 0.003)
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := float(i) / float(path.size() - 1)
		radii.append(lerpf(0.0085, 0.0, t))
		colors.append(LEAF.lerp(DARK, smoothstep(0.3, 1.0, t)))
	Sculpt.tube(part, GLOSS, path, radii, colors, 7, occluder, REACH)
	# The small foot that dangles from the tibia's end.
	var start := tibia_xf * Vector3(0.0, -0.009, tibia_len * 0.86)
	var tip := beaded(part, PackedVector3Array([start, start + Vector3(0.003, -0.022, -0.009), start + Vector3(0.006, -0.048, -0.018),
		start + Vector3(0.007, -0.07, -0.022), start + Vector3(0.008, -0.088, -0.02)]), 0.0055, 5, LEG, TAN, 0.65)
	claws(part, tip, Vector3(0.0, -1.0, -0.4), 0.013, TAN, DARK)

# ---------- Abdomen ----------

func segment_field(p: Vector3, k: int) -> float:
	var q := seg_inv[k] * p
	var length: float = ABD_LEN[k]
	var u := clampf(q.z / length, 0.0, 1.0)
	var grow := lerpf(ABD_TUCK, 1.0, u * u * (3.0 - 2.0 * u))
	var w: float = ABD_W[k] * grow
	var h: float = ABD_H[k] * grow * (ABD_TOP if q.y > 0.0 else 1.0)   # flatter on top, under the wings
	var across := pow(pow(absf(q.x) / w, 2.1) + pow(absf(q.y) / h, 2.1), 1.0 / 2.1)
	var barrel := (across - 1.0) * minf(w, h)
	var last := k == ABD_LEN.size() - 1
	return Sculpt.smax(barrel, maxf(-(q.z + LAP), q.z - length), 0.05 if last else 0.025)

func segment_look(p: Vector3, n: Vector3, k: int) -> Array:
	var q := seg_inv[k] * p
	var length: float = ABD_LEN[k]
	var c := LEAF.lerp(PALE, smoothstep(0.1, -0.6, n.dot(seg_dorsal[k])) * 0.7)   # pale yellow-green underneath
	c = c.darkened(0.14 * (1.0 - smoothstep(0.0, 0.01, absf(q.z - 0.004))))      # the fine line where it tucks under
	c = c.lightened(0.04 * smoothstep(length - 0.02, length, q.z))
	return [shade(c, p, 0.04), CUTICLE]

func cerci(part: Sculpt.Part) -> void:
	var k := ABD_LEN.size() - 1
	var xf := seg_inv[k].affine_inverse()
	var length: float = ABD_LEN[k]
	for side: float in [1.0, -1.0]:
		var base := xf * Vector3(0.016 * side, 0.012, length - 0.01)
		var tip := xf * Vector3(0.03 * side, 0.03, length + 0.035)
		Sculpt.spine(part, CUTICLE, base, tip, 0.0075, LEAF, PALE, occluder, REACH, 6)

# ---------- Walking legs: long, thin and smooth, so they are tubes ----------

func walk_femur(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var hip: Vector3 = leg["hip"]
	var knee: Vector3 = leg["knee"]
	var r: float = leg["radius"]
	var path := Sculpt.spline(PackedVector3Array([hip, hip.lerp(knee, 0.5) + Vector3(0.0, 0.006, 0.0), knee]), 0.012)
	var lengths := along(path)
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / lengths[lengths.size() - 1]
		radii.append(r * lerpf(1.0, 0.72, t) * (1.0 + 0.12 * smoothstep(0.85, 1.0, t)))   # a little knob at the knee
		colors.append(LEG.lerp(PALE, smoothstep(0.85, 1.0, t) * 0.35))
	Sculpt.tube(part, CUTICLE, path, radii, colors, 8, occluder, REACH)

func walk_tibia(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var knee: Vector3 = leg["knee"]
	var ankle: Vector3 = leg["ankle"]
	var r: float = leg["radius"]
	var path := Sculpt.spline(PackedVector3Array([knee, knee.lerp(ankle, 0.5), ankle]), 0.012)
	var lengths := along(path)
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / lengths[lengths.size() - 1]
		radii.append(r * lerpf(0.66, 0.5, t))
		colors.append(LEG.lerp(PALE, (1.0 - smoothstep(0.0, 0.12, t)) * 0.3))
	Sculpt.tube(part, CUTICLE, path, radii, colors, 8, occluder, REACH)
	# Two small spurs at its end.
	var dir := (ankle - knee).normalized()
	for s: float in [1.0, -1.0]:
		var side := dir.cross(Vector3.UP).normalized() * s
		Sculpt.spine(part, CUTICLE, ankle - dir * 0.01, ankle + dir * 0.012 + side * 0.006 + Vector3.DOWN * 0.006, 0.0035, LEG, TAN, occluder, REACH, 5)

func walk_tarsus(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var ankle: Vector3 = leg["ankle"]
	var foot: Vector3 = leg["foot"]
	var mid := ankle.lerp(foot, 0.5) + Vector3(0.0, 0.01, 0.0)   # arched a little between the ankle and the claws
	var tip := beaded(part, PackedVector3Array([ankle, mid, foot]), float(leg["radius"]) * 0.36, 5, LEG, TAN, 0.7)
	claws(part, tip, (foot - ankle).normalized() + Vector3(0.0, -0.6, 0.0), 0.016, TAN, DARK)
