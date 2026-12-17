extends "res://creatures/models/sculpt/insect_design.gd"

# The Sand Scorpion: a fat-tailed desert scorpion (after Androctonus and the deathstalker, Leiurus), sculpted from
# distance fields. orchid_mantis/bake.gd bakes it ("-- scorpion") into scorpion.scn, which scorpion_model.gd loads in
# play, so none of this runs in play. Change it, then bake again.
#   body        one piece: the carapace (prosoma) in front, a flat trapezoid shield with a raised mound in the middle
#               carrying the two median eyes, a cluster of small lateral eyes at each front corner and a notch at the
#               front edge; behind it the seven tergites of the mesosoma, each with three granular keels along it and a
#               raised back edge; underneath, pale sternites, the coxae, and the comb-like pectines
#   chelicerae  two small pincer jaws at the front, under the carapace's edge
#   tail        the metasoma: five thick segments, each a rounded box with paired, beaded keels on its top and sides and
#               a neck at its front that tucks into the one before; the fifth is the longest and smoky dark. Each is its
#               own part with its pivot at its front joint, so the tail curls in play
#   telson      the bulb (vesicle), swollen and smooth, and the aculeus: the curved, black-tipped sting
#   pedipalps   the claws: a thick femur and patella with keels, then the chela, a swollen, keeled hand (manus) with a
#               fixed finger and a movable one, hinged on the outside, both with toothed inner edges
#   legs        eight sturdy legs with banded joints, spurs and a pair of claws at each foot
# Model space: faces -Z, up +Y, feet on y = 0. The body is about 1.45 long; the tail, laid straight back as it is
# sculpted, about 1.5 more. Parts on both sides are sculpted on the right (+X) and mirrored.

const Rig := preload("res://creatures/models/scorpion/scorpion_model.gd")

# Colours, sRGB.
const STRAW := Color(0.82, 0.6, 0.27)        # the body: straw yellow
const STRAW_DARK := Color(0.56, 0.38, 0.15)
const DUSK := Color(0.3, 0.2, 0.09)        # the dusky patches on the tergites and the eye mound
const KEEL := Color(0.42, 0.27, 0.1)        # the granules along the keels, a little darker
const UNDER := Color(0.93, 0.8, 0.52)        # paler underneath
const SMOKE := Color(0.24, 0.16, 0.09)       # the fifth tail segment
const STING := Color(0.07, 0.04, 0.03)
const FINGER := Color(0.46, 0.3, 0.14)
const EYE_COL := Color(0.03, 0.025, 0.02)
const LEG := Color(0.8, 0.6, 0.28)
const LEG_DARK := Color(0.58, 0.4, 0.17)
const TARSUS := Color(0.5, 0.3, 0.12)        # the feet, darker amber
const HAIR := Color(0.95, 0.85, 0.62)        # the bristles: pale gold
const MEMBRANE := Color(0.6, 0.52, 0.36)     # the soft, wrinkled skin along the sides
const DUST := Color(0.83, 0.75, 0.6)         # dust of the sand, settled on the upper surfaces

# The body, front to back: the stations along it (z) and at each one its half width, its top and its bottom.
const BODY_Z := [-0.8, -0.72, -0.56, -0.36, -0.3, -0.12, 0.12, 0.34, 0.5, 0.62]
const BODY_S := [Vector3(0.13, 0.34, 0.27), Vector3(0.18, 0.375, 0.245), Vector3(0.225, 0.4, 0.215),
	Vector3(0.255, 0.415, 0.2), Vector3(0.26, 0.405, 0.2), Vector3(0.295, 0.43, 0.19), Vector3(0.305, 0.432, 0.19),
	Vector3(0.28, 0.42, 0.195), Vector3(0.21, 0.4, 0.21), Vector3(0.125, 0.375, 0.24)]
const CARA_BACK := -0.32      # where the carapace ends and the tergites begin
const TERGITES := 7
const MOUND := Vector3(0.0, 0.405, -0.58)    # the median eyes' mound
# The tail: where it leaves the body, then each segment's length, half width and half height.
const TAIL_BASE := Vector3(0.0, 0.33, 0.6)
const TAIL_LEN := [0.21, 0.23, 0.25, 0.27, 0.33]
const TAIL_W := [0.11, 0.105, 0.1, 0.097, 0.095]
const TAIL_H := [0.092, 0.09, 0.088, 0.087, 0.088]
const TELSON_LEN := 0.2
# The pedipalp: where it turns on the body, the end of the femur, the end of the patella and the end of the hand.
const PALP_BASE := Vector3(0.14, 0.3, -0.68)
const FEMUR_B := Vector3(0.43, 0.36, -0.82)
const PATELLA_B := Vector3(0.52, 0.35, -1.1)
const HAND_B := Vector3(0.42, 0.32, -1.38)
# Walking legs: hip, resting foot tip, femur, tibia and tarsus lengths, femur radius.
const LEGS := {
	"l1": [Vector3(0.17, 0.25, -0.6), Vector3(0.62, 0.0, -0.9), 0.3, 0.3, 0.17, 0.034],
	"l2": [Vector3(0.2, 0.24, -0.49), Vector3(0.75, 0.0, -0.58), 0.33, 0.33, 0.18, 0.036],
	"l3": [Vector3(0.22, 0.24, -0.38), Vector3(0.8, 0.0, -0.16), 0.36, 0.36, 0.2, 0.038],
	"l4": [Vector3(0.22, 0.23, -0.27), Vector3(0.74, 0.0, 0.28), 0.4, 0.4, 0.22, 0.04],
}
const GAIT_PHASE := {"l1_R": 0.0, "l2_L": 0.0, "l3_R": 0.0, "l4_L": 0.0, "l1_L": 0.5, "l2_R": 0.5, "l3_L": 0.5, "l4_R": 0.5}

