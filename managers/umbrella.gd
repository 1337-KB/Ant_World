extends Node

# The leaf umbrella: a broad clover leaf on its stalk, stiffened with resin and bound with silk
# (crafted, ui/crafting.gd). Pick it on the hotbar ring and you hold it open over your head; turn
# away from it (or press its number again) to fold it away.
#
#   Open        Rain cannot hurt you (travel.gd exposed()). You walk at 70% speed and cannot sprint,
#               dash, dig, spray acid, light fires or throw rocks: both front legs are busy holding it.
#   Wear        A leaf does not last. Each second it is open in the rain uses a second of its 2 minutes
#               of rain life (about six or seven showers). Open in dry weather it wears four times more
#               slowly. And whether you use it or not, it wilts 3 days (30 minutes) after you make it.
#               It browns as it wears, and when it is spent it falls apart. Only one at a time.

const RAIN_LIFE := 120.0       # seconds open in the rain before it is spent
const DRY_WEAR := 0.25         # wear per second open when it is not raining on you
const WILT_TIME := 1800.0      # seconds after it is made that it wilts anyway (3 days of 10 minutes)
const WALK := 0.7              # how fast you walk while holding it open

var m: Main
var model: Node3D
var leaves: Array = []         # the three leaflets' materials, browned as it wears
static var leaf_mat_base: StandardMaterial3D

func setup(main: Main) -> void:
	m = main
	model = build_model()
	model.visible = false
	m.ant.add_child(model)
	model.position = Vector3(0, 0.5, -0.12)

# How much is left, 1 new to 0 spent.
func condition() -> float:
	return clampf(1.0 - maxf(m.ant.umbrella_wear / RAIN_LIFE, m.ant.umbrella_age / WILT_TIME), 0.0, 1.0)

func owned() -> bool:
	return int(m.crafting.items.get("umbrella", 0)) > 0

func _process(delta: float) -> void:
	if m == null or m.ant == null or m.crafting == null:
		return
	if not owned():
		m.ant.umbrella_open = false
		model.visible = false
		return
	var open := m.crafting.held_type() == "umbrella"
	m.ant.umbrella_open = open
	model.visible = open
	m.ant.umbrella_age += delta
	if open:
		var rained_on := m.travel.rain_time > 0.0 and m.atmos.openness > 0.55 and m.atmos.rain_open > 0.55 and not m.ant.hidden
		m.ant.umbrella_wear += delta * (1.0 if rained_on else DRY_WEAR)
		# It sways a little as you walk, and leans back into the wind of moving.
		var t := Time.get_ticks_msec() * 0.001
		var move := clampf(Vector3(m.ant.velocity.x, 0, m.ant.velocity.z).length() / 8.0, 0.0, 1.0)
		model.rotation = Vector3(0.08 * move + sin(t * 2.1) * 0.04, 0.0, sin(t * 1.7) * 0.05 * (0.5 + move))
	# Browning as it wears.
	var c := condition()
	var col := Color(0.3, 0.56, 0.2).lerp(Color(0.52, 0.42, 0.2), 1.0 - c)
	for mat: StandardMaterial3D in leaves:
		mat.albedo_color = col
	if c <= 0.0:
		m.crafting.remove_item("umbrella")
		m.ant.umbrella_open = false
		model.visible = false
		m.ant.umbrella_wear = 0.0
		m.ant.umbrella_age = 0.0
		m.show_message("Your leaf umbrella wilted and fell apart.")

# A fresh umbrella was just made.
func made() -> void:
	m.ant.umbrella_wear = 0.0
	m.ant.umbrella_age = 0.0
	m.show_message("Leaf umbrella made. Pick its slot to hold it over your head in the rain.")

func hud_text() -> String:
	return "Holding the leaf umbrella (%d%% left): rain can't hurt you, but you walk slowly\n[Same number or Alt ring centre] fold it away" % roundi(condition() * 100.0)

# ---------- The model ----------

# A clover stalk with three heart-shaped leaflets spread on top. In ant space: the stalk starts at the
# ant's back, the leaf spreads about a unit to each side.
func build_model() -> Node3D:
	var root := Node3D.new()
	var stalk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.035
	cm.height = 1.3
	cm.radial_segments = 8
	stalk.mesh = cm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.36, 0.5, 0.22)
	smat.roughness = 0.8
	stalk.material_override = smat
	stalk.position = Vector3(0, 0.65, 0)
	stalk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(stalk)
	for k in 3:
		var a := TAU * float(k) / 3.0 + 0.5
		var leaf := MeshInstance3D.new()
		leaf.mesh = leaflet_mesh()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.3, 0.56, 0.2)
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.55
		leaf.material_override = mat
		leaves.append(mat)
		leaf.position = Vector3(0, 1.3, 0)
		leaf.rotation = Vector3(0, -a, 0)
		root.add_child(leaf)
	return root

static var leaflet: ArrayMesh
# One heart-shaped leaflet lying along +X from the stalk tip, curving down at its edges and tip,
# with a pale midrib and the pale chevron clover leaves have.
static func leaflet_mesh() -> ArrayMesh:
	if leaflet != null:
		return leaflet
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nl := 12
	var nw := 8
	var L := 1.05
	var pts := []
	for i in nl + 1:
		var t := float(i) / float(nl)
		# Heart shape: narrow at the stalk, widest past the middle, a notch at the tip.
		var half := 0.55 * sin(PI * pow(t, 0.75)) * (1.0 - 0.25 * smoothstep(0.85, 1.0, t)) + 0.02
		var row := []
		for j in nw + 1:
			var s := float(j) / float(nw) * 2.0 - 1.0
			var x := t * L - 0.12 * smoothstep(0.8, 1.0, t) * (1.0 - absf(s))   # the notch
			var z := s * half
			var y := -0.18 * t * t - 0.12 * s * s * t   # droops at the tip and the edges
			var shade := 1.0
			if absf(s) < 0.07:
				shade = 1.25   # midrib
			elif absf(absf(s) - (0.25 + 0.5 * t)) < 0.06 and t > 0.25 and t < 0.75:
				shade = 1.18   # the pale chevron
			row.append([Vector3(x, y, z), Color(shade, shade, shade * 0.9)])
		pts.append(row)
	for i in nl:
		for j in nw:
			var q := [pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j], pts[i + 1][j + 1], pts[i][j + 1]]
			for v in q:
				st.set_color(v[1])
				st.add_vertex(v[0])
	st.generate_normals()
	leaflet = st.commit()
	return leaflet
