extends "res://creatures/models/sculpt/insect_design.gd"

# Golden ground beetle and dung scarab, sculpted offline with the shared insect baker.
# Both use the old shell and head pivots so riding, recovering and Ironback rolling remain compatible.
const Rig := preload("res://creatures/models/sculpt/sculpt_rig.gd")
const DROP := 0.35
const KNEE_OUT := 0.65
const SHELL_PIVOT := Vector3(0, 0.95, 0.15)
const HEAD_PIVOT := Vector3(0, 0.75, -1.35)
const GOLD := Color(0.52, 0.57, 0.16)
const OLIVE := Color(0.18, 0.27, 0.09)
const DARK := Color(0.065, 0.049, 0.035)
const ORANGE := Color(0.76, 0.32, 0.095)
const BLACK := Color(0.055, 0.046, 0.039)

var scarab := false
var walking := []

func setup() -> void:
	var hips := [Vector3(0.34, 0.60, -1.02), Vector3(0.38, 0.58, -0.5), Vector3(0.43, 0.58, -0.02)]
	var feet := [Vector3(1.17, 0, -1.75), Vector3(1.39, 0, -0.47), Vector3(1.45, 0, 1.05)]
	var lengths := [[0.66, 0.67, 0.4], [0.76, 0.76, 0.42], [0.91, 0.91, 0.49]]
	if scarab:
		feet = [Vector3(1.28, 0, -1.63), Vector3(1.5, 0, -0.4), Vector3(1.53, 0, 0.9)]
	for i in 3:
		var hip: Vector3 = hips[i]
		var foot: Vector3 = feet[i]
		var ls: Array = lengths[i]
		var joints := Rig.solve_joints(hip, foot, ls[0], ls[1], ls[2], DROP, KNEE_OUT)
		walking.append({"hip": hip, "rest": foot, "knee": joints[0], "ankle": joints[1],
			"l1": ls[0], "l2": ls[1], "l3": ls[2]})
	for spec: Dictionary in specs():
		if spec.has("field"):
			add_occluder(spec["box"], spec["field"], spec.get("pair", false))

func specs() -> Array:
	var list := [
		{"name": "shell", "pivot": SHELL_PIVOT, "parent": "", "field": shell_field, "look": shell_look,
			"box": AABB(Vector3(-1.22, 0.33, -0.91), Vector3(2.44, 1.34, 2.58)), "h": 0.017},
		{"name": "abdomen", "pivot": Vector3.ZERO, "parent": "", "field": abdomen_field, "look": abdomen_look,
			"box": AABB(Vector3(-0.88, 0.32, -0.82), Vector3(1.76, 0.61, 2.21)), "h": 0.019},
		{"name": "pronotum", "pivot": Vector3.ZERO, "parent": "", "field": pronotum_field, "look": pronotum_look,
			"box": AABB(Vector3(-0.92, 0.42, -1.49), Vector3(1.84, 0.8, 0.93)), "h": 0.012},
		{"name": "head", "pivot": HEAD_PIVOT, "parent": "", "field": head_field, "look": head_look,
			"box": AABB(Vector3(-0.54, 0.43, -2.04), Vector3(1.08, 0.68, 0.85)), "h": 0.011, "extras": head_extras},
	]
	list.append({"name": "jaw", "pivot": Vector3(0.19, 0.66, -1.83), "parent": "head", "pair": true, "extras": jaw_part})
	list.append({"name": "antenna", "pivot": Vector3(0.3, 0.72, -1.79), "parent": "head", "pair": true, "extras": antenna_part})
	for part in ["front", "middle", "hind"]:
		var i := ["front", "middle", "hind"].find(part)
		var leg: Dictionary = walking[i]
		for bone in ["femur", "tibia", "tarsus"]:
			var pivot: Vector3 = leg["hip"] if bone == "femur" else (leg["knee"] if bone == "tibia" else leg["ankle"])
			list.append({"name": part + "_" + bone, "pivot": pivot, "parent": "", "pair": true,
				"extras": leg_part.bind(i, bone)})
	return list

