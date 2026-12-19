class_name TermiteModel
extends Node3D

# Termite bodies, built in code and modelled on mound-building termites (Macrotermes). Three castes:
#   WORKER   pale, soft and blind. A round tan head with a bulging "nose" (postclypeus) and short
#            chewing jaws, a narrow three-part thorax, and a broad, blunt abdomen whose thin skin
#            shows the dark gut inside.
#   SOLDIER  blind, with a huge, hard, sub-rectangular orange-brown head (about 1.5 times as long as
#            broad), long dark sabre jaws that curve in and cross at the tips, and a smaller body.
#   QUEEN    a small brown head with eyes and ocelli, wing scars on the thorax, and an enormous
#            swollen abdomen: pale stretched skin with the brown back plates (tergites) pulled far
#            apart into islands. Her body ripples slowly.
#
# How termites differ from ants, all modelled here: straight antennae made of a string of beads
# (no elbow), no pinched waist (the thorax joins the abdomen broadly), a blunt abdomen tip with two
# tiny cerci, and four-part feet. Workers and soldiers have no eyes.
#
# Mesh building and leg placement reuse AntModel's tools. The model's ground is at y = GROUND in its
# own space; a creature positions and scales it so the feet touch its own ground.

enum { WORKER, SOLDIER, QUEEN }

const GROUND := -0.4
const STRIDE := 0.3
const DUTY := 0.56
const STEP_HEIGHT := 0.08
const REACH := 0.82

# Colours. The soft materials are tinted by vertex colours (multipliers on the base colour).
const SOFT_BASE := Color(0.93, 0.86, 0.7)      # pale cream skin
const HARD_BASE := Color(0.78, 0.42, 0.14)     # sclerotised orange-brown (soldier head)
const C_SKIN := Color(1, 1, 1)
const C_GUT := Color(0.42, 0.38, 0.33)         # the dark gut showing through
const C_LINE := Color(0.82, 0.76, 0.66)        # segment lines
const C_TAN := Color(0.84, 0.6, 0.32)          # worker head (amber), legs of soldiers
const C_JAW := Color(0.22, 0.14, 0.1)
const W_HEAD := Color(1, 1, 1)                 # (a worker's head has its own pale brown material, head_mat)
const C_BROWN := Color(0.42, 0.24, 0.12)        # queen head, thorax and back plates
const C_MEMBRANE := Color(1.06, 0.97, 0.82)

# Proportions after Macrotermes: a worker's head is big and round (as broad as its thorax), its abdomen a plump,
# banded oval; a soldier's head is a massive glossy box. Legs are short and stout, the body carried low.
const CASTES := {
	WORKER: {"head_len": 0.3, "head_w": 0.215, "head_h": 0.17, "abd_len": 0.72, "abd_w": 0.27, "abd_h": 0.2,
		"legs": [[0.22, 0.22, 0.14], [0.24, 0.24, 0.15], [0.28, 0.3, 0.17]], "leg_r": 0.042, "beads": 15, "antenna": 0.46,
		"jaw": 0.09},
	SOLDIER: {"head_len": 0.6, "head_w": 0.25, "head_h": 0.2, "abd_len": 0.66, "abd_w": 0.24, "abd_h": 0.18,
		"legs": [[0.28, 0.28, 0.16], [0.3, 0.3, 0.17], [0.34, 0.36, 0.19]], "leg_r": 0.045, "beads": 17, "antenna": 0.5,
		"jaw": 0.44},
	QUEEN: {"head_len": 0.32, "head_w": 0.155, "head_h": 0.12, "abd_len": 4.0, "abd_w": 0.85, "abd_h": 0.74,
		"legs": [[0.26, 0.26, 0.16], [0.28, 0.28, 0.17], [0.3, 0.3, 0.18]], "leg_r": 0.03, "beads": 19, "antenna": 0.48,
		"jaw": 0.09},
}

@export var caste := WORKER
var P: Dictionary
var soft_mat: StandardMaterial3D     # cream skin: thorax, abdomen, legs
var hard_mat: StandardMaterial3D     # sclerotised head capsule
var jaw_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
var hair_mat: StandardMaterial3D

var head_pivot: Node3D
var neck: MeshInstance3D             # the soft neck between thorax and head: it stretches when the head thrusts
const NECK_FROM := Vector3(0, -0.005, -0.4)   # where it leaves the thorax
var lunge_offset := Vector3.ZERO     # how far the lunge has moved the model from where its creature put it
var abdomen_pivot: Node3D
var head_rest := Vector3.ZERO
var lunge := 0.0                     # a soldier's bite thrusts the head forward (set by its script)
var jaw_prepare := 0.0
var drum := 0.0                      # a soldier drumming the alarm bangs its head on the floor (set by its script)
var antennae: Array = []             # {side, root, segs, lens}
var mandibles: Array = []
var legs: Array = []
var walk_phase := 0.0
var time := 0.0

