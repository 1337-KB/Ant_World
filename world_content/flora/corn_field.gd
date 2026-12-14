class_name CornField
extends RefCounted

const MeshCollision := preload("res://world_content/structures/static_mesh_collision.gd")

# A big corn field out on the plains, with a scarecrow in a trampled clearing in the middle.
#
# Where fields are is decided in terrain.gd (farm_site). The world is built in small squares, so each square
# plants only the stalks that fall inside it (build_region). The field looks the same however the squares
# are built or rebuilt, because every stalk gets its position and shape from its own row and column number.
#
# Stalks are solid, so you have to weave between them, and you can hide among them (hiding.gd counts the
# invisible markers added here as bushes).

const SCALE := 0.55       # corn is much smaller than the trees: stalks are built 14 tall and shrunk by this
const ROW := 4.2          # distance between rows
const SPACE := 2.2        # distance between stalks along a row
const CLEAR := 7.0        # radius of the trampled clearing around the scarecrow
const STALK_H := 14.0
const HIDE_STEP := 4.0    # spacing of the hiding markers
const HIDE_R := 3.2

const Scarecrow := preload("res://world_content/flora/scarecrow.gd")

static var meshes: Array = []
static var corn_mat: ShaderMaterial
static var soil_mat: ShaderMaterial
static var stalk_shape: CylinderShape3D

const CORN_SHADER := """
shader_type spatial;
render_mode cull_disabled;
// Corn: sways in the wind (more toward the top), and the leaves get a pale midrib, fine parallel veins,
// a dry yellow tip and a soft sheen. Stalks get fine lengthwise streaks and darker joints.
// UV.x runs across a leaf, UV.y along it. UV2.y is 1 for solid parts (stalk, ear, tassel) and 0 for leaves.
varying vec3 opos;
float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
void vertex() {
	opos = VERTEX;
	float h = clamp(VERTEX.y / 14.0, 0.0, 1.0);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float g = sin(TIME * 1.3 + wp.x * 0.11 + wp.z * 0.08) + 0.5 * sin(TIME * 2.7 + wp.z * 0.3 + wp.x * 0.05);
	float flutter = (1.0 - UV2.y) * UV.y * sin(TIME * 3.1 + wp.x * 0.7 + wp.z * 0.5 + opos.y) * 0.12;   // leaf tips flutter
	VERTEX.x += g * 0.3 * h * h + flutter;
	VERTEX.z += g * 0.15 * h * h;
	VERTEX.y += flutter * 0.5;
}
void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));   // vertex colours are given in sRGB
	float rough = 0.8;
	float leaf = 1.0 - UV2.y;
	if (leaf > 0.5) {
		float across = abs(UV.x - 0.5) * 2.0;
		float rib = smoothstep(0.08, 0.0, across);
		float veins = 0.5 + 0.5 * sin(UV.x * 90.0 + hash(vec2(floor(UV.y * 8.0), 1.0)) * 6.0);
		float dry = smoothstep(0.8, 1.0, UV.y);
		float edge = smoothstep(0.7, 1.0, across);
		col *= 0.9 + 0.12 * veins;
		col = mix(col, col * vec3(1.25, 1.22, 1.0) + vec3(0.03, 0.03, 0.0), rib * 0.5);        // pale midrib
		col = mix(col, vec3(0.6, 0.5, 0.2), dry * 0.45 + edge * dry * 0.2);                 // dry, yellowing tip
		col *= 0.92 + 0.16 * hash(floor(vec2(UV.x * 14.0, UV.y * 40.0)));                     // mottling
		rough = 0.55;
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
	} else {
		float ang = atan(opos.z, opos.x);
		float streak = 0.5 + 0.5 * sin(ang * 9.0 + opos.y * 0.45 + sin(opos.y * 1.7) * 1.2);
		float fine = hash(vec2(floor(ang * 5.0), floor(opos.y * 2.0)));
		col *= 0.92 + 0.08 * streak + 0.06 * fine;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	BACKLIGHT = ALBEDO * (leaf > 0.5 ? 0.6 : 0.2);   // sun through a thin leaf glows yellow-green
}
"""

static func material() -> ShaderMaterial:
	if corn_mat == null:
		var sh := Shader.new()
		sh.code = CORN_SHADER
		corn_mat = ShaderMaterial.new()
		corn_mat.shader = sh
	return corn_mat

