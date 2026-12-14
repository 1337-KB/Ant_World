class_name RedNest
extends Node3D

# The rival red ants' nest: a dome of pine needles and twig bits heaped up by the workers, like a
# real wood ant nest, with one arched doorway. It is hollow: the queen lives in the chamber inside.
# The dome follows the ground under it (each point sits on the ground below it plus the dome's
# height there), so it settles onto slopes. A thick layer of loose needles is scattered over the
# outside, and a few twigs poke out. The shell is solid (one concave collision shape, both sides).
#
# rival.gd builds it with build() when the region holding it is loaded, and calls set_dead() once
# the queen is killed: the thatch dries out grey and the light inside goes out.

const R := 13.0           # dome radius at the ground
const H := 7.5            # dome height
const WALL := 1.3         # shell thickness
const DOOR_HALF := 0.3    # half the doorway's width, as an angle round the dome (about 4 units each side)
const DOOR_H := 4.4       # doorway height at its middle
const NT := 120           # grid around
const NP := 26            # grid from the top down to the ground
const NEEDLES := 4200
const TWIGS := 70

var center := Vector3.ZERO
var door := 0.0           # direction of the doorway, as an angle (x = cos, z = sin)
var ground: Callable      # (x, z) -> ground height
var mat: StandardMaterial3D
var needle_mat: StandardMaterial3D
var light: OmniLight3D
var tint := Color(1, 1, 1, 0)   # what this colony builds with (ant_species.gd "nest"): sand, gravel, frost, mud... (alpha: how much)
var lumps := FastNoiseLite.new()
var tone := FastNoiseLite.new()

func door_dir() -> Vector3:
	return Vector3(cos(door), 0.0, sin(door))

## Just outside the doorway, and just inside it.
func door_out() -> Vector3:
	var p := center + door_dir() * (R + 3.0)
	return Vector3(p.x, ground.call(p.x, p.z), p.z)

func door_in() -> Vector3:
	var p := center + door_dir() * (R * 0.45)
	return Vector3(p.x, ground.call(p.x, p.z), p.z)

## Where the queen lies: the back of the chamber, facing the door.
func queen_spot() -> Vector3:
	var p := center - door_dir() * (R * 0.25)
	return Vector3(p.x, ground.call(p.x, p.z), p.z)

func in_door(theta: float, h: float) -> bool:
	var d := wrapf(theta - door, -PI, PI)
	if absf(d) >= DOOR_HALF:
		return false
	return h < DOOR_H * sqrt(1.0 - pow(d / DOOR_HALF, 2.0))

func shell_point(outer: bool, theta: float, phi: float) -> Vector3:
	var bump := 1.0 + 0.07 * lumps.get_noise_2d(theta * 9.0, phi * 9.0)
	var s := 1.0 if outer else (R - WALL) / R
	var sv := 1.0 if outer else (H - WALL) / H
	var r := R * s * sin(phi) * bump
	var h := H * sv * cos(phi) * bump
	var x := center.x + cos(theta) * r
	var z := center.z + sin(theta) * r
	return Vector3(x, float(ground.call(x, z)) - 0.5 + h, z)

func shade(p: Vector3, outer: bool) -> Color:
	var n := tone.get_noise_2d(p.x * 3.0, p.z * 3.0 + p.y * 2.0) * 0.5 + 0.5
	var c := Color(0.36, 0.2, 0.1).lerp(Color(0.62, 0.42, 0.22), n)
	if outer:
		var fleck := tone.get_noise_3d(p.x * 11.0, p.y * 11.0, p.z * 11.0)
		if fleck > 0.35:
			c = c.lerp(Color(0.22, 0.13, 0.07), 0.6)   # darker old needles
	else:
		c = c.darkened(0.45)
	return dye(c)

## The colony's own building stuff over the needle colours, keeping their light and dark (the forest's Rufa: unchanged).
func dye(c: Color) -> Color:
	if tint.a <= 0.0:
		return c
	var k := 0.6 + 0.8 * c.get_luminance()
	var stuff := Color(minf(tint.r * k, 1.0), minf(tint.g * k, 1.0), minf(tint.b * k, 1.0), c.a)
	return c.lerp(stuff, tint.a)

func build(at: Vector3, door_angle: float, ground_fn: Callable, seed_v: int) -> void:
	center = at
	door = door_angle
	ground = ground_fn
	lumps.seed = seed_v
	lumps.frequency = 0.08
	tone.seed = seed_v + 7
	tone.frequency = 0.25
	build_shell()
	build_needles(seed_v)
	build_door_frame()
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.45)
	light.light_energy = 0.9
	light.omni_range = 15.0
	light.shadow_enabled = false
	add_child(light)
	light.global_position = center + Vector3(0, H * 0.55, 0)