func _ready() -> void:
	P = CASTES[caste]
	make_materials()
	BugParts.begin("termite%d" % caste)   # every termite of a caste shares its meshes
	build_thorax()
	build_head()
	build_abdomen()
	for i in 6:
		build_leg(i)
	BugParts.end()
	time = randf() * 10.0
	animate(0.0, 0.0)

# ---------- Materials ----------

func make_materials() -> void:
	soft_mat = StandardMaterial3D.new()
	soft_mat.albedo_color = SOFT_BASE
	soft_mat.vertex_color_use_as_albedo = true
	soft_mat.roughness = 0.5
	soft_mat.metallic_specular = 0.45
	# Thin living skin: light scatters inside it and glows through from behind.
	soft_mat.subsurf_scatter_enabled = true
	soft_mat.subsurf_scatter_strength = 0.35
	soft_mat.backlight_enabled = true
	soft_mat.backlight = Color(0.45, 0.32, 0.18)
	soft_mat.rim_enabled = true
	soft_mat.rim = 0.12
	soft_mat.rim_tint = 0.6
	soft_mat.normal_texture = BugParts.wrinkles()
	BugParts.weather(soft_mat, true, 5.0)   # patchy colour and shine, see bug_parts.gd

	hard_mat = StandardMaterial3D.new()
	hard_mat.albedo_color = HARD_BASE
	hard_mat.vertex_color_use_as_albedo = true
	hard_mat.roughness = 0.42
	hard_mat.clearcoat_enabled = true
	hard_mat.clearcoat = 0.5
	hard_mat.clearcoat_roughness = 0.18
	BugParts.weather(hard_mat, false, 6.0)
	hard_mat.rim_enabled = true
	hard_mat.rim = 0.15

	jaw_mat = StandardMaterial3D.new()
	jaw_mat.albedo_color = Color(0.2, 0.11, 0.06)
	jaw_mat.vertex_color_use_as_albedo = true
	jaw_mat.roughness = 0.3
	jaw_mat.clearcoat_enabled = true
	jaw_mat.clearcoat = 0.6
	BugParts.weather(jaw_mat)

	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.06, 0.05, 0.04)
	eye_mat.roughness = 0.2
	eye_mat.clearcoat_enabled = true
	eye_mat.clearcoat = 1.0

	hair_mat = StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.85, 0.75, 0.55)
	hair_mat.roughness = 0.5
	hair_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

# ---------- Mesh building ----------

# Like AntModel.loft, but the colour of each vertex can depend on where it is round the ring.
# colfn(t, angle, ring_colour) -> Color, where t is the ring's "t" (0..1) and angle 0 points to +X
# and PI/2 straight up.
static func loftc(rings: Array, around: int, colfn: Callable, power: float = 2.0) -> ArrayMesh:
	var key := BugParts._key()
	if key != "" and BugParts._cache.has(key):
		return BugParts._cache[key]
	var mesh := _loftc(rings, around, colfn, power)
	if key != "":
		BugParts._cache[key] = mesh
	return mesh

