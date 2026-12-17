class_name FishModel
extends Node3D

# Lake fish, built in code. Each faces -Z, about 1.5 to 2.1 units long before Fish.gd scales it.
# Four kinds, all freshwater fish of the kind that live in a lake:
#   PUMPKINSEED  (species 0) a deep, flat, round sunfish: olive back, orange-gold sides spotted with
#                blue-green, an orange belly, wavy blue lines on the cheek and a black ear flap with a
#                red spot
#   SHINER       (species 1) a slim silver minnow with a blue-green back and a deeply forked tail
#   PERCH        (species 2) a yellow perch: golden yellow with six or seven dark vertical bars, two
#                dorsal fins (the spiny one with a black spot) and orange lower fins
#   PICKEREL     (the aggressive fish) a redfin pickerel: long and cylindrical with a flat, toothy
#                duck-bill snout, olive-brown with dark wavy bars, a dark bar under the eye and red
#                fins. Its eyes glow faintly red, the game's warning that it bites.
#
# Fish.gd wags `tail` (rotation.y) at the base of the tail fin, and bends the body with pose(): the body is skinned
# to a short spine of four bones (the head end stiff, the back three turning), so it curves into a C to turn and
# sends a wave down to the tail as it swims, as a real fish does.

enum { PUMPKINSEED, SHINER, PERCH, PICKEREL }

const KINDS := {
	PUMPKINSEED: {"len": 1.5, "h": 0.46, "w": 0.15, "head": 0.3, "fork": 0.15,
		"back": Color(0.4, 0.38, 0.18), "side": Color(0.85, 0.62, 0.22), "belly": Color(1.0, 0.55, 0.15),
		"fin": Color(0.75, 0.62, 0.3), "metal": 0.15},
	SHINER: {"len": 1.6, "h": 0.25, "w": 0.13, "head": 0.24, "fork": 0.6,
		"back": Color(0.3, 0.45, 0.42), "side": Color(0.85, 0.87, 0.88), "belly": Color(0.95, 0.95, 0.93),
		"fin": Color(0.8, 0.82, 0.8), "metal": 0.6},
	PERCH: {"len": 1.7, "h": 0.28, "w": 0.15, "head": 0.27, "fork": 0.4,
		"back": Color(0.35, 0.38, 0.15), "side": Color(0.85, 0.75, 0.25), "belly": Color(0.95, 0.92, 0.75),
		"fin": Color(0.9, 0.5, 0.15), "metal": 0.2},
	PICKEREL: {"len": 2.1, "h": 0.2, "w": 0.16, "head": 0.3, "fork": 0.35,
		"back": Color(0.24, 0.24, 0.12), "side": Color(0.48, 0.42, 0.22), "belly": Color(0.85, 0.82, 0.65),
		"fin": Color(0.8, 0.2, 0.1), "metal": 0.1},
}

@export var kind := PUMPKINSEED
var K: Dictionary
var tail: Node3D
var skin_mat: StandardMaterial3D
var fin_mat: StandardMaterial3D
var L := 1.5
var body: MeshInstance3D
var skel: Skeleton3D
const SPINE := [0.3, 0.5, 0.68, 0.85]    # where the bones turn, along the body (t, 0 snout to 1 tail base)
static var skinned := {}                 # kind -> the body mesh with its bone weights, shared

func _ready() -> void:
	BugParts.begin("fish%d" % kind)
	K = KINDS[kind]
	L = K["len"]
	skin_mat = BugParts.chitin(Color.WHITE, 0.28, 0.6, float(K["metal"]), 16.0)
	skin_mat.detail_normal = BugParts.scales()   # fine scales over the patchy skin (bug_parts.gd weather)
	fin_mat = BugParts.membrane(Color.WHITE, 0.6)
	build_body()
	build_head()
	BugParts.end()
	build_fins()
	rig()

