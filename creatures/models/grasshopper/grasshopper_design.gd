extends "res://creatures/models/sculpt/insect_design.gd"

# The grasshopper of the plains: a differential grasshopper (Melanoplus differentialis), sculpted from distance fields
# from photographs. orchid_mantis/bake.gd bakes it ("-- grasshopper") into grasshopper.scn, which grasshopper_model.gd
# loads in play, so none of this runs in play. Change it, then bake again.
#   head      tall and rounded, the face nearly upright, full cheeks: big oval compound eyes, grey and speckled, high on the
#             sides, a ridge (the frontal costa) down the middle of the face with a simple eye in it and one above each
#             antenna, thread-like ochre antennae, the clypeus and lip at the bottom with the dark edges of the jaws
#             showing beneath, and short palps curling back under the mouth
#   pronotum  the saddle-shaped shield over the thorax: a rounded top with a low keel down its middle, sides that hang down
#             like flaps with broadly rounded back corners, and three grooves across its front half that run down the
#             flaps as bold black brush strokes leaning forward; its back third is finely pitted
#   thorax    under the shield: a spine between the front legs (it is a spur-throated grasshopper), and behind it, below
#             the wings, the plates the legs and wings work from, their seams edged in black
#   wings     two narrow, leathery forewings folded along the back past the tip of the abdomen, smoky brown, with a fine
#             net of darker veins
#   abdomen   ringed and tapering, yellow underneath with black flecks along its sides, an eardrum (tympanum) on its
#             first ring, and the short valves of the female's egg-laying tip
#   legs      four slender walking legs with padded feet, and two jumping legs: a huge thigh with the herringbone ridges of
#             its muscle picked out in black and a black knee, folded tight against a spiny yellow shin
# Model space: faces -Z, up +Y, feet on y = 0, about 2.6 units from the face to the wing tips: its size in play. Parts on
# both sides are sculpted on the right (+X) and mirrored.

const Rig := preload("res://creatures/models/sculpt/sculpt_rig.gd")

# Colours, sRGB: khaki olive, yellow beneath, marked in black.
const OLIVE := Color(0.52, 0.5, 0.27)
const OLIVE_DARK := Color(0.34, 0.32, 0.16)
const STRAW := Color(0.76, 0.69, 0.41)      # the pale lower face, cheeks and edges
const YELLOW := Color(0.85, 0.73, 0.32)     # the underside
const BLACK := Color(0.07, 0.06, 0.045)
const WING := Color(0.45, 0.39, 0.28)
const WING_PALE := Color(0.6, 0.54, 0.41)
const VEIN := Color(0.28, 0.22, 0.15)
const EYE_COL := Color(0.47, 0.44, 0.37)
const ANTENNA := Color(0.62, 0.47, 0.27)
const SHIN := Color(0.8, 0.7, 0.36)
const JAW := Color(0.36, 0.27, 0.15)
const OCELLUS := Color(0.92, 0.88, 0.66)
const PAD := Color(0.84, 0.77, 0.56)

# Head.
const HEAD_C := Vector3(0.0, 0.78, -0.77)
const HEAD_R := Vector3(0.164, 0.235, 0.165)
const NECK := Vector3(0.0, 0.76, -0.62)         # where the head turns
const FACE_SLOPE := 0.12                         # the face leans back a little toward the mouth
const EYE_C := Vector3(0.117, 0.865, -0.805)
const EYE_R := Vector3(0.05, 0.104, 0.074)
const EYE_TILT := -0.15                          # the eyes' tops lean forward
# Pronotum: front and back edges on the midline; how thick its shell is; the rounding of its shoulders.
const PRO_Z := Vector2(-0.645, -0.06)
const PRO_T := 0.024
const PRO_ROUND := 0.14
const SULCI := [-0.56, -0.45, -0.33]   # where the grooves cross the top; down the flaps they lean forward
# Abdomen: from just behind the thorax to its tip; ten rings.
const ABD_Z := Vector2(0.06, 1.32)
const RINGS := 10
# Forewings: their base under the back of the pronotum, their tip past the abdomen; their thickness and how far they
# stand off what they cover.
const WING_FROM := -0.2
const WING_TO := 1.58
const WING_T := 0.0105
const WING_GAP := 0.014
const WING_TIP := 0.86      # how far along they start rounding off to the tip
const WING_BASE := 0.05
# Walking legs: hip, resting foot tip, femur, tibia and tarsus lengths, femur radius.
const WALK_LEGS := {
	"front": [Vector3(0.075, 0.46, -0.47), Vector3(0.26, 0.0, -0.78), 0.29, 0.27, 0.17, 0.032],
	"mid": [Vector3(0.1, 0.44, -0.2), Vector3(0.37, 0.0, -0.28), 0.32, 0.32, 0.18, 0.034],
}
const GAIT_PHASE := {"front_R": 0.0, "mid_L": 0.0, "front_L": 0.5, "mid_R": 0.5}
# The jumping leg, folded: hip, knee (near the tail, up beside the wings), ankle (the shin folded tight under the
# thigh) and the tip of the foot lying back along the ground.
const HIP := Vector3(0.165, 0.46, 0.04)
const KNEE := Vector3(0.29, 0.92, 1.13)
const ANKLE := Vector3(0.31, 0.075, 0.45)
const TOE := Vector3(0.325, 0.012, 0.68)
const CHEVRONS := 13.0      # herringbone ridges along the thigh

