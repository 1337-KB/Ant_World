extends "res://creatures/models/sculpt/insect_design.gd"

# The ant's body, sculpted from distance fields: a carpenter ant (Camponotus) minor worker, major worker (soldier) or
# queen, modelled from photographs of museum specimens. orchid_mantis/bake.gd bakes one caste at a time ("-- ant_worker",
# "-- ant_soldier" or "-- ant_queen") into creatures/models/ant/ant_<caste>.scn, which ant_model.gd loads for the
# player's ant, the red ants and the colony's queen. These are the parts that make the ant's shape; its legs and
# antennae, which move every frame, ant_model.gd builds itself.
#   head      ovoid in profile and a rounded square from above, the compound eyes on its sides just behind the middle; a
#             raised clypeus over the jaws with a keel down its middle; two frontal ridges with a ringed antennal socket
#             outside each; long maxillary palps hanging below. A soldier's head is huge, broad all the way back and cut
#             in behind like a heart; a queen has three ocelli on top.
#   jaws      flat triangular blades with a row of teeth along the inner edge, closed in front of the clypeus
#   mesosoma  one long convex arch, from the pronotum's broad shoulders back over the mesonotum to the propodeum, which
#             drops steeply to the waist; faint grooves where its plates meet, a spiracle on each side. A queen's is tall,
#             domed over the muscles that once worked her wings, with the four stubs where she broke them off.
#   petiole   the waist: a thick upright scale on a short stalk
#   gaster    four overlapping plates, each with a pale see-through back edge, and the acidopore at the tip. A queen's
#             is swollen, the pale skin between her plates showing.
#   hairs     erect golden hairs on the head, back, waist and gaster (their places are baked; ant_model.gd draws them)
# Model space is ant_model.gd's: the ant faces -Z with its feet on y = GROUND, and every part sits where ant_model.gd's
# layout puts it, so the legs it builds join the body where they should. Colours are tints of the body colour (1 is the
# body colour); they are stored at 1 / TINT_ROOM, darkened by the ambient occlusion, as vertex colours cannot go above 1.

const Model := preload("res://creatures/ant_model.gd")

# Colours: tints of the body colour.
const C_HEAD := Color(0.86, 0.84, 0.84)
const C_CLYPEUS := Color(1.04, 0.98, 0.94)
const C_MESO := Color(1.0, 1.0, 1.0)
const C_GASTER := Color(1.06, 1.0, 0.94)
const C_MARGIN := Color(1.6, 1.3, 0.95)      # the thin, see-through back edge of each gaster plate
const C_MEMBRANE := Color(2.0, 1.75, 1.35)   # a queen's stretched pale skin between her plates
const C_SUTURE := Color(0.6, 0.56, 0.54)     # the grooves where plates meet
const C_JAW := Color(1.2, 0.88, 0.72)
const C_JAW_EDGE := Color(0.42, 0.3, 0.26)   # the teeth and the jaws' inner edges
const C_PALP := Color(1.45, 1.22, 1.05)
const C_SOCKET := Color(0.62, 0.52, 0.48)
const C_SCAR := Color(0.6, 0.45, 0.4)
const AO_DEPTH := 0.55       # how much darker the deepest creases are