var body_z := PackedFloat32Array()
var body_s := PackedVector3Array()
var tail_z := PackedFloat32Array()     # where each tail segment starts (the telson last)
var eyes := PackedVector3Array()       # the median eyes and the lateral ones (right side)
var fdir := Vector3.ZERO
var pdir := Vector3.ZERO
var chela_xf: Transform3D             # the hand's frame: +Z along it, +X across it toward the inner side, +Y up
var chela_inv: Transform3D
var hand_len := 0.0
var fixed_path := PackedVector3Array()
var movable_path := PackedVector3Array()
var hinge := Vector3.ZERO
var legs := {}

func _init() -> void:
	for z: float in BODY_Z:
		body_z.append(z)
	for s: Vector3 in BODY_S:
		body_s.append(s)
	var z := TAIL_BASE.z
	for l: float in TAIL_LEN:
		tail_z.append(z)
		z += l
	tail_z.append(z)
	fdir = (FEMUR_B - PALP_BASE).normalized()
	pdir = (PATELLA_B - FEMUR_B).normalized()
	chela_xf = Sculpt.frame(PATELLA_B, HAND_B - PATELLA_B, Vector3.UP)
	if (chela_xf.basis.x).dot(Vector3(-1, 0, 0)) < 0.0:
		chela_xf.basis.x = -chela_xf.basis.x   # +X across the hand, toward the body's middle
	chela_inv = chela_xf.affine_inverse()
	hand_len = PATELLA_B.distance_to(HAND_B)
	# The fingers: the fixed one carries on from the inner side of the hand, the movable one is hinged on the outer side;
	# both curve gently in so their tips meet.
	var fixed := PackedVector3Array()
	for c: Vector3 in [Vector3(0.045, -0.01, -0.04), Vector3(0.058, -0.014, 0.05), Vector3(0.056, -0.018, 0.13),
			Vector3(0.036, -0.021, 0.2), Vector3(0.006, -0.022, 0.245), Vector3(-0.012, -0.022, 0.255)]:
		fixed.append(chela_xf * (c + Vector3(0.0, 0.0, hand_len)))
	fixed_path = Sculpt.spline(fixed, 0.007)
	var movable := PackedVector3Array()
	for c: Vector3 in [Vector3(-0.055, 0.004, -0.05), Vector3(-0.07, 0.0, 0.06), Vector3(-0.066, -0.008, 0.15),
			Vector3(-0.042, -0.014, 0.23), Vector3(-0.008, -0.019, 0.275), Vector3(0.01, -0.02, 0.28)]:
		movable.append(chela_xf * (c + Vector3(0.0, 0.0, hand_len)))
	movable_path = Sculpt.spline(movable, 0.007)
	hinge = movable[0]
	for key: String in LEGS:
		var def: Array = LEGS[key]
		var joints := Rig.leg_joints(def[0], def[1], def[2], def[3], def[4])
		legs[key] = {"hip": def[0], "foot": def[1], "knee": joints[0], "ankle": joints[1], "l1": def[2], "l2": def[3],
			"l3": def[4], "radius": def[5]}
	eyes.append(MOUND + Vector3(0.026, 0.022, -0.004))
	for e: Vector3 in [Vector3(0.115, 0.345, -0.74), Vector3(0.128, 0.342, -0.715), Vector3(0.137, 0.338, -0.69)]:
		eyes.append(e)
	for spec: Dictionary in specs():
		if spec.has("field"):
			add_occluder(spec["box"], spec["field"], spec.get("pair", false))

# ---------- The parts ----------

func specs() -> Array:
	var list := []
	list.append({"name": "body", "pivot": Vector3.ZERO, "parent": "", "field": body_field, "look": body_look,
		"box": AABB(Vector3(-0.33, 0.15, -0.84), Vector3(0.66, 0.33, 1.5)), "h": 0.007, "extras": body_extras})
	for i in TAIL_LEN.size():
		list.append({"name": "tail%d" % (i + 1), "pivot": Vector3(0.0, TAIL_BASE.y, tail_z[i]),
			"parent": "" if i == 0 else "tail%d" % i, "field": tail_field.bind(i), "look": tail_look.bind(i),
			"box": AABB(Vector3(-0.15, TAIL_BASE.y - 0.14, tail_z[i] - 0.11), Vector3(0.3, 0.3, float(TAIL_LEN[i]) + 0.15)),
			"h": 0.006, "extras": tail_hairs.bind(i)})
	list.append({"name": "telson", "pivot": Vector3(0.0, TAIL_BASE.y, tail_z[5]), "parent": "tail5", "field": telson_field,
		"look": telson_look, "box": AABB(Vector3(-0.14, TAIL_BASE.y - 0.14, tail_z[5] - 0.1), Vector3(0.28, 0.28, 0.36)),
		"h": 0.005, "extras": sting_extras})
	list.append({"name": "palp", "pivot": PALP_BASE, "parent": "", "pair": true, "field": femur_field, "look": palp_look,
		"box": box_of([PALP_BASE, FEMUR_B], 0.08), "h": 0.006})
	list.append({"name": "patella", "pivot": FEMUR_B, "parent": "palp", "pair": true, "field": patella_field,
		"look": palp_look, "box": box_of([FEMUR_B, PATELLA_B], 0.09), "h": 0.006})
	list.append({"name": "chela", "pivot": PATELLA_B, "parent": "patella", "pair": true, "field": hand_field,
		"look": hand_look, "box": box_of([PATELLA_B, HAND_B], 0.13), "h": 0.0052, "extras": chela_extras})
	list.append({"name": "finger", "pivot": hinge, "parent": "chela", "pair": true, "extras": finger_extras})
	for key: String in ["l1", "l2", "l3", "l4"]:
		leg_specs(list, key)
	return list

