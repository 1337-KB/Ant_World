class_name WebLook
extends RefCounted

# How spider silk looks: fine, slightly glossy threads, never solid shapes. Three pieces, each built once
# and shared:
#   bolus    the glob the Broodmother spits: a loose tangle of looping threads with long strands
#            streaming out behind it, beaded with sticky droplets
#   sheet    a web on the ground: threads fanning out from a dense middle, cross threads strung between
#            them at uneven gaps, the middle lifted a little, beaded with droplets
#   wrap     the threads bound round you when a glob hits: loops wound every which way round your body,
#            and a few strands tying you to the ground
# Each user gets its own copy of the material so it can fade on its own.

static var bolus: ArrayMesh
static var sheets: Array = []
static var wrap: ArrayMesh
static var base_mat: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if base_mat == null:
		base_mat = StandardMaterial3D.new()
		base_mat.vertex_color_use_as_albedo = true
		base_mat.vertex_color_is_srgb = true
		base_mat.albedo_color = Color(1, 1, 1, 0.75)
		base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		base_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		base_mat.roughness = 0.25
		base_mat.metallic_specular = 0.8
		base_mat.rim_enabled = true            # threads light up along their edges against the light
		base_mat.rim = 0.6
		base_mat.emission_enabled = true       # a faint sheen so a web still shows at dusk
		base_mat.emission = Color(0.55, 0.57, 0.6)
		base_mat.emission_energy_multiplier = 0.12
		base_mat.shadow_receive = false
	var m := base_mat.duplicate() as StandardMaterial3D
	return m

