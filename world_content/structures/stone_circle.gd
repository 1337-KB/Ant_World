class_name StoneCircle
extends RefCounted

# The highland relic's shrine: an ancient ring of standing stones, like Stonehenge, at the scale of an ant.
#   - an outer ring of tall rough stones, capped with lintels laid end to end where neighbours still stand;
#   - inside it, a horseshoe of five great trilithons (two uprights and a lintel across them), tallest at the back,
#     opening toward one side;
#   - in the middle, a low flat altar stone, and the relic on top of it.
# It is old: a few ring stones are gone, a couple have fallen and lie half sunk, some lintels have dropped, and one
# trilithon has collapsed. A boss beetle, the Keeper of the Stones, guards it (content.gd region_relic): the relic
# cannot be taken until it is beaten. Every stone is solid (a box, so it is cheap for physics), and the ant can climb them.
# The stone meshes are made once (a few of each kind) and shared; each stone in the world is one of them, scaled
# to fit where it stands.

const RING_R := 18.0          # radius of the outer ring, to the stones' middles
const RING_STONES := 20
const RING_TOP := 7.5         # how high the ring's tops (and its lintels) stand above the middle of the circle
const SINK := 1.2             # how deep every upright goes into the ground
const HORSESHOE_R := 9.5
const RADIUS := RING_R + 3.0  # what it keeps clear of trees and rocks (content.gd near_obstacle)
const ALTAR := Vector3(4.6, 1.5, 2.4)   # the altar stone's size (it is sunk a little, so its top is ~1.2 up)

static var meshes := {}
static var mat: StandardMaterial3D

