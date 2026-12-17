class_name ItemIcons
extends Node

# Little pictures of crafted items for the hotbar and the craft menu, made from the items' own 3D models: each one
# is placed in a small private scene with its own light and camera, drawn once, and kept as a plain picture.
# The first time a picture is asked for it is not ready yet (a frame or two); `changed` is emitted when it is.

signal changed

const SIZE := 128

var icons := {}        # item type -> Texture2D
var pending := {}      # item type -> true while it is being drawn

func icon(type: String) -> Texture2D:
	if icons.has(type):
		return icons[type]
	if not pending.has(type) and Crafting.RECIPES.has(type):
		pending[type] = true
		_draw_icon.call_deferred(type)
	return null

func ammo_icon(ammo: Ant.Ammo) -> Texture2D:
	var key := "ammo:%d" % ammo
	if icons.has(key):
		return icons[key]
	if not pending.has(key):
		pending[key] = true
		_draw_ammo.call_deferred(ammo)
	return null

func _draw_ammo(ammo: Ant.Ammo) -> void:
	var model: MeshInstance3D
	var box: AABB
	if ammo == Ant.Ammo.ACID_BOMB:
		model = AcidBomb.build_model()
		box = AABB(Vector3(-0.26, -0.26, -0.26), Vector3(0.52, 0.62, 0.52))
	else:
		model = MeshInstance3D.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 17
		model.mesh = RockMaker.make(rng, 0.25)["mesh"]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.62, 0.58, 0.54)
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.9
		model.material_override = mat
		box = model.mesh.get_aabb()
	await _shoot("ammo:%d" % ammo, model, box, 2.2, 0.15)

# A picture of the plant a seed grows into, for the planting crosshair (vital_arcs.gd).
# kind is a seed kind from planting.gd: "f<flora id>", "grass", "shrub" or "oak".
func plant_icon(kind: String) -> Texture2D:
	var key := "seed:" + kind
	if icons.has(key):
		return icons[key]
	if not pending.has(key):
		pending[key] = true
		_draw_plant.call_deferred(kind)
	return null

func _draw_plant(kind: String) -> void:
	var key := "seed:" + kind
	var mi := MeshInstance3D.new()
	var fid := -1
	match kind:
		"grass": mi.mesh = grass_tuft()
		"shrub": fid = 20     # a bush cutting grows a bush
		"oak": fid = 25       # an acorn
		_: fid = int(kind.substr(1))
	if fid >= 0:
		mi.mesh = Flora.get_mesh(fid)
		mi.material_override = Flora.make_material(fid, 5000.0, 6000.0)
	else:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.9
		mi.material_override = mat
	mi.rotation.y = 0.4
	var box := mi.mesh.get_aabb() if mi.mesh != null else AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)
	await _shoot(key, mi, box, 2.5, 0.35)

# A picture of a mould tool (molding.gd), for the moulding crosshair (vital_arcs.gd): a little lump of mud
# in the game's own mud colours showing what the tool does to it.
func mould_icon(tool: int) -> Texture2D:
	var key := "mould:%d" % tool
	if icons.has(key):
		return icons[key]
	if not pending.has(key):
		pending[key] = true
		_draw_mould.call_deferred(tool)
	return null

static func mud_mat(wet: bool) -> StandardMaterial3D:
	var mt := StandardMaterial3D.new()
	mt.vertex_color_use_as_albedo = true
	mt.albedo_color = Color(0.25, 0.16, 0.1) if wet else Color(0.64, 0.52, 0.38)
	mt.roughness = 0.22 if wet else 0.95
	mt.clearcoat_enabled = wet
	mt.clearcoat = 0.5
	return mt

# A low dome of mud, shaped by the tool: 1 a scoop cut out, 3 a horn pulled out, 4 a flat face shaved off.
static func mud_lump(tool: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.frequency = 1.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 40
	var segs := 56
	var scoop := Vector3(0.35, 0.62, 0.55)
	var horn := Vector3(0.55, 0.75, 0.35).normalized()
	var shave := Vector3(-0.35, 1.0, 0.2).normalized()
	var pts := []
	for i in rings + 1:
		var row := []
		var th := PI * float(i) / rings
		for j in segs + 1:
			var ph := TAU * float(j) / segs
			var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var bump := 0.0 if tool == Molding.SMOOTH else 0.06 * noise.get_noise_3dv(d * 2.0)
			var p := Vector3(d.x, d.y * 0.85, d.z) * (1.0 + bump)
			if p.y < 0.0:
				p.y *= 0.12
			match tool:
				Molding.CARVE:
					var dd := p.distance_to(scoop)
					if dd < 0.62:
						p -= d * (0.62 - dd) * 1.1
				Molding.PULL:
					p += horn * pow(maxf(0.0, d.dot(horn)), 9.0) * 0.85
				Molding.FLATTEN:
					var over := p.dot(shave) - 0.45
					if over > 0.0:
						p -= shave * over
			row.append(p)
		pts.append(row)
	for i in rings:
		for j in segs:
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i][j + 1]
			var c: Vector3 = pts[i + 1][j + 1]
			var e: Vector3 = pts[i + 1][j]
			for p in [a, c, b, a, e, c]:
				var col := Color(1, 1, 1)
				if tool == Molding.CARVE and p.distance_to(scoop) < 0.62:
					col = Color(0.55, 0.5, 0.45)   # a fresh cut, darker inside
				if tool == Molding.DRY and absf(noise.get_noise_3dv(p * 2.2)) < 0.035:
					col = Color(0.35, 0.3, 0.25)   # fine cracks
				st.set_color(col)
				st.add_vertex(p)
	st.generate_normals()
	return st.commit()

