class_name Painting
extends Node

# Painting with dye. Hold Alt for the wheel and take a colour from its paint tab to take out your dye pots
# (hotbar_arc.gd); take anything from its resources tab to put them away.
#   [Hold Alt] the wheel's paint tab: every colour you can mix
#   [1-7]   put a pigment in the mix, or take it out (see pigments.gd). One pigment gives its own colour; two
#           mix like paint (yellow and blue make green, chalk makes a colour paler, charcoal darker).
#   [X]     switch between spraying and stencils
# Spray: hold left click to spray the mix on the ground, tunnel walls and sculptures. Right click washes dye off
# (and wipes away any sign you hit), using a little water.
# Stencils: click to stamp a crisp sign where you aim, in the mix colour: arrows, Adinkra symbols, or words you
# type (press Enter to type them). The mouse wheel picks the stencil, [ ] its size.
#
# Dye is mixed a pot at a time: a pot costs one of each pigment in the mix and some water, and gives POT_SPRAYS
# sprays (a stencil takes STENCIL_SPRAYS). The ground is sampled once per unit, so sprayed patches are soft; for
# crisp lines use a stencil, or paint on a sculpture (four times finer).

const REACH := 16.0
const BRUSH_MIN := 0.6
const BRUSH_MAX := 3.0
const BRUSH_STEP := 0.2
const POT_SPRAYS := 40
const POT_WATER := 3.0
const STENCIL_SPRAYS := 4
const WASH_WATER := 0.12       # water used each time you wash
const SPRAY_EVERY := 0.07

enum { SPRAY, STENCIL }
const STENCILS := ["arrow_up", "arrow_right", "arrow_down", "arrow_left", "sankofa", "fihankra", "akoben", "bese_saka",
		"aya", "nyansapo", "adinkrahene", "mframadan", "akofena", "text"]
const STENCIL_LABELS := {
	"arrow_up": "Arrow up", "arrow_right": "Arrow right", "arrow_down": "Arrow down", "arrow_left": "Arrow left",
	"sankofa": "Sankofa (go back home)", "fihankra": "Fihankra (the colony)", "akoben": "Akoben (danger)",
	"bese_saka": "Bese saka (food)", "aya": "Aya (endurance)", "nyansapo": "Nyansapo (wisdom)",
	"adinkrahene": "Adinkrahene (the queen)", "mframadan": "Mframadan (shelter)", "akofena": "Akofena (fight)",
	"text": "Words",
}

var m: Main
var on := false
var tool := SPRAY
var mix: Array = []              # one or two pigment kinds
var brush := 1.2
var stencil := 0
var words := "THIS WAY"
var pots := {}                   # colour number -> sprays left in the pot mixed for it
var signs: Array = []            # {"pos", "normal", "up", "size", "stencil", "words", "dye", "node"}
var sign_root: Node3D
var textures := {}               # stencil (or "text:" + words) -> its picture
var cool := 0.0
var lock := false
var was_down := false
var last_point := Vector3.INF
var hint := ""
var hint_t := 0.0
var preview: MeshInstance3D
var text_layer: CanvasLayer
var text_box: LineEdit

func setup(main: Main) -> void:
	m = main
	Pigments.setup()
	sign_root = Node3D.new()
	sign_root.name = "Signs"
	m.add_child(sign_root)
	preview = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 10
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	preview.material_override = pm
	preview.mesh = sm
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview.visible = false
	m.add_child(preview)
	text_layer = CanvasLayer.new()
	text_layer.layer = 20
	text_layer.visible = false
	add_child(text_layer)
	text_box = LineEdit.new()
	text_box.placeholder_text = "Type the words for your sign, then press Enter"
	text_box.max_length = 24
	text_box.custom_minimum_size = Vector2(520, 48)
	text_box.add_theme_font_size_override("font_size", 26)
	text_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	text_box.text_submitted.connect(_on_words)
	text_layer.add_child(text_box)

# ---------- Mode and controls ----------

# Takes out your dye pots: a colour taken from the wheel's paint tab (hotbar_arc.gd). They are put away by taking
# anything from its resources tab, by building, moulding or planting.
func take_out() -> void:
	if on:
		return
	on = true
	lock = true
	last_point = Vector3.INF
	m.building.build_mode = false
	m.crafting.deselect()
	if m.mould != null:
		m.mould.on = false
	if m.planting != null:
		m.planting.on = false
	m.show_message("Painting. [1-7] put pigments in the mix, hold left click to spray, right click to wash. [X] stencils. [Hold Alt] and take something from the resources tab to put it away.")

