extends SceneTree

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func _unhandled_input(_event: InputEvent) -> void:
		pass

class FlatTerrain extends Terrain:
	var biome := Main.FOREST
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 0.0
	func biome_at(_x: float, _z: float) -> int:
		return biome
	func near_pool(_x: float, _z: float, _factor: float = 1.3) -> bool:
		return false

class TestStreaming extends Streaming:
	var fixture: Node3D
	func region_node(_key: Vector2i) -> Node3D:
		return fixture

class TestContent extends Content:
	func region_spot(_job: Dictionary, _margin: float) -> Vector2:
		return Vector2(80, 80)
	func inland(_x: float, _z: float, _wet_ok := false) -> bool:
		return true
	func near_obstacle(_x: float, _z: float, _margin: float = 1.5) -> bool:
		return false
	func add_obstacle(_obstacle: Dictionary) -> void:
		pass
	func fade_far(_mesh: MeshInstance3D) -> void:
		pass
	func add_flora_instance(_buckets: Dictionary, _id: int, _x: float, _z: float, _rng: RandomNumberGenerator, _force: bool = false) -> void:
		pass
	func new_plant_body(x: float, z: float, _burns: bool = true, _burn_r: float = 2.5) -> StaticBody3D:
		var body := StaticBody3D.new()
		body.collision_mask = 0
		m.stream.region_node(Vector2i.ZERO).add_child(body)
		body.position = Vector3(x, 0, z)
		return body

class TestAnt extends Ant:
	func _ready() -> void:
		var collision := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.4 * BODY_SCALE
		collision.shape = sphere
		collision.position.y = sphere.radius
		add_child(collision)
		camera = Camera3D.new()
		add_child(camera)
	func _physics_process(_delta: float) -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func tick(delta: float) -> void:
		super._physics_process(delta)
	func collect_nearby() -> void:
		pass

var failures: Array[String] = []
var scene: Node3D
var game: TestMain
var content: TestContent
var stream: TestStreaming
const OFFSET := Vector3(1000, 0, 0)

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func compare_surfaces(label: String, body: StaticBody3D, meshes: Array[MeshInstance3D]) -> void:
	check(not meshes.is_empty(), label + " has no reference geometry.")
	if meshes.is_empty():
		return
	var reference := StaticBody3D.new()
	reference.collision_layer = 2
	reference.collision_mask = 0
	scene.add_child(reference)
	reference.global_transform = body.global_transform
	reference.position += OFFSET
	var bounds := meshes[0].transform * meshes[0].mesh.get_aabb()
	for mi in meshes:
		bounds = bounds.merge(mi.transform * mi.mesh.get_aabb())
		var collision := CollisionShape3D.new()
		var source_mesh: Mesh = mi.mesh
		if body is Placeable and body.type == "nest_chamber":
			var shell := Flora.Builder.new()
			NestChamber.build(shell, true)
			source_mesh = shell.build()
		var shape := source_mesh.create_trimesh_shape()
		shape.backface_collision = true
		collision.shape = shape
		collision.transform = mi.transform
		reference.add_child(collision)
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.4 * Ant.BODY_SCALE
	query.shape = sphere
	var excluded: Array[RID] = []
	for other in stream.fixture.get_children():
		if other is CollisionObject3D and other != body:
			excluded.append(other.get_rid())
	query.exclude = excluded
	var worst_inward := 0.0
	var worst_outward := 0.0
	var hits := 0
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for i in 5:
			for j in 5:
				var from := bounds.position
				from[u] += bounds.size[u] * (float(i) + 0.5) / 5.0
				from[v] += bounds.size[v] * (float(j) + 0.5) / 5.0
				from[axis] -= 2.0
				var to := from
				to[axis] = bounds.end[axis] + 2.0
				for reverse in [false, true]:
					var a: Vector3 = to if reverse else from
					var b: Vector3 = from if reverse else to
					query.motion = body.global_basis * (b - a)
					query.transform.origin = body.to_global(a)
					query.collision_mask = 1
					var actual := space.cast_motion(query)
					query.transform.origin += OFFSET
					query.collision_mask = 2
					var visible := space.cast_motion(query)
					if visible[0] < 1.0:
						hits += 1
					var gap := (actual[0] - visible[0]) * query.motion.length()
					worst_inward = maxf(worst_inward, gap)
					worst_outward = maxf(worst_outward, -gap)
	check(hits >= 12, label + " did not exercise enough visible surfaces.")
	check(worst_inward <= 0.08, label + " allows the ant inside visible solid geometry.")
	check(worst_outward <= 0.08, label + " blocks visible empty space or holds the ant off its surface.")
	print("[scenery-collision-test] %s: %d surfaces, inward=%.3f outward=%.3f" % [label, hits, worst_inward, worst_outward])
	reference.free()

