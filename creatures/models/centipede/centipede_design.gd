extends "res://creatures/models/sculpt/insect_design.gd"

# A redheaded centipede, baked with orchid_mantis/bake.gd -- centipede.
# A two-tergite section is shared along the existing moving body chain; nothing is sculpted in play.
# Coordinates are local to the head or body section, whose origins sit 0.55 above the ground.

const Rig := preload("res://creatures/models/sculpt/sculpt_rig.gd")
const RED := Color(0.61, 0.19, 0.075)
const RUST := Color(0.36, 0.13, 0.055)
const PLATE := Color(0.075, 0.105, 0.13)
const EDGE := Color(0.24, 0.205, 0.13)
const MEMBRANE := Color(0.25, 0.22, 0.15)
const GOLD := Color(0.83, 0.57, 0.19)
const JOINT := Color(0.43, 0.275, 0.095)
const HORN := Color(0.055, 0.035, 0.027)
const OCELLUS := Color(0.025, 0.018, 0.016)
const DROP := 0.45
const KNEE_OUT := 0.75
const HEAD_C := Vector3(0, 0.015, -0.115)
const FANG_BASE := Vector3(0.32, -0.105, -0.13)
const FANG_PATH := [
	FANG_BASE, Vector3(0.4, -0.16, -0.30),
	Vector3(0.285, -0.18, -0.55), Vector3(0.065, -0.145, -0.66),
]

var ocelli: Array[Vector3] = []
var walking := []
var baking_group := "head"

func _init() -> void:
	for k in 4:
		var p := Vector3(0.34 + 0.045 * float(k % 2), 0.09, -0.25 + 0.065 * float(k / 2))
		for i in 10:
			var g := Sculpt.gradient(head_capsule, p, 0.001)
			p -= g * head_capsule(p) / maxf(g.length_squared(), 0.000001)
		ocelli.append(p)
	for half in 2:
		var z := -0.205 + 0.39 * float(half)
		var hip := Vector3(0.435, -0.075, z)
		var foot := Vector3(1.19, -0.55, z + 0.18)
		var joints := Rig.solve_joints(hip, foot, 0.4, 0.41, 0.22, DROP, KNEE_OUT)
		walking.append({"hip": hip, "rest": foot, "knee": joints[0], "ankle": joints[1],
			"l1": 0.4, "l2": 0.41, "l3": 0.22})

func specs() -> Array:
	var list := [
		{"name": "head", "pivot": Vector3.ZERO, "parent": "", "field": head_field, "look": head_look,
			"box": AABB(Vector3(-0.49, -0.21, -0.59), Vector3(0.98, 0.42, 0.99)), "h": 0.009, "extras": head_extras},
		{"name": "forcipule", "pivot": FANG_BASE, "parent": "head", "pair": true, "field": fang_field, "look": fang_look,
			"box": AABB(Vector3(0.025, -0.29, -0.71), Vector3(0.49, 0.31, 0.71)), "h": 0.0075, "extras": fang_teeth},
	]
	for k in 3:
		list.append({"name": "antenna_%d" % k, "pivot": antenna_point(float(k) / 3.0),
			"parent": "head" if k == 0 else "antenna_%d" % (k - 1), "pair": true, "extras": antenna.bind(k)})
	list.append({"name": "segment", "pivot": Vector3.ZERO, "parent": "", "field": segment_field, "look": segment_look,
		"box": AABB(Vector3(-0.58, -0.22, -0.49), Vector3(1.16, 0.45, 0.98)), "h": 0.012, "extras": segment_extras,
		"group": "segment"})
	for half in 2:
		var leg: Dictionary = walking[half]
		for bone in ["femur", "tibia", "tarsus"]:
			var pivot: Vector3 = leg["hip"] if bone == "femur" else (leg["knee"] if bone == "tibia" else leg["ankle"])
			list.append({"name": "walk_%d_%s" % [half, bone], "pivot": pivot, "parent": "segment", "pair": true,
				"extras": walking_part.bind(half, bone), "group": "segment"})
	list.append({"name": "tail", "pivot": Vector3.ZERO, "parent": "", "field": tail_field, "look": tail_look,
		"box": AABB(Vector3(-0.47, -0.22, 0.23), Vector3(0.94, 0.4, 0.62)), "h": 0.012, "group": "tail"})
	list.append({"name": "ultimate", "pivot": Vector3(0.29, -0.065, 0.42), "parent": "tail", "pair": true,
		"extras": ultimate_leg, "group": "tail"})
	return list

func bake_part(spec: Dictionary) -> Sculpt.Part:
	# Templates share an origin in the bake, but occupy different sections of the animal in play.
	baking_group = spec.get("group", "head")
	return super(spec)

