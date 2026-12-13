extends SceneTree

# Renders the preview gallery of the remodelled creatures: each on its own kind of ground, a before/after pair from the
# same camera when the old model scripts are given, a 360-degree turntable of each new model, and the pill bug rolling up.
# Only the models are built: the creature nodes never enter the tree, so no game systems are needed.
# Usage: godot --path . --script res://tests/creature_preview.gd -- <output folder> [res:// folder of the old scripts]
# The old scripts must have their class_name lines removed, so they do not clash with the current classes.

const STILL := Vector2i(960, 640)
const PAIR := Vector2i(720, 480)        # each half of a side-by-side before/after picture
const TURN := Vector2i(640, 427)
const TURN_FRAMES := 36
const CURL_FRAMES := 24
const BOSS_SCALE := 4.0       # the mantis boss is the small mantis at this size
const ANT_SCALE := 0.65        # the player's ant model in play (ant.gd BODY_SCALE)
const MantisModel := preload("res://creatures/models/orchid_mantis/orchid_mantis_model.gd")
const OrchidEmpress := preload("res://creatures/orchid_empress.gd")

var stage: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var ground: MeshInstance3D
var terrain_mat: ShaderMaterial
var water_mat: StandardMaterial3D
var habitats := {
	"forest": [Blocks.GRASS, Color(0.22, 0.68, 0.12), Vector4(1, 0, 0, 0)],
	"meadow": [Blocks.MEADOW, Color(0.3, 0.62, 0.15), Vector4(1, 0, 0, 0)],
	"highlands": [Blocks.STONE, Color(0.36, 0.34, 0.3), Vector4(0, 0, 1, 0)],
	"snow": [Blocks.SNOW, Color(0.95, 0.96, 0.98), Vector4.ZERO],
	"savanna": [Blocks.DRY_GRASS, Color(0.8, 0.66, 0.28), Vector4(0, 1, 0, 0)],
}
var out_dir := ""
var old_dir := ""
var creatures: Array[Node] = []   # the bodiless creature nodes, freed at the end

func _initialize() -> void:
	run.call_deferred()

func capture(settle: int = 3) -> Image:
	for i in settle:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image

func scaled(image: Image, size: Vector2i) -> Image:
	var copy: Image = image.duplicate()
	copy.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	return copy

func save(image: Image, file: String) -> void:
	if image.save_jpg(out_dir.path_join(file), 0.88) != OK:
		printerr("[creature-preview] could not save ", file)

# Ground made of the game's own terrain shader, so each creature stands on what it stands on in play.
func terrain_quad(id: int, color: Color, fam: Vector4) -> ArrayMesh:
	var s := 100.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-s, 0, s), Vector3(s, 0, s), Vector3(s, 0, -s), Vector3(-s, 0, -s)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	color.a = float(id) / 32.0
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([color, color, color, color])
	var uv := Vector2(fam.x, fam.y)
	var uv2 := Vector2(fam.z, fam.w)
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([uv, uv, uv, uv])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([uv2, uv2, uv2, uv2])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func set_habitat(name: String) -> void:
	if name == "water":
		var plane := PlaneMesh.new()
		plane.size = Vector2(200, 200)
		ground.mesh = plane
		ground.material_override = water_mat
		return
	var h: Array = habitats[name]
	ground.mesh = terrain_quad(h[0], h[1], h[2])
	ground.material_override = terrain_mat

# Moves a creature's model parts onto the stage under one holder.
func take_model(creature: Node3D) -> Node3D:
	creatures.append(creature)
	var holder := Node3D.new()
	stage.add_child(holder)
	for child in creature.get_children():
		creature.remove_child(child)
		holder.add_child(child)
	return holder

# The original model, built from its old script, or null when no old scripts were given.
func old_creature(file: String, props: Dictionary = {}) -> Node3D:
	if old_dir == "":
		return null
	var script := load(old_dir.path_join(file)) as GDScript
	if script == null:
		printerr("[creature-preview] could not load ", file)
		return null
	var creature: Node3D = script.new()
	for key: String in props:
		creature.set(key, props[key])
	if creature.has_method("build_model"):
		creature.call("build_model")
	else:
		creature.call("_ready")
	return creature

