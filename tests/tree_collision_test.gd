extends SceneTree

class FlatTerrain extends Terrain:
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 0.0

class TestContent extends Content:
	func new_plant_body(_x: float, _z: float, _burns: bool = true, _burn_r: float = 2.5) -> StaticBody3D:
		var body := StaticBody3D.new()
		body.collision_mask = 0
		body.set_meta("climbable", true)
		add_child(body)
		return body
	func fade_far(_mesh: MeshInstance3D) -> void:
		pass
	func add_obstacle(_obstacle: Dictionary) -> void:
		pass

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

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition and not failures.has(message):
		failures.append(message)

func test_root_climbing(kind: String, reference: StaticBody3D) -> void:
	var space := root.world_3d.direct_space_state
	var radius := 0.4 * Ant.BODY_SCALE
	var visible := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		reference.position + Vector3(40, radius, 0), reference.position + Vector3(0, radius, 0), 2))
	check(not visible.is_empty(), kind + " has no walkable root surface.")
	if visible.is_empty():
		return
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	floor_shape.shape = box
	floor_shape.position.y = -0.5
	floor_body.add_child(floor_shape)
	scene.add_child(floor_body)
	var ant := TestAnt.new()
	ant.position = (visible["position"] as Vector3) - reference.position + Vector3(2, -radius, 0)
	ant.basis = Basis.looking_at(Vector3.LEFT)
	scene.add_child(ant)
	await physics_frame
	var start := ant.position
	var highest := start.y
	var query := PhysicsShapeQueryParameters3D.new()
	var probe := SphereShape3D.new()
	probe.radius = radius * 0.65
	query.shape = probe
	query.collision_mask = 2
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	for i in 180:
		ant.tick(1.0 / 60.0)
		highest = maxf(highest, ant.position.y)
		if ant.position.y > 6.0:
			break
		query.transform.origin = reference.position + ant.position + ant.basis.y * radius
		check(space.intersect_shape(query, 1).is_empty(), kind + " walking or climbing puts the ant inside visible root bark.")
		await physics_frame
	event.pressed = false
	Input.parse_input_event(event)
	check(ant.position.distance_to(start) > 1.0, kind + " prevented the ant approaching the tree.")
	check(highest > 1.0, kind + " no longer lets the ant climb its roots.")
	ant.free()
	floor_body.free()

func test_variant(kind: String, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var variant := Trees.make_variant(kind, rng, Color.WHITE)
	var variants: Array = []
	variants.resize(Trees.VARIANTS[kind])
	variants.fill(variant)
	Trees.cache[kind + Color.WHITE.to_html()] = variants
	var content := TestContent.new()
	content.terrain = FlatTerrain.new()
	scene.add_child(content)
	var body := Trees.place(content, 0, 0, rng, kind)
	body.rotation.y = 0.63
	var reference := StaticBody3D.new()
	reference.collision_layer = 2
	var collision := CollisionShape3D.new()
	var mesh: ArrayMesh = variant["wood"]
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	collision.shape = shape
	reference.add_child(collision)
	scene.add_child(reference)
	reference.position = Vector3(100, 0, 0)
	reference.rotation = body.rotation
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	var worst_gap := 0.0
	var checked := 0
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.4 * Ant.BODY_SCALE
	query.shape = sphere
	# Spruce's fine drooping twigs are intentionally non-solid; probe inside their tips.
	var reach := float(variant["trunk_r"]) * 3.0 if kind == "spruce" else 40.0
	for y: float in [0.25, 0.75, 1.5, 2.5]:
		for i in 16:
			var angle := TAU * float(i) / 16.0
			var direction := Vector3(cos(angle), 0, sin(angle))
			var from := direction * reach + Vector3.UP * y
			var to := Vector3.UP * y
			query.motion = to - from
			query.transform.origin = from
			query.collision_mask = 1
			var actual := space.cast_motion(query)
			query.transform.origin = from + reference.position
			query.collision_mask = 2
			var visible := space.cast_motion(query)
			if visible[0] >= 1.0:
				continue
			checked += 1
			check(actual[0] < 1.0, kind + " has visible wood with no collision at its base.")
			var gap := (actual[0] - visible[0]) * query.motion.length()
			worst_gap = maxf(worst_gap, gap)
			check(gap <= 0.08, kind + " allows the ant inside its visible trunk or root.")
			check(gap >= -0.3, kind + " collision holds the ant too far outside the bark.")
	check(checked >= 48, kind + " did not exercise enough trunk and root surfaces.")
	print("[tree-collision-test] %s seed=%d maximum inward gap=%.3f" % [kind, seed_value, worst_gap])
	if seed_value == 1234:
		await test_root_climbing(kind, reference)
	content.queue_free()
	reference.queue_free()
	await physics_frame

func run() -> void:
	scene = Node3D.new()
	root.add_child(scene)
	for seed_value in [1234, 777]:
		for kind in ["oak", "redwood", "cypress", "spruce"]:
			await test_variant(kind, seed_value)
	Trees.cache.clear()
	scene.free()
	if failures.is_empty():
		print("[tree-collision-test] PASS")
	else:
		for failure in failures:
			printerr("[tree-collision-test] FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)
