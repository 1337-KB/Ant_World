class_name SwampLife
extends Node3D

# The life of the swamp's standing water (terrain.gd gen_marsh, water.gd kind "marsh"):
#   leeches      swim in the swamp's water and one may latch on, slowly drinking your health. Climb out and
#                after a few seconds in the air it lets go and drops off.
#   duckweed     a scum of tiny bright leaves floating in patches, thickest along the edges.
#   lily pads    floating pads (lily_pad.gd), some in flower, that you can climb onto.
#   water striders skate across open water and flee from the ant.
#   bubbles      marsh gas rising now and then, swelling on the surface and popping with a little ring.
#   fluff        cattail seed drifting through the air in the gloom.
#   marsh lights at night, pale glows drifting low over the water; they fade away as you come close.
# Everything here happens near the ant only; nothing is saved.

var m: Main
var rng := RandomNumberGenerator.new()
var time := 0.0

func setup(main: Main) -> void:
	m = main
	rng.randomize()
	make_fluff()

func swamp_here() -> float:
	return m.atmos.gloom if m.atmos != null else 0.0

func _physics_process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	time += delta
	update_leeches(delta)
	update_bubbles(delta)
	update_fluff()
	update_lights(delta)

# ---------- Leeches ----------
const LEECH_CHANCE := 0.1      # chance each second, while swimming in swamp water, that one latches on
const LEECH_MAX := 3
const LEECH_DRAIN := 0.5       # health per second, each
const LEECH_LETGO := 3.0       # seconds out of the water before one drops off

var leeches: Array = []        # each: {"node": Node3D, "out": seconds out of water}
var leech_clock := 0.0
var leech_told := false

func in_swamp_water() -> bool:
	if not m.ant.swimming:
		return false
	var ws: Dictionary = m.water.water_source
	return not ws.is_empty() and str(ws.get("kind", "")) == "marsh"

func update_leeches(delta: float) -> void:
	var wet := in_swamp_water()
	if wet:
		leech_clock += delta
		if leech_clock >= 1.0:
			leech_clock -= 1.0
			if leeches.size() < LEECH_MAX and rng.randf() < LEECH_CHANCE:
				attach_leech()
	else:
		leech_clock = 0.0
	for i in range(leeches.size() - 1, -1, -1):
		var l: Dictionary = leeches[i]
		var node: Node3D = l["node"]
		if not is_instance_valid(node):
			leeches.remove_at(i)
			continue
		# Straight off your health, like hunger: armour does not keep a leech out.
		m.ant.health -= LEECH_DRAIN * delta
		# It throbs as it drinks, and its loose front end sways and lifts, so it reads as something alive.
		var s := 1.0 + sin(time * 5.0 + float(i) * 2.0) * 0.14
		node.scale = Vector3(s, s, 1.0 / s)
		var rest: Vector3 = node.get_meta("rest", Vector3.ZERO)
		node.rotation = rest + Vector3(sin(time * 3.1 + float(i)) * 0.25, sin(time * 2.3 + float(i) * 1.7) * 0.3, 0.0)
		if wet:
			l["out"] = 0.0
		else:
			l["out"] = float(l["out"]) + delta
			if float(l["out"]) >= LEECH_LETGO:
				drop_leech(node)
				leeches.remove_at(i)
	if m.ant.health <= 0.0 and not leeches.is_empty():
		for l in leeches:
			if is_instance_valid(l["node"]):
				(l["node"] as Node3D).queue_free()
		leeches.clear()
		m.ant.take_damage(0.0)   # lets the usual death and respawn run

func attach_leech() -> void:
	var piv: Node3D = m.ant.model.gaster_pivot if m.ant.model != null and m.ant.model.gaster_pivot != null else m.ant
	var leech := leech_mesh()
	# Somewhere on the side or underside of the abdomen, lying along it.
	# On the top and upper sides of the abdomen: above the water while you swim, and facing the camera.
	var a := PI * 0.5 + rng.randf_range(-0.7, 0.7)
	var z := rng.randf_range(0.26, 0.46)          # mid-abdomen (ant_model.gd: it runs 0 to 0.65 from the waist)
	leech.position = Vector3(cos(a) * 0.27, 0.04 + sin(a) * 0.25, z)   # resting on the shell, not sunk into it
	leech.rotation = Vector3(0.0, rng.randf_range(-0.5, 0.5), a - PI * 0.5)
	leech.set_meta("rest", leech.rotation)
	piv.add_child(leech)
	leeches.append({"node": leech, "out": 0.0})
	if not leech_told:
		leech_told = true
		m.show_message("A leech has latched on and is drinking your health! Climb out of the water and it will drop off.")
	else:
		m.show_message("Another leech latched on!")

