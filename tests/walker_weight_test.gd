extends SceneTree
# The weight on a walker's body (ground_pose.gd): it rocks when it stops, swings out in a turn, jerks away from a blow,
# squashes when it lands, and always settles back. Nothing runs away (no growing wobble).

class TScorp extends Scorpion:
	func _process(_d: float) -> void: pass
	func _physics_process(_d: float) -> void: pass

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var body := StaticBody3D.new()
	body.set_meta("ground", true)
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(200, 1, 200)
	cs.shape = b
	body.add_child(cs)
	scene.add_child(body)
	body.position = Vector3(0, -0.5, 0)
	await physics_frame
	await physics_frame
	var c := TScorp.new()
	scene.add_child(c)
	c.ground_at = func(_x: float, _z: float) -> float: return 0.0
	c.earth_at = func(p: Vector3) -> float: return -p.y - 1.0
	c.global_position = Vector3(-30, 0, 0)
	c.forward = Vector3.RIGHT
	var gp: GroundPose = c.pose
	var r := {"stop": 0.0, "turn": 0.0, "hit": 0.0, "land": 0.0, "max": 0.0}
	var dt := 1.0 / 30.0
	for i in 300:
		await physics_frame
		if i < 60:
			c.walk_toward(Vector3(50, 0, 0), 4.0, dt)
		elif i >= 90 and i < 140:
			c.walk_toward(c.global_position + Vector3(0, 0, -10), 4.0, dt)
		if i == 170:
			c.global_position.y = 2.0
			c.fall_speed = 12.0
		if i == 220:
			c.react_to_hit(10.0)
		c.stick_to_ground(dt)
		var p := absf(gp.pitch.x)
		var ro := absf(gp.roll.x)
		var sq := absf(gp.squash.x)
		r["max"] = maxf(r["max"], maxf(p, maxf(ro, sq)))
		if i >= 60 and i < 80:
			r["stop"] = maxf(r["stop"], p)
		if i >= 95 and i < 140:
			r["turn"] = maxf(r["turn"], ro)
		if i >= 170 and i < 200:
			r["land"] = maxf(r["land"], sq)
		if i >= 220 and i < 240:
			r["hit"] = maxf(r["hit"], maxf(p, ro))
	var settled := absf(gp.pitch.x) < 0.01 and absf(gp.roll.x) < 0.01 and absf(gp.squash.x) < 0.01
	print("[walker-weight] stop %.3f turn %.3f land %.3f hit %.3f max %.3f settled %s" % [r["stop"], r["turn"], r["land"], r["hit"], r["max"], settled])
	var ok: bool = r["stop"] > 0.02 and r["turn"] > 0.02 and r["land"] > 0.05 and r["hit"] > 0.02 and r["max"] < 0.4 and settled
	print("[walker-weight] ", "PASS" if ok else "FAIL")
	quit()