var eye_basis: Basis
var socket := Vector3.ZERO
var socket_n := Vector3.FORWARD
var ocelli: Array[Vector4] = []
var femur_xf: Transform3D
var femur_inv: Transform3D
var femur_len := 0.0
var tibia_xf: Transform3D
var tibia_inv: Transform3D
var tibia_len := 0.0
var tarsus_xf: Transform3D
var tarsus_inv: Transform3D
var tarsus_len := 0.0
var spine_dir := Vector2.UP      # which way, across the shin, its spines stand: toward the thigh it folds against
var tent_z := PackedFloat32Array()
var tent := PackedVector3Array()   # at each station: the middle of what the wings cover (height), its half-width, half-height
var abd_t := PackedFloat32Array()
var abd := PackedVector3Array()    # along the abdomen: half-width, top, bottom
var femur_t := PackedFloat32Array()
var femur := PackedVector3Array()  # along the thigh: half-height, half-width, how far its middle sits below the axis
var legs := {}

func _init() -> void:
	eye_basis = Basis(Vector3.RIGHT, -EYE_TILT)
	femur_xf = Sculpt.frame(HIP, KNEE - HIP, Vector3.UP)
	femur_inv = femur_xf.affine_inverse()
	femur_len = HIP.distance_to(KNEE)
	tibia_xf = Sculpt.frame(KNEE, ANKLE - KNEE, Vector3.UP)
	tibia_inv = tibia_xf.affine_inverse()
	tibia_len = KNEE.distance_to(ANKLE)
	tarsus_xf = Sculpt.frame(ANKLE, TOE - ANKLE, Vector3.UP)
	tarsus_inv = tarsus_xf.affine_inverse()
	tarsus_len = ANKLE.distance_to(TOE)
	var toward := tibia_inv.basis * (HIP - KNEE).normalized()
	spine_dir = Vector2(toward.x, toward.y).normalized()
	for s: Array in [[0.0, Vector3(0.14, 0.8, 0.41)], [0.15, Vector3(0.155, 0.8, 0.41)], [0.45, Vector3(0.145, 0.77, 0.43)],
			[0.75, Vector3(0.115, 0.73, 0.47)], [0.93, Vector3(0.088, 0.7, 0.52)], [1.0, Vector3(0.066, 0.68, 0.56)]]:
		abd_t.append(s[0])
		abd.append(s[1])
	for s: Array in [[0.0, Vector3(0.072, 0.032, 0.0)], [0.08, Vector3(0.112, 0.05, -0.012)], [0.25, Vector3(0.13, 0.058, -0.02)],
			[0.5, Vector3(0.106, 0.05, -0.014)], [0.75, Vector3(0.077, 0.038, -0.008)], [0.9, Vector3(0.058, 0.031, -0.004)],
			[1.0, Vector3(0.05, 0.028, 0.0)]]:
		femur_t.append(s[0])
		femur.append(s[1])
	for s: Array in [[-0.22, Vector3(0.66, 0.15, 0.25)], [0.0, Vector3(0.63, 0.165, 0.215)], [0.2, Vector3(0.615, 0.16, 0.19)],
			[0.6, Vector3(0.605, 0.147, 0.152)], [1.0, Vector3(0.6, 0.116, 0.122)], [1.3, Vector3(0.6, 0.076, 0.088)],
			[1.45, Vector3(0.6, 0.048, 0.072)], [1.6, Vector3(0.6, 0.02, 0.052)]]:
		tent_z.append(s[0])
		tent.append(s[1])
	for key: String in WALK_LEGS:
		var def: Array = WALK_LEGS[key]
		var joints := Rig.solve_joints(def[0], def[1], def[2], def[3], def[4], 0.22, 0.35)
		legs[key] = {"hip": def[0], "foot": def[1], "knee": joints[0], "ankle": joints[1], "l1": def[2], "l2": def[3],
			"l3": def[4], "radius": def[5]}
	# The antennae's sockets and the simple eyes sit on the face as sculpted.
	socket = snap(Vector3(0.056, 0.835, -0.95))
	socket_n = Sculpt.gradient(head_capsule, socket, 0.002).normalized()
	for o: Vector4 in [Vector4(0.0, 0.72, -0.95, 0.013), Vector4(0.072, 0.925, -0.92, 0.011)]:
		var on := snap(Vector3(o.x, o.y, o.z))
		ocelli.append(Vector4(on.x, on.y, on.z, o.w))
	for spec: Dictionary in specs():
		if spec.has("field"):
			add_occluder(spec["box"], spec["field"], spec.get("pair", false))

# The nearest point on the head capsule to p.
func snap(p: Vector3) -> Vector3:
	var q := p
	for i in 12:
		var g := Sculpt.gradient(head_capsule, q, 0.002)
		var gl2 := g.length_squared()
		if gl2 < 1e-12:
			break
		q -= g * (head_capsule(q) / gl2)
	return q

# ---------- The parts ----------

