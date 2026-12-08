class_name NestChamber
extends RefCounted

# The nest chamber: a bed to sleep in. A low dome of chewed soil pellets with an arched doorway, and a
# floor of dry grass laid round in a ring. Press E beside it at night to sleep (see sleeping.gd).
# The model is one mesh with its colours in the vertices, built once and shared by every chamber.
# Its collision is a ring of wall pieces and a roof, with the doorway left open, so you can walk in.
# The doorway faces the chamber's +z.

const R := 1.35          # outer radius of the dome
const H := 1.25          # its height
const DOOR := 0.5        # half the doorway's width, as an angle round the dome
const DOOR_TOP := 0.5    # how far up the dome (0 to 1) the doorway reaches
const SLEEP_SPOT := Vector3(0.0, 0.12, -0.25)   # where you lie, from the floor's middle

static var mesh: ArrayMesh
static var mat: StandardMaterial3D

static func h(x: float) -> float:
	return FloraModels.hash1(x)

# Adds the model and the collision to placeable p, whose box is `size` (origin in its middle).
static func build_model(p: Node3D, size: Vector3) -> void:
	if mesh == null:
		var b := Flora.Builder.new()
		build(b)
		mesh = b.build()
		mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.95
	var floor_y := -size.y * 0.5
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position.y = floor_y
	p.add_child(mi)
	# Collision: wall pieces round the ring (none across the doorway) and a roof over the middle.
	var pieces := 12
	for i in pieces:
		var a := (float(i) + 0.5) * TAU / float(pieces)
		if absf(angle_difference(a, 0.0)) < DOOR + 0.15:
			continue
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(TAU * R / float(pieces) + 0.1, 0.95, 0.3)
		cs.shape = bs
		cs.position = Vector3(sin(a) * (R - 0.12), floor_y + 0.47, cos(a) * (R - 0.12))
		cs.rotation.y = a
		p.add_child(cs)
	var roof := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	rb.size = Vector3(R * 1.5, 0.3, R * 1.5)
	roof.shape = rb
	roof.position.y = floor_y + H - 0.15
	p.add_child(roof)

static func build(b: Flora.Builder) -> void:
	var soil := Color(0.36, 0.24, 0.12)
	# The dome wall of soil pellets: lumpy, each pellet its own shade. u runs up from the foot to the top,
	# a round from one side of the doorway to the other.
	var lump := func(a: float, u: float) -> float:
		return 1.0 + 0.045 * sin(a * 23.0 + u * 17.0) * sin(u * 29.0 - a * 7.0) + 0.03 * sin(a * 41.0 + u * 37.0) + 0.02 * sin(a * 67.0 - u * 53.0)
	var wall := func(a: float, u: float, inside: bool) -> Vector3:
		var ph := u * PI * 0.5
		var r := R * cos(ph) * float(lump.call(a, u)) - (0.12 if inside else 0.0)
		var y := H * sin(ph) - (0.1 if inside else 0.0)
		return Vector3(sin(a) * r, maxf(y, 0.0), cos(a) * r)
	var paint := func(a: float, u: float, inside: bool) -> Color:
		var pellet := 0.5 + 0.5 * sin(a * 23.0 + u * 17.0) * sin(u * 29.0 - a * 7.0)
		var c := soil.darkened(0.2 * pellet).lerp(Color(0.5, 0.38, 0.24), 0.25 * h(floorf(a * 6.0) + floorf(u * 9.0) * 7.0))
		return c.darkened(0.35) if inside else c.darkened(0.15 * (1.0 - u))
	for inside in [false, true]:
		var ins: bool = inside
		# Lower band, open at the doorway.
		FloraModels.grid(b, 10, 60, false, true,
			func(u: float, v: float) -> Vector3: return wall.call(DOOR + v * (TAU - DOOR * 2.0), u * DOOR_TOP, ins),
			func(u: float, v: float) -> Color: return paint.call(DOOR + v * (TAU - DOOR * 2.0), u * DOOR_TOP, ins))
		# Upper part, closed all round.
		FloraModels.grid(b, 12, 64, true, true,
			func(u: float, v: float) -> Vector3: return wall.call(v * TAU, DOOR_TOP + u * (1.0 - DOOR_TOP), ins),
			func(u: float, v: float) -> Color: return paint.call(v * TAU, DOOR_TOP + u * (1.0 - DOOR_TOP), ins))
	# The doorway is framed with a thicker roll of pellets: up both sides and over the top.
	var frame: Array = []
	for k in 6:
		frame.append([-DOOR, float(k) / 6.0 * DOOR_TOP])
	for k in 9:
		frame.append([lerpf(-DOOR, DOOR, float(k) / 8.0), DOOR_TOP])
	for k in 6:
		frame.append([DOOR, (5.0 - float(k)) / 6.0 * DOOR_TOP])
	for k in frame.size():
		var f: Array = frame[k]
		var p: Vector3 = (wall.call(float(f[0]), float(f[1]), false) as Vector3).lerp(wall.call(float(f[0]), float(f[1]), true), 0.5)
		var s := 0.065 + 0.025 * h(float(k) * 3.7)
		FloraModels.blob(b, p + Vector3(0, 0.02, 0), Vector3(s * 1.2, s, s * 1.1), soil.darkened(0.04 + 0.12 * h(float(k))), 10, 5,
			Basis(Vector3.UP, h(float(k) * 5.1) * TAU))
	# Pellets scattered round the foot, as if just carried out.
	for k in 12:
		var a := DOOR * 1.6 + float(k) * 0.5
		var r := R + 0.1 + 0.15 * h(float(k) * 2.0)
		FloraModels.blob(b, Vector3(sin(a) * r, 0.05, cos(a) * r), Vector3(0.07, 0.055, 0.065), soil.darkened(0.1 * h(float(k) * 5.0)), 9, 4)
	# A bed of dry grass on the floor, the blades laid round in a ring.
	for i in 46:
		var a := float(i) * 2.39996
		var rr := 0.15 + 0.85 * h(float(i) * 1.7)
		var start := Vector3(sin(a) * rr, 0.04 + 0.04 * h(float(i)), cos(a) * rr)
		var dir := Vector3(cos(a + 0.4), 0.06, -sin(a + 0.4))
		var straw := Color(0.62, 0.5, 0.26).darkened(0.25 * h(float(i) * 3.3))
		FloraModels.leaf(b, start, dir, 0.6 + 0.3 * h(float(i) * 4.1), 0.05, FloraModels.STRAP, 0.05, 0.2, straw, straw.lightened(0.08), 0.1, 0.0, null, 4, 2)
