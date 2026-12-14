class_name RareFinds
extends RefCounted

const LogMaker := preload("res://world_content/structures/log_maker.gd")

# Rare things to stumble on, one kind per biome:
#   Hollow log (forest)   a huge fallen trunk that rotted out from the inside long ago and is now an open tube
#                         you can run through from end to end: mossy, fissured bark outside, soft red-brown
#                         rotten wood inside, ragged broken ends, bracket fungus, dead leaves blown in.
#   Shed antler (tundra)  a caribou's antler, dropped at the end of winter and half sunk in the snow: a long
#                         curving beam with its tines sticking up out of the drift, the broad flattened brow
#                         tine at the base, ridged and grey-brown, its tips worn pale, snow lying on top.
# Both are solid (their own meshes as collision): climb on them, and run through the log.
# content.gd calls region() for every region as it is made, before its rocks and plants (which keep clear).
# Where one lies depends only on the region and the land, so the debug test spots can find the nearest.

const CHANCE := 0.012        # per region of the right biome: about one every 290 units
const CLEAR := 60.0
const ANTLER_RES := "res://world_content/structures/meshes/shed_antler.res"
const DRIFT_RES := "res://world_content/structures/meshes/shed_antler_drift.res"

static var log_mesh: ArrayMesh
static var log_shape: ConcavePolygonShape3D
static var antler_mesh: ArrayMesh
static var antler_shape: ConcavePolygonShape3D
static var antler_mat: ShaderMaterial
static var drift_mesh: ArrayMesh
static var drift_shape: ConcavePolygonShape3D
static var drift_mat: ShaderMaterial

static func region(c: Content, job: Dictionary) -> void:
	var site := site_at(c, job["key"])
	if site.is_empty():
		return
	if site["kind"] == "hollow_log":
		place_log(c, site["x"], site["z"], site["yaw"])
	else:
		place_antler(c, site["x"], site["z"], site["yaw"])

static func site_at(c: Content, key: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 6613))   # its own dice, so the rest of the region is unchanged
	if rng.randf() > CHANCE:
		return {}
	var rect := Rect2(Vector2(key) * Main.REGION_SIZE, Vector2(Main.REGION_SIZE, Main.REGION_SIZE))
	var x := rect.get_center().x + rng.randf_range(-6.0, 6.0)
	var z := rect.get_center().y + rng.randf_range(-6.0, 6.0)
	var yaw := rng.randf() * TAU
	var biome := c.terrain.biome_at(x, z)
	var kind := ""
	if biome == Main.FOREST and c.forest_log_allowed(x, z, 15.0):
		kind = "hollow_log"
	elif biome == Main.TUNDRA:
		kind = "antler"
	else:
		return {}
	if Vector2(x, z).distance_to(Main.STORAGE_XZ) < CLEAR or not c.inland(x, z) or c.terrain.near_pool(x, z, 14.0):
		return {}
	if kind == "antler" and not c.terrain.pingo_near(x, z).is_empty():
		return {}
	return {"kind": kind, "x": x, "z": z, "yaw": yaw}

static func find_nearest(c: Content, kind: String, from: Vector2, max_dist := 12000.0) -> Dictionary:
	var k0 := Vector2i(floori(from.x / Main.REGION_SIZE), floori(from.y / Main.REGION_SIZE))
	var rings := int(max_dist / Main.REGION_SIZE)
	for r in rings + 1:
		var best := {}
		var best_d := INF
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var site := site_at(c, k0 + Vector2i(dx, dz))
				if site.is_empty() or site["kind"] != kind:
					continue
				var d := Vector2(site["x"], site["z"]).distance_to(from)
				if d < best_d:
					best_d = d
					best = site
		if not best.is_empty():
			return best
	return {}