# How each caste's sculpt differs; the rest (lengths, widths, the eyes' size, the jaws' length) is ant_model.gd CASTES.
#   head    the head capsule's half-width and half-height, and how boxy its cross-section is
#   len     its length, as a share of CASTES head_len
#   taper   how much narrower (x) and lower (y) it gets toward the front: it is an egg in profile, the top sloping
#           down to the clypeus
#   notch   how deeply the back of the head is cut in, like a heart
#   teeth   teeth along the inner edge of each jaw, and the longest one's length
#   h       grid spacing for the head, the jaws, the mesosoma, the petiole and the gaster
const SHAPES := {
	0: {"head": Vector3(0.2, 0.152, 2.5), "len": 0.9, "taper": Vector2(0.14, 0.34), "notch": 0.0, "teeth": 5, "tooth": 0.013,
		"h": [0.008, 0.0034, 0.0098, 0.0072, 0.012]},
	1: {"head": Vector3(0.33, 0.225, 2.7), "len": 0.92, "taper": Vector2(0.14, 0.3), "notch": 0.05, "teeth": 6, "tooth": 0.026,
		"h": [0.0098, 0.004, 0.0104, 0.0078, 0.0128]},
	2: {"head": Vector3(0.24, 0.172, 2.5), "len": 0.88, "taper": Vector2(0.14, 0.32), "notch": 0.02, "teeth": 5, "tooth": 0.015,
		"h": [0.0084, 0.0036, 0.0114, 0.0078, 0.0134]},
}
const HEAD_END := 3.2        # how blunt the head is at the back and the front (2 would be an ellipsoid's tips)
const HEAD_SINK := 0.6       # how the head's narrowing in profile splits between its top (1 + SINK) and underside (1 - SINK)
# The mesosoma along its length (t from the neck to the waist): top and bottom heights and half-width, and the grooves
# where its plates meet (where, how deep). An evenly convex arch in profile, highest over the pronotum, down the long
# dorsal face of the propodeum to its rounded angle, then steeply down to the waist. From above, the pronotum's broad
# shoulders, the mesonotum narrower behind them, a waist at the metanotal groove, then the propodeum. A queen's is tall
# and domed: a pronotal collar, the big scutum, the scutellum's bump behind it, then the propodeum.
const MESO := {
	"top": [0.0, -0.015, 0.05, 0.045, 0.12, 0.11, 0.2, 0.148, 0.3, 0.165, 0.4, 0.168, 0.5, 0.16, 0.6, 0.145, 0.7, 0.127,
		0.8, 0.108, 0.87, 0.094, 0.92, 0.06, 0.97, 0.02, 1.0, -0.01],
	"bottom": [0.0, -0.04, 0.1, -0.08, 0.25, -0.11, 0.5, -0.12, 0.75, -0.105, 0.9, -0.075, 1.0, -0.04],
	"width": [0.0, 0.035, 0.07, 0.085, 0.16, 0.135, 0.24, 0.14, 0.33, 0.115, 0.46, 0.104, 0.58, 0.088, 0.66, 0.074,
		0.76, 0.082, 0.86, 0.08, 0.94, 0.058, 1.0, 0.03],
	"sutures": [Vector2(0.34, 0.005), Vector2(0.66, 0.006)],
}
const QUEEN_MESO := {
	"top": [0.0, -0.01, 0.07, 0.06, 0.16, 0.11, 0.24, 0.135, 0.42, 0.16, 0.58, 0.15, 0.66, 0.138, 0.72, 0.135, 0.8, 0.11, 0.9, 0.06, 1.0, 0.0],
	"bottom": [0.0, -0.035, 0.12, -0.07, 0.35, -0.095, 0.6, -0.095, 0.82, -0.07, 1.0, -0.025],
	"width": [0.0, 0.03, 0.1, 0.075, 0.25, 0.1, 0.45, 0.104, 0.65, 0.095, 0.82, 0.08, 0.94, 0.055, 1.0, 0.02],
	"sutures": [Vector2(0.17, 0.004), Vector2(0.62, 0.005), Vector2(0.77, 0.004)],
}
const MESO_POWER := 2.4      # how boxy the mesosoma is across
# The gaster: its half-width along its length (t from the waist to the tip), and where each plate begins. Every plate
# swells toward its back edge (FLARE), which stands over the start of the next.
const GASTER_W := [0.0, 0.035, 0.04, 0.09, 0.1, 0.15, 0.2, 0.198, 0.4, 0.228, 0.62, 0.218, 0.8, 0.175, 0.93, 0.115, 0.98, 0.07, 1.0, 0.04]
const PLATES := [0.0, 0.3, 0.5, 0.67, 0.82, 1.01]
const FLARE := 0.045
const MEMBRANE_SINK := 0.95  # a queen's pale skin between plates lies this much inside them
# The head's details, in units of the worker's head (scaled by the caste's head width).
const CLYP_U := Vector2(0.52, 1.03)      # where the clypeus starts and ends (0 is the middle of the head, 1 its front)
const CLYP_W := Vector2(0.1, 0.088)      # its half-width at the back and at the front
const CLYP_RAISE := 0.007
const KEEL := Vector2(0.007, 0.004)      # the clypeal keel's half-width and how far it stands up
const CARINA_U := Vector2(0.18, 0.6)     # where the frontal ridges run
const CARINA_X := Vector2(0.062, 0.046)  # how far out they are at the back and at the front
const CARINA := Vector2(0.006, 0.006)    # their half-width and height
const SOCKET := Vector2(0.47, 0.076)     # where the antennal sockets are (u, x)
const SOCKET_RING := Vector3(0.017, 0.005, 0.012)   # the ring's radius and thickness, the pit's radius
const EYE_U := -0.12
const EYE_R := Vector3(0.028, 0.04, 0.05)
const JAW_U := 0.84          # how far forward the jaws are hinged
const JAW_TILT := -0.12      # the jaws point a little down
const HAIRS := {"head": 40, "body": 26, "petiole": 6}

