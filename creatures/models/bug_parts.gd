class_name BugParts
extends RefCounted

# Shared tools for building creature bodies in code: materials, smooth lofted shapes, jointed legs
# placed by inverse kinematics, gaits, antennae and hairs. The ant and termite models have their own
# copies of some of this; every other creature model (spider, beetle, centipede, worm, firefly,
# dragonfly, fish) is built from these.
#
# Conventions: a creature faces -Z, up is +Y. Shapes are lofted along Z from cross-sections.

# ---------- Mesh cache ----------
# Every creature of a kind has the same body, so its meshes are built once and shared. A model wraps
# its building in begin("name") ... end(); inside, the n-th mesh built gets the key "name:n", and a
# later build of the same model reuses it. (Only the legs' poses differ between creatures, and those
# are node transforms, not meshes.) The order of building must not depend on anything but the name.

static var _cache := {}
static var _prefix := ""
static var _n := 0

static func begin(prefix: String) -> void:
	_prefix = prefix
	_n = 0

static func end() -> void:
	_prefix = ""

static func _key() -> String:
	if _prefix == "":
		return ""
	_n += 1
	return "%s:%d" % [_prefix, _n]

# ---------- Materials ----------

static var _pits: NoiseTexture2D
static var _scales: NoiseTexture2D

# Fine pits in a shell, as a normal map.
static func pits() -> NoiseTexture2D:
	if _pits == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		n.frequency = 0.045
		_pits = NoiseTexture2D.new()
		_pits.noise = n
		_pits.seamless = true
		_pits.as_normal_map = true
		_pits.bump_strength = 3.0
	return _pits

# Overlapping fish scales, as a normal map.
static func scales() -> NoiseTexture2D:
	if _scales == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.frequency = 0.06
		_scales = NoiseTexture2D.new()
		_scales.noise = n
		_scales.seamless = true
		_scales.as_normal_map = true
		_scales.bump_strength = 5.0
	return _scales

