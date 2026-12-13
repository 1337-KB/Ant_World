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
	func apply_role_look() -> void:
		pass
	func show_armor() -> void:
		pass

class TestCreature extends Creature:
	func _process(_delta: float) -> void:
		pass
	func show_bar() -> void:
		pass

class TestWorld extends World:
	func sample_density(point: Vector3) -> float:
		return -point.y

var failures: Array[String] = []
var game: TestMain
var landed := 0
var defeated := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func key(code: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.shift_pressed = shift
	game._unhandled_input(event)

func creature(at: Vector3) -> TestCreature:
	var value := TestCreature.new()
	value.max_health = 100.0
	game.add_child(value)
	value.position = at
	return value

func bomb_at(at: Vector3) -> AcidBomb:
	var value := AcidBomb.new()
	value.thrower = game.ant
	game.add_child(value)
	value.position = at
	value.set_physics_process(false)
	return value

func test_crafting_and_input() -> void:
	var ant := game.ant
	ant.acid = 50.0
	ant.soil = Main.SOIL_PER_ROCK
	key(KEY_Y)
	check(ant.rocks == 1 and ant.soil == 0.0 and ant.acid == 50.0, "Default Y must still craft a rock using only soil.")
	key(KEY_V, true)
	check(ant.selected_ammo == Ant.Ammo.ACID_BOMB and ant.rocks == 1, "Shift+V must select bombs without throwing a rock.")
	key(KEY_Y)
	check(ant.acid_bombs == 2 and ant.acid == 25.0, "Worker Y must craft two bombs for 25 acid.")
	key(KEY_Y)
	check(ant.acid_bombs == 2 and ant.acid == 25.0, "A full worker pouch must not spend acid.")
	ant.role = 1
	key(KEY_Y)
	check(ant.acid_bombs == 4 and ant.acid == 0.0, "Soldiers must hold four bombs, paid from acid.")
	check(ant.acid_locked and game.abilities.acid_recovery_wait == Abilities.ACID_EMPTY_RECOVERY, "Crafting the tank dry must respect acid recovery.")
	key(KEY_Y)
	check(ant.acid_bombs == 4, "Soldiers must not craft past four bombs.")
	ant.acid_bombs = 3
	ant.acid = 12.49
	key(KEY_Y)
	check(ant.acid_bombs == 3 and ant.acid == 12.49, "Insufficient acid must not grant a free bomb or drain acid.")
	ant.acid = 12.5
	key(KEY_Y)
	check(ant.acid_bombs == 4 and ant.acid == 0.0, "The final free slot must cost exactly 12.5 acid.")
	ant.acid = 50.0
	ant.set_role(0)
	check(ant.acid_bombs == 2 and ant.acid == ant.acid_max, "Downgrading must cap bombs and reclaim acid only up to the tank limit.")
	ant.controls_locked = true
	key(KEY_V, true)
	key(KEY_Y)
	key(KEY_V)
	check(ant.selected_ammo == Ant.Ammo.ACID_BOMB and ant.acid_bombs == 2, "Locked controls must block crafting, throwing and switching.")
	ant.controls_locked = false
	game.building.build_mode = true
	key(KEY_V, true)
	key(KEY_V)
	check(ant.selected_ammo == Ant.Ammo.ACID_BOMB and ant.acid_bombs == 2, "Build mode must not consume or switch ammo.")
	game.building.build_mode = false
	ant.umbrella_open = true
	key(KEY_V)
	check(ant.acid_bombs == 2, "An open umbrella must block bomb throwing.")
	ant.umbrella_open = false
	key(KEY_V)
	var thrown: AcidBomb
	for node in game.get_children():
		if node is AcidBomb:
			thrown = node
	check(thrown != null and ant.acid_bombs == 1 and ant.rocks == 1, "V must consume only the selected bomb and spawn a projectile.")
	if thrown != null:
		check(thrown.thrower == ant and thrown.velocity.z < 0.0, "The bomb must launch along the camera aim and retain its thrower.")
		thrown.free()
	key(KEY_V)
	check(ant.acid_bombs == 1, "Repeated throws during cooldown must not consume ammo.")
	key(KEY_V, true)
	check(ant.selected_ammo == Ant.Ammo.ROCK, "Switching must remain available during throw cooldown.")
	game.abilities.rock_cd = 0.0
	key(KEY_V)
	check(ant.rocks == 0 and ant.acid_bombs == 1, "Switching back must preserve normal rock throwing.")
	for node in game.get_children():
		if node is RockShot:
			node.free()
	game.abilities.rock_cd = 0.0
	ant.selected_ammo = Ant.Ammo.ACID_BOMB
	ant.acid_bombs = 0
	key(KEY_V)
	check(game.ui.message.contains("No acid bombs"), "An empty pouch must explicitly tell the player how to craft bombs.")

func test_blast() -> void:
	var center := Vector3(30, 20, 0)
	game.ant.position = center
	var health_before := game.ant.health
	var near := creature(center + Vector3(2, 0, 0))
	var edge := creature(center + Vector3(0, 6, 0))
	near.health = 40.0
	edge.health = 40.0
	var outside := creature(center + Vector3(0, 0, 6.01))
	var big := creature(center + Vector3(8, 0, 0))
	big.hit_radius = 2.0
	var inactive := creature(center)
	inactive.active = false
	var offset := creature(center + Vector3(-8, 0, 0))
	offset.hit_offset = Vector3(2, 0, 0)
	var dead := creature(center)
	dead.health = 0.0
	game.ant.attack_landed.connect(func(killed: bool):
		landed += 1
		if killed:
			defeated += 1)
	var bomb := bomb_at(center)
	bomb.explode()
	bomb.explode()
	check(near.health == 0.0 and edge.health == 0.0 and big.health == 60.0 and offset.health == 60.0, "One blast must deal exactly 40 damage once to every body intersecting the six-unit sphere, even when earlier targets die.")
	check(outside.health == 100.0 and inactive.health == 100.0 and dead.health == 0.0, "Outside, inactive and dead creatures must not take blast damage.")
	check(game.ant.health == health_before, "The bomb must never damage its thrower inside the blast.")
	check(landed == 4 and defeated == 2 and near.acid_hit_ms > -1, "Acid kills and normal player hit feedback must be credited to the thrower.")
	for node in [near, edge, outside, big, inactive, offset, dead, bomb]:
		node.free()
	var orphan := bomb_at(center)
	orphan.thrower = null
	var target := creature(center)
	orphan.explode()
	check(target.health == 60.0, "A bomb must still explode if its thrower is gone.")
	orphan.free()
	target.free()

func test_flight() -> void:
	game.ant.position = Vector3(100, 100, 100)
	var target := creature(Vector3(0, 10, -5))
	var bomb := bomb_at(Vector3(0, 10, 0))
	bomb.velocity = Vector3(0, RockShot.GRAVITY * 0.1, -100)
	bomb._physics_process(0.1)
	check(bomb.exploded and target.health == 60.0, "Fast bombs must hit creatures between frame endpoints.")
	bomb.free()
	target.free()
	var ground := bomb_at(Vector3(0, 1, 0))
	ground.world = TestWorld.new()
	ground.velocity = Vector3(0, -20, 0)
	ground._physics_process(0.1)
	check(ground.exploded, "Terrain impact must detonate the bomb.")
	ground.free()
	var air := bomb_at(Vector3(0, 50, 0))
	air.age = AcidBomb.FUSE - 0.01
	air._physics_process(0.02)
	check(air.exploded, "A missed bomb must detonate when its fuse expires.")
	air.free()

func test_solid_impact() -> void:
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(10, 10, 0.2)
	collision.shape = shape
	wall.add_child(collision)
	game.add_child(wall)
	wall.position = Vector3(0, 20, -2)
	await physics_frame
	await physics_frame
	var bomb := bomb_at(Vector3(0, 20, 0))
	bomb.velocity = Vector3(0, RockShot.GRAVITY * 0.1, -100)
	bomb._physics_process(0.1)
	check(bomb.exploded and is_equal_approx(bomb.position.z, -1.9), "A fast bomb must burst at a thin solid surface rather than pass through it.")
	bomb.free()
	wall.free()

func test_heat_lifetime() -> void:
	var effects := Node3D.new()
	game.add_child(effects)
	Effects.acid_bomb_splash(effects, Vector3.ZERO, AcidBomb.BLAST_RADIUS)
	var light := effects.get_node_or_null("AcidBlastLight") as OmniLight3D
	check(light != null and light.light_energy > 0.0, "The explosion must cast a green light onto nearby surfaces.")
	check(effects.get_node_or_null("AcidBlastGlow") != null, "The explosion must have a visible halo independent of bloom.")
	await create_timer(1.6).timeout
	check(effects.get_node_or_null("AcidSplash") == null and effects.get_node_or_null("AcidHotSteam") != null,
		"Hot steam must remain visible after the splash and ripples have disappeared.")
	await create_timer(2.6).timeout
	check(effects.get_child_count() == 0, "Splash, steam, glow and lights must all clean up after the explosion.")
	effects.free()

func test_disk_roundtrip() -> void:
	game.world_map = WorldMap.new()
	game.world_map.fog_img = Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	game.pheromone = Pheromone.new()
	game.pheromone.amesh = ArrayMesh.new()
	game.planting = Planting.new()
	game.pop.setup(game)
	game.ant.role = 1
	game.ant.acid_bombs = 4
	game.ant.selected_ammo = Ant.Ammo.ACID_BOMB
	var snapshot := game.save.capture()
	var path := OS.get_environment("TEMP").path_join("ant-acid-ammo-%d.dat" % Time.get_ticks_usec())
	check(not FileAccess.file_exists(path), "The temporary ammo save must not overwrite an existing file.")
	if FileAccess.file_exists(path):
		return
	game.save.save_path = path
	if game.save.write_file(snapshot) != OK:
		check(false, "The captured ammo state could not be written.")
		return
	var reader := SaveGame.new()
	reader.setup(game)
	reader.save_path = path
	reader.load_file()
	game.ant.acid_bombs = 0
	game.ant.selected_ammo = Ant.Ammo.ROCK
	reader.restore_ant()
	check(reader.has_save and game.ant.acid_bombs == 4 and game.ant.selected_ammo == Ant.Ammo.ACID_BOMB, "Real save capture, disk serialization and restoration must retain bombs and ammo selection.")
	reader.free()
	check(DirAccess.remove_absolute(path) == OK, "The temporary ammo save must be cleaned up.")

func test_restore_and_hud() -> void:
	var save := game.save
	save.setup(game)
	save.has_save = true
	save.data = {"ant": {"xf": Transform3D.IDENTITY, "role": 1, "acid_bombs": 4, "selected_ammo": Ant.Ammo.ACID_BOMB}}
	var upgrades := game.upgrades
	game.upgrades = null
	save.restore_ant()
	check(game.ant.acid_bombs == 4 and game.ant.selected_ammo == Ant.Ammo.ACID_BOMB, "Saved soldier bombs and selected ammo must restore.")
	save.data["ant"] = {"xf": Transform3D.IDENTITY, "role": 0}
	save.restore_ant()
	check(game.ant.acid_bombs == 0 and game.ant.selected_ammo == Ant.Ammo.ROCK, "Older saves must start with zero bombs and rocks selected.")
	save.data["ant"]["acid_bombs"] = 4
	save.restore_ant()
	check(game.ant.acid_bombs == 2, "Restoration must enforce the worker bomb capacity.")
	game.upgrades = upgrades
	game.ui.setup_hud()
	check(not game.ui.res_rows.has("rock") and not game.ui.res_rows.has("acid_bomb"), "Ammo must not appear among resource rows.")
	var arcs := VitalArcs.new()
	arcs.ant = game.ant
	game.add_child(arcs)
	arcs._process(0.0)
	arcs.set_process(false)
	check(arcs.ammo_opacity() == 0.0, "Loading a saved ammo selection must not flash the center icon.")
	game.ant.selected_ammo = Ant.Ammo.ACID_BOMB
	arcs.update_ammo(0.0)
	check(arcs.ammo_opacity() == 1.0, "Switching ammo must immediately flash the center icon.")
	arcs.update_ammo(1.4)
	check(arcs.ammo_opacity() > 0.0 and arcs.ammo_opacity() < 1.0, "The ammo icon must fade out rather than remain over the aim point.")
	game.ant.selected_ammo = Ant.Ammo.ROCK
	arcs.update_ammo(0.0)
	check(arcs.ammo_opacity() == 1.0 and arcs.last_ammo == Ant.Ammo.ROCK, "Rapid switching must restart the flash for the latest ammo.")
	arcs.update_ammo(2.0)
	check(arcs.ammo_opacity() == 0.0, "The center icon must disappear while selection remains active.")
	game.ant.rocks += 1
	arcs.update_ammo(0.0)
	check(arcs.ammo_opacity() == 0.0, "Crafting or collecting selected ammo must not flash the icon.")
	game.ant.rocks -= 1
	arcs.update_ammo(0.0)
	check(arcs.ammo_opacity() == 0.0, "Throwing selected ammo must not flash the icon.")
	game.ant.selected_ammo = Ant.Ammo.ACID_BOMB
	arcs.update_ammo(0.0)
	arcs.update_ammo(1.4)
	var fading := arcs.ammo_opacity()
	game.ant.acid_bombs += 1
	arcs.update_ammo(0.0)
	check(is_equal_approx(arcs.ammo_opacity(), fading), "Crafting bombs during a toggle flash must not restart it.")
	arcs.update_ammo(1.0)
	game.ant.acid_bombs -= 1
	arcs.update_ammo(0.0)
	check(arcs.ammo_opacity() == 0.0, "Throwing bombs must not flash the icon.")

func run() -> void:
	Registry.clear_all()
	game = TestMain.new()
	root.add_child(game)
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ant.camera = Camera3D.new()
	game.ant.add_child(game.ant.camera)
	game.ui.setup(game)
	game.abilities.setup(game)
	game.storage_ui = StorageUI.new()
	game.crafting = Crafting.new()
	game.add_child(game.crafting.icons)
	game.paint = Painting.new()
	game.paint.text_layer = CanvasLayer.new()
	game.paint.text_layer.visible = false
	game.add_child(game.paint.text_layer)
	test_crafting_and_input()
	test_blast()
	test_flight()
	await test_solid_impact()
	test_restore_and_hud()
	test_disk_roundtrip()
	await test_heat_lifetime()
	await process_frame
	await process_frame
	Registry.clear_all()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	game.free()
	if failures.is_empty():
		print("[acid-ammo-test] PASS")
	else:
		for failure in failures:
			printerr("[acid-ammo-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