var caste := 0
var P: Dictionary
var S: Dictionary
var meso: Dictionary
var meso_z0 := 0.0
var meso_z1 := 0.0
var neck_z := 0.0
var petiole_z0 := 0.0
var petiole_z1 := 0.0
var gaster_z0 := 0.0
var gaster_z1 := 0.0
var head_pivot := Vector3.ZERO
var gaster_pivot := Vector3.ZERO
var sa := 1.0                # the head's size against a worker's
var head_a := 0.0
var head_b := 0.0
var head_n := 2.4
var head_c := 0.0
var head_zc := 0.0
var taper := Vector2.ZERO
var notch := 0.0
var eye_c := Vector3.ZERO
var eye_r := Vector3.ZERO
var socket := Vector3.ZERO
var socket_n := Vector3.UP
var ocelli: Array[Vector4] = []      # centre and radius
var jaw := Transform3D()             # the right jaw's frame: at its hinge, x out, -z along the closed blade
var jaw_inv := Transform3D()
var jaw_tip := Vector2.ZERO          # the blade, flat: x forward from the hinge, y inward
var jaw_base := Vector2.ZERO         # the inner corner of its base
var jaw_arc := Vector3.ZERO          # the circle its convex outer edge lies on (centre, radius)
var jaw_sj := 1.0
var teeth: Array[Array] = []         # [base, tip, radius] in model space
var neck := [Vector3.ZERO, Vector3.ZERO]
var spiracle := Vector3.ZERO
var stubs: Array[Vector3] = []       # a queen's wing stubs
var hs := 1.0                        # the petiole's height against a worker's
var gw := 1.0
var hair_sets := {}

func setup() -> void:
	P = Model.CASTES[caste]
	S = SHAPES[caste]
	meso = QUEEN_MESO if caste == Model.QUEEN else MESO
	# The layout, as ant_model.gd layout() has it.
	var ml: float = P["meso_len"]
	meso_z0 = -0.47 * ml
	meso_z1 = 0.13 * ml
	neck_z = meso_z0 - 0.03
	petiole_z0 = meso_z1 - 0.03
	petiole_z1 = petiole_z0 + 0.135
	gaster_z0 = petiole_z1 - 0.02
	gaster_z1 = gaster_z0 + 0.655 * float(P["gaster_len"])
	head_pivot = Vector3(0.0, 0.0, neck_z)
	gaster_pivot = Vector3(0.0, -0.005, gaster_z0 + 0.005)
	gw = P["gaster_w"]
	hs = 1.25 if caste == Model.QUEEN else (1.1 if caste == Model.SOLDIER else 1.0)
	# The head.
	var shape: Vector3 = S["head"]
	head_a = shape.x
	head_b = shape.y
	head_n = shape.z
	sa = head_a / 0.2
	head_c = float(P["head_len"]) * 0.5 * float(S["len"])
	head_zc = neck_z - 0.01 - head_c
	taper = S["taper"]
	notch = S["notch"]
	eye_r = EYE_R * float(P["eye"])
	var side := snap(capsule_d, Vector3(head_a, head_yc(EYE_U) + head_ab(EYE_U).y * 0.32, head_z(EYE_U)))
	eye_c = (side[0] as Vector3) - Vector3(eye_r.x * 0.42, 0.0, 0.0)
	var top := snap(capsule_d, Vector3(SOCKET.y * sa, head_yc(SOCKET.x) + head_b, head_z(SOCKET.x)))
	socket = top[0]
	socket_n = top[1]
	if P["ocelli"]:
		for o: Vector3 in [Vector3(0.0, -0.42, 0.016), Vector3(0.035, -0.55, 0.014), Vector3(-0.035, -0.55, 0.014)]:
			var on := snap(capsule_d, Vector3(o.x * sa, head_yc(o.y) + head_b, head_z(o.y)))
			var at: Vector3 = on[0]
			ocelli.append(Vector4(at.x, at.y, at.z, o.z * sa))
	# The jaws.
	jaw_sj = float(P["jaw_w"]) / 1.2
	var ab := head_ab(JAW_U)
	var hinge := Vector3(ab.x * 0.62, head_yc(JAW_U) - ab.y * 0.45, head_z(JAW_U))
	jaw = Transform3D(Basis(Vector3.RIGHT, JAW_TILT), hinge)
	jaw_inv = jaw.affine_inverse()
	jaw_tip = Vector2(float(P["jaw_len"]) * 0.6, hinge.x - 0.004)
	jaw_base = Vector2(0.028 * jaw_sj, hinge.x * 0.52)
	var chord := jaw_tip.length()
	var bulge := chord * 0.12
	var radius := (chord * chord * 0.25 + bulge * bulge) / (2.0 * bulge)
	var outward := Vector2(jaw_tip.y, -jaw_tip.x).normalized()   # away from the base's inner corner
	var centre := jaw_tip * 0.5 - outward * (radius - bulge)
	jaw_arc = Vector3(centre.x, centre.y, radius)
	var count: int = S["teeth"]
	var margin := (jaw_base - jaw_tip).normalized()
	var out := Vector2(-margin.y, margin.x)
	if out.dot(-jaw_tip) > 0.0:
		out = -out
	for i in count:
		var s := lerpf(0.12, 0.85, float(i) / float(maxi(count - 1, 1)))
		var at := jaw_tip.lerp(jaw_base, s)
		var length := float(S["tooth"]) * (1.0 - 0.45 * s)
		var dir := (out - margin * 0.35).normalized()
		var base := jaw * jaw_local(at - dir * 0.003)
		var tip := jaw * jaw_local(at + dir * length)
		teeth.append([base, tip, minf(length * 0.5, jaw_half(at.x) * 0.9)])
	# The mesosoma's neck, spiracle and a queen's wing stubs.
	neck = [Vector3(0.0, -0.015, meso_z0 + 0.03), Vector3(0.0, 0.0, neck_z - 0.005)]
	var sp := meso_box_at(0.8)
	spiracle = snap(meso_core, Vector3(sp.x, sp.y + sp.z * 0.25, lerpf(meso_z0, meso_z1, 0.8)))[0]
	if P["wing_scars"]:
		for t: float in [0.45, 0.66]:
			var b := meso_box_at(t)
			stubs.append(Vector3(b.x * 0.82, b.y + b.z * 0.55, lerpf(meso_z0, meso_z1, t)))
	for spec: Dictionary in specs():
		if spec.has("field"):
			add_occluder(spec["box"], spec["field"], spec.get("pair", false))
	place_hairs()

