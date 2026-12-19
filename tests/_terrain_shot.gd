extends SceneTree
# Renders a patch of real generated terrain (no creatures or plants) to look at the ground's texture.
# Args: biome index, tag, [cam height]
class TestMain extends Main:
	func _ready() -> void: pass
	func _process(_d: float) -> void: pass
	func _physics_process(_d: float) -> void: pass
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var args := OS.get_cmdline_user_args()
	var biome := int(args[0])
	var tag: String = args[1]
	var m := TestMain.new()
	root.add_child(m)
	m.world = World.new()
	var t := Terrain.new()
	m.terrain = t
	t.setup_noise()
	t.world = m.world
	var rng := RandomNumberGenerator.new()
	rng.seed = int(args[2]) if args.size() > 2 else 3
	var spot := Vector2.ZERO
	for i in 60000:
		var p := Vector2(rng.randf_range(-9000, 9000), rng.randf_range(-9000, 9000))
		var w := t.biome_weights(p.x, p.y)
		if w[biome] > 0.97 and (t.streams == null or not t.streams.near(p.x, p.y, 60.0)) and not t.near_pool(p.x, p.y, 3.0):
			spot = p
			break
	print("spot ", spot)
	var c0 := Vector2i(floori(spot.x / 16.0), floori(spot.y / 16.0))
	var cols: Array = []
	for dx in range(-3, 4):
		for dz in range(-6, 2):
			var col := c0 + Vector2i(dx, dz)
			cols.append(col)
			var cache := t.gen_column_cache(col)
			var from_cy := t.shallow_layer(col, cache)
			for cy in range(from_cy, Main.HEIGHT_CHUNKS):
				var cpos := Vector3i(col.x, cy, col.y)
				var prep := t.prepare_chunk(cpos, cache)
				if prep.is_empty():
					continue
				t.commit_chunk(cpos, t.compute_chunk(prep, cache))
	var mat := ShaderMaterial.new()
	TerrainLook.setup(mat)
	for col: Vector2i in cols:
		for cy in range(Main.CY_MIN, Main.HEIGHT_CHUNKS):
			var cp := Vector3i(col.x, cy, col.y)
			if m.world.get_chunk(cp) == null:
				continue
			var mesh := SurfaceMesher.build(m.world, cp)
			if mesh == null:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			mi.position = Vector3(cp * 16)
			root.add_child(mi)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.9, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.5
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.74, 0.79, 0.84)
	env.environment.ambient_light_energy = 0.42
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.tonemap_white = 6.0
	env.environment.adjustment_enabled = true
	env.environment.adjustment_saturation = 0.95
	env.environment.adjustment_contrast = 1.08
	env.environment.ssao_enabled = true
	env.environment.ssao_radius = 2.0
	var psky := ProceduralSkyMaterial.new()
	psky.sky_top_color = Color(0.30, 0.50, 0.85)
	psky.sky_horizon_color = Color(0.65, 0.78, 0.92)
	sky.sky_material = psky
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	var gx := spot.x + 8.0
	var gz := spot.y + 20.0
	var gh := t.ground_height(gx, gz)
	cam.position = Vector3(gx, gh + 2.2, gz)
	var look := Vector3(gx, t.ground_height(gx, gz - 20.0) + 0.5, gz - 20.0)
	cam.look_at(look)
	cam.far = 400.0
	for i in 8:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/terr_%s.png" % tag)
	cam.position = Vector3(gx, gh + 0.6, gz)
	cam.look_at(Vector3(gx + 1.0, t.ground_height(gx + 1.0, gz - 4.0), gz - 4.0))
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/terr_%s_close.png" % tag)
	quit()