# Where to stand to look at one: at the log's open end, looking down it; beside the antler.
static func viewpoint(site: Dictionary) -> Vector2:
	var b := Basis(Vector3.UP, float(site["yaw"]))
	var off: Vector3 = b * (Vector3(-(LOG_L * 0.5 + 6.0), 0, 0) if site["kind"] == "hollow_log" else Vector3(0, 0, 16.0))
	return Vector2(float(site["x"]) + off.x, float(site["z"]) + off.z)

static func make_body(c: Content, x: float, z: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("climbable", true)
	c.m.stream.region_node(c.m.stream.region_key(x, z)).add_child(body)
	return body

# ---------- The hollow log ----------

const LOG_L := 26.0        # length
const LOG_RO := 3.4        # outside radius
const LOG_RI := 2.7        # inside: wide enough to run through

static func place_log(c: Content, x: float, z: float, yaw: float) -> void:
	load_log()
	var body := make_body(c, x, z)
	var b := Basis(Vector3.UP, yaw)
	# Settled on the lowest ground along it, so neither end hangs in the air.
	var g := c.terrain.ground_height(x, z)
	for t in [-0.45, -0.2, 0.2, 0.45]:
		var p: Vector3 = b * Vector3(float(t) * LOG_L, 0, 0)
		g = minf(g, c.terrain.ground_height(x + p.x, z + p.z))
	body.global_transform = Transform3D(b, Vector3(x, g, z))
	var mi := MeshInstance3D.new()
	mi.mesh = log_mesh
	mi.material_override = LogMaker.material()
	c.fade_far(mi)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = log_shape
	body.add_child(cs)
	for t in [-0.33, 0.0, 0.33]:
		c.add_obstacle({"pos": body.global_transform * Vector3(float(t) * LOG_L, 0, 0), "radius": LOG_RO + 0.5})

static func load_log() -> void:
	if log_mesh != null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	log_mesh = build_log(rng)
	log_shape = log_mesh.create_trimesh_shape()
	log_shape.backface_collision = true

# The log lies along X, its floor inside about level with the ground at y = 0.
# Outside: the bark recipe of the fallen logs (log_maker.gd), with moss over the top and bare patches.
# Inside: rotten heartwood, lumpy and grooved. The ends are broken off raggedly, with a pale rim of
# splintered wood between the bark and the rot.
static func build_log(rng: RandomNumberGenerator) -> ArrayMesh:
	var P := LogMaker.Parts.new()
	var nz := FastNoiseLite.new()
	nz.seed = rng.randi()
	nz.frequency = 0.35
	var seg := 40
	var rows := 46
	var axis_y := LOG_RO * 0.8
	var bark := Color(0.34, 0.26, 0.19)
	var rot := Color(0.4, 0.24, 0.14, 0.0)
	var splinter := Color(0.62, 0.5, 0.36, 0.0)
	# How far each end is broken back, round the rim (ragged, a few long splinters).
	var rag := []
	for e in 2:
		var cut := PackedFloat32Array()
		for j in seg:
			var s := rng.randf_range(0.1, 0.6) + 0.9 * maxf(0.0, sin(float(j) * 0.5 + rng.randf() * 2.0))
			if rng.randf() < 0.12:
				s -= rng.randf_range(0.8, 1.6)   # a long splinter sticking out
			cut.append(s)
		rag.append(cut)
	var walls := [[], []]   # vertex start of each row, outside then inside
	for side in 2:
		for i in rows + 1:
			var t := float(i) / float(rows)
			(walls[side] as Array).append(P.v.size())
			for j in seg:
				var ang := TAU * float(j) / float(seg)
				var radial := Vector3(0.0, cos(ang), sin(ang))
				var x := lerpf(-LOG_L * 0.5, LOG_L * 0.5, t)
				# The broken ends: the end rows are pulled in by the rag.
				if i == 0:
					x += float(rag[0][j])
				elif i == rows:
					x -= float(rag[1][j])
				var q := Vector3(x * 0.3, radial.y * 1.3, radial.z * 1.3)
				var r: float
				if side == 0:
					r = LOG_RO * (1.0 + 0.04 * sin(2.0 * ang + 1.3) + 0.03 * nz.get_noise_3dv(q))
					if radial.y < -0.55:
						r *= lerpf(1.0, 0.88, smoothstep(-0.55, -1.0, radial.y))   # settled flat where it lies
					var peel := nz.get_noise_3d(q.x * 1.6 + 40.0, q.y * 2.0, q.z * 2.0)
					if radial.y < -0.6:
						peel -= 1.0
					var mo := nz.get_noise_3d(q.x * 1.2 - 30.0, q.y * 1.6, q.z * 1.6) * 0.75 + 0.22 * radial.y - 0.05
					P.uv2.append(Vector2(peel, mo))
					P.c.append(LogMaker.mute(Color(bark.r, bark.g, bark.b, 1.0)))
				else:
					# Rotten heartwood: lumpy, with long grooves where it has crumbled.
					var groove := 0.1 * absf(sin(ang * 9.0 + nz.get_noise_1d(x * 4.0) * 3.0))
					r = LOG_RI * (1.0 + 0.06 * nz.get_noise_3dv(q * 2.0)) + groove
					if radial.y < -0.7:
						r = minf(r, (axis_y - 0.05) / maxf(-radial.y, 0.01))   # a flat floor of crumbled wood
					P.uv2.append(Vector2(-9.0, -9.0))
					var shade := 0.85 + 0.25 * nz.get_noise_3dv(q * 3.0)
					P.c.append(LogMaker.mute(Color(rot.r * shade, rot.g * shade, rot.b * shade, 0.0)))
				P.v.append(Vector3(x, axis_y, 0) + radial * r)
				P.uv.append(Vector2(x, ang * r))
		for i in rows:
			for j in seg:
				var j2 := (j + 1) % seg
				var a0: int = walls[side][i] + j
				var b0: int = walls[side][i] + j2
				var c0: int = walls[side][i + 1] + j
				var d0: int = walls[side][i + 1] + j2
				if side == 0:
					P.idx.append_array([a0, c0, b0, b0, c0, d0])
				else:
					P.idx.append_array([a0, b0, c0, b0, d0, c0])
	# The rims: splintered pale wood joining the bark to the rot at each end.
	for e in 2:
		var row := 0 if e == 0 else rows
		var o: int = walls[0][row]
		var n: int = walls[1][row]
		var start := P.v.size()
		for j in seg:
			P.v.append(P.v[o + j])
			P.c.append(LogMaker.mute(splinter))
			P.uv.append(Vector2((P.v[o + j].y - axis_y) / LOG_RO, P.v[o + j].z / LOG_RO))
			P.uv2.append(Vector2(-7.0, 0.0))
		for j in seg:
			P.v.append(P.v[n + j])
			P.c.append(LogMaker.mute(splinter.darkened(0.25)))
			P.uv.append(Vector2((P.v[n + j].y - axis_y) / LOG_RO, P.v[n + j].z / LOG_RO))
			P.uv2.append(Vector2(-7.0, 0.0))
		for j in seg:
			var j2 := (j + 1) % seg
			var a0 := start + j
			var b0 := start + j2
			var c0 := start + seg + j
			var d0 := start + seg + j2
			if e == 0:
				P.idx.append_array([a0, b0, c0, b0, d0, c0])
			else:
				P.idx.append_array([a0, c0, b0, b0, c0, d0])
	# Bracket fungus on the outside, low on the shaded side, and a couple inside.
	for k in 6:
		var x := rng.randf_range(-LOG_L * 0.4, LOG_L * 0.4)
		var ang := rng.randf_range(1.9, 2.6) * (1.0 if rng.randf() < 0.5 else -1.0)
		var radial := Vector3(0.0, cos(ang), sin(ang))
		var at := Vector3(x, axis_y, 0) + radial * LOG_RO * 0.97
		var out := Vector3(0, 0, radial.z).normalized()
		for s in rng.randi_range(2, 4):
			LogMaker.shelf(P, at + Vector3(rng.randf_range(-0.6, 0.6), float(s) * 0.45, 0), out, rng.randf_range(0.5, 0.9), Color(0.72, 0.6, 0.42))
	for k in 2:
		var x := rng.randf_range(-LOG_L * 0.3, LOG_L * 0.3)
		var side := 1.0 if k == 0 else -1.0
		var at := Vector3(x, axis_y + 0.4, side * LOG_RI * 0.95)
		LogMaker.shelf(P, at, Vector3(0, 0, -side), 0.45, Color(0.8, 0.72, 0.55))
	# Branch stubs along the top.
	for k in 3:
		var x := rng.randf_range(-LOG_L * 0.35, LOG_L * 0.35)
		var ang := rng.randf_range(-0.8, 0.8)
		var radial := Vector3(0.0, cos(ang), sin(ang))
		LogMaker.stub(P, Vector3(x, axis_y, 0) + radial * LOG_RO * 0.95, (radial + Vector3(rng.randf_range(-0.3, 0.3), 0, 0)).normalized(), rng.randf_range(1.2, 2.2), rng.randf_range(0.35, 0.55), bark, splinter, rng)
	# Dead leaves: blown in at the open ends and lying along the floor, a few on the ground outside.
	# Flat, slightly cupped leaf shapes in the log's own mesh (COLOR.a 0: drawn in their own colour).
	var leaf_cols := [Color(0.42, 0.26, 0.11), Color(0.52, 0.34, 0.14), Color(0.33, 0.22, 0.12), Color(0.47, 0.4, 0.2), Color(0.28, 0.2, 0.13)]
	for k in 220:
		var x := rng.randf_range(-LOG_L * 0.5 + 0.8, LOG_L * 0.5 - 0.8)
		var drift := absf(x) / (LOG_L * 0.5)
		if rng.randf() > 0.25 + 0.75 * drift:
			continue   # more toward the open ends
		var z := rng.randf_range(-1.6, 1.6)
		var y := 0.07 + rng.randf() * 0.06
		leaf(P, Vector3(x, y, z), rng.randf_range(0.22, 0.42), rng.randf() * TAU, leaf_cols[rng.randi() % leaf_cols.size()], rng)
	return LogMaker.finish(P)

static func leaf(P: LogMaker.Parts, at: Vector3, size: float, turn: float, col: Color, rng: RandomNumberGenerator) -> void:
	var b := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2))
	var c := LogMaker.mute(Color(col.r, col.g, col.b, 0.0)).darkened(rng.randf() * 0.15)
	var rim := 10
	for face in 2:   # both sides, so it shows from above and below
		var start := P.v.size()
		P.v.append(at + b * Vector3(0, 0.04, 0))
		P.c.append(c.lightened(0.06))
		P.uv.append(Vector2.ZERO)
		P.uv2.append(Vector2(-9.0, -9.0))
		for i in rim:
			var t := TAU * float(i) / float(rim)
			# A pointed oval: long along x, narrow across, curled up a little at the edges.
			var lx := cos(t) * size
			var lz := sin(t) * size * 0.45 * (1.0 - 0.35 * absf(cos(t)))
			var curl := 0.06 * size * absf(sin(t)) + 0.04 * size * maxf(0.0, cos(t))
			P.v.append(at + b * Vector3(lx, curl, lz))
			P.c.append(c)
			P.uv.append(Vector2.ZERO)
			P.uv2.append(Vector2(-9.0, -9.0))
		for i in rim:
			var i2 := (i + 1) % rim
			if face == 0:
				P.idx.append_array([start, start + 1 + i, start + 1 + i2])
			else:
				P.idx.append_array([start, start + 1 + i2, start + 1 + i])


