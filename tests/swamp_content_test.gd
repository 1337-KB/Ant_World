extends SceneTree

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestTerrain extends Terrain:
	var biome := Main.SWAMP
	var swamp_from_x := INF
	func biome_at(x: float, _z: float) -> int:
		return Main.SWAMP if x >= swamp_from_x else biome
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 44.0
	func pools_at(_x: float, _z: float) -> Array:
		return []
	func near_pool(_x: float, _z: float, _factor: float = 1.3) -> bool:
		return false

class TestContent extends Content:
	func inland(_x: float, _z: float, _wet_ok := false) -> bool:
		return true
	func near_obstacle(_x: float, _z: float, _margin: float = 1.5) -> bool:
		return false

class OriginalMoundTerrain extends TestTerrain:
	func mound_height(roll: float, ground: float, great: bool) -> float:
		return minf(68.0 if great else roll, 100.0 - ground)

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func test_shorter_mounds() -> void:
	var terrain := TestTerrain.new()
	terrain.biome = Main.SAVANNA
	var original := OriginalMoundTerrain.new()
	original.biome = Main.SAVANNA
	var count := 0
	var cells := [Main.GREAT_CELL]
	for cx in range(8, 16):
		for cz in range(10, 14):
			cells.append(Vector2i(cx, cz))
	for cell: Vector2i in cells:
		var before := original.gen_mound_cell(cell)
		var mound := terrain.gen_mound_cell(cell)
		check(before.is_empty() == mound.is_empty(), "Reducing mound height changed whether a colony exists.")
		if mound.is_empty():
			continue
		count += 1
		var site := terrain.mound_site(cell)
		check(not site.is_empty() and site["x"] == mound["x"] and site["z"] == mound["z"]
			and is_equal_approx(site["H"], mound["H"]), "Near and distant mound geometry must share a location and height.")
		var old_visible := float(before["H"]) - 8.0
		var visible := float(mound["H"]) - 8.0
		var previous_visible := float(before["H"]) * 0.65 - 8.0
		check(visible >= 10.0 and visible <= old_visible * 0.5 and visible <= previous_visible * 0.72,
			"Mounds must be substantially lower than the first height reduction while keeping entrance headroom.")
		if cell != Main.GREAT_CELL:
			check(visible <= 15.5, "An ordinary mound must not exceed the new above-ground height limit.")
		for key in ["R", "center", "entrance_out", "entrance_in", "hall", "queen_pos", "royal",
				"royal_r", "larder", "chambers", "nurseries", "sleepers", "posts"]:
			check(mound[key] == before[key], "Shorter mounds changed colony layout: " + key)
		var cones: Array = mound["cones"]
		var old_cones: Array = before["cones"]
		check(cones.size() == old_cones.size(), "Shorter mounds lost their side spires.")
		for i in cones.size():
			var cone: Dictionary = cones[i]
			var old_cone: Dictionary = old_cones[i]
			check(cone["R"] == old_cone["R"] and cone["x"] == old_cone["x"] and cone["z"] == old_cone["z"]
				and float(cone["H"]) < float(old_cone["H"]), "Every spire must be shorter without moving or narrowing its base.")
			check(terrain.cone_depth(cone, cone["x"], float(old_cone["y0"]) + float(old_cone["H"]) - 1.0, cone["z"]) < 0.0,
				"The old spire tip must now be open air.")
		var hall: Dictionary = mound["chambers"][0]
		var hall_center: Vector3 = hall["c"]
		var hall_radii: Vector3 = hall["r"]
		for fraction in [0.25, 0.5, 0.75, 1.0]:
			for segment in 16:
				var angle := TAU * float(segment) / 16.0
				var radius := sqrt(1.0 - fraction * fraction)
				var roof := hall_center + Vector3(cos(angle) * hall_radii.x * radius,
					hall_radii.y * fraction + 0.75, sin(angle) * hall_radii.z * radius)
				var cover := -INF
				for cone: Dictionary in cones:
					cover = maxf(cover, terrain.cone_depth(cone, roof.x, roof.y, roof.z))
				check(cover > 0.0, "Lowering the mound exposed the entrance hall's roof.")
		var top := float(mound["gh"]) + visible
		for primitive: Dictionary in mound["prims"]:
			if int(primitive["t"]) == 1:
				check((primitive["b"] as Vector3).y + float(primitive["rad"]) < top,
					"A chimney must remain below the lowered tower's top.")
	check(count >= 20, "The mound height regression needs varied normal colonies as well as the Great Mound.")