# ---------- The parts ----------

func specs() -> Array:
	var h: Array = S["h"]
	var list := []
	list.append({"name": "head", "pivot": head_pivot, "parent": "", "field": head_field, "look": head_look,
		"box": AABB(Vector3(-head_a - 0.06, head_yc(0.0) - head_b - 0.17, head_zc - head_c - 0.05),
			Vector3(head_a * 2.0 + 0.12, head_b * 2.0 + 0.22, head_c * 2.0 + 0.08)), "h": h[0], "extras": head_extras})
	var tip3 := jaw * jaw_local(jaw_tip)
	var base3 := jaw * jaw_local(jaw_base)
	list.append({"name": "mandible", "pivot": jaw.origin, "parent": "head", "pair": true, "field": jaw_field,
		"look": jaw_look, "box": box_of([jaw.origin, tip3, base3], 0.04 * jaw_sj), "h": h[1]})
	var mw: float = P["meso_w"]
	var mh: float = P["meso_h"]
	list.append({"name": "mesosoma", "pivot": Vector3.ZERO, "parent": "", "field": meso_field, "look": meso_look,
		"box": AABB(Vector3(-0.17 * mw, -0.17 * mh, neck_z - 0.06), Vector3(0.34 * mw, 0.37 * mh, meso_z1 - neck_z + 0.1)),
		"h": h[2]})
	list.append({"name": "petiole", "pivot": Vector3.ZERO, "parent": "", "field": petiole_field, "look": petiole_look,
		"box": AABB(Vector3(-0.1 * hs, -0.08, petiole_z0 - 0.03), Vector3(0.2 * hs, 0.08 + 0.16 * hs, petiole_z1 - petiole_z0 + 0.06)),
		"h": h[3]})
	var wmax := 0.228 * gw * (1.0 + FLARE) + 0.03
	list.append({"name": "gaster", "pivot": gaster_pivot, "parent": "", "field": gaster_field, "look": gaster_look,
		"box": AABB(Vector3(-wmax, -0.13 - wmax, gaster_z0 - 0.03), Vector3(wmax * 2.0, wmax * 2.0 + 0.16, gaster_z1 - gaster_z0 + 0.08)),
		"h": h[4], "extras": acidopore})
	return list

# Where ant_model.gd puts the antennae (the right socket, from the head's pivot) and the hairs (from each part's pivot).
func meta() -> Dictionary:
	return {"socket": socket - head_pivot, "hairs": hair_sets}

# Sculpts a part, then folds its ambient occlusion into its colour and stores the colour at 1 / TINT_ROOM, as ant_model.gd
# draws it with a standard material (which does not read occlusion from the vertex colours).
func bake_part(spec: Dictionary) -> Sculpt.Part:
	var part := super(spec)
	for s in part.surfaces:
		var colors := s.colors
		for i in colors.size():
			var c := colors[i]
			var k := lerpf(1.0 - AO_DEPTH, 1.0, c.a) / Model.TINT_ROOM
			colors[i] = Color(minf(c.r * k, 1.0), minf(c.g * k, 1.0), minf(c.b * k, 1.0), 1.0)
		s.colors = colors
	return part

# ---------- Helpers ----------

# The nearest point on a field's surface to p, and the surface's normal there.
func snap(field: Callable, p: Vector3) -> Array:
	var q := p
	for i in 12:
		var g := Sculpt.gradient(field, q, 0.002)
		var gl2 := g.length_squared()
		if gl2 < 1e-12:
			break
		var d: float = field.call(q)
		q -= g * (d / gl2)
		if absf(d) < 0.0002:
			break
	return [q, Sculpt.gradient(field, q, 0.002).normalized()]

func tinted(c: Color, p: Vector3, amount: float) -> Color:
	var k := mottle(p, amount)
	return Color(c.r * k, c.g * k, c.b * k)

# ---------- Head ----------

# Along the head, u runs from -1 at the back to 1 at the front of the capsule.
func head_z(u: float) -> float:
	return head_zc - head_c * u

func head_yc(u: float) -> float:
	return -0.002 - (head_b - head_ab(u).y) * HEAD_SINK

