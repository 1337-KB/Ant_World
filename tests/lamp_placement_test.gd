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
	func _physics_process(_delta: float) -> void:
		pass
	func _process(_delta: float) -> void:
		pass

class TestWorld extends World:
	var surface_normal := Vector3.ZERO
	func sample_density(p: Vector3) -> float:
		if surface_normal != Vector3.ZERO and p.dot(surface_normal) < 0.15:
			return 1.0
		return -1.0

var error := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var actual := ProjectSettings.globalize_path("user://").simplify_path().replace("\\", "/").trim_suffix("/")
	if args.size() != 1 or actual.to_lower() != args[0].simplify_path().replace("\\", "/").trim_suffix("/").to_lower() or not actual.get_file().begins_with("AntWorldSmoke-"):
		printerr("[lamp-test] FAIL: Expected an isolated test user directory.")
		quit(1)
		return
	call_deferred("run")

func run() -> void:
	var game := TestMain.new()
	root.add_child(game)
	game.world = TestWorld.new()
	game.terrain = Terrain.new()
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ant.position = Vector3(20, 20, 20)
	var camera := Camera3D.new()
	game.add_child(camera)
	game.ant.camera = camera
	game.crafting = Crafting.new()
	game.crafting.add_child(game.crafting.icons)
	game.crafting.slots = ["lamp"]
	game.crafting.held_slot = 0
	game.upgrades = Upgrades.new()
	game.planting = Planting.new()
	game.pheromone = Pheromone.new()
	game.world_map = WorldMap.new()
	game.world_map.fog_img = Image.create(1, 1, false, Image.FORMAT_RGBA8)
	game.pop.setup(game)
	game.save.setup(game)
	game.building.setup(game)
	game.building.setup_ghost()

	var support := Piece.new()
	support.type = "fiber_floor"
	game.add_child(support)
	await physics_frame
	var wall_transform := Transform3D.IDENTITY
	for kind in Placeable.SURFACE_LAMPS:
		game.crafting.slots[0] = kind
		for normal in [Vector3.UP, Vector3.FORWARD, Vector3.DOWN, Vector3(0.0, 0.6, 0.8).normalized()]:
			support.basis = Basis(Quaternion(Vector3.UP, normal))
			camera.position = normal * 5.0
			camera.look_at(Vector3.ZERO, Vector3.BACK if absf(normal.y) > 0.99 else Vector3.UP)
			await physics_frame
			game.building.yaw = PI * 0.5
			game.building.update_ghost()
			check(game.building.ghost.visible and game.building.ghost_valid, "%s preview was not placeable on %s" % [kind, normal])
			var xf := game.building.ghost_xform
			var size: Vector3 = Crafting.RECIPES[kind]["size"]
			check(xf.basis.y.is_equal_approx(normal), "%s preview did not align to %s" % [kind, normal])
			check(is_equal_approx(xf.origin.dot(normal), 0.15 + size.y * 0.5 - 0.05), "%s base did not rest on %s" % [kind, normal])
			var lamp := game.building.spawn_placeable(kind, xf)
			lamp.set_physics_process(false)
			await physics_frame
			check(lamp.global_transform.is_equal_approx(xf) and lamp.supported(), "%s did not retain its orientation or support on %s" % [kind, normal])
			if kind == "lamp" and normal == Vector3.FORWARD:
				wall_transform = xf
			if kind != "lamp" and (normal == Vector3.FORWARD or normal == Vector3.DOWN):
				var saved := game.save.capture()
				game.save.write_file(saved)
				lamp.free()
				game.save.load_file()
				var col := game.stream.col_of(xf.origin)
				game.stream.col_data[col] = true
				game.stream.col_deep_from[col] = Main.CY_MIN
				game.save.spawn_ready_things()
				lamp = Registry.of("placeables").back()
				lamp.set_physics_process(false)
				await physics_frame
				check(lamp.type == kind and lamp.global_transform.is_equal_approx(xf) and lamp.supported(), "%s lost its mount after save/load on %s" % [kind, normal])
			lamp.free()
			await physics_frame

	# Other items keep their upright placement behavior.
	support.basis = Basis(Quaternion(Vector3.UP, Vector3.FORWARD))
	camera.position = Vector3.FORWARD * 5.0
	camera.look_at(Vector3.ZERO, Vector3.UP)
	game.crafting.slots[0] = "box"
	await physics_frame
	game.building.update_ghost()
	check(game.building.ghost_xform.basis.y.is_equal_approx(Vector3.UP), "Another lamp's placement behavior changed.")

	game.crafting.slots[0] = "lamp"
	game.crafting.items["lamp"] = 1
	game.building.update_ghost()
	var first_rotation := game.building.ghost_xform.basis
	game.building.yaw = 0.0
	game.building.update_ghost()
	check(game.building.ghost_xform.basis.y.is_equal_approx(Vector3.FORWARD) and not game.building.ghost_xform.basis.x.is_equal_approx(first_rotation.x), "Rotation did not turn the lamp around the mounting surface.")
	game.building.yaw = PI * 0.5
	game.building.update_ghost()
	game.building.place_item()
	check(game.crafting.held_type() == "" and not game.crafting.items.has("lamp"), "Placing the glow lamp did not consume the held item.")
	var wall_lamp: Placeable = Registry.of("placeables").back()
	wall_lamp.set_physics_process(false)
	check(wall_lamp.global_transform.is_equal_approx(wall_transform), "Placed lamp did not match its preview.")
	var snapshot := game.save.capture()
	game.save.write_file(snapshot)
	wall_lamp.free()
	game.save.load_file()
	var col := game.stream.col_of(wall_transform.origin)
	game.stream.col_data[col] = true
	game.stream.col_deep_from[col] = Main.CY_MIN
	game.save.spawn_ready_things()
	var restored: Placeable = Registry.of("placeables").back()
	restored.set_physics_process(false)
	await physics_frame
	check(restored.global_transform.is_equal_approx(wall_transform) and restored.supported(), "Wall lamp orientation or support was lost after save/load.")

	support.free()
	await physics_frame
	(game.world as TestWorld).surface_normal = Vector3.FORWARD
	check(restored.supported(), "Terrain did not support the wall-mounted lamp.")
	(game.world as TestWorld).surface_normal = Vector3.ZERO
	var floor_piece := Piece.new()
	floor_piece.type = "fiber_floor"
	floor_piece.position = Vector3(0, -3, 0)
	game.add_child(floor_piece)
	await physics_frame
	restored.support_timer = 0.0
	restored._physics_process(0.016)
	check(restored.falling and restored.global_basis.y.is_equal_approx(Vector3.UP), "Detached lamp did not start falling upright.")
	for i in 120:
		await physics_frame
		restored._physics_process(1.0 / 60.0)
		if not restored.falling:
			break
	check(not restored.falling and restored.supported() and restored.global_position.y > -3.0, "Detached lamp did not land on the floor.")
	restored.free()
	for kind in ["crystal_lamp", "shell_lamp"]:
		for normal in [Vector3.FORWARD, Vector3.DOWN]:
			var size: Vector3 = Crafting.RECIPES[kind]["size"]
			var xf := Transform3D(Basis(Quaternion(Vector3.UP, normal)), normal * (0.15 + size.y * 0.5 - 0.05))
			var detached := game.building.spawn_placeable(kind, xf)
			detached.set_physics_process(false)
			await physics_frame
			(game.world as TestWorld).surface_normal = normal
			check(detached.supported(), "%s was not supported by terrain on %s." % [kind, normal])
			(game.world as TestWorld).surface_normal = Vector3.ZERO
			detached.support_timer = 0.0
			detached._physics_process(0.016)
			check(detached.falling and detached.global_basis.y.is_equal_approx(Vector3.UP), "%s did not fall upright from %s." % [kind, normal])
			for i in 120:
				await physics_frame
				detached._physics_process(1.0 / 60.0)
				if not detached.falling:
					break
			check(not detached.falling and detached.supported() and detached.global_position.y > -3.0, "%s did not land on the floor." % kind)
			detached.free()
			await physics_frame

	Registry.clear_all()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	game.free()
	if error != "":
		printerr("[lamp-test] FAIL: " + error)
		quit(1)
	else:
		print("[lamp-test] PASS")
		quit(0)

func check(condition: bool, message: String) -> void:
	if not condition and error == "":
		error = message
