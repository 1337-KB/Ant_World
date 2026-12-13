extends SceneTree

class ArcProbe extends VitalArcs:
	var water_arc: Array = []
	var soil_arc: Array = []

	func _process(_delta: float) -> void:
		pass

	func arc(_c: Vector2, _r: float, _w: float, start: float, dir: float, span: float, _share: float, col: Color, _alpha: float, _pulse: float) -> void:
		if col == WATER:
			water_arc = [start, start - dir * span]
		elif col == SOIL:
			soil_arc = [start, start - dir * span]

var error := ""

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var container := Node3D.new()
	root.add_child(container)
	var model := AntModel.new()
	container.add_child(model)
	check(model.legs.size() == 6 and model.mandibles.size() == 2, "Worker anatomy was not built.")
	var second := AntModel.new()
	container.add_child(second)
	check(model.legs[0]["femur"].mesh == second.legs[0]["femur"].mesh, "Identical models no longer share meshes.")

	for caste in [AntModel.WORKER, AntModel.SOLDIER, AntModel.QUEEN, AntModel.WORKER]:
		model.set_caste(caste)
		check(model.legs.size() == 6 and model.mandibles.size() == 2, "Changing caste lost body parts.")
		for motion in [[0.0, 0.0, true, false], [1.0, 0.4, true, false], [0.0, 0.0, false, false], [0.8, 0.0, false, true]]:
			model.animate(0.1, motion[0], motion[1], motion[2], motion[3])
			for leg: Dictionary in model.legs:
				var femur: MeshInstance3D = leg["femur"]
				var tibia: MeshInstance3D = leg["tibia"]
				var tarsus: MeshInstance3D = leg["tarsus"]
				var knee := femur.transform * Vector3(0, 0, -float(leg["lf"]))
				var ankle := tibia.transform * Vector3(0, 0, -float(leg["lt"]))
				check(knee.distance_to(tibia.position) < 0.001 and ankle.distance_to(tarsus.position) < 0.001, "Leg segments separated while animating.")

	model.start_dig(3.0, 4)
	var previous_z := model.body_root.position.z
	var last_lunge := false
	var lunges := 0
	for frame in 180:
		model.animate(1.0 / 60.0, 0.0, 0.0, true, false)
		var z := model.body_root.position.z
		check(absf(z - previous_z) < 0.006, "Chamber digging jumped between animation cycles.")
		var lunging := z < -0.035
		if lunging and not last_lunge:
			lunges += 1
		last_lunge = lunging
		previous_z = z
	check(lunges == 4 and absf(previous_z) < 0.00001, "Chamber digging must repeat smooth bites and finish at rest.")
	model.start_dig()
	check(model.dig_cycles == 1, "A normal bite must not inherit the chamber's repeated animation.")
	# The sculpted jaws are closed at rest and swing apart, not into each other, as the ant bites into the soil.
	var rest_gap := jaw_gap(model)
	model.start_dig(1.0, 1)
	var widest := rest_gap
	for frame in 60:
		model.animate(1.0 / 60.0, 0.0, 0.0, true, false)
		widest = maxf(widest, jaw_gap(model))
	check(rest_gap < 0.03 and widest > rest_gap + 0.03, "The jaws did not open apart when digging.")
	# Red ants keep their near-black gaster on the sculpted body.
	var red := AntModel.new()
	container.add_child(red)
	RedAnt.paint(red)
	var dark_gaster := false
	for mi: MeshInstance3D in red.gaster_pivot.find_children("*", "MeshInstance3D", false, false):
		var mat := mi.material_override as StandardMaterial3D
		dark_gaster = mat != null and mat != red.body_mat and mat.albedo_color.v < red.body_mat.albedo_color.v * 0.6
	check(dark_gaster, "Red ants lost their dark gaster.")

	var ant := Ant.new()
	ant.body_mat = model.body_mat
	ant.thorax_mat = model.thorax_mat
	ant.sleeve_mat = model.sleeve_mat
	ant.armor = 3
	ant.update_thorax()
	check(ant.thorax_mat.metallic > 0.0 and ant.sleeve_mat.metallic > 0.0, "Armour no longer changes the shell and legs.")
	ant.armor = 0
	ant.update_thorax()
	check(is_equal_approx(ant.thorax_mat.roughness, ant.body_mat.roughness) and is_equal_approx(ant.sleeve_mat.roughness, ant.body_mat.roughness), "Removing armour did not restore the shell finish.")
	var hud := ArcProbe.new()
	hud.ant = ant
	root.add_child(hud)
	await process_frame
	await process_frame
	check(hud.water_arc.size() == 2 and hud.soil_arc.size() == 2, "HUD arcs were not drawn.")
	if hud.water_arc.size() == 2 and hud.soil_arc.size() == 2:
		check(float(hud.water_arc[0]) < 0.0 and float(hud.water_arc[1]) < -PI * 0.5 - VitalArcs.TOP_SPAN * 0.5, "Water arc is not clear of the lower HUD and fullness arc.")
		check(float(hud.soil_arc[0]) < 0.0 and float(hud.soil_arc[1]) > -PI * 0.5 + VitalArcs.TOP_SPAN * 0.5, "Soil arc is not clear of the lower HUD and fullness arc.")
	hud.free()
	ant.free()
	container.free()
	if error != "":
		printerr("[ant-model-test] FAIL: " + error)
		quit(1)
	else:
		print("[ant-model-test] PASS")
		quit(0)

func check(condition: bool, message: String) -> void:
	if not condition and error == "":
		error = message

# How far apart the tips of the jaws are (the most forward point of each).
func jaw_gap(model: AntModel) -> float:
	var tips := {}
	for jaw: MeshInstance3D in model.mandibles:
		var verts: PackedVector3Array = jaw.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var tip := verts[0]
		for v in verts:
			if v.z < tip.z:
				tip = v
		tips[jaw.position.x > 0.0] = jaw.global_transform * tip
	return (tips[true] as Vector3).x - (tips[false] as Vector3).x