func visible_meshes(body: Node3D, limit: int) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for child in body.get_children():
		if child is MeshInstance3D:
			result.append(child)
			if result.size() == limit:
				break
	return result

func test_fixture(label: String, mesh_limit: int) -> void:
	for child in stream.fixture.get_children():
		if child is StaticBody3D:
			await compare_surfaces(label, child, visible_meshes(child, mesh_limit))
	for child in stream.fixture.get_children():
		child.free()

func test_forest_only_logs() -> void:
	var terrain := content.terrain as FlatTerrain
	var lake_seed := -1
	var rng := RandomNumberGenerator.new()
	for candidate in 128:
		rng.seed = candidate
		rng.randf()
		if rng.randf() < 0.12:
			lake_seed = candidate
			break
	check(lake_seed >= 0, "Could not exercise sunken-log placement.")
	for biome in Main.BIOME_NAMES.size():
		terrain.biome = biome
		var selected_logs := 0
		for i in 201:
			if Flora.pick_landmark(biome, float(i) / 200.0) == 0:
				selected_logs += 1
		check((selected_logs > 0) == (biome == Main.FOREST), "Fallen-log landmarks must be exclusive to forests: " + Main.BIOME_NAMES[biome])
		rng.seed = lake_seed
		LakeBed.build(stream.fixture, Vector3.ZERO,
			func() -> Vector2: return Vector2(80, 80),
			func(_x: float, _z: float) -> float: return 0.0,
			func(_x: float, _z: float) -> float: return 0.5,
			3.0, rng, 1, [0.0, 0.0, 1.0, 0.0, 0.0, 0.0], content.forest_log_allowed)
		check(stream.fixture.get_child_count() == 1, "The lake-bed fixture produced no wood.")
		for child in stream.fixture.get_children():
			if child is MeshInstance3D:
				check((child.mesh.get_aabb().end.y > 0.5) == (biome == Main.FOREST),
					"Lake-bed logs must be forest-only, with branches elsewhere: " + Main.BIOME_NAMES[biome])
			child.free()
		if biome == Main.FOREST:
			continue
		WoodlandLandmarks.fallen_log(content, {}, 80, 80, rng, 15.0, 1.0, Color.BROWN, "fallen")
		WildFeatures.fallen_trunk(content, {}, 80, 80, rng)
		check(stream.fixture.get_child_count() == 0, "A non-forest biome spawned a fallen trunk: " + Main.BIOME_NAMES[biome])
		check(not WildFeatures.KINDS[biome].has("trunk"), "A non-forest feature table contains fallen trunks: " + Main.BIOME_NAMES[biome])
		for child in stream.fixture.get_children():
			child.free()
	terrain.biome = Main.FOREST
	rng.seed = 1234
	WildFeatures.fallen_trunk(content, {"flora": {}}, 80, 80, rng)
	check(stream.fixture.get_child_count() > 0, "Forest fallen-trunk features must still spawn.")
	await test_fixture("wild fallen trunk", 1)

func walk_doorway(placed: Placeable, from: Vector3, to: Vector3) -> void:
	var ant := TestAnt.new()
	scene.add_child(ant)
	ant.position = placed.to_global(from)
	var direction := (to - from).normalized()
	ant.basis = placed.global_basis * Basis.looking_at(direction)
	await physics_frame
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	for i in 120:
		ant.tick(1.0 / 60.0)
		var local_position := placed.to_local(ant.position)
		check(local_position.y < from.y + 0.3 and local_position.y > from.y - 0.1, "The nest entrance makes the ant fall or climb an invisible wall.")
		if (local_position - to).dot(direction) >= 0.0:
			break
		await physics_frame
	event.pressed = false
	Input.parse_input_event(event)
	check((placed.to_local(ant.position) - to).dot(direction) >= 0.0, "The ant cannot enter or leave the nest doorway.")
	ant.free()

func test_nest_doorway(placed: Placeable) -> void:
	var floor_body := StaticBody3D.new()
	scene.add_child(floor_body)
	floor_body.global_transform = placed.global_transform
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 0.5, 6)
	collision.shape = box
	collision.position.y = -0.95
	floor_body.add_child(collision)
	await physics_frame
	await walk_doorway(placed, Vector3(0, -0.68, 2), Vector3(0, -0.68, -0.25))
	await walk_doorway(placed, Vector3(0, -0.68, -0.25), Vector3(0, -0.68, 2))
	floor_body.free()