func bounds(nodes: Array) -> AABB:
	var box := AABB()
	var first := true
	for node in nodes:
		if node == null:
			continue
		for child in (node as Node).find_children("*", "VisualInstance3D", true, false):
			var vi := child as VisualInstance3D
			var b := vi.global_transform * vi.get_aabb()
			box = b if first else box.merge(b)
			first = false
	return box

func aim(box: AABB, yaw: float, pitch: float, distance: float = 2.7) -> void:
	var centre := box.get_center()
	var radius := box.size.length() * 0.5
	var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = centre + dir * radius * distance
	camera.look_at(centre)
	camera.near = radius * 0.02
	camera.far = 600.0
	sun.directional_shadow_max_distance = maxf(3.0, radius * distance * 3.0)

func show_only(node: Node3D, others: Array) -> void:
	for other in others:
		if other != null:
			(other as Node3D).visible = false
	if node != null:
		node.visible = true

# Saves the after picture, and with an old model also the before picture and both side by side.
func pair_here(key: String, after: Node3D, before: Node3D) -> void:
	show_only(after, [before])
	var a := await capture(8)
	save(a, key + "_after.jpg")
	if before == null:
		return
	show_only(before, [after])
	var b := await capture(8)
	save(b, key + "_before.jpg")
	show_only(after, [before])
	var gap := 8
	var sheet := Image.create(PAIR.x * 2 + gap, PAIR.y, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.91, 0.86, 0.75))
	sheet.blit_rect(scaled(b, PAIR), Rect2i(Vector2i.ZERO, PAIR), Vector2i.ZERO)
	sheet.blit_rect(scaled(a, PAIR), Rect2i(Vector2i.ZERO, PAIR), Vector2i(PAIR.x + gap, 0))
	save(sheet, key + "_compare.jpg")

func pair(key: String, after: Node3D, before: Node3D, yaw: float, pitch: float, distance: float = 2.7) -> void:
	aim(bounds([after, before]), yaw, pitch, distance)
	await pair_here(key, after, before)

func turntable(node: Node3D, folder: String, yaw0: float, pitch: float, distance: float = 2.7) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir.path_join(folder))
	var box := bounds([node])
	for i in TURN_FRAMES:
		aim(box, yaw0 + TAU * float(i) / float(TURN_FRAMES), pitch, distance)
		var image := await capture(2)
		save(scaled(image, TURN), folder.path_join("%02d.jpg" % i))

func pose_old_curl(old: Node) -> void:
	(old.get("underside") as Node3D).scale.z = 0.5
	var plates: Array = old.get("plates")
	for i in plates.size():
		var plate: Node3D = plates[i]
		var angle := (float(i) - 3.0) * 0.42
		plate.rotation.x = angle
		plate.position.y = 0.6 - 0.36 * (1.0 - cos(angle))
		plate.position.z = sin(angle) * 0.46

func swarm(mesh: Mesh, mat: Material, lying: bool) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = TundraLife.SWARM_FLEAS
	for i in mm.instance_count:
		var r := TundraLife.SWARM_RADIUS * sqrt(rng.randf())
		var a := rng.randf() * TAU
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		var y := 0.005
		if lying:   # the old capsule lay along the snow, its centre 0.05 up
			b = b * Basis(Vector3.RIGHT, PI * 0.5)
			y = 0.05
		mm.set_instance_transform(i, Transform3D(b, Vector3(cos(a) * r, y, sin(a) * r)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	stage.add_child(mmi)
	return mmi

func run() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	if args.size() > 1:
		old_dir = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = STILL
	root.msaa_3d = Viewport.MSAA_4X
	stage = Node3D.new()
	root.add_child(stage)
	terrain_mat = ShaderMaterial.new()
	TerrainLook.setup(terrain_mat)
	for name in ["grain", "cells"]:
		var texture: NoiseTexture2D = terrain_mat.get_shader_parameter(name)
		if texture.get_image() == null:
			await texture.changed
	water_mat = StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.05, 0.09, 0.1)
	water_mat.roughness = 0.05
	water_mat.metallic_specular = 0.6
	ground = MeshInstance3D.new()
	stage.add_child(ground)
	camera = Camera3D.new()
	camera.fov = 35.0
	stage.add_child(camera)
	camera.make_current()
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	stage.add_child(sun)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.36, 0.52, 0.74)
	sky_mat.sky_horizon_color = Color(0.74, 0.8, 0.86)
	sky_mat.ground_horizon_color = Color(0.74, 0.8, 0.86)
	sky_mat.ground_bottom_color = Color(0.3, 0.28, 0.25)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.86)
	env.ambient_light_energy = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)

	var only: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray()
	var wants := func(subject: String) -> bool: return only.is_empty() or only.has(subject)
	if wants.call("pill_bug"):
		await render_pill_bug()
	if wants.call("grasshopper"):
		await render_grasshopper()
	if wants.call("water_strider"):
		await render_water_strider()
	if wants.call("pseudoscorpion"):
		await render_pseudoscorpion()
	if wants.call("snow_flea"):
		await render_snow_flea()
	if wants.call("mantis"):
		await render_mantis()
	if wants.call("mantis_boss"):
		await render_mantis_boss()
	if wants.call("ant"):
		await render_ants()
	for creature in creatures:
		creature.free()
	print("[creature-preview] saved to ", out_dir)
	quit()

