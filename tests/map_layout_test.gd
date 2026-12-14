extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("[map-layout-test] FAIL: ", message)

func populate(map: WorldMap, span: float) -> void:
	map.start_pos = Vector2.ZERO
	map.queen_pos = Vector2.ZERO
	map.rival_nests = [{"pos": Vector2(-0.15, -0.13) * span, "kind": "rival", "text": "Rufa nest (level 1)"}]
	map.cabins = [Vector2(-0.13, 0.10) * span]
	map.farms = [Vector2(0.13, 0.10) * span]
	map.outposts = [Vector2(0.15, -0.13) * span]
	map.relics = [{"pos": Vector2(-0.22, 0.23) * span, "biome": 1}]
	map.bosses = [{"pos": Vector2(0.22, 0.23) * span, "name": "Tunnel guardian", "node": null}]
	map.pigments.clear()
	var colours: Array = Pigments.COLOUR_NAMES.keys()
	for i in 600:
		var at := Vector2(float(i % 30) - 14.5, float(i / 30) - 9.5) * span / 50.0
		map.pigments.append({"pos": at, "kind": colours[i % colours.size()]})
	for i in 24:
		map.pigments.append({"pos": Vector2(0.40, 0.35) * span, "kind": colours[i % 2]})
	map.mounds = [{"pos": Vector2(0.035, 0.035) * span, "dead": false}]
	for i in 30:
		map.mounds.append({"pos": Vector2(float(i % 10) - 4.5, float(i / 10) - 1) * span / 15.0, "dead": i % 3 == 0})
	map.lakes.clear()
	for i in 60:
		var at := Vector2(float(i % 10) - 4.5, float(i / 10) - 2.5) * span / 14.0
		var outline := PackedVector2Array()
		for j in 16:
			outline.append(at + Vector2.RIGHT.rotated(float(j) * TAU / 16) * span / 180)
		map.lakes.append({"pos": at, "radius": span / 180, "outline": outline})
	map.waterfalls = [Vector2(-0.3, -0.3) * span, Vector2(-0.31, -0.31) * span]
	map.rafts = [Vector2(0.3, -0.3) * span, Vector2(0.31, -0.31) * span]
	map.river_lines = [PackedVector2Array([Vector2(-0.4, -0.4) * span, Vector2.ZERO, Vector2(0.4, 0.4) * span])]
	map.river_widths = [PackedFloat32Array([20, 20, 20])]

