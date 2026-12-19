extends SceneTree

const Fixture := preload("res://tests/hunter_combat_test.gd")
const DT := 1.0 / 60.0

class Runner extends Fixture.MovementAnt:
	# Integrate on a flat test plane without needing a world or collision mesh.
	func move_when_ready(delta: float) -> void:
		position.x += velocity.x * delta

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var ant := Runner.new()
	root.add_child(ant)
	ant.build_model()
	var feel := SpeedFeel.new()
	feel.ant = ant
	feel.cam = Camera3D.new()
	root.add_child(feel.cam)
	var args := OS.get_cmdline_user_args()
	var capture := not args.is_empty() and DisplayServer.get_name() != "headless"
	var frames := PackedStringArray()
	if capture:
		setup_floor()
		feel.base_fov = 43
		feel.cam.fov = feel.base_fov
	var ok := true
	# Let the window receive focus before injecting the first key.
	for i in 3:
		await process_frame
	for side: float in [1.0, -1.0]:
		var key := KEY_D if side > 0.0 else KEY_A
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
		ant.attached = true
		ant.energy = 100.0
		ant.start_dash()
		ok = ok and ant.dash_side == side
		event = event.duplicate()
		event.pressed = false
		Input.parse_input_event(event)
		await process_frame
		var start := ant.position.x
		var drive: Dictionary = ant.model.legs[3 if side > 0 else 2]
		var catch_leg: Dictionary = ant.model.legs[2 if side > 0 else 3]
		var rest: Vector3 = drive.rest
		var planted := ant.model.to_global(rest)
		var extension := 0.0
		var reach := 0.0
		var last_speed := INF
		var lag := 0.0
		for frame in 68:
			ant.tick(DT)
			ant.update_model(DT)
			feel.cam.position = ant.position + Vector3(0.0, 1.6, 1.85)
			feel.cam.look_at(ant.position + Vector3.UP * 0.2)
			feel.speed = lerpf(feel.speed, absf(ant.velocity.x), 8.0 * DT)
			feel.fast = clampf((feel.speed - SpeedFeel.FAST_FROM) / (SpeedFeel.FAST_AT - SpeedFeel.FAST_FROM), 0.0, 1.0)
			feel.update_view(DT, ant.dash_time > 0.0, 0.0)
			lag = maxf(lag, -side * feel.cam.h_offset)
			var hip: Vector3 = ant.model.torso.transform * drive.hip
			extension = maxf(extension, hip.distance_to(drive.foot) - rest.distance_to(drive.hip))
			reach = maxf(reach, side * (catch_leg.foot.x - catch_leg.rest.x))
			if frame == 0:
				ok = ok and ant.model.to_global(drive.foot).distance_to(planted) < 0.01
			if frame >= 5:
				ok = ok and absf(ant.velocity.x) <= last_speed + 0.001
				last_speed = absf(ant.velocity.x)
			if capture and frame < 36:
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				image.convert(Image.FORMAT_RGB8)
				frames.append(Marshalls.raw_to_base64(image.save_jpg_to_buffer(0.94)))
		var distance := (ant.position.x - start) * side
		print("[side dash] distance=", distance, " extension=", extension, " catch=", reach, " camera=", lag)
		ok = ok and absf(distance - 4.23) < 0.04 and extension > 0.09 and reach > 0.09
		ok = ok and lag > 0.05 and absf(feel.cam.h_offset) < 0.001 and last_speed < 0.001
	if capture:
		var file := FileAccess.open(args[0], FileAccess.WRITE)
		file.store_string(JSON.stringify(frames))
		file.close()
	feel.cam.free()
	feel.free()
	ant.free()
	print("[side dash] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func setup_floor() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30,30)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("907a61")
	ground.material_override = mat
	root.add_child(ground)
	for i in range(-4, 13):
		var mark := MeshInstance3D.new()
		var strip := BoxMesh.new()
		strip.size = Vector3(0.012, 0.001, 0.16)
		mark.mesh = strip
		mark.position = Vector3(i * 0.5,0,0.85)
		root.add_child(mark)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, 30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 10
	sun.light_energy = 1.65
	root.add_child(sun)
	root.msaa_3d = Viewport.MSAA_2X