func specs() -> Array:
	var list := []
	list.append({"name": "head", "pivot": NECK, "parent": "", "field": head_field, "look": head_look,
		"box": AABB(Vector3(-0.22, 0.4, -1.0), Vector3(0.44, 0.66, 0.46)), "h": 0.0048, "extras": head_extras})
	list.append({"name": "pronotum", "pivot": Vector3.ZERO, "parent": "", "field": pro_field, "look": pro_look,
		"box": AABB(Vector3(-0.28, 0.52, -0.7), Vector3(0.56, 0.54, 0.76)), "h": 0.0055})
	list.append({"name": "thorax", "pivot": Vector3.ZERO, "parent": "", "field": thorax_field, "look": thorax_look,
		"box": AABB(Vector3(-0.23, 0.34, -0.7), Vector3(0.46, 0.54, 0.96)), "h": 0.0085})
	list.append({"name": "abdomen", "pivot": Vector3(0.0, 0.6, ABD_Z.x), "parent": "", "field": abdomen_field,
		"look": abdomen_look, "box": AABB(Vector3(-0.2, 0.36, 0.0), Vector3(0.4, 0.5, 1.37)), "h": 0.0078,
		"extras": abdomen_extras})
	list.append({"name": "wings", "pivot": Vector3.ZERO, "parent": "", "field": wing_field, "look": wing_look,
		"box": AABB(Vector3(-0.22, 0.5, WING_FROM - 0.03), Vector3(0.44, 0.48, WING_TO - WING_FROM + 0.06)), "h": 0.0068})
	for key: String in ["front", "mid"]:
		var leg: Dictionary = legs[key]
		list.append({"name": key + "_femur", "pivot": leg["hip"], "parent": "", "pair": true, "extras": walk_femur.bind(key)})
		list.append({"name": key + "_tibia", "pivot": leg["knee"], "parent": "", "pair": true, "extras": walk_tibia.bind(key)})
		list.append({"name": key + "_tarsus", "pivot": leg["ankle"], "parent": "", "pair": true, "extras": walk_tarsus.bind(key)})
	list.append({"name": "hind_femur", "pivot": HIP, "parent": "", "pair": true, "field": femur_field, "look": femur_look,
		"box": box_of([HIP, KNEE], 0.16), "h": 0.0056})
	list.append({"name": "hind_tibia", "pivot": KNEE, "parent": "hind_femur", "pair": true, "field": tibia_field,
		"look": tibia_look, "box": box_of([KNEE, ANKLE], 0.06), "h": 0.004, "extras": tibia_extras})
	list.append({"name": "hind_tarsus", "pivot": ANKLE, "parent": "hind_tibia", "pair": true, "field": tarsus_field,
		"look": tarsus_look, "box": box_of([ANKLE, TOE], 0.05), "h": 0.0033, "extras": tarsus_extras})
	return list

# How the grasshopper's materials differ from the defaults: a dry, matte shell that light passes through yellow-green,
# no pearl, and the dark spot in each eye that follows you.
func look() -> Dictionary:
	return {
		"cuticle": {"transmit_color": Color(0.78, 0.74, 0.4), "pearl": 0.0, "sheen": 0.06, "inner_light": 0.03,
			"sss_strength": 0.25, "transmit_boost": 0.15, "roughness": 0.64, "clearcoat_amount": 0.1, "micro_scale": 7.0},
		"eye": {"pupil_color": Color(0.25, 0.22, 0.17), "stripe": 0.0, "pupil_edge": 0.988},
	}

# What the walking legs need in play: where each hip is, where its foot rests, its lengths and its step in the gait.
func leg_meta() -> Array:
	var out := []
	for key: String in ["front", "mid"]:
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

# ---------- Head ----------

func head_capsule(q: Vector3) -> float:
	var d := Sculpt.ellipsoid(q - HEAD_C, HEAD_R)
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.62, -0.79), Vector3(0.112, 0.12, 0.13)), 0.06)      # the cheeks
	# The face: nearly flat, leaning back a little toward the mouth.
	var face := (HEAD_C.z - HEAD_R.z * 0.86 - (q.y - HEAD_C.y) * FACE_SLOPE) - q.z
	d = Sculpt.smax(d, face, 0.09)
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.965, -0.855), Vector3(0.06, 0.04, 0.05)), 0.04)      # fastigium
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.567, -0.888), Vector3(0.09, 0.05, 0.034)), 0.03)     # clypeus
	return d

func labrum_d(q: Vector3) -> float:
	var d := Sculpt.ellipsoid(q - Vector3(0.0, 0.5, -0.9), Vector3(0.085, 0.06, 0.03))
	return Sculpt.smax(d, -Sculpt.ellipsoid(q - Vector3(0.0, 0.445, -0.905), Vector3(0.012, 0.02, 0.05)), 0.01)   # its notch

# The jaws, under the cheeks and behind the lip: only their lower edges show.
func jaw_d(q: Vector3) -> float:
	return Sculpt.ellipsoid(q - Vector3(0.055, 0.53, -0.865), Vector3(0.038, 0.045, 0.042))

func eye_d(q: Vector3) -> float:
	return Sculpt.ellipsoid(eye_basis * (q - EYE_C), EYE_R)

func ocelli_d(q: Vector3) -> float:
	var d := 1e6
	for o: Vector4 in ocelli:
		d = minf(d, Sculpt.sphere(q, Vector3(o.x, o.y, o.z), o.w))
	return d

# The face's ridges: the frontal costa down the middle (grooved between the antennae), a faint ridge from under each
# antenna to the corner of the clypeus, and the groove down from each eye.
func face_d(q: Vector3, d: float) -> float:
	var costa := Sculpt.capsule(q, Vector3(0.0, 0.94, -0.9), Vector3(0.0, 0.62, -0.893), 0.021)
	d = Sculpt.smin(d, costa, 0.016)
	d = Sculpt.smax(d, -Sculpt.capsule(q, Vector3(0.0, 0.88, -0.928), Vector3(0.0, 0.76, -0.926), 0.007), 0.006)
	d = Sculpt.smin(d, Sculpt.capsule(q, Vector3(0.062, 0.79, -0.905), Vector3(0.09, 0.6, -0.875), 0.008), 0.012)
	return Sculpt.smax(d, -Sculpt.capsule(q, Vector3(0.136, 0.75, -0.825), Vector3(0.118, 0.585, -0.85), 0.009), 0.008)

func socket_ring(q: Vector3) -> float:
	var rel := q - socket
	var along_n := rel.dot(socket_n)
	var flat := (rel - socket_n * along_n).length()
	return Vector2(flat - 0.022, along_n).length() - 0.007

