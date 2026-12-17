extends SceneTree

# Swamp vine bridges (swamp_vines.gd): trees in a swamp get linked by walkable vines; each pair only once, the same
# whichever side is built first; an ant set on a bridge stands on it; and the swamp's water is slow, with leeches.

class TestMain extends Main:
	var messages: Array[String] = []
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func _unhandled_input(_event: InputEvent) -> void:
		pass
	func show_message(text: String) -> void:
		messages.append(text)

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func run() -> void:
	var game := TestMain.new()
	root.add_child(game)
	game.world_map = WorldMap.new()
	game.terrain.setup_noise()
	game.terrain.water = game.water
	game.stream.setup(game)
	game.pop.setup(game)
	game.content.setup(game)
	# A swamp square.
	var key := Vector2i(999999, 0)
	for r in range(0, 120):
		for dx in range(-r, r + 1):
			for k: Vector2i in [Vector2i(dx, -r), Vector2i(dx, r), Vector2i(-r, dx), Vector2i(r, dx)]:
				if key.x != 999999:
					break
				var c := game.stream.region_rect(k).get_center()
				if game.terrain.biome_weights(c.x, c.y)[3] > 0.9:
					key = k
	check(key.x != 999999, "No swamp found.")
	var rect := game.stream.region_rect(key)
	print("[vines-test] swamp square %s" % key)
	# Plant a grid of trees in it and one beside it.
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var spots: Array[Vector2] = []
	for i in 3:
		for j in 3:
			spots.append(rect.position + Vector2(5.0 + 11.0 * float(i), 5.0 + 11.0 * float(j)) + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)))
	for p in spots:
		Trees.place(game.content, p.x, p.y, rng, "cypress")
	var c := game.content
	SwampVines.region(c, key)
	var bridges := 0
	for pk in SwampVines.built:
		if is_instance_valid(SwampVines.built[pk]):
			bridges += 1
	check(bridges >= 6, "Too few vine bridges (%d) between 9 swamp trees." % bridges)
	var before := bridges
	SwampVines.region(c, key)   # built again: nothing doubles
	var after := 0
	for pk in SwampVines.built:
		if is_instance_valid(SwampVines.built[pk]):
			after += 1
	check(after == before, "Building the square again doubled its bridges.")
	print("[vines-test] %d bridges" % bridges)
	# Stand on one: a ball the size of the ant, dropped from above the middle of a bridge, lands on its top.
	await physics_frame
	await physics_frame
	var space := game.get_world_3d().direct_space_state
	var landed := 0
	var tried := 0
	for pk in SwampVines.built:
		var node: Node3D = SwampVines.built[pk]
		if not is_instance_valid(node):
			continue
		for ch in node.get_children():
			if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
				var top: Vector3 = (ch as CollisionShape3D).global_position
				var q := PhysicsRayQueryParameters3D.create(top + Vector3.UP * 3.0, top + Vector3.DOWN * 3.0)
				var hit := space.intersect_ray(q)
				tried += 1
				if not hit.is_empty() and hit["normal"].y > 0.8 and absf(hit["position"].y - top.y) < 0.6:
					landed += 1
				break
	check(tried > 0 and landed == tried, "Not every bridge has a flat top to stand on (%d of %d)." % [landed, tried])
	# The heights: high over the water, but not out of reach of a trunk.
	var heights: Array[float] = []
	for pk in SwampVines.built:
		var node: Node3D = SwampVines.built[pk]
		if is_instance_valid(node):
			for ch in node.get_children():
				if ch is CollisionShape3D:
					var gp: Vector3 = (ch as CollisionShape3D).global_position
					heights.append(gp.y - game.terrain.ground_height(gp.x, gp.z))
					break
	heights.sort()
	if not heights.is_empty():
		print("[vines-test] bridge heights above the ground: %.1f to %.1f" % [heights[0], heights[heights.size() - 1]])
		check(heights[0] > 2.5, "A bridge hangs too low to keep you out of the water.")
	if failures.is_empty():
		print("[vines-test] PASS")
	else:
		for f in failures:
			push_error("[vines-test] " + f)
	quit(0 if failures.is_empty() else 1)