func head_ab(u: float) -> Vector2:
	return Vector2(head_a * (1.0 - taper.x * smoothstep(-0.2, 1.0, u)), head_b * (1.0 - taper.y * smoothstep(-0.3, 1.0, u)))

# The capsule: a rounded box across (a superellipse) and blunt at both ends, narrower and lower toward the front; a
# soldier's is cut in behind.
func capsule_d(p: Vector3) -> float:
	var u := (head_zc - p.z) / head_c
	var ab := head_ab(u)
	var q := Vector3(absf(p.x) / ab.x, absf(p.y - head_yc(u)) / ab.y, absf(u))
	var across := pow(pow(q.x, head_n) + pow(q.y, head_n), 1.0 / head_n)
	var r := pow(pow(across, HEAD_END) + pow(q.z, HEAD_END), 1.0 / HEAD_END)
	var d := (r - 1.0) * minf(minf(ab.x, ab.y), head_c)
	if notch > 0.0:
		var dent := Vector3(0.0, head_yc(-1.0) + head_b * 0.5, head_zc + head_c * 1.02)
		d = Sculpt.smax(d, -Sculpt.ellipsoid(p - dent, Vector3(head_a * 0.34, head_b * 0.75, notch)), 0.05)
	return d

# The clypeus: a softly domed plate standing a little proud of the face over the jaws, a trapezoid seen from above, its
# front edge hanging over them, with a low keel down its middle.
func clypeus_d(p: Vector3, capsule: float) -> float:
	var u := (head_zc - p.z) / head_c
	var half := lerpf(CLYP_W.x, CLYP_W.y, clampf((u - CLYP_U.x) / (CLYP_U.y - CLYP_U.x), 0.0, 1.0)) * sa
	var soft := 0.014 * sa
	var outline := Sculpt.smax(absf(p.x) - half, maxf(CLYP_U.x - u, u - CLYP_U.y) * head_c, soft)
	outline = Sculpt.smax(outline, head_yc(u) - head_ab(u).y * 0.35 - p.y, soft)
	var dome := CLYP_RAISE * sa * (1.0 - 0.6 * pow(absf(p.x) / maxf(half, 1e-4), 2.0))
	var plate := Sculpt.smax(capsule - dome, outline, soft)
	var keel := Sculpt.smax(maxf(capsule - (CLYP_RAISE + KEEL.y) * sa, absf(p.x) - KEEL.x * sa), outline, soft)
	return Sculpt.smin(plate, keel, 0.006 * sa)

# The frontal ridges: short and low, between the antennal sockets, diverging a little toward the back.
func carinae_d(p: Vector3, capsule: float) -> float:
	var u := (head_zc - p.z) / head_c
	var x0 := lerpf(CARINA_X.x, CARINA_X.y, clampf((u - CARINA_U.x) / (CARINA_U.y - CARINA_U.x), 0.0, 1.0)) * sa
	var ridge := maxf(capsule - CARINA.y * sa, absf(absf(p.x) - x0) - CARINA.x * sa)
	ridge = Sculpt.smax(ridge, maxf(CARINA_U.x - u, u - CARINA_U.y) * head_c, 0.02 * sa)
	return maxf(ridge, head_yc(u) - p.y)

func socket_ring(q: Vector3) -> float:
	var rel := q - socket
	var along := rel.dot(socket_n)
	var flat := (rel - socket_n * along).length()
	return Vector2(flat - SOCKET_RING.x * sa, along).length() - SOCKET_RING.y * sa

func eye_d(q: Vector3) -> float:
	return Sculpt.ellipsoid(q - eye_c, eye_r)

func ocelli_d(p: Vector3) -> float:
	var d := 1e6
	for o: Vector4 in ocelli:
		d = minf(d, Sculpt.sphere(p, Vector3(o.x, o.y, o.z), o.w))
	return d

func head_field(p: Vector3) -> float:
	var q := Vector3(absf(p.x), p.y, p.z)
	var cap := capsule_d(q)
	var d := Sculpt.smin(cap, clypeus_d(q, cap), 0.012 * sa)
	d = Sculpt.smin(d, carinae_d(q, cap), 0.008 * sa)
	d = Sculpt.smin(d, socket_ring(q), 0.005 * sa)
	d = Sculpt.smax(d, -Sculpt.sphere(q, socket + socket_n * 0.004 * sa, SOCKET_RING.z * sa), 0.004 * sa)
	d = Sculpt.smin(d, eye_d(q), 0.01 * sa)
	if not ocelli.is_empty():
		d = minf(d, ocelli_d(p))
	return d