# Pill bug on the forest floor: walking, rolled up, and rolling up.
func render_pill_bug() -> void:
	set_habitat("forest")
	var pill := PillBug.new()
	pill.build_model()
	var pill_new := take_model(pill)
	var old_pill := old_creature("pill_bug.gd")
	var pill_old: Node3D = take_model(old_pill) if old_pill != null else null
	await pair("pill_bug", pill_new, pill_old, -2.3, 0.5)
	await turntable(pill_new, "pill_bug_turn", -2.3, 0.5)
	var walk_box := bounds([pill_new])
	pill.pose_curl(1.0)
	if old_pill != null:
		pose_old_curl(old_pill)
	await pair("pill_bug_curled", pill_new, pill_old, -2.3, 0.5)
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("pill_bug_curl"))
	aim(walk_box.merge(bounds([pill_new])), -2.3, 0.5)
	show_only(pill_new, [pill_old])
	for i in CURL_FRAMES:
		pill.pose_curl(float(i) / float(CURL_FRAMES - 1))
		var frame := await capture(2)
		save(scaled(frame, TURN), "pill_bug_curl/%02d.jpg" % i)
	show_only(null, [pill_new, pill_old])

# Grasshopper on the meadow turf of the plains: standing, all the way round, and mid-hop with its shins kicked out.
func render_grasshopper() -> void:
	set_habitat("meadow")
	var hopper := Grasshopper.new()
	hopper.build_model()
	var hopper_new := take_model(hopper)
	var old_hopper := old_creature("grasshopper.gd")
	var hopper_old: Node3D = take_model(old_hopper) if old_hopper != null else null
	await pair("grasshopper", hopper_new, hopper_old, -1.8, 0.3)   # nearly side on: a grasshopper is known by its profile
	await turntable(hopper_new, "grasshopper_turn", -1.8, 0.3)
	var stand_box := bounds([hopper_new])
	hopper.hop_time = Grasshopper.HOP_TIME * 0.62
	hopper.animate(0.0)
	hopper.body_root.position.y = 0.6   # lower than the real arc, so the picture stays close
	aim(stand_box.merge(bounds([hopper_new])), -1.75, 0.3)
	show_only(hopper_new, [hopper_old])
	var hop := await capture(8)
	save(hop, "grasshopper_hop.jpg")
	show_only(null, [hopper_new, hopper_old])

# Water strider on open water; in play it stands 0.03 above the surface.
func render_water_strider() -> void:
	set_habitat("water")
	var strider := WaterStrider.new()
	strider._ready()
	var strider_new := take_model(strider)
	strider_new.position.y = 0.03
	var old_strider := old_creature("water_strider.gd")
	var strider_old: Node3D = take_model(old_strider) if old_strider != null else null
	if strider_old != null:
		strider_old.position.y = 0.03
	await pair("water_strider", strider_new, strider_old, -2.3, 0.55, 2.4)
	await turntable(strider_new, "water_strider_turn", -2.3, 0.55, 2.4)
	show_only(null, [strider_new, strider_old])