func select_pigment(i: int) -> void:
	if i < 0 or i >= Pigments.KINDS.size():
		return
	var kind: String = Pigments.KINDS[i]
	if mix.has(kind):
		mix.erase(kind)
	else:
		mix.append(kind)
		if mix.size() > 2:
			mix.pop_front()
	if int(m.ant.inventory[kind]) <= 0 and mix.has(kind):
		say("You have no %s. %s is found in %s." % [Pigments.LABELS[kind].to_lower(), Pigments.LABELS[kind], Pigments.where(kind)])

func toggle_tool() -> void:
	tool = STENCIL if tool == SPRAY else SPRAY
	lock = true

func wheel(up: bool) -> void:
	if tool == STENCIL:
		stencil = (stencil + (1 if up else -1) + STENCILS.size()) % STENCILS.size()
	else:
		change_brush(BRUSH_STEP if up else -BRUSH_STEP)

func change_brush(amount: float) -> void:
	brush = clampf(snappedf(brush + amount, 0.1), BRUSH_MIN, BRUSH_MAX)

# Enter: type the words for a sign.
func ask_words() -> void:
	if tool != STENCIL:
		return
	stencil = STENCILS.find("text")
	text_layer.visible = true
	text_box.text = words
	text_box.select_all()
	text_box.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	m.ant.controls_locked = true

func _on_words(t: String) -> void:
	words = t.strip_edges().to_upper()
	if words == "":
		words = "THIS WAY"
	text_layer.visible = false
	text_box.release_focus()
	m.ant.controls_locked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	lock = true

func say(text: String) -> void:
	hint = text
	hint_t = 3.0

func mix_name() -> String:
	if mix.is_empty():
		return "nothing yet"
	var names: Array = []
	for k in mix:
		names.append(Pigments.COLOUR_NAMES[k])
	return " + ".join(names)

func hud_text() -> String:
	var t := "\nPAINTING   mix: %s   water %d\n" % [mix_name(), floori(m.ant.water)]
	for i in Pigments.KINDS.size():
		var k: String = Pigments.KINDS[i]
		t += "%s[%d] %s %d   " % ["> " if mix.has(k) else "  ", i + 1, Pigments.COLOUR_NAMES[k], int(m.ant.inventory[k])]
	if tool == SPRAY:
		t += "\nSPRAY   [Hold Alt] pick a colour (resources tab: put away)   [Hold left click] spray   [Right click] wash off   [Mouse wheel or [ ]] spray size   [X] stencils"
	else:
		var st: String = STENCILS[stencil]
		var label: String = STENCIL_LABELS[st] + ((": " + words) if st == "text" else "")
		t += "\nSTENCIL: %s   [Hold Alt] pick a colour   [Left click] stamp   [Right click] wipe   [Mouse wheel] next stencil   [ ]] size   [Enter] type words   [X] spray" % label
	if hint != "":
		t += "\n" + hint
	return t

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	if on and (m.building.build_mode or m.crafting.held_type() != "" or (m.mould != null and m.mould.on)):
		on = false
	hint_t -= delta
	if hint_t <= 0.0:
		hint = ""
	if on and not text_layer.visible:
		handle(delta)
	update_preview()

func handle(delta: float) -> void:
	cool -= delta
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not m.ant.controls_locked
	var lmb := captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var rmb := captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if lock:
		if lmb or rmb:
			return
		lock = false
	var pressed := (lmb or rmb) and not was_down
	was_down = lmb or rmb
	if not (lmb or rmb):
		last_point = Vector3.INF
		return
	if tool == STENCIL:
		if not pressed:
			return
		var hit := aim()
		if hit.is_empty():
			return
		if rmb:
			wash(hit["pos"], maxf(brush, 1.0), false)
		else:
			stamp(hit)
		return
	if cool > 0.0:
		return
	cool = SPRAY_EVERY
	var hit2 := aim()
	if hit2.is_empty():
		return
	var point: Vector3 = hit2["pos"]
	# A drag lays a continuous line of spray, a few dabs a frame at most.
	var pts: Array[Vector3] = [point]
	if last_point != Vector3.INF and last_point.distance_to(point) < 4.0:
		pts.clear()
		var steps := mini(4, maxi(1, ceili(last_point.distance_to(point) / (brush * 0.6))))
		for i in range(1, steps + 1):
			pts.append(last_point.lerp(point, float(i) / steps))
	last_point = point
	if rmb:
		for p in pts:
			wash(p, brush, true)
		return
	var id := Pigments.mix_id(mix)
	if id == 0:
		say("Put a pigment in the mix first: [1-7].")
		return
	for p in pts:
		if not take_spray(id, 1):
			return
		spray(p, hit2["mud"], id)

