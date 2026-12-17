extends SceneTree
# Boots the game headless and counts the trees round the start (the mixed forest) by kind and age
# (woodlands.gd FOREST_MIX): it should be a real mix, with young trees and a few dead snags among them.
var m: Main
func _initialize() -> void:
	await process_frame
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	m = scene.instantiate()
	get_root().add_child(m)
	while m.loading:
		await process_frame
	for i in 600:
		await process_frame
	var wood_kind := {}
	for key in Trees.cache:
		for v in Trees.cache[key]:
			wood_kind[v["wood"]] = str(key).left(str(key).length() - 8)
	var kinds := {}
	var young := 0
	var total := 0
	var here := m.ant.global_position
	for r in m.stream.region_nodes.values():
		for item in (r as Node).get_children():
			if not item is StaticBody3D:
				continue
			var b := item as StaticBody3D
			if Vector2(b.global_position.x - here.x, b.global_position.z - here.z).length() > 250.0:
				continue
			for ch in b.get_children():
				if ch is MeshInstance3D and wood_kind.has((ch as MeshInstance3D).mesh):
					var k: String = wood_kind[(ch as MeshInstance3D).mesh]
					kinds[k] = int(kinds.get(k, 0)) + 1
					total += 1
					if b.scale.x < 0.8:
						young += 1
					break
	print("[forest-mix] %d trees within 250 of the start: %s; young %d" % [total, kinds, young])
	quit()