func occluder(p: Vector3) -> float:
	match baking_group:
		"segment": return segment_field(p)
		"tail": return tail_field(p)
		_: return head_field(p)

func look() -> Dictionary:
	return {
		"cuticle": {"roughness": 0.48, "specular_level": 0.32, "pearl": 0.02, "sheen": 0.09,
			"clearcoat_amount": 0.18, "sss_strength": 0.12, "transmit_color": Color(0.72, 0.34, 0.1),
			"transmit_boost": 0.08, "inner_light": 0.015, "micro_scale": 15.0, "micro_strength": 0.3},
		"gloss": {"roughness": 0.2, "clearcoat_amount": 0.65},
	}

func meta() -> Dictionary:
	return {"leg_drop": DROP, "knee_out": KNEE_OUT}

func leg_meta() -> Array:
	var list := []
	for half in 2:
		for side in ["R", "L"]:
			var leg: Dictionary = walking[half]
			var hip: Vector3 = leg["hip"]
			var rest: Vector3 = leg["rest"]
			if side == "L":
				hip.x = -hip.x
				rest.x = -rest.x
			list.append({"hip": hip, "rest": rest, "l1": leg["l1"], "l2": leg["l2"], "l3": leg["l3"],
				"half": half, "side": 1.0 if side == "R" else -1.0, "phase": 0.0,
				"femur_node": "walk_%d_femur_%s" % [half, side],
				"tibia_node": "walk_%d_tibia_%s" % [half, side],
				"tarsus_node": "walk_%d_tarsus_%s" % [half, side]})
	return list

func head_capsule(p: Vector3) -> float:
	var d := Sculpt.ellipsoid(p - HEAD_C, Vector3(0.45, 0.165, 0.39))
	d = Sculpt.smin(d, Sculpt.ellipsoid(p - Vector3(0, -0.05, -0.435), Vector3(0.29, 0.085, 0.135)), 0.055)
	return Sculpt.smin(d, Sculpt.ellipsoid(p - Vector3(0, -0.01, 0.215), Vector3(0.31, 0.12, 0.14)), 0.045)

func head_field(p: Vector3) -> float:
	var d := head_capsule(p)
	var top := smoothstep(0.025, 0.12, p.y)
	var suture := absf(p.x) - (0.17 + 0.19 * smoothstep(-0.26, 0.15, p.z))
	d += 0.006 * exp(-pow(suture / 0.012, 2.0)) * top
	for eye in ocelli:
		var q := Vector3(absf(p.x), p.y, p.z)
		d = Sculpt.smin(d, Sculpt.sphere(q, eye, 0.037), 0.012)
	return d

func head_look(p: Vector3, _n: Vector3) -> Array:
	var c := RED.lerp(RUST, smoothstep(-0.22, 0.3, p.z) * 0.5)
	var line := absf(absf(p.x) - (0.17 + 0.19 * smoothstep(-0.26, 0.15, p.z)))
	c = c.darkened(0.24 * exp(-pow(line / 0.012, 2.0)) * smoothstep(0.02, 0.1, p.y))
	c = c.lightened(0.09 * smoothstep(0.03, 0.15, p.y))
	return [shade(c, p, 0.06), CUTICLE]

func head_extras(part: Sculpt.Part) -> void:
	for side: float in [1.0, -1.0]:
		for eye in ocelli:
			var centre := eye * Vector3(side, 1, 1)
			var n := Sculpt.gradient(head_capsule, centre, 0.001).normalized()
			centre += n * 0.017
			var field := func(p: Vector3) -> float: return Sculpt.sphere(p, centre, 0.026)
			Sculpt.sculpt(part, field, AABB(centre - Vector3.ONE * 0.035, Vector3.ONE * 0.07), 0.006,
				func(_p: Vector3, _n: Vector3) -> Array: return [OCELLUS, GLOSS], occluder, REACH)
		beaded(part, PackedVector3Array([Vector3(side * 0.12, -0.13, -0.44), Vector3(side * 0.19, -0.18, -0.51),
			Vector3(side * 0.13, -0.18, -0.58)]), 0.023, 4, GOLD.darkened(0.25), HORN, 0.35)
		var socket := antenna_point(0.0) * Vector3(side, 1, 1)
		var field := func(p: Vector3) -> float: return Sculpt.ellipsoid(p - socket, Vector3(0.065, 0.045, 0.055))
		Sculpt.sculpt(part, field, AABB(socket - Vector3.ONE * 0.08, Vector3.ONE * 0.16), 0.009,
			func(_p: Vector3, _n: Vector3) -> Array: return [RUST, CUTICLE], occluder, REACH)