static func instance(mesh: ArrayMesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# Sets how see-through a web is (1 fresh, 0 gone).
static func fade(mi: MeshInstance3D, amount: float) -> void:
	var m := mi.material_override as StandardMaterial3D
	if m != null:
		m.albedo_color.a = 0.75 * clampf(amount, 0.0, 1.0)
		m.emission_energy_multiplier = 0.12 * clampf(amount, 0.0, 1.0)

const SILK := Color(0.9, 0.9, 0.88)
const SILK_DIM := Color(0.74, 0.75, 0.74)

static func thread(b: Flora.Builder, pts: Array, r: float, c: Color = SILK) -> void:
	FloraModels.tube(b, pts, r, r * 0.8, c, c.darkened(0.1), 3, maxi(pts.size() * 2, 4))

static func droplet(b: Flora.Builder, p: Vector3, r: float) -> void:
	FloraModels.blob(b, p, Vector3(r, r * 0.9, r), Color(0.95, 0.96, 0.98), 6, 3)

static func rnd(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()

# The spat glob, flying toward -z: a tangle about 0.7 across, its strands trailing out behind (+z).
static func bolus_mesh() -> ArrayMesh:
	if bolus != null:
		return bolus
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var b := Flora.Builder.new()
	# Looping threads wound round and round a loose core.
	for s in 30:
		var n := rnd(rng)
		var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := n.cross(u)
		var r := rng.randf_range(0.12, 0.34)
		var start := rng.randf() * TAU
		var turn := rng.randf_range(1.2, 2.4) * PI
		var pts: Array = []
		for k in 9:
			var a := start + turn * float(k) / 8.0
			var wob := 1.0 + 0.25 * sin(a * 3.0 + float(s))
			pts.append((u * cos(a) + v * sin(a)) * r * wob + n * rng.randf_range(-0.05, 0.05))
		thread(b, pts, 0.008)
	# Strands streaming out behind, waving, thinning to nothing.
	for s in 12:
		var from := rnd(rng) * 0.2
		var length := rng.randf_range(0.7, 1.8)
		var side := rnd(rng) * 0.12
		var pts: Array = []
		for k in 7:
			var t := float(k) / 6.0
			pts.append(from + Vector3(0, 0, length * t) + side * sin(t * PI * 1.5) * t + Vector3(0, -0.15 * t * t, 0))
		FloraModels.tube(b, pts, 0.007, 0.002, SILK, SILK_DIM, 3, 10)
	for i in 14:
		droplet(b, rnd(rng) * rng.randf_range(0.1, 0.3), rng.randf_range(0.02, 0.035))
	bolus = b.build()
	return bolus

# A web on the ground, radius about 1 (scaled to the patch): a few variants.
static func sheet_mesh(variant: int) -> ArrayMesh:
	while sheets.size() <= variant:
		sheets.append(null)
	if sheets[variant] != null:
		return sheets[variant]
	var rng := RandomNumberGenerator.new()
	rng.seed = 300 + variant * 17
	var b := Flora.Builder.new()
	var spokes := 13 + variant % 4
	var lift := 0.1
	var height := func(d: float) -> float: return lift * (1.0 - d * d) + 0.015
	var ends: Array = []
	var angles: Array = []
	for i in spokes:
		var a := (float(i) + rng.randf_range(-0.3, 0.3)) * TAU / float(spokes)
		var reach := rng.randf_range(0.8, 1.05)
		angles.append(a)
		ends.append(reach)
		var pts: Array = []
		for k in 5:
			var d := reach * float(k) / 4.0
			pts.append(Vector3(cos(a) * d, height.call(d), sin(a) * d))
		thread(b, pts, 0.007)
	# Cross threads at uneven gaps between neighbouring spokes, sagging a touch between them.
	for i in spokes:
		var j := (i + 1) % spokes
		var a0: float = angles[i]
		var a1: float = angles[j] + (TAU if j == 0 else 0.0)
		var lim := minf(float(ends[i]), float(ends[j]))
		var d := rng.randf_range(0.06, 0.12)
		while d < lim:
			if rng.randf() < 0.85:   # some are broken
				var p0 := Vector3(cos(a0) * d, height.call(d), sin(a0) * d)
				var d1 := d * rng.randf_range(0.92, 1.08)
				var p1 := Vector3(cos(a1) * d1, height.call(d1), sin(a1) * d1)
				var mid := (p0 + p1) * 0.5 - Vector3(0, 0.012, 0)
				thread(b, [p0, mid, p1], 0.005, SILK_DIM)
			d += rng.randf_range(0.07, 0.16)
	# A dense tangle in the middle.
	for s in 16:
		var pts: Array = []
		var a := rng.randf() * TAU
		for k in 5:
			var aa := a + float(k) * rng.randf_range(0.6, 1.4)
			var d := rng.randf_range(0.02, 0.16)
			pts.append(Vector3(cos(aa) * d, height.call(d) + rng.randf_range(-0.01, 0.02), sin(aa) * d))
		thread(b, pts, 0.005)
	# A few long guy lines out to the ground beyond the edge.
	for i in 4:
		var a := rng.randf() * TAU
		var d0 := rng.randf_range(0.3, 0.6)
		thread(b, [Vector3(cos(a) * d0, height.call(d0), sin(a) * d0), Vector3(cos(a) * 1.3, 0.0, sin(a) * 1.3)], 0.005, SILK_DIM)
	for i in 26:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.95
		droplet(b, Vector3(cos(a) * d, height.call(d), sin(a) * d), rng.randf_range(0.012, 0.022))
	sheets[variant] = b.build()
	return sheets[variant]

# The threads bound round a stuck ant. Ant space: it faces -z, about 1.2 long, its back about 0.5 up.
static func wrap_mesh() -> ArrayMesh:
	if wrap != null:
		return wrap
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	var b := Flora.Builder.new()
	var centre := Vector3(0, 0.32, 0.05)
	var radii := Vector3(0.42, 0.3, 0.75)
	# Loops wound round the body, mostly round its length, some slanting.
	for s in 34:
		var tilt := rng.randf_range(-0.9, 0.9)
		var yaw := rng.randf_range(-0.5, 0.5)
		var along := rng.randf_range(-0.8, 0.8)
		var bas := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		var start := rng.randf() * TAU
		var turn := rng.randf_range(1.3, 2.1) * PI
		var pts: Array = []
		for k in 11:
			var a := start + turn * float(k) / 10.0
			var shrink := sqrt(maxf(0.15, 1.0 - along * along))
			var p := Vector3(cos(a) * radii.x * shrink, sin(a) * radii.y * shrink, 0.0) * rng.randf_range(1.0, 1.15)
			p = bas * p + Vector3(0, 0, along * radii.z)
			pts.append(centre + p)
		thread(b, pts, 0.007)
	# Strands tying you down to the ground around you.
	for i in 9:
		var a := float(i) * TAU / 9.0 + rng.randf_range(-0.3, 0.3)
		var on_body := centre + Vector3(cos(a) * radii.x * 0.8, rng.randf_range(0.0, 0.2), sin(a) * radii.z * 0.7)
		var ground := Vector3(cos(a) * rng.randf_range(0.9, 1.4), 0.0, sin(a) * rng.randf_range(1.0, 1.6))
		thread(b, [on_body, on_body.lerp(ground, 0.5) + Vector3(0, 0.05, 0), ground], 0.006, SILK_DIM)
	# A few clumps of sticky tangle where the glob burst.
	for i in 5:
		var p := centre + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.1, 0.3), rng.randf_range(-0.5, 0.5))
		for s in 5:
			var n := rnd(rng)
			var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
			var v := n.cross(u)
			var pts: Array = []
			for k in 6:
				var a := float(k) * 1.2 + float(s)
				pts.append(p + (u * cos(a) + v * sin(a)) * 0.08)
			thread(b, pts, 0.006)
	for i in 18:
		var a := rng.randf() * TAU
		var along := rng.randf_range(-0.7, 0.7)
		droplet(b, centre + Vector3(cos(a) * radii.x, sin(a) * radii.y, along * radii.z) * 1.02, rng.randf_range(0.012, 0.022))
	wrap = b.build()
	return wrap
