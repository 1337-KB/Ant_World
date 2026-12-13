extends "res://creatures/models/sculpt/sculpt_rig.gd"

# The mantises in play: loads a sculpted body (made by bake.gd from a design), dresses it in its materials and poses
# it (sculpt_rig.gd does the loading, the materials and the walking legs). Two kinds share this rig:
#   ORCHID  the orchid mantis (orchid_mantis.scn, from mantis_design.gd): the Orchid Empress boss (orchid_empress.gd),
#           which molts into the winged adult halfway through her fight
#   GREEN   the green praying mantis (green_mantis/green_mantis.scn): the small mantises of the savanna (biome_hunter.gd)
# Each baked body carries what is particular to its kind: where its walking legs stand, how its abdomen curls and how
# its materials differ from the defaults.
#
# The rig. Every part is a pivot whose rest pose is the sculpted one, so a rotation of zero is the pose it was sculpted in:
#   pro        the prothorax, the "neck": rears up (pose rear)
#   head       turns and nods (pose look)
#   arms       the raptorial forelegs, a coxa (arms), femur (femurs) and tibia (tibiae) each: strike and display, or one
#              at a time as scythes (scythe)
#   abdomen    six segments, curled at rest: curl > 0 curls it tighter, curl < 0 lays it out flat behind
#   legs       the four walking legs, placed by inverse kinematics from where their feet are; each leg is a dictionary
#              whose "foot" is the foot's spot in the body's space. crouch lowers the body between them.
#   wings      the orchid adult only (grow_wings): two long forewings over two fan-shaped hindwings, folded along the
#              back at rest, raised in the flash display or spread to glide (wings_pose)

const ORCHID := "res://creatures/models/orchid_mantis/orchid_mantis.scn"
const GREEN := "res://creatures/models/green_mantis/green_mantis.scn"
const WING_SHADER := "res://creatures/models/orchid_mantis/wing.gdshader"
const HUSK_SHADER := "res://creatures/models/orchid_mantis/exuvia.gdshader"
const SCALE := 1.3            # the sculpt is in its own units; this makes the small mantis its size in play
const TARSUS_DROP := 0.22     # how steeply each foot's last segment slopes down to the ground (radians)
const KNEE_OUT := 0.35        # knees are pushed up and this much outward
const STRIDE := 0.22          # how far a foot travels in one step, in the sculpt's units
const DUTY := 0.62            # share of a step a foot spends on the ground
const LIFT := 0.06
const CURL_STEP := [0.3, 0.42, 0.34, 0.22, 0.14, 0.1]   # the orchid's abdomen, each segment's bend at rest, from its sculpt
# The adult's wings, in the sculpt's units. Each is hinged on the thorax and at rest lies folded along the back over the
# abdomen, which the adult holds out nearly flat (ADULT_CURL): the forewing a long, narrow blade, the hindwing a broad
# fan pleated shut beneath it.
const FORE_HINGE := Vector3(0.07, 0.6, -0.07)
const HIND_HINGE := Vector3(0.07, 0.595, 0.08)
const FORE_LENGTH := 0.95
const FORE_CHORD := 0.27
const HIND_LENGTH := 0.84
const HIND_FAN := 1.9          # radians the hindwing spans when fully open
const WING_STACK := [0.016, 0.004, -0.008, -0.018]   # folded, the right forewing lies over the left, both over the hindwings
const ADULT_CURL := -0.85
const MIRROR := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))

static var fore_wing: ArrayMesh
static var hind_wing: ArrayMesh

var curl_step: Array = CURL_STEP   # how far each abdomen segment bends as it curls, from the baked body (the orchid's: its bend at rest)
var pro: Node3D
var head: Node3D
var arms: Array[Node3D] = []
var femurs: Array[Node3D] = []
var tibiae: Array[Node3D] = []
var abdomen: Array[Node3D] = []
var wings: Array[Node3D] = []           # the adult's: forewing right and left, then hindwing right and left
var wing_skins: Array[MeshInstance3D] = []
var adult := false
var abdomen_rest := 0.0       # added to the abdomen's curl: the adult holds it out flat (ADULT_CURL)
var crouch := 0.0             # how far the body is lowered between the legs, in the sculpt's units

# Where a leg's knee and ankle go so its foot tip lands on `foot`, as the mantises' legs bend (sculpt_rig.gd
# solve_joints). The designs use this for the rest pose, so the sculpted legs and the legs in play are placed the same way.
static func leg_joints(hip: Vector3, foot: Vector3, l1: float, l2: float, l3: float) -> Array:
	return solve_joints(hip, foot, l1, l2, l3, TARSUS_DROP, KNEE_OUT)

