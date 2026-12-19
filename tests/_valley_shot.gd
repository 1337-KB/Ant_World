extends SceneTree
# A preview of the "Autumn valley" woods: the same choices as woodlands.gd valley_tree, on flat ground, seen from
# a meadow. (Trees only: no terrain, no content.)
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var t := Terrain.new()
	t.setup_noise()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# Find a spot in an open meadow with woods ahead.
	var spot := Vector2.ZERO
	for i in 20000:
		var p := Vector2(rng.randf_range(-6000, 6000), rng.randf_range(-6000, 6000))
		if t.char_a.get_noise_2d(p.x * 4.0 + 300.0, p.y * 4.0 - 900.0) > 0.45 and t.char_a.get_noise_2d(p.x * 4.0 + 300.0, (p.y - 90.0) * 4.0 - 900.0) < 0.1:
			spot = p
			break
	var cache := {}
	var vrng := RandomNumberGenerator.new()
	var scene := Node3D.new()
	root.add_child(scene)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.48, 0.1)
	pm.material = gm
	g.mesh = pm
	scene.add_child(g)
	var placed := 0
	var lone := 0
	var kinds := {}
	for gx in range(-140, 141, 7):
		for gz in range(-260, 20, 7):
			var x := spot.x + gx + rng.randf_range(-3, 3)
			var z := spot.y + gz + rng.randf_range(-3, 3)
			var meadow := t.char_a.get_noise_2d(x * 4.0 + 300.0, z * 4.0 - 900.0)
			var kind := ""
			var age := rng.randf_range(0.45, 0.7) if rng.randf() < 0.2 else rng.randf_range(0.9, 1.1)
			if meadow > Woodlands.VALLEY_MEADOW:
				if meadow < Woodlands.VALLEY_MEADOW + 0.06 and rng.randf() < 0.3:
					pass
				elif rng.randf() < Woodlands.LONE_TREE * 3.0 and meadow > Woodlands.VALLEY_MEADOW + 0.12 and lone < 1 and gz > -60:
					kind = "maple_red"
					lone += 1
				else:
					continue
			if kind == "":
				var clump := t.stand_noise.get_noise_2d(x * 1.5 - 400.0, z * 1.5 + 250.0)
				var r := rng.randf()
				if clump > Woodlands.VALLEY_CLUMP:
					kind = "larch" if r < 0.55 else ("maple" if r < 0.88 else ("birch" if r < 0.95 else "spruce"))
				else:
					kind = "spruce" if r < 0.82 else ("larch" if r < 0.95 else "dead")
			kinds[kind] = int(kinds.get(kind, 0)) + 1
			var list: Array = cache.get(kind, [])
			var v: Dictionary
			if list.size() < 3:
				vrng.seed = list.size() * 31 + kind.hash()
				v = Trees.make_variant(kind, vrng, Color.WHITE)
				list.append(v)
				cache[kind] = list
			else:
				v = list[rng.randi() % list.size()]
			var body := Node3D.new()
			body.position = Vector3(gx, 0, gz)
			body.rotation.y = rng.randf() * TAU
			body.scale = Vector3.ONE * age
			var wood := MeshInstance3D.new()
			wood.mesh = v["wood"]
			wood.material_override = OakTree.bark_material()
			body.add_child(wood)
			if v["leaves"] != null:
				var leaves := MeshInstance3D.new()
				leaves.mesh = v["leaves"]
				leaves.material_override = v["leaf_mat"]
				body.add_child(leaves)
			scene.add_child(body)
			placed += 1
	print("trees ", placed, " ", kinds)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.55, 0.5, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 250.0
	scene.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.30, 0.50, 0.85)
	ps.sky_horizon_color = Color(0.65, 0.78, 0.92)
	sky.sky_material = ps
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.74, 0.79, 0.84)
	env.environment.ambient_light_energy = 0.42
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.tonemap_white = 6.0
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color(0.7, 0.8, 0.9)
	env.environment.fog_density = 0.0011
	scene.add_child(env)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.position = Vector3(0, 14, 60)
	cam.look_at(Vector3(0, 8, -80))
	cam.far = 800
	for i in 8:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/valley.png")
	quit()
