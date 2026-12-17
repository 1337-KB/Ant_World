extends SceneTree
# A big beetle (the Keeper's size) walks across a hole narrower than its body: it must stay up at ground level,
# not drop into the hole and get stuck (crawler.gd footprint_height).

class TestBeetle extends Beetle:
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

var scene: Node3D
const HOLE := 1.6   # half-width of the hole
const DEPTH := 2.5

func box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.set_meta("ground", true)
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	body.add_child(cs)
	scene.add_child(body)
	body.position = center

# How deep in the earth a point is: a floor (top at y = 0) with a square hole, its own floor at -DEPTH.
func earth(p: Vector3) -> float:
	var in_hole := absf(p.x) < HOLE and absf(p.z) < HOLE
	var top := -DEPTH if in_hole else 0.0
	return top - p.y

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	scene = Node3D.new()
	root.add_child(scene)
	var w := 40.0
	box(Vector3(0, -DEPTH - 0.5, 0), Vector3(w, 1, w))   # the hole's floor
	var side := (w - HOLE * 2.0) * 0.5
	box(Vector3(HOLE + side * 0.5, -DEPTH * 0.5, 0), Vector3(side, DEPTH, w))
	box(Vector3(-HOLE - side * 0.5, -DEPTH * 0.5, 0), Vector3(side, DEPTH, w))
	box(Vector3(0, -DEPTH * 0.5, HOLE + side * 0.5), Vector3(HOLE * 2.0, DEPTH, side))
	box(Vector3(0, -DEPTH * 0.5, -HOLE - side * 0.5), Vector3(HOLE * 2.0, DEPTH, side))
	await physics_frame
	await physics_frame
	var b := TestBeetle.new()
	scene.add_child(b)
	b.ground_at = func(x: float, z: float) -> float: return -DEPTH if absf(x) < HOLE and absf(z) < HOLE else 0.0
	b.earth_at = earth
	b.make_boss("Keeper of the Stones", 2.6, 6.0, 1.8)
	b.global_position = Vector3(-9, 0, 0)
	b.forward = Vector3.RIGHT
	var lowest := 0.0
	for i in 400:
		await physics_frame
		b.walk_toward(Vector3(12, 0, 0), 4.0, 1.0 / 30.0)
		b.stick_to_ground(1.0 / 30.0)
		if absf(b.global_position.x) < HOLE:
			lowest = minf(lowest, b.global_position.y)
	var ok := b.global_position.x > 8.0 and lowest > -0.6
	print("[big-hole-test] reached x %.1f, lowest over the hole %.2f" % [b.global_position.x, lowest])
	print("[big-hole-test] ", "PASS" if ok else "FAIL")
	quit()
