class_name Find
extends Node3D

# Small things to pick up along the way, so a walk across the world is never empty:
#   dew    a dew drop sparkling on the ground: walk into it for a drink of water
#   crumb  a fallen crumb of something sweet: walk into it for a little sugar
#   aphid  a fat green aphid on a grass stem: stroke it with your antennae (walk up to it) and it gives
#          you a drop of honeydew (sugar), like real ants farm aphids. It stays, and has more later.
# Picked up by Travel (managers/travel.gd).

const KINDS := {
	"dew": {"give": "water", "amount": 6.0, "label": "a dew drop", "again": -1.0},
	"crumb": {"give": "sugar", "amount": 2.0, "label": "a sweet crumb", "again": -1.0},
	"aphid": {"give": "sugar", "amount": 4.0, "label": "honeydew from an aphid", "again": 90.0},
}

var kind := "dew"
var wait := 0.0          # an aphid has no honeydew for this long after giving some
var body: Node3D
var drop: MeshInstance3D  # the aphid's honeydew drop, shown when it is ready

static var meshes := {}
static var mats := {}

func _ready() -> void:
	Registry.add(self, "finds")
	body = Node3D.new()
	add_child(body)
	match kind:
		"dew":
			var mi := MeshInstance3D.new()
			mi.mesh = shared_sphere("dew", 0.3, 0.2)
			mi.material_override = material("dew")
			mi.position.y = 0.14
			body.add_child(mi)
		"crumb":
			var mi := MeshInstance3D.new()
			mi.mesh = crumb_mesh()
			mi.material_override = material("crumb")
			mi.position.y = 0.1
			mi.rotation = Vector3(randf() * 0.4, randf() * TAU, randf() * 0.4)
			body.add_child(mi)
		"aphid":
			var mi := MeshInstance3D.new()
			mi.mesh = aphid_mesh()
			mi.material_override = material("aphid")
			mi.rotation.y = randf() * TAU
			body.add_child(mi)
			drop = MeshInstance3D.new()
			drop.mesh = shared_sphere("honey", 0.09, 0.09)
			drop.material_override = material("honey")
			drop.position = Vector3(0, 0.62, 0) + mi.basis * Vector3(0, 0, 0.38)
			body.add_child(drop)
	for c in body.get_children():
		(c as GeometryInstance3D).visibility_range_end = Main.GRASS_FADE_END

func ready_to_give() -> bool:
	return wait <= 0.0

func _process(delta: float) -> void:
	wait -= delta
	if wait <= 0.0:
		if drop != null:
			drop.visible = true
		set_process(false)

# The ant took it. Dew and crumbs are gone; an aphid makes more honeydew later.
func taken() -> void:
	var again: float = KINDS[kind]["again"]
	if again < 0.0:
		queue_free()
		return
	wait = again
	if drop != null:
		drop.visible = false
	set_process(true)

static func shared_sphere(key: String, r: float, h: float) -> SphereMesh:
	if meshes.has(key):
		return meshes[key]
	var s := SphereMesh.new()
	s.radius = r
	s.height = h * 2.0
	s.radial_segments = 14
	s.rings = 7
	meshes[key] = s
	return s

static func material(key: String) -> Material:
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"dew":
			m.albedo_color = Color(0.85, 0.93, 1.0, 0.45)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.0
			m.metallic_specular = 1.0
			m.rim_enabled = true
			m.rim = 1.0
			m.emission_enabled = true
			m.emission = Color(0.55, 0.75, 1.0)
			m.emission_energy_multiplier = 0.35   # a sparkle you can spot
		"honey":
			m.albedo_color = Color(1.0, 0.85, 0.4, 0.7)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.emission_enabled = true
			m.emission = Color(1.0, 0.75, 0.2)
			m.emission_energy_multiplier = 0.6
		_:
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.roughness = 0.55 if key == "aphid" else 0.8
			if key == "aphid":
				m.subsurf_scatter_enabled = true
				m.subsurf_scatter_strength = 0.5
	mats[key] = m
	return m

# A crumb: an irregular golden lump with a darker crust.
static func crumb_mesh() -> ArrayMesh:
	if meshes.has("crumb"):
		return meshes["crumb"]
	var b := Flora.Builder.new()
	FloraModels.grid(b, 5, 8, true, true,
		func(u: float, v: float) -> Vector3:
			var t := PI * u
			var a := TAU * v
			var k := 1.0 + 0.18 * sin(a * 3.0 + 1.0) * sin(t * 2.0) + 0.1 * sin(a * 5.0 + t * 3.0)
			return Vector3(sin(t) * cos(a) * 0.26, -cos(t) * 0.15, sin(t) * sin(a) * 0.2) * k,
		func(u: float, v: float) -> Color:
			return Color(0.9, 0.72, 0.42).lerp(Color(0.62, 0.38, 0.16), smoothstep(0.3, 0.9, absf(sin(u * 7.0 + v * 11.0)))))
	meshes["crumb"] = b.build()
	return meshes["crumb"]

# An aphid on a grass stem: a fat pear-shaped green body, small head, long legs and the two little
# tubes (cornicles) on its back, clinging partway up a stem.
static func aphid_mesh() -> ArrayMesh:
	if meshes.has("aphid"):
		return meshes["aphid"]
	var b := Flora.Builder.new()
	var green := Color(0.45, 0.7, 0.22)
	FloraModels.leaf(b, Vector3(0, 0, 0), Vector3(0.05, 1.0, 0.0), 1.1, 0.12, FloraModels.STRAP, 0.1, 0.25, Color(0.24, 0.42, 0.14), Color(0.4, 0.58, 0.24), 0.2, 0.0, null, 6, 2)
	var at := Vector3(0.03, 0.5, 0.0)
	FloraModels.grid(b, 6, 10, true, true,
		func(u: float, v: float) -> Vector3:
			var t := PI * u
			var a := TAU * v
			var swell := 0.8 + 0.4 * u   # fatter toward the rear
			return at + Vector3(cos(a) * sin(t) * 0.13 * swell, sin(a) * sin(t) * 0.11 * swell + 0.1, lerpf(-0.18, 0.26, u)),
		func(u: float, _v: float) -> Color: return green.lerp(Color(0.6, 0.8, 0.3), u * 0.4))
	FloraModels.blob(b, at + Vector3(0, 0.09, -0.22), Vector3(0.06, 0.055, 0.06), green.darkened(0.2), 6, 3)
	for side in [-1.0, 1.0]:
		FloraModels.spike(b, at + Vector3(side * 0.05, 0.2, 0.22), Vector3(side * 0.3, 0.8, 0.6), 0.1, 0.012, green.darkened(0.3), 3)
		for k in 3:
			var z := -0.08 + 0.12 * float(k)
			FloraModels.tube(b, [at + Vector3(side * 0.08, 0.06, z), at + Vector3(side * 0.2, 0.12, z), at + Vector3(side * 0.24, -0.02, z + 0.02)], 0.01, 0.007, green.darkened(0.25), green.darkened(0.35), 3, 2)
		FloraModels.tube(b, [at + Vector3(side * 0.03, 0.12, -0.26), at + Vector3(side * 0.1, 0.22, -0.36), at + Vector3(side * 0.16, 0.24, -0.5)], 0.007, 0.004, green.darkened(0.3), green.darkened(0.3), 3, 2)
	meshes["aphid"] = b.build()
	return meshes["aphid"]
