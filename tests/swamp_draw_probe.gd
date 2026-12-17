extends SceneTree
# Run with: godot --headless --path . --script res://tests/swamp_draw_probe.gd  (PROBE_X / PROBE_Z pick the spot)
# Boots the game headless, goes to a swamp, waits for it to be built, and lists what is drawn there (perf_monitor.gd).
var m: Main
func settled() -> bool:
	var st := m.stream
	return st.data_wanted.is_empty() and st.region_queue.is_empty() and st.remesh_queue.is_empty() and st.mesh_inflight.is_empty() \
		and m.content.region_job.is_empty()
func _initialize() -> void:
	await process_frame
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	m = scene.instantiate()
	get_root().add_child(m)
	var t0 := Time.get_ticks_msec()
	while m.loading and Time.get_ticks_msec() - t0 < 1200000:
		await process_frame
	print("[probe] loaded after %.0f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var spot := Vector2.INF
	var x_arg := OS.get_environment("PROBE_X")
	if x_arg != "":
		spot = Vector2(float(x_arg), float(OS.get_environment("PROBE_Z")))
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for i in 20000:
			var p := Vector2(rng.randf_range(-12000, 12000), rng.randf_range(-12000, 12000))
			if m.terrain.biome_weights(p.x, p.y)[3] > 0.9 and not m.terrain.near_pool(p.x, p.y, 3.0):
				spot = p
				break
	print("[probe] spot ", spot, " biome ", m.terrain.biome_at(spot.x, spot.y))
	m.ant.global_position = Vector3(spot.x, m.terrain.ground_height(spot.x, spot.y) + 2.0, spot.y)
	m.ant.velocity = Vector3.ZERO
	var t1 := Time.get_ticks_msec()
	var calm := 0
	while Time.get_ticks_msec() - t1 < 1200000:
		await process_frame
		calm = calm + 1 if settled() else 0
		if calm > 120:
			break
	for i in 30:
		await process_frame
	print("[probe] built after %.0f s, gloom %.2f, cam far %.0f" % [(Time.get_ticks_msec() - t1) / 1000.0, m.atmos.gloom, m.get_viewport().get_camera_3d().far])
	m.perf.drawn_text = ""
	print("[probe] drawn: ", m.perf.count_drawn().replace("\n    ", " | "))
	# What the unlabelled region things are.
	var regions := {}
	for r in m.stream.region_nodes.values():
		regions[(r as Node).get_instance_id()] = true
	var other := {}
	var cam := m.get_viewport().get_camera_3d()
	for r in m.stream.region_nodes.values():
		for item: Node in (r as Node).get_children():
			if item.has_meta("made_by") or not item is Node3D:
				continue
			if (item as Node3D).global_position.distance_to(cam.global_position) > cam.far + 30.0:
				continue
			var meshes := 0
			var desc := ""
			var st: Array[Node] = [item]
			while not st.is_empty():
				var n: Node = st.pop_back()
				st.append_array(n.get_children())
				if n is MeshInstance3D:
					meshes += 1
					if desc == "":
						var mm := (n as MeshInstance3D).mesh
						var mo = (n as MeshInstance3D).material_override
						var sh := ""
						if mo is ShaderMaterial and (mo as ShaderMaterial).shader != null:
							sh = (mo as ShaderMaterial).shader.code.substr(0, 160).replace("\n", " ")
						desc = str(item.name) + " / " + str(n.name) + " / parent " + str(n.get_parent().name) + " shader: " + sh
			var key := item.get_class() + " " + str(item.get_script().get_global_name() if item.get_script() else "") + " " + desc
			other[key] = int(other.get(key, 0)) + meshes
	var keys := other.keys()
	keys.sort_custom(func(a, b): return other[a] > other[b])
	for k in keys.slice(0, 8):
		print("[probe] other: ", other[k], " ", k)
	var ants := []
	var stack: Array[Node] = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is AntModel:
			ants.append("%s at %.0f" % [n.get_parent().get_class() + ":" + str(n.get_parent().name), (n as Node3D).global_position.distance_to(m.ant.global_position)])
	print("[probe] ant models: ", ants.size(), " ", ants.slice(0, 8))
	quit()