# ---------- The shed antler ----------

const ANTLER_SCALE := 1.5

static func place_antler(c: Content, x: float, z: float, yaw: float) -> void:
	load_antler()
	var body := make_body(c, x, z)
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(x, c.terrain.ground_height(x, z), z))
	var mi := MeshInstance3D.new()
	mi.mesh = antler_mesh
	mi.material_override = antler_material()
	c.fade_far(mi)
	body.add_child(mi)
	var dr := MeshInstance3D.new()
	dr.mesh = drift_mesh
	dr.material_override = drift_material()
	c.fade_far(dr)
	body.add_child(dr)
	var cs := CollisionShape3D.new()
	cs.shape = antler_shape
	body.add_child(cs)
	var ds := CollisionShape3D.new()
	ds.shape = drift_shape
	body.add_child(ds)
	for o in [Vector3(12.0, 0, 0), Vector3(0, 0, 0), Vector3(-12.0, 0, 0), Vector3(0, 0, -6.0)]:
		c.add_obstacle({"pos": body.global_transform * o, "radius": 6.0})

static func load_antler() -> void:
	if antler_mesh != null:
		return
	if ResourceLoader.exists(ANTLER_RES):
		antler_mesh = load(ANTLER_RES)
	else:
		antler_mesh = build_antler()
	drift_mesh = load(DRIFT_RES) if ResourceLoader.exists(DRIFT_RES) else build_drift()
	antler_shape = antler_mesh.create_trimesh_shape()
	antler_shape.backface_collision = true
	drift_shape = drift_mesh.create_trimesh_shape()