func look() -> Dictionary:
	return {"cuticle": {"roughness": 0.48 if scarab else 0.4, "specular_level": 0.35,
		"pearl": 0.0, "sheen": 0.06, "clearcoat_amount": 0.2, "sss_strength": 0.1,
		"transmit_color": Color(0.38, 0.27, 0.1), "transmit_boost": 0.04, "inner_light": 0.015,
		"micro_scale": 15.0, "micro_strength": 0.35},
		"gloss": {"roughness": 0.18, "clearcoat_amount": 0.6}}

func leg_meta() -> Array:
	var result := []
	for i in 3:
		for side in ["R", "L"]:
			var leg: Dictionary = walking[i]
			var hip: Vector3 = leg["hip"]
			var rest: Vector3 = leg["rest"]
			if side == "L":
				hip.x = -hip.x
				rest.x = -rest.x
			var name: String = ["front", "middle", "hind"][i]
			result.append({"hip": hip, "rest": rest, "l1": leg["l1"], "l2": leg["l2"], "l3": leg["l3"],
				"phase": 0.0 if (i % 2 == 0) == (side == "R") else 0.5,
				"femur_node": name + "_femur_" + side, "tibia_node": name + "_tibia_" + side,
				"tarsus_node": name + "_tarsus_" + side})
	return result

func shell_field(p: Vector3) -> float:
	var radii := Vector3(1.06, 0.59, 1.07) if scarab else Vector3(0.87, 0.55, 1.23)
	var centre := Vector3(0, 0.94, 0.25)
	var q := p - centre
	var d := Sculpt.ellipsoid(q, radii)
	var top := smoothstep(-0.15, 0.1, q.y)
	var x := absf(q.x) / radii.x
	var taper := pow(maxf(0.0, 1.0 - pow(q.z / radii.z, 2.0)), 0.5)
	var across := x / maxf(taper, 0.2)
	var seam := exp(-pow(q.x / 0.018, 2.0))
	d += 0.038 * seam * top
	for rib: float in [0.24, 0.49, 0.73]:
		d -= (0.016 if scarab else 0.032) * exp(-pow((across - rib) / 0.055, 2.0)) * top
	if scarab:
		for groove: float in [0.17, 0.31, 0.45, 0.59, 0.73, 0.87]:
			d += 0.013 * exp(-pow((across - groove) / 0.018, 2.0)) * top
	return d * 0.9

func shell_look(p: Vector3, _n: Vector3) -> Array:
	var radii := Vector3(1.06, 0.59, 1.07) if scarab else Vector3(0.87, 0.55, 1.23)
	var q := p - Vector3(0, 0.94, 0.25)
	var across := absf(q.x) / (radii.x * maxf(sqrt(maxf(1.0 - pow(q.z / radii.z, 2.0), 0.0)), 0.2))
	var c := BLACK.lerp(Color(0.16, 0.12, 0.085), 0.3) if scarab else GOLD.lerp(OLIVE, smoothstep(0.55, 1.0, across) * 0.55)
	var seam := exp(-pow(q.x / 0.016, 2.0))
	c = c.darkened(seam * 0.8 * smoothstep(-0.15, 0.05, q.y))
	var grooves := 0.0
	for rib: float in [0.24, 0.49, 0.73]:
		grooves = maxf(grooves, exp(-pow((across - rib - 0.08) / 0.022, 2.0)))
	c = c.darkened(grooves * (0.1 if scarab else 0.2))
	return [shade(c, p, 0.045), CUTICLE]

func abdomen_field(p: Vector3) -> float:
	var q := p - Vector3(0, 0.57, 0.25)
	var d := Sculpt.ellipsoid(q, Vector3(0.78 if scarab else 0.72, 0.22, 1.02))
	var seam := absf(sin((p.z + 0.8) * 10.0))
	d += 0.012 * pow(seam, 16.0) * smoothstep(0.72, 0.49, p.y)
	return d

