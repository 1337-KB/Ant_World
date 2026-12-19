extends "res://tests/centipede_model_test.gd"

# Optional motion review. Run with a graphics driver and -- <output.html>.
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		quit()
		return
	var scene := Node3D.new()
	root.add_child(scene)
	var runner := TestCentipede.new()
	scene.add_child(runner)
	runner.moving = true
	runner.state = Centipede.State.CHASE
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100, 100)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("777266")
	floor_mesh.material_override = mat
	scene.add_child(floor_mesh)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 38
	sun.light_energy = 1.6
	scene.add_child(sun)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 9.6
	root.msaa_3d = Viewport.MSAA_2X
	var frames := PackedStringArray()
	for frame in 360:
		runner.rotation.y = sin(frame / 38.0) * 1.15
		runner.forward = -runner.basis.z
		runner.position += runner.forward * 0.078
		runner.update_trail()
		runner.animate(1.0 / 60.0)
		if frame < 120 or frame % 2 != 0:
			continue
		var centre: Vector3 = (runner.position + runner.segs[-1]["node"].global_position) * 0.5
		camera.position = centre + Vector3(10, 18, -2)
		camera.look_at(centre)
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		frames.append(Marshalls.raw_to_base64(image.save_jpg_to_buffer(0.9)))
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string("""<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1"><title>Centipede in motion</title>
<style>body{background:#171813;color:#f9f4df;font:16px system-ui;margin:4vh auto;width:min(96vw,900px)}img{width:100%;border-radius:12px}footer{display:flex;gap:16px;align-items:center;margin-top:12px}input{flex:1;accent-color:#efad53}button{background:#efad53;border:0;border-radius:8px;padding:10px;width:90px;font-weight:bold}</style>
<h2>Centipede in motion</h2><img id="view" alt="Centipede turning in Godot"><footer><button id="play">Pause</button><input type="range" min="0" max="119" value="0" id="seek" aria-label="Frame"><span>30 fps</span></footer>
<script>const frames=""" + JSON.stringify(frames) + """
.map(data=>{const img=new Image();img.src='data:image/jpeg;base64,'+data;return img});
let playing=true,i=0,last=0;
function show(){view.src=frames[i].src;seek.value=i}
function toggle(){playing=!playing;play.textContent=playing?'Pause':'Play'}
play.onclick=toggle;seek.oninput=()=>{if(playing)toggle();i=Number(seek.value);show()};
function loop(now){if(playing && now-last>=1000/30){last=now-(now-last)%(1000/30);show();i=(i+1)%frames.length} requestAnimationFrame(loop)}
show();requestAnimationFrame(loop)</script>""")
	file.close()
	scene.free()
	print("[centipede-motion] ", frames.size(), " frames")
	quit()