func build(parent: Node3D, scale_to: float = 1.0, grown: bool = false, scene_path: String = ORCHID) -> void:
	leg_drop = TARSUS_DROP
	knee_out = KNEE_OUT
	load_body(parent, scene_path, SCALE, scale_to)
	curl_step = body.get_meta("curl", CURL_STEP)
	pro = body.find_child("pro", true, false)
	head = body.find_child("head", true, false)
	for side in ["R", "L"]:
		arms.append(body.find_child("coxa_" + side, true, false))
		femurs.append(body.find_child("femur_" + side, true, false))
		tibiae.append(body.find_child("tibia_" + side, true, false))
	for k in curl_step.size():
		abdomen.append(body.find_child("abd%d" % k, true, false))
	if grown:
		grow_wings()
	pose(0.0, 0.0, 0.0)

# rear: the neck rises (0 to 1). strike: the forelegs shoot forward and the blades open (0 to 1). display: the threat
# display, the forelegs raised and spread open and the abdomen curled up tight (0 to 1). look: head turn (x) and nod (y),
# in radians. curl: the abdomen, -1 laid out flat behind to 1 curled tighter.
func pose(rear: float, strike: float, display: float, look: Vector2 = Vector2.ZERO, curl: float = 0.0) -> void:
	pro.rotation.x = 0.5 * rear + 0.3 * display
	head.rotation = Vector3(look.y - 0.4 * pro.rotation.x, look.x, 0.0)   # the head stays level as the neck rises
	for i in arms.size():
		var side := 1.0 if i == 0 else -1.0
		arms[i].rotation = Vector3(1.2 * strike + 0.25 * display, 0.0, 0.0)
		femurs[i].rotation = Vector3(-2.4 * strike - 0.15 * display, 0.0, -side * 0.6 * display)
		tibiae[i].rotation.x = 1.55 * strike + 1.3 * display
	var bend := clampf(curl + 0.4 * display + abdomen_rest, -1.0, 1.0)
	for k in abdomen.size():
		abdomen[k].rotation.x = -bend * float(curl_step[k]) * (0.6 if bend > 0.0 else 1.0)

# One foreleg as a scythe, blended over what pose() set. raise (0 to 1) stretches it up and out with the tibia flung
# open like a blade; slash (0 to 1) then chops it down and forward onto the ground in front as the tibia snaps shut; reach
# (0 to 1) holds it out long and low, the blade open, to sweep the ground. yaw swings the whole foreleg round: out to its
# own side (> 0) or across the front (< 0).
const ARM_RAISED := Vector4(1.3, -1.0, -0.4, 1.4)        # coxa pitch, femur pitch, femur splay (outward), tibia
const ARM_SLASHED := Vector4(0.75, -2.84, 0.0, 0.0)
const ARM_REACHING := Vector4(0.95, -2.6, 0.0, 1.4)

func scythe(i: int, raise: float, slash: float, reach: float = 0.0, yaw: float = 0.0) -> void:
	var side := 1.0 if i == 0 else -1.0
	var a := Vector4(arms[i].rotation.x, femurs[i].rotation.x, femurs[i].rotation.z * side, tibiae[i].rotation.x)
	a = a.lerp(ARM_RAISED, raise)
	a = a.lerp(ARM_SLASHED, slash)
	a = a.lerp(ARM_REACHING, reach)
	arms[i].rotation = Vector3(a.x, -side * yaw, 0.0)
	femurs[i].rotation = Vector3(a.y, 0.0, a.z * side)
	tibiae[i].rotation.x = a.w

# Lowers the body between the legs (crouch > 0), the feet staying where they are; below zero it lifts the body off
# them, so in a leap the legs hang beneath it.
func set_crouch(amount: float) -> void:
	crouch = amount
	body.position.y = -amount * SCALE

# Steps the walking legs along at `speed` (world units a second); they settle back to their rest spots when it stops.
func walk(speed: float, delta: float, moving: bool) -> void:
	step_legs(speed, delta, moving, STRIDE, DUTY, LIFT, 1.5 * size, crouch)

# ---------- The adult: wings, and the skin it leaves behind ----------

# Gives the body its adult wings, folded along its back, and lays the abdomen out under them.
func grow_wings() -> void:
	if adult:
		return
	adult = true
	abdomen_rest = ADULT_CURL
	for hind: bool in [false, true]:
		for side: String in ["R", "L"]:
			var pivot := Node3D.new()
			pivot.name = ("hind" if hind else "fore") + "_wing_" + side
			body.add_child(pivot)
			var skin := MeshInstance3D.new()
			skin.mesh = hind_mesh() if hind else fore_mesh()
			skin.material_override = wing_material(hind)
			pivot.add_child(skin)
			wings.append(pivot)
			wing_skins.append(skin)
	wings_pose(0.0, 0.0, 0.0)