# Builds the circle round `centre` (its ground middle) under `parent`. Returns {"rest": where the relic rests,
# "guard": where its guardian waits (outside the ring, before the mouth of the horseshoe)}.
static func build(c: Content, parent: Node3D, centre: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var t: Terrain = c.terrain
	var g0 := t.ground_height(centre.x, centre.y)
	var top := g0 + RING_TOP
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("climbable", true)
	parent.add_child(body)
	body.global_position = Vector3(centre.x, g0, centre.y)
	var turn := rng.randf() * TAU
	# The outer ring.
	var standing: Array[bool] = []
	var step := TAU / float(RING_STONES)
	for i in RING_STONES:
		var a := turn + step * float(i)
		var p := Vector2(cos(a), sin(a)) * RING_R
		var g := t.ground_height(centre.x + p.x, centre.y + p.y) - g0
		var roll := rng.randf()
		var ok := roll > 0.16 and g < RING_TOP - 3.0
		standing.append(ok)
		var yaw := -a + PI * 0.5   # its broad face toward the middle
		if ok:
			var h := RING_TOP - g + SINK
			stone(body, "ring", rng, Vector3(p.x, g - SINK, p.y), yaw + rng.randf_range(-0.06, 0.06), Vector3(3.0, h, 1.5), Vector3(rng.randf_range(-0.02, 0.02), 0, rng.randf_range(-0.03, 0.03)))
		elif roll < 0.07:
			# Fallen, lying outward, half sunk.
			var lie := Vector2(cos(a), sin(a)) * (RING_R + 3.5)
			var gl := t.ground_height(centre.x + lie.x, centre.y + lie.y) - g0
			stone(body, "ring", rng, Vector3(lie.x, gl - 0.6, lie.y), yaw, Vector3(3.0, 7.5, 1.5), Vector3(PI * 0.5, 0, rng.randf_range(-0.15, 0.15)), true)
	# Lintels over neighbours that both still stand (a few have dropped).
	for i in RING_STONES:
		var j := (i + 1) % RING_STONES
		if not (standing[i] and standing[j]) or rng.randf() < 0.2:
			continue
		var a := turn + step * (float(i) + 0.5)
		var mid := Vector2(cos(a), sin(a)) * RING_R * cos(step * 0.5)
		var length := 2.0 * RING_R * sin(step * 0.5) + 0.3
		stone(body, "lintel", rng, Vector3(mid.x, RING_TOP, mid.y), -a + PI * 0.5, Vector3(length, 1.1, 1.5), Vector3.ZERO)
	# The horseshoe of trilithons, opening toward `turn`.
	var heights := [8.5, 9.8, 11.0, 9.8, 8.5]
	var fallen := rng.randi() % 5 if rng.randf() < 0.7 else -1
	for k in 5:
		var a := turn + PI * 0.38 + (TAU - PI * 0.76) * float(k) / 4.0
		var p := Vector2(cos(a), sin(a)) * HORSESHOE_R
		var side := Vector2(-sin(a), cos(a))
		var hk: float = heights[k]
		var yaw := -a + PI * 0.5
		var gl := INF
		for s in [-1.0, 1.0]:
			var q: Vector2 = p + side * 2.0 * s
			gl = minf(gl, t.ground_height(centre.x + q.x, centre.y + q.y) - g0)
		if k == fallen:
			# Collapsed: one upright still stands, the other and the lintel lie on the ground before it.
			var q: Vector2 = p + side * 2.0
			var gq := t.ground_height(centre.x + q.x, centre.y + q.y) - g0
			stone(body, "great", rng, Vector3(q.x, gq - SINK, q.y), yaw, Vector3(3.2, hk - gq + SINK, 1.8), Vector3(0, 0, -0.08))
			var low := p - Vector2(cos(a), sin(a)) * 3.0 - side * 1.0
			var gd := t.ground_height(centre.x + low.x, centre.y + low.y) - g0
			stone(body, "great", rng, Vector3(low.x, gd - 0.7, low.y), yaw + 0.4, Vector3(3.2, hk, 1.8), Vector3(PI * 0.5, 0, 0), true)
			var low2 := p - Vector2(cos(a), sin(a)) * 2.0 + side * 3.5
			var gd2 := t.ground_height(centre.x + low2.x, centre.y + low2.y) - g0
			stone(body, "lintel", rng, Vector3(low2.x, gd2 - 0.3, low2.y), yaw - 0.5, Vector3(7.2, 1.3, 1.8), Vector3(0, 0, 0.12))
			continue
		for s in [-1.0, 1.0]:
			var q: Vector2 = p + side * 2.0 * s
			var gq := t.ground_height(centre.x + q.x, centre.y + q.y) - g0
			stone(body, "great", rng, Vector3(q.x, gq - SINK, q.y), yaw + rng.randf_range(-0.05, 0.05), Vector3(3.2, hk - gq + SINK, 1.8), Vector3.ZERO)
		stone(body, "lintel", rng, Vector3(p.x, hk, p.y), yaw, Vector3(7.4, 1.3, 1.8), Vector3.ZERO)
	# The altar stone in the middle, and a few broken pieces about.
	stone(body, "altar", rng, Vector3(0, -0.3, 0), turn + PI * 0.5, ALTAR, Vector3.ZERO)
	for k in 6:
		var a := rng.randf() * TAU
		var d := rng.randf_range(4.0, RING_R + 5.0)
		var p := Vector2(cos(a), sin(a)) * d
		if absf(d - RING_R) < 2.0 or absf(d - HORSESHOE_R) < 2.5:
			continue
		var gp := t.ground_height(centre.x + p.x, centre.y + p.y) - g0
		var sz := rng.randf_range(0.8, 1.6)
		stone(body, "chip", rng, Vector3(p.x, gp - 0.3, p.y), rng.randf() * TAU, Vector3(sz * 1.4, sz, sz), Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)))
	# The Keeper waits outside the ring, before the mouth of the horseshoe, on the fighting ground (terrain.gd arena_at).
	var mouth := Vector2(cos(turn), sin(turn)) * (RING_R + 9.0)
	var guard := Vector3(centre.x + mouth.x, t.ground_height(centre.x + mouth.x, centre.y + mouth.y) + 0.5, centre.y + mouth.y)
	return {"rest": Vector3(centre.x, g0 - 0.3 + ALTAR.y, centre.y), "guard": guard}