# A caribou antler as a distance field. In its own frame (A) the beam runs up y from the burr, sweeping back
# (-z) and round into a C; the tines point forward (+z) and it is thin across (x). Along the beam: the bez tine
# reaching forward and forking, a back tine, and at the top a flattened palm ending in points; at the base,
# the broad flat shovel of the brow tine. Its surface is grooved lengthways and beaded near the burr.
# It lies on its side with the beam along the ground (along -X) and the curve tipped up a little, so the
# shovel, the bez tines and the palm stand up out of the snow, and the low back of the beam sits half sunk.
const ANTLER_TIP := 0.8   # how far the curve is tipped up from lying flat
const ANTLER_LIFT := 2.4  # how high the burr sits, so the low bow of the beam rests half sunk

static func antler_sdf(p0: Vector3) -> float:
	var lz := Vector3(0.0, sin(ANTLER_TIP), cos(ANTLER_TIP))   # the antler's forward, in the world
	var ly := Vector3(-1.0, 0.0, 0.0)                          # along the beam
	var lx := ly.cross(lz)
	var q := p0 / ANTLER_SCALE - Vector3(0.0, ANTLER_LIFT, 0.0)
	var p := Vector3(q.dot(lx), q.dot(ly) + 9.5, q.dot(lz))
	var d := 1.0e9
	# The burr: a knobbly ring at the base.
	d = minf(d, DesertLandmarks.ell(p - Vector3(0, 0.2, 0), Vector3(1.15, 0.45, 1.15)) - 0.05 * sin(atan2(p.z, p.x) * 13.0))
	# Main beam: a chain of tapering lengths.
	var beam := [Vector3(0, 0.3, 0), Vector3(0.6, 3.5, -2.6), Vector3(1.0, 7.5, -4.2), Vector3(0.6, 11.5, -3.6), Vector3(-0.2, 14.5, -1.0), Vector3(-0.6, 16.0, 2.0)]
	var br := [0.8, 0.72, 0.64, 0.56, 0.5, 0.44]
	for i in beam.size() - 1:
		d = DesertLandmarks.smin(d, DesertLandmarks.round_cone(p, beam[i], beam[i + 1], br[i], br[i + 1]), 0.35)
	# Back tine.
	d = DesertLandmarks.smin(d, DesertLandmarks.round_cone(p, Vector3(1.0, 8.5, -4.2), Vector3(1.5, 11.5, -6.6), 0.36, 0.1), 0.3)
	# Bez tine: forward from low on the beam, forking.
	d = DesertLandmarks.smin(d, DesertLandmarks.round_cone(p, Vector3(0.7, 4.2, -2.9), Vector3(0.9, 5.6, 1.5), 0.42, 0.3), 0.35)
	d = DesertLandmarks.smin(d, DesertLandmarks.round_cone(p, Vector3(0.9, 5.6, 1.5), Vector3(1.0, 7.6, 3.4), 0.3, 0.09), 0.2)
	d = DesertLandmarks.smin(d, DesertLandmarks.round_cone(p, Vector3(0.9, 5.6, 1.5), Vector3(0.8, 4.6, 4.0), 0.28, 0.09), 0.2)
	# The shovel (brow tine): a stalk from above the burr opening into a flat, fingered blade.
	d = DesertLandmarks.smin(d, DesertLandmarks.round_cone(p, Vector3(0.3, 1.0, 0.4), Vector3(0.3, 1.7, 2.2), 0.48, 0.42), 0.3)
	d = DesertLandmarks.smin(d, palm(p, 2.0, Vector3(0.3, 1.7, 2.2), [Vector3(0.3, 3.4, 4.6), Vector3(0.3, 2.3, 5.1), Vector3(0.3, 1.0, 4.7)]), 0.35)
	# The palm at the top of the beam.
	d = DesertLandmarks.smin(d, palm(p, 1.6, Vector3(-0.6, 16.2, 2.4), [Vector3(-0.6, 19.4, 1.6), Vector3(-0.7, 19.0, 3.6), Vector3(-0.8, 17.6, 5.2), Vector3(-0.7, 15.4, 5.4)]), 0.4)
	# Grooves running along it.
	d += 0.02 * sin(atan2(p.x, p.z) * 9.0 + p.y * 0.4) * smoothstep(0.5, 2.0, p.y)
	return d * ANTLER_SCALE