# For the HUD: how many are on you right now.
func leech_count() -> int:
	return leeches.size()

func drop_leech(node: Node3D) -> void:
	var at := node.global_transform
	node.get_parent().remove_child(node)
	get_parent().add_child(node)
	node.global_transform = at
	var tw := node.create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "global_position", at.origin + Vector3(rng.randf_range(-0.3, 0.3), -0.8, rng.randf_range(-0.3, 0.3)), 0.5).set_ease(Tween.EASE_IN)
	tw.tween_property(node, "scale", Vector3.ONE * 0.6, 0.5)
	tw.chain().tween_callback(node.queue_free)

static var leech_mat: StandardMaterial3D
static var leech_shape: ArrayMesh

# A leech: a fat, flattened, ringed body, dark olive brown with faint stripes, wet and glossy.
func leech_mesh() -> Node3D:
	if leech_mat == null:
		leech_mat = StandardMaterial3D.new()
		leech_mat.vertex_color_use_as_albedo = true
		leech_mat.vertex_color_is_srgb = true
		leech_mat.albedo_color = Color(0.55, 0.55, 0.5)   # darkens the ringed colours further: nearly black, olive in the light
		leech_mat.roughness = 0.32
		leech_mat.metallic_specular = 0.4   # wet, but not so shiny it mirrors the sky
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings := 14
		var segs := 10
		var length := 0.4
		var pts := []
		for i in rings + 1:
			var t := float(i) / float(rings)
			var rad := sin(t * PI) * 0.075 * (1.0 + 0.12 * sin(t * PI * 9.0))   # the rings of its body
			var row := []
			for j in segs + 1:
				var ang := TAU * float(j) / float(segs)
				var p := Vector3(cos(ang) * rad * 1.25, sin(ang) * rad * 0.7, (t - 0.5) * length)
				var stripe := 0.5 + 0.5 * sin(ang * 2.0)
				var col := Color(0.1, 0.1, 0.05).lerp(Color(0.3, 0.26, 0.1), stripe * 0.6) * (0.85 + 0.15 * sin(t * PI * 9.0))
				row.append([p, col])
			pts.append(row)
		for i in rings:
			for j in segs:
				var quad := [pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j], pts[i + 1][j + 1], pts[i][j + 1]]
				for v in quad:
					st.set_color(v[1])
					st.add_vertex(v[0])
		st.generate_normals()
		leech_shape = st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = leech_shape
	mi.material_override = leech_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ---------- Decorating the water: duckweed and lily pads ----------
const PAD_EVERY := 260        # wet cells per lily pad (roughly)
const PADS_MAX := 6
const DUCKWEED_MAX := 5000

# Called once a swamp water body has been worked out (water.gd), with its wet cells known.
func decorate(p: Dictionary) -> void:
	if p.has("deco") and is_instance_valid(p["deco"]):
		return
	var cells: Dictionary = p.get("cells", {})
	if cells.is_empty():
		return
	var holder := Node3D.new()
	add_child(holder)
	p["deco"] = holder
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2i(roundi(float(p["x"])), roundi(float(p["z"]))))
	var keys: Array = cells.keys()
	var strider_rng := RandomNumberGenerator.new()
	strider_rng.seed = hash(Vector3i(roundi(float(p["x"])), roundi(float(p["z"])), 8491))
	var strider_count := mini(4, ceili(float(keys.size()) / 400.0))
	for i in strider_count:
		var cell: Vector2i = keys[strider_rng.randi() % keys.size()]
		var strider := WaterStrider.new()
		strider.ant = m.ant
		strider.water = p
		strider.water_manager = m.water
		holder.add_child(strider)
		strider.global_position = Vector3(cell.x, m.water.body_level_at(p, cell.x, cell.y) + 0.03, cell.y)
	# Lily pads, where the water is deep enough to float them.
	var n_pads := mini(PADS_MAX, int(float(keys.size()) / PAD_EVERY + r.randf()))
	var placed: Array[Vector2] = []
	for t in n_pads * 6:
		if placed.size() >= n_pads:
			break
		var c: Vector2i = keys[r.randi() % keys.size()]
		var level := m.water.body_level_at(p, c.x, c.y)
		var depth := level - float(cells[c])
		if depth < 0.9:
			continue
		var at := Vector2(c)
		var ok := true
		for q in placed:
			if q.distance_to(at) < 6.0:
				ok = false
		if not ok:
			continue
		placed.append(at)
		var pad := LilyPad.new()
		pad.lake = p
		pad.water_manager = m.water
		pad.radius = r.randf_range(1.1, 2.0)
		pad.flower = r.randf() < 0.25
		pad.stem_depth = depth
		holder.add_child(pad)
		pad.global_position = Vector3(c.x, level + 0.02, c.y)
	# Duckweed: patches of tiny floating leaves, thickest along the edges where the water is still.
	var spots := PackedVector3Array()
	var noise := FastNoiseLite.new()
	noise.seed = r.randi()
	noise.frequency = 0.08
	for c: Vector2i in keys:
		var edge := 0
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not cells.has(c + d):
				edge += 1
		# Thick mats in some places, clear water in others, and a fringe along the banks.
		var mat_n := noise.get_noise_2d(c.x, c.y)
		var want := smoothstep(0.05, 0.35, mat_n) + 0.25 * float(edge)
		if want < 0.2:
			continue
		var count := int(lerpf(3.0, 16.0, clampf(want, 0.0, 1.0)))
		for k in count:
			if spots.size() >= DUCKWEED_MAX:
				break
			var x := c.x + r.randf_range(-0.5, 0.5)
			var z := c.y + r.randf_range(-0.5, 0.5)
			spots.append(Vector3(x, m.water.body_level_at(p, x, z) + 0.035, z))
	if not spots.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = duckweed_leaf()
		mm.instance_count = spots.size()
		for i in spots.size():
			var s := r.randf_range(0.9, 1.6)
			var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, 1.0, s * r.randf_range(0.8, 1.1)))
			mm.set_instance_transform(i, Transform3D(b, spots[i]))
			mm.set_instance_color(i, Color(0.3, 0.46, 0.08).lerp(Color(0.5, 0.62, 0.14), r.randf()))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mmi)