static func _loftc(rings: Array, around: int, colfn: Callable, power: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := 2.0 / power
	for r: Dictionary in rings:
		var c: Vector3 = r["c"]
		var rx := maxf(float(r["rx"]), 0.0004)
		var ry := maxf(float(r["ry"]), 0.0004)
		for j in around:
			var a := TAU * float(j) / float(around)
			var ca := cos(a)
			var sa := sin(a)
			st.set_color(colfn.call(float(r.get("t", 0.0)), a, r["col"]))
			st.add_vertex(c + Vector3(signf(ca) * pow(absf(ca), e) * rx, signf(sa) * pow(absf(sa), e) * ry, 0.0))
	var first: Dictionary = rings[0]
	var last: Dictionary = rings[rings.size() - 1]
	var dz_front := (first["c"] as Vector3).z - (rings[1]["c"] as Vector3).z
	var dz_back := (last["c"] as Vector3).z - (rings[rings.size() - 2]["c"] as Vector3).z
	st.set_color(colfn.call(float(first.get("t", 0.0)), PI * 0.5, first["col"]))
	st.add_vertex((first["c"] as Vector3) + Vector3(0, 0, dz_front * 0.35))
	st.set_color(colfn.call(float(last.get("t", 1.0)), PI * 0.5, last["col"]))
	st.add_vertex((last["c"] as Vector3) + Vector3(0, 0, dz_back * 0.35))
	var n := rings.size()
	var pole_a := n * around
	var pole_b := pole_a + 1
	var flip := (last["c"] as Vector3).z > (first["c"] as Vector3).z
	var tris := PackedInt32Array()
	for i in n - 1:
		for j in around:
			var a := i * around + j
			var b := i * around + (j + 1) % around
			var c := (i + 1) * around + j
			var d := (i + 1) * around + (j + 1) % around
			tris.append_array([a, b, c, b, d, c])
	for j in around:
		var base := (n - 1) * around
		tris.append_array([pole_a, (j + 1) % around, j, pole_b, base + j, base + (j + 1) % around])
	for t in range(0, tris.size(), 3):
		if flip:
			st.add_index(tris[t]); st.add_index(tris[t + 2]); st.add_index(tris[t + 1])
		else:
			st.add_index(tris[t]); st.add_index(tris[t + 1]); st.add_index(tris[t + 2])
	st.generate_normals()
	return st.commit()

static func plain(_t: float, _a: float, col: Color) -> Color:
	return col

func add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

# An ellipsoid-ish blob: rx, ry, rz half sizes.
static func blob(rx: float, ry: float, rz: float, col: Color, around: int = 14) -> ArrayMesh:
	var rs: Array = []
	for i in 11:
		var t := float(i) / 10.0
		var r := sqrt(sin(PI * t))
		rs.append({"c": Vector3(0, 0, lerpf(rz, -rz, t)), "rx": rx * r, "ry": ry * r, "col": col})
	return AntModel.loft(rs, around)

# ---------- Thorax ----------

# The three thorax plates, front to back, as [z0, z1, half width, half height].
func thorax_plates() -> Array:
	var w := 1.0
	if caste == SOLDIER:
		w = 1.15
	# A broad saddle-shaped pronotum, then two plates that widen back into the abdomen: no waist anywhere.
	return [[-0.43, -0.27, 0.19 * w, 0.075], [-0.28, -0.13, 0.155 * w, 0.085], [-0.14, 0.02, 0.18 * w, 0.095]]

func build_thorax() -> void:
	var col := C_TAN * 1.15 if caste == SOLDIER else (C_BROWN * 1.3 if caste == QUEEN else C_SKIN)
	var i := 0
	for plate: Array in thorax_plates():
		var z0: float = plate[0]
		var z1: float = plate[1]
		var rx: float = plate[2]
		var ry: float = plate[3]
		var rs: Array = []
		for k in 13:
			var t := float(k) / 12.0
			var r := pow(sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)), 0.35)
			# The pronotum (first plate) is a saddle: its front edge curls up a little.
			var lift := 0.02 * (1.0 - t) if i == 0 else 0.0
			rs.append({"c": Vector3(0, 0.0 + lift, lerpf(z0, z1, t)), "rx": rx * r, "ry": ry * r, "col": col, "t": t})
		var colfn := func(_t: float, a: float, c: Color) -> Color:
			return c * lerpf(1.0, 0.86, maxf(0.0, -sin(a)))   # a little lighter on top, darker beneath
		add_mesh(self, loftc(rs, 20, colfn, 2.3), hard_mat if caste == QUEEN else soft_mat)
		i += 1
	if caste == QUEEN:
		# Wing scars on the mesothorax and metathorax: four small brown flaps left after she shed her wings.
		for side in [-1.0, 1.0]:
			for z: float in [-0.2, -0.06]:
				var scar := add_mesh(self, blob(0.06, 0.012, 0.035, C_BROWN), hard_mat, Vector3(side * 0.12, 0.06, z))
				scar.rotation = Vector3(0, side * 0.5, side * -0.3)

# ---------- Head ----------