# spread: 0 folded along the back, 1 straight out to the sides to glide. lift: raised up and out behind the body, the
# flash display. fan: how far the hindwings open (they pleat shut when folded). flap: the wingbeat, -1 to 1. grow: how
# big the wings are, from crumpled (just out of the old skin) to full size.
func wings_pose(spread: float, lift: float, fan: float, flap: float = 0.0, grow: float = 1.0) -> void:
	var open := maxf(spread, lift)
	for i in wings.size():
		var hind := i >= 2
		var yaw := lerpf(0.05, 1.25 if hind else 1.4, spread) + lift * (0.75 if hind else 0.6)
		var up := lift * (0.75 if hind else 0.95) + flap * 0.5 * spread
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -up)
		var at: Vector3 = (HIND_HINGE if hind else FORE_HINGE) + Vector3(0.0, float(WING_STACK[i]) * (1.0 - open), 0.0)
		if i % 2 == 1:
			b = MIRROR * b
			at.x = -at.x
		wings[i].transform = Transform3D(b, at)
		wing_skins[i].scale = Vector3.ONE * grow
		if hind:
			wing_skins[i].set_instance_shader_parameter("open", fan)

# The skin shed in the molt: a copy of the body as it stands now, turned into a translucent, papery husk torn open along
# the back. It is not in the tree yet: add it to the world and give it the body's global transform.
func shed_skin() -> Node3D:
	var husk := body.duplicate(Node.DUPLICATE_SIGNALS | Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS) as Node3D
	dress_husk(husk)
	return husk

static func dress_husk(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var torn := mi.name == "thorax" or mi.name == "pro"
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, husk_material(torn))
	for child in node.get_children():
		dress_husk(child)

static func husk_material(torn: bool) -> Material:
	var key := "husk_torn" if torn else "husk"
	if not materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(HUSK_SHADER)
		m.set_shader_parameter("split", 1.0 if torn else 0.0)
		materials[key] = m
	return materials[key]

func wing_material(hind: bool) -> Material:
	var key := "%s_wing@%.1f" % ["hind" if hind else "fore", size]
	if not materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(WING_SHADER)
		m.set_shader_parameter("fan", 1.0 if hind else 0.0)
		m.set_shader_parameter("fan_angle", HIND_FAN)
		materials[key] = m
	return materials[key]

# The forewing, lying along +Z from its hinge with its leading edge on the hinge line and its back edge toward -X: long
# and narrow, rounded at the tip and gently arched.
static func fore_mesh() -> ArrayMesh:
	if fore_wing == null:
		var rows := 22
		var cols := 6
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		for i in rows + 1:
			var t := float(i) / float(rows)
			var chord := FORE_CHORD * (0.3 + 0.7 * smoothstep(0.0, 0.3, t)) * sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, t - 0.6) / 0.4, 2.0)))
			for j in cols + 1:
				var u := float(j) / float(cols)
				verts.append(Vector3(0.012 * sin(PI * t) - maxf(chord, 0.004) * u,
					0.016 * sin(PI * u) * minf(1.0, t * 5.0) - 0.02 * t * t, t * FORE_LENGTH))
				uvs.append(Vector2(t, u))
		fore_wing = membrane(verts, uvs, PackedVector2Array(), rows, cols)
	return fore_wing

# The hindwing as a fan, fully open: its leading edge along +Z and the rest spreading round toward -X, the back of the
# fan shorter. UV.x is the share of the way round, UV.y the share of the way out and UV2.x the distance out, so that
# wing.gdshader can close the fan into pleats.
static func hind_mesh() -> ArrayMesh:
	if hind_wing == null:
		var rings := 10
		var spokes := 28
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var uv2s := PackedVector2Array()
		for i in rings + 1:
			var out := float(i) / float(rings)
			for j in spokes + 1:
				var around := float(j) / float(spokes)
				var a := around * HIND_FAN
				var r := HIND_LENGTH * (1.0 - 0.3 * pow(around, 1.4)) * out
				verts.append(Vector3(-sin(a) * r, 0.0, cos(a) * r))
				uvs.append(Vector2(around, out))
				uv2s.append(Vector2(r, 0.0))
		hind_wing = membrane(verts, uvs, uv2s, rings, spokes)
	return hind_wing

# A grid of rows + 1 by cols + 1 points as a mesh facing +Y.
static func membrane(verts: PackedVector3Array, uvs: PackedVector2Array, uv2s: PackedVector2Array, rows: int, cols: int) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var index := PackedInt32Array()
	for i in rows:
		for j in cols:
			var a := i * (cols + 1) + j
			var c := a + cols + 1
			for tri: Array in [[a, a + 1, c], [a + 1, c + 1, c]]:
				# Godot's front faces wind clockwise seen from the front: keep +Y the front.
				var n := (verts[tri[2]] - verts[tri[0]]).cross(verts[tri[1]] - verts[tri[0]])
				if n.y >= 0.0:
					index.append_array([tri[0], tri[1], tri[2]])
				else:
					index.append_array([tri[0], tri[2], tri[1]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if not uv2s.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
