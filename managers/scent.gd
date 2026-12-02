class_name Scent
extends Node

# Scent sense. Press Z to taste the air with your antennae: for a few seconds, faint wisps of scent rise
# from things nearby and drift toward you, coloured by what they are, so you can follow them back to
# their source. The world goes a little dim and purple while you smell, so the wisps stand out.
#
#   yellow   food: sugar, crumbs, aphids
#   blue     water: dew drops, pools and lakes
#   green    resources: pebbles, fiber, silk, resin, crystals, glow, shells
#   gold     a biome relic
#   red      danger: creatures that are not friendly
#   violet   home: your queen

const RANGE := 80.0
const DURATION := 8.0
const COOLDOWN := 4.0
const PER_KIND := 6           # the nearest few of each kind
const MOTES := 18             # motes in each wisp
const PLUME := 18.0           # how far a wisp drifts toward you

const COLOURS := {
	"food": Color(1.0, 0.82, 0.25), "water": Color(0.35, 0.7, 1.0), "resource": Color(0.45, 1.0, 0.45),
	"relic": Color(1.0, 0.92, 0.55), "danger": Color(1.0, 0.25, 0.2), "home": Color(0.75, 0.55, 1.0),
}

var m: Main
var time_left := 0.0
var cool := 0.0
var sources: Array = []        # [Node3D or null, fixed position, colour]
var mm: MultiMesh
var mmi: MultiMeshInstance3D
var tint: ColorRect
var told := false
var clock := 0.0

func setup(main: Main) -> void:
	m = main
	var quad := QuadMesh.new()
	quad.size = Vector2(0.45, 0.45)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.disable_fog = true
	mat.albedo_texture = Effects.soft_texture()
	mat.no_depth_test = false
	quad.material = mat
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 200.0
	mmi.visible = false
	add_child(mmi)
	var layer := CanvasLayer.new()
	layer.layer = -1   # under the HUD
	add_child(layer)
	tint = ColorRect.new()
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.color = Color(0.25, 0.1, 0.35, 0.0)
	layer.add_child(tint)

# Z was pressed.
func smell() -> void:
	if time_left > 0.0:
		return
	if cool > 0.0:
		m.show_message("Your antennae need a moment before you can smell again.")
		return
	gather()
	time_left = DURATION
	mmi.visible = true
	mm.instance_count = maxi(sources.size(), 1) * (MOTES + 1)
	if not told:
		told = true
		m.show_message("You taste the air. Yellow: food. Blue: water. Green: resources. Gold: relic. Red: danger. Violet: home. Follow a wisp back to its source.")
	elif sources.is_empty():
		m.show_message("You smell nothing interesting nearby.")

func gather() -> void:
	sources.clear()
	var here := m.ant.global_position
	var found := {}
	for k in COLOURS:
		found[k] = []
	for node in Registry.of("pickups"):
		var p := node as Pickup
		if p == null or p.amount <= 0:
			continue
		var kind := "food" if p.kind == "sugar" else ("relic" if p.kind == "relic" else "resource")
		found[kind].append(p)
	for node in Registry.of("finds"):
		var f := node as Find
		if f == null or not f.ready_to_give():
			continue
		found["water" if f.kind == "dew" else "food"].append(f)
	for node in Registry.of("creatures"):
		var c := node as Creature
		if c == null or c.health <= 0.0 or c is Firefly:
			continue
		found["danger"].append(c)
	if is_instance_valid(m.queen):
		found["home"].append(m.queen)
	for k in found:
		var list: Array = found[k].filter(func(n: Node3D) -> bool: return is_instance_valid(n) and n.global_position.distance_to(here) < RANGE)
		list.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
		for i in mini(list.size(), PER_KIND):
			sources.append([list[i], list[i].global_position, COLOURS[k]])
	# Pools and lakes.
	var pools := 0
	for p in m.water.built_water:
		if not (p is Dictionary and p.has("x") and p.has("z")):
			continue   # rivers have no single middle
		var pos := Vector3(float(p["x"]), 0.0, float(p["z"]))
		pos.y = m.terrain.ground_height(pos.x, pos.z) + 1.0
		if pos.distance_to(here) < RANGE and pools < 3:
			pools += 1
			sources.append([null, pos, COLOURS["water"]])

func _process(delta: float) -> void:
	clock += delta
	cool -= delta
	if time_left <= 0.0:
		tint.color.a = move_toward(tint.color.a, 0.0, delta * 0.6)
		return
	time_left -= delta
	var fade := clampf(minf(time_left, DURATION - time_left) / 0.8, 0.0, 1.0)
	tint.color.a = 0.24 * fade
	if time_left <= 0.0:
		mmi.visible = false
		cool = COOLDOWN
		return
	var ant_pos := m.ant.global_position + Vector3(0, 0.5, 0)
	var n := 0
	for s in sources:
		var node = s[0]
		var src: Vector3 = s[1]
		if node != null and is_instance_valid(node):
			src = (node as Node3D).global_position
		var col: Color = s[2]
		var to := ant_pos - src
		var dist := to.length()
		var dir := to / maxf(dist, 0.01)
		var side := dir.cross(Vector3.UP).normalized()
		var length := minf(dist * 0.8, PLUME)
		var phase := src.x * 0.37 + src.z * 0.21
		# The wisp: motes drifting from the source toward you, swaying and spreading as they go.
		for k in MOTES:
			var t := fposmod(float(k) / float(MOTES) + clock * 0.18, 1.0)
			var sway := sin(t * 7.0 + clock * 1.7 + phase) * (0.3 + 1.6 * t)
			var p := src + dir * length * t + side * sway + Vector3(0, 0.4 + 0.8 * t + 0.4 * sin(t * 5.0 + phase), 0)
			var a := fade * (1.0 - t * 0.8) * smoothstep(0.0, 0.12, t)
			mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * (0.7 + 1.3 * t)), p))
			mm.set_instance_color(n, Color(col.r, col.g, col.b, a))
			n += 1
		# A brighter glow at the source itself, pulsing.
		var pulse := 1.6 + 0.4 * sin(clock * 4.0 + phase)
		mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * pulse), src + Vector3(0, 0.6, 0)))
		mm.set_instance_color(n, Color(col.r, col.g, col.b, fade))
		n += 1
	mm.visible_instance_count = n