func head_look(p: Vector3, n: Vector3) -> Array:
	var q := Vector3(absf(p.x), p.y, p.z)
	if not ocelli.is_empty() and ocelli_d(p) < 0.0015:
		return [Color.WHITE, GLOSS]
	var cap := capsule_d(q)
	if eye_d(q) <= cap + 0.0015:
		return [Color.WHITE, EYE]
	var u := (head_zc - p.z) / head_c
	var c := C_HEAD
	var clyp := clypeus_d(q, cap)
	c = c.lerp(C_CLYPEUS, 1.0 - smoothstep(-0.002, 0.012, clyp - minf(cap, clyp)))   # the clypeus a little lighter
	c = c.lerp(C_SOCKET, 1.0 - smoothstep(0.004 * sa, 0.012 * sa, absf(socket_ring(q))))
	c = c.lerp(C_HEAD * 0.82, smoothstep(0.1, -0.7, n.y) * 0.5)                         # the underside a little darker
	c = c.lerp(C_JAW, smoothstep(0.85, 1.0, u) * smoothstep(0.0, -0.6, n.y) * 0.4)      # the mouth
	return [tinted(c, p, 0.06), CUTICLE]

func head_extras(part: Sculpt.Part) -> void:
	# The maxillary palps, six segments long, hanging below the jaws.
	var hinge := jaw.origin
	for side: float in [1.0, -1.0]:
		var p0 := Vector3(hinge.x * 0.55 * side, hinge.y - 0.008, hinge.z + 0.045)
		var bends: Array[Vector3] = [Vector3.ZERO, Vector3(0.004 * side, -0.035, 0.02), Vector3(0.012 * side, -0.075, 0.05),
			Vector3(0.017 * side, -0.1, 0.09), Vector3(0.019 * side, -0.112, 0.13)]
		var controls := PackedVector3Array()
		for b: Vector3 in bends:
			controls.append(p0 + b * sa)
		beaded(part, controls, 0.0075 * sa, 6, C_PALP, C_PALP, 0.7)

# ---------- Jaws ----------

# A point on the flat blade (x forward from the hinge, y inward) in the right jaw's frame.
func jaw_local(v: Vector2) -> Vector3:
	return Vector3(-v.y, 0.0, -v.x)

func jaw_half(forward: float) -> float:
	return lerpf(0.017, 0.007, clampf(forward / jaw_tip.x, 0.0, 1.0)) * jaw_sj

# How far v (on the flat blade) is past the jaws' inner, toothed edge.
func jaw_edge(v: Vector2) -> float:
	var mast := Vector2(-(jaw_base - jaw_tip).y, (jaw_base - jaw_tip).x).normalized()
	if mast.dot(-jaw_tip) > 0.0:
		mast = -mast
	return (v - jaw_tip).dot(mast)

# The blade's outline: a triangle between the hinge, the tip and the inner corner of the base, its outer edge bowed out.
func jaw_outline(v: Vector2) -> float:
	var arc := (v - Vector2(jaw_arc.x, jaw_arc.y)).length() - jaw_arc.z
	var basal := Vector2(-jaw_base.y, jaw_base.x).normalized()
	if basal.dot(jaw_tip) > 0.0:
		basal = -basal
	return maxf(arc, maxf(jaw_edge(v), v.dot(basal)))

func jaw_field(p: Vector3) -> float:
	var local := jaw_inv * p
	var v := Vector2(-local.z, -local.x)
	var rr := 0.004 * jaw_sj
	var e := Vector2(jaw_outline(v) + rr, absf(local.y) - jaw_half(v.x) + rr)
	var d := minf(maxf(e.x, e.y), 0.0) + Vector2(maxf(e.x, 0.0), maxf(e.y, 0.0)).length() - rr
	for tooth: Array in teeth:
		d = Sculpt.smin(d, Sculpt.round_cone(p, tooth[0], tooth[1], tooth[2], 0.0012), 0.004 * jaw_sj)
	return d

func jaw_look(p: Vector3, _n: Vector3) -> Array:
	var local := jaw_inv * p
	var v := Vector2(-local.z, -local.x)
	var c := C_JAW.lerp(C_JAW_EDGE, smoothstep(-0.009 * jaw_sj, 0.0, jaw_edge(v)))
	c = c.lerp(C_JAW_EDGE, smoothstep(0.8, 1.0, v.x / jaw_tip.x) * 0.5)      # the tip darker
	return [tinted(c, p, 0.05), CUTICLE]

# ---------- Mesosoma ----------

func meso_t(z: float) -> float:
	return (z - meso_z0) / (meso_z1 - meso_z0)

# Across the mesosoma at t: half-width, the middle's height and half-height.
func meso_box_at(t: float) -> Vector3:
	var tc := clampf(t, 0.0, 1.0)
	var top := Model.curve(meso["top"], tc) * float(P["meso_h"])
	var bottom := Model.curve(meso["bottom"], tc) * float(P["meso_h"])
	return Vector3(maxf(Model.curve(meso["width"], tc) * float(P["meso_w"]), 0.01), (top + bottom) * 0.5, maxf((top - bottom) * 0.5, 0.01))

func meso_core(p: Vector3) -> float:
	var t := meso_t(p.z)
	var b := meso_box_at(t)
	var q := Vector2(absf(p.x) / b.x, absf(p.y - b.y) / b.z)
	var d := (pow(pow(q.x, MESO_POWER) + pow(q.y, MESO_POWER), 1.0 / MESO_POWER) - 1.0) * minf(b.x, b.z)
	var length := meso_z1 - meso_z0
	d = Sculpt.smax(d, -t * length, 0.03)
	return Sculpt.smax(d, (t - 1.0) * length, 0.04)

