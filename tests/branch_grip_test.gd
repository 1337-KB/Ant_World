extends SceneTree

class Walker extends Ant:
	func _process(_delta: float) -> void:
		pass

func _initialize() -> void:
	run.call_deferred()

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func run() -> void:
	var branch := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var limb := CapsuleShape3D.new()
	limb.radius = 0.3
	limb.height = 6.0
	shape.shape = limb
	shape.rotation.z = PI / 2
	branch.add_child(shape)
	root.add_child(branch)
	var ant := Walker.new()
	ant.position.y = limb.radius
	root.add_child(ant)
	for i in 4:
		await physics_frame
	key(KEY_W, true)
	var underside := false
	for i in 60:
		if i == 25:
			key(KEY_SHIFT, true)
		await physics_frame
		var center := ant.position + ant.basis.y * 0.4 * Ant.BODY_SCALE
		if not ant.attached or absf(center.length() - 0.56) > 0.08:
			printerr("Lost grip at ", i, " center ", center, " up ", ant.basis.y)
			quit(1)
			return
		if ant.basis.y.y < -0.9:
			underside = true
			if i > 35:
				break
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	for i in 15:
		await physics_frame
	if not underside or not ant.attached or ant.basis.y.y > -0.4:
		printerr("Failed underside hold ", ant.position, ant.basis.y)
		quit(1)
		return
	key(KEY_SPACE, true)
	for i in 10:
		await physics_frame
		if ant.detach_timer > 0:
			break
	key(KEY_SPACE, false)
	await physics_frame
	if ant.attached or ant.velocity.y >= 0:
		printerr("Failed underside jump")
		quit(1)
		return
	print("[branch-grip] PASS")
	quit()