# Uses n sprays of colour id, mixing a new pot if the last one ran out. False if you cannot.
func take_spray(id: int, n: int) -> bool:
	if int(pots.get(id, 0)) < n:
		for k in mix:
			if int(m.ant.inventory[k]) <= 0:
				say("Out of %s. %s is found in %s." % [Pigments.LABELS[k].to_lower(), Pigments.LABELS[k], Pigments.where(k)])
				return false
		if m.ant.water < POT_WATER:
			say("Not enough water to mix dye. Drink at a pool (hold F).")
			return false
		for k in mix:
			m.ant.inventory[k] = int(m.ant.inventory[k]) - 1
		m.ant.water -= POT_WATER
		pots[id] = int(pots.get(id, 0)) + POT_SPRAYS
	pots[id] = int(pots[id]) - n
	return true

func spray(p: Vector3, on_mud: bool, id: int) -> void:
	if on_mud and m.mould != null:
		m.mould.paint(p, brush * 0.6, id)
		return
	var dirty := m.world.paint_sphere(p, brush, id)
	if not dirty.is_empty():
		m.stream.mark_edited(dirty)
		m.stream.queue_remesh(dirty, p)

func wash(p: Vector3, r: float, ground_too: bool) -> void:
	if m.ant.water < WASH_WATER:
		say("No water to wash with. Drink at a pool (hold F).")
		return
	m.ant.water -= WASH_WATER
	for s in signs.duplicate():
		if (s["pos"] as Vector3).distance_to(p) < r + float(s["size"]) * 0.4:
			if is_instance_valid(s["node"]):
				(s["node"] as Node).queue_free()
			signs.erase(s)
	if not ground_too:
		return
	if m.mould != null:
		m.mould.paint(p, r * 0.6, 0)
	var dirty := m.world.paint_sphere(p, r, 0)
	if not dirty.is_empty():
		m.stream.mark_edited(dirty)
		m.stream.queue_remesh(dirty, p)

# Where you are aiming: the ground (found by marching through it) or a sculpture (by the physics engine),
# whichever is nearer. {pos, normal, mud} or empty.
func aim() -> Dictionary:
	var cam := m.ant.camera
	var from := cam.global_position
	var dir := -cam.global_transform.basis.z
	var best := {}
	var g = m.world.raycast(from, dir, REACH)
	if g != null:
		best = {"pos": g, "normal": ground_normal(g), "mud": false}
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * REACH)
	q.exclude = [m.ant.get_rid()]
	q.collision_mask = 1
	var hit := m.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and m.mould != null:
		var col := hit["collider"] as Node
		if col != null and col.get_parent() != null and col.get_parent().get_parent() == m.mould.root:
			var hp: Vector3 = hit["position"]
			if best.is_empty() or hp.distance_to(from) < (best["pos"] as Vector3).distance_to(from):
				best = {"pos": hp, "normal": hit["normal"], "mud": true}
	return best

func ground_normal(p: Vector3) -> Vector3:
	var w := m.world
	var e := 0.5
	var g := Vector3(
		w.sample_density(p + Vector3(e, 0, 0)) - w.sample_density(p - Vector3(e, 0, 0)),
		w.sample_density(p + Vector3(0, e, 0)) - w.sample_density(p - Vector3(0, e, 0)),
		w.sample_density(p + Vector3(0, 0, e)) - w.sample_density(p - Vector3(0, 0, e)))
	return (-g).normalized() if g.length() > 0.0001 else Vector3.UP

func update_preview() -> void:
	if not on or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or m.ant.controls_locked or tool != SPRAY:
		preview.visible = false
		return
	var hit := aim()
	if hit.is_empty():
		preview.visible = false
		return
	var pm := preview.material_override as StandardMaterial3D
	var id := Pigments.mix_id(mix)
	var c := Pigments.colour(id) if id > 0 else Color(1, 1, 1)
	pm.albedo_color = Color(c.r, c.g, c.b, 0.28)
	preview.global_position = hit["pos"]
	preview.scale = Vector3.ONE * (brush * 0.6 if hit["mud"] else brush)
	preview.visible = true

# ---------- Stencils ----------

func stamp(hit: Dictionary) -> void:
	var id := Pigments.mix_id(mix)
	if id == 0:
		say("Put a pigment in the mix first: [1-7].")
		return
	if not take_spray(id, STENCIL_SPRAYS):
		return
	var st: String = STENCILS[stencil]
	var up := m.ant.global_transform.basis.y
	var s := {"pos": hit["pos"], "normal": hit["normal"], "up": up, "size": maxf(1.2, brush * 1.6), "stencil": st,
			"words": words if st == "text" else "", "dye": id}
	s["node"] = make_sign(s)
	signs.append(s)

