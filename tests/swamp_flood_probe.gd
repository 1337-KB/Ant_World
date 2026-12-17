extends SceneTree
# Boots the game headless, goes to the heart of a swamp and checks (terrain.gd swamp_flood, rafting.gd boat):
#   - it is open water: almost no dry ground in a 120-unit square round the spot;
#   - nothing that stands on land was put under the water (only trees);
#   - a leaf boat launches there, paddles across, glances off trunks and lands on a shore.
var m: Main
func settled() -> bool:
	var st := m.stream
	return st.data_wanted.is_empty() and st.region_queue.is_empty() and st.remesh_queue.is_empty() and st.mesh_inflight.is_empty() \
		and m.content.region_job.is_empty()

func wait_built() -> void:
	var t1 := Time.get_ticks_msec()
	var calm := 0
	while Time.get_ticks_msec() - t1 < 900000:
		await process_frame
		calm = calm + 1 if settled() else 0
		if calm > 90:
			break

func _initialize() -> void:
	await process_frame
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	m = scene.instantiate()
	get_root().add_child(m)
	while m.loading:
		await process_frame
	var t := m.terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var spot := Vector2.INF
	for i in 40000:
		var p := Vector2(rng.randf_range(-12000, 12000), rng.randf_range(-12000, 12000))
		if t.biome_weights(p.x, p.y)[3] > 0.95:
			spot = p
			break
	var level := t.marsh_level_at(spot.x, spot.y)
	print("[flood] spot ", spot, " level %.2f" % level)
	m.ant.global_position = Vector3(spot.x, level + 0.5, spot.y)
	m.ant.velocity = Vector3.ZERO
	await wait_built()
	# 1. Open water.
	var dry := 0
	var n := 0
	for gx in 25:
		for gz in 25:
			var x := spot.x - 60.0 + gx * 5.0
			var z := spot.y - 60.0 + gz * 5.0
			n += 1
			if t.ground_height(x, z) > t.marsh_level_at(x, z) - 0.2:
				dry += 1
	var wet_body := 0
	for gx in 10:
		for gz in 10:
			var x := spot.x - 30.0 + gx * 6.0
			var z := spot.y - 30.0 + gz * 6.0
			if m.water.water_surface_at(Vector3(x, level - 0.3, z)) != -INF:
				wet_body += 1
			elif OS.get_environment("WHY") != "":
				var owner := "none"
				for bp in m.water.built_water:
					if bp.get("kind", "") == "marsh" and m.water.marsh_owns(bp, Vector2i(roundi(x), roundi(z))):
						owner = "built cells %d" % (bp.get("cells", {}) as Dictionary).size()
				for bp in m.water.unbuilt_water:
					if bp.get("kind", "") == "marsh" and m.water.marsh_owns(bp, Vector2i(roundi(x), roundi(z))):
						owner = "UNBUILT"
				print("[flood] dry point (%.0f,%.0f) g %.2f lv %.2f dens@lv %.2f channel %s pool %s obst %s owner %s" % [x, z, t.ground_height(x, z), t.marsh_level_at(x, z), m.world.sample_density(Vector3(x, t.marsh_level_at(x, z), z)), m.water.marsh_channel(x, z), t.near_pool(x, z, 1.2), m.content.near_obstacle(x, z, 0.5), owner])
	print("[flood] dry ground %d of %d samples; water body over %d of 100" % [dry, n, wet_body])
	# 2. Under the water.
	var under := {}
	for r in m.stream.region_nodes.values():
		for item: Node in (r as Node).get_children():
			if not item is Node3D:
				continue
			var p := (item as Node3D).global_position
			if Vector2(p.x - spot.x, p.z - spot.y).length() > 70.0:
				continue
			if p.y < t.marsh_level_at(p.x, p.z) - 0.6 and t.swamp_flooded(p.x, p.z):
				var kids := ",".join(item.get_children().slice(0, 3).map(func(c: Node) -> String: return str(c.name).left(12) + ":" + c.get_class()))
				var k := str(item.get_meta("made_by", "")) + " " + (str(item.get_script().get_global_name()) if item.get_script() else item.get_class()) + " " + str(item.get("kind") if item is Pickup else "") + " [" + kids + "]"
				under[k] = int(under.get(k, 0)) + 1
	for k in under:
		print("[flood] under water: ", under[k], "  ", k)
	var crawlers := 0
	for c in Registry.of("creatures"):
		if is_instance_valid(c) and c is Crawler and (c as Node3D).global_position.distance_to(Vector3(spot.x, level, spot.y)) < 70.0:
			crawlers += 1
	print("[flood] walking creatures within 70: ", crawlers)
	if OS.get_environment("WHY") != "":
		print("[flood] done")
		quit()
		return
	# 3. The boat.
	m.crafting.add_item("leaf_boat")
	var at := m.rafting.launch_spot()
	print("[flood] launch spot ", at)
	var ok_launch := at != Vector3.INF and m.rafting.try_use()
	print("[flood] launched ", ok_launch, " riding ", m.rafting.riding, " boat ", m.rafting.boat)
	var start := m.rafting.pos
	var ev := InputEventKey.new()
	ev.keycode = KEY_W
	ev.physical_keycode = KEY_W
	ev.pressed = true
	Input.parse_input_event(ev)
	var furthest := 0.0
	var min_above := INF
	for i in 600:
		await physics_frame
		if not m.rafting.riding:
			break
		if i % 120 == 60:
			m.ant.basis = m.ant.basis.rotated(Vector3.UP, 0.7)   # turn now and then
		if i % 60 == 0:
			print("[flood] t%d pos %s vel %.2f W %s hits %d hint %s" % [i, m.rafting.pos, m.rafting.vel.length(), Settings.held(KEY_W), m.rafting.hits, m.rafting.hint])
		furthest = maxf(furthest, Vector2(m.rafting.pos.x - start.x, m.rafting.pos.z - start.z).length())
		min_above = minf(min_above, m.rafting.pos.y - t.ground_height(m.rafting.pos.x, m.rafting.pos.z))
	ev.pressed = false
	Input.parse_input_event(ev)
	print("[flood] paddled %.1f from launch, still riding %s, hits %d, lowest over the floor %.2f, hint '%s'" % [furthest, m.rafting.riding, m.rafting.hits, min_above, m.rafting.hint])
	print("[flood] done")
	quit()