func head_field(p: Vector3) -> float:
	var q := Vector3(absf(p.x), p.y, p.z)
	var d := face_d(q, head_capsule(q))
	d = Sculpt.smin(d, labrum_d(q), 0.02)
	d = Sculpt.smin(d, jaw_d(q), 0.025)
	d = Sculpt.smin(d, socket_ring(q), 0.008)
	d = Sculpt.smax(d, -Sculpt.sphere(q, socket + socket_n * 0.006, 0.014), 0.006)
	d = Sculpt.smin(d, eye_d(q), 0.014)
	return minf(d, ocelli_d(q))

func head_look(p: Vector3, n: Vector3) -> Array:
	var q := Vector3(absf(p.x), p.y, p.z)
	if ocelli_d(q) < 0.002:
		return [OCELLUS, GLOSS]
	var cap := head_capsule(q)
	if eye_d(q) <= cap + 0.002:
		# Grey-brown, speckled, with fine darker bands across it, darker toward the bottom.
		var e := eye_basis * (q - EYE_C)
		var ce := EYE_COL.darkened(0.22 * smoothstep(0.2, -0.9, e.y / EYE_R.y))
		ce = ce.darkened(0.1 * pow(absf(sin(e.y * 70.0)), 8.0))
		ce = ce.darkened(0.25 * smoothstep(0.3, 0.7, noise.get_noise_3dv(q * 60.0)))
		return [ce, EYE]
	if jaw_d(q) <= minf(cap, labrum_d(q)) + 0.003 and q.y < 0.57:
		return [JAW.lerp(BLACK, smoothstep(0.52, 0.475, q.y) * 0.9), GLOSS]
	var c := OLIVE
	var low := smoothstep(0.74, 0.6, q.y)
	c = c.lerp(STRAW, low * 0.75)                                                        # the pale lower face and cheeks
	c = c.lerp(OLIVE_DARK, (1.0 - smoothstep(0.012, 0.026, q.x)) * smoothstep(0.6, 0.66, q.y) * 0.45)   # the costa
	c = c.lerp(STRAW.lightened(0.1), (1.0 - smoothstep(0.5, 0.6, q.y)) * 0.7)            # clypeus and lip
	c = c.lerp(OLIVE_DARK, smoothstep(0.9, 1.0, q.y) * 0.35)                            # the crown a little darker
	c = c.darkened(0.25 * (1.0 - smoothstep(0.004, 0.012, absf(socket_ring(q)))))         # the antennal sockets' rings
	return [shade(c, p, 0.06), CUTICLE]

func head_extras(part: Sculpt.Part) -> void:
	for side: float in [1.0, -1.0]:
		var s := Vector3(socket.x * side, socket.y, socket.z)
		# The antenna: a stout scape and pedicel, then about twenty short segments, about as long as the head and
		# pronotum together, arching forward, up and out.
		var controls := PackedVector3Array([s + Vector3(0.0, 0.0, 0.004), s + Vector3(0.008 * side, 0.012, -0.04),
			s + Vector3(0.05 * side, 0.1, -0.19), s + Vector3(0.14 * side, 0.24, -0.38), s + Vector3(0.24 * side, 0.33, -0.56),
			s + Vector3(0.33 * side, 0.37, -0.74)])
		var path := Sculpt.spline(controls, 0.006)
		var lengths := along(path)
		var total := lengths[lengths.size() - 1]
		var radii := PackedFloat32Array()
		var colors := PackedColorArray()
		for i in path.size():
			var l := lengths[i]
			if l < 0.035:
				radii.append(0.022)
				colors.append(OLIVE)
			elif l < 0.06:
				radii.append(0.018)
				colors.append(OLIVE.lerp(ANTENNA, 0.5))
			else:
				var t := (l - 0.06) / (total - 0.06)
				var bead := 0.88 + 0.16 * sin(PI * fposmod(t * 22.0, 1.0))
				radii.append(lerpf(0.013, 0.008, t) * bead)
				colors.append(ANTENNA.darkened(0.3 * smoothstep(0.75, 1.0, t)))
		radii[radii.size() - 1] = 0.006
		Sculpt.tube(part, CUTICLE, path, radii, colors, 7, occluder, REACH)
		# The palps: the maxillary palp and the shorter labial palp, curving back under the mouth.
		var max_root := Vector3(0.078 * side, 0.5, -0.845)
		beaded(part, PackedVector3Array([max_root, max_root + Vector3(0.016 * side, -0.045, -0.022),
			max_root + Vector3(0.024 * side, -0.095, -0.012), max_root + Vector3(0.026 * side, -0.125, 0.02)]), 0.012, 5,
			STRAW, OLIVE_DARK, 0.75)
		var lab_root := Vector3(0.034 * side, 0.46, -0.84)
		beaded(part, PackedVector3Array([lab_root, lab_root + Vector3(0.01 * side, -0.035, -0.012),
			lab_root + Vector3(0.014 * side, -0.07, 0.005)]), 0.01, 3, STRAW, OLIVE_DARK, 0.75)

# ---------- Pronotum: the saddle over the thorax ----------

# Across the shield at z: its half-width, the height of its top, and where its side flaps end below.
func pro_section(z: float) -> Vector3:
	var t := clampf((z - PRO_Z.x) / (PRO_Z.y - PRO_Z.x), 0.0, 1.0)
	return Vector3(lerpf(0.188, 0.232, smoothstep(0.0, 0.9, t)), lerpf(0.988, 1.018, t), lerpf(0.64, 0.565, t))

# Where a groove that crosses the top at zs runs at height y: down the flaps it leans forward.
func sulcus(zs: float, y: float) -> float:
	return zs - 0.18 * maxf(0.0, 0.95 - y)