# A flattened hand: fingers from a common heel, melted together near the heel so they make a blade.
# Thin across x (worked out in a space stretched in x, then scaled back, which keeps it a safe distance).
static func palm(p: Vector3, flat: float, heel: Vector3, tips: Array) -> float:
	var s := Vector3(flat, 1.0, 1.0)
	var q := p * s
	var h := heel * s
	var d := 1.0e9
	for t in tips:
		var tt: Vector3 = (t as Vector3) * s
		var dd := DesertLandmarks.round_cone(q, h, h + (tt - h) * 0.5, 0.6, 0.42)
		dd = minf(dd, DesertLandmarks.round_cone(q, h + (tt - h) * 0.5, tt, 0.42, 0.12))
		d = DesertLandmarks.smin(d, dd, 0.7)
	return d / flat

# The drift it is half sunk in: snow blown up against the low back of the beam, smooth and wind-shaped,
# spilling out onto the ground around it. Its own mesh, drawn as snow.
static func drift_sdf(p: Vector3) -> float:
	var d := 1.0e9
	var lumps := [[Vector3(5.0, -0.9, -5.4), Vector3(5.0, 2.2, 2.8)], [Vector3(-1.5, -1.0, -5.8), Vector3(6.0, 2.3, 3.0)],
		[Vector3(1.5, -1.3, -7.6), Vector3(6.0, 1.8, 3.0)]]
	for l in lumps:
		d = DesertLandmarks.smin(d, DesertLandmarks.ell(p - (l[0] as Vector3), l[1]), 1.6)
	# Wind ripples and a sharper crest on the lee side.
	d += 0.06 * sin(p.x * 1.3 + p.z * 0.6) + 0.04 * sin(p.x * 2.9 - p.z * 1.7)
	return maxf(d, -0.4 - p.y)

