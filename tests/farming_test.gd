extends SceneTree

class TestMain extends Main:
	var message := ""
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func show_message(text: String) -> void:
		message = text

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func _process(_delta: float) -> void:
		pass

class TestBed extends Placeable:
	func _ready() -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestTerrain extends Terrain:
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 0.0

var error := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var actual := ProjectSettings.globalize_path("user://").simplify_path().replace("\\", "/").trim_suffix("/")
	if args.size() != 1 or actual.to_lower() != args[0].simplify_path().replace("\\", "/").trim_suffix("/").to_lower() or not actual.get_file().begins_with("AntWorldSmoke-"):
		printerr("[farming-test] FAIL: Expected an isolated test user directory.")
		quit(1)
		return
	call_deferred("run")

func run() -> void:
	var game := TestMain.new()
	root.add_child(game)
	game.terrain = TestTerrain.new()
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.crafting = Crafting.new()
	game.crafting.add_child(game.crafting.icons)
	game.planting = Planting.new()
	game.pheromone = Pheromone.new()
	game.world_map = WorldMap.new()
	game.world_map.fog_img = Image.create(1, 1, false, Image.FORMAT_RGBA8)
	game.pop.setup(game)
	game.save.setup(game)
	game.building.setup(game)
	var bed := TestBed.new()
	bed.type = "garden_bed"
	bed.farm_main = game
	game.add_child(bed)
	Registry.add(bed, "placeables")
	Farm.chosen = Farm.ORDER.find("fungus")
	game.ant.inventory["fiber"] = 10
	game.ant.inventory["sugar"] = 10
	Farm.tend(game, bed)
	check(bed.crop == "" and game.ant.inventory["fiber"] == 10 and game.ant.inventory["sugar"] == 10, "Surface fungus planting consumed resources or succeeded.")
	bed.position.y = -3.0
	Farm.tend(game, bed)
	check(bed.crop == "fungus" and game.ant.inventory["fiber"] == 7 and game.ant.inventory["sugar"] == 8, "Underground fungus was not planted with its cost.")
	bed.farm_water = 20.0
	Farm.tick(bed, 60.0)
	check(is_equal_approx(bed.growth, 0.5) and is_equal_approx(bed.farm_water, 14.0), "Fungus did not grow and use water underground.")
	bed.position.y = 0.0
	Farm.tick(bed, 20.0)
	check(is_equal_approx(bed.growth, 0.5) and is_equal_approx(bed.farm_water, 14.0) and bed.farm_paused, "Surface fungus did not pause without consuming water.")
	bed.position.y = -3.0
	Farm.tick(bed, 1.0)
	check(not bed.farm_paused and bed.growth > 0.5, "Fungus did not resume underground.")

	bed.growth = 1.0
	game.ant.inventory["sugar"] = 29
	Farm.tend(game, bed)
	check(bed.crop == "fungus" and int(bed.stock.get("farm_harvest_left", -1)) == 15 and game.progression.farm_harvests == 0, "A partial harvest lost its remainder or awarded progress early.")
	var snapshot := game.save.capture()
	var saved_bed: Dictionary = snapshot["things"][0]
	check(saved_bed["crop"] == "fungus" and saved_bed["stock"].get("farm_harvest_left") == 15, "A partial fungus harvest was not captured.")
	game.save.write_file(snapshot)
	game.save.load_file()
	check(game.save.pending_things.size() == 1 and game.save.pending_things[0]["stock"].get("farm_harvest_left") == 15, "A partial harvest did not survive writing and loading.")
	var col := game.stream.col_of(bed.global_position)
	game.stream.col_data[col] = true
	game.stream.col_deep_from[col] = Main.CY_MIN
	game.save.spawn_ready_things()
	var restored: Placeable = Registry.of("placeables").back()
	check(restored != bed and restored.crop == "fungus" and restored.stock.get("farm_harvest_left") == 15 and restored.farm_main == game, "Loading did not restore the partial fungus bed.")
	game.ant.inventory["sugar"] = 0
	Farm.tend(game, restored)
	check(restored.crop == "" and game.ant.inventory["sugar"] == 15 and game.progression.fungus_harvests == 1, "The restored harvest was lost or counted incorrectly.")
	restored.free()
	bed.crop = ""
	bed.stock.erase("farm_harvest_left")
	for i in 2:
		bed.crop = "fungus"
		bed.growth = 1.0
		game.ant.inventory["sugar"] = 0
		Farm.tend(game, bed)
	check(game.progression.farm_harvests == 3 and game.progression.fungus_harvests == 3, "Harvest milestones did not unlock.")
	check(game.progression.farm_yield(12) == 15 and is_equal_approx(game.progression.farm_water_rate(), 0.75), "Farming rewards have the wrong strength.")
	check(game.progression.farm_progress_text().contains("25%") and game.progression.farm_progress_text().contains("unlocked"), "The goals sheet did not describe the farming rewards.")
	bed.crop = "mushroom"
	bed.growth = 0.0
	bed.farm_water = 10.0
	Farm.tick(bed, 10.0)
	check(is_equal_approx(bed.farm_water, 9.25), "The water reward did not apply to ordinary beds.")
	bed.growth = 1.0
	game.ant.inventory["sugar"] = 0
	Farm.tend(game, bed)
	check(game.ant.inventory["sugar"] == 15, "The yield reward did not apply to an ordinary harvest.")
	var independent := Progression.new()
	for i in 3:
		independent.farm_harvested("mushroom")
	check(independent.farm_yield(12) == 15 and is_equal_approx(independent.farm_water_rate(), 1.0), "Ordinary harvests incorrectly unlocked the fungus reward.")
	independent.free()

	game.progression.tier = 3
	game.progression.done = {"queen": true}
	var data := game.save.capture()
	game.save.write_file(data)
	game.progression.farm_harvests = 0
	game.progression.fungus_harvests = 0
	game.save.load_file()
	game.save.restore_early()
	check(game.progression.farm_harvests == 3 and game.progression.fungus_harvests == 3 and game.progression.tier == 3 and game.progression.done.has("queen"), "Farming rewards or existing campaign progress did not survive save and restore.")
	game.save.data["progress"] = {"tier": 2, "done": {"queen": true}}
	game.save.restore_early()
	check(game.progression.farm_harvests == 0 and game.progression.fungus_harvests == 0 and game.progression.tier == 2 and game.progression.done.has("queen"), "Older campaign saves did not restore safely.")

	Registry.clear_all()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	game.free()
	if error != "":
		printerr("[farming-test] FAIL: " + error)
		quit(1)
	else:
		print("[farming-test] PASS")
		quit(0)

func check(condition: bool, message: String) -> void:
	if not condition and error == "":
		error = message