# A dry, dusty, translucent shell that glows amber against the light, with a fine granular grain; glossy fingers and
# sting.
func look() -> Dictionary:
	return {
		"cuticle": {"transmit_color": Color(0.95, 0.6, 0.22), "pearl": 0.0, "sheen": 0.04, "inner_light": 0.0,
			"sss_strength": 0.3, "transmit_boost": 0.2, "roughness": 0.72, "clearcoat_amount": 0.1, "micro_scale": 14.0},
		"gloss": {"transmit_color": Color(0.9, 0.5, 0.2), "sss_strength": 0.25, "roughness": 0.18, "clearcoat_amount": 0.9,
			"micro_strength": 0.1},
	}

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

# A colour weathered as a desert animal's is: blotchy, a little worn, and dusted with sand on its upper surfaces.
func dusty(c: Color, p: Vector3, n: Vector3) -> Color:
	var blot := noise.get_noise_3dv(p * 22.0)
	c = c.darkened(0.12 * smoothstep(0.1, 0.6, blot)).lightened(0.06 * smoothstep(-0.1, -0.6, blot))
	var dust := smoothstep(0.25, 0.75, noise.get_noise_3dv(p * 55.0 + Vector3(7, 3, 1))) * smoothstep(0.3, 0.9, n.y)
	return shade(c.lerp(DUST, 0.35 * dust), p, 0.05)

# ---------- The body ----------

func station(z: float) -> Vector3:
	return through(z, body_z, body_s)

func body_field(p: Vector3) -> float:
	var q := Vector3(absf(p.x), p.y, p.z)
	var s := station(clampf(q.z, BODY_Z[0], BODY_Z[BODY_Z.size() - 1]))
	var yc := (s.y + s.z) * 0.5
	var b := (s.y - s.z) * 0.5
	# A flattened cross-section, flatter on top than an ellipse: the back is broad and the sides fall away steeply.
	var c := Vector2(q.x, q.y - yc)
	var flat := Vector2(c.x, c.y * (1.0 + 0.35 * smoothstep(0.0, 1.0, c.y / b)))
	var d := ellipse(flat, Vector2(s.x, b))
	d = Sculpt.smax(d, BODY_Z[0] - q.z, 0.05)
	d = Sculpt.smax(d, q.z - BODY_Z[BODY_Z.size() - 1] - 0.01, 0.06)
	var top := smoothstep(0.2, 0.7, c.y / b)
	# The notch in the carapace's front edge.
	d = Sculpt.smax(d, -Sculpt.ellipsoid(q - Vector3(0.0, 0.36, -0.83), Vector3(0.045, 0.06, 0.05)), 0.02)
	if q.z < CARA_BACK:
		# The carapace: the eye mound, the furrow down its middle and the groove across its back edge.
		d = Sculpt.smin(d, Sculpt.ellipsoid(q - MOUND, Vector3(0.06, 0.03, 0.055)), 0.035)
		d = Sculpt.smin(d, eye_d(q) + 0.003, 0.006)   # the eyes stand out of it, round and glossy
		d += 0.006 * exp(-pow(q.x / 0.01, 2.0)) * top * smoothstep(-0.5, -0.4, q.z)
		d += 0.004 * exp(-pow((q.z - (-0.46)) / 0.012, 2.0)) * top * smoothstep(0.06, 0.14, q.x)
	else:
		# The tergites: the groove between each, its back edge a little proud, and three beaded keels along each.
		var t := clampf((q.z - CARA_BACK) / (BODY_Z[BODY_Z.size() - 1] - CARA_BACK), 0.0, 1.0)
		var seg := fposmod(t * float(TERGITES), 1.0)
		d += 0.008 * (1.0 - smoothstep(0.0, 0.09, minf(seg, 1.0 - seg))) * top
		d -= 0.004 * smoothstep(0.6, 0.88, seg) * (1.0 - smoothstep(0.88, 0.96, seg)) * top
		var bead := 0.6 + 0.4 * sin(q.z * 140.0)
		for kx: float in [0.0, 0.11]:
			d -= 0.007 * bead * exp(-pow((q.x - kx) / 0.012, 2.0)) * top * smoothstep(0.02, 0.25, seg)
		# Along each side, the soft membrane between the plates on the back and those underneath: sunk a little under
		# the tergites' overhanging edge, and finely wrinkled.
		var v := c.y / b
		var side_band := exp(-pow((v + 0.12) / 0.22, 2.0)) * smoothstep(0.02, 0.12, t) * (1.0 - smoothstep(0.9, 1.0, t))
		d += (0.011 + 0.002 * sin(q.z * 260.0 + q.y * 80.0)) * side_band
	# A fine granular skin.
	d -= 0.0018 * smoothstep(0.35, 0.8, noise.get_noise_3dv(q * 90.0)) * top
	return d * 0.85

func eye_d(q: Vector3) -> float:
	var d := Sculpt.sphere(q, eyes[0], 0.019)
	for i in range(1, eyes.size()):
		d = minf(d, Sculpt.sphere(q, eyes[i], 0.011))
	return d

