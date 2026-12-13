extends SceneTree

class TestTerrain extends Terrain:
	var mound := false
	func near_mound(_x: float, _z: float, _margin: float) -> bool:
		return mound
	func cabin_near(_x: float, _z: float, _margin: float = 0.0) -> bool:
		return false
	func farm_near(_x: float, _z: float, _margin: float = 0.0) -> bool:
		return false
	func antlion_candidate(_key: Vector2i) -> Vector2:
		return Vector2.INF

func _initialize() -> void:
	var game := Main.new()
	var detached: Array[Node] = []
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null and not detached.has(value):
				detached.append(value)
	var terrain := TestTerrain.new()
	game.terrain = terrain
	game.content.setup(game)
	for x in range(-2, 3):
		for z in range(-2, 3):
			var key := Vector2i(x, z)
			game.stream.obstacles_by_region[key] = [
				{"pos": Vector3(x * 32.0 + 1.0, 0, z * 32.0 + 31.0), "radius": 4.0},
				{"pos": Vector3(x * 32.0 + 16.0, 0, z * 32.0 + 16.0), "radius": 2.0}]
	var ok := true
	for x in range(-72, 73, 4):
		for z in range(-72, 73, 4):
			for margin in [-3.0, 0.0, 1.5, 6.0]:
				var expected := false
				for obstacle: Dictionary in game.content.obstacles_near(x, z):
					var pos: Vector3 = obstacle["pos"]
					if Vector2(x - pos.x, z - pos.z).length() < float(obstacle["radius"]) + margin:
						expected = true
						break
				if game.content.near_obstacle(x, z, margin) != expected:
					ok = false
	terrain.mound = true
	ok = ok and game.content.near_obstacle(1000, 1000)
	for node in detached:
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()
	game.free()
	if ok:
		print("[obstacle-lookup-test] PASS")
	else:
		printerr("[obstacle-lookup-test] FAIL: Optimized lookup changed obstacle results.")
	quit(0 if ok else 1)