static func vertex_color_mat(rough: float = 0.95) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = rough
	return mat

# ---------- The stalk ----------

static func stalk_meshes() -> Array:
	if meshes.is_empty():
		for v in 3:
			meshes.append(make_stalk(v))
	return meshes

# One corn plant, modelled on field maize in late summer. Built 14 units tall, then scaled down.
#   stalk    slim and jointed: tall internodes, a swollen joint at each node, a leaf sheath wrapped
#            round it above every joint, and brace roots fanning into the soil from the lowest joints
#   leaves   long, narrow, arching ribbons (about half the plant's height, a twelfth as wide), in two
#            ranks either side of the stalk, rising then bending over, with a wavy edge and a pale midrib.
#            On the riper plants the lowest leaves have dried to straw.
#   ears     one or two, held out at an angle on a short shank, wrapped in green husk (the kernels do
#            not show), with the husk's flag tips and a tuft of brown silk at the end
#   tassel   a slim spike at the top with branches that spread and droop, pale straw
# variant 0 is a young green plant, 1 in between, 2 riper with two ears and dry lower leaves.
static func make_stalk(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 700 + variant * 31
	var b := Flora.Builder.new()
	b.has_cards = true   # keeps the picture coordinates, which the leaves need for veins and tips
	var ripe := float(variant) / 2.0   # 0 = green, 1 = ripening
	var stem := Color(0.33, 0.44, 0.17).lerp(Color(0.45, 0.47, 0.2), ripe * 0.5)
	var leaf_base := Color(0.2, 0.34, 0.1).lerp(Color(0.27, 0.36, 0.11), ripe * 0.5)
	var leaf_tip := Color(0.3, 0.42, 0.13).lerp(Color(0.4, 0.43, 0.16), ripe * 0.5)
	var straw := Color(0.62, 0.53, 0.32)

	# The stalk: slim, tapering internodes, longer toward the top, with a joint at each node.
	var nodes := 9
	var node_y: Array = [0.0]
	for i in nodes:
		var t := float(i + 1) / float(nodes)
		node_y.append(STALK_H * (0.55 * t + 0.45 * t * t) + rng.randf_range(-0.15, 0.15) * (1.0 if i < nodes - 1 else 0.0))
	node_y[nodes] = STALK_H
	var r_at := func(y: float) -> float: return lerpf(0.24, 0.085, clampf(y / STALK_H, 0.0, 1.0))
	for i in nodes:
		var y0: float = node_y[i]
		var y1: float = node_y[i + 1]
		Flora.rod(b, r_at.call(y1), r_at.call(y0) * 0.96, y1 - y0, Vector3(0, y0, 0), stem.darkened(0.04 * float(i % 2)), 8)
		if i > 0:
			Flora.ball(b, r_at.call(y0) * 1.1, Vector3(0, y0, 0), Vector3(1, 0.3, 1), stem.darkened(0.08), 8, 3)   # the joint
			# The leaf sheath: wraps the stalk from the joint most of the way up, a shade lighter.
			Flora.rod(b, r_at.call(y0) * 1.01, r_at.call(y0) * 1.1, (y1 - y0) * rng.randf_range(0.55, 0.75), Vector3(0, y0 + 0.05, 0), stem.lerp(leaf_base, 0.25), 8)
	# Brace roots: thin roots angling down from the lowest joints into the soil, like tent pegs.
	for j in 7:
		var ra := TAU * float(j) / 7.0 + rng.randf() * 0.4
		var from_y := rng.randf_range(0.35, 1.1)
		var foot := Vector3(cos(ra) * rng.randf_range(0.9, 1.3), -0.2, sin(ra) * rng.randf_range(0.9, 1.3))
		var top_p := Vector3(cos(ra) * 0.22, from_y, sin(ra) * 0.22)
		var d := foot - top_p
		Flora.rod(b, 0.035, 0.05, d.length(), top_p, Color(0.5, 0.46, 0.3), 4, Basis(Quaternion(Vector3.UP, d.normalized())))

	# Leaves: one from each node, alternating sides, in a plane across the row.
	var a0 := PI / 2.0
	for k in range(1, nodes):
		var y: float = node_y[k]
		var h := y / STALK_H
		var a := a0 + float(k) * PI + rng.randf_range(-0.35, 0.35)
		var length := lerpf(5.0, 8.6, sin(clampf(h * 1.25, 0.0, 1.0) * PI) * 0.7 + 0.3) * rng.randf_range(0.92, 1.06)   # longest around the ear
		var width := lerpf(0.62, 0.48, h) * rng.randf_range(0.92, 1.08)
		var droop := lerpf(1.25, 0.5, h) + rng.randf_range(-0.15, 0.15)   # low leaves bend right over, high ones stand up
		var rise := lerpf(0.75, 1.15, h)
		var dry := 0.0
		if variant == 2 and k <= 2:
			dry = 1.0 if k == 1 else 0.6   # the lowest leaves of a ripe plant have dried
		var ca := leaf_base.lerp(straw, dry)
		var cb := leaf_tip.lerp(straw.lightened(0.08), dry)
		add_leaf(b, Vector3(cos(a), 0, sin(a)) * r_at.call(y) * 1.05 + Vector3(0, y + 0.25, 0), a, length, width, droop + dry * 0.5, rise, 0.9, ca, cb, rng)

	# Ears: on a short shank, angled out from the stalk at a node in the middle, wrapped in husk.
	var ears := 2 if variant == 2 else 1
	var husk_a := Color(0.3, 0.42, 0.14).lerp(Color(0.46, 0.46, 0.22), ripe * 0.6)
	var husk_b := Color(0.38, 0.48, 0.18).lerp(Color(0.55, 0.52, 0.27), ripe * 0.6)
	for e in ears:
		var ny: float = node_y[4 - e]
		var ea := PI / 2.0 + (PI if (e + variant) % 2 == 1 else 0.0) + rng.randf_range(-0.6, 0.6)
		var out := Vector3(cos(ea), 0, sin(ea))
		var lean := rng.randf_range(0.45, 0.7) + 0.15 * ripe   # riper ears lean further out
		var axis := (Vector3.UP * cos(lean) + out * sin(lean)).normalized()
		var basis := Basis(Quaternion(Vector3.UP, axis))
		var shank: Vector3 = Vector3(0, ny + 0.15, 0) + out * r_at.call(ny)
		Flora.rod(b, 0.08, 0.1, 0.55, shank, stem, 5, basis)
		var base: Vector3 = shank + axis * 0.5
		var ear_len := rng.randf_range(2.6, 3.1) * (0.85 if e == 1 else 1.0)
		# The husked ear: a long, slightly club-shaped spindle, fattest a third of the way up.
		var steps := 6
		for s in steps:
			var t0 := float(s) / float(steps)
			var t1 := float(s + 1) / float(steps)
			var w := func(t: float) -> float: return 0.34 * sin(clampf(t * 1.05 + 0.08, 0.0, 1.0) * PI) * (1.0 - 0.25 * t) + 0.05
			Flora.rod(b, w.call(t1), w.call(t0), ear_len / float(steps), base + axis * ear_len * t0, husk_a.lerp(husk_b, t0), 9, basis)
		# Husk flag tips past the end of the ear, and the brown silk spilling out of them.
		var tip: Vector3 = base + axis * ear_len
		for h in 3:
			var ha := ea + (float(h) - 1.0) * 1.1
			add_leaf(b, tip - axis * 0.35 + Vector3(cos(ha), 0, sin(ha)) * 0.05, ha, rng.randf_range(0.8, 1.2), 0.22, 0.4, lean + 0.2, 0.4, husk_b, husk_b.lightened(0.1), rng)
		for sk in 9:
			var sa := rng.randf() * TAU
			var sd := (axis + Vector3(cos(sa), -0.2, sin(sa)) * 0.6).normalized()
			Flora.rod(b, 0.008, 0.02, rng.randf_range(0.5, 0.9), tip, Color(0.45, 0.29, 0.14).lerp(Color(0.32, 0.2, 0.1), ripe), 3, Basis(Quaternion(Vector3.UP, sd)))

	# The tassel: a slim central spike with branches that spread out and then droop at their ends.
	var top := Vector3(0, STALK_H, 0)
	var tcol := Color(0.7, 0.62, 0.38).lerp(Color(0.62, 0.52, 0.3), ripe)
	Flora.rod(b, 0.02, 0.07, 2.6, top, tcol, 4)
	for t in 9:
		var ta := TAU * float(t) / 9.0 + rng.randf() * 0.4
		var from := top + Vector3(0, rng.randf_range(0.2, 1.0), 0)
		var d1 := Vector3(cos(ta) * 0.75, 0.66, sin(ta) * 0.75).normalized()
		var l1 := rng.randf_range(0.9, 1.3)
		Flora.rod(b, 0.016, 0.028, l1, from, tcol, 3, Basis(Quaternion(Vector3.UP, d1)))
		var bend := from + d1 * l1
		var d2 := Vector3(cos(ta) * 0.9, -0.45, sin(ta) * 0.9).normalized()
		Flora.rod(b, 0.008, 0.016, rng.randf_range(0.6, 1.0), bend, tcol.lightened(0.05), 3, Basis(Quaternion(Vector3.UP, d2)))
	return b.build()

# One leaf as a curved ribbon. It leaves the stalk at `yaw` rising at angle `rise`, then bends over as
# far as `droop` says. It is narrow where it leaves the sheath, widest a third of the way out, then
# tapers over a long way to a fine point. Five lines run along it: the two edges, which ripple, the
# middle, which sits in a shallow trough (the midrib), and two between. It twists a little along its length.
static func add_leaf(b: Flora.Builder, start: Vector3, yaw: float, length: float, width: float, droop: float, rise: float, curl: float, col_a: Color, col_b: Color, rng: RandomNumberGenerator) -> void:
	var segs := 12
	var across := 5
	var pos := start
	var phase := rng.randf() * TAU
	var twist := rng.randf_range(-0.5, 0.5)
	var first := b.verts.size()
	for i in segs + 1:
		var t := float(i) / float(segs)
		var pitch := lerpf(rise, rise - 1.0 - droop * 1.5, pow(t, 1.25 - curl * 0.45))
		var yaw_t := yaw + twist * t * 0.4
		var flat := Vector3(cos(yaw_t), 0, sin(yaw_t))
		var side := Vector3(-sin(yaw_t), 0, cos(yaw_t)).rotated(flat, twist * t)
		var dir := (flat * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
		var w := width * 0.5 * (0.35 + 0.65 * smoothstep(0.0, 0.12, t)) * pow(1.0 - t, 0.85) * (1.0 + 0.25 * sin(t * 2.6))
		var up := side.cross(dir).normalized()
		if up.y < 0.0:
			up = -up
		var c := col_a.lerp(col_b, t) * (0.95 + 0.1 * rng.randf())
		c.a = 1.0
		for j in across:
			var u := float(j) / float(across - 1)
			var lateral := (u - 0.5) * 2.0   # -1 .. 1
			var edge := absf(lateral)
			var ripple := sin(t * 34.0 + phase + lateral * 1.5) * 0.07 * width * pow(edge, 3.0) * smoothstep(0.1, 0.4, t)
			var p := pos + side * (lateral * w) + up * (edge * edge * 0.22 * w + ripple)   # a shallow V: the middle sits lowest
			b.verts.append(p)
			b.norms.append((up - side * lateral * 0.35).normalized())
			b.cols.append(Look.mute(c))
			b.uvs.append(Vector2(u, t))
			b.uv2s.append(Vector2(0.0, 0.0))   # y = 0 marks a leaf
		pos += dir * (length / float(segs))
	for i in segs:
		var r0 := first + i * across
		var r1 := r0 + across
		for j in across - 1:
			b.idx.append_array([r0 + j, r1 + j, r0 + j + 1, r0 + j + 1, r1 + j, r1 + j + 1])

# ---------- Building the part of the field inside one square ----------

static func build_region(c: Content, site: Dictionary, key: Vector2i, job := {}) -> void:
	var terrain: Terrain = c.terrain
	var rect := c.m.stream.region_rect(key)
	var fx: float = site["x"]
	var fz: float = site["z"]
	var half: float = site["half"]
	var field := Rect2(fx - half, fz - half, half * 2.0, half * 2.0)
	if not field.grow(8.0).intersects(rect.grow(1.0)):
		return
	var rn: Node3D = c.m.stream.region_node(key)
	var seed_base := hash(Vector2i(int(fx), int(fz)))

	# ---- Stalks ----
	var lists: Array = [[], [], []]
	var cols := int(half * 2.0 / SPACE)
	var rows := int(half * 2.0 / ROW)
	# The grid runs a few steps past the field on every side. Out there only the odd stray stalk grows, so the edge is ragged.
	var i_lo := maxi(-3, int((rect.position.x - 2.0 - (fx - half)) / SPACE) - 1)
	var i_hi := mini(cols + 2, int((rect.end.x + 2.0 - (fx - half)) / SPACE) + 1)
	var k_lo := maxi(-2, int((rect.position.y - 2.0 - (fz - half)) / ROW) - 1)
	var k_hi := mini(rows + 1, int((rect.end.y + 2.0 - (fz - half)) / ROW) + 1)
	for k in range(k_lo, k_hi + 1):
		for i in range(i_lo, i_hi + 1):
			var r := RandomNumberGenerator.new()
			r.seed = hash(Vector3i(i, k, seed_base))
			# Planted in ruler-straight rows at even spacing, like a real field. Only the stray stalks outside are scattered.
			var outside := i < 0 or i >= cols or k < 0 or k >= rows
			var wobble := 6.0 if outside else 1.0
			var x := fx - half + (float(i) + 0.5) * SPACE + r.randf_range(-0.06, 0.06) * wobble
			var z := fz - half + (float(k) + 0.5) * ROW + r.randf_range(-0.05, 0.05) * wobble
			if not rect.has_point(Vector2(x, z)):
				continue
			if Vector2(x - fx, z - fz).length() < CLEAR + r.randf_range(-1.0, 1.5):
				continue
			if terrain.near_pool(x, z, 2.0):
				continue
			if outside and r.randf() > 0.2:
				continue   # beyond the field: only the odd stray stalk
			if r.randf() < 0.005:
				continue   # the very odd gap
			var gh := terrain.ground_height(x, z)
			var sc := r.randf_range(0.96, 1.05) * (0.7 if outside else 1.0) * SCALE
			# Every plant faces the same way: its leaves spread across the row, a few degrees off. Some are turned round.
			var face := r.randf_range(-0.12, 0.12) + (PI if r.randf() < 0.5 else 0.0)
			var tilt := Basis.from_euler(Vector3(r.randf_range(-0.02, 0.02), face, r.randf_range(-0.02, 0.02)))
			var xf := Transform3D(tilt.scaled(Vector3(sc, sc, sc)), Vector3(x, gh - 0.5, z))
			lists[r.randi() % 3].append(xf)
	var meshes_now := stalk_meshes()
	var total := 0
	for v in 3:
		var list: Array = lists[v]
		if list.is_empty():
			continue
		total += list.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes_now[v]
		mm.instance_count = list.size()
		for n in list.size():
			mm.set_instance_transform(n, list[n])
			var tr := RandomNumberGenerator.new()
			tr.seed = hash(Vector3i(int(list[n].origin.x * 10.0), int(list[n].origin.z * 10.0), 5))
			var br := tr.randf_range(0.93, 1.06)
			mm.set_instance_color(n, Color(br * tr.randf_range(0.95, 1.06), br, br * tr.randf_range(0.88, 1.0), 1.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = material()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.visibility_range_end = Main.tree_fade_end
		mmi.visibility_range_end_margin = 12.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		rn.add_child(mmi)
	if total > 0:
		# One solid post per stalk, so you cannot walk through the corn.
		if stalk_shape == null:
			stalk_shape = CylinderShape3D.new()
			stalk_shape.radius = 0.45 * SCALE
			stalk_shape.height = STALK_H * 0.9 * SCALE
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta("climbable", true)
		rn.add_child(body)
		# All the posts as one shape of triangles (8-sided tubes, trees.gd), not a shape each: a hundred separate
		# shapes made the physics engine stall for tens of ms whenever a square of corn came into view.
		var faces := PackedVector3Array()
		for v in 3:
			for xf: Transform3D in lists[v]:
				Trees.tube_faces(faces, Transform3D(Basis(), xf.origin + Vector3(0, STALK_H * 0.45 * SCALE, 0)),
					stalk_shape.radius, stalk_shape.height)
		var posts := ConcavePolygonShape3D.new()
		posts.backface_collision = true
		posts.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = posts
		body.add_child(cs)

	# ---- Hiding places: invisible markers that count as bushes ----
	var hx0 := ceilf(rect.position.x / HIDE_STEP) * HIDE_STEP
	var hz0 := ceilf(rect.position.y / HIDE_STEP) * HIDE_STEP
	var hx := hx0
	while hx < rect.end.x:
		var hz := hz0
		while hz < rect.end.y:
			var d := Vector2(hx - fx, hz - fz)
			if field.grow(-3.0).has_point(Vector2(hx, hz)) and d.length() > CLEAR + 2.0 and not terrain.near_pool(hx, hz, 2.0):
				var marker := Node3D.new()
				rn.add_child(marker)
				marker.global_position = Vector3(hx, terrain.ground_height(hx, hz), hz)
				marker.set_meta("bush_r", HIDE_R)
				Registry.add(marker, "bushes")
			hz += HIDE_STEP
		hx += HIDE_STEP

	# ---- Tilled rows and the trampled clearing, drawn as thin soil strips just above the ground ----
	# ---- The scarecrow, built by the square that holds the middle ----
	# Each a later step of its own when there is a building job (content.gd spawn_later), so the field does not all go
	# up in one frame.
	var rest := func() -> void:
		if is_instance_valid(rn):
			build_soil(c, rn, rect, site)
	var crow := func() -> void:
		if is_instance_valid(rn) and rect.has_point(Vector2(fx, fz)):
			build_scarecrow(c, rn, site)
	if job.is_empty():
		rest.call()
		crow.call()
	else:
		c.spawn_later(job, rest)
		c.spawn_later(job, crow)

static func build_soil(c: Content, rn: Node3D, rect: Rect2, site: Dictionary) -> void:
	var terrain: Terrain = c.terrain
	var fx: float = site["x"]
	var fz: float = site["z"]
	var half: float = site["half"]
	var P := SoilParts.new()
	var rows := int(half * 2.0 / ROW)
	var cols := int(half * 2.0 / SPACE)
	var x0 := maxf(rect.position.x, fx - half - 0.6)
	var x1 := minf(rect.end.x, fx + half + 0.6)
	# Each row is a strip as wide as the row spacing: a rounded ridge of tilled earth along the plants, hilled up
	# round the foot of every stalk, falling to a trough halfway to the next row. Side by side the strips make
	# one ploughed surface. Toward the field's edges and the clearing they sink into the ground.
	var across := [-0.5, -0.36, -0.22, -0.1, 0.0, 0.1, 0.22, 0.36, 0.5]
	for k in rows:
		var z := fz - half + (float(k) + 0.5) * ROW
		if z + ROW * 0.5 < rect.position.y or z - ROW * 0.5 > rect.end.y:
			continue
		var za := maxf(z - ROW * 0.5, rect.position.y)
		var zb := minf(z + ROW * 0.5, rect.end.y)
		if zb - za < 0.05:
			continue
		var steps := maxi(1, int(ceilf((x1 - x0) / SOIL_STEP)))
		var start := P.v.size()
		for n in steps + 1:
			var x := lerpf(x0, x1, float(n) / float(steps))
			# Hilled round each stalk: stalks stand every SPACE along the row.
			var si := (x - (fx - half)) / SPACE - 0.5
			var hill := exp(-pow((si - roundf(si)) * SPACE / 0.55, 2.0))
			for a in across:
				var zz := clampf(z + float(a) * ROW, za, zb)
				var u := (zz - z) / ROW   # -0.5 .. 0.5 across the row
				var crest := 0.5 + 0.5 * cos(u * TAU)   # 1 on the row, 0 in the trough
				var h := 0.06 + 0.3 * pow(crest, 1.4) + 0.16 * hill * pow(crest, 6.0)
				# Fade into the ground at the field's edge and at the clearing.
				var edge := minf(minf(x - (fx - half), (fx + half) - x), minf(zz - (fz - half), (fz + half) - zz))
				var fade := clampf((edge + 0.6) / 1.6, 0.0, 1.0)
				fade = minf(fade, clampf((Vector2(x - fx, zz - fz).length() - CLEAR + 0.4) / 1.4, 0.0, 1.0))
				var y := terrain.ground_height(x, zz) + lerpf(-0.18, h, fade)
				P.v.append(Vector3(x, y, zz))
				P.c.append(Color(crest, hill, 1.0, 1.0))   # r: on the crest, g: hilled stalk foot, b: tilled
		var per := across.size()
		for n in steps:
			for a in per - 1:
				var i0 := start + n * per + a
				var i1 := i0 + per
				P.idx.append_array([i0, i1, i0 + 1, i0 + 1, i1, i1 + 1])
	# The clearing: bare, trodden earth in a rough disc, sloping gently into the ground at its rim.
	var cell := 1.0
	var rings := int(ceilf((CLEAR + 1.5) / cell))
	if Rect2(fx - CLEAR - 2.0, fz - CLEAR - 2.0, (CLEAR + 2.0) * 2.0, (CLEAR + 2.0) * 2.0).intersects(rect):
		var segs := 40
		var start := P.v.size()
		for ri in rings + 1:
			var rr := float(ri) / float(rings) * (CLEAR + 1.5)
			for si in segs:
				var ang := TAU * float(si) / float(segs)
				var wob := 1.0 + 0.08 * sin(ang * 3.0 + fx) + 0.05 * sin(ang * 7.0 + fz)
				var r2 := rr * wob
				var x := fx + cos(ang) * r2
				var zz := fz + sin(ang) * r2
				var rim := clampf((r2 - CLEAR + 0.5) / 1.5, 0.0, 1.0)
				P.v.append(Vector3(x, terrain.ground_height(x, zz) + lerpf(0.1, -0.15, rim), zz))
				P.c.append(Color(0.0, 0.0, 0.0, 1.0))   # b = 0: trodden, not tilled
		for ri in rings:
			for si in segs:
				var a0 := start + ri * segs + si
				var a1 := start + ri * segs + (si + 1) % segs
				P.idx.append_array([a0, a0 + segs, a1, a1, a0 + segs, a1 + segs])
	if P.idx.is_empty():
		return
	var nrm := PackedVector3Array()
	nrm.resize(P.v.size())
	for t in range(0, P.idx.size(), 3):
		var fn := (P.v[P.idx[t + 1]] - P.v[P.idx[t]]).cross(P.v[P.idx[t + 2]] - P.v[P.idx[t]])
		for q in 3:
			nrm[P.idx[t + q]] += fn
	for q in nrm.size():
		nrm[q] = nrm[q].normalized() if nrm[q].length() > 0.0 else Vector3.UP
		if nrm[q].y < 0.0:
			nrm[q] = -nrm[q]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P.v
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_COLOR] = P.c
	arrays[Mesh.ARRAY_INDEX] = P.idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if soil_mat == null:
		var sh := Shader.new()
		sh.code = SOIL_SHADER
		soil_mat = ShaderMaterial.new()
		soil_mat.shader = sh
	mi.material_override = soil_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rn.add_child(mi)

const SOIL_STEP := 0.8
class SoilParts:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()

# Tilled earth, drawn per pixel. COLOR.r: on the ridge crest (1) or down in the trough (0); COLOR.g: the hill
# at a stalk's foot; COLOR.b: tilled (1) or trodden flat (0, the clearing).
#   crumbs    the ridges are broken into small clods with gaps between, dry and pale on top where the sun
#             reaches, darker and damp in the troughs
#   litter    bits of dry corn leaf and old stalk lying along the troughs, a few pebbles, and the odd weed
#   trodden   the clearing is packed smooth, with faint scuffs and boot-print shapes
const SOIL_SHADER := """
shader_type spatial;
varying vec3 wp;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
// Cells: distance to the nearest point and that point's id, for clods and pebbles.
vec2 cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float best = 9.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(h21(i + g), h21(i + g + 17.0));
			float d = length(g + o - f);
			if (d < best) { best = d; id = h21(i + g + 5.0); }
		}
	}
	return vec2(best, id);
}

void vertex() {
	wp = VERTEX;
}

void fragment() {
	vec2 p = wp.xz;
	float crest = COLOR.r;
	float hill = COLOR.g;
	float tilled = COLOR.b;
	// Clods: small rounded lumps with dark gaps, smaller and tighter on the ridge.
	vec2 cl = cells(p * mix(3.2, 4.5, crest));
	float clod = smoothstep(0.85, 0.3, cl.x + (vn(p * 9.0) - 0.5) * 0.25);
	float crumbs = vn(p * 22.0) * 0.6 + vn(p * 55.0) * 0.4;
	float big = vn(p * 0.35);
	vec3 dry = vec3(0.42, 0.35, 0.28);
	vec3 damp = vec3(0.19, 0.15, 0.11);
	float wet = (1.0 - crest) * 0.75 + (1.0 - clod) * 0.25;
	vec3 col = mix(dry, damp, clamp(wet - big * 0.25, 0.0, 1.0));
	col *= 0.82 + 0.3 * crumbs;
	col *= mix(0.84, 1.03, clod) * (0.94 + 0.12 * cl.y);
	// Trodden ground in the clearing: packed and smoother, a little greyer, with scuffs.
	vec3 packed = vec3(0.4, 0.33, 0.25) * (0.85 + 0.2 * vn(p * 3.0) + 0.12 * (crumbs - 0.5));
	float scuff = smoothstep(0.62, 0.7, vn(vec2(p.x * 0.8, p.y * 2.5) + 9.0));
	packed *= 1.0 - scuff * 0.15;
	col = mix(packed, col, tilled);
	// Pebbles: a few small pale stones.
	vec2 pb = cells(p * 1.6 + 40.0);
	float peb = smoothstep(0.085, 0.05, pb.x + vn(p * 30.0) * 0.03) * step(0.86, pb.y);
	col = mix(col, vec3(0.46, 0.43, 0.39) * (0.75 + 0.4 * crumbs), peb);
	// Litter in the troughs: dry slivers of corn leaf lying roughly along the rows, and old stalk bits.
	float trough = (1.0 - crest) * tilled;
	vec2 lp = vec2(p.x * 1.4 + vn(p * 0.7) * 2.0, p.y * 3.0);
	vec2 lc = cells(lp);
	float sliver = smoothstep(0.16, 0.09, lc.x) * step(0.8, lc.y) * smoothstep(0.3, 0.7, trough);
	col = mix(col, vec3(0.55, 0.47, 0.31) * (0.75 + 0.4 * lc.y), sliver * 0.8);
	// The odd small weed in the troughs and at the clearing's rim.
	vec2 wc = cells(p * 2.2 + 70.0);
	float weed = smoothstep(0.16, 0.06, wc.x) * step(0.86, wc.y) * max(trough, 1.0 - tilled);
	col = mix(col, vec3(0.2, 0.3, 0.09) * (0.8 + 0.5 * crumbs), weed);
	// Darker, freshly hilled earth round each stalk's foot.
	col = mix(col, damp * 1.25, hill * crest * 0.35);
	ALBEDO = pow(col, vec3(2.2));
	ROUGHNESS = 0.97;
	SPECULAR = 0.25;
	// Bump: the clods and crumbs.
	float h = clod * 0.6 + crumbs * 0.25 + peb * 0.5;
	h = mix(vn(p * 3.0) * 0.3 + crumbs * 0.1, h, tilled);
	float bump = 0.16 * (1.0 - smoothstep(12.0, 40.0, length(VERTEX)));
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	float hx = dFdx(h);
	float hy = dFdy(h);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 0.000001) {
		vec3 grad = sign(det) * (hx * r1 + hy * r2);
		NORMAL = normalize(abs(det) * NORMAL - bump * grad);
	}
	AO = mix(0.7, 1.0, clod) * mix(1.0, 0.85, trough * tilled);
	AO_LIGHT_AFFECT = 0.4;
}
"""

# ---------- The scarecrow ----------

# The scarecrow itself is modelled in scarecrow.gd; this places it and makes it solid.
static func build_scarecrow(c: Content, rn: Node3D, site: Dictionary) -> void:
	var terrain: Terrain = c.terrain
	var fx: float = site["x"]
	var fz: float = site["z"]
	var gh := terrain.ground_height(fx, fz)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("climbable", true)
	rn.add_child(body)
	body.global_position = Vector3(fx, gh, fz)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(fx), int(fz)))
	body.rotation = Vector3(0.02, rng.randf() * TAU, 0.04)   # leans a little, as an old scarecrow does
	body.scale = Vector3.ONE * 0.6   # built 18 tall, a little over the height of the corn once shrunk
	var mi := MeshInstance3D.new()
	mi.mesh = Scarecrow.mesh()
	mi.material_override = Scarecrow.material()
	mi.visibility_range_end = Main.tree_fade_end
	mi.visibility_range_end_margin = 12.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	body.add_child(mi)
	MeshCollision.add(body, mi.mesh, mi.transform)
	c.add_obstacle({"pos": Vector3(fx, gh, fz), "radius": 1.6})
