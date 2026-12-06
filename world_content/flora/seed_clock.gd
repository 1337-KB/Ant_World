class_name SeedClock
extends Node3D

# A tall dandelion gone to seed: a ball of seeds on a long stalk. Walk up to its foot to pull a seed off
# (you carry up to Travel.MAX_SEEDS). In the air, press Space to open a seed's parachute and glide
# (managers/travel.gd). Seeds grow back slowly, and the ball shows how many are left.

const HEIGHT := 3.4        # the seed ball sits this high
const SEEDS := 8
const REGROW := 40.0       # seconds for one seed to grow back

var seeds := SEEDS
var regrow_timer := 0.0
var puff: MultiMeshInstance3D

static var stalk_mesh: ArrayMesh
static var seed_mesh: ArrayMesh
static var mat: StandardMaterial3D

func _ready() -> void:
	Registry.add(self, "seed_clocks")
	setup_shared()
	var stalk := MeshInstance3D.new()
	stalk.mesh = stalk_mesh
	stalk.material_override = mat
	stalk.visibility_range_end = Main.GRASS_FADE_END
	add_child(stalk)
	# The seeds, each its own instance so they can disappear one by one.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = seed_mesh
	mm.instance_count = SEEDS * 4
	var n := mm.instance_count
	for k in n:
		var y := 1.0 - 2.0 * (float(k) + 0.5) / float(n)
		var r := sqrt(maxf(1.0 - y * y, 0.0))
		var a := 2.39996 * float(k)
		var dir := Vector3(cos(a) * r, y * 0.9 + 0.15, sin(a) * r).normalized()
		var b := Basis(Quaternion(Vector3.UP, dir))
		mm.set_instance_transform(k, Transform3D(b, Vector3(0, HEIGHT, 0) + dir * 0.08))
	puff = MultiMeshInstance3D.new()
	puff.multimesh = mm
	puff.material_override = mat
	puff.visibility_range_end = Main.GRASS_FADE_END
	add_child(puff)
	show_seeds()
	set_process(false)

static func setup_shared() -> void:
	if stalk_mesh != null:
		return
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.7
	mat.backlight_enabled = true
	mat.backlight = Color(0.5, 0.5, 0.45)
	var b := Flora.Builder.new()
	FloraModels.rosette(b, 6, 0.9, 0.3, FloraModels.TOOTHED, Color(0.2, 0.38, 0.12), Color(0.36, 0.55, 0.2), 0.15, 0.2, 0.4)
	FloraModels.tube(b, [Vector3.ZERO, Vector3(0.08, HEIGHT * 0.5, 0.03), Vector3(0.0, HEIGHT, 0.0)], 0.06, 0.045, Color(0.45, 0.5, 0.3), Color(0.55, 0.58, 0.38), 6, 8)
	FloraModels.blob(b, Vector3(0, HEIGHT, 0), Vector3(0.1, 0.08, 0.1), Color(0.55, 0.45, 0.3), 8, 4)
	stalk_mesh = b.build()
	# One seed: a thin beak with its parachute of fine hairs at the far end.
	var s := Flora.Builder.new()
	FloraModels.spike(s, Vector3(0, 0.55, 0), Vector3.DOWN, 0.5, 0.008, Color(0.85, 0.85, 0.78), 3)
	FloraModels.parachute(s, Vector3(0, 0.55, 0), Vector3.UP, 0.13)
	seed_mesh = s.build()

func show_seeds() -> void:
	puff.multimesh.visible_instance_count = seeds * 4

# Pulls one seed off. True if there was one.
func take() -> bool:
	if seeds <= 0:
		return false
	seeds -= 1
	show_seeds()
	set_process(true)
	return true

func _process(delta: float) -> void:
	regrow_timer += delta
	if regrow_timer >= REGROW:
		regrow_timer = 0.0
		seeds += 1
		show_seeds()
		if seeds >= SEEDS:
			set_process(false)