# A hard shell. Vertex colours multiply the base colour.
static func chitin(color: Color, rough: float = 0.45, coat: float = 0.3, metal: float = 0.0, detail: float = 7.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true   # vertex colours are written as normal (sRGB) colours
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = 0.4
	if coat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = coat
		m.clearcoat_roughness = 0.3
	m.normal_enabled = true
	m.normal_texture = pits()
	m.normal_scale = 0.3
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * detail
	m.rim_enabled = true
	m.rim = 0.15
	m.rim_tint = 0.5
	return m

# Soft, living skin that light shines into (worms, membranes, gills).
static func soft(color: Color, rough: float = 0.4, sss: float = 0.35, wet: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = sss
	m.backlight_enabled = true
	m.backlight = Color(color.r * 0.5, color.g * 0.35, color.b * 0.3)
	if wet > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = wet
		m.clearcoat_roughness = 0.12
	m.rim_enabled = true
	m.rim = 0.12
	return m

# Glossy eyes. glow > 0 adds a faint eyeshine.
static func eye(color: Color, glow: Color = Color.BLACK, glow_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.12
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.05
	if glow_energy > 0.0:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = glow_energy
	return m

static func hair_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = color * 0.5
	return m

# A see-through membrane (wings, fins). Vertex colour alpha sets how see-through each part is.
static func membrane(color: Color, alpha: float = 0.35) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.25
	m.metallic_specular = 0.6
	m.backlight_enabled = true
	m.backlight = Color(color.r * 0.5, color.g * 0.5, color.b * 0.5)
	return m

# ---------- Shapes ----------

static func add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

# The general shape builder. Rings run from t = 0 to 1:
#   center(t) -> Vector3      where the ring's middle is
#   size(t) -> Vector2        half width and half height
#   bump(t, a) -> float       radius multiplier at angle a (0 = +X, PI/2 = up); return 1.0 for none
#   paint(t, a) -> Color      vertex colour
# power > 2 makes cross-sections boxier.
static func shape(steps: int, around: int, center: Callable, size: Callable, bump: Callable, paint: Callable, power: float = 2.0) -> ArrayMesh:
	var key := _key()
	if key != "" and _cache.has(key):
		return _cache[key]
	var mesh := _shape(steps, around, center, size, bump, paint, power)
	if key != "":
		_cache[key] = mesh
	return mesh

static func _shape(steps: int, around: int, center: Callable, size: Callable, bump: Callable, paint: Callable, power: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := 2.0 / power
	var c0: Vector3 = center.call(0.0)
	var c1: Vector3 = center.call(1.0)
	for i in steps + 1:
		var t := float(i) / float(steps)
		var c: Vector3 = center.call(t)
		var s: Vector2 = size.call(t)
		var rx := maxf(s.x, 0.0004)
		var ry := maxf(s.y, 0.0004)
		for j in around:
			var a := TAU * float(j) / float(around)
			var ca := cos(a)
			var sa := sin(a)
			var k: float = bump.call(t, a)
			st.set_color(paint.call(t, a))
			st.add_vertex(c + Vector3(signf(ca) * pow(absf(ca), e) * rx * k, signf(sa) * pow(absf(sa), e) * ry * k, 0.0))
	var dz0 := c0.z - (center.call(1.0 / float(steps)) as Vector3).z
	var dz1 := c1.z - (center.call(1.0 - 1.0 / float(steps)) as Vector3).z
	st.set_color(paint.call(0.0, PI * 0.5))
	st.add_vertex(c0 + Vector3(0, 0, dz0 * 0.35))
	st.set_color(paint.call(1.0, PI * 0.5))
	st.add_vertex(c1 + Vector3(0, 0, dz1 * 0.35))
	var n := steps + 1
	var pa := n * around
	var pb := pa + 1
	var flip := c1.z > c0.z
	var tris := PackedInt32Array()
	for i in n - 1:
		for j in around:
			var a := i * around + j
			var b := i * around + (j + 1) % around
			var c := (i + 1) * around + j
			var d := (i + 1) * around + (j + 1) % around
			tris.append_array([a, b, c, b, d, c])
	for j in around:
		var base := (n - 1) * around
		tris.append_array([pa, (j + 1) % around, j, pb, base + j, base + (j + 1) % around])
	for t in range(0, tris.size(), 3):
		if flip:
			st.add_index(tris[t]); st.add_index(tris[t + 2]); st.add_index(tris[t + 1])
		else:
			st.add_index(tris[t]); st.add_index(tris[t + 1]); st.add_index(tris[t + 2])
	st.generate_normals()
	return st.commit()

static func one(_t: float, _a: float) -> float:
	return 1.0

# An ellipsoid (pointing along Z) in one colour.
static func ellipsoid(rx: float, ry: float, rz: float, col: Color, around: int = 16, steps: int = 12, power: float = 2.0) -> ArrayMesh:
	return shape(steps, around,
		func(t: float) -> Vector3: return Vector3(0, 0, lerpf(rz, -rz, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * t), 0.0))
			return Vector2(rx * r, ry * r),
		one, func(_t: float, _a: float) -> Color: return col, power)

# A limb segment of `length` along -Z from its origin, rounded at both ends.
# radius(t) via keys [t, r, ...]. bands > 0 paints alternating stripes of col and col_b along it.
# beads > 0 makes it a chain of that many swellings (tarsi, antennae).
static func limb(length: float, radius_keys: Array, col: Color, col_b: Color = Color(-1, 0, 0), bands: int = 0, beads: int = 0, steps: int = 12, around: int = 9, flat: float = 1.0, pinch: float = 0.5) -> ArrayMesh:
	var alt := col if col_b.r < 0.0 else col_b
	return shape(steps, around,
		func(t: float) -> Vector3: return Vector3(0, 0, -length * t),
		func(t: float) -> Vector2:
			var r := AntModel.curve(radius_keys, t)
			if beads > 0:
				var f := fposmod(t * float(beads), 1.0)
				r *= 0.88 + 0.16 * sin(PI * pow(f, 0.7))
			r *= lerpf(pinch, 1.0, sqrt(clampf(minf(t, 1.0 - t) * 12.0, 0.0, 1.0)))
			return Vector2(r, r * flat),
		one,
		func(t: float, _a: float) -> Color:
			if bands > 0 and int(floor(t * float(bands * 2))) % 2 == 1:
				return alt
			return col)

# ---------- Legs ----------

# Which way the last leg segment (the foot) points: outward from the hip, tipped down by `drop` radians.
static func foot_dir(hip: Vector3, foot: Vector3, drop: float) -> Vector3:
	var flat := Vector3(foot.x - hip.x, 0.0, foot.z - hip.z)
	if flat.length() < 0.0001:
		flat = Vector3.RIGHT
	return (flat.normalized() * cos(drop) + Vector3.DOWN * sin(drop)).normalized()

static func place(node: Node3D, a: Vector3, b: Vector3) -> void:
	AntModel.place(node, a, b)

# Builds a three-part leg (upper, lower, foot), each a separate mesh under `parent`, and finds its
# resting foot spot on the ground. Returns the leg dictionary used by solve() and gait().
#   hip      where the upper segment starts (in parent space)
#   out      direction the leg reaches across the ground
#   lens     [upper, lower, foot] lengths
#   radii    [upper keys, lower keys, foot keys]  (see limb())
#   paint    {"col", "alt", "bands", "joint"} colours
#   opts     {"ground", "reach", "drop", "up", "outward", "foot_beads", "phase", "side"}
static func make_leg(parent: Node3D, mat: Material, hip: Vector3, out: Vector3, lens: Array, radii: Array, paint: Dictionary, opts: Dictionary) -> Dictionary:
	var col: Color = paint.get("col", Color.WHITE)
	var alt: Color = paint.get("alt", col)
	var bands: int = paint.get("bands", 0)
	var l1: float = lens[0]
	var l2: float = lens[1]
	var l3: float = lens[2]
	var upper := add(parent, limb(l1, radii[0], col, alt, bands, 0, 12, 9, 0.9), mat)
	var lower := add(parent, limb(l2, radii[1], col, alt, bands, 0, 12, 9), mat)
	var foot_mesh := add(parent, limb(l3, radii[2], col, alt, bands, int(opts.get("foot_beads", 0)), 16, 7, 1.0, 0.6), mat)
	var ground: float = opts.get("ground", 0.0)
	var reach: float = opts.get("reach", 0.78)
	var drop: float = opts.get("drop", 0.4)
	var flat_out := Vector3(out.x, 0.0, out.z).normalized()
	var lo := 0.02
	var hi := (l1 + l2 + l3) * 1.2
	for it in 26:
		var mid := (lo + hi) * 0.5
		var foot := Vector3(hip.x, ground, hip.z) + flat_out * mid
		var ankle := foot - foot_dir(hip, foot, drop) * l3
		if hip.distance_to(ankle) > reach * (l1 + l2):
			hi = mid
		else:
			lo = mid
	var rest := Vector3(hip.x, ground, hip.z) + flat_out * lo
	return {"hip": hip, "rest": rest, "foot": rest, "l1": l1, "l2": l2, "l3": l3, "drop": drop,
		"up": float(opts.get("up", 1.0)), "outward": float(opts.get("outward", 0.6)),
		"phase": float(opts.get("phase", 0.0)), "side": float(opts.get("side", signf(out.x))),
		"upper": upper, "lower": lower, "foot_mesh": foot_mesh}

# Bends a leg so its foot lands on `foot`: two-bone inverse kinematics for the upper and lower parts,
# with the knee pushed up and outward.
static func solve(leg: Dictionary, foot: Vector3) -> void:
	var hip: Vector3 = leg["hip"]
	var l1: float = leg["l1"]
	var l2: float = leg["l2"]
	var l3: float = leg["l3"]
	var fd := foot_dir(hip, foot, float(leg["drop"]))
	var ankle := foot - fd * l3
	var to := ankle - hip
	var d := to.length()
	var dir := to / maxf(d, 0.0001)
	d = clampf(d, absf(l1 - l2) + 0.01, (l1 + l2) * 0.995)
	ankle = hip + dir * d
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var outward := Vector3(foot.x - hip.x, 0.0, foot.z - hip.z).normalized()
	var pole := Vector3.UP * float(leg["up"]) + outward * float(leg["outward"])
	var perp := pole - dir * pole.dot(dir)
	if perp.length() < 0.0001:
		perp = Vector3.UP
	var knee := hip + dir * a + perp.normalized() * h
	place(leg["upper"], hip, knee)
	place(leg["lower"], knee, ankle)
	place(leg["foot_mesh"], ankle, ankle + fd * l3)

# Moves every leg one frame through its step cycle and solves it.
#   phase    the gait clock in cycles (each leg adds its own "phase" offset)
#   drive    0 (standing) to 1 (walking); stride and lift scale with it
static func gait(legs: Array, phase: float, drive: float, duty: float, stride: float, lift: float, delta: float) -> void:
	for leg: Dictionary in legs:
		var rest: Vector3 = leg["rest"]
		var target := rest
		if drive > 0.01:
			var c := fposmod(phase + float(leg["phase"]), 1.0)
			var dz := 0.0
			var up := 0.0
			if c < duty:
				dz = lerpf(-0.5, 0.5, c / duty)
			else:
				var s := (c - duty) / (1.0 - duty)
				dz = lerpf(0.5, -0.5, smoothstep(0.0, 1.0, s))
				up = sin(PI * s)
			target = rest + Vector3(0, up * lift * clampf(drive, 0.4, 1.0), dz * stride * clampf(drive, 0.0, 1.0))
		var cur: Vector3 = leg["foot"]
		cur = cur.lerp(target, clampf(delta * 28.0, 0.0, 1.0)) if delta > 0.0 else target
		leg["foot"] = cur
		solve(leg, cur)

# Gait clock speed: how many step cycles per second keep the feet from sliding at this speed.
static func step_rate(speed: float, stride: float, duty: float, max_rate: float = 6.0) -> float:
	return clampf(speed * duty / maxf(stride, 0.001), 0.0, max_rate)

# ---------- Antennae and hairs ----------

# Lays a chain of segment meshes from `start`, each bending by `bend` (pitch, yaw) from the last.
static func chain(segs: Array, lens: Array, start: Vector3, yaw: float, pitch: float, side: float, bend_pitch: float, bend_yaw: float) -> void:
	var p := start
	for k in segs.size():
		var d := Vector3(sin(yaw) * cos(pitch) * side, sin(pitch), -cos(yaw) * cos(pitch))
		var q := p + d * float(lens[k])
		place(segs[k], p, q)
		p = q
		pitch += bend_pitch
		yaw += bend_yaw

# Many short hairs. sample(rng) returns [position, direction] for one hair.
static func hairs(parent: Node3D, count: int, sample: Callable, length_min: float, length_max: float, mat: Material, width: float = 1.0, seed_v: int = 1) -> MultiMeshInstance3D:
	var key := _key()
	if key != "" and _cache.has(key):
		var cached := MultiMeshInstance3D.new()
		cached.multimesh = _cache[key]
		cached.material_override = mat
		cached.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(cached)
		return cached
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = AntModel.hair_mesh()
	mm.instance_count = count
	for h in count:
		var s: Array = sample.call(rng)
		var pos: Vector3 = s[0]
		var dir: Vector3 = (s[1] as Vector3).normalized()
		var xb := dir.cross(Vector3.FORWARD)
		if xb.length() < 0.1:
			xb = dir.cross(Vector3.RIGHT)
		xb = xb.normalized()
		var zb := xb.cross(dir).normalized()
		mm.set_instance_transform(h, Transform3D(Basis(xb * width, dir * rng.randf_range(length_min, length_max), zb * width), pos))
	if key != "":
		_cache[key] = mm
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi

# A flat membrane (wing or fin) from an outline: points in the XZ plane (x outward, z along the
# body), fanned from the first point. alpha_fn(p) -> Color sets colour and see-through per vertex.
static func sheet(outline: PackedVector2Array, paint: Callable, thickness: float = 0.0) -> ArrayMesh:
	var key := _key()
	if key != "" and _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Vector2.ZERO
	for p in outline:
		c += p
	c /= float(outline.size())
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		for p: Vector2 in [c, a, b]:
			st.set_normal(Vector3.UP)
			st.set_color(paint.call(p))
			st.add_vertex(Vector3(p.x, 0.0, p.y))
	var mesh := st.commit()
	if key != "":
		_cache[key] = mesh
	return mesh
