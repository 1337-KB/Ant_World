extends SceneTree

const JournalScript := preload("res://ui/journal.gd")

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

class TestRain extends Node:
	var wet := 0.0

class TestTerrain extends Terrain:
	var biome := Main.DESERT
	var hollow := 0.0
	var near_water := false
	var boundary_x := INF
	func biome_at(x: float, _z: float) -> int:
		if x > boundary_x:
			return Main.FOREST
		return biome
	func region_value(_x: float, _z: float) -> float:
		return 0.125
	func variety(_x: float, _z: float) -> float:
		return 0.0
	func edge_dist(_x: float, _z: float) -> float:
		return 10000.0
	func dune_hollow(_x: float, _z: float) -> float:
		return hollow
	func near_pool(_x: float, _z: float, factor: float = 1.3) -> bool:
		return near_water and factor > 1.3
	func on_grass_hill(_x: float, _z: float) -> bool:
		return false
	func surface_kind(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> int:
		return Blocks.SAND
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 0.0

class TestPlainsTerrain extends TestTerrain:
	func on_grass_hill(_x: float, _z: float) -> bool:
		return biome == Main.PLAINS
	func stand_density(_x: float, _z: float) -> float:
		return 1.0
	func glade_at(_x: float, _z: float) -> float:
		return 0.0

class BoundaryTerrain extends Terrain:
	var boundary := 10.0
	func biome_weights(x: float, _z: float) -> PackedFloat32Array:
		return PackedFloat32Array([0.0, 1.0 if x >= boundary else 0.0, 0.0, 0.0, 0.0, 0.0])

class TestContent extends Content:
	var trees_planted := 0
	func inland(_x: float, _z: float) -> bool:
		return true
	func near_obstacle(_x: float, _z: float, _margin: float = 1.5) -> bool:
		return false
	func add_plant(_x: float, _z: float, _rng: RandomNumberGenerator, _biome: int, _bark: StandardMaterial3D) -> void:
		trees_planted += 1

var error := ""

func _initialize() -> void:
	call_deferred("run")

func count_planted(content: TestContent, species: int) -> Dictionary:
	var buckets := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in 2000:
		content.add_flora_instance(buckets, species, float(i) * 1.37, 100.0, rng)
	var result := {}
	for key in buckets:
		for id in buckets[key]:
			result[id] = int(result.get(id, 0)) + buckets[key][id]["pos"].size()
	return result

func pavement(content: TestContent, key: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9876
	var before := rng.state
	var job := {"key": key, "rng": rng, "pebbles": {}}
	content.region_pavement(job)
	check(rng.state == before, "Desert pavement changed the shared scenery random sequence.")
	return job["pebbles"]

func resource_sample(game: TestMain, content: TestContent, terrain: TestTerrain, biome: int) -> Array:
	terrain.biome = biome
	content.region_sites.clear()
	content.pickup_sites.clear()
	var finds := 0
	var last_state := 0
	for i in 100:
		var key := Vector2i(100 + i, 100)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector3i(key.x, key.y, 31337))
		var job := {"key": key, "rng": rng, "items": []}
		content.region_pickups(job)
		last_state = rng.state
		var count := content.pickup_sites.size()
		var revisit := {"key": key, "rng": rng, "items": []}
		content.region_pickups(revisit)
		check(content.pickup_sites.size() == count and revisit["items"].size() == content.region_sites[key].size(), "Resource sites did not return on region reload.")
		content.region_travel(job)
		var node: Node3D = game.stream.region_nodes[key]
		for child in node.get_children():
			if child is Find:
				finds += 1
				check(biome != Main.DESERT or Find.KINDS[child.kind]["give"] != "sugar", "Food find spawned in the desert.")
		game.stream.region_nodes.erase(key)
		node.free()
	for site in content.pickup_sites:
		check(biome != Main.DESERT or site["kind"] != "sugar", "Sugar pile spawned in the desert.")
		check(biome != Main.TUNDRA or site["kind"] != "resin", "Resin pile spawned in the tundra.")
	return [content.pickup_sites.size(), finds, last_state]

func run() -> void:
	var game := TestMain.new()
	root.add_child(game)
	var terrain := TestTerrain.new()
	var content := TestContent.new()
	content.m = game
	content.terrain = terrain
	game.stream.m = game
	var forest_resources := resource_sample(game, content, terrain, Main.FOREST)
	var desert_resources := resource_sample(game, content, terrain, Main.DESERT)
	var tundra_resources := resource_sample(game, content, terrain, Main.TUNDRA)
	var plains_resources := resource_sample(game, content, terrain, Main.PLAINS)
	check(forest_resources[0] > 0 and desert_resources[0] > 0 and tundra_resources[0] > 0, "Expected ordinary resource sites were not created.")
	check(plains_resources[0] > forest_resources[0] * 0.2 and plains_resources[0] < forest_resources[0] * 0.5, "Plains resource piles were not substantially reduced.")
	check(plains_resources[1] > 0 and plains_resources[1] < forest_resources[1] * 0.5 and desert_resources[1] == 0, "Plains or desert travel finds were not filtered.")
	check(plains_resources[2] == forest_resources[2], "Thinning plains pickups changed the region random sequence.")
	terrain.biome = Main.DESERT
	var landmark_rng := RandomNumberGenerator.new()
	landmark_rng.seed = 987
	DesertLandmarks.place_skull(content, 3216.0, 3216.0, 0.0, landmark_rng)
	DesertLandmarks.place_can(content, 3312.0, 3216.0, 0.0, landmark_rng)
	var landmark_kinds := []
	for node in game.stream.region_nodes.values():
		for child in node.get_children():
			if child is Pickup:
				landmark_kinds.append(child.kind)
		node.free()
	game.stream.region_nodes.clear()
	check(landmark_kinds.has("silk") and landmark_kinds.has("pebble") and not landmark_kinds.has("sugar"), "Desert landmark loot contains food or is missing.")
	for biome in Woodlands.TYPES:
		for variant in Woodlands.TYPES[biome]:
			var name: String = variant[0]
			check(name == "Mixed forest" or Woodlands.LOOK.has(name), "Missing regional appearance for " + name + ".")
	terrain.noise.seed = 1234
	Woodlands.kinds_seed = terrain.noise.seed
	for biome in [Main.FOREST, Main.SWAMP, Main.SAVANNA, Main.HIGHLANDS, Main.TUNDRA, Main.PLAINS]:
		var counts := []
		for variant in [0, 1]:
			Woodlands.kinds_by_region = {0.125: variant}
			var distribution := {}
			for i in 200:
				var species := Woodlands.pick_flora(terrain, 3200.0, 3200.0, biome, (float(i) + 0.5) / 200.0)
				distribution[species] = int(distribution.get(species, 0)) + 1
			counts.append(distribution)
		check(counts[0] != counts[1], "Regional flora is indistinguishable in biome " + str(biome) + ".")
	var boundary_terrain := BoundaryTerrain.new()
	for edge in [10.0, -10.0]:
		boundary_terrain.boundary = edge
		var left := boundary_terrain.base_height(edge - 0.001, 0.0)
		var right := boundary_terrain.base_height(edge + 0.001, 0.0)
		var old_left := boundary_terrain.base_height(edge - 0.001, 0.0, boundary_terrain.biome_weights(edge - 0.001, 0.0))
		var old_right := boundary_terrain.base_height(edge + 0.001, 0.0, boundary_terrain.biome_weights(edge + 0.001, 0.0))
		check(absf(old_right - old_left) > 1.0 and absf(right - left) < 0.01, "Biome height boundary did not blend continuously.")
		check(boundary_terrain.height_biome_weights(edge - 0.001, 0.0) == boundary_terrain.height_biome_weights(edge - 0.001, 0.0, boundary_terrain.height_weight_corners(edge - 0.001, 0.0)), "Cached height weights do not match direct sampling.")
	var plains := TestPlainsTerrain.new()
	plains.biome = Main.PLAINS
	plains.noise.seed = 1234
	content.terrain = plains
	Woodlands.kinds_seed = plains.noise.seed
	Woodlands.kinds_by_region = {0.125: 0}
	check(content.open_grassland(3200.0, 3200.0), "Open plains no longer keep their short grass.")
	var plains_rng := RandomNumberGenerator.new()
	var plains_flora := {}
	content.add_flora_instance(plains_flora, 0, 3200.0, 3200.0, plains_rng)
	check(plains_flora.is_empty(), "Open grassland gained unwanted flowers.")
	var tree_rng := RandomNumberGenerator.new()
	tree_rng.seed = 19
	var tree_job := {"key": Vector2i(100, 100), "rng": tree_rng}
	for i in 100:
		content.region_tree(tree_job)
	check(content.trees_planted == 0, "Open grassland gained unwanted trees.")
	for variant in [1, 2]:
		Woodlands.kinds_by_region[0.125] = variant
		check(not content.open_grassland(3200.0, 3200.0), "A plains variant is still blocked from planting.")
		content.add_flora_instance(plains_flora, 0, 3200.0, 3200.0, plains_rng)
		var before := content.trees_planted
		for i in 100:
			content.region_tree(tree_job)
		check(content.trees_planted > before, "A plains variant cannot plant trees.")
	check(not plains_flora.is_empty(), "Plains variants cannot plant their ground flora.")
	content.terrain = terrain
	Woodlands.kinds_seed = -1
	Woodlands.kinds_by_region = {}
	check(Flora.NAMES.size() == Flora.WEIGHTS.size() and Flora.NAMES.size() == Flora.PATCH.size(), "Flora tables are out of sync.")
	for i in 1000:
		check(Flora.pick(Main.DESERT, (float(i) + 0.5) / 1000.0) != 1, "Corn poppies can still be selected in the desert.")
	check(Flora.pick(Main.DESERT, 0.999) == Flora.DESERT_POPPY, "Desert poppies cannot be selected.")
	check(Flora.NAMES[1] == "poppy" and Planting.seed_of_flora(1) == "f1", "Existing poppy seed IDs changed.")
	check(Planting.seed_of_flora(Flora.DESERT_POPPY) == "f29", "Desert poppy seeds are unavailable.")
	var found := false
	for plant in JournalScript.plant_list():
		if plant["id"] == "f29":
			found = true
	check(found, "Desert poppies are missing from the journal.")
	var mesh := Flora.get_mesh(Flora.DESERT_POPPY)
	check(mesh.get_surface_count() > 0 and PlantSway.flora_sways(Flora.DESERT_POPPY), "Desert poppies have no model or wind movement.")

	var crest := count_planted(content, Flora.DESERT_MARIGOLD)
	terrain.hollow = 1.0
	var hollow := count_planted(content, Flora.DESERT_MARIGOLD)
	terrain.hollow = 0.0
	terrain.near_water = true
	var water := count_planted(content, Flora.DESERT_MARIGOLD)
	var crest_count := int(crest.get(Flora.DESERT_MARIGOLD, 0))
	var hollow_count := int(hollow.get(Flora.DESERT_MARIGOLD, 0))
	var water_count := int(water.get(Flora.DESERT_MARIGOLD, 0))
	check(crest_count > 80 and crest_count < 350 and hollow_count > crest_count * 3 and water_count > hollow_count, "Wildflowers are not sparse on crests and concentrated in hollows or near water.")
	var replacement := count_planted(content, 1)
	check(not replacement.has(1) and int(replacement.get(Flora.DESERT_POPPY, 0)) == water_count, "Corn poppies crossing into desert were not replaced.")
	terrain.biome = Main.FOREST
	terrain.near_water = false
	var forest := count_planted(content, 1)
	check(int(forest.get(1, 0)) == 2000 and not forest.has(Flora.DESERT_POPPY), "Non-desert poppies were changed.")
	var forest_rng := RandomNumberGenerator.new()
	var desert_rng := RandomNumberGenerator.new()
	forest_rng.seed = 789
	desert_rng.seed = 789
	for i in 200:
		terrain.biome = Main.FOREST
		content.add_flora_instance({}, 1, float(i) * 1.37, 100.0, forest_rng)
		terrain.biome = Main.DESERT
		content.add_flora_instance({}, 1, float(i) * 1.37, 100.0, desert_rng)
	check(forest_rng.state == desert_rng.state, "Filtering desert flowers changed the random sequence for later scenery.")

	terrain.biome = Main.DESERT
	terrain.hollow = 1.0
	terrain.near_water = false
	terrain.noise.seed = 1234
	Woodlands.kinds_seed = terrain.noise.seed
	Woodlands.kinds_by_region = {0.125: 0}
	var flat_density := Woodlands.undergrowth(terrain, 3200.0, 3200.0, Main.DESERT)
	var flat_scrub := 0
	for i in 1000:
		if Woodlands.pick_flora(terrain, 3200.0, 3200.0, Main.DESERT, (float(i) + 0.5) / 1000.0) == 21:
			flat_scrub += 1
	var flat_patches := 0
	for i in 60:
		var key := Vector2i(100 + i, 100)
		var stones := pavement(content, key)
		if not stones.is_empty():
			flat_patches += 1
	Woodlands.kinds_by_region[0.125] = 1
	var rocky_density := Woodlands.undergrowth(terrain, 3200.0, 3200.0, Main.DESERT)
	var rocky_scrub := 0
	for i in 1000:
		if Woodlands.pick_flora(terrain, 3200.0, 3200.0, Main.DESERT, (float(i) + 0.5) / 1000.0) == 21:
			rocky_scrub += 1
	check(rocky_density > flat_density and rocky_scrub > flat_scrub * 2, "The two deserts did not have distinct vegetation.")
	var rocky_patches := 0
	var sample_key := Vector2i.ZERO
	for i in 60:
		var key := Vector2i(100 + i, 100)
		var stones := pavement(content, key)
		if not stones.is_empty():
			rocky_patches += 1
			sample_key = key
			check(stones.size() == 1 and stones.has(key), "Desert pavement crossed a region boundary.")
			for body in stones[key]["bodies"]:
				check(body == null, "New desert pavement must not add collision to saved worlds.")
	check(flat_patches > 0 and rocky_patches > flat_patches * 3, "Rocky Joshua deserts did not have substantially more stone patches than cactus flats.")
	var first := pavement(content, sample_key)
	var second := pavement(content, sample_key)
	check(first[sample_key]["pos"] == second[sample_key]["pos"], "Desert scenery did not regenerate deterministically.")
	var rect := game.stream.region_rect(sample_key)
	terrain.boundary_x = rect.get_center().x
	var boundary := pavement(content, sample_key)
	for key in boundary:
		for p: Vector3 in boundary[key]["pos"]:
			check(p.x <= terrain.boundary_x, "Desert stones appeared in the neighboring biome.")
	terrain.boundary_x = INF
	game.terrain = terrain
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ant.position = Vector3(3200, 0, 3200)
	game.travel = Travel.new()
	game.travel.rain_look = TestRain.new()
	game.travel.add_child(game.travel.rain_look)
	game.weather = Weather.new()
	game.atmos.current_biome = Main.DESERT
	var ambience := Ambience.new()
	ambience.m = game
	var wind := AudioStreamPlayer.new()
	ambience.add_child(wind)
	ambience.layers["wind"] = {"player": wind, "sounds": [], "gain": 0.0}
	Woodlands.kinds_by_region[0.125] = 0
	ambience._process(3.0)
	var flat_wind: float = ambience.layers["wind"]["gain"]
	Woodlands.kinds_by_region[0.125] = 1
	ambience.water_timer = 0.0
	ambience._process(3.0)
	var rocky_wind: float = ambience.layers["wind"]["gain"]
	check(flat_wind > rocky_wind and rocky_wind > 0.0, "Open desert variants did not have distinct ambient wind.")
	game.atmos.openness = 0.0
	ambience._process(3.0)
	check(is_zero_approx(float(ambience.layers["wind"]["gain"])), "The desert breeze remained audible underground.")
	game.atmos.openness = 1.0
	game.atmos.current_biome = Main.FOREST
	ambience.water_timer = 0.0
	ambience._process(3.0)
	check(is_zero_approx(float(ambience.layers["wind"]["gain"])), "The desert breeze continued outside the desert.")
	ambience.free()
	Woodlands.kinds_seed = -1
	Woodlands.kinds_by_region = {}

	var actual_terrain := Terrain.new()
	game.terrain = actual_terrain
	actual_terrain.setup(game)
	actual_terrain.setup_noise()
	var real_boundaries := 0
	for z in [-8000.0, -4000.0, 0.0, 4000.0, 8000.0]:
		var previous := actual_terrain.biome_weights(-11000.0, z)
		for ix in range(-10984, 11001, 16):
			var x := float(ix)
			var next := actual_terrain.biome_weights(x, z)
			if next != previous:
				var lo := x - 16.0
				var hi := x
				for i in 18:
					var mid := (lo + hi) * 0.5
					if actual_terrain.biome_weights(mid, z) == previous:
						lo = mid
					else:
						hi = mid
				var old_jump := absf(actual_terrain.base_height(hi, z, actual_terrain.biome_weights(hi, z)) - actual_terrain.base_height(lo, z, actual_terrain.biome_weights(lo, z)))
				if old_jump > 0.4:
					check(absf(actual_terrain.base_height(hi, z) - actual_terrain.base_height(lo, z)) < 0.02, "A generated biome boundary still has a sudden height jump.")
					real_boundaries += 1
			previous = next
	check(real_boundaries >= 10, "Not enough generated biome boundaries were checked.")
	for col in [Vector2i(-3, -1), Vector2i(0, 0), Vector2i(153, -212)]:
		actual_terrain.ready_pools(col)
		var cache := actual_terrain.gen_column_cache(col)
		for local in [Vector2i(0, 0), Vector2i(7, 9), Vector2i(15, 15)]:
			var x := float(col.x * Chunk.SIZE + local.x)
			var z := float(col.y * Chunk.SIZE + local.y)
			check(absf(float(cache["h"][local.x * Chunk.SIZE + local.y]) - actual_terrain.ground_height(x, z)) < 0.001, "Cached and direct terrain heights disagree.")
	var debug := DebugTools.new()
	debug.setup(game)
	var biome_spots := {}
	for ix in range(-99, 100):
		for iz in range(-99, 100):
			var p := Vector2(float(ix), float(iz)) * 120.0
			debug.consider_biome_spot(biome_spots, p, actual_terrain.biome_at(p.x, p.y))
	var grouped := debug.grouped_biome_spots(biome_spots)
	var expected_index := 0
	for biome in [Main.DESERT, Main.FOREST, Main.SWAMP, Main.SAVANNA, Main.HIGHLANDS, Main.TUNDRA, Main.PLAINS]:
		for variant in Woodlands.TYPES[biome]:
			var kind: String = variant[0]
			check(biome_spots.has(kind), "No test teleport found for " + kind + ".")
			if not biome_spots.has(kind):
				continue
			check(expected_index < grouped.size() and grouped[expected_index]["name"] == kind, "Biome test spots are not grouped in order.")
			expected_index += 1
			var p: Vector2 = biome_spots[kind]
			check(actual_terrain.biome_at(p.x, p.y) == biome and Woodlands.name_at(actual_terrain, p.x, p.y, biome) == kind, "Test teleport has the wrong biome or variant: " + kind)
			check(not actual_terrain.near_pool(p.x, p.y, 1.3) and not actual_terrain.streams.near(p.x, p.y, 8.0), "Test teleport is in water: " + kind)
			if biome == Main.SWAMP:
				check(actual_terrain.ground_height(p.x, p.y) >= actual_terrain.marsh_level() + 0.6, "Swamp test teleport may be underwater: " + kind)
			for offset in [Vector2(80, 0), Vector2(-80, 0), Vector2(0, 80), Vector2(0, -80)]:
				var q: Vector2 = p + offset
				check(actual_terrain.biome_at(q.x, q.y) == biome and Woodlands.name_at(actual_terrain, q.x, q.y, biome) == kind, "Test spot is too near a different biome or variant: " + kind)
	debug.m = null
	actual_terrain.streams.terrain = null
	actual_terrain.m = null
	Woodlands.kinds_seed = -1
	Woodlands.kinds_by_region = {}

	content.free()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	game.free()
	if error != "":
		printerr("[desert-flora-test] FAIL: " + error)
		quit(1)
	else:
		print("[desert-flora-test] PASS")
		quit(0)

func check(condition: bool, message: String) -> void:
	if not condition and error == "":
		error = message