func abdomen_look(p: Vector3, _n: Vector3) -> Array:
	var bands := pow(absf(sin((p.z + 0.8) * 10.0)), 12.0)
	return [shade(DARK.darkened(0.35 * bands), p, 0.05), CUTICLE]

func pronotum_field(p: Vector3) -> float:
	var q := p - Vector3(0, 0.84, -0.97)
	var r := Vector3(0.81, 0.32, 0.43) if scarab else Vector3(0.65, 0.29, 0.42)
	var d := Sculpt.ellipsoid(q, r)
	var top := smoothstep(-0.02, 0.13, q.y)
	d += 0.01 * exp(-pow(q.x / 0.018, 2.0)) * top
	d -= 0.015 * exp(-pow((absf(q.x) / r.x - 0.87) / 0.09, 2.0)) * top
	return d

func pronotum_look(p: Vector3, _n: Vector3) -> Array:
	var c := BLACK.lightened(0.08) if scarab else GOLD.lerp(OLIVE, 0.3)
	var line := exp(-pow(p.x / 0.02, 2.0)) * smoothstep(0.82, 0.96, p.y)
	return [shade(c.darkened(line * 0.35), p, 0.055), CUTICLE]

func head_field(p: Vector3) -> float:
	var d := Sculpt.ellipsoid(p - Vector3(0, 0.75, -1.58), Vector3(0.39 if scarab else 0.36, 0.24, 0.36))
	if scarab:
		# Broad shovel-shaped clypeus in front of the scarab's head.
		d = Sculpt.smin(d, Sculpt.ellipsoid(p - Vector3(0, 0.65, -1.84), Vector3(0.39, 0.07, 0.19)), 0.055)
	else:
		d = Sculpt.smin(d, Sculpt.ellipsoid(p - Vector3(0, 0.7, -1.83), Vector3(0.25, 0.12, 0.17)), 0.035)
	return d

func head_look(p: Vector3, _n: Vector3) -> Array:
	var c := BLACK.lightened(0.08) if scarab else GOLD.lerp(OLIVE, 0.4)
	return [shade(c.darkened(0.25 * smoothstep(0.7, 0.5, p.y)), p, 0.055), CUTICLE]

func jaw_part(part: Sculpt.Part) -> void:
	const side := 1.0
	var jaw := PackedVector3Array([Vector3(side * 0.19, 0.66, -1.83), Vector3(side * 0.23, 0.61, -2.0),
		Vector3(side * 0.12, 0.59, -2.17), Vector3(side * 0.012, 0.6, -2.2)])
	var path := Sculpt.spline(jaw, 0.018)
	var radii := PackedFloat32Array()
	var colours := PackedColorArray()
	for i in path.size():
		var t := float(i) / (path.size() - 1)
		radii.append(lerpf(0.075, 0.008, pow(t, 1.35)))
		colours.append(DARK.lerp(Color(0.38, 0.19, 0.065), t * t))
	Sculpt.tube(part, GLOSS, path, radii, colours, 10, occluder, REACH)
	for k in 3:
		var at := path[roundi((0.33 + 0.16 * k) * (path.size() - 1))]
		Sculpt.spine(part, GLOSS, at, at + Vector3(-0.105 + 0.014 * k, 0, -0.032), 0.03, DARK, BLACK, occluder, REACH, 7)