# Body height and width along the body (t = 0 snout, 1 tail base).
func height(t: float) -> float:
	var h: float = K["h"]
	match kind:
		PUMPKINSEED:
			return h * sqrt(maxf(sin(PI * clampf(t * 0.92 + 0.04, 0.0, 1.0)), 0.0)) * lerpf(1.0, 0.32, smoothstep(0.55, 1.0, t))
		PICKEREL:
			return h * pow(maxf(sin(PI * clampf(t * 0.95 + 0.03, 0.0, 1.0)), 0.0), 0.35) * lerpf(1.0, 0.45, smoothstep(0.75, 1.0, t)) * lerpf(0.55, 1.0, smoothstep(0.0, 0.25, t))
		_:
			return h * pow(maxf(sin(PI * clampf(t * 0.95 + 0.03, 0.0, 1.0)), 0.0), 0.55) * lerpf(1.0, 0.4, smoothstep(0.6, 1.0, t))

func width(t: float) -> float:
	var w: float = K["w"]
	return w * sqrt(maxf(sin(PI * clampf(t * 0.95 + 0.03, 0.0, 1.0)), 0.0)) * lerpf(1.0, 0.45, smoothstep(0.6, 1.0, t))

func z_at(t: float) -> float:
	return lerpf(-L * 0.5, L * 0.5, t)

func build_body() -> void:
	var back: Color = K["back"]
	var side: Color = K["side"]
	var belly: Color = K["belly"]
	var head_t: float = K["head"]
	var mesh := BugParts.shape(60, 32,
		func(t: float) -> Vector3:
			var y := 0.0
			if kind == PICKEREL:
				y = -0.03 * (1.0 - smoothstep(0.0, 0.2, t))   # the snout sits low
			return Vector3(0, y, z_at(t)),
		func(t: float) -> Vector2: return Vector2(width(t), height(t)),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var up := sin(a)
			# Counter-shading: dark back, coloured sides, pale belly.
			var c := side.lerp(back, smoothstep(0.2, 0.85, up)).lerp(belly, smoothstep(-0.2, -0.8, up))
			# The lateral line, a thin dark line along the upper side.
			c *= 1.0 - 0.18 * (1.0 - smoothstep(0.0, 0.03, absf(up - 0.35 + 0.15 * t)))
			match kind:
				PUMPKINSEED:
					# Blue-green spots and wavy blue lines on the cheek.
					var spot := pow(maxf(0.0, sin(t * 55.0) * sin(a * 9.0)), 6.0)
					c = c.lerp(Color(0.3, 0.55, 0.5), spot * smoothstep(-0.3, 0.3, up) * 0.6)
					if t < head_t:
						var wave := pow(maxf(0.0, sin(a * 7.0 + sin(t * 40.0))), 10.0)
						c = c.lerp(Color(0.2, 0.45, 0.85), wave * 0.8)
				PERCH:
					# Six or seven dark vertical bars, tapering down the sides.
					var bar := pow(maxf(0.0, sin((t - head_t) * PI * 6.5)), 3.0) * (1.0 if t >= head_t else 0.0) * smoothstep(-0.3, 0.4, up)
					c = c.lerp(back * 0.6, bar * 0.75)
				PICKEREL:
					var wavy := pow(maxf(0.0, sin(t * 48.0 + sin(a * 5.0) * 1.5)), 4.0) * smoothstep(-0.4, 0.2, up) * (1.0 if t >= head_t else 0.0)
					c = c.lerp(back * 0.55, wavy * 0.7)
				SHINER:
					c = c.lerp(Color(0.55, 0.6, 0.65), (1.0 - smoothstep(0.0, 0.1, absf(up - 0.1))) * 0.3)
			# The gill cover's back edge.
			c *= 1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.012, absf(t - head_t + 0.04 * up)))
			return c, 2.0)
	body = BugParts.add(self, mesh, skin_mat)