static var duck_mesh: ArrayMesh

# One duckweed frond: a tiny flat oval leaf, two or three stuck together.
func duckweed_leaf() -> ArrayMesh:
	if duck_mesh != null:
		return duck_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for leaf in [[Vector2(0, 0), 0.09], [Vector2(0.1, 0.04), 0.07], [Vector2(-0.07, 0.08), 0.06]]:
		var c: Vector2 = leaf[0]
		var rr: float = leaf[1]
		for j in 8:
			var a0 := TAU * float(j) / 8.0
			var a1 := TAU * float(j + 1) / 8.0
			for v in [Vector2.ZERO, Vector2(cos(a0) * 1.3, sin(a0)), Vector2(cos(a1) * 1.3, sin(a1))]:
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(c.x + v.x * rr, 0.0, c.y + v.y * rr))
	duck_mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	duck_mesh.surface_set_material(0, mat)
	return duck_mesh

func forget(p: Dictionary) -> void:
	if p.has("deco"):
		if is_instance_valid(p["deco"]):
			(p["deco"] as Node3D).queue_free()
		p.erase("deco")

# ---------- Bubbles ----------
var bubble_clock := 0.0

# A spot on swamp water near the ant, or Vector3.INF.
func water_spot(near: float, far: float) -> Vector3:
	var a := m.ant.global_position
	for t in 6:
		var ang := rng.randf() * TAU
		var d := rng.randf_range(near, far)
		var x := a.x + cos(ang) * d
		var z := a.z + sin(ang) * d
		var lv := m.terrain.marsh_level_at(x, z)
		var s := m.water.water_surface_at(Vector3(x, lv - 0.3, z))
		if absf(s - lv) < 0.05:
			return Vector3(x, s, z)
	return Vector3.INF

func update_bubbles(delta: float) -> void:
	if swamp_here() < 0.3:
		return
	bubble_clock -= delta
	if bubble_clock > 0.0:
		return
	bubble_clock = rng.randf_range(0.4, 1.4)
	var at := water_spot(3.0, 22.0)
	if at == Vector3.INF:
		return
	for k in (1 if rng.randf() < 0.7 else rng.randi_range(2, 4)):   # sometimes a little string of them
		get_tree().create_timer(float(k) * 0.18).timeout.connect(bubble.bind(at + Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))))

static var bubble_mat: StandardMaterial3D
static var ring_mat: StandardMaterial3D

func bubble(at: Vector3) -> void:
	if bubble_mat == null:
		bubble_mat = StandardMaterial3D.new()
		bubble_mat.albedo_color = Color(0.5, 0.55, 0.4, 0.45)
		bubble_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bubble_mat.roughness = 0.03
		bubble_mat.metallic_specular = 1.0
		bubble_mat.rim_enabled = true
		bubble_mat.rim = 0.8
		ring_mat = StandardMaterial3D.new()
		ring_mat.albedo_color = Color(0.75, 0.8, 0.7, 0.5)
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var size := rng.randf_range(0.08, 0.2)
	var b := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 1.0   # a dome: the bottom half is under the water
	sm.is_hemisphere = true
	sm.radial_segments = 12
	sm.rings = 4
	b.mesh = sm
	b.material_override = bubble_mat
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(b)
	b.global_position = at
	b.scale = Vector3.ONE * 0.01
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector3.ONE * size, rng.randf_range(0.5, 1.1)).set_ease(Tween.EASE_OUT)
	tw.tween_interval(rng.randf_range(0.1, 0.5))
	tw.tween_callback(func() -> void:
		pop_ring(at, size)
		b.queue_free())