func body_look(p: Vector3, n: Vector3) -> Array:
	var q := Vector3(absf(p.x), p.y, p.z)
	if eye_d(q) < 0.004:
		return [EYE_COL, GLOSS]
	var s := station(clampf(q.z, BODY_Z[0], BODY_Z[BODY_Z.size() - 1]))
	var v := (q.y - (s.y + s.z) * 0.5) / ((s.y - s.z) * 0.5)
	var c := STRAW
	if q.z < CARA_BACK:
		c = c.lerp(DUSK, 0.8 * (1.0 - smoothstep(0.05, 0.09, q.distance_to(MOUND))))   # the dark eye mound
		c = c.lerp(DUSK, 0.5 * exp(-pow(q.x / 0.05, 2.0)) * smoothstep(-0.8, -0.65, q.z))   # and a dark streak in front of it
		c = c.lerp(DUSK, 0.6 * (1.0 - smoothstep(0.03, 0.07, q.distance_to(eyes[2]))))    # dark round the lateral eyes
		c = c.darkened(0.12 * smoothstep(0.3, 0.75, noise.get_noise_3dv(q * 40.0)))
	else:
		var t := clampf((q.z - CARA_BACK) / (BODY_Z[BODY_Z.size() - 1] - CARA_BACK), 0.0, 1.0)
		var seg := fposmod(t * float(TERGITES), 1.0)
		# The deathstalker's dusky smudges, either side of the middle keel at the front of each tergite.
		var smudge := smoothstep(0.55, 0.15, seg) * exp(-pow((q.x - 0.06) / 0.05, 2.0))
		c = c.lerp(DUSK, 0.55 * smudge * smoothstep(0.2, 0.6, v))
		c = c.darkened(0.25 * (1.0 - smoothstep(0.0, 0.08, minf(seg, 1.0 - seg))))       # the grooves
		for kx: float in [0.0, 0.11]:
			c = c.lerp(KEEL, 0.6 * exp(-pow((q.x - kx) / 0.012, 2.0)) * smoothstep(0.3, 0.7, v))
		c = c.lightened(0.1 * smoothstep(0.82, 0.95, seg) * smoothstep(0.2, 0.6, v))      # the worn back edge of each plate
		# The side membrane: grey-olive and wrinkled.
		var side_band := exp(-pow((v + 0.12) / 0.15, 2.0)) * smoothstep(0.02, 0.12, t) * (1.0 - smoothstep(0.9, 1.0, t))
		var wrinkle := 0.85 + 0.15 * sin(q.z * 260.0 + q.y * 80.0)
		c = c.lerp(MEMBRANE * wrinkle, side_band * 0.75)
	c = c.lerp(UNDER, smoothstep(-0.35, -0.75, v))
	c = c.lerp(STRAW_DARK, 0.25 * smoothstep(-0.2, 0.3, v) * (1.0 - smoothstep(0.3, 0.8, v)))   # the sides a shade deeper
	return [dusty(c, p, n), CUTICLE]

# Under the body: the coxae of the legs, the sternum and the pectines (a comb on each side behind the legs); and at the
# front the two chelicerae.
func body_extras(part: Sculpt.Part) -> void:
	for side: float in [1.0, -1.0]:
		for key: String in LEGS:
			var hip: Vector3 = LEGS[key][0]
			var h := Vector3(hip.x * side, hip.y, hip.z)
			var path := Sculpt.spline(PackedVector3Array([Vector3(h.x * 0.45, 0.21, h.z), h]), 0.01)
			var radii := PackedFloat32Array()
			var colors := PackedColorArray()
			for i in path.size():
				var t := float(i) / float(path.size() - 1)
				radii.append(lerpf(0.035, 0.042, t))
				colors.append(UNDER.lerp(LEG, t))
			Sculpt.tube(part, CUTICLE, path, radii, colors, 8, occluder, REACH)
		# The pectine: a spine with a row of teeth along its back edge.
		var a := Vector3(0.03 * side, 0.195, -0.2)
		var b := Vector3(0.17 * side, 0.2, -0.14)
		var spine_path := Sculpt.spline(PackedVector3Array([a, a.lerp(b, 0.5) + Vector3(0, -0.005, 0), b]), 0.008)
		var sr := PackedFloat32Array()
		var sc := PackedColorArray()
		for i in spine_path.size():
			sr.append(0.012)
			sc.append(UNDER)
		Sculpt.tube(part, CUTICLE, spine_path, sr, sc, 6, occluder, REACH)
		for k in 9:
			var at := a.lerp(b, (float(k) + 0.5) / 9.0)
			Sculpt.spine(part, CUTICLE, at, at + Vector3(0.006 * side, -0.012, 0.035), 0.008, UNDER, UNDER.darkened(0.15),
				occluder, REACH, 4)
		# A chelicera: a short stout hand with two small dark fingers, under the front edge.
		var base := Vector3(0.045 * side, 0.3, -0.78)
		var tip := base + Vector3(0.0, -0.01, -0.075)
		var cpath := Sculpt.spline(PackedVector3Array([base, base.lerp(tip, 0.5), tip]), 0.006)
		var cr := PackedFloat32Array()
		var cc := PackedColorArray()
		for i in cpath.size():
			var t := float(i) / float(cpath.size() - 1)
			cr.append(lerpf(0.03, 0.025, t))
			cc.append(STRAW.lerp(STRAW_DARK, t))
		Sculpt.tube(part, CUTICLE, cpath, cr, cc, 8, occluder, REACH)
		for k: float in [0.0, 1.0]:
			var root := tip + Vector3(0.01 * side * (1.0 - 2.0 * k), 0.004 - 0.008 * k, 0.0)
			var finger_path := Sculpt.spline(PackedVector3Array([root, root + Vector3(0.0, 0.0, -0.03),
				root + Vector3(-0.015 * side, -0.004, -0.045)]), 0.004)
			var fr := PackedFloat32Array()
			var fc := PackedColorArray()
			for i in finger_path.size():
				var t := float(i) / float(finger_path.size() - 1)
				fr.append(lerpf(0.012, 0.002, t))
				fc.append(STRAW_DARK.lerp(STING, smoothstep(0.3, 1.0, t)))
			Sculpt.tube(part, GLOSS, finger_path, fr, fc, 6, occluder, REACH)