func fang_field(p: Vector3) -> float:
	var q := Vector3(p.x, (p.y + 0.13) / 0.75 - 0.13, p.z)
	var d := 10.0
	var rs := [0.105, 0.085, 0.052, 0.003]
	for i in 3:
		var a: Vector3 = FANG_PATH[i]
		var b: Vector3 = FANG_PATH[i + 1]
		a.y = (a.y + 0.13) / 0.75 - 0.13
		b.y = (b.y + 0.13) / 0.75 - 0.13
		d = Sculpt.smin(d, Sculpt.round_cone(q, a, b, rs[i], rs[i + 1]), 0.025)
	return d * 0.75

func fang_look(p: Vector3, _n: Vector3) -> Array:
	var t := smoothstep(-0.31, -0.63, p.z)
	return [shade(RED.lerp(HORN, t), p, 0.035), GLOSS]

func fang_teeth(part: Sculpt.Part) -> void:
	for k in 3:
		var at := Vector3(0.31 + float(k) * 0.025, -0.19, -0.285 - float(k) * 0.062)
		Sculpt.spine(part, GLOSS, at, at + Vector3(-0.055, 0.0, -0.025), 0.014, RUST, HORN, occluder, REACH)

func antenna_point(t: float) -> Vector3:
	return Vector3(0.2 + 0.57 * t + 0.1 * sin(PI * t), 0.035 + 0.13 * sin(PI * t * 0.85), -0.44 - 1.5 * t)

func antenna(part: Sculpt.Part, section: int) -> void:
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in 37:
		var t := (float(section) + float(i) / 36.0) / 3.0
		points.append(antenna_point(t))
		radii.append(0.044 * lerpf(1.0, 0.2, t) * (0.82 + 0.25 * sin(PI * fposmod(t * 18.0, 1.0))))
		colors.append(RED.lerp(GOLD, smoothstep(0.12, 0.85, t)).darkened(0.12))
	Sculpt.tube(part, CUTICLE, points, radii, colors, 9, occluder, REACH)
	for i in 6:
		var t := (float(section) + (float(i) + 0.5) / 6.0) / 3.0
		var at := antenna_point(t) + Vector3(0, 0.032 * (1.0 - t), 0)
		Sculpt.spine(part, CUTICLE, at, at + Vector3(0.015, 0.03, -0.01) * (1.0 - t * 0.6), 0.0025,
			GOLD, GOLD.lightened(0.15), occluder, REACH, 4)

func segment_field(p: Vector3) -> float:
	var d := Sculpt.ellipsoid(p - Vector3(0, -0.06, 0), Vector3(0.46, 0.13, 0.44))
	for half in 2:
		var z := -0.205 + 0.39 * float(half)
		var q := p - Vector3(0, 0.025, z)
		var edge := Vector2(absf(q.x), absf(q.z)) - Vector2(0.48, 0.17)
		var outline := edge.max(Vector2.ZERO).length() + minf(maxf(edge.x, edge.y), 0.0) - 0.055
		var height := 0.15 - 0.07 * pow(clampf(absf(p.x) / 0.54, 0.0, 1.0), 2.0)
		height -= 0.035 * pow(clampf(absf(q.z) / 0.23, 0.0, 1.0), 2.0)
		var plate := Sculpt.smax(outline, p.y - height, 0.035)
		plate = Sculpt.smax(plate, -0.065 - p.y, 0.025)
		var top := smoothstep(0.015, 0.11, p.y)
		var sulcus := absf(p.x) - (0.26 + 0.035 * cos((p.z - z) * 9.0))
		plate += 0.007 * exp(-pow(sulcus / 0.015, 2.0)) * top
		plate -= 0.005 * exp(-pow((p.z - z - 0.17) / 0.02, 2.0)) * top
		d = minf(d, plate)
	return d

func segment_look(p: Vector3, _n: Vector3) -> Array:
	var z := -0.205 if p.z < -0.01 else 0.185
	var q := p - Vector3(0, 0.025, z)
	var c := PLATE.lightened(0.035 * smoothstep(0.4, 0.05, absf(p.x)))
	var edge := smoothstep(0.16, 0.215, q.z) * (1.0 - smoothstep(0.215, 0.25, q.z))
	c = c.lerp(EDGE, edge * 0.65)
	var sulcus := absf(p.x) - (0.26 + 0.035 * cos(q.z * 9.0))
	c = c.darkened(0.45 * exp(-pow(sulcus / 0.016, 2.0)))
	c = MEMBRANE.lerp(c, smoothstep(-0.07, 0.035, p.y))
	var sternite := smoothstep(-0.08, -0.15, p.y)
	c = c.lerp(GOLD.darkened(0.35), sternite)
	return [shade(c, p, 0.055), CUTICLE]