func run() -> void:
	var map := WorldMap.new()
	map.biome_fn = func(x: float, z: float) -> int: return Main.FOREST if x < z else Main.DESERT
	map.edge_fn = func(_x: float, _z: float) -> float: return 1000.0
	root.add_child(map)
	for viewport: Vector2 in [Vector2(1280, 900), Vector2(800, 600)]:
		var side := minf(viewport.x, viewport.y) * 0.84
		var rect := Rect2((viewport - Vector2.ONE * side) * 0.5, Vector2.ONE * side)
		var previous_radius := INF
		for zoom in WorldMap.ZOOMS.size():
			map.zoom_index = zoom
			var span: float = WorldMap.ZOOMS[zoom]
			populate(map, span)
			var original: Array = [map.pigments, map.mounds, map.lakes, map.waterfalls, map.rafts].duplicate(true)
			var original_fog := map.fog_img.get_data()
			var markers := map.marker_layout(rect, -Vector2.ONE * span * 0.5, span)
			var labels := map.marker_labels(markers, rect)
			var context := "%dx%d zoom %d" % [int(viewport.x), int(viewport.y), zoom]
			check(markers.size() < 150, context + ": dense sites must collapse to fewer than 150 readable stamps.")
			check(markers == map.marker_layout(rect, -Vector2.ONE * span * 0.5, span), context + ": layout must be deterministic.")
			var represented: Array[String] = []
			var mixed_cluster := false
			var nearest_mound := false
			for i in markers.size():
				var marker: Dictionary = markers[i]
				represented.append(marker["kind"])
				var bounds: Rect2 = marker["bounds"]
				check(rect.grow(-4).encloses(bounds), context + ": stamps must stay within the map.")
				for obstacle in map.marker_obstacles(rect):
					check(not bounds.intersects(obstacle), context + ": stamps must avoid headings and controls.")
				check(marker["screen"] == marker["anchor"], context + ": every stamp must sit on its true spot.")
				for j in range(i):
					if marker["priority"] > 4:   # key landmarks are always drawn on their spot, even over each other
						check(not bounds.intersects(markers[j]["bounds"]), context + ": stamps must not overlap.")
				if marker["kind"] == "player":
					check(marker["screen"] == rect.get_center() and marker["screen"] == marker["anchor"], context + ": player must stay at the true position.")
					check(float(marker["radius"]) < previous_radius, context + ": wider zooms must use smaller stamps.")
					previous_radius = marker["radius"]
				if marker["kind"] == "pigment" and marker["world"].is_equal_approx(Vector2(0.40, 0.35) * span):
					mixed_cluster = int(marker["count"]) == 24 and marker["colours"].values() == [12, 12]
				if marker.get("nearest", false):
					nearest_mound = int(marker["count"]) == 1 and not marker["dead"]
			for kind in ["player", "spawn", "queen", "rival", "boss", "cabin", "farm", "outpost", "relic"]:
				check(kind in represented, context + ": important landmark missing: " + kind)
			check(mixed_cluster, context + ": mixed dye cluster must retain all 24 sites and both colours.")
			check(nearest_mound, context + ": nearest living mound must remain an individual stamp.")
			check(labels.size() <= [10, 7, 5, 4][zoom], context + ": label budget exceeded.")
			var labelled: Array[String] = []
			var lake_labels := 0
			for i in labels.size():
				var label: Dictionary = labels[i]
				labelled.append(label["kind"])
				var bounds: Rect2 = label["bounds"]
				if label["kind"] == "lake":
					lake_labels += 1
				check(rect.grow(-4).encloses(bounds), context + ": text must stay inside the map.")
				for obstacle in map.marker_obstacles(rect):
					check(not bounds.intersects(obstacle), context + ": text must avoid headings and controls.")
				for marker in markers:
					check(not bounds.intersects(marker["bounds"]), context + ": text must avoid every stamp.")
				for j in range(i):
					check(not bounds.intersects(labels[j]["bounds"]), context + ": text must not overlap.")
			check(lake_labels <= (1 if zoom == 0 else 0), context + ": repeated Lake labels must not crowd the map.")
			check("spawn" in labelled and "queen" in labelled, context + ": common sites must not crowd out spawn and queen labels.")
			check(original == [map.pigments, map.mounds, map.lakes, map.waterfalls, map.rafts], context + ": layout must preserve discovered sites.")
			check(original_fog == map.fog_img.get_data(), context + ": layout must not change exploration.")
			print("[map-layout-test] ", context, ": ", map.pigments.size(), " dye stones + ", map.lakes.size() + map.mounds.size(), " lakes/mounds -> ", markers.size(), " stamps, ", labels.size(), " labels")
	var isolated := WorldMap.new()
	isolated.player_pos = Vector3(100000, 0, 100000)
	isolated.start_pos = Vector2(100000, 100000)
	var dye: String = Pigments.COLOUR_NAMES.keys()[0]
	isolated.pigments = [{"pos": Vector2(200, 100), "kind": dye}, {"pos": Vector2(500, 100), "kind": dye}]
	var test_rect := Rect2(Vector2.ZERO, Vector2(756, 756))
	var close := isolated.marker_layout(test_rect, -Vector2.ONE * 750, 1500)
	isolated.zoom_index = 3
	var wide := isolated.marker_layout(test_rect, -Vector2.ONE * 12000, 24000)
	check(close.size() == 2 and wide.size() == 1 and int(wide[0]["count"]) == 2, "Zooming out must combine the same discovered sites; zooming in must separate them.")
	var panned := isolated.marker_layout(test_rect, -Vector2.ONE * 11900, 24000)
	check(panned.size() == 1 and panned[0]["world"] == wide[0]["world"], "Panning must not shuffle world-anchored cluster membership.")
	isolated.free()
	root.size = Vector2i(1280, 900)
	map.zoom_index = 2
	populate(map, WorldMap.ZOOMS[2])
	map.paint_step(WorldMap.SIZE)
	map.toggle_unexplored_preview()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var path := argument.trim_prefix("--screenshot=")
			check(root.get_texture().get_image().save_png(path) == OK, "Could not save rendered map preview.")
	map.free()
	if failures.is_empty():
		print("[map-layout-test] PASS")
	quit(0 if failures.is_empty() else 1)