# ---------- The tail ----------

# One tail segment, in its straight pose: a rounded box, swelling a little toward its back, with a neck at the front
# that fits into the segment before; two beaded keels along the top and one along each side.
func tail_field(p: Vector3, i: int) -> float:
	var z0: float = tail_z[i]
	var l: float = TAIL_LEN[i]
	var t := (p.z - z0) / l
	# Each segment widens toward its back, like a scorpion's, and its ends are well rounded, so a curled tail reads as a
	# chain of beads, not of drums.
	var w: float = TAIL_W[i] * lerpf(0.84, 1.05, smoothstep(-0.1, 0.85, t))
	var h: float = TAIL_H[i] * lerpf(0.86, 1.04, smoothstep(-0.1, 0.85, t))
	var q := Vector2(absf(p.x), p.y - TAIL_BASE.y)
	# The cross-section: between an ellipse and a box, so the segment has a flat back and shoulders for the keels.
	var e := ellipse(q, Vector2(w, h))
	var r := 0.05
	var k := Vector2(maxf(q.x - (w - r), 0.0), maxf(q.y - (h - r), 0.0))
	var box := k.length() - r + minf(maxf(q.x - w, q.y - h), 0.0)
	var d := lerpf(e, box, 0.3)
	d = Sculpt.smax(d, z0 - 0.03 - p.z, 0.08)             # its front, rounded right over...
	d = Sculpt.smax(d, p.z - (z0 + l + 0.035), 0.08)      # ...and its back, which overlaps the next segment's joint
	# The joint: a ball at the front, centred on the pivot it turns on, so however far the tail curls the joint stays
	# closed (the ball turns in place inside the segment before).
	var knuckle := Sculpt.ellipsoid(p - Vector3(0.0, TAIL_BASE.y, z0), Vector3(w * 0.78, h * 0.8, h * 0.8))
	d = Sculpt.smin(d, knuckle, 0.03)
	# Keels: beaded ridges where the top meets the sides, and along the sides.
	var bead := 0.55 + 0.45 * pow(absf(sin(p.z * 95.0)), 2.0)
	var span := smoothstep(0.05, 0.2, t) * (1.0 - smoothstep(0.85, 1.0, t))
	d -= 0.011 * bead * exp(-pow((q.x - w * 0.55) / 0.014, 2.0)) * exp(-pow((q.y - h * 0.9) / 0.03, 2.0)) * span
	d -= 0.008 * bead * exp(-pow((q.y - h * 0.15) / 0.014, 2.0)) * smoothstep(w * 0.7, w * 0.98, q.x) * span
	# A shallow groove down the middle of the back.
	d += 0.006 * exp(-pow(q.x / 0.018, 2.0)) * smoothstep(h * 0.5, h * 0.95, q.y) * span
	d -= 0.0015 * smoothstep(0.35, 0.8, noise.get_noise_3dv(p * 100.0))
	return d * 0.85

# Bristles along the tail's keels, top and bottom, more of them toward the tip, leaning back along it.
func tail_hairs(part: Sculpt.Part, i: int) -> void:
	var z0: float = tail_z[i]
	var l: float = TAIL_LEN[i]
	var xf := Sculpt.frame(Vector3(0.0, TAIL_BASE.y, z0), Vector3.BACK, Vector3.UP)
	var field := tail_field.bind(i)
	var rows := 2 + i / 2
	for k in rows:
		var z := l * (0.25 + 0.55 * float(k) / float(maxi(rows - 1, 1)))
		for sx: float in [-1.0, 1.0]:
			add_spine(part, xf, field, Vector3(sx * float(TAIL_W[i]) * 0.5, 0.0, z), Vector3(sx * 0.5, 1.0, 0.6).normalized(),
				0.05 + 0.01 * float(i), 0.0032, HAIR, HAIR.darkened(0.25))
			add_spine(part, xf, field, Vector3(sx * float(TAIL_W[i]) * 0.4, 0.0, z + l * 0.1), Vector3(sx * 0.5, -1.0, 0.6).normalized(),
				0.06 + 0.01 * float(i), 0.0032, HAIR, HAIR.darkened(0.25))

func tail_look(p: Vector3, _n: Vector3, i: int) -> Array:
	var t := clampf((p.z - float(tail_z[i])) / float(TAIL_LEN[i]), 0.0, 1.0)
	var q := Vector2(absf(p.x), p.y - TAIL_BASE.y)
	# Darker toward the tip of the tail, the fifth segment smoky all over; the keels' beads a shade darker still.
	# Darker toward the tip of the tail: the fourth segment shading into the fifth, which is smoky all over.
	var along_tail := (float(i) + t) / 5.0
	var c := STRAW.lerp(STRAW_DARK, smoothstep(0.0, 0.75, along_tail) * 0.7)
	c = c.lerp(SMOKE, smoothstep(0.5, 0.9, along_tail) * 0.88)
	c = c.lerp(KEEL if i < 4 else SMOKE.darkened(0.3), 0.5 * exp(-pow((q.x - float(TAIL_W[i]) * 0.55) / 0.016, 2.0))
		* smoothstep(0.4, 0.9, q.y / float(TAIL_H[i])))
	c = c.darkened(0.3 * (1.0 - smoothstep(-0.05, 0.1, t)))   # the joint, darker where it tucks in
	c = c.lerp(UNDER if i < 4 else SMOKE, smoothstep(-0.3, -0.85, q.y / float(TAIL_H[i])) * 0.5)
	return [dusty(c, p, _n), CUTICLE]

