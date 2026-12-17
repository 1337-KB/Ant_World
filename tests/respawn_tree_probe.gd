extends SceneTree
# Boots the game headless and respawns the ant at many wooded spots: after the respawn screen lifts, the ant must not
# be inside a tree or rock (main.gd free_ant). Prints each spot that fails.
var m: Main
func _initialize() -> void:
	await process_frame
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	m = scene.instantiate()
	get_root().add_child(m)
	while m.loading:
		await process_frame
	print("[respawn-probe] loaded")
	# Right on top of trees and rocks that are already known (the loaded regions round the start), and on spots far off
	# whose trees will only be built while the respawn screen is up.
	var spots: Array = []
	for list in m.stream.obstacles_by_region.values():
		for o in list:
			if spots.size() < 8 and float(o["radius"]) > 0.6:
				var op: Vector3 = o["pos"]
				spots.append(Vector3(op.x + 0.2, op.y + 2.5, op.z))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	while spots.size() < 14:
		var x := rng.randf_range(-9000, 9000)
		var z := rng.randf_range(-9000, 9000)
		if m.terrain.near_pool(x, z, 2.0) or m.terrain.stand_density(x, z) < 0.8:
			continue
		spots.append(Vector3(x, m.terrain.ground_height(x, z) + 2.5, z))
	var bad := 0
	for s: Vector3 in spots:
		m.ant.pick_spawn = func(_p: Vector3) -> Vector3: return s
		m.ant.health = 0.0
		m.ant.respawn()
		await process_frame
		while m.loading or m.get_children().any(func(c: Node) -> bool: return c is DeathScreen):
			await process_frame
		for i in 90:
			await physics_frame
		var p := m.ant.global_position
		var ok := m.clear_at(p + Vector3.UP * 0.6)
		var inside := ""
		for o in m.content.obstacles_near(p.x, p.z):
			var op: Vector3 = o["pos"]
			var d := Vector2(p.x - op.x, p.z - op.z).length()
			if d < float(o["radius"]) + 0.2 and p.y < op.y + 6.0:
				inside = "inside %s r %.1f d %.1f" % [o.get("kind", "?"), float(o["radius"]), d]
		print("[respawn-probe] spot %s -> %s moved %.1f clear %s %s" % [s, p, Vector2(p.x - s.x, p.z - s.z).length(), ok, inside])
		if not ok or inside != "":
			bad += 1
	print("[respawn-probe] bad %d of %d" % [bad, spots.size()])
	quit()
