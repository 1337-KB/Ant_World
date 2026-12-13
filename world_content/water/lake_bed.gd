class_name LakeBed
extends RefCounted

# What lies on the bottom of a lake, besides the plants (lake_life.gd) and fish:
#   cobbles       little clusters of rounded stones, filmed with brown-green algae on top
#   boulders      the odd big rounded stone, half sunk in the silt, with a coat of algae and moss
#   branches      waterlogged branches lying on the bed, dark and slimy, with a fork or two
#   a sunken log  now and then, half buried, its top furred with algae
#   leaf litter   drifts of old leaves that sank in autumn, brown to black
#   shells        freshwater mussels half buried in the silt (a few gaping, pearly inside) and pond snails
#   stonewort     low bristly green carpets, the first thing to grow on a clear lake bed
# The bed under all this is sand and gravel in the shallows and soft dark silt in the deep (terrain.gd).
# Everything in one region is one mesh, so a lake bed costs a single draw.

static var mat: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.8
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

# Builds the bed of one region. origin is where the mesh sits (the region's middle at height 0).
# spot() gives a random point in the region; ground(x, z) the bed height; share(x, z) how far out from the
# middle of the lake a point is (0 middle, 0.8 the shore); level is the water surface.
# weights: how common each thing is in this kind of lake (lake_types.gd "bed"): cobbles, boulders, branches,
# leaf litter, shells, stonewort.
static func build(parent: Node, origin: Vector3, spot: Callable, ground: Callable, share: Callable, level: float, rng: RandomNumberGenerator, tries: int, weights: Array = [1.0, 0.3, 0.7, 1.1, 0.6, 1.4], log_allowed: Callable = Callable()) -> void:
	var bed := start(origin, spot, ground, share, level, rng, weights, log_allowed)
	part(bed, tries)
	finish(bed, parent)

# The same in pieces, so a lake can make its bed a few tries per step (content.gd region_lake): start() once,
# part() as often as wanted (the dice are rolled in the same order as one build()), then finish().
static func start(origin: Vector3, spot: Callable, ground: Callable, share: Callable, level: float, rng: RandomNumberGenerator, weights: Array = [1.0, 0.3, 0.7, 1.1, 0.6, 1.4], log_allowed: Callable = Callable()) -> Dictionary:
	return {"b": Flora.Builder.new(), "made_log": false, "origin": origin, "spot": spot, "ground": ground, "share": share,
		"level": level, "rng": rng, "weights": weights, "log_allowed": log_allowed}

static func part(bed: Dictionary, tries: int) -> void:
	var b: Flora.Builder = bed["b"]
	var origin: Vector3 = bed["origin"]
	var spot: Callable = bed["spot"]
	var ground: Callable = bed["ground"]
	var share: Callable = bed["share"]
	var level: float = bed["level"]
	var rng: RandomNumberGenerator = bed["rng"]
	var weights: Array = bed["weights"]
	var log_allowed: Callable = bed["log_allowed"]
	var made_log: bool = bed["made_log"]
	for t in tries:
		var sp: Vector2 = spot.call()
		var f: float = share.call(sp.x, sp.y)
		if f > 0.78:
			continue
		var gy: float = ground.call(sp.x, sp.y)
		var depth := level - gy
		if depth < 0.6:
			continue
		var at := Vector3(sp.x, gy, sp.y) - origin
		var gnd := func(x: float, z: float) -> float: return float(ground.call(x + origin.x, z + origin.z)) - origin.y
		var shallow := f > 0.6
		var w := weights.duplicate()
		if shallow:
			w[0] = float(w[0]) * 2.0   # stones are washed bare in the shallows
		match LakeTypes.weighted(w, rng.randf()):
			0: cobbles(b, at, gnd, rng)
			1: boulder(b, at, rng)
			2:
				if not made_log and depth > 1.5 and rng.randf() < 0.12 and (not log_allowed.is_valid() or log_allowed.call(sp.x, sp.y)):
					sunken_log(b, at, gnd, rng)
					made_log = true
				else:
					branch(b, at, gnd, rng)
			3: leaf_litter(b, at, gnd, rng, shallow)
			4: shells(b, at, gnd, rng)
			_: stonewort(b, at, gnd, rng)
	bed["made_log"] = made_log

