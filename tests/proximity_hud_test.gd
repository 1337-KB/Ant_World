extends SceneTree

class TestCreature extends Creature:
	func _physics_process(_delta: float) -> void:
		pass

class TestCrawler extends Crawler:
	func _ready() -> void:
		Registry.add(self, "creatures", 8.0 * size)
	func _physics_process(_delta: float) -> void:
		pass

class TestSpider extends Spider:
	func _ready() -> void:
		Registry.add(self, "creatures", 8.0 * size)
	func _physics_process(_delta: float) -> void:
		pass

class TestFire extends Fire:
	func _ready() -> void:
		Registry.add(self, "fires")
	func _physics_process(_delta: float) -> void:
		pass

class TestCampfire extends Campfire:
	var burning := true
	func _ready() -> void:
		Registry.add(self, "campfires")
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func lit() -> bool:
		return burning

class TestPlaceable extends Placeable:
	var catches := 0
	var available := true
	func _ready() -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func try_catch() -> bool:
		catches += 1
		return available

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

class CountingBuilding extends Building:
	var storage_passes := 0
	func containers() -> Array:
		storage_passes += 1
		return super()

class TestHud extends GameHud:
	var text_calls := 0
	var real_text := false
	func update_text() -> void:
		text_calls += 1
		if real_text:
			super()
		else:
			hud.text = message if message_time > 0.0 else "ordinary hint"
	func biome_label() -> String:
		return "Test forest"

var failures: Array[String] = []
var scene: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func creature(point: Vector3) -> TestCreature:
	var value := TestCreature.new()
	scene.add_child(value)
	value.position = point
	return value

func reset_scene() -> void:
	Registry.clear_all()
	if is_instance_valid(scene):
		scene.free()
	scene = Node3D.new()
	root.add_child(scene)

func test_movement_and_size() -> void:
	var small := creature(Vector3(-0.1, 0, -0.1))
	var other := creature(Vector3(2, 0, 0))
	small.sep_timer = 0.0
	small.push_apart(0.0)
	check(small.neighbours.has(other), "Separation missed a neighbour across the negative-coordinate bucket boundary.")
	other.position = Vector3(70, 0, 0)
	other.resize(10.0)
	small.sep_timer = 0.0
	small.push_apart(0.0)
	check(small.neighbours.has(other), "A large creature outside the small creature's own radius was missed.")
	check(Registry.nearby("creatures", small.position, 8.0).count(other) == 1, "An oversized creature appeared once per overlapping bucket.")
	other.resize(1.0)
	check(not Registry.nearby("creatures", small.position, 8.0).has(other), "Shrinking a creature retained its oversized bounds.")
	other.global_position = Vector3(-1, 0, -1)
	check(Registry.nearby("creatures", small.position, 8.0).has(other), "Teleporting into a bucket did not update the index immediately.")
	other.global_position = Vector3(1024, 0, 1024)
	check(not Registry.nearby("creatures", small.position, 8.0).has(other), "Teleporting away left stale bucket membership.")
	var old_id := other.get_instance_id()
	other.free()
	check(not Registry.indexes["creatures"].entries.has(old_id), "Leaving the tree retained a creature entry.")
	var detached := Node3D.new()
	Registry.add(detached, "fires")
	detached.free()
	check(Registry.nearby("fires", Vector3.ZERO, 8.0).is_empty(), "A freed detached node was returned by a spatial query.")
	check(Registry.of("fires").is_empty(), "Pruning a freed detached node left its registry entry behind.")

func test_separation_equivalence() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91357
	var actors: Array[TestCreature] = []
	for i in 160:
		var actor := creature(Vector3(rng.randf_range(-96, 96), rng.randf_range(-60, 60), rng.randf_range(-96, 96)))
		actor.resize(rng.randf_range(0.6, 6.0))
		actor.solid = i % 7 != 0
		actors.append(actor)
	for actor in actors:
		if not actor.solid:
			continue
		var expected: Array = []
		for other in actors:
			if other != actor and other.solid and actor.global_position.distance_to(other.global_position) <= 8.0 * maxf(actor.size, other.size):
				expected.append(other)
		actor.sep_timer = 0.0
		actor.push_apart(0.0)
		check(actor.neighbours == expected, "Indexed separation changed the exact neighbour set or registration order.")

func brute_fire(value: Creature) -> Node3D:
	var best: Node3D
	var best_d := Creature.FIRE_FEAR + value.body_radius * value.size
	for fire: Fire in Registry.of("fires"):
		if fire.out:
			continue
		var distance := fire.global_position.distance_to(value.global_position)
		if distance < best_d:
			best = fire
			best_d = distance
	for camp: Campfire in Registry.of("campfires"):
		if not camp.lit():
			continue
		var distance := camp.global_position.distance_to(value.global_position)
		if distance < Campfire.FEAR + value.body_radius * value.size and distance - Campfire.FEAR < best_d - Creature.FIRE_FEAR:
			best = camp
	return best

