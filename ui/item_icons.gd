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
	if not pending.has(type) and Crafting.RECIPES.has(type) and type != "shell_armor":
		pending[type] = true
		_draw_icon.call_deferred(type)
	return null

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
	if type == "umbrella":
		var u = preload("res://managers/umbrella.gd").new()
		var um: Node3D = u.build_model()
		u.free()
		await _shoot(type, um, AABB(Vector3(-1.1, 0, -1.1), Vector3(2.2, 1.5, 2.2)), 2.9, 0.35)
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