static func finish(bed: Dictionary, parent: Node) -> void:
	var b: Flora.Builder = bed["b"]
	if b.verts.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = b.build()
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = bed["origin"]

static func h(x: float) -> float:
	return FloraModels.hash1(x)

# Algae film: stones and wood are greener and browner on top, where the light reaches.
static func algae(c: Color, up: float, amount: float) -> Color:
	return c.lerp(Color(0.3, 0.32, 0.14), clampf(up, 0.0, 1.0) * amount)

static func stone(b: Flora.Builder, pos: Vector3, size: Vector3, rng: RandomNumberGenerator, film: float) -> void:
	var g := rng.randf_range(0.3, 0.5)
	var base := Color(g, g * 0.97, g * 0.9)
	if rng.randf() < 0.25:
		base = Color(g * 1.1, g * 0.92, g * 0.75)   # a rusty one
	var seed := rng.randf() * 100.0
	var bas := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(1, 0, 0), rng.randf_range(-0.2, 0.2))
	FloraModels.grid(b, 6, 10, true, true,
		func(u: float, v: float) -> Vector3:
			var th := u * PI
			var a := v * TAU
			var bump := 1.0 + 0.1 * sin(a * 3.0 + seed) * sin(th * 2.0 + seed) + 0.05 * sin(a * 5.0 + th * 3.0 + seed)
			var p := Vector3(sin(th) * cos(a) * size.x, -cos(th) * size.y, sin(th) * sin(a) * size.z) * bump
			return pos + bas * p,
		func(u: float, v: float) -> Color:
			var up := -cos(u * PI)
			var speck := 0.08 * sin(v * 37.0 + u * 23.0 + seed) * sin(u * 31.0 - v * 13.0)
			return algae(base.darkened(speck), up, film * (0.6 + 0.4 * h(seed + floorf(v * 4.0)))))

static func cobbles(b: Flora.Builder, at: Vector3, gnd: Callable, rng: RandomNumberGenerator) -> void:
	for i in rng.randi_range(3, 8):
		var p := at + Vector3(rng.randf_range(-1.2, 1.2), 0.0, rng.randf_range(-1.2, 1.2))
		var s := rng.randf_range(0.12, 0.32)
		p.y = float(gnd.call(p.x, p.z)) + s * 0.25
		stone(b, p, Vector3(s * rng.randf_range(1.0, 1.5), s * rng.randf_range(0.55, 0.8), s), rng, 0.6)

static func boulder(b: Flora.Builder, at: Vector3, rng: RandomNumberGenerator) -> void:
	var s := rng.randf_range(0.6, 1.3)
	stone(b, at + Vector3(0, s * 0.15, 0), Vector3(s * rng.randf_range(1.0, 1.4), s * 0.7, s), rng, 0.85)
	# Fur of algae on the top.
	for i in 40:
		var gp := FloraModels.golden(i, 40, s * 0.75)
		FloraModels.spike(b, at + Vector3(gp.x, s * 0.15 + s * 0.62 * (1.0 - gp.length_squared() / (s * s)), gp.y), Vector3(0.2 * (h(float(i)) - 0.5), 1.0, 0.2 * (h(float(i) * 3.0) - 0.5)),
			0.08 + 0.06 * h(float(i) * 7.0), 0.015, Color(0.28, 0.33, 0.12).lerp(Color(0.4, 0.38, 0.16), h(float(i) * 5.0)), 3)