func build_shell() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var keep := {}   # (i, j) -> true for cells that are wall, not doorway
	for i in NT:
		for j in NP:
			var th := (float(i) + 0.5) / NT * TAU
			var ph := (float(j) + 0.5) / NP * PI * 0.5
			var hh := H * cos(ph)
			if not in_door(th, hh):
				keep[Vector2i(i, j)] = true
	var faces := PackedVector3Array()
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outer: bool) -> void:
		for p in [a, b, c, a, c, d]:
			st.set_color(shade(p, outer))
			st.add_vertex(p)
			faces.append(p)
	for i in NT:
		var t0 := float(i) / NT * TAU
		var t1 := float(i + 1) / NT * TAU
		for j in NP:
			if not keep.has(Vector2i(i, j)):
				continue
			var p0 := float(j) / NP * PI * 0.5
			var p1 := float(j + 1) / NP * PI * 0.5
			# Outside, wound to face out; inside, wound to face in.
			quad.call(shell_point(true, t0, p0), shell_point(true, t1, p0), shell_point(true, t1, p1), shell_point(true, t0, p1), true)
			quad.call(shell_point(false, t0, p0), shell_point(false, t0, p1), shell_point(false, t1, p1), shell_point(false, t1, p0), false)
			# Where a neighbour is doorway, close the gap between the two skins.
			if not keep.has(Vector2i((i + 1) % NT, j)):
				quad.call(shell_point(true, t1, p0), shell_point(false, t1, p0), shell_point(false, t1, p1), shell_point(true, t1, p1), true)
			if not keep.has(Vector2i((i + NT - 1) % NT, j)):
				quad.call(shell_point(true, t0, p0), shell_point(true, t0, p1), shell_point(false, t0, p1), shell_point(false, t0, p0), true)
			if j + 1 < NP and not keep.has(Vector2i(i, j + 1)):
				quad.call(shell_point(true, t0, p1), shell_point(true, t1, p1), shell_point(false, t1, p1), shell_point(false, t0, p1), true)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var nt := NoiseTexture2D.new()
	var nn := FastNoiseLite.new()
	nn.noise_type = FastNoiseLite.TYPE_CELLULAR
	nn.frequency = 0.09
	nt.noise = nn
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 6.0
	nt.width = 256
	nt.height = 256
	mat.normal_enabled = true
	mat.normal_texture = nt
	mat.normal_scale = 0.8
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.6, 0.6, 0.6)
	mi.material_override = mat
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)

# A thick lip of packed needles round the doorway, the way the workers build up an entrance. It
# also covers the stepped edge where the doorway is cut out of the shell grid.
func build_door_frame() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := 10
	var steps := 40
	var path: Array = []   # [point, tangent-ish] along the arch, from one foot to the other
	for k in steps + 1:
		var t := -1.0 + 2.0 * float(k) / steps
		var th := door + t * DOOR_HALF * 1.04
		var hh := DOOR_H * 1.03 * sqrt(maxf(0.0, 1.0 - t * t)) + 0.1
		# Between the two skins, at that height: find phi on the outer dome for that height.
		var phi := acos(clampf(hh / H, -1.0, 1.0))
		var po := shell_point(true, th, phi)
		var pi_ := shell_point(false, th, acos(clampf(hh / (H - WALL), -1.0, 1.0)))
		path.append((po + pi_) * 0.5)
	var radius := WALL * 0.85
	var frames: Array = []
	for k in path.size():
		var a: Vector3 = path[maxi(k - 1, 0)]
		var b: Vector3 = path[mini(k + 1, path.size() - 1)]
		var tan := (b - a).normalized()
		var outward := (Vector3(path[k].x - center.x, 0.0, path[k].z - center.z)).normalized()
		var n1 := (outward - tan * outward.dot(tan)).normalized()
		var n2 := tan.cross(n1).normalized()
		var swell := 1.0 + 0.18 * lumps.get_noise_2d(float(k) * 3.0, 11.0)
		var pts: Array = []
		for r in ring:
			var a2 := TAU * r / ring
			pts.append(path[k] + (n1 * cos(a2) * 1.15 + n2 * sin(a2)) * radius * swell)
		frames.append(pts)
	for k in frames.size() - 1:
		for r in ring:
			var a0: Vector3 = frames[k][r]
			var a1: Vector3 = frames[k][(r + 1) % ring]
			var b0: Vector3 = frames[k + 1][r]
			var b1: Vector3 = frames[k + 1][(r + 1) % ring]
			for p in [a0, b0, b1, a0, b1, a1]:
				st.set_color(shade(p, true).darkened(0.1))
				st.add_vertex(p)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)

