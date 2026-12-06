class_name LeafRaft
extends Node3D

# A big fallen leaf floating at the edge of a river. Walk up and press E to sit on it and ride the
# river (managers/rafting.gd). The leaf you ride is a separate copy that follows you; this one
# disappears while you are away and is back on its bank when the ride ends.

const LENGTH := 3.4      # tip to stalk
const WIDTH := 1.9
const CURL := 0.32       # how much the edges turn up, like a little boat

static var mesh: ArrayMesh
static var mat: StandardMaterial3D

var wear_mat: StandardMaterial3D   # only on the leaf you ride: it browns as it gets torn
var bob_phase := 0.0

func _ready() -> void:
	setup_shared()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.visibility_range_end = 220.0
	add_child(mi)
	bob_phase = randf() * TAU

func is_dock() -> bool:
	return wear_mat == null

# The leaf you ride gets its own material so its wear can show.
func make_rider() -> void:
	setup_shared()
	wear_mat = mat.duplicate()
	(get_child(0) as MeshInstance3D).material_override = wear_mat

func set_wear(hits: int, max_hits: int) -> void:
	if wear_mat == null:
		return
	var t := clampf(float(hits) / float(max_hits), 0.0, 1.0)
	wear_mat.albedo_color = Color(1, 1, 1).lerp(Color(1.25, 0.85, 0.45), t)

func _process(delta: float) -> void:
	if not is_dock() or not visible:
		return
	bob_phase += delta * 1.6
	position.y += sin(bob_phase) * 0.0025   # a lazy bob on the water
	rotation.z = sin(bob_phase * 0.7) * 0.03

static func setup_shared() -> void:
	if mesh != null:
		return
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.55
	mat.specular = 0.35
	mesh = build_mesh()

# A pointed oval leaf with its edges curled up, a pale midrib and side veins.
static func build_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const NU := 22    # along the leaf
	const NV := 10    # across
	var base := Color(0.33, 0.55, 0.16)
	var dark := Color(0.22, 0.42, 0.11)
	var rib := Color(0.62, 0.74, 0.36)
	var pts: Array = []
	var cols: Array = []
	for i in NU + 1:
		var u := float(i) / NU                       # 0 = stalk end, 1 = tip
		var half := WIDTH * 0.5 * pow(sin(PI * clampf(u * 0.96 + 0.02, 0.0, 1.0)), 0.75) * (1.0 - 0.25 * u)
		var row: Array = []
		var crow: Array = []
		for j in NV + 1:
			var v := float(j) / NV * 2.0 - 1.0        # -1 .. 1 across
			var x := v * half
			var z := (u - 0.5) * LENGTH
			var y := CURL * v * v + 0.18 * pow(u, 3.0) + 0.06 * pow(1.0 - u, 3.0)
			row.append(Vector3(x, y, -z))
			# Veins run out from the midrib toward the tip.
			var vein := absf(sin((u * 9.0 - absf(v) * 1.4) * PI))
			var c := base.lerp(dark, 0.55 * absf(v)).lerp(rib, 0.45 * pow(vein, 18.0) * (1.0 - absf(v) * 0.6))
			if absf(v) < 0.08:
				c = rib
			crow.append(c)
		pts.append(row)
		cols.append(crow)
	for i in NU:
		for j in NV:
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i + 1][j]
			var c: Vector3 = pts[i + 1][j + 1]
			var d: Vector3 = pts[i][j + 1]
			var ca: Color = cols[i][j]
			var cb: Color = cols[i + 1][j]
			var cc: Color = cols[i + 1][j + 1]
			var cd: Color = cols[i][j + 1]
			for tri in [[a, ca, b, cb, c, cc], [a, ca, c, cc, d, cd]]:
				for k in 3:
					st.set_color(tri[k * 2 + 1])
					st.add_vertex(tri[k * 2])
	# The stalk, a short thin stick off the back.
	var s0 := Vector3(0, 0.06, LENGTH * 0.5)
	var s1 := Vector3(0, 0.12, LENGTH * 0.5 + 0.5)
	for side in [Vector3(0.05, 0, 0), Vector3(0, 0.05, 0)]:
		st.set_color(Color(0.45, 0.4, 0.2))
		st.add_vertex(s0 - side)
		st.add_vertex(s1 - side)
		st.add_vertex(s1 + side)
		st.add_vertex(s0 - side)
		st.add_vertex(s1 + side)
		st.add_vertex(s0 + side)
	st.generate_normals()
	return st.commit()