# Pseudoscorpion on highland stone, at rest and with its pincers raised and gaping to strike.
func render_pseudoscorpion() -> void:
	set_habitat("highlands")
	var hunter := BiomeHunter.new()
	hunter.kind = BiomeHunter.Kind.PSEUDOSCORPION
	hunter.build_model()
	var hunter_new := take_model(hunter)
	var old_hunter := old_creature("biome_hunter.gd")
	var hunter_old: Node3D = take_model(old_hunter) if old_hunter != null else null
	await pair("pseudoscorpion", hunter_new, hunter_old, -2.4, 0.5)
	await turntable(hunter_new, "pseudoscorpion_turn", -2.4, 0.5)
	var rest_box := bounds([hunter_new])
	for arm in hunter.arms:
		arm.rotation.x = 0.7
	hunter.body_root.rotation.x = -0.2
	hunter.pincer_model.open_claws(1.0)
	aim(rest_box.merge(bounds([hunter_new])), -2.4, 0.5)
	show_only(hunter_new, [hunter_old])
	var raised := await capture(8)
	save(raised, "pseudoscorpion_raised.jpg")
	show_only(null, [hunter_new, hunter_old])

# Snow fleas: a swarm as you meet it on the tundra, then one up close.
func render_snow_flea() -> void:
	set_habitat("snow")
	var cap := CapsuleMesh.new()   # the old flea, as tundra_life.gd used to build it
	cap.radius = 0.06
	cap.height = 0.26
	cap.radial_segments = 6
	cap.rings = 2
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.1, 0.12, 0.2)
	cap_mat.roughness = 0.35
	cap_mat.metallic_specular = 0.7
	var flea_mesh := TundraLife.build_flea_mesh()
	var flea_mat := TundraLife.build_flea_material()
	var swarm_new := swarm(flea_mesh, flea_mat, false)
	var swarm_old := swarm(cap, cap_mat, true)
	camera.position = Vector3(0, 2.2, 4.6)
	camera.look_at(Vector3(0, 0, -0.4))
	camera.near = 0.05
	sun.directional_shadow_max_distance = 20.0
	await pair_here("snow_flea_swarm", swarm_new, swarm_old)
	show_only(null, [swarm_new, swarm_old])
	var flea_new := Node3D.new()
	stage.add_child(flea_new)
	var one := MeshInstance3D.new()
	one.mesh = flea_mesh
	one.material_override = flea_mat
	flea_new.add_child(one)
	var flea_old := Node3D.new()
	stage.add_child(flea_old)
	var pill_shape := MeshInstance3D.new()
	pill_shape.mesh = cap
	pill_shape.material_override = cap_mat
	pill_shape.position = Vector3(0, 0.05, 0)
	pill_shape.rotation = Vector3(PI * 0.5, 0, 0)
	flea_old.add_child(pill_shape)
	await pair("snow_flea", flea_new, flea_old, -2.3, 0.45)
	await turntable(flea_new, "snow_flea_turn", -2.3, 0.45)
	show_only(null, [flea_new, flea_old])

# The green praying mantis of the savanna, against its old model.
func render_mantis() -> void:
	set_habitat("savanna")
	var mantis := BiomeHunter.new()
	mantis.kind = BiomeHunter.Kind.MANTIS
	mantis.build_model()
	var mantis_new := take_model(mantis)
	var old_mantis := old_creature("biome_hunter.gd", {"kind": 1})
	var mantis_old: Node3D = take_model(old_mantis) if old_mantis != null else null
	await pair("mantis", mantis_new, mantis_old, -2.3, 0.4)
	await turntable(mantis_new, "mantis_turn", -2.3, 0.4)
	show_only(null, [mantis_new, mantis_old])