# One stone: a shared mesh of its kind, stretched to `size` (x across, y up, z thick), standing on `base` (its
# bottom middle, in the body's space), turned by `yaw` and then tilted by `tilt` (x: toward its face, z: sideways).
# A lying stone (`lying`) is tipped over onto its face; its base is then where its middle rests.
static func stone(body: StaticBody3D, kind: String, rng: RandomNumberGenerator, base: Vector3, yaw: float, size: Vector3, tilt: Vector3, lying: bool = false) -> void:
	var m := shared(kind, rng)
	var b := Basis(Vector3.UP, yaw) * Basis.from_euler(tilt)
	var lift := Vector3(0, 0, 0)
	if lying:
		lift = b * Vector3(0, -size.y * 0.5, 0) + Vector3(0, size.z * 0.5, 0)
	var xf := Transform3D(b * Basis.from_scale(size), base + lift)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material()
	mi.transform = xf
	mi.visibility_range_end = Main.tree_fade_end + 60.0   # a monument: it stays in view a little past the trees
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size * Vector3(0.92, 1.0, 0.9)
	cs.shape = box
	cs.transform = Transform3D(b, base + lift + b * Vector3(0, size.y * 0.5, 0))
	body.add_child(cs)

# A few meshes of each kind, built on a unit block (x and z from -0.5 to 0.5, y from 0 to 1) and shared.
static func shared(kind: String, rng: RandomNumberGenerator) -> ArrayMesh:
	var list: Array = meshes.get(kind, [])
	if list.size() < 4:
		var local := RandomNumberGenerator.new()
		local.seed = hash([kind, list.size(), 4219])   # the same shapes every time, whatever the site
		list.append(make(kind, local))
		meshes[kind] = list
		return list[list.size() - 1]
	return list[rng.randi() % list.size()]

# A weathered block of stone: a rounded box, its faces worn into broad dents and bulges, its edges worn round,
# a little narrower at the top for the uprights. Sarsen grey with ochre and pale green lichen, darker at the foot.
static func make(kind: String, rng: RandomNumberGenerator) -> ArrayMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	bm.subdivide_width = 5
	bm.subdivide_height = 10 if kind in ["ring", "great"] else 4
	bm.subdivide_depth = 3
	var src := bm.get_mesh_arrays()
	var vs: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.6
	noise.fractal_octaves = 3
	var lichen := FastNoiseLite.new()
	lichen.seed = rng.randi()
	lichen.frequency = 3.5
	var taper := 0.12 if kind in ["ring", "great"] else 0.0
	var round_r := 0.12
	var cols := PackedColorArray()
	cols.resize(vs.size())
	var out := PackedVector3Array()
	out.resize(vs.size())
	for i in vs.size():
		var p := vs[i]
		var core := p.clamp(Vector3.ONE * -(0.5 - round_r), Vector3.ONE * (0.5 - round_r))
		var dir := (p - core)
		dir = dir.normalized() if dir.length() > 0.0001 else Vector3.UP
		var q := core + dir * round_r
		q += dir * noise.get_noise_3dv(p * 1.3) * 0.09
		var y := q.y + 0.5
		q.x *= 1.0 - taper * y
		q.z *= 1.0 - taper * 0.5 * y
		out[i] = Vector3(q.x, y, q.z)
		var grey := 0.4 + 0.07 * noise.get_noise_3dv(p * 4.0)
		var col := Color(grey * 1.06, grey, grey * 0.88)   # sarsen: a warm, weathered grey
		var ln := lichen.get_noise_3dv(p * 2.0)
		if ln > 0.35 and dir.y > -0.3:
			col = col.lerp(Color(0.72, 0.6, 0.3) if ln > 0.5 else Color(0.6, 0.66, 0.5), smoothstep(0.35, 0.55, ln) * 0.7)
		col = col.darkened(0.35 * (1.0 - smoothstep(0.0, 0.25, y)))   # damp and dark at the foot
		cols[i] = col
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.index()   # join the box's faces at their edges, so it shades as one worn stone
	st.generate_normals()
	return st.commit()

static func material() -> StandardMaterial3D:
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.95
		var n := FastNoiseLite.new()
		n.frequency = 0.05
		n.fractal_octaves = 4
		var tex := NoiseTexture2D.new()
		tex.noise = n
		tex.seamless = true
		tex.as_normal_map = true
		tex.bump_strength = 3.0
		mat.normal_enabled = true
		mat.normal_texture = tex
		mat.normal_scale = 0.35
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * 0.35
	return mat