func head_extras(part: Sculpt.Part) -> void:
	for side: float in [1.0, -1.0]:
		var eye := Vector3(side * 0.34, 0.79, -1.61)
		var eye_field := func(p: Vector3) -> float: return Sculpt.ellipsoid(p - eye, Vector3(0.105, 0.115, 0.12))
		Sculpt.sculpt(part, eye_field, AABB(eye - Vector3.ONE * 0.13, Vector3.ONE * 0.26), 0.009,
			func(_p: Vector3, n: Vector3) -> Array:
				var facet := floorf(n.x * 9.0) + 17.0 * floorf(n.y * 10.0) + 73.0 * floorf(n.z * 9.0)
				return [Color(0.055, 0.045, 0.04).lightened(0.035 * (1.0 + sin(facet))), GLOSS], occluder, REACH)
		var jaw := PackedVector3Array([Vector3(side * 0.19, 0.66, -1.83), Vector3(side * 0.23, 0.61, -2.0),
			Vector3(side * 0.12, 0.59, -2.17), Vector3(-side * 0.035, 0.6, -2.2)])
		beaded(part, jaw, 0.055, 1, DARK, Color(0.025, 0.02, 0.015), 0.05)
		var palp := PackedVector3Array([Vector3(side * 0.12, 0.58, -1.83), Vector3(side * 0.27, 0.49, -1.98),
			Vector3(side * 0.32, 0.48, -2.08)])
		beaded(part, palp, 0.028, 4, ORANGE if not scarab else BLACK.lightened(0.2), DARK, 0.45)

func antenna_part(part: Sculpt.Part) -> void:
	var antenna := PackedVector3Array([Vector3(0.3, 0.72, -1.79), Vector3(0.52, 0.75, -1.98),
		Vector3(0.78, 0.82, -2.2), Vector3(1.02, 0.91, -2.35)])
	if scarab:
		antenna = PackedVector3Array([Vector3(0.3, 0.72, -1.79), Vector3(0.52, 0.72, -1.92),
			Vector3(0.65, 0.73, -2.02)])
	var tip := beaded(part, antenna, 0.032, 11 if not scarab else 7, ORANGE if not scarab else BLACK.lightened(0.25), DARK, 0.55)
	if scarab:
		for k in 3:
			var start := tip + Vector3(0.015 * float(k), 0, -0.01 * float(k))
			var end := start + Vector3(0.07 + 0.015 * float(k), 0.035 * float(k - 1), -0.08)
			Sculpt.tube(part, CUTICLE, PackedVector3Array([start, start.lerp(end, 0.55), end]),
				PackedFloat32Array([0.025, 0.033, 0.006]), PackedColorArray([BLACK, BLACK.lightened(0.17), BLACK]),
				8, occluder, REACH)

func leg_part(part: Sculpt.Part, index: int, bone: String) -> void:
	var leg: Dictionary = walking[index]
	var a: Vector3 = leg["hip"] if bone == "femur" else (leg["knee"] if bone == "tibia" else leg["ankle"])
	var b: Vector3 = leg["knee"] if bone == "femur" else (leg["ankle"] if bone == "tibia" else leg["rest"])
	var radius := 0.088 if bone == "femur" else (0.058 if bone == "tibia" else 0.035)
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	var leg_color := BLACK.lightened(0.16) if scarab else ORANGE
	for j in 17:
		var t := float(j) / 16.0
		points.append(a.lerp(b, t))
		var bulge := 0.65 + 0.4 * sin(PI * t)
		if bone == "tarsus":
			bulge *= 0.78 + 0.22 * sin(PI * fposmod(t * 5.0, 1.0))
		if scarab and index == 0 and bone == "tibia":
			bulge *= 2.5
		radii.append(radius * bulge * lerpf(1.0, 0.72, t))
		colors.append(leg_color.darkened(0.3 * (1.0 - smoothstep(0.02, 0.16, minf(t, 1.0 - t)))))
	Sculpt.tube(part, CUTICLE, points, radii, colors, 12, occluder, REACH)
	if bone == "tarsus":
		claws(part, b, (b - a).normalized(), 0.135, leg_color, DARK)
	elif bone == "tibia":
		var dir := (b - a).normalized()
		var out := dir.cross(Vector3.UP).normalized()
		for k in (5 if scarab and index == 0 else 4):
			var at := a.lerp(b, 0.24 + 0.14 * float(k)) + out * radius
			var length := 0.19 if scarab and index == 0 else 0.055
			Sculpt.spine(part, CUTICLE, at, at + out * length + dir * length * 0.35, 0.035 if scarab and index == 0 else 0.009,
				leg_color, DARK, occluder, REACH, 6)