# How deep the grooves between the plates are at p: across the back and down the sides, not underneath.
func groove(p: Vector3) -> float:
	var t := meso_t(p.z)
	var b := meso_box_at(t)
	var up := smoothstep(b.y - b.z * 0.4, b.y + b.z * 0.1, p.y)
	var g := 0.0
	for s: Vector2 in meso["sutures"]:
		g = maxf(g, s.y * exp(-pow((t - s.x) / 0.014, 2.0)))
	return g * up

func meso_field(p: Vector3) -> float:
	var q := Vector3(absf(p.x), p.y, p.z)
	var d := meso_core(p) + groove(p)
	d = Sculpt.smin(d, Sculpt.round_cone(p, neck[0], neck[1], 0.046, 0.04), 0.035)
	d = Sculpt.smax(d, -Sculpt.ellipsoid(q - spiracle, Vector3(0.007, 0.012, 0.009)), 0.004)
	for stub: Vector3 in stubs:
		d = Sculpt.smin(d, Sculpt.ellipsoid(q - stub, Vector3(0.017, 0.013, 0.034)), 0.012)
	return d

func meso_look(p: Vector3, n: Vector3) -> Array:
	var q := Vector3(absf(p.x), p.y, p.z)
	var c := C_MESO
	c = c.lerp(C_SUTURE, clampf(groove(p) / 0.004, 0.0, 1.0))
	c = c.lerp(C_SUTURE * 0.7, 1.0 - smoothstep(0.004, 0.012, q.distance_to(spiracle)))
	for stub: Vector3 in stubs:
		c = c.lerp(C_SCAR, 1.0 - smoothstep(0.02, 0.035, q.distance_to(stub)))
	c = c.lerp(C_MESO * 0.85, smoothstep(0.1, -0.7, n.y) * 0.5)
	return [tinted(c, p, 0.06), CUTICLE]

# ---------- Petiole ----------

func petiole_field(p: Vector3) -> float:
	# A thick scale, leaning a little forward, its front face convex: wide at its base on the stalk, rounded on top.
	var zc := (petiole_z0 + petiole_z1) * 0.5
	var c := Vector3(0.0, 0.036 * hs, zc - 0.002)
	var lean := p + Vector3(0.0, 0.0, (p.y - c.y) * 0.22)
	var scale := Sculpt.ellipsoid(lean - c, Vector3(0.064 * hs, 0.092 * hs, 0.042))
	var stalk := Sculpt.capsule(p, Vector3(0.0, -0.026, petiole_z0 + 0.004), Vector3(0.0, -0.026, petiole_z1 - 0.004), 0.034)
	return Sculpt.smin(scale, stalk, 0.04)

func petiole_look(p: Vector3, _n: Vector3) -> Array:
	var c := C_MESO.lerp(C_MARGIN * 0.62, smoothstep(0.07, 0.12, p.y / hs) * 0.5)   # the scale's thin top edge lets light through
	return [tinted(c, p, 0.05), CUTICLE]

# ---------- Gaster ----------

func gaster_t(z: float) -> float:
	return (z - gaster_z0) / (gaster_z1 - gaster_z0)

func gaster_yc(t: float) -> float:
	return 0.02 * gw + 0.03 * gw * sin(PI * t) - 0.07 * t * t

# Which plate t is on, and how far along it.
func plate_at(t: float) -> Vector2:
	var k := 0
	while k < PLATES.size() - 2 and t >= float(PLATES[k + 1]):
		k += 1
	return Vector2(k, (t - float(PLATES[k])) / (float(PLATES[k + 1]) - float(PLATES[k])))

# How far the gaster's surface stands out at t: each plate swells toward its back edge, which overhangs the next; a
# queen's plates sit apart on her pale skin.
func swell(t: float) -> float:
	var pl := plate_at(t)
	var m := 1.0 + FLARE * smoothstep(0.5 if pl.x == 0.0 else 0.0, 0.94, pl.y) * (1.0 - smoothstep(0.94, 1.0, pl.y))
	if P["membranes"] and pl.x > 0.0:
		m = lerpf(MEMBRANE_SINK, m, smoothstep(0.08, 0.2, pl.y))
	return m

func gaster_radius(t: float) -> float:
	var tc := clampf(t, 0.0, 1.0)
	return Model.curve(GASTER_W, tc) * gw * swell(tc)

func gaster_field(p: Vector3) -> float:
	var length := gaster_z1 - gaster_z0
	var t := gaster_t(p.z)
	var tc := clampf(t, 0.0, 1.0)
	var rx := gaster_radius(t)
	var ry := rx * 0.86
	var d := (Vector2(p.x / rx, (p.y - gaster_yc(tc)) / ry).length() - 1.0) * ry
	d = Sculpt.smax(d, -t * length, 0.04)
	return Sculpt.smax(d, (t - 1.0) * length, 0.05)

