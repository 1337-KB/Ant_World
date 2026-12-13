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
	map.vegetation_fn = func(_x: float, _z: float) -> float: return 0.0
	root.add_child(map)
	map.self_modulate = Color(1, 1, 1, 0)
	map.paint_step(WorldMap.SIZE)
	var original_fog := map.fog_img.get_data()
	var paper := await frame_image()
	map.toggle_unexplored_preview()
	var sparse := await frame_image()
	map.vegetation_fn = func(_x: float, _z: float) -> float: return 1.0
	map.next_row = 0
	map.paint_step(WorldMap.SIZE)
	var dense := await frame_image()
	var patch := Rect2i(420, 270, 160, 160)
	var light_sparse := mean_light(sparse, patch)
	var light_dense := mean_light(dense, patch)
	check(light_dense < light_sparse * 0.8, "Dense vegetation must visibly darken the same land by at least 20%.")
	var max_paper := 0.0
	var min_paper := 1.0
	var ratio_error := 0.0
	var paper_samples: Array[float] = []
	var ink_samples: Array[float] = []
	for y in range(patch.position.y, patch.end.y, 3):
		for x in range(patch.position.x, patch.end.x, 3):
			var p := paper.get_pixel(x, y).get_luminance()
			var s := sparse.get_pixel(x, y).get_luminance()
			var d := dense.get_pixel(x, y).get_luminance()
			max_paper = maxf(max_paper, p)
			min_paper = minf(min_paper, p)
			ratio_error = maxf(ratio_error, absf(d / s - 0.66))
			paper_samples.append(p)
			ink_samples.append(s)
	var p_mean := 0.0
	var s_mean := 0.0
	for i in paper_samples.size():
		p_mean += paper_samples[i] / paper_samples.size()
		s_mean += ink_samples[i] / ink_samples.size()
	var covariance := 0.0
	var p_variance := 0.0
	var s_variance := 0.0
	for i in paper_samples.size():
		var p := paper_samples[i] - p_mean
		var s := ink_samples[i] - s_mean
		covariance += p * s
		p_variance += p * p
		s_variance += s * s
	var correlation := covariance / sqrt(p_variance * s_variance)
	check(max_paper - min_paper > 0.03, "The original paper must retain visible grain and mottling.")
	check(correlation > 0.6, "Biome colour must preserve the underlying parchment texture.")
	check(ratio_error < 0.025, "Dense ink must multiply the paper texture rather than cover it with a flat fill.")
	map.biome_fn = func(x: float, _z: float) -> int: return Main.FOREST if x < 0 else Main.DESERT
	map.vegetation_fn = func(_x: float, _z: float) -> float: return 0.0
	map.next_row = 0
	map.paint_step(WorldMap.SIZE)
	var blended := await frame_image()
	var seam_step := 0.0
	for y in range(260, 340, 5):
		for x in range(520, 760):
			var a := blended.get_pixel(x, y)
			var b := blended.get_pixel(x + 1, y)
			seam_step = maxf(seam_step, maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))))
	check(seam_step < 0.08, "Biome transitions must fade without a dark contour or abrupt colour seam.")
	check(map.fog_img.get_data() == original_fog, "Terrain styling must not change exploration.")
	print("[map-scroll-test] density luminance: ", light_sparse, " -> ", light_dense, "; parchment correlation: ", correlation, "; largest seam step: ", seam_step)

	var terrain := Terrain.new()
	terrain.setup_noise()
	var content := Content.new()
	content.terrain = terrain
	map.biome_fn = terrain.biome_at
	map.biome_weights_fn = terrain.biome_weights
	map.vegetation_fn = content.map_vegetation_density
	map.edge_fn = terrain.edge_dist
	map.next_row = 0
	var before := Time.get_ticks_msec()
	map.paint_step(WorldMap.SIZE)
	print("[map-scroll-test] Generated-world bake: ", Time.get_ticks_msec() - before, "ms")
	check(terrain.pool_cells.is_empty() and terrain.glade_sites.is_empty(), "Charting vegetation must not generate distant scenery, pools or glade cells.")
	var min_density := 1.0
	var max_density := 0.0
	var blended_pixels := 0
	for py in range(12, WorldMap.SIZE - 12, 9):
		for px in range(12, WorldMap.SIZE - 12, 9):
			var x := (float(px) + 0.5) / WorldMap.SIZE * map.half * 2 - map.half
			var z := (float(py) + 0.5) / WorldMap.SIZE * map.half * 2 - map.half
			if terrain.edge_dist(x, z) < map.river_width + 20:
				continue
			var value := map.base_img.get_pixel(px, py)
			var weights := terrain.biome_weights(x, z)
			var non_forest := 0.0
			var colour := Color(0, 0, 0, 0)
			for i in weights.size():
				colour += WorldMap.BIOME_COLORS[i + 1] * weights[i]
				non_forest += weights[i]
			colour += WorldMap.BIOME_COLORS[Main.FOREST] * (1.0 - non_forest)
			check(absf(value.r - colour.r) < 0.005 and absf(value.g - colour.g) < 0.005 and absf(value.b - colour.b) < 0.005, "Atlas biome colour must preserve the terrain's real blend weights.")
			if non_forest > 0 and non_forest < 1:
				blended_pixels += 1
	for py in range(6, WorldMap.DENSITY_SIZE - 6, 5):
		for px in range(6, WorldMap.DENSITY_SIZE - 6, 5):
			var x := (float(px) + 0.5) / WorldMap.DENSITY_SIZE * map.half * 2 - map.half
			var z := (float(py) + 0.5) / WorldMap.DENSITY_SIZE * map.half * 2 - map.half
			if terrain.edge_dist(x, z) < map.river_width + 20:
				continue
			var value := map.vegetation_img.get_pixel(px, py).r
			check(absf(value - content.map_vegetation_density(x, z)) < 0.005, "Atlas density must come from the production planting model.")
			min_density = minf(min_density, value)
			max_density = maxf(max_density, value)
	check(min_density < 0.15 and max_density > 0.8, "The generated atlas must distinguish open terrain from dense growth.")
	check(blended_pixels > 10, "The generated world must include mixed-biome samples.")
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
