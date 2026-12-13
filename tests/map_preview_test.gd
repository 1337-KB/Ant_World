extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("[map-preview-test] FAIL: ", message)

func frame_image() -> Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func run() -> void:
	root.size = Vector2i(1280, 900)
	var map := WorldMap.new()
	map.biome_fn = func(x: float, _z: float) -> int: return Main.FOREST if x < 0 else Main.DESERT
	map.edge_fn = func(_x: float, _z: float) -> float: return 1000.0
	root.add_child(map)
	map.zoom_index = WorldMap.ZOOMS.size() - 1
	map.paint_step(WorldMap.SIZE)
	map.reveal(0, 0)
	map.river_lines = [PackedVector2Array([Vector2(-10000, -10000), Vector2(10000, 10000)])]
	map.river_widths = [PackedFloat32Array([22.5, 22.5])]
	var original_fog := map.fog_img.get_data()
	var unknown := Vector2(8000, 8000)
	check(not map.explored(unknown), "The distant test location should start unexplored.")
	check(map.explored(Vector2.ZERO), "Existing explored land must stay explored.")
	var fogged := await frame_image()
	map.toggle_unexplored_preview()
	var preview := await frame_image()
	check(bool(map.land_mat.get_shader_parameter("preview_unexplored")), "The reveal toggle must reach the map shader.")
	check(map.fog_img.get_data() == original_fog and not map.explored(unknown), "Previewing must not permanently explore land or change saved fog.")
	var changed := 0
	for y in range(120, 780, 4):
		for x in range(300, 980, 4):
			var a := fogged.get_pixel(x, y)
			var b := preview.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.03:
				changed += 1
	check(changed > 10000, "The preview must visibly uncover most of the map, not just change a flag.")
	map.toggle_unexplored_preview()
	await frame_image()
	check(not bool(map.land_mat.get_shader_parameter("preview_unexplored")), "Toggling again must restore the fog.")
	map.toggle_unexplored_preview()
	map.hide()
	check(not map.preview_unexplored, "Closing the map must end the temporary preview.")
	map.show()
	await frame_image()
	check(not bool(map.land_mat.get_shader_parameter("preview_unexplored")), "Reopening must use normal exploration fog.")
	check(map.fog_img.get_data() == original_fog and not map.explored(unknown), "Exploration must survive the entire preview cycle unchanged.")
	map.free()
	if failures.is_empty():
		print("[map-preview-test] PASS")
	quit(0 if failures.is_empty() else 1)