func build_head() -> void:
	var head_t: float = K["head"]
	var eye_t := head_t * 0.45
	if kind == PICKEREL:
		eye_t = head_t * 0.7
	var ez := z_at(eye_t)
	var eh := height(eye_t)
	var ew := width(eye_t)
	var r := clampf(eh * 0.32, 0.05, 0.085)
	var iris := StandardMaterial3D.new()
	iris.albedo_color = Color(0.75, 0.6, 0.25) if kind != SHINER else Color(0.85, 0.85, 0.8)
	iris.metallic = 0.5
	iris.roughness = 0.3
	var pupil := BugParts.eye(Color(0.02, 0.02, 0.02))
	if kind == PICKEREL:
		pupil = BugParts.eye(Color(0.5, 0.05, 0.03), Color(1.0, 0.1, 0.05), 1.2)
	for s in [-1.0, 1.0]:
		var e := BugParts.add(self, BugParts.ellipsoid(r * 0.35, r, r, Color.WHITE, 16, 10), iris, Vector3(s * ew * 0.82, eh * 0.35, ez))
		e.rotation.y = s * 0.1
		BugParts.add(self, BugParts.ellipsoid(r * 0.3, r * 0.6, r * 0.6, Color.WHITE, 12, 8), pupil, Vector3(s * (ew * 0.82 + r * 0.12), eh * 0.35, ez - r * 0.05))
		if kind == PUMPKINSEED:
			# The black ear flap with a red spot at its tip.
			BugParts.add(self, BugParts.ellipsoid(0.02, 0.06, 0.07, Color(0.05, 0.05, 0.05)), skin_mat, Vector3(s * width(head_t) * 0.95, height(head_t) * 0.15, z_at(head_t) + 0.02))
			BugParts.add(self, BugParts.ellipsoid(0.02, 0.025, 0.025, Color(0.9, 0.15, 0.08)), skin_mat, Vector3(s * width(head_t) * 0.97, height(head_t) * 0.15, z_at(head_t) + 0.08))
		if kind == PICKEREL:
			# The dark bar below the eye.
			var bar := BugParts.add(self, BugParts.ellipsoid(0.012, 0.09, 0.025, Color(0.08, 0.07, 0.05)), skin_mat, Vector3(s * ew * 0.9, eh * 0.0 - 0.03, ez + 0.01))
			bar.rotation.x = 0.2
	# The mouth.
	var front := z_at(0.0)
	BugParts.add(self, BugParts.ellipsoid(width(0.03) * 0.8, 0.02, 0.05, Color(0.15, 0.08, 0.06)), skin_mat, Vector3(0, -height(0.03) * 0.3, front + 0.04))
	if kind == PICKEREL:
		# Needle teeth along the long jaws.
		var tooth_mat := BugParts.chitin(Color(0.95, 0.93, 0.85), 0.3, 0.5)
		for k in 7:
			for s in [-1.0, 1.0]:
				var z := front + 0.05 + 0.05 * float(k)
				var t := BugParts.add(self, BugParts.limb(0.05, [0.0, 0.012, 1.0, 0.001], Color.WHITE), tooth_mat)
				BugParts.place(t, Vector3(s * width((z - front) / L) * 0.75, -height(0.05) * 0.45, z), Vector3(s * width((z - front) / L) * 0.7, -height(0.05) * 0.45 + 0.045, z - 0.01))

# A fin from an outline in its own plane (x = along the fin's height, y = along the body), with rays.
func fin(outline: PackedVector2Array, col: Color, rays: float, spot: Vector2 = Vector2(-9, -9)) -> ArrayMesh:
	return BugParts.sheet(outline, func(p: Vector2) -> Color:
		var ray := pow(absf(sin(p.y * rays)), 10.0)
		var c := col.lerp(col * 0.55, ray)
		var a := 0.62 + 0.3 * ray
		if p.distance_to(spot) < 0.07:
			c = Color(0.08, 0.06, 0.05)
			a = 0.95
		return Color(c.r, c.g, c.b, a))