# The telson: a swollen, smooth bulb with a short neck. The sting (sting_extras) curves from its back end up over
# (toward the back of the tail, as a scorpion's does, so it points down and forward when the tail is curled).
func telson_field(p: Vector3) -> float:
	var z0: float = tail_z[5]
	var d := Sculpt.ellipsoid(p - Vector3(0.0, TAIL_BASE.y, z0), Vector3(0.07, 0.072, 0.072))   # its joint ball
	d = Sculpt.smin(d, Sculpt.ellipsoid(p - Vector3(0.0, TAIL_BASE.y - 0.01, z0 + 0.12), Vector3(0.1, 0.095, 0.12)), 0.04)
	return d

func telson_look(p: Vector3, _n: Vector3) -> Array:
	var z0: float = tail_z[5]
	var c := STRAW.lerp(STRAW_DARK, 0.35).lerp(SMOKE, smoothstep(z0 + 0.12, z0 + 0.2, p.z) * 0.6)
	return [shade(c, p, 0.04), GLOSS]

func sting_extras(part: Sculpt.Part) -> void:
	var z0: float = tail_z[5]
	var y := TAIL_BASE.y
	var controls := PackedVector3Array([Vector3(0.0, y - 0.01, z0 + 0.18), Vector3(0.0, y + 0.01, z0 + 0.25),
		Vector3(0.0, y + 0.06, z0 + 0.29), Vector3(0.0, y + 0.12, z0 + 0.295), Vector3(0.0, y + 0.165, z0 + 0.27)])
	var path := Sculpt.spline(controls, 0.004)
	var lengths := along(path)
	var total := lengths[lengths.size() - 1]
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / total
		radii.append(lerpf(0.05, 0.0, pow(t, 0.8)))
		colors.append(SMOKE.lerp(STING, smoothstep(0.1, 0.5, t)))
	Sculpt.tube(part, GLOSS, path, radii, colors, 10, occluder, REACH)
	# Long bristles on the bulb.
	var xf := Sculpt.frame(Vector3(0.0, y, z0), Vector3.BACK, Vector3.UP)
	for k in 5:
		for sx: float in [-1.0, 1.0]:
			add_spine(part, xf, telson_field, Vector3(sx * 0.04, 0.0, 0.07 + 0.03 * float(k)), Vector3(sx * 0.6, -1.0, 0.5).normalized(),
				0.07, 0.003, HAIR, HAIR.darkened(0.25))
	# The subaculear tooth, a small spine under the sting's base, as a deathstalker has.
	Sculpt.spine(part, GLOSS, Vector3(0.0, y + 0.03, z0 + 0.215), Vector3(0.0, y + 0.07, z0 + 0.23), 0.014, SMOKE, STING,
		occluder, REACH, 5)

# ---------- The pedipalps ----------

func femur_field(p: Vector3) -> float:
	var d := Sculpt.ellipsoid(p - PALP_BASE - fdir * 0.02, Vector3(0.055, 0.05, 0.055))       # the trochanter
	d = Sculpt.smin(d, Sculpt.round_cone(p, PALP_BASE + fdir * 0.04, FEMUR_B - fdir * 0.01, 0.052, 0.058), 0.03)
	# Beaded keels along its top.
	var along_f := (p - PALP_BASE).dot(fdir)
	var off := p - (PALP_BASE + fdir * along_f)
	d -= 0.006 * (0.6 + 0.4 * sin(along_f * 120.0)) * smoothstep(0.02, 0.045, off.y) * smoothstep(0.06, 0.12, along_f)
	return d

func patella_field(p: Vector3) -> float:
	var d := Sculpt.sphere(p, FEMUR_B, 0.058)
	d = Sculpt.smin(d, Sculpt.round_cone(p, FEMUR_B + pdir * 0.02, PATELLA_B - pdir * 0.03, 0.06, 0.07), 0.03)
	var along_p := (p - FEMUR_B).dot(pdir)
	var off := p - (FEMUR_B + pdir * along_p)
	d -= 0.006 * (0.6 + 0.4 * sin(along_p * 120.0)) * smoothstep(0.025, 0.05, off.y) * smoothstep(0.05, 0.1, along_p)
	return d

func palp_look(p: Vector3, n: Vector3) -> Array:
	var c := STRAW.lerp(STRAW_DARK, 0.25)
	c = c.lerp(KEEL, 0.4 * smoothstep(0.4, 0.9, n.y))
	var joint := 1.0 - smoothstep(0.03, 0.07, minf(p.distance_to(PALP_BASE), p.distance_to(FEMUR_B)))
	return [dusty(c.darkened(0.25 * joint), p, n), CUTICLE]

# The hand: swollen like a bulb, flattened a little top to bottom, with beaded keels along it, narrowing into the
# fixed finger.
func hand_field(p: Vector3) -> float:
	var q := chela_inv * p
	var d := Sculpt.round_cone(q, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.05), 0.045, 0.06)
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.008, -0.004, 0.15), Vector3(0.11, 0.09, 0.15)), 0.04)
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.02, -0.01, 0.2), Vector3(0.045, -0.012, hand_len), 0.07, 0.042), 0.04)
	var bead := 0.6 + 0.4 * sin(q.z * 130.0)
	var span := smoothstep(0.04, 0.08, q.z) * (1.0 - smoothstep(hand_len - 0.04, hand_len, q.z))
	for kx: float in [-0.035, 0.035]:
		d -= 0.007 * bead * exp(-pow((q.x - kx) / 0.014, 2.0)) * smoothstep(0.03, 0.07, q.y) * span
	d -= 0.0015 * smoothstep(0.35, 0.8, noise.get_noise_3dv(p * 100.0))
	return d