func build_head() -> void:
	var hl: float = P["head_len"]
	var hw: float = P["head_w"]
	var hh: float = P["head_h"]
	head_rest = Vector3(0, 0.005, -0.44)
	head_pivot = Node3D.new()
	head_pivot.position = head_rest
	add_child(head_pivot)
	# The neck: a short soft collar of skin from the thorax into the back of the head, along -z, 1 unit long (it is
	# stretched to fit, so the head never comes loose from the body).
	var nr := minf(hw, hh) * 0.62
	var nrs: Array = []
	for k in 7:
		var t := float(k) / 6.0
		nrs.append({"c": Vector3(0, 0, -t), "rx": nr * lerpf(1.1, 0.95, t), "ry": nr * lerpf(0.9, 0.8, t), "col": C_MEMBRANE * 0.95})
	neck = add_mesh(self, AntModel.loft(nrs, 14), soft_mat)
	var rs: Array = []
	var steps := 26
	var box := 2.2
	for k in steps + 1:
		var t := float(k) / float(steps)
		var w: float
		var h: float
		if caste == SOLDIER:
			# Sub-rectangular, slightly narrower at the front, darker toward the jaws.
			w = hw * sqrt(sin(PI * clampf(t * 0.92 + 0.04, 0.0, 1.0))) * lerpf(1.0, 0.86, smoothstep(0.4, 1.0, t))
			h = hh * sqrt(sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0))) * lerpf(1.0, 0.8, t)
			box = 2.8
		else:
			# Round and full, a little flattened, broadest behind the middle.
			var r := pow(sin(PI * clampf(t * 0.94 + 0.03, 0.0, 1.0)), 0.42)
			w = hw * r * lerpf(1.0, 0.9, smoothstep(0.55, 1.0, t))
			h = hh * r
		var col := C_SKIN
		if caste == WORKER:
			col = W_HEAD.lerp(W_HEAD * 1.12, smoothstep(0.0, 0.5, t))   # pale brown, paler toward the face
		elif caste == SOLDIER:
			col = Color(1.15, 1.1, 1.05).lerp(Color(0.72, 0.6, 0.55), smoothstep(0.6, 1.0, t))
		else:
			col = C_BROWN * 1.6
		rs.append({"c": Vector3(0, -0.01 - 0.03 * t, -hl * t), "rx": w, "ry": h, "col": col, "t": t})
	# The head capsule is hard and glossy in every caste: a worker's pale brown, a soldier's orange-brown.
	var head_mat := hard_mat
	if caste == WORKER:
		head_mat = hard_mat.duplicate()
		head_mat.albedo_color = Color(0.8, 0.6, 0.38)
	add_mesh(head_pivot, AntModel.loft(rs, 26, box), head_mat)
	if caste == SOLDIER:
		# A few long hairs on the head capsule.
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = AntModel.hair_mesh()
		mm.instance_count = 24
		for k in 24:
			var t := rng.randf_range(0.15, 0.85)
			var ang := rng.randf_range(0.3, PI - 0.3)
			var pos := Vector3(cos(ang) * hw * 0.95, sin(ang) * hh * 0.95 - 0.01 - 0.03 * t, -hl * t)
			var up := Vector3(cos(ang), sin(ang), 0.3).normalized()
			var xb := up.cross(Vector3.FORWARD).normalized()
			mm.set_instance_transform(k, Transform3D(Basis(xb, up * rng.randf_range(0.04, 0.07), xb.cross(up).normalized()), pos))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = hair_mat
		head_pivot.add_child(mmi)

	# Workers: the bulging postclypeus ("nose") over the jaws. Soldiers: the small labrum between the jaws.
	if caste == WORKER:
		add_mesh(head_pivot, blob(0.085, 0.05, 0.06, W_HEAD * 1.12), head_mat, Vector3(0, 0.01, -hl * 0.94))
		# The Y-shaped suture (the moulting line) on top of the head: a darker line.
		for side in [-1.0, 1.0]:
			var su := add_mesh(head_pivot, blob(0.006, 0.004, 0.06, W_HEAD * 0.6), head_mat, Vector3(side * 0.035, hh * 0.97, -hl * 0.55))
			su.rotation.y = side * 0.6
		add_mesh(head_pivot, blob(0.006, 0.004, 0.05, W_HEAD * 0.6), head_mat, Vector3(0, hh * 0.98, -hl * 0.3))
	elif caste == SOLDIER:
		var lab := add_mesh(head_pivot, blob(0.05, 0.015, 0.06, Color(1.4, 1.3, 1.1)), soft_mat, Vector3(0, -0.06, -hl - 0.03))
		lab.rotation.x = 0.2

	# Eyes and ocelli: only the queen (a former winged reproductive) has them.
	if caste == QUEEN:
		for side in [-1.0, 1.0]:
			var e := add_mesh(head_pivot, blob(0.03, 0.04, 0.05, Color.WHITE), eye_mat, Vector3(side * hw * 0.88, 0.02, -hl * 0.45))
			e.rotation.z = side * -0.3
			add_mesh(head_pivot, blob(0.012, 0.01, 0.012, Color.WHITE), eye_mat, Vector3(side * hw * 0.5, hh * 0.9, -hl * 0.4))

	# Mandibles.
	var jl: float = P["jaw"]
	for side in [-1.0, 1.0]:
		var jp := Node3D.new()
		head_pivot.add_child(jp)
		var jr: Array = []
		if caste == SOLDIER:
			# Long sabres: straight out from the head, then curving in so the tips cross.
			jp.position = Vector3(side * hw * 0.42, -0.07, -hl * 0.97)
			for k in 17:
				var t := float(k) / 16.0
				var w := lerpf(0.05, 0.008, pow(t, 0.7))
				jr.append({"c": Vector3(-side * 0.11 * pow(t, 2.4), 0.01 * sin(PI * t), -jl * t), "rx": w, "ry": w * 0.55, "col": Color(1.3, 1.2, 1.1).lerp(Color(0.8, 0.8, 0.8), t)})
		else:
			jp.position = Vector3(side * hw * 0.35, -0.06, -P["head_len"] * 0.98)
			for k in 9:
				var t := float(k) / 8.0
				var w := lerpf(0.03, 0.008, t)
				jr.append({"c": Vector3(-side * 0.03 * t * t, 0.0, -jl * t), "rx": w, "ry": w * 0.6, "col": Color(1.6, 1.4, 1.2)})
		add_mesh(jp, AntModel.loft(jr, 10, 2.4), jaw_mat)
		mandibles.append(jp)

	# Antennae: a straight string of round beads, no elbow.
	var count: int = P["beads"]
	var total: float = P["antenna"]
	for side in [-1.0, 1.0]:
		var root := MultiMeshInstance3D.new()
		var at := 0.72 if caste == SOLDIER else 0.62
		root.position = Vector3(side * hw * 0.78, 0.0, -hl * at)
		head_pivot.add_child(root)
		# All beads have the same profile. Scale one mesh along the
		# individual segment axes while keeping the full articulated sweep.
		var col := C_TAN * (1.25 if caste == WORKER else 1.0)
		if caste == QUEEN:
			col = C_BROWN * 1.8
		var segs := MultiMesh.new()
		segs.transform_format = MultiMesh.TRANSFORM_3D
		segs.mesh = AntModel.limb(1.0, [0.0, 1.0, 1.0, 1.0], col, col * 1.2, 1, 6, 8, 1.0, 0.55)
		segs.instance_count = count
		root.multimesh = segs
		root.material_override = soft_mat if caste == WORKER else hard_mat
		var scales := PackedVector3Array()
		for k in count:
			var l := total / float(count) * (1.6 if k == 0 else (1.15 if k == 1 else 1.0))
			var r := lerpf(0.022, 0.016, float(k) / float(count)) * (1.3 if k == 0 else 1.0)
			scales.append(Vector3(r, r, l))
		antennae.append({"side": side, "root": root, "segs": segs, "scales": scales})