func test_hazards() -> void:
	var value := creature(Vector3.ZERO)
	var first := TestFire.new()
	scene.add_child(first)
	first.position = Vector3(-4, 0, 0)
	var second := TestFire.new()
	scene.add_child(second)
	second.position = Vector3(4, 0, 0)
	check(value.nearest_fire() == first, "Equal-distance fires changed registration-order priority.")
	var parent := TestPlaceable.new()
	parent.type = "campfire"
	scene.add_child(parent)
	var camp := TestCampfire.new()
	parent.add_child(camp)
	for point in [Vector3.ZERO, Vector3(8, 0, 0), Vector3(-16.1, 0, -0.1), Vector3(0, 50, 0)]:
		value.position = point
		check(value.nearest_fire() == brute_fire(value), "Indexed fire fear disagreed with the original full-list rules.")
	value.position = Vector3.ZERO
	parent.position = Vector3(2048, 0, 0)
	check(not Registry.nearby("campfires", Vector3.ZERO, 10.0).has(camp), "Moving a campfire's owner left the campfire in its old bucket.")
	check(Registry.nearby("campfires", parent.position, 10.0).has(camp), "Moving a campfire's owner did not index its new position.")
	camp.burning = false
	first.out = true
	check(value.nearest_fire() == second, "Extinguished hazards still affected fire selection.")
	var traps: Array[TestPlaceable] = []
	for point in [Vector3(0.1, 2.01, 0), Vector3(0.1, 0, 0), Vector3(-0.1, 1.99, 0), Vector3(1.5, 0, 0)]:
		var trap := TestPlaceable.new()
		trap.type = "trap"
		scene.add_child(trap)
		trap.position = point
		Registry.add(trap, "traps")
		traps.append(trap)
	traps[1].available = false
	var crawler := TestCrawler.new()
	scene.add_child(crawler)
	crawler.check_webs()
	check(crawler.stuck_time == Crawler.STUCK_SECONDS and traps[0].catches == 0 and traps[1].catches == 1 and traps[2].catches == 1 and traps[3].catches == 0,
		"Crawler trapping changed height, boundary or first-available-trap rules.")
	var spider := TestSpider.new()
	scene.add_child(spider)
	spider.check_webs()
	check(spider.stuck_time > 0.0 and traps[1].catches == 2 and traps[2].catches == 2, "Spider trapping did not preserve the same nearby-trap rules.")
	traps[2].global_position = Vector3(1000, 0, 1000)
	crawler.stuck_time = 0.0
	crawler.web_immunity = 0.0
	crawler.check_webs()
	check(crawler.stuck_time == 0.0, "A moved trap or one at the strict radius boundary still caught a crawler.")

func test_candidate_scaling() -> void:
	for count in [1000, 5000]:
		reset_scene()
		var actors: Array[TestCreature] = []
		for i in count:
			actors.append(creature(Vector3((i % 100) * 32 - 1600, 0, (i / 100) * 32)))
		var visits := 0
		var start := Time.get_ticks_usec()
		for actor in actors:
			var nearby := Registry.nearby("creatures", actor.position, 8.0)
			check(nearby.has(actor), "A spatial stress query lost its local actor.")
			visits += nearby.size()
		var elapsed := (Time.get_ticks_usec() - start) / 1000.0
		check(visits <= count * 4, "Spread-out creature queries grew with the whole population rather than local occupancy.")
		start = Time.get_ticks_usec()
		for actor in actors:
			actor.position += Vector3(0.25, 0, 0.25)
			check(Registry.nearby("creatures", actor.position, 8.0).has(actor), "Moving actors lost spatial membership during the stress pass.")
		var moving_ms := (Time.get_ticks_usec() - start) / 1000.0
		print("[proximity-hud-test] creatures=%d candidates=%d full_scan_visits=%d query_ms=%.2f move_and_query_ms=%.2f" % [
			count, visits, count * count, elapsed, moving_ms])
	reset_scene()
	var crowd: Array[TestCreature] = []
	for i in 512:
		crowd.append(creature(Vector3((i % 16) * 0.1, 0, (i / 16) * 0.1)))
	crowd[0].position = Vector3(1000, 0, 1000)
	crowd[0].position = Vector3.ZERO
	var candidates := Registry.nearby("creatures", Vector3.ZERO, 8.0)
	check(candidates == crowd, "A dense multi-bucket query duplicated actors or reordered actors after movement.")

func bar(parent: Node) -> ProgressBar:
	var value := ProgressBar.new()
	value.add_child(Label.new())
	parent.add_child(value)
	return value