static func build_antler() -> ArrayMesh:
	return DesertLandmarks.SurfaceNets.mesh(RareFinds.antler_sdf, Vector3(-18.0, -1.0, -10.0), Vector3(17.0, 11.0, 8.0), 0.17)

static func build_drift() -> ArrayMesh:
	return DesertLandmarks.SurfaceNets.mesh(RareFinds.drift_sdf, Vector3(-10.5, -0.6, -11.5), Vector3(11.0, 1.6, -1.0), 0.2)

static func drift_material() -> ShaderMaterial:
	if drift_mat == null:
		var sh := Shader.new()
		sh.code = DRIFT_SHADER
		drift_mat = ShaderMaterial.new()
		drift_mat.shader = sh
	return drift_mat

const DRIFT_SHADER := """
shader_type spatial;
// Wind-packed snow: white with a cold blue in the hollows, a faint crust texture. COLOR.a: baked occlusion.
varying vec3 lp;
float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	lp = VERTEX;
}
void fragment() {
	float n = vn(lp.xz * 1.7) * 0.6 + vn(lp.xz * 6.0) * 0.4;
	vec3 col = mix(vec3(0.8, 0.85, 0.93), vec3(0.95, 0.96, 0.99), COLOR.a);
	col *= 0.96 + 0.06 * n;
	ALBEDO = pow(col, vec3(2.2));
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	AO = mix(0.75, 1.0, COLOR.a);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (dFdx(n) * r1 + dFdy(n) * r2);
		NORMAL = normalize(abs(det) * NORMAL - 0.08 * grad);
	}
}
"""