# ---------- Abdomen ----------

func build_abdomen() -> void:
	var al: float = P["abd_len"]
	var aw: float = P["abd_w"]
	var ah: float = P["abd_h"]
	abdomen_pivot = Node3D.new()
	abdomen_pivot.position = Vector3(0, 0, 0.0)
	add_child(abdomen_pivot)
	var segments := 10
	var rs: Array = []
	var steps := 160 if caste == QUEEN else 80
	var queen := caste == QUEEN
	var yc := 0.0
	if queen:
		yc = GROUND + ah * 0.96   # her abdomen rests on the ground
	for k in steps + 1:
		var t := float(k) / float(steps)
		var shape: float
		if queen:
			# A long sausage: narrow where it joins the thorax, swollen and even, rounded off at the end.
			# A long, lumpy sausage: it tapers gradually toward the thorax and rounds off at the end.
			shape = lerpf(0.2, 1.0, sqrt(smoothstep(0.0, 0.3, t))) * sqrt(1.0 - pow(maxf(0.0, (t - 0.8) / 0.2), 2.0))
			shape *= 1.0 + 0.035 * sin(TAU * t * 2.3 + 1.0) + 0.02 * sin(TAU * t * 5.1)
		else:
			# Broad from the start (no waist), widest around the middle, blunt at the tip.
			shape = sqrt(smoothstep(-0.2, 0.2, t)) * sqrt(1.0 - pow(maxf(0.0, (t - 0.7) / 0.3), 2.2))
			shape = maxf(shape, 0.0)
		# A shallow groove at every segment boundary.
		var seg_f := fposmod(t * float(segments), 1.0)
		var groove := exp(-pow(minf(seg_f, 1.0 - seg_f) / 0.05, 2.0))
		var r := shape * (1.0 - groove * (0.012 if queen else 0.05))
		var y := yc + (0.0 if queen else 0.03 * sin(PI * t) - 0.05 * t)
		if queen:
			y = yc * smoothstep(0.0, 0.12, t)
		rs.append({"c": Vector3(0, y, 0.0 + al * t), "rx": aw * r, "ry": ah * r, "col": C_SKIN.lerp(C_LINE, groove * 0.7), "t": t})
	var colfn: Callable
	if queen:
		colfn = func(t: float, a: float, c: Color) -> Color:
			# Brown back plates (tergites) and smaller belly plates (sternites), far apart on pale skin.
			var sf := fposmod(t * 10.0, 1.0)
			var on_plate := sf > 0.43 and sf < 0.57 and t > 0.1 and t < 0.92
			var up := sin(a)
			if on_plate and up > 0.5:
				return C_BROWN * lerpf(1.5, 0.95, smoothstep(0.5, 0.75, up))
			if on_plate and up < -0.75:
				return C_BROWN * 1.8
			return C_MEMBRANE * lerpf(0.9, 1.0, up * 0.5 + 0.5)
	else:
		colfn = func(t: float, a: float, c: Color) -> Color:
			# The dark gut shows through the thin skin on top, strongest in the middle of the abdomen, and each
			# segment's back plate (tergite) is a faint tan band, darkest at its hind edge.
			var up := sin(a)
			var gut := smoothstep(0.15, 0.85, up) * smoothstep(0.05, 0.25, t) * (1.0 - smoothstep(0.75, 0.95, t))
			var sf := fposmod(t * 10.0, 1.0)
			var band := smoothstep(-0.1, 0.4, up) * smoothstep(0.55, 0.95, sf) * 0.35
			return c.lerp(C_GUT, gut * 0.7).lerp(C_TAN * 0.8, band) * lerpf(0.88, 1.0, up * 0.5 + 0.5)
	add_mesh(abdomen_pivot, loftc(rs, 40 if queen else 28, colfn), soft_mat)
	# Two tiny cerci at the blunt tip.
	var tip_z := al * 0.985
	var tip_y: float = rs[rs.size() - 1]["c"].y
	for side in [-1.0, 1.0]:
		var cl := 0.06 if not queen else 0.12
		var cer := add_mesh(abdomen_pivot, AntModel.limb(cl, [0.0, 0.012 * (2.0 if queen else 1.0), 1.0, 0.003], C_TAN, C_TAN), soft_mat)
		AntModel.place(cer, Vector3(side * 0.04 * (3.0 if queen else 1.0), tip_y - 0.01, tip_z), Vector3(side * 0.04 * (3.0 if queen else 1.0) + side * cl * 0.5, tip_y - 0.02, tip_z + cl * 0.85))
	# Sparse fine hairs.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + caste
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = AntModel.hair_mesh()
	var hairs := 50 if not queen else 0
	mm.instance_count = hairs
	for h in hairs:
		var k := rng.randi_range(4, rs.size() - 5)
		var ring: Dictionary = rs[k]
		var ang := rng.randf_range(0.0, PI)
		var pos := (ring["c"] as Vector3) + Vector3(cos(ang) * float(ring["rx"]), sin(ang) * float(ring["ry"]), 0.0)
		var up := (Vector3(cos(ang), sin(ang), 0.0) + Vector3(0, 0, 0.7)).normalized()
		var xb := up.cross(Vector3.FORWARD).normalized()
		mm.set_instance_transform(h, Transform3D(Basis(xb, up * rng.randf_range(0.02, 0.04), xb.cross(up).normalized()), pos))
	if hairs > 0:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = hair_mat
		abdomen_pivot.add_child(mmi)