func pop_ring(at: Vector3, size: float) -> void:
	var r := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 16
	tm.ring_segments = 4
	r.mesh = tm
	r.material_override = ring_mat.duplicate()
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(r)
	r.global_position = at + Vector3(0, 0.01, 0)
	r.scale = Vector3(size, 0.02, size)
	var tw := r.create_tween()
	tw.set_parallel(true)
	tw.tween_property(r, "scale", Vector3(size * 6.0, 0.02, size * 6.0), 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(r.material_override, "albedo_color:a", 0.0, 0.9)
	tw.chain().tween_callback(r.queue_free)

# ---------- Cattail fluff ----------
var fluff: CPUParticles3D

func make_fluff() -> void:
	var c := Color(0.92, 0.9, 0.84)
	fluff = Effects.make(40, 9.0, 0.07, false, [Color(c.r, c.g, c.b, 0.0), Color(c.r, c.g, c.b, 0.75), Color(c.r, c.g, c.b, 0.0)], [0.7, 1.0, 0.9])
	fluff.emitting = false
	fluff.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fluff.emission_box_extents = Vector3(16.0, 3.0, 16.0)
	fluff.direction = Vector3(1, 0.1, 0.3)
	fluff.spread = 40.0
	fluff.initial_velocity_min = 0.2
	fluff.initial_velocity_max = 0.6
	fluff.gravity = Vector3(0.15, -0.02, 0.05)
	fluff.angular_velocity_min = -40.0
	fluff.angular_velocity_max = 40.0
	add_child(fluff)

func update_fluff() -> void:
	var on := swamp_here() > 0.4 and not m.atmos.night_creatures
	if fluff.emitting != on:
		fluff.emitting = on
	fluff.global_position = m.ant.global_position + Vector3(0, 2.5, 0)

# ---------- Marsh lights ----------
const LIGHTS_MAX := 4
var lights: Array = []          # each: {"node", "mat", "age", "life", "fade", "drift"}
static var light_mat: StandardMaterial3D

func update_lights(delta: float) -> void:
	var night := m.atmos.night_creatures and swamp_here() > 0.4
	if night and lights.size() < LIGHTS_MAX and rng.randf() < delta * 0.5:
		var at := water_spot(18.0, 45.0)
		if at != Vector3.INF:
			spawn_light(at + Vector3(0, rng.randf_range(0.5, 1.4), 0))
	var ant_p := m.ant.global_position
	for i in range(lights.size() - 1, -1, -1):
		var l: Dictionary = lights[i]
		var node: MeshInstance3D = l["node"]
		l["age"] = float(l["age"]) + delta
		var age := float(l["age"])
		var drift: Vector3 = l["drift"]
		node.global_position += drift * delta + Vector3(0, sin(age * 1.3 + float(i)) * 0.15 * delta, 0)
		var near := node.global_position.distance_to(ant_p) < 10.0
		if near or not night or age > float(l["life"]):
			l["fade"] = maxf(0.0, float(l["fade"]) - delta * (1.5 if near else 0.5))   # you come close and it is gone
		else:
			l["fade"] = minf(1.0, float(l["fade"]) + delta * 0.35)
		var flicker := 0.75 + 0.25 * sin(age * 7.0 + float(i) * 3.0) * sin(age * 2.3)
		var a := float(l["fade"]) * flicker
		(l["mat"] as StandardMaterial3D).albedo_color.a = a * 0.8
		(l["mat"] as StandardMaterial3D).emission_energy_multiplier = 2.5 * a
		if float(l["fade"]) <= 0.0 and age > 1.0:
			node.queue_free()
			lights.remove_at(i)

func spawn_light(at: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = Effects.soft_texture()
	mat.albedo_color = Color(0.7, 0.95, 0.85, 0.0)
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.9, 0.75)
	mat.emission_energy_multiplier = 0.0
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var node := MeshInstance3D.new()
	node.mesh = q
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_position = at
	var ang := rng.randf() * TAU
	lights.append({"node": node, "mat": mat, "age": 0.0, "life": rng.randf_range(12.0, 30.0), "fade": 0.0,
		"drift": Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(0.2, 0.6)})