func gaster_look(p: Vector3, _n: Vector3) -> Array:
	var t := clampf(gaster_t(p.z), 0.0, 1.0)
	var pl := plate_at(t)
	var c := C_GASTER
	if P["membranes"] and pl.x > 0.0 and pl.y < 0.14:
		c = C_MEMBRANE.lerp(C_GASTER, smoothstep(0.08, 0.14, pl.y))
	elif pl.y > 0.9 and pl.x < 4.0:
		c = C_GASTER.lerp(C_MARGIN, smoothstep(0.9, 0.97, pl.y))             # the thin back edge
	elif pl.x > 0.0 and pl.y < 0.05:
		c = C_GASTER * lerpf(0.76, 1.0, pl.y / 0.05)                          # in the shadow of the plate in front
	return [tinted(c, p, 0.06), CUTICLE]

# The acidopore: the small nozzle at the tip that formic acid is sprayed from.
func acidopore(part: Sculpt.Part) -> void:
	var tip := Vector3(0.0, gaster_yc(1.0), gaster_z1)
	var path := PackedVector3Array([tip + Vector3(0.0, 0.004, -0.03), tip, tip + Vector3(0.0, -0.004, 0.018)])
	var c := C_GASTER * 0.7
	Sculpt.tube(part, CUTICLE, path, PackedFloat32Array([0.016 * gw, 0.013 * gw, 0.009 * gw]),
		PackedColorArray([c, c, C_MARGIN]), 9, occluder, REACH)

# ---------- Hairs ----------

# Erect golden hairs, leaning back: their places on the sculpted surfaces, from each part's pivot.
func place_hairs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1773 + caste
	var head := []
	var count := int(float(HAIRS["head"]) * sa)
	while head.size() < count:
		var u := rng.randf_range(-0.92, 0.7)
		var x := rng.randf_range(-0.85, 0.85) * head_ab(u).x
		var on := snap(head_field, Vector3(x, head_yc(u) + head_b, head_z(u)))
		if (on[1] as Vector3).y < 0.25:
			continue
		head.append(hair(on[0], on[1], rng.randf_range(0.012, 0.026) * sqrt(sa), 0.5, head_pivot))
	# A fringe of longer hairs along the clypeus's front edge, reaching forward over the jaws.
	for i in 8:
		var x := lerpf(-0.8, 0.8, float(i) / 7.0) * CLYP_W.y * sa
		var on := snap(head_field, Vector3(x, head_yc(1.0), head_z(1.04)))
		head.append(hair(on[0], (on[1] as Vector3) + Vector3(0.0, -0.4, -0.6), rng.randf_range(0.03, 0.045) * sqrt(sa), 0.0, head_pivot))
	var body := []
	while body.size() < int(HAIRS["body"]):
		var t := rng.randf_range(0.08, 0.9)
		var b := meso_box_at(t)
		var on := snap(meso_field, Vector3(rng.randf_range(-0.7, 0.7) * b.x, b.y + b.z, lerpf(meso_z0, meso_z1, t)))
		if (on[1] as Vector3).y < 0.4:
			continue
		body.append(hair(on[0], on[1], rng.randf_range(0.016, 0.032), 0.7, Vector3.ZERO))
	for i in int(HAIRS["petiole"]):
		var on := snap(petiole_field, Vector3(lerpf(-0.04, 0.04, float(i) / 5.0) * hs, 0.14 * hs, (petiole_z0 + petiole_z1) * 0.5))
		body.append(hair(on[0], on[1], rng.randf_range(0.018, 0.028), 0.5, Vector3.ZERO))
	var gaster := []
	while gaster.size() < int(P["hairs"]):
		var t := rng.randf_range(0.12, 0.96)
		var ang := rng.randf_range(-0.2, PI + 0.2)    # the upper half and the sides
		var rx := gaster_radius(t)
		var guess := Vector3(cos(ang) * rx, gaster_yc(t) + sin(ang) * rx * 0.86, lerpf(gaster_z0, gaster_z1, t))
		var on := snap(gaster_field, guess)
		gaster.append(hair(on[0], on[1], rng.randf_range(0.012, 0.028) * sqrt(gw), 0.9, gaster_pivot))
	hair_sets = {"head": head, "body": body, "gaster": gaster}

# One hair standing on the surface at `at`: a unit spike along +Y (ant_model.gd hair_mesh()) stretched to `length`,
# leaning back by `lean`.
func hair(at: Vector3, normal: Vector3, length: float, lean: float, pivot: Vector3) -> Transform3D:
	var dir := (normal.normalized() + Vector3(0.0, 0.0, lean)).normalized()
	var xb := dir.cross(Vector3.FORWARD)
	if xb.length() < 0.1:
		xb = Vector3.RIGHT
	xb = xb.normalized()
	var zb := xb.cross(dir).normalized()
	return Transform3D(Basis(xb, dir * length, zb), at - pivot)
