extends SceneTree

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class SlopingMarsh extends Terrain:
	func biome_weights(_x: float, _z: float) -> PackedFloat32Array:
		return PackedFloat32Array([0, 0, 0, 1, 0, 0])
	func marsh_level_at(x: float, _z: float) -> float:
		return marsh_level() - x * 0.01
	func base_height(x: float, z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return marsh_level_at(x, z) - 1.1
	func near_pool(_x: float, _z: float, _factor: float = 1.3) -> bool:
		return false

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("[tributary-test] FAIL: ", message)

func run() -> void:
	Registry.clear_all()
	var terrain := Terrain.new()
	terrain.setup_noise()
	var st := terrain.streams
	var legacy := Streams.new()
	legacy.terrain = terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.noise.seed * 7919 + 1234
	var spin := rng.randf() * TAU
	for r in Streams.COUNT:
		var incoming := spin + TAU * float(r) / Streams.COUNT + rng.randf_range(-0.2, 0.2)
		var outgoing := incoming + rng.randf_range(0.75, 1.25)
		legacy.trace(r, incoming, outgoing, rng)
		check(st.paths[r] == legacy.paths[r] and st.widths[r] == legacy.widths[r] and st.rough_pts[r] == legacy.rough_pts[r],
			"Existing main river geometry and riffles changed.")
	var repeat := Terrain.new()
	repeat.setup_noise()
	check(st.paths == repeat.streams.paths and st.tributaries == repeat.streams.tributaries, "Waterways must regenerate deterministically.")
	repeat.streams = null

	var main := TestMain.new()
	root.add_child(main)
	main.terrain = terrain
	var water := main.water
	main.add_child(water)
	water.setup(main)
	terrain.water = water
	var renderer := RiverWater.new()
	var biomes := {}
	var connections := {}
	var crossed_pools := {}
	check(st.tributaries.size() >= 6, "The natural world needs inner and outer river circuits.")
	for r: int in st.tributaries:
		var pts: PackedVector3Array = st.paths[r]
		var info: Dictionary = st.tributaries[r]
		check(int(info["parent"]) != int(info["target"]), "Each secondary river must join a different major river.")
		var connection := int(info["parent"]) * Streams.COUNT + int(info["target"])
		connections[connection] = int(connections.get(connection, 0)) + 1
		check(float(st.lengths[r]) >= 2500.0, "A secondary river is still just a short spur.")
		var direct_distance := Vector2(pts[0].x, pts[0].y).distance_to(Vector2(pts[-1].x, pts[-1].y))
		check(float(st.lengths[r]) > direct_distance * 1.02, "Secondary rivers should wind around the map instead of taking a straight shortcut.")
		for end in [[0, int(info["parent"])], [pts.size() - 1, int(info["target"])]]:
			var endpoint: Vector3 = pts[int(end[0])]
			var major_pts: PackedVector3Array = st.paths[int(end[1])]
			var major_index := -1
			for i in major_pts.size():
				if Vector2(endpoint.x, endpoint.y).distance_to(Vector2(major_pts[i].x, major_pts[i].y)) < 0.01:
					major_index = i
					break
			check(major_index >= 0, "A river endpoint is isolated instead of meeting its major river.")
			check(absf(st.level_at(r, endpoint.z) - Streams.LEVEL) < 0.001, "A confluence has a water-level step.")
			var row := renderer.section(st, r, int(end[0]), endpoint.z)
			check(absf(float((row["l"] as Vector3).y) - (Streams.LEVEL - 0.02)) < 0.001, "Both ends must tuck under their major rivers without z-fighting.")
			for dx in range(-35, 36, 7):
				for dz in range(-35, 36, 7):
					var q := Vector2(endpoint.x + dx, endpoint.y + dz)
					var major_sample := legacy.sample_segments(Vector2i(int(end[1]), major_index), q)
					if not major_sample.is_empty() and float(major_sample["d"]) < float(major_sample["w"]) + 3.0:
						check(absf(terrain.marsh_level_at(q.x, q.y) - Streams.LEVEL) < 0.001, "The swamp table steps upward at a confluence's bank.")
		var previous := INF
		var crossings := {}
		var widened_banks := 0
		for i in pts.size():
			var p := pts[i]
			biomes[terrain.biome_at(p.x, p.y)] = true
			var level := st.level_at(r, p.z)
			check(level <= previous + 0.0001, "Water must not climb downstream.")
			if i > 0:
				check(previous - level < 0.45, "A tributary has an abrupt vertical water step.")
			previous = level
			var sample := st.sample(p.x, p.y)
			var bed := terrain.ground_height(p.x, p.y)
			check(bed < level - 0.12, "A tributary has a dry blockage in its bed.")
			for pool: Dictionary in terrain.pools_at(p.x, p.y):
				var key := Vector2(float(pool["x"]), float(pool["z"]))
				if not crossed_pools.has(key) and terrain.pool_dist(pool, p.x, p.y) < float(pool["radius"]) * 0.85:
					crossed_pools[key] = true
					check(float(pool["level0"]) <= level + 0.1, "An unrelated higher pool would float over a new river.")
			check(absf(water.long_river_level(Vector3(p.x, level - 0.1, p.y)) - level) < 0.001, "Rendered channel water is not usable water.")
			if int(sample["river"]) == r:
				check(st.flow_at(sample).length() < 1.5, "Small streams must not inherit main-river currents.")
				check(absf(terrain.marsh_level_at(p.x, p.y) - level) < 0.001, "Swamp water and its channel disagree.")
				var depth := level - bed
				if depth > 0.2 and depth < 0.5:
					crossings[roundi(p.z / 900.0)] = true
				if i % 100 == 0 and depth > 0.9:
					var primary := st.sample(p.x, p.y, true)
					if primary.is_empty() or float(primary["d"]) > float(primary["w"]) + 30.0:
						var tangent: Vector3 = sample["tangent"]
						var bank := Vector2(p.x, p.y) + Vector2(-tangent.z, tangent.x) * 9.0
						check(absf(water.long_river_level(Vector3(bank.x, level - 0.1, bank.y)) - level) < 0.001,
							"The widened outer channel must hold usable water beyond the former bank.")
						check(terrain.ground_height(bank.x, bank.y) < level - 0.1, "The widened water must have a carved bed below it.")
						widened_banks += 1
			if i > 0:
				check(Vector2(p.x - pts[i - 1].x, p.y - pts[i - 1].y).length() <= Streams.STEP + 0.1, "The water path has a disconnected segment.")
			var row := renderer.section(st, r, i, p.z)
			check(absf(float((row["l"] as Vector3).y) - level) <= 0.021, "River drawing and water queries disagree.")
			check(Vector2(p.x, p.y).distance_to(Main.STORAGE_XZ) > Streams.KEEP_CLEAR, "A new stream invades the starting area.")
		check(crossings.size() >= 2, "Longer rivers need multiple genuinely shallow crossings.")
		check(widened_banks > 0, "Each secondary river needs a checked wider-bank section away from major rivers.")
		var holder := Node3D.new()
		RiverLife.point_content(main.content, st, holder, rng, r, 1)
		check(holder.get_child_count() == 0, "Main-river boulders and rafts must not block tributaries.")
		holder.free()
	for biome in [Main.SWAMP, Main.FOREST, Main.PLAINS]:
		check(biomes.has(biome), "The natural world is missing tributaries for biome %d." % biome)
	check(connections.size() == Streams.COUNT, "River circuits must span all three gaps between major rivers.")
	for count: int in connections.values():
		check(count >= 2, "Each major-river pair needs an inner and outer connection.")
	main.world_map = WorldMap.new()
	main.add_child(main.world_map)
	main.world_map.hide()
	main.ui.m = main
	main.ui.add_rivers_to_map()
	for r in st.paths.size():
		var line: PackedVector2Array = main.world_map.river_lines[r]
		var pts: PackedVector3Array = st.paths[r]
		check(line[0] == Vector2(pts[0].x, pts[0].y) and line[-1] == Vector2(pts[-1].x, pts[-1].y), "The map must retain both exact endpoints of every river.")
	renderer.free()
	print("[tributary-test] Generated %d winding connections between distinct major rivers." % st.tributaries.size())
	terrain.streams = null
	terrain.water = null
	water.unbuilt_water.clear()

	var marsh := SlopingMarsh.new()
	main.terrain = marsh
	main.world = World.new()
	water.world = main.world
	marsh.water = water
	main.ant = TestAnt.new()
	main.add_child(main.ant)
	main.ant.camera = Camera3D.new()
	main.ant.add_child(main.ant.camera)
	main.swamp_life = SwampLife.new()
	main.swamp_life.m = main
	main.add_child(main.swamp_life)
	main.swamp_life.set_physics_process(false)
	marsh.gen_marsh(Vector2i.ZERO, [])
	for x in range(-1, 130):
		for z in range(-1, 66):
			var h := marsh.base_height(x, z)
			for y in range(35, 44):
				main.world.set_voxel(x, y, z, clampf(h - y, -1.0, 1.0), Blocks.MUD)
	var built := 0
	for p: Dictionary in water.unbuilt_water.duplicate():
		if p["z"] != 32.0 or p["x"] > 96.0:
			continue
		var mesh := MeshInstance3D.new()
		water.add_child(mesh)
		p["mesh"] = mesh
		water.built_water.append(p)
		await water.rebuild_water(p)
		check(mesh.mesh != null and not p.get("cells", {}).is_empty(), "Sloping marsh water did not build.")
		if mesh.mesh != null:
			var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for v in vertices:
				check(absf(v.y - marsh.marsh_level_at(v.x, v.z)) < 0.0001, "A marsh vertex does not follow the shared water table.")
		for decoration in (p["deco"] as Node3D).get_children():
			if decoration is WaterStrider:
				decoration.set_physics_process(false)
				decoration._physics_process(0.0)
				check(absf(decoration.global_position.y - marsh.marsh_level_at(decoration.global_position.x, decoration.global_position.z) - 0.03) < 0.001, "Water striders must follow local water height.")
			elif decoration is LilyPad:
				decoration.set_physics_process(false)
				decoration._physics_process(0.0)
				check(absf(decoration.global_position.y - marsh.marsh_level_at(decoration.global_position.x, decoration.global_position.z)) < 0.05, "Lily pads must float at the local water height.")
		built += 1
	check(built == 2, "Expected two neighbouring sloping marsh tiles.")
	for x in [63, 64]:
		var level := marsh.marsh_level_at(x, 32)
		check(absf(water.water_surface_at(Vector3(x, level - 0.1, 32)) - level) < 0.001, "Water queries disagree across a sloping tile join.")
		main.ant.camera.global_position = Vector3(x, level - 0.1, 32)
		check(water.camera_underwater(), "The camera must recognize water below the local surface.")
		main.ant.camera.global_position.y = level + 0.1
		check(not water.camera_underwater(), "The camera must not use the old higher swamp level.")
		check(water.near_water_cell(water.built_water[0], Vector3(x, level + 2.0, 32)), "Sloping swamp water must remain drinkable.")
	Registry.clear_all()
	for property in main.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = main.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	main.free()
	if failures.is_empty():
		print("[tributary-test] PASS")
	quit(0 if failures.is_empty() else 1)