func _draw_mould(tool: int) -> void:
	var key := "mould:%d" % tool
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mud_lump(tool)
	mi.material_override = mud_mat(tool != Molding.DRY)
	if tool == Molding.PULL:
		mi.rotation.y = 1.06   # turn the horn side-on to the camera, so its point shows
	root.add_child(mi)
	match tool:
		Molding.ADD:   # a fresh pellet pressed on
			var s := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.34
			sm.height = 0.58
			s.mesh = sm
			s.material_override = mud_mat(true)
			s.position = Vector3(0.3, 0.82, 0.25)
			root.add_child(s)
		Molding.CARVE:   # crumbs cut away
			for k in 3:
				var cm := MeshInstance3D.new()
				var bm := SphereMesh.new()
				bm.radius = 0.08 + k * 0.02
				bm.height = bm.radius * 1.6
				cm.mesh = bm
				cm.material_override = mud_mat(true)
				cm.position = Vector3(0.9 + k * 0.17, 0.05, 0.6 - k * 0.22)
				root.add_child(cm)
		Molding.FLATTEN:   # a thin blade resting on the shaved face
			var bl := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(1.3, 0.035, 0.38)
			bl.mesh = bx
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(0.72, 0.72, 0.7)
			bmat.metallic = 0.8
			bmat.roughness = 0.3
			bl.material_override = bmat
			var nrm := Vector3(-0.35, 1.0, 0.2).normalized()
			bl.transform = Transform3D(Basis.looking_at(-(Vector3(0.2, 0, 1).cross(nrm).cross(nrm)), nrm).orthonormalized(), nrm * 0.53 + Vector3(0.25, 0.0, 0.1))
			root.add_child(bl)
		Molding.WETTEN:   # beads of water, and a drop falling
			var bead := StandardMaterial3D.new()
			bead.albedo_color = Color(0.6, 0.78, 0.95, 0.6)
			bead.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			bead.roughness = 0.03
			for b in [Vector3(-0.4, 0.62, 0.4), Vector3(0.1, 0.75, 0.45), Vector3(0.6, 0.5, 0.45), Vector3(-0.1, 0.8, -0.1)]:
				var bm2 := MeshInstance3D.new()
				var sp := SphereMesh.new()
				sp.radius = 0.09
				sp.height = 0.11
				bm2.mesh = sp
				bm2.material_override = bead
				bm2.position = b
				root.add_child(bm2)
			var dm := MeshInstance3D.new()
			var ds := SurfaceTool.new()
			ds.begin(Mesh.PRIMITIVE_TRIANGLES)
			var prof := []
			for i in 13:
				var t := float(i) / 12.0
				prof.append(Vector2(0.3 * sin(PI * pow(t, 0.75)) * (0.35 + 0.65 * t), lerpf(0.55, -0.32, t)))
			for i in 12:
				for j in 20:
					var a0 := TAU * j / 20.0
					var a1 := TAU * (j + 1) / 20.0
					var p00 := Vector3(cos(a0) * prof[i].x, prof[i].y, sin(a0) * prof[i].x)
					var p01 := Vector3(cos(a1) * prof[i].x, prof[i].y, sin(a1) * prof[i].x)
					var p10 := Vector3(cos(a0) * prof[i + 1].x, prof[i + 1].y, sin(a0) * prof[i + 1].x)
					var p11 := Vector3(cos(a1) * prof[i + 1].x, prof[i + 1].y, sin(a1) * prof[i + 1].x)
					for q in [p00, p11, p01, p00, p10, p11]:
						ds.add_vertex(q)
			ds.generate_normals()
			dm.mesh = ds.commit()
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(0.55, 0.75, 0.95, 0.55)
			wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wm.roughness = 0.05
			wm.rim_enabled = true
			dm.material_override = wm
			dm.position = Vector3(0.15, 1.25, 0.3)
			root.add_child(dm)
	await _shoot(key, root, AABB(Vector3(-1.1, 0.0, -1.1), Vector3(2.2, 1.5, 2.2)), 2.3, 0.25)

# A picture of a garden bed crop (farm.gd), for when you pick one with [,].
func crop_icon(crop: String) -> Texture2D:
	var key := "crop:" + crop
	if icons.has(key):
		return icons[key]
	if not pending.has(key):
		pending[key] = true
		_draw_crop.call_deferred(crop)
	return null