func segment_extras(part: Sculpt.Part) -> void:
	for half in 2:
		for side: float in [1.0, -1.0]:
			var at := Vector3(side * 0.505, -0.025, -0.26 + 0.39 * float(half))
			var field := func(p: Vector3) -> float: return Sculpt.ellipsoid(p - at, Vector3(0.012, 0.026, 0.042))
			Sculpt.sculpt(part, field, AABB(at - Vector3(0.025, 0.04, 0.055), Vector3(0.05, 0.08, 0.11)), 0.006,
				func(_p: Vector3, _n: Vector3) -> Array: return [HORN, CUTICLE], occluder, REACH)

func walking_part(part: Sculpt.Part, half: int, bone: String) -> void:
	var leg: Dictionary = walking[half]
	var a: Vector3 = leg["hip"] if bone == "femur" else (leg["knee"] if bone == "tibia" else leg["ankle"])
	var b: Vector3 = leg["knee"] if bone == "femur" else (leg["ankle"] if bone == "tibia" else leg["rest"])
	var radius := 0.067 if bone == "femur" else (0.038 if bone == "tibia" else 0.022)
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in 17:
		var t := float(i) / 16.0
		points.append(a.lerp(b, t))
		var bulge := 0.72 + 0.28 * sin(PI * t)
		if bone == "tarsus":
			bulge *= 0.82 + 0.18 * sin(PI * fposmod(t * 3.0, 1.0))
		radii.append(radius * bulge * lerpf(1.0, 0.6, t))
		var joint := 1.0 - smoothstep(0.03, 0.15, minf(t, 1.0 - t))
		colors.append(GOLD.lerp(JOINT, joint * 0.7))
	Sculpt.tube(part, CUTICLE, points, radii, colors, 12, occluder, REACH)
	if bone == "tarsus":
		var dir := (b - a).normalized()
		var path := Sculpt.spline(PackedVector3Array([b - dir * 0.035 + Vector3.UP * 0.015,
			b + Vector3.UP * 0.025, b + Vector3(dir.x, 0, dir.z).normalized() * 0.045]), 0.008)
		var rs := PackedFloat32Array()
		var cs := PackedColorArray()
		for i in path.size():
			var t := float(i) / float(path.size() - 1)
			rs.append(0.012 * (1.0 - t))
			cs.append(JOINT.lerp(HORN, t))
		Sculpt.tube(part, GLOSS, path, rs, cs, 7, occluder, REACH)
	else:
		for k in 5:
			var at := a.lerp(b, 0.2 + 0.14 * float(k)) + Vector3(0, 0, -radius * 0.65)
			Sculpt.spine(part, CUTICLE, at, at + Vector3(0.012, -0.025, -0.028), 0.0045,
				GOLD, JOINT, occluder, REACH, 5)

func tail_field(p: Vector3) -> float:
	var d := Sculpt.ellipsoid(p - Vector3(0, -0.015, 0.51), Vector3(0.38, 0.12, 0.25))
	for side: float in [1.0, -1.0]:
		d = Sculpt.smin(d, Sculpt.ellipsoid(p - Vector3(side * 0.28, -0.065, 0.46), Vector3(0.12, 0.1, 0.17)), 0.035)
	return d

func tail_look(p: Vector3, _n: Vector3) -> Array:
	return [shade(PLATE.lerp(RUST, smoothstep(0.35, 0.72, p.z) * 0.65), p, 0.05), CUTICLE]

func ultimate_leg(part: Sculpt.Part) -> void:
	var path := Sculpt.spline(PackedVector3Array([Vector3(0.29, -0.065, 0.42), Vector3(0.43, -0.03, 0.75),
		Vector3(0.64, -0.04, 1.15), Vector3(0.72, -0.13, 1.65), Vector3(0.69, -0.17, 1.83)]), 0.025)
	var lengths := along(path)
	var total := lengths[lengths.size() - 1]
	var radii := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in path.size():
		var t := lengths[i] / total
		var joint := 1.0 - smoothstep(0.015, 0.045, absf(fposmod(t * 4.0, 1.0) - 0.5))
		radii.append(lerpf(0.087, 0.006, t) * (1.0 - joint * 0.23))
		colors.append(RUST.lerp(GOLD, smoothstep(0.1, 0.7, t)).lerp(HORN, smoothstep(0.9, 1.0, t)))
	Sculpt.tube(part, CUTICLE, path, radii, colors, 13, occluder, REACH)
	for k in 5:
		var at := Vector3(0.31 + float(k) * 0.037, -0.07, 0.49 + float(k) * 0.1)
		Sculpt.spine(part, GLOSS, at, at + Vector3(-0.08, -0.015, 0.025), 0.014, RUST, HORN, occluder, REACH)
