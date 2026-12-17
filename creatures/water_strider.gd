class_name WaterStrider
extends Node3D

const STARTLE_RANGE := 5.0
const CALM_SPEED := 1.0
const STARTLE_SPEED := 5.0

var ant: Ant
var water: Dictionary
var water_manager: Water
var heading := Vector2.RIGHT
var turn_in := 0.0
var startled := 0.0

static var dimple_mesh: ArrayMesh

func _ready() -> void:
	Registry.add(self, "striders")   # so the journal notices you have seen one
	# Built once and merged into a few meshes (mesh_merge.gd): its forty-odd parts never move against each other, and
	# as separate objects each would be its own draw.
	if merged_body.is_empty():
		var holder := Node3D.new()
		build_body(holder, true)
		merged_body = MeshMerge.flatten(holder)
		holder.free()
	MeshMerge.apply(self, merged_body)

# Its body, built onto root (itself, or the journal's sketch); dimples are the marks its feet press into the water.
static var merged_body: Array = []

static func build_body(root: Node3D, dimples: bool) -> void:
	# Long, narrow and dark, velvety rather than shiny; a silvery underside of water-repellent hairs and a thin pale
	# stripe on each side of the thorax.
	var body_mat := BugParts.chitin(Color(0.17, 0.15, 0.11), 0.85, 0.05)
	var leg_mat := BugParts.chitin(Color(0.12, 0.1, 0.08), 0.75, 0.0)
	var silver := BugParts.chitin(Color(0.55, 0.55, 0.52), 0.45, 0.2)
	var eyes := BugParts.eye(Color(0.06, 0.05, 0.035))
	BugParts.begin("water_strider_v2")
	var body := BugParts.shape(36, 18,
		func(t: float) -> Vector3: return Vector3(0, 0.24 + 0.02 * sin(PI * t), lerpf(-0.5, 0.78, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * (0.04 + 0.92 * t)), 0.0)) * lerpf(1.0, 0.55, smoothstep(0.55, 1.0, t))
			return Vector2(0.12 * r, 0.075 * r),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var stripe := (1.0 - smoothstep(0.0, 0.1, absf(absf(cos(a)) - 0.7))) * (1.0 - smoothstep(0.3, 0.45, t)) if sin(a) > 0.0 else 0.0
			var seam := 0.7 if absf(fposmod(t * 9.0, 1.0) - 0.5) < 0.05 and t > 0.55 else 1.0
			return Color.WHITE.lerp(Color(2.4, 2.2, 1.8), stripe * 0.6) * seam, 2.3)
	BugParts.add(root, body, body_mat)
	BugParts.add(root, BugParts.ellipsoid(0.1, 0.04, 0.55, Color.WHITE, 12, 10), silver, Vector3(0, 0.19, 0.08))
	BugParts.add(root, BugParts.ellipsoid(0.075, 0.065, 0.12, Color.WHITE, 14, 10), body_mat, Vector3(0, 0.25, -0.58))
	for side in [-1.0, 1.0]:
		BugParts.add(root, BugParts.ellipsoid(0.05, 0.055, 0.06, Color.WHITE, 12, 10), eyes, Vector3(side * 0.085, 0.27, -0.56))
		var antenna := BugParts.add(root, BugParts.limb(0.55, [0.0, 0.014, 1.0, 0.006], Color.WHITE, Color.WHITE, 0, 4, 16, 5), leg_mat)
		BugParts.place(antenna, Vector3(side * 0.04, 0.27, -0.68), Vector3(side * 0.26, 0.36, -1.18))
		# [hip, knee, ankle, tip]: short front legs held forward to grab prey, very long middle legs that row,
		# and long hind legs that trail behind and steer.
		var legs := [
			[Vector3(side * 0.07, 0.2, -0.36), Vector3(side * 0.22, 0.32, -0.5), Vector3(side * 0.26, 0.05, -0.74), Vector3(side * 0.3, 0.025, -0.84)],
			[Vector3(side * 0.09, 0.2, -0.08), Vector3(side * 0.58, 0.46, -0.22), Vector3(side * 1.55, 0.03, -0.5), Vector3(side * 1.85, 0.02, -0.58)],
			[Vector3(side * 0.08, 0.2, 0.06), Vector3(side * 0.42, 0.4, 0.34), Vector3(side * 1.15, 0.03, 1.12), Vector3(side * 1.3, 0.02, 1.38)],
		]
		for leg: Array in legs:
			var upper := BugParts.add(root, BugParts.limb((leg[0] as Vector3).distance_to(leg[1]), [0.0, 0.026, 1.0, 0.018], Color.WHITE, Color.WHITE, 0, 0, 8, 6), leg_mat)
			BugParts.place(upper, leg[0], leg[1])
			var lower := BugParts.add(root, BugParts.limb((leg[1] as Vector3).distance_to(leg[2]), [0.0, 0.018, 1.0, 0.009], Color.WHITE, Color.WHITE, 0, 0, 12, 6), leg_mat)
			BugParts.place(lower, leg[1], leg[2])
			var foot := BugParts.add(root, BugParts.limb((leg[2] as Vector3).distance_to(leg[3]), [0.0, 0.01, 1.0, 0.004], Color.WHITE, Color.WHITE, 0, 0, 6, 5), leg_mat)
			BugParts.place(foot, leg[2], leg[3])
			# Where a foot rests, the surface film bends down into a small dimple, dark in the middle with a bright rim.
			if not dimples:
				continue
			var dimple := MeshInstance3D.new()
			dimple.mesh = make_dimple()
			dimple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mid := ((leg[2] as Vector3) + (leg[3] as Vector3)) * 0.5
			dimple.position = Vector3(mid.x, -0.025, mid.z)   # just above the water, which is 0.03 below the strider
			root.add_child(dimple)
	BugParts.end()

