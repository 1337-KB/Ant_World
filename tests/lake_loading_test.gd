extends SceneTree

const Fixture := preload("res://tests/swamp_water_test.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := Fixture.TestMain.new()
	var detached: Array[Node] = []
	for property in game.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property.name)
			if value is Node and value.get_parent() == null and not detached.has(value):
				detached.append(value)
	root.add_child(game)
	game.loading = false
	var water := game.water
	game.add_child(water)
	water.setup(game)
	game.terrain.water = water
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var lake := {"kind":"pool", "type":"clear", "lake":true, "x":0.0, "z":0.0, "radius":48.0,
		"wob":game.terrain.make_lake_wobble(rng), "seed":Vector2.ZERO, "bound":Vector2(56,56),
		"stock":100.0, "stock_max":100.0, "floor":28.0, "level0":40.25, "built":false, "dirty":false}
	for x in range(-58, 59):
		for z in range(-58, 59):
			var bed := 29.0 + 13.0 * pow(game.terrain.pool_dist(lake, x, z) / 48.0, 2.0)
			game.world.set_voxel(x, floori(bed), z, 1.0, Blocks.SAND)
			if bed >= 40.0:
				game.world.set_voxel(x, 40, z, 1.0, Blocks.SAND)
				game.world.set_voxel(x, 41, z, 1.0, Blocks.SAND)
			game.stream.col_data[game.stream.col_of(Vector3(x, 0, z))] = true
	water.unbuilt_water.append(lake)
	var start := Time.get_ticks_usec()
	water.stream(Vector3.ZERO)
	var frame := 0
	var first := -1
	while true:
		if first < 0 and lake.built and lake.mesh.mesh != null:
			first = frame
		if not lake.get("rebuilding", false) or frame > 3000:
			break
		await process_frame
		frame += 1
	var triangles: int = lake.mesh.mesh.surface_get_array_index_len(0) / 3
	print("[lake] first frame=", first, " finished=", frame, " ms=", (Time.get_ticks_usec()-start)/1000.0,
		" cells=", lake.cells.size(), " triangles=", triangles)
	var ok := first == 0 and frame <= 3000 and water.water_surface_at(Vector3(0,35,0)) == 40.25
	ok = ok and lake.cells.size() == 2856 and triangles > 0 and triangles < 300
	game.ant = Fixture.TestAnt.new()
	game.add_child(game.ant)
	game.ant.position = Vector3(0,40,0)
	game.ant.swimming = true
	game.ant.velocity = Vector3.RIGHT
	water.update_wake(0.1)
	ok = ok and water.wake.w > 0.0
	game.ant.velocity = Vector3.ZERO
	water.update_wake(0.4)
	if DisplayServer.get_name() != "headless":
		await preview(game, lake)
	water.update_wake(1.0)
	ok = ok and water.wake == Vector4.ZERO
	for node in detached:
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()
	game.free()
	print("[lake] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

# Exercise the depth shader against the sloping test bed with a graphics driver.
func preview(game: Main, lake: Dictionary) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(-58, 59):
		for x in range(-58, 59):
			var bed := 29.0 + 13.0 * pow(game.terrain.pool_dist(lake, x, z) / 48.0, 2.0)
			surface.set_color(Color("b79c72").lerp(Color("718548"), smoothstep(40.6,42.0,bed)))
			surface.add_vertex(Vector3(x, minf(44.0, bed), z))
			if x < 58 and z < 58:
				var i := (z + 58) * 117 + x + 58
				for index in [i,i+1,i+117,i+1,i+118,i+117]:
					surface.add_index(index)
	surface.generate_normals()
	var bank := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	bank.material_override = mat
	bank.mesh = surface.commit()
	game.add_child(bank)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,35,0)
	game.add_child(sun)
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.position = Vector3(0,46,14)
	camera.look_at(Vector3(0,40,0))
	for i in 12:
		await RenderingServer.frame_post_draw
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		root.get_texture().get_image().save_png(args[0])