func build_fins() -> void:
	var col: Color = K["fin"]
	var head_t: float = K["head"]
	var h0: float = K["h"]
	# Dorsal fin(s), standing up along the back (the fin's plane is vertical: x -> up).
	var dorsal := Node3D.new()
	dorsal.name = "dorsal"
	dorsal.rotation.z = PI * 0.5
	add_child(dorsal)
	var outs: Array = []
	match kind:
		PUMPKINSEED:
			outs.append([z_at(0.32), z_at(0.82), 0.22, 0.3])
		PERCH:
			outs.append([z_at(0.3), z_at(0.55), 0.24, 0.0])
			outs.append([z_at(0.6), z_at(0.8), 0.18, 0.0])
		SHINER:
			outs.append([z_at(0.42), z_at(0.6), 0.2, 0.0])
		PICKEREL:
			outs.append([z_at(0.68), z_at(0.84), 0.16, 0.0])
	var first := true
	for o: Array in outs:
		var za: float = o[0]
		var zb: float = o[1]
		var top: float = o[2]
		var base_y := height((za - z_at(0.0)) / L) * 0.92
		var ol := PackedVector2Array([Vector2(base_y - 0.02, za), Vector2(base_y + top, za + (zb - za) * 0.25), Vector2(base_y + top * 0.85, za + (zb - za) * 0.6), Vector2(base_y + top * 0.4, zb), Vector2(base_y - 0.02, zb)])
		var spot := Vector2(-9, -9)
		if kind == PERCH and first:
			spot = Vector2(base_y + top * 0.5, za + (zb - za) * 0.8)
		BugParts.add(dorsal, fin(ol, col, 70.0, spot), fin_mat)
		first = false
	# Anal fin underneath (the plane is vertical too, pointing down).
	var anal := Node3D.new()
	anal.name = "anal"
	anal.rotation.z = -PI * 0.5
	add_child(anal)
	var az0 := z_at(0.6 if kind != PICKEREL else 0.7)
	var az1 := z_at(0.82)
	var by := height(0.7) * 0.9
	BugParts.add(anal, fin(PackedVector2Array([Vector2(by - 0.02, az0), Vector2(by + 0.16, az0 + 0.06), Vector2(by + 0.1, az1), Vector2(by - 0.02, az1)]), col, 70.0), fin_mat)
	# Pelvic and pectoral fins, angled out from the sides.
	for s in [-1.0, 1.0]:
		var pel := Node3D.new()
		pel.position = Vector3(s * width(0.35) * 0.5, -height(0.35) * 0.85, 0)
		pel.rotation = Vector3(0, 0, s * -0.9)
		add_child(pel)
		var pz := z_at(0.35 if kind != PICKEREL else 0.55)
		BugParts.add(pel, fin(PackedVector2Array([Vector2(0, pz), Vector2(0.2 * s, pz + 0.1), Vector2(0.12 * s, pz + 0.22), Vector2(0, pz + 0.14)]), col, 70.0), fin_mat)
		var pec := Node3D.new()
		pec.position = Vector3(s * width(head_t + 0.05), -height(head_t) * 0.2, z_at(head_t + 0.04))
		pec.rotation = Vector3(0.2, s * 0.6, s * -0.3)
		add_child(pec)
		var pl := 0.28 if kind == PUMPKINSEED else 0.2
		BugParts.add(pec, fin(PackedVector2Array([Vector2(0, -0.02), Vector2(pl * s, 0.04), Vector2(pl * 0.8 * s, 0.16), Vector2(0, 0.08)]), col.lerp(Color(0.9, 0.85, 0.7), 0.3), 90.0), fin_mat)
	# The tail fin, on its own pivot so Fish.gd can wag it.
	tail = Node3D.new()
	tail.position = Vector3(0, 0, z_at(0.93))
	add_child(tail)
	var ped_h := height(0.96)
	BugParts.add(tail, BugParts.ellipsoid(width(0.97), ped_h, 0.12, K["side"]), skin_mat, Vector3(0, 0, 0.05))
	var fork: float = K["fork"]
	var span := h0 * (0.95 if kind == PUMPKINSEED else 1.4)
	var tl := 0.42 if kind != PICKEREL else 0.38
	var tail_plane := Node3D.new()
	tail_plane.rotation.z = PI * 0.5
	tail.add_child(tail_plane)
	var ol2 := PackedVector2Array([
		Vector2(-ped_h * 0.8, 0.08), Vector2(-span, 0.08 + tl), Vector2(-span * (1.0 - fork) * 0.35, 0.08 + tl * (1.0 - fork * 0.55)),
		Vector2(0.0, 0.08 + tl * (1.0 - fork * 0.75)),
		Vector2(span * (1.0 - fork) * 0.35, 0.08 + tl * (1.0 - fork * 0.55)), Vector2(span, 0.08 + tl), Vector2(ped_h * 0.8, 0.08)])
	BugParts.add(tail_plane, fin(ol2, col, 60.0), fin_mat)