func run() -> void:
	Registry.clear_all()
	var main := TestMain.new()
	root.add_child(main)
	var terrain := TestTerrain.new()
	main.terrain = terrain
	main.content.free()
	var content := TestContent.new()
	main.content = content
	main.add_child(content)
	main.stream.m = main
	content.setup(main)
	for i in 80:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7341 + i
		var job := {"key": Vector2i(80 + i, 80), "rng": rng, "items": []}
		content.region_pickups(job)
	check(not content.pickup_sites.is_empty(), "Swamps should still generate permitted resources.")
	for site: Dictionary in content.pickup_sites:
		check(site["kind"] not in ["sugar", "resin"], "Swamps generated a forbidden resource site.")
	var pos := Vector3(3000, 44.3, 3000)
	var region := main.stream.region_node(main.stream.region_key(pos.x, pos.z))
	main.stream.region_done[main.stream.region_key(pos.x, pos.z)] = true
	for kind in ["sugar", "resin"]:
		content.pickup_sites.append({"pos": pos, "kind": kind})
		var index := content.pickup_sites.size() - 1
		content.spawn_pickup(index)
		content.respawn_pickup(index)
	check(region.get_child_count() == 0, "Cached or scheduled sugar/resin sites respawned in a swamp.")
	content.pickup_sites.append({"pos": pos, "kind": "fiber"})
	content.spawn_pickup(content.pickup_sites.size() - 1)
	check(region.get_child_count() == 1, "The swamp filter blocked permitted fiber.")
	terrain.biome = Main.FOREST
	for kind in ["sugar", "resin"]:
		content.pickup_sites.append({"pos": pos, "kind": kind})
		content.spawn_pickup(content.pickup_sites.size() - 1)
	check(region.get_child_count() == 3, "Sugar or resin was removed from non-swamp biomes.")
	terrain.biome = Main.SWAMP
	var forest_logs := 0
	for i in 200:
		var roll := (float(i) + 0.5) / 200.0
		check(Flora.pick_landmark(Main.SWAMP, roll) != 0, "A swamp landmark selected a fallen log.")
		if Flora.pick_landmark(Main.FOREST, roll) == 0:
			forest_logs += 1
	check(forest_logs > 0, "Fallen logs must remain available outside swamps.")
	var children_before := main.get_child_count()
	WoodlandLandmarks.fallen_log(content, {}, 3000, 3000, RandomNumberGenerator.new(), 15.0, 1.0, Color.BROWN, "fallen")
	check(main.get_child_count() == children_before, "A fallen-trunk feature placed a swamp log.")
	for cell: Vector2i in [Vector2i(10, 10), Main.GREAT_CELL]:
		check(terrain.mound_site(cell).is_empty(), "A distant termite mound was generated in a swamp.")
		check(terrain.gen_mound_cell(cell).is_empty(), "A detailed termite mound was generated in a swamp.")
	terrain.biome = Main.SAVANNA
	terrain.mound_sites.clear()
	var great := terrain.mound_site(Main.GREAT_CELL)
	check(not great.is_empty(), "Dry-biome Great Mound placement was lost.")
	check(not terrain.gen_mound_cell(Main.GREAT_CELL).is_empty(), "Dry-biome Great Mound geometry was lost.")
	if not great.is_empty():
		terrain.swamp_from_x = float(great["x"]) + float(great["R"]) * 0.6
		check(not terrain.mound_biome_allowed(great["x"], great["z"], great["R"]), "A mound footprint crossed into a swamp.")
	test_shorter_mounds()
	var natural := Terrain.new()
	natural.setup_noise()
	check(not natural.mound_site(Main.GREAT_CELL).is_empty(), "The generated world's Great Mound must remain available outside swamps.")
	natural.streams = null
	Registry.clear_all()
	for property in main.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = main.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	main.free()
	if failures.is_empty():
		print("[swamp-content-test] PASS")
		quit()
	else:
		for message in failures:
			printerr("[swamp-content-test] FAIL: ", message)
		quit(1)

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