# The shield's outer surface, before it is hollowed and trimmed: a flat top, rounded shoulders, sides hanging straight
# down and flaring a little at the bottom, a keel along the top and the grooves across it.
func pro_outer(p: Vector3) -> float:
	var s := pro_section(p.z)
	var ax := absf(p.x)
	var half := s.x + 0.05 * maxf(0.0, 0.78 - p.y)
	var top := s.y - 0.12 * ax * ax
	var q := Vector2(ax - (half - PRO_ROUND), p.y - (top - PRO_ROUND))
	var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - PRO_ROUND
	d -= 0.007 * exp(-pow(p.x / 0.011, 2.0)) * smoothstep(top - 0.06, top - 0.01, p.y)
	for zs: float in SULCI:
		d += 0.0065 * exp(-pow((p.z - sulcus(zs, p.y)) / 0.009, 2.0))
	return d

func pro_field(p: Vector3) -> float:
	var outer := pro_outer(p)
	var d := absf(outer + PRO_T * 0.5) - PRO_T * 0.5
	var s := pro_section(p.z)
	var ax := absf(p.x)
	var t := clampf((p.z - PRO_Z.x) / (PRO_Z.y - PRO_Z.x), 0.0, 1.0)
	# The flaps' lower edge, and the back edge: rounded over the wings and sloping steeply forward down the flaps. Where
	# they meet, the flap's corner is broadly rounded.
	var below := (s.z - 0.012 * sin(PI * t)) - p.y
	var behind := p.z - (PRO_Z.y - 1.3 * ax * ax - 0.4 * maxf(0.0, 0.9 - p.y))
	var r := 0.07
	var outline := Vector2(maxf(below + r, 0.0), maxf(behind + r, 0.0)).length() + minf(maxf(below, behind) + r, 0.0) - r
	d = Sculpt.smax(d, outline, 0.012)
	var front := PRO_Z.x + 0.05 * smoothstep(0.86, 0.66, p.y)
	return Sculpt.smax(d, front - p.z, 0.012)

func pro_look(p: Vector3, _n: Vector3) -> Array:
	var outer := pro_outer(p)
	if outer < -PRO_T * 0.5:
		return [shade(OLIVE_DARK, p, 0.05), CUTICLE]      # the inside of the shield
	var s := pro_section(p.z)
	var c := OLIVE
	var side := 1.0 - smoothstep(0.86, 0.93, p.y)
	c = c.lerp(OLIVE.darkened(0.12), 1.0 - side)                                     # the top a little darker
	c = c.lerp(STRAW, (1.0 - smoothstep(s.z + 0.015, s.z + 0.04, p.y)) * 0.8)        # the pale lower edge of the flaps
	# The grooves on the front half: bold black brush strokes leaning forward down the flaps, heaviest high up, wavering
	# and tapering out two thirds of the way down; dark lines across the top.
	for i in SULCI.size():
		var zs: float = SULCI[i]
		var bend := sulcus(zs, p.y) + 0.007 * sin(p.y * 38.0 + zs * 17.0)
		var width := 0.003 + 0.009 * smoothstep(0.64, 0.84, p.y) + 0.003 * noise.get_noise_2d(p.y * 24.0, zs * 50.0)
		var line := 1.0 - smoothstep(width, width + 0.005, absf(p.z - bend))
		if side > 0.5:
			c = c.lerp(BLACK, line * 0.9 * smoothstep(0.62 + 0.025 * float(i), 0.7 + 0.025 * float(i), p.y))
		else:
			c = c.lerp(OLIVE_DARK, line * 0.5)
	# The back third is finely pitted.
	c = c.darkened(0.16 * smoothstep(0.35, 0.7, noise.get_noise_3dv(p * 90.0)) * smoothstep(-0.32, -0.26, p.z))
	return [shade(c, p, 0.05), CUTICLE]

# ---------- Thorax: under the shield, and below the wings behind it ----------

func thorax_field(p: Vector3) -> float:
	var q := Vector3(absf(p.x), p.y, p.z)
	var d := Sculpt.ellipsoid(q - Vector3(0.0, 0.64, -0.36), Vector3(0.15, 0.2, 0.3))
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.62, -0.03), Vector3(0.165, 0.22, 0.21)), 0.08)
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.0, 0.47, -0.43), Vector3(0.0, 0.385, -0.45), 0.028, 0.006), 0.02)
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.075, 0.47, -0.47), Vector3(0.045, 0.05, 0.05)), 0.03)
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.1, 0.455, -0.2), Vector3(0.05, 0.055, 0.055)), 0.03)
	d = Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.13, 0.47, 0.04), Vector3(0.06, 0.065, 0.07)), 0.03)
	return d + 0.004 * seams(q)

# The seams between the plates on the side of the thorax, behind the shield, leaning forward as they go down: 1 on a seam.
func seams(q: Vector3) -> float:
	var s1 := absf(q.z - (-0.16 - (0.75 - q.y) * 0.12))
	var s2 := absf(q.z - (-0.04 - (0.75 - q.y) * 0.12))
	return (1.0 - smoothstep(0.008, 0.017, minf(s1, s2))) * smoothstep(0.1, 0.14, q.x) * smoothstep(0.46, 0.5, q.y)

func thorax_look(p: Vector3, n: Vector3) -> Array:
	var q := Vector3(absf(p.x), p.y, p.z)
	var c := OLIVE.lerp(STRAW, smoothstep(0.7, 0.5, q.y) * 0.6)
	c = c.lerp(BLACK, seams(q) * 0.9)
	c = c.lerp(YELLOW, smoothstep(0.2, -0.7, n.y) * 0.8)                     # the yellow underside
	return [shade(c, p, 0.05), CUTICLE]

# ---------- Abdomen ----------