func hand_look(p: Vector3, n: Vector3) -> Array:
	var q := chela_inv * p
	var c := STRAW.lerp(STRAW_DARK, 0.2 + 0.4 * smoothstep(hand_len - 0.1, hand_len, q.z))
	c = c.lerp(KEEL, 0.45 * smoothstep(0.5, 0.9, n.y))
	return [dusty(c, p, n), CUTICLE]

# A finger: thick at the root, tapering to a sharp dark point, with a row of small teeth along the edge facing the
# other finger.
func finger(part: Sculpt.Part, path: PackedVector3Array, inward: float) -> void:
	var lengths := along(path)
	var total := lengths[lengths.size() - 1]
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / total
		radii.append(lerpf(0.042, 0.004, pow(t, 1.35)) * (1.0 + 0.12 * sin(PI * minf(t * 1.6, 1.0))))
		colors.append(STRAW_DARK.lerp(FINGER, smoothstep(0.0, 0.4, t)).lerp(STING, smoothstep(0.7, 1.0, t)))
	Sculpt.tube(part, GLOSS, path, radii, colors, 10, occluder, REACH)
	var across := chela_xf.basis.x * inward
	for k in 11:
		var t := 0.12 + 0.07 * float(k)
		var i := int(t * float(path.size() - 1))
		var at := path[i] + across * radii[i] * 0.75
		Sculpt.spine(part, GLOSS, at, at + (across + chela_xf.basis.z * 0.5).normalized() * 0.013, 0.005, FINGER, STING,
			occluder, REACH, 4)

func chela_extras(part: Sculpt.Part) -> void:
	finger(part, fixed_path, -1.0)
	# Bristles all over the hand: long, pale and leaning forward.
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	for k in 16:
		var a := rng.randf() * TAU
		var z := rng.randf_range(0.06, hand_len - 0.02)
		var up := Vector3(cos(a), sin(a), 0.0)   # which way round the hand it stands out
		var xf := Transform3D(Basis(Vector3(0, 0, 1).cross(up).normalized(), up, Vector3(0, 0, 1)), Vector3.ZERO)
		add_spine(part, chela_xf * xf, hand_field, Vector3(0.0, 0.0, z), Vector3(0.0, 1.0, 0.7).normalized(),
			rng.randf_range(0.045, 0.08), 0.003, HAIR, HAIR.darkened(0.25))
	# A few on the fixed finger too.
	hairs_on_path(part, fixed_path, [0.15, 0.35, 0.55])

func finger_extras(part: Sculpt.Part) -> void:
	finger(part, movable_path, 1.0)
	# The hinge: a rounded knob at the movable finger's root, where it turns on the hand.
	var knob := Sculpt.spline(PackedVector3Array([hinge - chela_xf.basis.z * 0.02, hinge + chela_xf.basis.z * 0.035]), 0.005)
	var kr := PackedFloat32Array()
	var kc := PackedColorArray()
	for i in knob.size():
		var t := float(i) / float(knob.size() - 1)
		kr.append(lerpf(0.04, 0.034, t) * (1.0 + 0.15 * sin(PI * t)))
		kc.append(STRAW_DARK.lerp(FINGER, t))
	Sculpt.tube(part, GLOSS, knob, kr, kc, 10, occluder, REACH)
	hairs_on_path(part, movable_path, [0.2, 0.45, 0.65])

func hairs_on_path(part: Sculpt.Part, path: PackedVector3Array, at: Array) -> void:
	for f: float in at:
		var i := int(f * float(path.size() - 1))
		var dir := (path[mini(i + 1, path.size() - 1)] - path[i]).normalized()
		var out := (chela_xf.basis.y + dir * 0.6).normalized()
		var base := path[i] + chela_xf.basis.y * 0.02
		Sculpt.spine(part, CUTICLE, base, base + out * 0.06, 0.0028, HAIR, HAIR.darkened(0.25), occluder, REACH, 3)

# ---------- Walking legs ----------
# Each of the femur and tibia is sculpted: a segment pressed flat from side to side (taller than it is wide), swelling a
# little in the middle, with a ridge of granules along its top, a knuckle at its root, darker toward each joint, and a
# few long pale bristles. The tarsus is a slim jointed tube, darkening to amber, with spurs and a pair of claws.

func leg_frame(a: Vector3, b: Vector3) -> Transform3D:
	return Sculpt.frame(a, b - a, Vector3.UP)

func leg_seg_field(p: Vector3, a: Vector3, b: Vector3, r0: float, r1: float) -> float:
	var xf := leg_frame(a, b)
	var q := xf.affine_inverse() * p
	var l := a.distance_to(b)
	var t := clampf(q.z / l, 0.0, 1.0)
	var r := lerpf(r0, r1, t) * (1.0 + 0.14 * sin(PI * t))
	var d := ellipse(Vector2(q.x, q.y), Vector2(r * 0.74, r))
	d = Sculpt.smax(d, -q.z - r * 0.2, r * 0.6)
	d = Sculpt.smax(d, q.z - l - r * 0.15, r * 0.6)
	d = Sculpt.smin(d, Sculpt.sphere(q, Vector3.ZERO, r0 * 0.98), r0 * 0.4)                 # the knuckle at its root
	var span := smoothstep(0.1, 0.2, t) * (1.0 - smoothstep(0.85, 0.95, t))
	var bead := 0.55 + 0.45 * pow(absf(sin(q.z * 150.0)), 2.0)
	d -= 0.0045 * bead * exp(-pow(q.x / (r * 0.22), 2.0)) * smoothstep(r * 0.5, r * 0.95, q.y) * span   # the top ridge
	d -= 0.003 * bead * exp(-pow((q.y + r * 0.2) / (r * 0.2), 2.0)) * smoothstep(r * 0.5, r * 0.72, absf(q.x)) * span
	d -= 0.0012 * smoothstep(0.35, 0.8, noise.get_noise_3dv(p * 140.0))
	return d * 0.9