# The Orchid Empress: at rest and all the way round, then the real boss through her moves beside the player's ant, each
# under the ring that warns of it, and beside the ant, a grasshopper and the small mantis for scale.
func render_mantis_boss() -> void:
	set_habitat("savanna")
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * BOSS_SCALE
	stage.add_child(holder)
	var boss := MantisModel.new()
	boss.build(holder, BOSS_SCALE)
	var rest := bounds([holder])
	aim(rest, -2.35, 0.32)
	var still := await capture(8)
	save(still, "mantis_boss_rest.jpg")
	await turntable(holder, "mantis_boss_turn", -2.35, 0.32)
	holder.visible = false
	await render_empress_moves()
	# For scale: the player's ant at its in-game size, a grasshopper and the small mantis, in front of the boss.
	holder.visible = true
	var ant := AntModel.new()
	ant.scale = Vector3.ONE * ANT_SCALE
	ant.position = Vector3(0.4, 0.4 * ANT_SCALE, -4.3)
	ant.rotation.y = PI * 0.85
	stage.add_child(ant)
	var hopper := Grasshopper.new()
	hopper.build_model()
	var hopper_view := take_model(hopper)
	hopper_view.position = Vector3(-2.3, 0, -4.6)
	hopper_view.rotation.y = -0.6
	var mantis := BiomeHunter.new()
	mantis.kind = BiomeHunter.Kind.MANTIS
	mantis.build_model()
	var mantis_view := take_model(mantis)
	mantis_view.position = Vector3(2.5, 0, -4.4)
	mantis_view.rotation.y = 0.5
	aim(bounds([holder, ant, hopper_view, mantis_view]), -2.75, 0.32, 2.6)
	var lineup := await capture(8)
	save(lineup, "mantis_boss_lineup.jpg")
	for node: Node3D in [holder, ant, hopper_view, mantis_view]:
		node.visible = false

# The ant, sculpted from photographs: the player's worker, the soldier and the queen, each against the old model (an
# ant_model.gd in the old scripts' folder, its class_name removed and its BugParts.begin key changed so the two do not
# share leg meshes), then the worker all the way round.
func render_ants() -> void:
	set_habitat("meadow")
	var old_file := old_dir.path_join("ant_model.gd")
	var old_script: GDScript = load(old_file) if old_dir != "" and ResourceLoader.exists(old_file) else null
	for c: int in [AntModel.WORKER, AntModel.SOLDIER, AntModel.QUEEN]:
		var key: String = ["ant", "ant_soldier", "ant_queen"][c]
		var now := stand_ant(AntModel.new(), c)
		var before: Node3D = stand_ant(old_script.new(), c) if old_script != null else null
		await pair(key, now, before, -2.4, 0.42, 1.9)
		if c == AntModel.WORKER:
			await turntable(now, "ant_turn", -2.4, 0.42, 1.9)
		show_only(null, [now, before])

func stand_ant(ant: Node3D, c: int) -> Node3D:
	ant.set("caste", c)
	ant.position = Vector3(0, -AntModel.GROUND, 0)   # feet on the ground
	stage.add_child(ant)
	return ant

# A stand-in for the player that the boss can aim at and hit, wearing the ant's model.
class PreviewAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func take_damage(_amount: float, _source: Vector3 = Vector3.INF) -> void:
		pass

const EMPRESS_STEP := 1.0 / 60.0

# Frames the visible meshes among `nodes` (not hidden ones, and not particles, whose boxes are loose) and saves a
# picture. A warning ring on show is drawn fully charged, as it looks just before the move lands.
func empress_shot(empress: Node3D, file: String, nodes: Array, yaw: float, pitch: float, distance: float) -> void:
	var ring: MeshInstance3D = empress.get("ring")
	if ring != null and ring.visible:
		var tween: Tween = empress.get("ring_tween")
		if tween != null:
			tween.kill()
		(ring.material_override as ShaderMaterial).set_shader_parameter("charge", 0.85)
	var box := AABB()
	var first := true
	for node: Node in nodes:
		for mi: Node in node.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if not m.is_visible_in_tree():
				continue
			var b := m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
	aim(box, yaw, pitch, distance)
	save(await capture(3), file)

# Runs her thinking and her pose forward by `seconds`, keeping her facing the way she turns while on the ground.
func empress_step(empress: Node3D, ant: Node3D, ant_look: Node3D, seconds: float) -> void:
	for i in int(round(seconds / EMPRESS_STEP)):
		var to_ant: Vector3 = ant.global_position - empress.global_position
		empress.call("think", EMPRESS_STEP, to_ant, to_ant.length())
		if not bool(empress.get("ghost")):
			empress.global_transform.basis = Basis.looking_at(empress.get("forward"), Vector3.UP)
		empress.call("animate", EMPRESS_STEP)
	ant_look.global_position = ant.global_position + Vector3(0, 0.4 * ANT_SCALE, 0)