# Loose needles and twigs scattered over the outside of the dome.
func build_needles(seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	needle_mat = StandardMaterial3D.new()
	needle_mat.vertex_color_use_as_albedo = true
	needle_mat.vertex_color_is_srgb = true
	needle_mat.roughness = 0.9
	for pass_i in 2:
		var twig := pass_i == 1
		var n := TWIGS if twig else NEEDLES
		var bm := BoxMesh.new() if not twig else null
		var cm := CylinderMesh.new() if twig else null
		if twig:
			cm.top_radius = 0.07
			cm.bottom_radius = 0.1
			cm.height = 1.0
			cm.radial_segments = 5
			cm.rings = 1
		else:
			bm.size = Vector3(0.07, 0.05, 1.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = cm if twig else bm
		mm.instance_count = n
		for k in n:
			var th := rng.randf() * TAU
			var ph := acos(rng.randf()) * 0.97   # more round the sides than on top
			var p := shell_point(true, th, ph)
			if in_door(th, H * cos(ph) + 0.6) or (absf(wrapf(th - door, -PI, PI)) < DOOR_HALF * 1.1 and H * cos(ph) < DOOR_H + 0.5):
				p = shell_point(true, th + PI * 0.5, ph)   # keep the doorway clear
			var nrm := (p - (center + Vector3(0, -0.5, 0))).normalized()
			var a := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
			var along := (a - nrm * a.dot(nrm)).normalized()
			if along.length() < 0.1:
				along = nrm.cross(Vector3.UP).normalized()
			along = (along + nrm * rng.randf_range(-0.15, 0.35)).normalized()
			var side := nrm.cross(along).normalized()
			var len := rng.randf_range(1.6, 3.6) if twig else rng.randf_range(0.7, 1.4)
			var b: Basis
			if twig:
				b = Basis(side, along, side.cross(along)) * Basis.from_scale(Vector3(1.0, len, 1.0))
			else:
				b = Basis(side, nrm, along) * Basis.from_scale(Vector3(1.0, 1.0, len))
			mm.set_instance_transform(k, Transform3D(b, p + nrm * 0.05))
			var c := Color(0.5, 0.28, 0.12).lerp(Color(0.75, 0.52, 0.28), rng.randf())
			if rng.randf() < 0.3:
				c = c.darkened(0.45)
			if twig:
				c = Color(0.34, 0.28, 0.22).lerp(Color(0.5, 0.42, 0.33), rng.randf())
			mm.set_instance_color(k, dye(c))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = needle_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if twig else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

## The colony is finished: the thatch dries out grey and the chamber goes dark.
func set_dead() -> void:
	if mat != null:
		mat.albedo_color = Color(0.55, 0.53, 0.5)
	if needle_mat != null:
		needle_mat.albedo_color = Color(0.55, 0.53, 0.5)
	if light != null:
		light.visible = false

## The nest is yours now (rival.gd): the thatch stays as it is, the light inside turns your colony's soft pink, and
## your wine pennant flies from a grass stalk at the top, so you can spot it from far off.
func set_ours() -> void:
	if light != null:
		light.light_color = Color(1.0, 0.6, 0.7)
	if has_node("Pennant"):
		return
	var flag_root := Node3D.new()
	flag_root.name = "Pennant"
	add_child(flag_root)
	var top := shell_point(true, door, 0.0)
	flag_root.global_position = top
	var stalk_mat := StandardMaterial3D.new()
	stalk_mat.albedo_color = Color(0.5, 0.45, 0.25)
	var stalk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.08
	cm.bottom_radius = 0.14
	cm.height = 6.0
	stalk.mesh = cm
	stalk.material_override = stalk_mat
	stalk.position.y = 3.0
	flag_root.add_child(stalk)
	var wine := StandardMaterial3D.new()
	wine.albedo_color = Color("72243E")
	wine.roughness = 0.7
	wine.cull_mode = BaseMaterial3D.CULL_DISABLED
	var flag := MeshInstance3D.new()
	var fm := PrismMesh.new()
	fm.size = Vector3(1.8, 1.2, 0.04)
	flag.mesh = fm
	flag.material_override = wine
	flag.rotation.z = -PI * 0.5
	flag.position = Vector3(0.9, 5.2, 0.0)
	flag_root.add_child(flag)
