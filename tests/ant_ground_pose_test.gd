extends SceneTree
# Your ant's body over uneven ground (ant.gd ground_pose): with its front feet on a step it pitches up, with its right
# feet on a ledge it rolls, and on level ground it sits level.
class TestAnt extends Ant:
	func _ready() -> void:
		model = AntModel.new()
		model.scale = Vector3.ONE * 0.5
		add_child(model)
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

var scene: Node3D
func box(center: Vector3, sz: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	cs.shape = b
	body.add_child(cs)
	scene.add_child(body)
	body.position = center
	return body

func _initialize() -> void:
	run.call_deferred()

func pose(ant: TestAnt) -> Vector3:
	for i in 60:
		ant.ground_pose(1.0 / 30.0)
	return ant.pose_turn

func run() -> void:
	scene = Node3D.new()
	root.add_child(scene)
	box(Vector3(0, -0.5, 0), Vector3(20, 1, 20))
	var step := box(Vector3(0, 0.1, -1.5), Vector3(4, 0.2, 2))   # under the front feet only (they reach to -0.5)
	var ant := TestAnt.new()
	scene.add_child(ant)
	ant.attached = true
	await physics_frame
	await physics_frame
	ant.global_position = Vector3(0, 0, -0.1)
	var front := pose(ant)
	step.position = Vector3(2.16, 0.1, 0)   # now under the right feet only
	await physics_frame
	await physics_frame
	ant.global_position = Vector3(0, 0, 0)
	var right := pose(ant)
	step.position = Vector3(0, 0.1, 50)
	await physics_frame
	await physics_frame
	var level := pose(ant)
	print("[ant-pose] front on step %s   right on ledge %s   level %s" % [front, right, level])
	var ok := front.x > 0.12 and absf(front.z) < 0.05 and right.z > 0.12 and absf(right.x) < 0.05 and level.length() < 0.01
	print("[ant-pose] ", "PASS" if ok else "FAIL")
	quit()