func leg_seg_look(p: Vector3, n: Vector3, a: Vector3, b: Vector3, tip_dark: float) -> Array:
	var xf := leg_frame(a, b)
	var q := xf.affine_inverse() * p
	var t := clampf(q.z / a.distance_to(b), 0.0, 1.0)
	var c := LEG.lerp(LEG_DARK, maxf(1.0 - smoothstep(0.0, 0.16, t), smoothstep(0.78, 1.0, t)))   # dark rings at each joint
	c = c.lerp(LEG_DARK, tip_dark * smoothstep(0.4, 1.0, t))
	c = c.lerp(KEEL, 0.35 * smoothstep(0.6, 0.95, n.dot(xf.basis.y)))
	return [dusty(c, p, n), CUTICLE]

func leg_specs(list: Array, key: String) -> void:
	var leg: Dictionary = legs[key]
	var hip: Vector3 = leg["hip"]
	var knee: Vector3 = leg["knee"]
	var ankle: Vector3 = leg["ankle"]
	var r: float = leg["radius"]
	list.append({"name": key + "_femur", "pivot": hip, "parent": "", "pair": true,
		"field": leg_seg_field.bind(hip, knee, r * 1.05, r * 0.9), "look": leg_seg_look.bind(hip, knee, 0.0),
		"box": box_of([hip, knee], r * 1.6 + 0.02), "h": 0.0065, "extras": leg_hairs.bind(hip, knee, r * 1.05, r * 0.9, 4)})
	list.append({"name": key + "_tibia", "pivot": knee, "parent": "", "pair": true,
		"field": leg_seg_field.bind(knee, ankle, r * 0.9, r * 0.66), "look": leg_seg_look.bind(knee, ankle, 0.35),
		"box": box_of([knee, ankle], r * 1.5 + 0.02), "h": 0.006,
		"extras": func(part: Sculpt.Part) -> void:
			leg_hairs(part, knee, ankle, r * 0.9, r * 0.66, 5)
			leg_spurs(part, knee, ankle, r * 0.66)})
	list.append({"name": key + "_tarsus", "pivot": ankle, "parent": "", "pair": true, "extras": leg_tarsus.bind(key)})

# Long pale bristles standing out from a leg segment, leaning toward its tip, on its top and outer side.
func leg_hairs(part: Sculpt.Part, a: Vector3, b: Vector3, r0: float, r1: float, count: int) -> void:
	var xf := leg_frame(a, b)
	var l := a.distance_to(b)
	var field := leg_seg_field.bind(a, b, r0, r1)
	for k in count:
		var z := l * (0.2 + 0.65 * float(k) / float(maxi(count - 1, 1)))
		var side := -1.0 if k % 2 == 0 else 1.0
		add_spine(part, xf, field, Vector3(side * r0 * 0.3, 0.0, z), Vector3(side * 0.45, 1.0, 0.9).normalized(),
			0.05 + 0.015 * float(k % 3), 0.0032, HAIR, HAIR.darkened(0.2))
		add_spine(part, xf, field, Vector3(side * r0 * 0.2, 0.0, z + l * 0.06), Vector3(side * 0.3, -1.0, 0.8).normalized(),
			0.035, 0.0028, HAIR, HAIR.darkened(0.2))

# Two spurs at the end of the tibia, pointing on along the leg.
func leg_spurs(part: Sculpt.Part, a: Vector3, b: Vector3, r: float) -> void:
	var dir := (b - a).normalized()
	for s: float in [-1.0, 1.0]:
		var side := dir.cross(Vector3.UP).normalized() * s
		var at := b - dir * 0.015 + side * r * 0.45 + Vector3.DOWN * r * 0.35
		Sculpt.spine(part, GLOSS, at, at + (dir + Vector3.DOWN * 0.5 + side * 0.25).normalized() * 0.045, 0.007, LEG_DARK,
			FINGER, occluder, REACH, 5)

func leg_tarsus(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var ankle: Vector3 = leg["ankle"]
	var foot: Vector3 = leg["foot"]
	var r: float = leg["radius"]
	var tip := beaded(part, PackedVector3Array([ankle, ankle.lerp(foot, 0.5) + Vector3(0.0, 0.004, 0.0), foot]), r * 0.55, 3,
		LEG_DARK, TARSUS, 0.72)
	claws(part, tip, (foot - ankle).normalized() + Vector3(0.0, -0.5, 0.0), 0.04, TARSUS, STING)
	# Short stiff bristles under the tarsus, as a scorpion has for gripping.
	var dir := (foot - ankle).normalized()
	for k in 4:
		var at := ankle.lerp(foot, 0.2 + 0.2 * float(k)) + Vector3.DOWN * r * 0.4
		Sculpt.spine(part, CUTICLE, at, at + (dir * 0.6 + Vector3.DOWN).normalized() * 0.022, 0.0025, HAIR, HAIR.darkened(0.3),
			occluder, REACH, 3)