# ---------- Legs ----------

func build_leg(i: int) -> void:
	var side := 1.0 if i % 2 == 0 else -1.0
	var row := floori(i / 2.0)
	var plates := thorax_plates()
	var plate: Array = plates[row]
	var base := Vector3(side * float(plate[2]) * 0.55, -float(plate[3]) * 0.7, (float(plate[0]) + float(plate[1])) * 0.5)
	var dims: Array = P["legs"][row]
	var lf: float = dims[0]
	var lt: float = dims[1]
	var ltar: float = dims[2]
	var lr: float = P["leg_r"]
	var coxa_dir := Vector3(0.55 * side, -0.8, [-0.25, 0.0, 0.25][row]).normalized()
	var coxa_len := 0.07
	var col := C_SKIN if caste != SOLDIER else C_TAN * 1.25
	if caste == QUEEN:
		col = C_BROWN * 1.7
	var mat := soft_mat
	var coxa := add_mesh(self, AntModel.limb(coxa_len, [0.0, lr * 1.3, 1.0, lr], col, col * 1.1, 0, 6, 10, 1.0, 0.6), mat)
	AntModel.place(coxa, base, base + coxa_dir * coxa_len)
	var hip := base + coxa_dir * coxa_len
	# Termite legs are short and stout, with a flattened femur.
	var femur := add_mesh(self, AntModel.limb(lf, [0.0, lr, 0.4, lr * 1.25, 1.0, lr * 0.8], col, col * 1.12, 0, 10, 10, 0.75, 0.6), mat)
	var tibia := add_mesh(self, AntModel.limb(lt, [0.0, lr * 0.75, 1.0, lr * 0.7], col, col * 1.12, 0, 10, 8, 1.0, 0.6), mat)
	var tarsus := add_mesh(self, AntModel.limb(ltar, [0.0, lr * 0.55, 1.0, lr * 0.4], col * 1.05, col * 1.2, 4, 16, 8, 1.0, 0.7), mat)
	for s2 in [-1.0, 1.0]:
		var claw := add_mesh(tarsus, AntModel.limb(0.025, [0.0, 0.005, 1.0, 0.001], C_JAW, C_JAW, 0, 4, 6), jaw_mat, Vector3(0, 0, -ltar + 0.004))
		claw.rotation = Vector3(0.5, s2 * 0.45, 0)
	var reach_angle: float = [0.7, -0.05, -0.75][row]
	var out := Vector3(cos(reach_angle) * side, 0.0, -sin(reach_angle)).normalized()
	var lo := 0.02
	var hi := 1.5
	for it in 22:
		var mid := (lo + hi) * 0.5
		var foot := Vector3(hip.x, GROUND, hip.z) + out * mid
		var ankle := foot - AntModel.tarsus_dir(hip, foot) * ltar
		if hip.distance_to(ankle) > REACH * (lf + lt):
			hi = mid
		else:
			lo = mid
	var rest := Vector3(hip.x, GROUND, hip.z) + out * lo
	var phase := 0.0 if (i == 0 or i == 3 or i == 4) else 0.5
	legs.append({"side": side, "hip": hip, "rest": rest, "lf": lf, "lt": lt, "ltar": ltar, "phase": phase,
		"femur": femur, "tibia": tibia, "tarsus": tarsus, "foot": rest})