func _draw_crop(crop: String) -> void:
	var root := Node3D.new()
	var info: Dictionary = Farm.CROPS[crop]
	var spots := [Vector3(0, 0, 0), Vector3(0.32, 0, 0.12), Vector3(-0.28, 0, 0.18), Vector3(0.05, 0, -0.3)]
	var sizes := [1.0, 0.7, 0.62, 0.55]
	for i in spots.size():
		Farm.add_plant(root, crop, spots[i], sizes[i], info, true)
	# Glowing crops (crystal bloom) wash out to white in a lone picture: keep their colour.
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mat := (mi as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and mat.emission_enabled:
			mat = mat.duplicate()
			mat.emission_energy_multiplier *= 0.2
			(mi as MeshInstance3D).material_override = mat
	await _shoot("crop:" + crop, root, AABB(Vector3(-0.4, 0, -0.4), Vector3(0.8, 0.55, 0.8)), 2.2, 0.3)

# A few blades of grass, for the grass seed picture.
static func grass_tuft() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 11:
		var a := rng.randf() * TAU
		var base := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.25)
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.15, 0.45)
		var h := rng.randf_range(0.7, 1.15)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.05
		var tip := base + lean + Vector3(0, h, 0)
		var dark := Color(0.18, 0.36, 0.10)
		var light := Color(0.52, 0.74, 0.24)
		st.set_color(dark); st.add_vertex(base - side)
		st.set_color(dark); st.add_vertex(base + side)
		st.set_color(light); st.add_vertex(tip)
	st.generate_normals()
	return st.commit()

func _draw_icon(type: String) -> void:
	if type == "shell_armor":
		await _shoot(type, shell_plates(), AABB(Vector3(-0.4, -0.05, -0.3), Vector3(0.8, 0.35, 0.8)), 2.0, 0.35)
		return
	if type == "umbrella":
		var u = preload("res://managers/umbrella.gd").new()
		var um: Node3D = u.build_model()
		u.free()
		await _shoot(type, um, AABB(Vector3(-1.1, 0, -1.1), Vector3(2.2, 1.5, 2.2)), 2.9, 0.35)
		return
	if type == "leaf_boat":
		var lb := LeafRaft.new()
		await _shoot(type, lb, AABB(Vector3(-1.0, -0.1, -1.7), Vector3(2.0, 0.6, 3.4)), 3.6, 0.6)
		return
	var p := Placeable.new()
	p.type = type
	var size: Vector3 = Crafting.RECIPES[type]["size"]
	var flat := clampf(1.0 - size.y / maxf(size.x, size.z), 0.0, 1.0)   # flat things (traps) are seen more from above
	await _shoot(type, p, AABB(Vector3(-size.x, 0, -size.z) * 0.5, size), 2.9, flat)

# Photographs one thing standing still in a small private scene, keeps the picture under key.
func _shoot(key: String, thing: Node3D, box: AABB, distance: float, flat: float) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.6)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 1.3
	vp.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -140, 0)
	fill.light_energy = 0.4
	vp.add_child(fill)
	# The thing itself, standing still: nothing in it runs (it is only being photographed).
	thing.process_mode = Node.PROCESS_MODE_DISABLED
	vp.add_child(thing)
	for c in thing.find_children("*", "Label3D", true, false):
		(c as Node3D).visible = false   # the queen's name tag and health
	var reach := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var cam := Camera3D.new()
	cam.fov = 30.0
	var look := box.get_center()
	look.y = box.position.y + box.size.y * (0.05 if thing is Placeable else 0.45)
	var dir := Vector3(0.55, 0.5 + flat * 0.9, 1.0).normalized()
	cam.look_at_from_position(look + dir * reach * distance, look)
	vp.add_child(cam)
	cam.current = true
	# Wait for it to be drawn (shaders compiled, glows settled), then keep the picture and throw the scene away.
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null and not img.is_empty():
		icons[key] = ImageTexture.create_from_image(img)
	pending.erase(key)
	vp.queue_free()
	changed.emit()

# The shell plate has no placed model (you wear it at once), so its picture is two scallop valves from the shell
# lamp, overlapping like armour plates: one showing its ribbed back, the one behind its pearly inside.
static func shell_plates() -> Node3D:
	LampModel.setup_materials()
	var root := Node3D.new()
	# A shade darker than the lamp's shells, so the pale pearl still reads against the parchment.
	var mat := LampModel.shell_mat.duplicate() as StandardMaterial3D
	mat.albedo_color = Color(0.8, 0.74, 0.7)
	mat.roughness = 0.35
	var back := LampModel.build_valve(-1.0, Vector3(0, 10, 0))
	var front := LampModel.build_valve(1.0, Vector3(0, 10, 0))
	var behind := Node3D.new()
	behind.position = Vector3(-0.12, 0.12, -0.18)
	behind.rotation = Vector3(0.55, 0.5, 0.1)
	root.add_child(behind)
	FurnitureModel.add_mesh(behind, back[0], mat)
	FurnitureModel.add_mesh(behind, back[1], LampModel.nacre_mat)
	var top := Node3D.new()
	top.position = Vector3(0.08, 0.02, -0.12)
	top.rotation = Vector3(-0.25, -0.35, -0.08)
	root.add_child(top)
	FurnitureModel.add_mesh(top, front[0], mat)
	FurnitureModel.add_mesh(top, front[1], LampModel.nacre_mat)
	return root
