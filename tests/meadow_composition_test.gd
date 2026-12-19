extends SceneTree

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class FlatMeadow extends Terrain:
	var ground_type := Blocks.GRASS
	var current_biome := Main.FOREST
	func glade_at(_x: float, _z: float) -> float:
		return 1.0
	func near_pool(_x: float, _z: float, _factor: float = 1.3) -> bool:
		return false
	func surface_kind(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> int:
		return ground_type
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 0.0
	func biome_at(_x: float, _z: float) -> int:
		return current_biome
	func stand_density(_x: float, _z: float) -> float:
		return 1.0
	func region_value(_x: float, _z: float) -> float:
		return 0.125
	func variety(_x: float, _z: float) -> float:
		return 0.0

class MeadowContent extends Content:
	var keep_all := false
	func meadow_flora_keep(x: float, z: float) -> bool:
		return true if keep_all else super.meadow_flora_keep(x, z)
	func inland(_x: float, _z: float, _wet_ok := false) -> bool:
		return true
	func near_obstacle(_x: float, _z: float, _margin: float = 1.5) -> bool:
		return false
	func open_grassland(_x: float, _z: float) -> bool:
		return false

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("[meadow-test] FAIL: ", message)

func positions(buckets: Dictionary) -> Dictionary:
	var result := {}
	for region in buckets:
		for species in buckets[region]:
			for point: Vector3 in buckets[region][species]["pos"]:
				result[str(species) + ":" + str(point)] = true
	return result

func run() -> void:
	root.size = Vector2i(1280, 720)
	var game := TestMain.new()
	var detached: Array[Node] = []
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null and not detached.has(value):
				detached.append(value)
	game.terrain = FlatMeadow.new()
	var content := MeadowContent.new()
	game.content = content
	game.storage_pos = Vector3(10000, 0, 10000)
	content.setup(game)
	root.add_child(game)
	game.add_child(content)

	var counts := Vector2i.ZERO
	Woodlands.kinds_seed = game.terrain.noise.seed
	Woodlands.kinds_by_region = {0.125: 0}
	for region_x in range(-2, 3):
		for region_z in range(-2, 3):
			var key := Vector2i(region_x, region_z)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(Vector3i(region_x, region_z, 31337))
			var initial_state := rng.state
			content.keep_all = true
			var original := {"key": key, "rng": rng, "flora": {}}
			content.region_glade(original, 60)
			var old_state := rng.state
			rng.state = initial_state
			content.keep_all = false
			var grouped := {"key": key, "rng": rng, "flora": {}}
			content.region_glade(grouped, 60)
			var before := positions(original["flora"])
			var after := positions(grouped["flora"])
			check(rng.state == old_state, "Grouping changed the region's random sequence.")
			for point in after:
				check(before.has(point), "Grouping moved or added an existing plant.")
			counts += Vector2i(before.size(), after.size())
			rng.state = initial_state
			content.keep_all = true
			original = {"key": key, "rng": rng, "flora": {}}
			content.region_flora(original, 50)
			old_state = rng.state
			rng.state = initial_state
			content.keep_all = false
			grouped = {"key": key, "rng": rng, "flora": {}}
			content.region_flora(grouped, 50)
			check(rng.state == old_state, "Grouping ordinary meadow plants changed the region's random sequence.")
			before = positions(original["flora"])
			for point in positions(grouped["flora"]):
				check(before.has(point), "Grouping ordinary meadow plants moved or added a plant.")
	check(counts.y > counts.x * 0.25 and counts.y < counts.x * 0.85, "Meadows should retain abundant flowers but leave quieter patches.")

	var low := 1.0
	var high := 0.0
	for bx in range(-5, 6):
		for bz in range(-5, 6):
			var kept := 0
			for x in 12:
				for z in 12:
					if content.meadow_flora_keep(float(bx * 12 + x), float(bz * 12 + z)):
						kept += 1
			var share := float(kept) / 144.0
			low = minf(low, share)
			high = maxf(high, share)
	check(high - low > 0.35, "Flower patches need spatially distinct dense and quiet areas.")
	print("[meadow-test] plants ", counts.y, "/", counts.x, "; patch keep range ", low, " to ", high)

	RenderingServer.global_shader_parameter_add("ant_pos", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0, -1000, 0))
	RenderingServer.global_shader_parameter_add("ant_fwd", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.FORWARD)
	game.hill_grass.setup(game)
	for x in range(-1, 2):
		for z in range(-1, 2):
			game.hill_grass.build_tile(Vector3i(x, z, 0))
	check(not game.hill_grass.tiles.is_empty(), "Grass tiles were not built.")
	var near: MultiMeshInstance3D = game.hill_grass.tiles[Vector3i.ZERO]
	var near_mesh := near.multimesh.mesh as ArrayMesh
	var near_triangles := near.multimesh.instance_count * near_mesh.surface_get_array_index_len(0) / 3
	check(near_triangles <= 36.0 * HillGrass.TILE * HillGrass.TILE * 5.0 * 1.3, "Near tufts exceeded the geometry budget for the original blades.")
	game.hill_grass.build_tile(Vector3i(0, 0, 1))
	var far: MultiMeshInstance3D = game.hill_grass.tiles[Vector3i(0, 0, 1)]
	var far_mesh := far.multimesh.mesh as ArrayMesh
	check(far_mesh.surface_get_array_index_len(0) < near_mesh.surface_get_array_index_len(0), "Far grass must use simpler tufts.")
	var far_normals: PackedVector3Array = far_mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var first_face := Vector2(far_normals[0].x, far_normals[0].z).normalized()
	var second_face := Vector2(far_normals[3].x, far_normals[3].z).normalized()
	check(absf(first_face.dot(second_face)) < 0.9, "Far blades should not disappear from the same viewing angle.")
	check(far_mesh.surface_get_array_index_len(0) == 12, "Far fans should use four triangles.")
	check(near_mesh.surface_get_array_index_len(0) == 30, "Near fans should use ten triangles.")
	var far_triangles := far.multimesh.instance_count * far_mesh.surface_get_array_index_len(0) / 3
	check(far_triangles <= 4.0 * HillGrass.TILE * HillGrass.TILE * 5.0 * 1.3, "Far tufts exceeded the geometry budget for the original blades.")
	var shadow_on := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var shadow_off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(near.cast_shadow == shadow_on and far.cast_shadow == shadow_off, "Only near grass should cast shadows by default.")
	game.hill_grass.set_shadows(false)
	check(near.cast_shadow == shadow_off, "Turning grass shadows off must update existing tiles.")
	game.hill_grass.build_tile(Vector3i(1, 0, 0))
	check((game.hill_grass.tiles[Vector3i(1, 0, 0)] as MultiMeshInstance3D).cast_shadow == shadow_off, "New tiles must respect the grass shadow setting.")
	game.hill_grass.set_shadows(true)
	check(near.cast_shadow == shadow_on and far.cast_shadow == shadow_off, "Turning grass shadows on must leave far grass unshadowed.")
	var original_buffer := near.multimesh.buffer
	game.hill_grass.build_tile(Vector3i.ZERO)
	near = game.hill_grass.tiles[Vector3i.ZERO]
	check(near.multimesh.buffer == original_buffer, "Rebuilding a grass tile must be deterministic.")
	game.cover.cells[Vector2i(1, 1)] = GroundCover.CLEARED
	game.hill_grass.build_tile(Vector3i.ZERO)
	near = game.hill_grass.tiles[Vector3i.ZERO]
	check(near.multimesh.instance_count < original_buffer.size() / 16, "Clearing ground did not remove grass tufts.")
	for i in near.multimesh.instance_count:
		var origin := near.multimesh.get_instance_transform(i).origin
		check(GroundCover.cell_of(origin.x, origin.z) != Vector2i(1, 1), "Grass regrew inside a cleared cell.")
	game.cover.cells.clear()
	game.hill_grass.build_tile(Vector3i.ZERO)
	near = game.hill_grass.tiles[Vector3i.ZERO]
	check(near.multimesh.buffer == original_buffer, "Rebuilding after clearing changed the remaining grass.")
	var forest_height := near.multimesh.get_instance_transform(0).basis.get_scale().y
	check(floori(near.multimesh.buffer[15]) == 3, "Forest tufts must use the forest-floor palette.")
	var meadow := game.terrain as FlatMeadow
	meadow.ground_type = Blocks.DRY_GRASS
	game.hill_grass.build_tile(Vector3i.ZERO)
	near = game.hill_grass.tiles[Vector3i.ZERO]
	var savanna_height := near.multimesh.get_instance_transform(0).basis.get_scale().y
	check(savanna_height > forest_height * 1.4 and floori(near.multimesh.buffer[15]) == 1, "Savanna tufts lost their taller, dry-grass style.")
	meadow.ground_type = Blocks.GRASS
	meadow.current_biome = Main.SWAMP
	game.hill_grass.build_tile(Vector3i.ZERO)
	near = game.hill_grass.tiles[Vector3i.ZERO]
	check(floori(near.multimesh.buffer[15]) == 2, "Swamp tufts lost their darker grass style.")
	meadow.current_biome = Main.HIGHLANDS
	game.hill_grass.build_tile(Vector3i.ZERO)
	near = game.hill_grass.tiles[Vector3i.ZERO]
	check(floori(near.multimesh.buffer[15]) == 0, "Other green biomes must retain their original grass palette.")
	meadow.ground_type = Blocks.MEADOW
	meadow.current_biome = Main.PLAINS
	game.hill_grass.build_tile(Vector3i.ZERO)
	near = game.hill_grass.tiles[Vector3i.ZERO]
	check(floori(near.multimesh.buffer[15]) == 0, "Meadow turf must retain its original grass palette.")
	meadow.ground_type = Blocks.GRASS
	meadow.current_biome = Main.FOREST
	game.hill_grass.build_tile(Vector3i.ZERO)
	meadow.ground_type = Blocks.DIRT
	game.hill_grass.build_tile(Vector3i.ZERO)
	check(game.hill_grass.tiles.has(Vector3i.ZERO) and game.hill_grass.tiles[Vector3i.ZERO] == null,
		"A rebuilt tile without grass must remove its previous grass.")
	meadow.ground_type = Blocks.GRASS
	game.hill_grass.build_tile(Vector3i.ZERO)
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.position = Vector3(0, 3.2, 7)
	camera.look_at(Vector3(0, 0.5, 0))
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	game.add_child(light)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.74, 0.79, 0.84)
	environment.environment.ambient_light_energy = 0.42
	game.add_child(environment)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var rendered := root.get_texture().get_image()
	var baseline_path := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			check(rendered.save_png(argument.trim_prefix("--screenshot=")) == OK, "Could not save the grass render.")
		elif argument.begins_with("--baseline="):
			baseline_path = argument.trim_prefix("--baseline=")
	if not baseline_path.is_empty():
		var baseline := Image.load_from_file(baseline_path)
		if baseline == null or baseline.get_size() != rendered.get_size():
			check(false, "Could not read the original grass render.")
		else:
			var original_coverage := 0
			var tuft_coverage := 0
			for y in range(400, 700, 3):
				for x in range(100, 1180, 3):
					var a := baseline.get_pixel(x, y)
					var b := rendered.get_pixel(x, y)
					if a.g > a.r + 0.03 and a.g > a.b + 0.03:
						original_coverage += 1
					if b.g > b.r + 0.03 and b.g > b.b + 0.03:
						tuft_coverage += 1
			print("[meadow-test] foreground coverage: ", original_coverage, " -> ", tuft_coverage)
			check(tuft_coverage > original_coverage * 1.02, "Tufts did not make the foreground visibly fuller.")
	for node in detached:
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()
	game.free()
	Woodlands.kinds_seed = -1
	Woodlands.kinds_by_region = {}
	RenderingServer.global_shader_parameter_remove("ant_pos")
	RenderingServer.global_shader_parameter_remove("ant_fwd")
	if failures.is_empty():
		print("[meadow-test] PASS")
	quit(0 if failures.is_empty() else 1)
