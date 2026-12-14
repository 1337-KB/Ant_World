extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("[map-scroll-test] FAIL: ", message)

func frame_image() -> Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func mean_light(image: Image, box: Rect2i) -> float:
	var total := 0.0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			total += image.get_pixel(x, y).get_luminance()
	return total / float(box.get_area())

func run() -> void:
	root.size = Vector2i(1280, 900)
	var map := WorldMap.new()
	map.biome_fn = func(_x: float, _z: float) -> int: return Main.FOREST
	map.edge_fn = func(_x: float, _z: float) -> float: return 1000.0
	root.add_child(map)
	map.self_modulate = Color(1, 1, 1, 0)
	map.paint_step(WorldMap.SIZE)
	var original_fog := map.fog_img.get_data()
	var paper := await frame_image()
	map.toggle_unexplored_preview()
	var inked := await frame_image()
	var patch := Rect2i(420, 270, 160, 160)
	var max_paper := 0.0
	var min_paper := 1.0
	var changed := 0.0
	for y in range(patch.position.y, patch.end.y, 3):
		for x in range(patch.position.x, patch.end.x, 3):
			var p := paper.get_pixel(x, y)
			max_paper = maxf(max_paper, p.get_luminance())
			min_paper = minf(min_paper, p.get_luminance())
			var q := inked.get_pixel(x, y)
			changed = maxf(changed, absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b))
	check(max_paper - min_paper > 0.03, "The paper must keep visible grain and mottling.")
	check(changed > 0.05, "Previewing unexplored land must wash the biome colours onto the paper.")
	check(map.fog_img.get_data() == original_fog, "The preview must not change exploration.")

	var terrain := Terrain.new()
	terrain.setup_noise()
	var content := Content.new()
	content.terrain = terrain
	map.biome_fn = terrain.biome_at
	map.edge_fn = terrain.edge_dist
	map.next_row = 0
	var before := Time.get_ticks_msec()
	map.paint_step(WorldMap.SIZE)
	print("[map-scroll-test] Generated-world bake: ", Time.get_ticks_msec() - before, "ms")
	check(terrain.pool_cells.is_empty() and terrain.glade_sites.is_empty(), "Charting the biomes must not generate distant scenery, pools or glade cells.")
	map.zoom_index = 3
	map.self_modulate = Color.WHITE
	map.start_pos = Main.STORAGE_XZ
	map.queen_pos = Main.STORAGE_XZ + Vector2(30, 60)
	map.note_cabin(Vector2(Terrain.START_GLADE.x, Terrain.START_GLADE.y))
	map.note_mound(Vector2(2200, -1800), false)
	map.note_relic(Vector2(3900, -2700), Main.HIGHLANDS)
	map.note_pigment(Vector2(-2600, 1600), Pigments.COLOUR_NAMES.keys()[0])
	map.note_farm(Vector2(-1600, 2900))
	for r in terrain.streams.paths.size():
		var line := PackedVector2Array()
		var widths := PackedFloat32Array()
		for i in range(0, terrain.streams.paths[r].size(), 4):
			var point: Vector3 = terrain.streams.paths[r][i]
			line.append(Vector2(point.x, point.y))
			widths.append(terrain.streams.widths[r][i])
		map.river_lines.append(line)
		map.river_widths.append(widths)
	var rendered := await frame_image()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			check(rendered.save_png(argument.trim_prefix("--screenshot=")) == OK, "Could not save the rendered atlas.")
	map.free()
	content.free()
	terrain.streams = null
	if failures.is_empty():
		print("[map-scroll-test] PASS")
	quit(0 if failures.is_empty() else 1)