func render_empress_moves() -> void:
	var ant := PreviewAnt.new()
	stage.add_child(ant)
	ant.attached = true
	var ant_look := AntModel.new()
	ant_look.scale = Vector3.ONE * ANT_SCALE
	ant_look.rotation.y = PI * 0.9
	stage.add_child(ant_look)
	var empress: Crawler = OrchidEmpress.new()
	empress.ant = ant
	empress.ground_at = func(_x: float, _z: float) -> float: return 0.0
	stage.add_child(empress)
	empress.set_physics_process(false)
	empress.make_boss("Orchid Empress", OrchidEmpress.BOSS_SIZE, 7.0, 1.7)
	empress.forward = Vector3.FORWARD
	empress.set("engaged", true)
	# Scythe strikes: raised under the ring, then the chop.
	ant.global_position = Vector3(0.8, 0, -7.0)
	empress_step(empress, ant, ant_look, 0.3)
	empress.call("begin_strikes")
	empress_step(empress, ant, ant_look, float(empress.get("windup")) * 0.8)
	await empress_shot(empress, "mantis_boss_strike_raise.jpg", [empress, ant_look], -1.95, 0.22, 1.9)
	empress_step(empress, ant, ant_look, float(empress.get("windup")) * 0.2 + OrchidEmpress.STRIKE_SLASH * 0.8)
	await empress_shot(empress, "mantis_boss_strike.jpg", [empress, ant_look], -1.95, 0.22, 1.9)
	# The sweep, the blades out wide over the ring.
	empress.global_position = Vector3.ZERO
	empress.forward = Vector3.FORWARD
	ant.global_position = Vector3(1.5, 0, -5.0)
	empress.call("begin_sweep")
	empress_step(empress, ant, ant_look, float(empress.get("windup")) + OrchidEmpress.SWEEP_TIME * 0.25)
	await empress_shot(empress, "mantis_boss_sweep.jpg", [empress, ant_look], -2.7, 0.45, 1.8)
	# The pounce, in the air over its ring.
	empress.global_position = Vector3.ZERO
	empress.forward = Vector3.FORWARD
	ant.global_position = Vector3(3.0, 0, -18.0)
	empress.call("begin_pounce")
	empress_step(empress, ant, ant_look, float(empress.get("windup")) + OrchidEmpress.LEAP_TIME * 0.45)
	await empress_shot(empress, "mantis_boss_pounce.jpg", [empress, ant_look], -1.6, 0.18, 2.1)
	empress_step(empress, ant, ant_look, OrchidEmpress.LEAP_TIME * 0.6)
	# The molt: the winged adult out of her old skin, wings up to dry.
	empress.global_position = Vector3.ZERO
	empress.forward = Vector3.FORWARD
	ant.global_position = Vector3(4.0, 0, -14.0)
	empress.set("molt_due", true)
	empress.set("state", OrchidEmpress.State.STALK)
	empress_step(empress, ant, ant_look, OrchidEmpress.MOLT_DRY - 0.3)
	var husk: Node3D = empress.get("husk")
	await empress_shot(empress, "mantis_boss_molt.jpg", [empress, husk], -2.2, 0.3, 1.9)
	empress_step(empress, ant, ant_look, OrchidEmpress.MOLT_TIME - OrchidEmpress.MOLT_DRY + 0.5)
	husk.visible = false
	# Winged: the flash, the glide and the dive.
	empress.global_position = Vector3.ZERO
	empress.forward = Vector3.FORWARD
	ant.global_position = Vector3(2.0, 0, -12.0)
	empress.call("begin_flash")
	empress_step(empress, ant, ant_look, OrchidEmpress.FLASH_SNAP + 0.2)
	await empress_shot(empress, "mantis_boss_flash.jpg", [empress], -2.55, 0.22, 2.0)
	empress_step(empress, ant, ant_look, OrchidEmpress.FLASH_TIME - OrchidEmpress.FLASH_SNAP - 0.2 + OrchidEmpress.TAKEOFF_TIME + OrchidEmpress.GLIDE_TIME * 0.6)
	await empress_shot(empress, "mantis_boss_glide.jpg", [empress, ant_look], -2.1, 0.4, 2.1)
	empress_step(empress, ant, ant_look, OrchidEmpress.GLIDE_TIME * 0.4 + OrchidEmpress.DIVE_TIME - 0.04)
	await empress_shot(empress, "mantis_boss_dive.jpg", [empress, ant_look], -2.3, 0.3, 1.8)
	empress.free()
	if is_instance_valid(husk):
		husk.free()
	ant.free()
	ant_look.free()