func abdomen_field(p: Vector3) -> float:
	var t := (p.z - ABD_Z.x) / (ABD_Z.y - ABD_Z.x)
	var s := through(clampf(t, 0.0, 1.0), abd_t, abd)
	var yc := (s.y + s.z) * 0.5
	var b := (s.y - s.z) * 0.5
	var ring := pow(absf(cos(PI * clampf(t, 0.0, 1.0) * float(RINGS))), 18.0)
	var d := ellipse(Vector2(p.x, p.y - yc), Vector2(s.x, b) * (1.0 - 0.025 * ring))
	var length := ABD_Z.y - ABD_Z.x
	d = Sculpt.smax(d, -t * length - 0.05, 0.06)
	d = Sculpt.smax(d, (t - 1.0) * length, 0.05)
	# The eardrum: a shallow oval pit on the side of the first ring.
	return Sculpt.smax(d, -Sculpt.ellipsoid(Vector3(absf(p.x), p.y, p.z) - Vector3(0.162, 0.66, 0.15), Vector3(0.03, 0.045, 0.034)), 0.012)

func abdomen_look(p: Vector3, _n: Vector3) -> Array:
	var t := clampf((p.z - ABD_Z.x) / (ABD_Z.y - ABD_Z.x), 0.0, 1.0)
	var s := through(t, abd_t, abd)
	var v := (p.y - (s.y + s.z) * 0.5) / ((s.y - s.z) * 0.5)    # -1 underneath to 1 on top
	var c := OLIVE.lerp(YELLOW, smoothstep(0.1, -0.5, v))
	var seg := fposmod(t * float(RINGS), 1.0)
	c = c.darkened(0.3 * (1.0 - smoothstep(0.0, 0.06, minf(seg, 1.0 - seg))))       # the joins between the rings
	# A row of black flecks along each side, one to a ring.
	var fleck := (1.0 - smoothstep(0.08, 0.13, absf(seg - 0.35))) * (1.0 - smoothstep(0.08, 0.16, absf(v - 0.15)))
	c = c.lerp(BLACK, fleck * 0.85 * smoothstep(0.1, 0.2, t))
	var drum := Vector3(absf(p.x), p.y, p.z) - Vector3(0.162, 0.66, 0.15)
	c = c.lerp(STRAW.lightened(0.2), 1.0 - smoothstep(0.9, 1.3, Vector3(drum.x / 0.03, drum.y / 0.045, drum.z / 0.034).length()))
	return [shade(c, p, 0.05), CUTICLE]

func abdomen_extras(part: Sculpt.Part) -> void:
	# The egg-laying valves at the tip, a short upper pair curving up and a lower pair curving down, dark at their points,
	# and the little cerci above them.
	for side: float in [1.0, -1.0]:
		for up: float in [1.0, -1.0]:
			var base := Vector3(0.018 * side, 0.62 + 0.035 * up, ABD_Z.y - 0.02)
			var path := Sculpt.spline(PackedVector3Array([base, base + Vector3(0.006 * side, 0.012 * up, 0.05),
				base + Vector3(0.008 * side, 0.04 * up, 0.085)]), 0.006)
			var radii := PackedFloat32Array()
			var colors := PackedColorArray()
			for i in path.size():
				var t := float(i) / float(path.size() - 1)
				radii.append(lerpf(0.017, 0.0, t))
				colors.append(STRAW.lerp(BLACK, smoothstep(0.5, 1.0, t)))
			Sculpt.tube(part, GLOSS, path, radii, colors, 7, occluder, REACH)
		Sculpt.spine(part, CUTICLE, Vector3(0.04 * side, 0.67, ABD_Z.y - 0.05), Vector3(0.07 * side, 0.69, ABD_Z.y + 0.01),
			0.012, OLIVE, OLIVE_DARK, occluder, REACH, 6)

# ---------- The forewings, folded along the back ----------

func tent_at(z: float) -> Vector3:
	return through(z, tent_z, tent)

# Where p lies on the folded wings: how far round from the top of the back (radians round the roof's top, then down
# its sides as far again as the roof's mean radius per radian), how far along them (0 at their base, 1 at their tip),
# and how far round they reach there.
func wing_place(p: Vector3) -> Vector3:
	var t := tent_at(p.z)
	var r := Vector2(t.y + WING_GAP, t.z + WING_GAP)
	var q := Vector2(absf(p.x), p.y - t.x)
	var around := atan2(q.x / r.x, maxf(q.y, 0.0) / r.y) - minf(q.y, 0.0) / ((r.x + r.y) * 0.5)
	var u := (p.z - WING_FROM) / (WING_TO - WING_FROM)
	# The lower edge runs straight along the side, a little below the middle of what they cover.
	var reach := PI * 0.5 + 0.04 / ((r.x + r.y) * 0.5)
	if u > WING_TIP:
		reach *= sqrt(maxf(1.0 - pow((u - WING_TIP) / (1.0 - WING_TIP), 2.0), 0.0))
	elif u < WING_BASE:
		reach *= sqrt(maxf(1.0 - pow((WING_BASE - u) / WING_BASE, 2.0), 0.0))
	return Vector3(around, u, reach)

func wing_field(p: Vector3) -> float:
	var t := tent_at(p.z)
	var r := Vector2(t.y + WING_GAP, t.z + WING_GAP)
	var q := Vector2(absf(p.x), p.y - t.x)
	var roof := ellipse(q, r) if q.y >= 0.0 else q.x - r.x
	var sheet := absf(roof) - WING_T
	var place := wing_place(p)
	var radius := (r.x + r.y) * 0.5
	var outline := (place.x - place.z) * radius
	outline = Sculpt.smax(outline, WING_FROM - p.z, 0.02)
	return Sculpt.smax(outline, sheet, 0.005)

