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
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class MarshTerrain extends Terrain:
	var swamp := true
	func biome_weights(_x: float, _z: float) -> PackedFloat32Array:
		return PackedFloat32Array([0.0, 0.0, 0.0, 1.0 if swamp else 0.0, 0.0, 0.0])
	func base_height(x: float, z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		var island := 1.6 * (1.0 - smoothstep(2.0, 8.0, Vector2(x - 22.0, z - 28.0).length()))
		return Main.SURFACE_BASE - 4.3 + island
	func near_pool(_x: float, _z: float, _factor: float = 1.3) -> bool:
		return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var natural := Terrain.new()
	natural.setup_noise()
	var samples := 0
	var wet := 0
	for site: Vector2 in [Vector2(-6464, -7488), Vector2(-4928, 4288), Vector2(-4928, 7360),
			Vector2(-3904, -7488), Vector2(-2880, 5824), Vector2(1216, 4800), Vector2(3264, 3264)]:
		for dx in range(-256, 257, 16):
			for dz in range(-256, 257, 16):
				var x := site.x + dx
				var z := site.y + dz
				if natural.biome_weights(x, z)[3] < 0.99:
					continue
				samples += 1
				if natural.base_height(x, z) < natural.marsh_level() - 0.12:
					wet += 1
	var coverage := float(wet) / samples
	if coverage < 0.98:
		fail("Expected the heart of the swamp to be all open water (no land, only trees), got %.1f%% water." % (coverage * 100.0))
		return
	print("[swamp-water-test] Natural swamp water coverage: %.1f%% (%d samples)" % [coverage * 100.0, samples])
	natural.streams = null

	var main := TestMain.new()
	root.add_child(main)
	main.world = World.new()
	var terrain := MarshTerrain.new()
	main.terrain = terrain
	var water := main.water
	main.add_child(water)
	water.setup(main)
	terrain.water = water
	terrain.gen_marsh(Vector2i.ZERO, [])
	var bodies := water.unbuilt_water.duplicate()
	if bodies.is_empty():
		fail("Shallow swamp ground must generate standing water.")
		return
	water.unbuilt_water.clear()
	terrain.swamp = false
	terrain.gen_marsh(Vector2i.ZERO, [])
	if not water.unbuilt_water.is_empty():
		fail("Non-swamp terrain must not generate marsh water.")
		return
	terrain.swamp = true
	for x in range(-1, 130):
		for z in range(-1, 66):
			var height := terrain.base_height(x, z)
			for y in range(35, 44):
				main.world.set_voxel(x, y, z, clampf(height - y, -1.0, 1.0), Blocks.MUD)
	var built := 0
	for p: Dictionary in bodies:
		if p["z"] != 32.0 or p["x"] > 96.0:
			continue
		var mesh := MeshInstance3D.new()
		water.add_child(mesh)
		p["mesh"] = mesh
		water.built_water.append(p)
		await water.rebuild_water(p)
		if mesh.mesh == null or p.get("cells", {}).is_empty():
			fail("A shallow marsh tile did not produce visible water.")
			return
		for cell: Vector2i in p["cells"]:
			if not water.marsh_owns(p, cell):
				fail("Marsh water cells escaped their tile.")
				return
		built += 1
	if built != 2:
		fail("Expected two neighbouring water tiles.")
		return
	for x in [63, 64]:
		var level := water.water_surface_at(Vector3(x, 40.0, 32))
		if not is_equal_approx(level, terrain.marsh_level()):
			fail("Shallow water is missing or changes level across the tile boundary.")
			return
	if water.water_surface_at(Vector3(22, 40, 28)) != -INF:
		fail("Raised islands must remain above the water.")
		return
	Registry.clear_all()
	main.ant = TestAnt.new()
	main.add_child(main.ant)
	main.ant.inventory["resin"] = 3
	main.ant.camera = Camera3D.new()
	main.ant.add_child(main.ant.camera)
	main.ant.camera.global_position = Vector3(22, 44, 28)
	main.ant.camera.rotation.x = -PI * 0.5
	main.abilities.setup(main)
	if main.abilities.spawn_fire(Vector3(22, 41.45, 28)):
		fail("Exposed swamp islands must reject ground fires, including spread and lightning.")
		return
	main.abilities.light_fire()
	if main.ant.inventory["resin"] != 3 or not main.message.contains("too wet") or not Registry.of("fires").is_empty():
		fail("Lighting wet swamp ground must explain the failure without spending resin.")
		return
	main.message = ""
	main.abilities.line_pts.assign([Vector3(22, 41.45, 28), Vector3(24, 41.45, 28), Vector3(26, 41.45, 28)])
	main.abilities.line_len = 4.0
	main.abilities.finish_line()
	if main.ant.inventory["resin"] != 3 or not main.message.contains("too wet") or not Registry.of("fires").is_empty():
		fail("A fire line on swamp ground must fail with feedback and retain resin.")
		return
	terrain.swamp = false
	if main.abilities.spawn_fire(Vector3(63, 39.85, 32)):
		fail("Ground beneath standing water must still reject fire outside swamps.")
		return
	main.abilities.light_fire()
	if main.ant.inventory["resin"] != 2 or Registry.of("fires").size() != 1:
		fail("Dry non-swamp ground must still light and consume one resin.")
		return
	Registry.clear_all()
	for property in main.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = main.get(property["name"])
			if value is Node and value.get_parent() == null:
				value.free()
	main.free()
	print("[swamp-water-test] PASS")
	quit()

func fail(message: String) -> void:
	printerr("[swamp-water-test] FAIL: ", message)
	quit(1)