static func make_dimple() -> ArrayMesh:
	if dimple_mesh != null:
		return dimple_mesh
	var rings := [[0.0, Color(0.0, 0.0, 0.0, 0.18)], [0.05, Color(0.0, 0.02, 0.02, 0.14)],
		[0.085, Color(0.8, 0.86, 0.88, 0.2)], [0.13, Color(0.8, 0.86, 0.88, 0.0)]]
	var around := 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: Array in rings:
		for j in around:
			var a := TAU * float(j) / float(around)
			st.set_color(ring[1])
			st.add_vertex(Vector3(cos(a), 0.0, sin(a)) * float(ring[0]))
	for r in rings.size() - 1:
		for j in around:
			var a := r * around + j
			var b := r * around + (j + 1) % around
			st.add_index(a); st.add_index(b + around); st.add_index(a + around)
			st.add_index(a); st.add_index(b); st.add_index(b + around)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	dimple_mesh = st.commit()
	return dimple_mesh

func _physics_process(delta: float) -> void:
	var cells: Dictionary = water.get("cells", {})
	var cell := Vector2i(roundi(global_position.x), roundi(global_position.z))
	if not cells.has(cell):
		if cells.is_empty():
			visible = false
			return
		var closest := Vector2i.ZERO
		var best := INF
		for candidate: Vector2i in cells:
			var distance := Vector2(candidate - cell).length_squared()
			if distance < best:
				best = distance
				closest = candidate
		global_position.x = closest.x
		global_position.z = closest.y
	visible = true
	global_position.y = water_manager.body_level_at(water, global_position.x, global_position.z) + 0.03
	turn_in -= delta
	startled = maxf(0.0, startled - delta)
	if is_instance_valid(ant):
		var away := Vector2(global_position.x - ant.global_position.x, global_position.z - ant.global_position.z)
		if away.length() < STARTLE_RANGE and absf(ant.global_position.y - global_position.y) < 3.0:
			if away.length_squared() > 0.01:
				heading = away.normalized()
			startled = 0.8
	if turn_in <= 0.0:
		if startled <= 0.0:
			heading = Vector2.RIGHT.rotated(randf_range(0.0, TAU))
		turn_in = randf_range(1.0, 3.0)
	var step := heading * (STARTLE_SPEED if startled > 0.0 else CALM_SPEED) * minf(delta, 0.1)
	var next := Vector2(global_position.x, global_position.z) + step
	if cells.has(Vector2i(roundi(next.x), roundi(next.y))):
		global_position.x = next.x
		global_position.z = next.y
		rotation.y = atan2(-heading.x, -heading.y)
	else:
		heading = -heading
		turn_in = 0.5