func wing_look(p: Vector3, n: Vector3) -> Array:
	var place := wing_place(p)
	var across := clampf(place.x / maxf(place.z, 0.05), 0.0, 1.0)   # 0 along the top, 1 at the lower edge
	var u := place.y
	var c := WING.lerp(WING_PALE, smoothstep(0.5, 0.95, across) * 0.35)       # the side field paler
	c = c.darkened(0.1 * (1.0 - smoothstep(0.1, 0.3, across)))                # the top field darker
	# A fine net: long veins running back, and cross-veins between them, faint at a distance.
	var veins := pow(absf(sin(across * 18.0 + u * 2.5)), 30.0)
	var net := pow(absf(sin(u * 140.0 + sin(across * 11.0) * 2.0)), 24.0)
	c = c.lerp(VEIN, minf(veins * 0.2 + net * 0.2, 1.0) * smoothstep(0.02, 0.1, u))
	c = c.lerp(WING_PALE.lightened(0.1), smoothstep(0.8, 1.0, u) * 0.35)       # the tips thinner and paler
	c = c.darkened(0.25 * (1.0 - smoothstep(0.01, 0.04, place.x)))             # where they meet along the back
	c = c.lerp(STRAW, smoothstep(0.2, 0.8, -n.y) * 0.3)                          # the inner face
	return [shade(c, p, 0.04), CUTICLE]

# ---------- Walking legs: slender, so they are tubes ----------

func walk_femur(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var hip: Vector3 = leg["hip"]
	var knee: Vector3 = leg["knee"]
	var r: float = leg["radius"]
	var path := Sculpt.spline(PackedVector3Array([hip, hip.lerp(knee, 0.45) + Vector3(0.0, 0.008, 0.0), knee]), 0.01)
	var lengths := along(path)
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / lengths[lengths.size() - 1]
		radii.append(r * lerpf(1.0, 0.68, t) * (1.0 + 0.25 * sin(PI * clampf(t * 1.3, 0.0, 1.0))))
		var spot := smoothstep(0.55, 0.7, noise.get_noise_1d(t * 30.0 + r * 100.0))
		colors.append(OLIVE.lerp(OLIVE_DARK, spot * 0.6).lerp(BLACK, smoothstep(0.88, 1.0, t) * 0.5))
	Sculpt.tube(part, CUTICLE, path, radii, colors, 9, occluder, REACH)

func walk_tibia(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var knee: Vector3 = leg["knee"]
	var ankle: Vector3 = leg["ankle"]
	var r: float = leg["radius"]
	var path := Sculpt.spline(PackedVector3Array([knee, knee.lerp(ankle, 0.5), ankle]), 0.01)
	var lengths := along(path)
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / lengths[lengths.size() - 1]
		radii.append(r * lerpf(0.62, 0.55, t))
		colors.append(OLIVE.lerp(SHIN, 0.4))
	Sculpt.tube(part, CUTICLE, path, radii, colors, 8, occluder, REACH)
	# Small spines along its back edge, and two spurs at its end.
	var dir := (ankle - knee).normalized()
	var back := dir.cross(Vector3.RIGHT).normalized()
	if back.y < 0.0:
		back = -back
	for i in 5:
		var at := knee.lerp(ankle, 0.3 + 0.14 * float(i))
		Sculpt.spine(part, CUTICLE, at, at + (back * 0.6 + dir * 0.8).normalized() * 0.03, 0.0045, SHIN, BLACK, occluder, REACH, 5)
	for s: float in [1.0, -1.0]:
		var side := dir.cross(Vector3.UP).normalized() * s
		Sculpt.spine(part, CUTICLE, ankle - dir * 0.012, ankle + dir * 0.016 + side * 0.008 + Vector3.DOWN * 0.008, 0.005, SHIN, BLACK, occluder, REACH, 5)

func walk_tarsus(part: Sculpt.Part, key: String) -> void:
	var leg: Dictionary = legs[key]
	var ankle: Vector3 = leg["ankle"]
	var foot: Vector3 = leg["foot"]
	var r: float = leg["radius"]
	var mid := ankle.lerp(foot, 0.5) + Vector3(0.0, 0.006, 0.0)
	var tip := beaded(part, PackedVector3Array([ankle, mid, foot]), r * 0.55, 3, PAD, OLIVE_DARK, 0.7)
	claws(part, tip, (foot - ankle).normalized() + Vector3(0.0, -0.5, 0.0), 0.028, OLIVE_DARK, BLACK)

# ---------- The jumping leg ----------

# Along the thigh at t (0 at the hip, 1 at the knee): its half-height, half-width and how far its middle sits below the axis.
func femur_at(t: float) -> Vector3:
	return through(clampf(t, 0.0, 1.0), femur_t, femur)

# The herringbone: ridges slanting back from a line along the middle of the outer face, like the barbs of a feather.
func chevron(t: float, v: float) -> float:
	return t * CHEVRONS - absf(v) * 0.85

func femur_field(p: Vector3) -> float:
	var q := femur_inv * p
	var t := q.z / femur_len
	var s := femur_at(t)
	var v := (q.y - s.z) / s.x
	var d := ellipse(Vector2(q.x, q.y - s.z), Vector2(s.y, s.x))
	d = Sculpt.smax(d, -q.z, 0.05)
	d = Sculpt.smax(d, q.z - femur_len, 0.04)
	var face := smoothstep(0.2, 0.7, q.x / s.y)
	var ridge := smoothstep(0.55, 1.0, cos(TAU * chevron(t, v)))
	d -= 0.0045 * ridge * face * (1.0 - smoothstep(0.75, 0.95, absf(v))) * smoothstep(0.04, 0.1, t) * (1.0 - smoothstep(0.82, 0.88, t))
	d -= 0.005 * exp(-pow((v - 0.97) / 0.06, 2.0)) * smoothstep(0.05, 0.15, t)    # the keel along the top
	# The knee: rounded lobes over the joint.
	return Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.0, femur_len - 0.02), Vector3(0.036, 0.056, 0.05)), 0.03)

