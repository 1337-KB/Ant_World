extends SceneTree

class TestMain extends Main:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func show_message(_text: String) -> void:
		pass

class TestAnt extends Ant:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass

class TestSky extends SkyLife:
	func _ready() -> void:
		pass
	func update(_delta: float, _cam: Vector3, _haze: Color, _day: float, _warm: float, _biome: int, _openness: float) -> void:
		pass

class TestTerrain extends Terrain:
	func ground_height(_x: float, _z: float, _w: PackedFloat32Array = PackedFloat32Array()) -> float:
		return 0.0

var game: TestMain
var detached: Array[Node] = []
var error := ""

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	game = TestMain.new()
	for property in game.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = game.get(property["name"])
			if value is Node and value.get_parent() == null and not detached.has(value):
				detached.append(value)
	root.add_child(game)
	game.terrain = TestTerrain.new()
	game.ant = TestAnt.new()
	game.add_child(game.ant)
	game.ant.camera = Camera3D.new()
	game.ant.add_child(game.ant.camera)
	game.sky_life = TestSky.new()
	game.add_child(game.sky_life)
	var a := game.atmos
	a.setup(game)
	a.env = Environment.new()
	a.sky_mat = ProceduralSkyMaterial.new()
	a.sun = DirectionalLight3D.new()
	a.moon = DirectionalLight3D.new()
	a.headlamp = OmniLight3D.new()
	game.add_child(a.sun)
	game.add_child(a.moon)
	game.add_child(a.headlamp)

	a.day_time = 0.25
	a.update_daynight(0.0)
	var day_fill := a.env.ambient_light_energy
	check(is_equal_approx(day_fill, 0.42) and is_equal_approx(a.sun.light_energy, 1.5), "Daylight changed.")
	check(a.sun.shadow_enabled and is_zero_approx(a.moon.light_energy), "Daytime shadow or moon state is wrong.")
	a.wet = 1.0
	a.update_daynight(0.0)
	check(a.env.ambient_light_energy > day_fill and a.sun.light_energy < 1.5, "Daytime rain no longer produces clouded daylight.")

	a.wet = 0.0
	a.day_time = 0.75
	a.update_daynight(0.0)
	var night_fill := a.env.ambient_light_energy
	var moonlight := a.moon.light_energy
	check(night_fill > 0.0 and night_fill < day_fill * 0.5, "Night fill is not dimmer than daytime.")
	check(moonlight > 0.0 and moonlight < 0.4 and a.moon.shadow_enabled and not a.sun.shadow_enabled, "Moonlight or night shadows are wrong.")
	a.wet = 1.0
	a.update_daynight(0.0)
	check(a.env.ambient_light_energy < night_fill and a.moon.light_energy < moonlight, "Clouds brightened the night.")

	a.wet = 0.0
	a.mist_now = 1.0
	a.update_daynight(0.0)
	check(a.env.fog_light_color.r < 0.2, "Night mist became bright daylight haze.")
	a.mist_now = 0.0
	a.openness = 0.0
	a.update_daynight(0.0)
	check(is_zero_approx(a.moon.light_energy) and a.headlamp.visible and a.headlamp.light_energy > 0.0, "Underground lighting is not preserved.")
	check(not a.moon.shadow_enabled and not a.sun.shadow_enabled, "An unlit sky still casts shadows.")
	var outdoor_far := game.ant.camera.far
	a.enclosed_mound = true
	a.update_daynight(0.0)
	check(game.ant.camera.far <= 48.0, "Enclosed hall still renders distant terrain.")
	a.enclosed_mound = false
	a.update_daynight(0.0)
	check(is_equal_approx(game.ant.camera.far, outdoor_far), "Leaving a chamber did not restore the view.")

	a.openness = 1.0
	for start in [0.4, 0.9]:
		var last_fill := -1.0
		var last_moon := -1.0
		for i in 41:
			a.day_time = fposmod(start + float(i) * 0.005, 1.0)
			a.update_daynight(0.0)
			if last_fill >= 0.0:
				check(absf(a.env.ambient_light_energy - last_fill) < 0.05 and absf(a.moon.light_energy - last_moon) < 0.1, "Dawn or dusk lighting changed abruptly.")
			last_fill = a.env.ambient_light_energy
			last_moon = a.moon.light_energy

	var gfx := game.gfx
	gfx.m = game
	gfx.attributes = CameraAttributesPractical.new()
	for quality in [0, 1, 2]:
		gfx.quality = quality
		gfx.apply()
		check(root.msaa_3d == Viewport.MSAA_DISABLED, "A quality level enabled MSAA.")
		var expected_aa := Viewport.SCREEN_SPACE_AA_DISABLED if quality == 0 else Viewport.SCREEN_SPACE_AA_FXAA
		check(root.screen_space_aa == expected_aa, "The quality level selected the wrong edge smoothing.")
		if quality == 2:
			check(a.env.ssr_enabled and gfx.attributes.dof_blur_far_enabled, "High quality lost reflections or depth of field.")
	root.msaa_3d = Viewport.MSAA_4X
	gfx.probe_step = 2
	gfx.probe()
	check(root.msaa_3d == Viewport.MSAA_DISABLED, "The edge-smoothing probe did not disable MSAA.")
	check(root.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED, "The edge-smoothing probe did not disable FXAA.")
	gfx.probe_step = Graphics.PROBES.size()
	gfx.probe()
	check(root.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA, "Resetting the graphics probe did not restore FXAA.")

	for node in detached:
		if is_instance_valid(node):
			node.free()
	game.free()
	if error != "":
		printerr("[lighting-test] FAIL: " + error)
		quit(1)
	else:
		print("[lighting-test] PASS")
		quit(0)

func check(condition: bool, message: String) -> void:
	if not condition and error == "":
		error = message