# ---------- The spine ----------

func spine_z(i: int) -> float:
	return z_at(SPINE[i])

# Each point of the body follows the bones around it: fully the nearest bone in the middle of its piece, blending
# into the next across each joint, so the skin bends smoothly.
func weights_at(z: float) -> Array:
	var centres: Array = [spine_z(0)]
	for i in range(1, 4):
		var end := spine_z(i + 1) if i < 3 else z_at(1.0)
		centres.append((spine_z(i) + end) * 0.5)
	if z <= centres[0]:
		return [0, 0, 1.0]
	for i in 3:
		if z <= centres[i + 1]:
			var u := (z - float(centres[i])) / (float(centres[i + 1]) - float(centres[i]))
			u = u * u * (3.0 - 2.0 * u)
			return [i, i + 1, u]
	return [3, 3, 1.0]

func skinned_body(src: Mesh) -> ArrayMesh:
	if skinned.has(kind):
		return skinned[kind]
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var a := src.surface_get_arrays(si)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var ws := PackedFloat32Array()
		bones.resize(vs.size() * 4)
		ws.resize(vs.size() * 4)
		for i in vs.size():
			var w := weights_at(vs[i].z)
			bones[i * 4] = w[0]
			bones[i * 4 + 1] = w[1]
			ws[i * 4] = 1.0 - float(w[2])
			ws[i * 4 + 1] = float(w[2])
		a[Mesh.ARRAY_BONES] = bones
		a[Mesh.ARRAY_WEIGHTS] = ws
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	skinned[kind] = out
	return out

func rig() -> void:
	skel = Skeleton3D.new()
	skel.name = "Spine"
	add_child(skel)
	var skin := Skin.new()
	for i in 4:
		skel.add_bone("b%d" % i)
		var rest := Transform3D(Basis.IDENTITY, Vector3(0, 0, spine_z(i) - (spine_z(i - 1) if i > 0 else 0.0)))
		if i > 0:
			skel.set_bone_parent(i, i - 1)
		skel.set_bone_rest(i, rest)
		skel.set_bone_pose(i, rest)
		skin.add_bind(i, Transform3D(Basis.IDENTITY, Vector3(0, 0, -spine_z(i))))
	body.mesh = skinned_body(body.mesh)
	body.skin = skin
	body.skeleton = NodePath("../Spine")
	# The fins and the tail ride on the bone under them.
	for pair: Array in [[tail, 3], [find_fin("dorsal"), 1], [find_fin("anal"), 2]]:
		var n: Node3D = pair[0]
		if n == null:
			continue
		var at := BoneAttachment3D.new()
		at.bone_idx = int(pair[1])
		skel.add_child(at)
		var xf := Transform3D(Basis.IDENTITY, Vector3(0, 0, spine_z(int(pair[1]))))
		var keep := n.transform
		remove_child(n)
		at.add_child(n)
		n.transform = xf.affine_inverse() * keep

func find_fin(fin_name: String) -> Node3D:
	return get_node_or_null(fin_name) as Node3D

# bend: how far the body curves, head to tail (radians; + swings the tail to the right). wave: the swimming
# wave's phase; amp: its size.
func pose(bend: float, wave: float, amp: float) -> void:
	if skel == null:
		return
	for i in range(1, 4):
		var k := float(i) / 3.0
		var a := bend / 3.0 + amp * k * sin(wave - float(i) * 0.9)
		skel.set_bone_pose_rotation(i, Quaternion(Vector3.UP, a))