func top_contact(body: StaticBody3D) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.4 * Ant.BODY_SCALE
	query.shape = sphere
	query.transform.origin = body.to_global(Vector3(0, 3, 0))
	query.motion = body.global_basis * Vector3(0, -6, 0)
	query.collision_mask = 1
	return root.world_3d.direct_space_state.cast_motion(query)[0]

func test_container_fill(placed: Placeable) -> void:
	var previous := top_contact(placed)
	if placed.type == "barrel":
		placed.stock = {"water": placed.cap("water")}
		placed.update_fill()
		await physics_frame
		await physics_frame
		check(absf(top_contact(placed) - previous) < 0.005, "Barrel water became an invisible solid lid.")
		return
	for fill: float in [1.0, 0.4, 0.0]:
		placed.stock = {"sugar": fill * placed.cap("sugar")}
		placed.update_fill()
		await physics_frame
		await physics_frame
		var meshes := visible_meshes(placed, 2)
		if fill > 0.0:
			meshes.append(placed.look["heap"])
		await compare_surfaces("box fill %.1f" % fill, placed, meshes)
		var contact := top_contact(placed)
		check(contact < previous - 0.01 if fill == 1.0 else contact > previous + 0.01, "The crate's collision did not follow its changing resource heap.")
		previous = contact

func run() -> void:
	scene = Node3D.new()
	root.add_child(scene)
	game = TestMain.new()
	scene.add_child(game)
	stream = TestStreaming.new()
	game.stream = stream
	stream.fixture = Node3D.new()
	scene.add_child(stream.fixture)
	content = TestContent.new()
	content.m = game
	content.terrain = FlatTerrain.new()
	scene.add_child(content)
	await test_forest_only_logs()
	var rng := RandomNumberGenerator.new()
	for kind in 3:
		var seed_value := -1
		for candidate in 2000:
			rng.seed = candidate
			if rng.randf() <= Main.LANDMARK_CHANCE and Flora.pick_landmark(Main.FOREST, rng.randf()) == kind:
				seed_value = candidate
				break
		check(seed_value >= 0, "Could not exercise common landmark " + str(kind))
		if seed_value < 0:
			continue
		rng.seed = seed_value
		content.region_landmark({"rng": rng})
		await test_fixture(["fallen log", "stump", "bottle cap", "acorn"][kind], 1)
	for kind in ["maple", "redwood"]:
		rng.seed = 1234
		WoodlandLandmarks.fallen_log(content, {"flora": {}}, 80, 80, rng, 26.0 if kind == "maple" else 60.0, 2.0 if kind == "maple" else 4.5, Color.SADDLE_BROWN, kind)
		await test_fixture("fallen " + kind, 2 if kind == "redwood" else 1)
	RareFinds.place_log(content, 80, 80, 0.73)
	await physics_frame
	await physics_frame
	var hollow := stream.fixture.get_child(0) as StaticBody3D
	var passage := PhysicsShapeQueryParameters3D.new()
	var ant_shape := SphereShape3D.new()
	ant_shape.radius = 0.4 * Ant.BODY_SCALE
	passage.shape = ant_shape
	passage.transform.origin = hollow.to_global(Vector3(-20, RareFinds.LOG_RO * 0.8, 0))
	passage.motion = hollow.global_basis * Vector3(40, 0, 0)
	passage.collision_mask = 1
	check(root.world_3d.direct_space_state.cast_motion(passage)[0] == 1.0, "The remodeled hollow log blocks its passage.")
	await test_fixture("hollow forest log", 1)
	rng.seed = 1234
	WoodlandLandmarks.cones(content, 80, 80, rng)
	await test_fixture("spruce cone", 1)
	rng.seed = 1234
	content.add_cactus(80, 80, rng)
	await test_fixture("cactus", 1)
	CornField.build_scarecrow(content, stream.fixture, {"x": 80.0, "z": 80.0})
	await test_fixture("scarecrow", 1)
	for kind in ["nest_chamber", "barrel", "box"]:
		var placed := Placeable.new()
		placed.type = kind
		placed.position = Vector3(80, 0, 80)
		placed.rotation.y = 0.73
		stream.fixture.add_child(placed)
		placed.set_process(false)
		placed.set_physics_process(false)
		await physics_frame
		await physics_frame
		if kind == "nest_chamber":
			await test_nest_doorway(placed)
		else:
			await test_container_fill(placed)
		await test_fixture(kind, 1 if kind == "nest_chamber" else 2)
	for property in game.get_property_list():
		var value: Variant = game.get(property["name"])
		if value is Node and value.get_parent() == null:
			value.free()
	scene.free()
	if failures.is_empty():
		print("[scenery-collision-test] PASS")
	else:
		for failure in failures:
			printerr("[scenery-collision-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