static func branch(b: Flora.Builder, at: Vector3, gnd: Callable, rng: RandomNumberGenerator) -> void:
	var length := rng.randf_range(1.6, 3.4)
	var a := rng.randf() * TAU
	var dir := Vector3(cos(a), 0.0, sin(a))
	var r0 := rng.randf_range(0.05, 0.1)
	var wood := Color(0.17, 0.13, 0.09)
	var pts: Array = []
	for k in 5:
		var p := at + dir * (length * float(k) / 4.0) + dir.cross(Vector3.UP) * 0.15 * sin(float(k) * 1.7 + a)
		p.y = float(gnd.call(p.x, p.z)) + r0 * 0.6
		pts.append(p)
	FloraModels.tube(b, pts, r0, r0 * 0.5, algae(wood, 0.6, 0.4), algae(wood, 0.4, 0.3), 6, 8)
	# A fork or two.
	for k in rng.randi_range(1, 2):
		var from: Vector3 = pts[1 + k]
		var side := (1.0 if k == 0 else -1.0) * rng.randf_range(0.5, 0.9)
		var fd := dir.rotated(Vector3.UP, side)
		var to := from + fd * rng.randf_range(0.5, 1.0)
		to.y = float(gnd.call(to.x, to.z)) + r0 * 0.4 + rng.randf_range(0.0, 0.25)
		FloraModels.tube(b, [from, from.lerp(to, 0.5) + Vector3(0, 0.05, 0), to], r0 * 0.55, r0 * 0.25, wood, wood.lightened(0.05), 5, 3)

static func sunken_log(b: Flora.Builder, at: Vector3, gnd: Callable, rng: RandomNumberGenerator) -> void:
	var length := rng.randf_range(5.0, 8.0)
	var a := rng.randf() * TAU
	var dir := Vector3(cos(a), 0.0, sin(a))
	var r := rng.randf_range(0.4, 0.6)
	var bark := Color(0.16, 0.12, 0.08)
	var pts: Array = []
	for k in 6:
		var p := at + dir * (length * (float(k) / 5.0 - 0.5))
		p.y = float(gnd.call(p.x, p.z)) + r * 0.45   # half sunk in the silt
		pts.append(p)
	FloraModels.tube(b, pts, r, r * 0.85, algae(bark, 0.7, 0.5), algae(bark, 0.7, 0.45), 12, 12)
	# The broken end shows paler wood.
	var tip: Vector3 = pts[5]
	FloraModels.blob(b, tip + dir * 0.02, Vector3(r * 0.8, r * 0.8, 0.06), Color(0.3, 0.23, 0.15), 10, 3, Basis(Vector3.UP, -a + PI * 0.5))
	# Algae streaming from the top along its length.
	for i in 70:
		var t := h(float(i) * 1.3)
		var p: Vector3 = (pts[0] as Vector3).lerp(pts[5], t)
		var side := dir.cross(Vector3.UP) * (h(float(i) * 2.9) - 0.5) * r * 1.2
		FloraModels.spike(b, p + side + Vector3(0, r * 0.85, 0), Vector3(0.3 * (h(float(i) * 4.4) - 0.5), 1.0, 0.3 * (h(float(i) * 6.6) - 0.5)),
			0.12 + 0.12 * h(float(i) * 8.0), 0.018, Color(0.27, 0.32, 0.12).lerp(Color(0.38, 0.4, 0.16), h(float(i) * 9.0)), 3)

static func leaf_litter(b: Flora.Builder, at: Vector3, gnd: Callable, rng: RandomNumberGenerator, shallow: bool) -> void:
	for i in rng.randi_range(12, 28):
		var p := at + Vector3(rng.randf_range(-1.6, 1.6), 0.0, rng.randf_range(-1.6, 1.6))
		p.y = float(gnd.call(p.x, p.z)) + 0.02 + 0.01 * float(i % 3)
		var a := rng.randf() * TAU
		var c := Color(0.46, 0.3, 0.14).lerp(Color(0.2, 0.14, 0.08), rng.randf() * (0.5 if shallow else 0.8))
		var shape := FloraModels.LOBED if rng.randf() < 0.5 else FloraModels.OVATE
		FloraModels.leaf(b, p, Vector3(cos(a), 0.0, sin(a)), rng.randf_range(0.4, 0.7), rng.randf_range(0.22, 0.36), shape, -0.02, 0.02, c, c.darkened(0.15), 0.05, 0.02, null, 4, 3)