func femur_look(p: Vector3, _n: Vector3) -> Array:
	var q := femur_inv * p
	var t := q.z / femur_len
	var s := femur_at(t)
	var v := clampf((q.y - s.z) / s.x, -1.2, 1.2)
	var c := OLIVE.lerp(STRAW, 0.25)
	var outer := smoothstep(-0.2, 0.5, q.x / s.y)
	# Black herringbone bands between the ridges on the outer face, over its upper two thirds; yellow below.
	var band := smoothstep(-0.1, -0.55, cos(TAU * chevron(t, v))) * outer * smoothstep(-0.45, -0.15, v)
	band *= smoothstep(0.06, 0.12, t) * (1.0 - smoothstep(0.8, 0.86, t)) * (1.0 - smoothstep(0.85, 1.0, v))
	c = c.lerp(BLACK, band * 0.9)
	c = c.lerp(YELLOW, smoothstep(-0.35, -0.75, v) * 0.9)                    # the yellow lower edge
	c = c.lerp(YELLOW, (1.0 - outer) * 0.6)                                   # the inner face
	var dots := (1.0 - smoothstep(0.18, 0.3, fposmod(t * CHEVRONS + 0.5, 1.0))) * smoothstep(0.82, 0.95, v)
	c = c.lerp(BLACK, dots * 0.8 * (1.0 - smoothstep(0.82, 0.86, t)))           # black dots along the keel
	c = c.lerp(YELLOW.lightened(0.1), smoothstep(0.84, 0.87, t) * (1.0 - smoothstep(0.9, 0.92, t)))   # a pale ring
	c = c.lerp(BLACK, smoothstep(0.91, 0.94, t) * 0.92)                       # the black knee
	return [shade(c, p, 0.05), CUTICLE]

func tibia_field(p: Vector3) -> float:
	var q := tibia_inv * p
	var flat := Vector3(q.x * 1.25, q.y, q.z)
	var d := Sculpt.round_cone(flat, Vector3(0.0, 0.0, 0.02), Vector3(0.0, 0.0, tibia_len), 0.03, 0.024) / 1.25
	return Sculpt.smin(d, Sculpt.ellipsoid(q - Vector3(0.0, 0.0, 0.03), Vector3(0.03, 0.036, 0.05)), 0.02)

func tibia_look(p: Vector3, _n: Vector3) -> Array:
	var q := tibia_inv * p
	var t := q.z / tibia_len
	var c := SHIN.lerp(BLACK, (1.0 - smoothstep(0.04, 0.1, t)) * 0.85)    # black where it leaves the knee
	c = c.lerp(SHIN.darkened(0.2), smoothstep(0.3, 0.9, -Vector2(q.x, q.y).normalized().dot(spine_dir)) * 0.3)
	return [shade(c, p, 0.04), CUTICLE]

func tibia_extras(part: Sculpt.Part) -> void:
	# Two rows of spines down the edge that folds against the thigh, pale with black points.
	for row: float in [-1.0, 1.0]:
		var across := Vector2(-spine_dir.y, spine_dir.x) * row * 0.012
		for i in 9:
			var z := (0.24 + 0.085 * float(i)) * tibia_len
			add_spine(part, tibia_xf, tibia_field, Vector3(across.x, 0.0, z), Vector3(spine_dir.x, spine_dir.y, 0.55),
				0.05, 0.0075, SHIN, BLACK)
	# The spurs at its end.
	var end := tibia_xf * Vector3(0.0, 0.0, tibia_len - 0.01)
	var axis := (ANKLE - KNEE).normalized()
	for s: float in [1.0, -1.0]:
		var side := axis.cross(Vector3.UP).normalized() * s
		var tip := end + axis * 0.05 + side * 0.022 + tibia_xf.basis * Vector3(spine_dir.x, spine_dir.y, 0.0) * 0.02
		Sculpt.spine(part, GLOSS, end, tip, 0.009, SHIN, BLACK, occluder, REACH, 6)

# The foot: a long first segment with three pale pads beneath, a short second, then the claw segment.
func tarsus_field(p: Vector3) -> float:
	var q := tarsus_inv * p
	var d := Sculpt.round_cone(q, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.12), 0.024, 0.021)
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.0, 0.0, 0.13), Vector3(0.0, 0.0, 0.165), 0.02, 0.018), 0.01)
	d = Sculpt.smin(d, Sculpt.round_cone(q, Vector3(0.0, 0.002, 0.175), Vector3(0.0, 0.006, tarsus_len), 0.017, 0.012), 0.01)
	return Sculpt.smin(d, pad_d(q), 0.008)

func pad_d(q: Vector3) -> float:
	var d := 1e6
	for z: float in [0.025, 0.07, 0.11, 0.15]:
		d = minf(d, Sculpt.ellipsoid(q - Vector3(0.0, -0.018, z), Vector3(0.019, 0.012, 0.02)))
	return d

func tarsus_look(p: Vector3, _n: Vector3) -> Array:
	var q := tarsus_inv * p
	if pad_d(q) < 0.003 and q.y < -0.008:
		return [PAD, CUTICLE]
	return [shade(SHIN.lerp(OLIVE, 0.35), p, 0.04), CUTICLE]

func tarsus_extras(part: Sculpt.Part) -> void:
	var tip := tarsus_xf * Vector3(0.0, 0.004, tarsus_len)
	claws(part, tip, (TOE - ANKLE).normalized() + Vector3(0.0, -0.4, 0.0), 0.04, OLIVE_DARK, BLACK)
