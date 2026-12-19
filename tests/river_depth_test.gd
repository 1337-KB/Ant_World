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
	var st := Streams.new()
	game.terrain.streams = st
	game.water.setup(game)
	var pts := PackedVector3Array()
	var widths := PackedFloat32Array()
	var rough := PackedFloat32Array()
	for i in 21:
		pts.append(Vector3(0, i * Streams.STEP, i * Streams.STEP))
		widths.append(Streams.HALF_WIDTH)
		rough.append(smoothstep(60.0, 90.0, i * Streams.STEP))
	st.paths.append(pts)
	st.widths.append(widths)
	st.rough_pts.append(rough)
	st.stretches.append([{"to":121.0, "level":40.0}])
	st.index()
	var bed := st.carve(0, 48, 42)
	var ok := bed < 35.0 and bed > 33.0
	ok = ok and is_equal_approx(st.carve(Streams.HALF_WIDTH, 48, 42), 39.2)
	ok = ok and is_equal_approx(st.carve(0, 96, 42), 38.7)
	ok = ok and game.water.long_river_level(Vector3(0, bed + 0.1, 48)) == 40.0
	ok = ok and game.water.long_river_level(Vector3(0, 30, 48)) == -INF
	st.tributaries[0] = {}
	ok = ok and is_equal_approx(st.carve(0, 48, 42), 37.6)
	ok = ok and is_equal_approx(st.carve(0, 6, 42), 39.62)
	st.tributaries.clear()
	var river := RiverWater.new()
	game.add_child(river)
	river.set_process(false)
	river.setup(game)
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = river.piece_mesh(st, 0, 0, 20)
	ribbon.material_override = river.mat
	river.add_child(ribbon)
	if DisplayServer.get_name() != "headless":
		var bank := SurfaceTool.new()
		bank.begin(Mesh.PRIMITIVE_TRIANGLES)
		for z in 121:
			for x in range(-32,33):
				var h := st.carve(x,z,42)
				bank.set_color(Color("bc9c70").lerp(Color("688544"), smoothstep(40.0,40.6,h)))
				bank.add_vertex(Vector3(x,h,z))
				if x < 32 and z < 120:
					var i := z * 65 + x + 32
					for k in [i,i+1,i+65,i+1,i+66,i+65]:
						bank.add_index(k)
		bank.generate_normals()
		var ground := MeshInstance3D.new()
		ground.mesh = bank.commit()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		ground.material_override = mat
		game.add_child(ground)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-60,30,0)
		game.add_child(sun)
		var camera := Camera3D.new()
		game.add_child(camera)
		camera.position = Vector3(30,61,35)
		camera.look_at(Vector3(0,40,54))
		for i in 5:
			await RenderingServer.frame_post_draw
		var args := OS.get_cmdline_user_args()
		if not args.is_empty():
			root.get_texture().get_image().save_png(args[0])
	for node in detached:
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()
	game.free()
	print("[river] depth=",40.0-bed," PASS" if ok else " FAIL")
	quit(0 if ok else 1)