static func antler_material() -> ShaderMaterial:
	if antler_mat == null:
		var sh := Shader.new()
		sh.code = ANTLER_SHADER
		antler_mat = ShaderMaterial.new()
		antler_mat.shader = sh
	return antler_mat

const ANTLER_SHADER := """
shader_type spatial;
// Antler: grey-brown and dull, with fine wavy grooves and beading along it, darker down in the grooves,
// the tips and the edge of the shovel worn smooth and pale, a little snow lying on the top faces, and dark
// where it disappears into the snow. COLOR.a: baked occlusion.
varying vec3 lp;
varying vec3 wn;

float h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	lp = VERTEX;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float mott = vn(lp * 0.6) * 0.6 + vn(lp * 2.1) * 0.4;
	float groove = vn(vec3(lp.x * 7.0, lp.y * 1.2, lp.z * 7.0)) * 0.6 + vn(lp * 18.0) * 0.4;
	vec3 col = mix(vec3(0.33, 0.27, 0.2), vec3(0.47, 0.4, 0.31), mott);
	col *= 0.78 + 0.35 * groove;
	// Worn pale where it sticks out furthest (the tips and the rims), from the baked occlusion and height.
	float exposed = smoothstep(0.85, 1.0, COLOR.a) * smoothstep(5.0, 9.0, lp.y);
	col = mix(col, vec3(0.78, 0.73, 0.64), exposed * 0.45);
	col *= mix(0.45, 1.0, COLOR.a);
	// Darker where it goes down into the snow.
	col *= mix(0.6, 1.0, smoothstep(-0.1, 0.8, lp.y));
	// Snow lying on the faces that point up.
	// A dusting only: in patches on the flattest upward faces.
	float snow = smoothstep(0.82, 0.95, wn.y) * smoothstep(0.45, 0.7, vn(lp * 1.3)) * smoothstep(0.3, 1.2, lp.y);
	col = mix(col, vec3(0.96, 0.97, 1.0), snow);
	ALBEDO = pow(col, vec3(2.2));
	ROUGHNESS = mix(0.75, 0.6, exposed);
	SPECULAR = 0.35;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.5;
	float h = groove * 0.6 + mott * 0.2;
	float bump = 0.15 * (1.0 - smoothstep(8.0, 30.0, length(VERTEX))) * (1.0 - snow);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(abs(det) * NORMAL - bump * grad);
	}
}
"""