func test_hud() -> void:
	reset_scene()
	var game := TestMain.new()
	root.add_child(game)
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.crafting = Crafting.new()
	game.storage_ui = StorageUI.new()
	var building := CountingBuilding.new()
	game.building = building
	building.setup(game)
	var ui := TestHud.new()
	game.ui = ui
	ui.setup(game)
	var controls := Control.new()
	game.add_child(controls)
	ui.hud = Label.new()
	controls.add_child(ui.hud)
	ui.res_panel = PanelContainer.new()
	controls.add_child(ui.res_panel)
	var rows := VBoxContainer.new()
	ui.res_panel.add_child(rows)
	ui.res_toggle = Button.new()
	controls.add_child(ui.res_toggle)
	for kind in ["sugar", "soil", "water", "resin"]:
		var row := HBoxContainer.new()
		rows.add_child(row)
		var carry := Label.new()
		var stored := Label.new()
		row.add_child(carry)
		row.add_child(stored)
		ui.res_rows[kind] = {"carry": carry, "stored": stored, "parts": [row]}
	ui.soil_bar = bar(controls)
	ui.water_bar = bar(controls)
	ui.health_bar = bar(controls)
	ui.acid_bar = bar(controls)
	ui.eat_bar = bar(controls)
	ui.setup_excavation_progress(controls)
	var boxes: Array[TestPlaceable] = []
	for i in 2:
		var box := TestPlaceable.new()
		game.add_child(box)
		box.stock = {"sugar": 0.6, "water": 2.5}
		Registry.add(box, "containers")
		boxes.append(box)
	game.building.build_mode = true
	ui.real_text = true
	ui.update_hud(0.0)
	check(ui.hud.text.contains("BUILD MODE"), "The real HUD text path no longer rendered its build instructions.")
	check(ui.res_rows["sugar"]["stored"].text == "1", "Storage was rounded per box instead of after summing fractional stock.")
	ui.real_text = false
	ui.update_hud(0.016)
	ui.update_hud(0.016)
	check(building.storage_passes == 1 and ui.text_calls == 1, "Unchanged frames still rescanned containers or rebuilt HUD text.")
	boxes[0].stock["sugar"] = 10.1
	check(building.stored("sugar") == 10, "The HUD cache leaked into live gameplay storage totals.")
	ui.update_hud(0.05)
	check(ui.res_rows["sugar"]["stored"].text == "1", "Unchanged carry state bypassed the storage refresh interval.")
	ui.update_hud(0.12)
	check(ui.res_rows["sugar"]["stored"].text == "10", "Background stock changes did not refresh after the display interval.")
	var added := TestPlaceable.new()
	game.add_child(added)
	added.stock = {"sugar": 3.0}
	Registry.add(added, "containers")
	ui.update_hud(0.001)
	check(ui.res_rows["sugar"]["stored"].text == "13", "A new container did not invalidate displayed totals immediately.")
	game.ant.inventory["sugar"] = 8
	added.stock["sugar"] = 2.0
	game.ant.health = 37.0
	ui.update_hud(0.001)
	check(ui.res_rows["sugar"]["carry"].text.begins_with("8/") and ui.res_rows["sugar"]["stored"].text == "12",
		"A transfer showed stale carried or stored amounts.")
	check(ui.health_bar.value == 37.0, "Throttling text delayed the health bar.")
	var before := ui.text_calls
	ui.show_message("Immediate combat feedback")
	ui.update_hud(0.001)
	check(ui.text_calls == before + 1 and ui.hud.text == "Immediate combat feedback", "A new message waited for the ordinary text timer.")
	ui.toggle_resources()
	ui.update_hud(0.001)
	check((ui.res_rows["resin"]["parts"][0] as Control).visible and ui.res_toggle.text.begins_with("Hide"), "Expanding the resource panel was delayed.")
	added.free()
	ui.update_hud(0.001)
	check(ui.res_rows["sugar"]["stored"].text == "10", "Removing a container left its stock in the display cache.")
	for i in 198:
		var box := TestPlaceable.new()
		game.add_child(box)
		box.stock = {"sugar": 0.6, "water": 2.5}
		Registry.add(box, "containers")
	building.storage_passes = 0
	before = ui.text_calls
	var start := Time.get_ticks_usec()
	for frame in 600:
		ui.update_hud(1.0 / 60.0)
	var elapsed := (Time.get_ticks_usec() - start) / 1000.0
	check(building.storage_passes >= 49 and building.storage_passes <= 51 and ui.text_calls - before >= 99 and ui.text_calls - before <= 102,
		"HUD work did not follow the 5 Hz storage and 10 Hz text refresh rates.")
	print("[proximity-hud-test] simulated_frames=600 containers=200 storage_passes=%d old_storage_passes=1800 text_refreshes=%d hud_ms=%.2f" % [
		building.storage_passes, ui.text_calls - before, elapsed])
	Registry.clear_all()
	if game.crafting.icons.get_parent() == null:
		game.crafting.icons.free()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var node: Variant = game.get(property["name"])
			if node is Node and node.get_parent() == null:
				node.free()
	game.free()

func run() -> void:
	reset_scene()
	test_movement_and_size()
	reset_scene()
	test_separation_equivalence()
	reset_scene()
	test_hazards()
	test_candidate_scaling()
	test_hud()
	Registry.clear_all()
	scene.free()
	if failures.is_empty():
		print("[proximity-hud-test] PASS")
		quit(0)
	else:
		for failure in failures:
			printerr("[proximity-hud-test] FAIL: " + failure)
		quit(1)
