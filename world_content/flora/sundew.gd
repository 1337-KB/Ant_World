class_name Sundew
extends Node3D

# A sundew on the swamp's banks: a low rosette of spoon-shaped leaves, deep red, each fringed with fine
# hairs tipped by a glistening drop of glue. Walk into one and you are stuck fast for a few seconds
# (the same hold as a spider's web, without the threads). Mash to wriggle free, as with a web.

const RADIUS := 1.1        # how far the leaves reach, in units
const HOLD := 3.0          # seconds you are stuck
const COOLDOWN := 6.0      # before the same plant can catch you again

var ant: Ant
var cool := 0.0
var rng := RandomNumberGenerator.new()

static var leaf_mat: StandardMaterial3D
static var hair_mat: StandardMaterial3D
static var dew_mat: StandardMaterial3D

# A sundew is two hundred little parts (leaves, hairs, drops), which as separate objects cost the graphics card two
# hundred draws each. So each of LOOKS shapes is built once, merged into a few meshes (mesh_merge.gd), and every sundew
# wears one of them, turned its own way.
const LOOKS := 8
static var looks := {}

func _ready() -> void:
	var spot := hash(Vector2i(roundi(global_position.x * 10.0), roundi(global_position.z * 10.0)))
	rotation.y = float(absi(spot) % 3600) / 3600.0 * TAU
	var look := absi(spot) % LOOKS
	if looks.has(look):
		MeshMerge.apply(self, looks[look])
		return
	rng.seed = 7717 + look * 131
	build()
	looks[look] = MeshMerge.flatten(self)

func build() -> void:
	make_mats()
	var leaves := rng.randi_range(8, 12)
	for i in leaves:
		var ang := TAU * float(i) / float(leaves) + rng.randf_range(-0.2, 0.2)
		var length := RADIUS * rng.randf_range(0.6, 1.0)
		var lift := rng.randf_range(0.15, 0.55)   # some lie flat, some rise
		build_leaf(ang, length, lift)
	# A thin flower stalk now and then.
	if rng.randf() < 0.4:
		var stalk := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.012
		cm.bottom_radius = 0.018
		cm.height = 1.3
		cm.radial_segments = 5
		stalk.mesh = cm
		stalk.material_override = hair_mat
		stalk.position = Vector3(0, 0.65, 0)
		stalk.rotation.z = rng.randf_range(-0.15, 0.15)
		add_child(stalk)
		var bloom := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.06
		sm.height = 0.1
		bloom.mesh = sm
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.95, 0.88, 0.92)
		bloom.material_override = bm
		bloom.position = Vector3(0, 0.66, 0)
		stalk.add_child(bloom)

func make_mats() -> void:
	if leaf_mat != null:
		return
	leaf_mat = StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.5, 0.12, 0.08)
	leaf_mat.roughness = 0.55
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	hair_mat = StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.62, 0.14, 0.1)
	hair_mat.roughness = 0.6
	dew_mat = StandardMaterial3D.new()
	dew_mat.albedo_color = Color(0.92, 0.96, 0.9, 0.55)
	dew_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dew_mat.roughness = 0.02
	dew_mat.metallic_specular = 1.0
	dew_mat.rim_enabled = true
	dew_mat.rim = 1.0
	dew_mat.emission_enabled = true          # catches the light, so the glue glints even in the gloom
	dew_mat.emission = Color(0.7, 0.75, 0.65)
	dew_mat.emission_energy_multiplier = 0.25

# One leaf: a thin stalk widening into a round, cupped pad, ringed with hairs that each carry a drop.
func build_leaf(ang: float, length: float, lift: float) -> void:
	var dir := Vector3(cos(ang), lift, sin(ang)).normalized()
	var side := Vector3(-sin(ang), 0.0, cos(ang))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 8
	var rows := []
	for k in steps + 1:
		var t := float(k) / float(steps)
		var w := 0.025 if t < 0.45 else 0.025 + 0.16 * sin((t - 0.45) / 0.55 * PI) * length   # stalk, then the round pad
		var c := dir * length * t
		var cup := 0.04 * sin(clampf((t - 0.45) / 0.55, 0.0, 1.0) * PI)   # the pad cups upward
		rows.append([c + side * w + Vector3(0, cup, 0), c - side * w + Vector3(0, cup, 0)])
	for k in steps:
		var a0: Vector3 = rows[k][0]
		var b0: Vector3 = rows[k][1]
		var a1: Vector3 = rows[k + 1][0]
		var b1: Vector3 = rows[k + 1][1]
		for v in [a0, a1, b1, a0, b1, b0]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var leaf := MeshInstance3D.new()
	leaf.mesh = st.commit()
	leaf.material_override = leaf_mat
	leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(leaf)
	# The hairs round the pad, each with a drop of glue on its tip.
	var hairs := 9
	for h in hairs:
		var t := 0.55 + 0.45 * float(h) / float(hairs - 1)
		var sgn := -1.0 if h % 2 == 0 else 1.0
		var w := 0.16 * sin((t - 0.45) / 0.55 * PI) * length
		var base := dir * length * t + side * w * sgn * 0.9
		var out := (side * sgn * 0.7 + Vector3.UP * 0.7 + dir * 0.2).normalized()
		var hl := rng.randf_range(0.08, 0.15)
		var hair := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.004
		cm.bottom_radius = 0.008
		cm.height = hl
		cm.radial_segments = 4
		cm.rings = 1
		hair.mesh = cm
		hair.material_override = hair_mat
		hair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hair.transform = Transform3D(Basis(Quaternion(Vector3.UP, out)), base + out * hl * 0.5)
		add_child(hair)
		var dew := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.018
		sm.height = 0.036
		sm.radial_segments = 6
		sm.rings = 3
		dew.mesh = sm
		dew.material_override = dew_mat
		dew.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dew.position = base + out * hl
		add_child(dew)

func _physics_process(delta: float) -> void:
	if ant == null or not is_instance_valid(ant):
		return
	cool -= delta
	if cool > 0.0:
		return
	var off := ant.global_position - global_position
	if Vector2(off.x, off.z).length() < RADIUS * 0.85 and absf(off.y) < 1.2:
		if ant.stick(HOLD):
			cool = COOLDOWN