static func shells(b: Flora.Builder, at: Vector3, gnd: Callable, rng: RandomNumberGenerator) -> void:
	for i in rng.randi_range(2, 5):
		var p := at + Vector3(rng.randf_range(-0.8, 0.8), 0.0, rng.randf_range(-0.8, 0.8))
		p.y = float(gnd.call(p.x, p.z))
		var a := rng.randf() * TAU
		if rng.randf() < 0.7:
			# A freshwater mussel: a long dark oval, tipped up and half buried.
			var size := rng.randf_range(0.07, 0.12)
			var bas := Basis(Vector3.UP, a) * Basis(Vector3(0, 0, 1), rng.randf_range(0.4, 1.1))
			var shell_c := Color(0.16, 0.14, 0.09).lerp(Color(0.3, 0.26, 0.14), rng.randf())
			var lines := func(u: float, v: float, c: Color) -> Color: return c.darkened(0.15 * absf(sin(u * 30.0)))
			FloraModels.grid(b, 6, 10, true, true,
				func(u: float, v: float) -> Vector3:
					var th := u * PI
					var ph := v * TAU
					return p + bas * Vector3(sin(th) * cos(ph) * size * 2.2, -cos(th) * size, sin(th) * sin(ph) * size * 0.7),
				func(u: float, v: float) -> Color: return lines.call(u, v, shell_c))
			if rng.randf() < 0.3:
				# Gaping: the pale pearly inside shows.
				FloraModels.blob(b, p + bas * Vector3(0, size * 0.8, 0), Vector3(size * 1.9, 0.02, size * 0.55), Color(0.78, 0.76, 0.8), 8, 2, bas)
		else:
			# A pond snail: a small pointed spiral, lying on its side.
			var size := rng.randf_range(0.06, 0.1)
			var c := Color(0.36, 0.28, 0.16).darkened(0.3 * rng.randf())
			var bas := Basis(Vector3.UP, a) * Basis(Vector3(0, 0, 1), PI * 0.5 - 0.3)
			for k in 4:
				var s := size * (1.0 - 0.22 * float(k))
				FloraModels.blob(b, p + Vector3(0, size * 0.7, 0) + bas * Vector3(0, s * 1.2 * float(k) * 0.8, 0), Vector3(s, s * 0.9, s), c.lightened(0.05 * float(k)), 8, 4, bas)

static func stonewort(b: Flora.Builder, at: Vector3, gnd: Callable, rng: RandomNumberGenerator) -> void:
	var r := rng.randf_range(0.6, 1.3)
	var n := int(r * r * 130.0)
	var base := Color(0.24, 0.32, 0.14).lerp(Color(0.33, 0.37, 0.2), rng.randf())
	for i in n:
		var gp := FloraModels.golden(i, n, r)
		var edge := gp.length() / r
		var p := at + Vector3(gp.x + 0.08 * (h(float(i)) - 0.5), 0.0, gp.y + 0.08 * (h(float(i) * 2.0) - 0.5))
		p.y = float(gnd.call(p.x, p.z))
		var tall := (0.12 + 0.22 * h(float(i) * 3.3)) * (1.0 - 0.6 * edge * edge)
		var dir := Vector3(0.35 * (h(float(i) * 4.1) - 0.5), 1.0, 0.35 * (h(float(i) * 5.2) - 0.5))
		var c := base.lerp(Color(0.42, 0.42, 0.26), 0.3 * h(float(i) * 6.1))
		FloraModels.spike(b, p, dir, tall, 0.02, c, 3)
		# The whorl of short side branches near the top that gives stonewort its bristly look.
		if i % 3 == 0:
			var top := p + dir.normalized() * tall * 0.75
			for k in 3:
				var ka := float(k) * TAU / 3.0 + float(i)
				FloraModels.spike(b, top, Vector3(cos(ka), 0.5, sin(ka)), tall * 0.3, 0.008, c, 3)