func solve_leg(leg: Dictionary, foot: Vector3) -> void:
	var hip: Vector3 = leg["hip"]
	var lf: float = leg["lf"]
	var lt: float = leg["lt"]
	var ltar: float = leg["ltar"]
	var tdir := AntModel.tarsus_dir(hip, foot)
	var ankle := foot - tdir * ltar
	var to_ankle := ankle - hip
	var d := to_ankle.length()
	var dir := to_ankle / maxf(d, 0.0001)
	d = clampf(d, absf(lf - lt) + 0.02, (lf + lt) * 0.995)
	ankle = hip + dir * d
	var a := (lf * lf - lt * lt + d * d) / (2.0 * d)
	var h := sqrt(maxf(lf * lf - a * a, 0.0))
	var outward := Vector3(foot.x - hip.x, 0.0, foot.z - hip.z).normalized()
	var pole := Vector3.UP * 0.7 + outward * 1.0
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var knee := hip + dir * a + perp * h
	AntModel.place(leg["femur"], hip, knee)
	AntModel.place(leg["tibia"], knee, ankle)
	AntModel.place(leg["tarsus"], ankle, ankle + tdir * ltar)

# ---------- Animation ----------

# speed: how fast the termite is moving, in the model's own units per second (0 when still).
func animate(delta: float, speed: float) -> void:
	time += delta
	# One step cycle carries the body STRIDE * DUTY... so the feet never slide on the ground.
	var freq := clampf(speed * DUTY / STRIDE, 0.0, 6.0)
	walk_phase += delta * TAU * freq
	var drive := clampf(speed / 3.0, 0.0, 1.0)
	# A soldier's bite: the whole body throws itself forward on its planted legs, and the head thrusts a little
	# further on its stretching neck, so it never comes loose. Winding up, the body rocks back and the head rears.
	var body_shift := lunge * 0.7 if lunge > 0.0 else lunge * 0.5
	var head_out := maxf(lunge, 0.0) * 0.3
	var off := transform.basis * Vector3(0, 0, -body_shift)
	position += off - lunge_offset   # (relative, so wherever its creature puts it is kept)
	lunge_offset = off
	for leg: Dictionary in legs:
		var rest: Vector3 = leg["rest"]
		var foot := rest
		if caste == QUEEN:
			# The queen cannot walk. Her little legs fidget now and then.
			foot = rest + Vector3(0, maxf(0.0, sin(time * 0.9 + float(leg["phase"]) * 9.0)) * 0.06, sin(time * 0.6 + rest.x * 5.0) * 0.03)
		elif drive > 0.01:
			var c := fposmod(walk_phase / TAU + float(leg["phase"]), 1.0)
			var dz := 0.0
			var lift := 0.0
			if c < DUTY:
				dz = lerpf(-0.5, 0.5, c / DUTY)
			else:
				var s := (c - DUTY) / (1.0 - DUTY)
				dz = lerpf(0.5, -0.5, smoothstep(0.0, 1.0, s))
				lift = sin(PI * s)
			foot = rest + Vector3(0, lift * STEP_HEIGHT, dz * STRIDE)
		foot.z += body_shift   # the body lunging forward does not drag its planted feet with it
		if caste != QUEEN:
			# Onto whatever is really under the foot (foot_ground.gd).
			foot = FootGround.onto(self, foot, rest.y, (float(leg["lf"]) + float(leg["lt"])) * 0.6, (float(leg["lf"]) + float(leg["lt"])) * 0.5)
		var cur: Vector3 = leg["foot"]
		cur = cur.lerp(foot, clampf(delta * 30.0, 0.0, 1.0)) if delta > 0.0 else foot
		leg["foot"] = cur
		solve_leg(leg, cur)

	# Head: a small bob, plus a soldier's lunge.
	head_pivot.position = head_rest + Vector3(0, sin(walk_phase * 2.0) * 0.006 * drive, -head_out)
	head_pivot.rotation.y = sin(time * 0.9) * 0.05
	head_pivot.rotation.x = sin(time * 0.7) * 0.03 + jaw_prepare * 0.3 - maxf(lunge, 0.0) * 0.25   # rears, then strikes down
	if drum > 0.0:
		# Drumming: the head knocks down on the floor again and again, fast enough to blur.
		var knock := absf(sin(time * 24.0))
		head_pivot.rotation.x -= knock * 0.32 * drum
		head_pivot.position.y -= knock * 0.035 * drum
	# The neck, from the thorax into the back of the head wherever the head is.
	var into := head_pivot.position + head_pivot.basis * Vector3(0, -0.01, -0.06)
	var span := into - NECK_FROM
	if span.length() > 0.001:
		var nb := Basis.looking_at(span.normalized(), Vector3.UP)
		neck.transform = Transform3D(nb.scaled_local(Vector3(1, 1, span.length())), NECK_FROM)
	abdomen_pivot.rotation.x = sin(walk_phase * 2.0 + 0.5) * 0.015 * drive
	if caste == QUEEN:
		# Slow breathing and ripples running down the swollen abdomen.
		var b := 1.0 + sin(time * 1.4) * 0.025
		abdomen_pivot.scale = Vector3(b, b * (1.0 + sin(time * 0.8) * 0.01), 1.0 + sin(time * 0.5) * 0.008)
	# Antennae: termites tap and sweep them all the time.
	for an: Dictionary in antennae:
		var side: float = an["side"]
		var yaw := 0.55 + sin(time * 3.1 + side * 1.7) * 0.12
		var pitch := 0.05 + sin(time * 2.3 + side) * 0.1
		var p := Vector3.ZERO
		var segs: MultiMesh = an["segs"]
		var scales: PackedVector3Array = an["scales"]
		for k in scales.size():
			var d := Vector3(sin(yaw) * cos(pitch) * side, sin(pitch), -cos(yaw) * cos(pitch))
			segs.set_instance_transform(k, Transform3D(Basis.looking_at(d) * Basis.from_scale(scales[k]), p))
			p += d * scales[k].z
			pitch -= 0.035 + sin(time * 4.0 + float(k) * 0.4 + side) * 0.01
			yaw -= 0.015
	# Jaws work slowly (a soldier opens wide when it lunges).
	var open := (0.05 + maxf(0.0, sin(time * 1.3)) * 0.08) if caste != SOLDIER else maxf(lunge, 0.0) * 1.2 + jaw_prepare * 1.15
	for m: Node3D in mandibles:
		var s := 1.0 if m.position.x > 0.0 else -1.0
		m.rotation.y = s * open
