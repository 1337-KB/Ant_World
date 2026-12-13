class_name Den
extends Node3D

# Where a creature shelters when it is not its time to be out (creature.gd: shelter_step).
#   "burrow"  a round hole with a low rim of thrown-up earth (beetles)
#   "silk"    the same, with a collar of silk round the mouth, like a wolf spider's burrow
#   "stone"   a flat stone propped on the ground with a dark hollow under its front edge (centipedes)
# The creature walks to the middle and sinks into it, and climbs back out of it later.
# population.gd makes one per creature home and keeps it, so a creature that respawns uses the same den.

var kind := "burrow"
var size := 1.0
var seed_v := 0

# Dens of one kind share a few shapes, each den turned its own way (population.gd den_for), so making one is nearly
# free: building the shape is what took a few milliseconds, and creatures come with every new stretch of land.
const SHAPES := 8
static var shapes := {}   # "kind@size#shape" -> [rim, silk collar or null, stone or null]

static var earth_mat: StandardMaterial3D
static var dark_mat: StandardMaterial3D
static var silk_mat: StandardMaterial3D
static var stone_mat: StandardMaterial3D

static func mats() -> void:
	if earth_mat != null:
		return
	earth_mat = StandardMaterial3D.new()
	earth_mat.vertex_color_use_as_albedo = true
	earth_mat.vertex_color_is_srgb = true
	earth_mat.roughness = 1.0
	dark_mat = StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.03, 0.025, 0.02)
	dark_mat.roughness = 1.0
	silk_mat = StandardMaterial3D.new()
	silk_mat.albedo_color = Color(0.82, 0.82, 0.8, 0.32)
	silk_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	silk_mat.roughness = 0.6
	silk_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	stone_mat = StandardMaterial3D.new()
	stone_mat.vertex_color_use_as_albedo = true
	stone_mat.albedo_color = Color(0.4, 0.38, 0.35)
	stone_mat.roughness = 0.9

func _ready() -> void:
	mats()
	var shape_id := posmod(seed_v, SHAPES)
	var key := "%s@%.3f#%d" % [kind, size, shape_id]
	if not shapes.has(key):
		shapes[key] = make_shape(shape_id)
	var shape: Array = shapes[key]
	var rim := MeshInstance3D.new()
	rim.mesh = shape[0]
	rim.material_override = earth_mat
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rim)
	if shape[1] != null:
		var collar := MeshInstance3D.new()
		collar.mesh = shape[1]
		collar.material_override = silk_mat
		collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(collar)
	if shape[2] != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_v
		var s := size
		var mi := MeshInstance3D.new()
		mi.mesh = shape[2]
		mi.material_override = stone_mat
		mi.scale = Vector3(1.35, 0.42, 1.1) * s
		mi.rotation = Vector3(-0.2, rng.randf() * 0.4, 0.05)   # front edge lifted, so the hollow under it shows
		mi.position = Vector3(0, 0.15 * s, 0.95 * s)
		add_child(mi)

# One of the kind's shared shapes: the rim and throat, a silk collar for a spider's den, a flat stone for a centipede's.
func make_shape(shape_id: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(shape_id, hash(kind)))
	var s := size
	var stone := kind == "stone"
	var rim := lathe(rng, s, stone)
	var collar: ArrayMesh = silk_collar(rng, s) if kind == "silk" else null
	var rock: ArrayMesh = RockMaker.make(rng, 1.0)["mesh"] if stone else null
	return [rim, collar, rock]

# The rim and the throat of the hole, turned round from one profile with a ragged edge.
func lathe(rng: RandomNumberGenerator, s: float, small: bool) -> ArrayMesh:
	# The ground hides anything below it, so the throat is drawn down to just above ground level and
	# painted dark: from above it reads as a hole going down.
	var prof := [[0.0, 0.07, 0.0], [0.42, 0.075, 0.0], [0.6, 0.1, 0.15], [0.76, 0.13, 0.75], [1.0, 0.11, 1.0], [1.4, 0.04, 0.85], [1.9, -0.05, 0.75]]
	var seg := 24
	var wob := FastNoiseLite.new()
	wob.seed = rng.randi()
	wob.frequency = 0.9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var k := 0.8 if small else 1.0
	var ring := func(i: int, j: int) -> Vector3:
		var a := TAU * float(i % seg) / seg
		var w := 1.0 + 0.12 * wob.get_noise_2d(cos(a) * 2.0, sin(a) * 2.0 + float(j))
		var r: float = float(prof[j][0]) * s * k * w
		return Vector3(cos(a) * r, float(prof[j][1]) * s * k, sin(a) * r)
	var tone := func(j: int) -> Color:
		var t: float = prof[j][2]
		var c := Color(0.035, 0.028, 0.02).lerp(Color(0.27, 0.2, 0.13), t)
		return c.lerp(Color(0.2, 0.17, 0.11), maxf(0.0, t - 0.85) * 2.0)
	for i in seg:
		for j in prof.size() - 1:
			var a: Vector3 = ring.call(i, j)
			var b: Vector3 = ring.call(i + 1, j)
			var c: Vector3 = ring.call(i + 1, j + 1)
			var d: Vector3 = ring.call(i, j + 1)
			for p in [[a, j], [c, j + 1], [b, j], [a, j], [d, j + 1], [c, j + 1]]:
				st.set_color(tone.call(p[1]))
				st.add_vertex(p[0])
	st.generate_normals()
	return st.commit()

# A thin, uneven sheet of silk round the mouth, drawn in from the rim.
func silk_collar(rng: RandomNumberGenerator, s: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 20
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var h0 := 0.14 + 0.06 * sin(float(i) * 1.7 + rng.randf())
		var h1 := 0.14 + 0.06 * sin(float(i + 1) * 1.7)
		var p := [Vector3(cos(a0) * 0.5, 0.04, sin(a0) * 0.5) * s, Vector3(cos(a1) * 0.5, 0.04, sin(a1) * 0.5) * s,
			Vector3(cos(a1) * 0.7 * s, h1 * s, sin(a1) * 0.7 * s), Vector3(cos(a0) * 0.7 * s, h0 * s, sin(a0) * 0.7 * s)]
		for q in [p[0], p[1], p[2], p[0], p[2], p[3]]:
			st.add_vertex(q)
	st.generate_normals()
	return st.commit()