func make_sign(s: Dictionary) -> Decal:
	var n: Vector3 = (s["normal"] as Vector3).normalized()
	var up: Vector3 = s["up"]
	var u := up - n * up.dot(n)
	if u.length() < 0.1:
		u = Vector3.FORWARD - n * Vector3.FORWARD.dot(n)
	u = u.normalized()
	var z := -u                      # the top of the picture points along -Z
	var x := n.cross(z).normalized()
	var d := Decal.new()
	var key: String = s["stencil"] if s["stencil"] != "text" else "text:" + String(s["words"])
	var aspect := 1.0
	var rot := 0.0
	match String(s["stencil"]):
		"arrow_right": rot = -PI * 0.5
		"arrow_down": rot = PI
		"arrow_left": rot = PI * 0.5
		"text": aspect = 4.0
	if String(s["stencil"]).begins_with("arrow"):
		key = "arrow_up"
	d.modulate = Pigments.colour(int(s["dye"]))
	d.albedo_mix = 1.0
	var size: float = s["size"]
	d.size = Vector3(size * aspect, 1.6, size)
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	d.normal_fade = 0.25
	d.cull_mask = 1
	d.set_meta("stencil", key)
	var b := Basis(x, n, z).rotated(n, rot) if rot != 0.0 else Basis(x, n, z)
	sign_root.add_child(d)
	d.global_transform = Transform3D(b, s["pos"])
	d.texture_albedo = stencil_texture(key)
	return d

# The picture for a stencil, drawn once in white on clear (the sign's colour is applied when it is placed).
# It is drawn by a small viewport, kept as a plain picture once drawn, and the viewport is thrown away.
func stencil_texture(key: String) -> Texture2D:
	if textures.has(key):
		return textures[key]
	var vp := SubViewport.new()
	var text := key.begins_with("text:")
	vp.size = Vector2i(1024, 256) if text else Vector2i(256, 256)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := StencilCanvas.new()
	canvas.kind = key
	canvas.size = Vector2(vp.size)
	vp.add_child(canvas)
	add_child(vp)
	var tex := vp.get_texture()
	textures[key] = tex
	_keep.call_deferred(key, vp)
	return tex

func _keep(key: String, vp: SubViewport) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null and not img.is_empty():
		img.generate_mipmaps()
		var tex := ImageTexture.create_from_image(img)
		textures[key] = tex
		for d in sign_root.get_children():
			if d is Decal and d.get_meta("stencil", "") == key:
				(d as Decal).texture_albedo = tex
	vp.queue_free()

class StencilCanvas extends Control:
	var kind := ""
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		var ink := Color.WHITE
		match kind:
			"arrow_up":
				var shaft := PackedVector2Array([Vector2(-0.16, 0.85), Vector2(0.16, 0.85), Vector2(0.16, -0.1), Vector2(0.42, -0.1), Vector2(0.0, -0.9), Vector2(-0.42, -0.1), Vector2(-0.16, -0.1)])
				var pts := PackedVector2Array()
				for p in shaft:
					pts.append(c + p * r)
				draw_colored_polygon(pts, ink)
			"sankofa": MapIcons.sankofa(self, c, r * 1.15, 0.0, ink)
			"fihankra": MapIcons.fihankra(self, c, r * 1.2, 0.0, ink)
			"akoben": MapIcons.akoben(self, c, r * 1.2, 0.0, ink)
			"bese_saka": MapIcons.bese_saka(self, c, r * 1.15, 0.0, ink)
			"aya": MapIcons.aya(self, c, r * 1.15, 0.0, ink)
			"nyansapo": MapIcons.nyansapo(self, c, r * 1.3, 0.0, ink)
			"adinkrahene": MapIcons.adinkrahene(self, c, r * 1.5, 0.0, ink)
			"mframadan": MapIcons.mframadan(self, c, r * 1.2, 0.0, ink)
			"akofena": MapIcons.akofena(self, c, r * 1.2, 0.0, ink)
			_:
				if kind.begins_with("text:"):
					var t := kind.substr(5)
					var font := ThemeDB.fallback_font
					var fs := 150
					var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
					if w > size.x * 0.94:
						fs = int(fs * size.x * 0.94 / w)
						w = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
					var asc := font.get_ascent(fs)
					var desc := font.get_descent(fs)
					draw_string_outline(font, Vector2((size.x - w) * 0.5, c.y + (asc - desc) * 0.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, ink)
					draw_string(font, Vector2((size.x - w) * 0.5, c.y + (asc - desc) * 0.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)

# ---------- Saving ----------

func save_state() -> Dictionary:
	var out: Array = []
	for s in signs:
		out.append({"pos": s["pos"], "normal": s["normal"], "up": s["up"], "size": s["size"], "stencil": s["stencil"],
				"words": s["words"], "dye": s["dye"]})
	return {"signs": out, "pots": pots.duplicate()}

func restore_state(st: Dictionary) -> void:
	pots = st.get("pots", {}).duplicate()
	for e in st.get("signs", []):
		var s: Dictionary = e.duplicate()
		if not STENCILS.has(String(s.get("stencil", ""))):
			continue
		s["node"] = make_sign(s)
		signs.append(s)
