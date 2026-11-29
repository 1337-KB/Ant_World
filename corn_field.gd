class_name CornField
extends RefCounted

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

static var meshes: Array = []
static var corn_mat: ShaderMaterial
static var soil_mat: StandardMaterial3D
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
	vec3 col = COLOR.rgb;
	float rough = 0.8;
	float leaf = 1.0 - UV2.y;
	if (leaf > 0.5) {
		float across = abs(UV.x - 0.5) * 2.0;
		float rib = smoothstep(0.1, 0.0, across);
		float veins = 0.5 + 0.5 * sin(UV.x * 70.0 + hash(vec2(floor(UV.y * 8.0), 1.0)) * 6.0);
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
		// Kernels: gold parts get a bumpy grid of little round kernels.
		if (COLOR.r > 0.75 && COLOR.b < 0.35) {
			float k = sin(opos.x * 26.0) * sin(opos.y * 26.0) * sin(opos.z * 26.0);
			col *= 0.8 + 0.3 * smoothstep(-0.4, 0.6, k);
			rough = 0.4;
		}
	}
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(vec3(lum), col, 1.2);   // a touch more colour
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	BACKLIGHT = ALBEDO * 0.3;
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

static func make_stalk(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 700 + variant * 31
	var b := Flora.Builder.new()
	b.has_cards = true   # keeps the picture coordinates, which the leaves need for veins and tips
	var ripe := float(variant) / 2.0   # 0 = green, 1 = golden
	var stem := Color(0.28, 0.5, 0.12).lerp(Color(0.48, 0.55, 0.18), ripe * 0.45)
	var leaf_base := Color(0.1, 0.36, 0.05).lerp(Color(0.24, 0.44, 0.08), ripe * 0.4)
	var leaf_tip := Color(0.22, 0.52, 0.08).lerp(Color(0.4, 0.54, 0.14), ripe * 0.4)
	# The stalk: tapering pieces with a swollen, darker joint between each.
	var radii := [0.46, 0.37, 0.29, 0.21, 0.14]
	var node_y := [0.0, rng.randf_range(2.4, 3.4), rng.randf_range(5.6, 7.0), rng.randf_range(9.2, 10.6), STALK_H]   # joints are not evenly spaced
	for i in 4:
		var y0: float = node_y[i]
		Flora.rod(b, radii[i + 1], radii[i], float(node_y[i + 1]) - y0, Vector3(0, y0, 0), stem, 7)
		if i > 0:
			Flora.ball(b, radii[i] * 1.05, Vector3(0, y0, 0), Vector3(1, 0.3, 1), stem.darkened(0.06), 7, 3)
			# A leaf sheath wraps the stalk above each joint, a little wider and lighter than the stalk.
			Flora.rod(b, radii[i] * 1.02, radii[i] * 1.2, rng.randf_range(0.9, 1.5), Vector3(0, y0 - 0.1, 0), stem.lightened(0.1), 7)
	# Long arching leaves, turning round the stalk: a smooth, rippled ribbon with a trough down the middle.
	var a0 := PI / 2.0   # leaves alternate left and right in one plane, across the row
	for k in 7:
		var y := 1.2 + float(k) * 1.7
		var a := a0 + float(k) * PI + rng.randf_range(-0.3, 0.3)
		var length := rng.randf_range(6.5, 8.5) - float(k) * 0.4
		var width := rng.randf_range(1.0, 1.35) - float(k) * 0.04
		add_leaf(b, Vector3(cos(a) * 0.25, y, sin(a) * 0.25), a, length, width, 1.0 - 1.6 * float(k) / 7.0 + rng.randf_range(-0.2, 0.2), 0.95, 0.9, leaf_base, leaf_tip, rng)
	# Ears: a cob wrapped in layers of husk leaves, with silk out of the top and a few gold kernels showing.
	var ears := 2 if variant == 2 else 1
	for e in ears:
		var ea := PI / 2.0 + (PI if (e + variant) % 2 == 1 else 0.0) + rng.randf_range(-0.2, 0.2)   # ears sit on alternate sides
		var ey := 6.0 + float(e) * 2.0 + rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(ea), 0, sin(ea))
		var lean := rng.randf_range(0.7, 1.0)
		var tilt := Basis(Vector3(-sin(ea), 0, cos(ea)), -lean)   # angled well out from the stalk, not straight up
		var base := Vector3(0, ey, 0) + out * 0.5
		Flora.ball(b, 0.42, base + tilt.y * 2.1, Vector3(1.0, 3.4, 1.0), Color(0.98, 0.78, 0.12), 8, 5, tilt)   # the cob
		var husk_a := Color(0.38, 0.55, 0.18).lerp(Color(0.52, 0.58, 0.22), ripe * 0.3)
		var husk_b := Color(0.5, 0.66, 0.26).lerp(Color(0.62, 0.7, 0.3), ripe * 0.3)
		for h in 4:
			var ha := ea + (float(h) - 1.5) * 0.9
			add_leaf(b, base + Vector3(cos(ha), 0, sin(ha)) * 0.12, ha, 2.0 - float(h % 2) * 0.3, 0.72, -0.62, PI / 2.0 - lean + 0.07 - float(h) * 0.03, 0.25, husk_a, husk_b, rng)
		for sk in 7:
			var sa := rng.randf() * TAU
			var sd := (tilt.y + Vector3(cos(sa), 0.15, sin(sa)) * 0.55).normalized()
			Flora.rod(b, 0.015, 0.06, 1.5, base + tilt.y * 3.6, Color(0.42, 0.26, 0.1), 3, Basis(Quaternion(Vector3.UP, sd)))
	# The tassel at the top.
	var top := Vector3(0, STALK_H, 0)
	Flora.rod(b, 0.03, 0.09, 2.4, top, Color(0.82, 0.72, 0.38), 4)
	for t in 7:
		var ta := TAU * float(t) / 7.0 + rng.randf() * 0.3
		var td := Vector3(cos(ta) * 0.7, 0.8, sin(ta) * 0.7).normalized()
		Flora.rod(b, 0.012, 0.045, 2.1, top + Vector3(0, 0.6, 0), Color(0.8, 0.7, 0.36), 3, Basis(Quaternion(Vector3.UP, td)))
	return b.build()

# One leaf as a curved ribbon. It leaves the stalk at `yaw` rising at about 50 degrees, then bends over as
# far as `droop` says. It is narrow at the root, widest around a third of the way out, then tapers to a
# point. The edge is rippled, and the middle sits lower than the sides, like a real corn leaf.
static func add_leaf(b: Flora.Builder, start: Vector3, yaw: float, length: float, width: float, droop: float, rise: float, curl: float, col_a: Color, col_b: Color, rng: RandomNumberGenerator) -> void:
	var segs := 7
	var side := Vector3(-sin(yaw), 0, cos(yaw))
	var flat := Vector3(cos(yaw), 0, sin(yaw))
	var pos := start
	var phase := rng.randf() * TAU
	var first := b.verts.size()
	for i in segs + 1:
		var t := float(i) / float(segs)
		var pitch := lerpf(rise, rise - 1.0 - droop * 1.6, pow(t, 1.3 - curl * 0.5))
		var dir := flat * cos(pitch) + Vector3.UP * sin(pitch)
		var w := width * 0.5 * smoothstep(0.0, 0.18, t) * (1.0 - pow(t, 2.4)) * (1.0 + 0.4 * sin(t * 3.1))
		var ripple := sin(t * 20.0 + phase) * 0.06 * width * t
		var up := side.cross(dir).normalized()
		var n := dir.cross(side).normalized()
		if n.y < 0.0:
			n = -n
		var trough := 0.18 * w
		var c := col_a.lerp(col_b, t) * (0.92 + 0.16 * rng.randf())
		c.a = 1.0
		for j in 3:
			var u := float(j) / 2.0
			var lateral := (u - 0.5) * 2.0   # -1, 0, 1
			var p := pos + side * (lateral * w) + up * (ripple * absf(lateral) - (trough if j == 1 else 0.0) * 0.0) + Vector3.UP * (absf(lateral) * trough) + dir * (ripple * lateral * 0.5)
			b.verts.append(p)
			b.norms.append((n + side * lateral * 0.45).normalized())
			b.cols.append(Look.mute(c))
			b.uvs.append(Vector2(u, t))
			b.uv2s.append(Vector2(0.0, 0.0))   # y = 0 marks a leaf
		pos += dir * (length / float(segs))
	for i in segs:
		var r0 := first + i * 3
		var r1 := r0 + 3
		b.idx.append_array([r0, r1, r0 + 1, r0 + 1, r1, r1 + 1, r0 + 1, r1 + 1, r0 + 2, r0 + 2, r1 + 1, r1 + 2])

# ---------- Building the part of the field inside one square ----------

static func build_region(c: Content, site: Dictionary, key: Vector2i) -> void:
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
		mmi.visibility_range_end = Main.TREE_FADE_END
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
		for v in 3:
			for xf: Transform3D in lists[v]:
				var cs := CollisionShape3D.new()
				cs.shape = stalk_shape
				cs.position = xf.origin + Vector3(0, STALK_H * 0.45 * SCALE, 0)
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
	build_soil(c, rn, rect, site)

	# ---- The scarecrow, built by the square that holds the middle ----
	if rect.has_point(Vector2(fx, fz)):
		build_scarecrow(c, rn, site)

static func build_soil(c: Content, rn: Node3D, rect: Rect2, site: Dictionary) -> void:
	var terrain: Terrain = c.terrain
	var fx: float = site["x"]
	var fz: float = site["z"]
	var half: float = site["half"]
	var b := Flora.Builder.new()
	var furrow := Color(0.2, 0.13, 0.08)
	var rows := int(half * 2.0 / ROW)
	var x0 := maxf(rect.position.x, fx - half)
	var x1 := minf(rect.end.x, fx + half)
	for k in rows:
		var z := fz - half + (float(k) + 0.5) * ROW
		if z < rect.position.y - 1.2 or z > rect.end.y + 1.2:
			continue
		var x := x0
		while x < x1:
			var xn := minf(x + 2.0, x1)
			var mid := Vector2((x + xn) * 0.5 - fx, z - fz)
			if mid.length() > CLEAR + 1.0 and not terrain.near_pool(x, z, 1.0):
				ridge(b, terrain, x, xn, z, 0.8, 0.35, furrow)
			x = xn
	# The clearing: bare, packed earth in a rough disc.
	var cell := 1.5
	var cx := floorf(maxf(rect.position.x, fx - CLEAR - 2.0) / cell) * cell
	while cx < minf(rect.end.x, fx + CLEAR + 2.0):
		var cz := floorf(maxf(rect.position.y, fz - CLEAR - 2.0) / cell) * cell
		while cz < minf(rect.end.y, fz + CLEAR + 2.0):
			if Vector2(cx + 1.0 - fx, cz + 1.0 - fz).length() < CLEAR - 0.5:
				var shade := 0.9 + 0.2 * fposmod(sin(cx * 12.9 + cz * 78.2) * 43758.5, 1.0)
				quad(b, terrain, cx, cx + cell, cz, cz + cell, 0.14, Color(0.34, 0.24, 0.15) * shade)
			cz += cell
		cx += cell
	if b.verts.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = b.build()
	if soil_mat == null:
		soil_mat = vertex_color_mat(1.0)
	mi.material_override = soil_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rn.add_child(mi)

# A low ridge of tilled earth along a row: its crest stands above the ground and its sides sink into it, so it
# shows even if the ground mesh sits a little higher or lower than the height the code expects.
static func ridge(b: Flora.Builder, terrain: Terrain, xa: float, xb: float, z: float, half_w: float, height: float, col: Color) -> void:
	var base := b.verts.size()
	for x in [xa, xb]:
		var gh := terrain.ground_height(x, z)
		for j in 3:
			var dz := (float(j) - 1.0) * half_w
			var y := gh + (height if j == 1 else -0.1)
			b.verts.append(Vector3(x, y, z + dz))
			b.norms.append(Vector3(0.0, 0.8, float(j - 1) * 0.6).normalized())
			b.cols.append(Look.mute(col))
	b.idx.append_array([base, base + 3, base + 1, base + 1, base + 3, base + 4, base + 1, base + 4, base + 2, base + 2, base + 4, base + 5])

# A flat quad that follows the ground, lifted a little so it does not sink into it.
static func quad(b: Flora.Builder, terrain: Terrain, xa: float, xb: float, za: float, zb: float, lift: float, col: Color) -> void:
	var base := b.verts.size()
	for p in [Vector2(xa, za), Vector2(xb, za), Vector2(xb, zb), Vector2(xa, zb)]:
		b.verts.append(Vector3(p.x, terrain.ground_height(p.x, p.y) + lift, p.y))
		b.norms.append(Vector3.UP)
		b.cols.append(Look.mute(col))
	b.idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

# ---------- The scarecrow ----------

static func build_scarecrow(c: Content, rn: Node3D, site: Dictionary) -> void:
	var terrain: Terrain = c.terrain
	var fx: float = site["x"]
	var fz: float = site["z"]
	var b := Flora.Builder.new()
	var wood := Color(0.36, 0.25, 0.14)
	var shirt_a := Color(0.55, 0.2, 0.16)
	var shirt_b := Color(0.4, 0.13, 0.11)
	var denim := Color(0.26, 0.31, 0.43)
	var straw := Color(0.82, 0.68, 0.3)
	var burlap := Color(0.72, 0.6, 0.38)
	var dark := Color(0.06, 0.05, 0.05)

	# The post, which goes down into the ground and up past the head.
	Flora.rod(b, 0.4, 0.5, 18.0, Vector3(0, -1.0, 0), wood, 7)
	# Trousers: two stuffed legs, patched, with straw poking out at the bottom.
	for s in [-1.0, 1.0]:
		var lean := Basis(Vector3.BACK, -s * 0.12)
		Flora.rod(b, 0.85, 0.7, 4.6, Vector3(s * 0.9, 3.6, 0.1), denim, 8, lean)
		Flora.rod(b, 0.4, 0.4, 0.2, Vector3(s * 0.9 + s * 0.5, 6.0, 0.7), Color(0.5, 0.4, 0.2), 4)   # a patch
		for t in 7:
			var ta := TAU * float(t) / 7.0
			var td := Vector3(cos(ta) * 0.35, -1.0, sin(ta) * 0.35).normalized()
			Flora.rod(b, 0.03, 0.06, 1.7, Vector3(s * 0.9 + s * 0.55, 3.7, 0.1), straw, 3, Basis(Quaternion(Vector3.UP, td)))
	# Shirt: stacked bands, so it looks checked, and a belt of rope.
	for i in 5:
		var y := 7.6 + float(i) * 1.0
		var cm := CylinderMesh.new()
		cm.top_radius = lerpf(1.7, 1.5, float(i) / 4.0)
		cm.bottom_radius = lerpf(1.75, 1.6, float(i) / 4.0)
		cm.height = 1.0
		cm.radial_segments = 10
		cm.rings = 1
		b.add(cm, Transform3D(Basis.IDENTITY, Vector3(0, y + 0.5, 0)), shirt_a if i % 2 == 0 else shirt_b)
	var belt := CylinderMesh.new()
	belt.top_radius = 1.8
	belt.bottom_radius = 1.8
	belt.height = 0.35
	belt.radial_segments = 10
	belt.rings = 1
	b.add(belt, Transform3D(Basis.IDENTITY, Vector3(0, 8.0, 0)), Color(0.55, 0.42, 0.22))
	# Arms along the crossbar, with cuffs and straw hands.
	Flora.rod(b, 0.32, 0.32, 13.0, Vector3(-6.5, 12.2, -0.1), wood, 6, Basis(Vector3.BACK, -PI / 2.0))
	for s in [-1.0, 1.0]:
		Flora.rod(b, 0.75, 0.9, 5.2, Vector3(s * 1.0, 12.2, 0), shirt_a, 8, Basis(Vector3.BACK, -s * PI / 2.0))
		for t in 9:
			var ta := TAU * float(t) / 9.0
			var td := Vector3(s * 1.0, cos(ta) * 0.5, sin(ta) * 0.5).normalized()
			Flora.rod(b, 0.03, 0.07, 1.9, Vector3(s * 6.1, 12.2, 0), straw, 3, Basis(Quaternion(Vector3.UP, td)))
	# Straw bursting out of the collar.
	for t in 12:
		var ta := TAU * float(t) / 12.0
		var td := Vector3(cos(ta) * 0.6, 0.7, sin(ta) * 0.6).normalized()
		Flora.rod(b, 0.03, 0.07, 1.3, Vector3(cos(ta) * 0.9, 12.5, sin(ta) * 0.9), straw, 3, Basis(Quaternion(Vector3.UP, td)))
	# Head: a stuffed sack with a face stitched on.
	Flora.ball(b, 1.7, Vector3(0, 14.6, 0), Vector3(1.0, 1.08, 1.0), burlap, 12, 8)
	Flora.ball(b, 0.28, Vector3(-0.65, 15.0, 1.45), Vector3(1, 1, 0.6), dark, 6, 4)
	Flora.ball(b, 0.28, Vector3(0.65, 15.0, 1.45), Vector3(1, 1, 0.6), dark, 6, 4)
	Flora.ball(b, 0.3, Vector3(0, 14.3, 1.7), Vector3(1, 1, 1), burlap.darkened(0.18), 6, 4)   # the nose
	for i in 5:
		var mx := (float(i) - 2.0) * 0.38
		var bm := BoxMesh.new()
		bm.size = Vector3(0.1, 0.34, 0.1)
		b.add(bm, Transform3D(Basis(Vector3.BACK, mx * 0.3), Vector3(mx, 13.55 + absf(mx) * 0.25, 1.42)), dark)
	# The straw hat: a wide brim, a crown, a band, and a few straws sticking out.
	var hat_tilt := Basis(Vector3.BACK, 0.1)
	var brim := CylinderMesh.new()
	brim.top_radius = 3.2
	brim.bottom_radius = 3.2
	brim.height = 0.18
	brim.radial_segments = 16
	brim.rings = 1
	b.add(brim, Transform3D(hat_tilt, Vector3(0, 16.0, 0)), straw)
	var crown := CylinderMesh.new()
	crown.top_radius = 1.15
	crown.bottom_radius = 1.6
	crown.height = 1.7
	crown.radial_segments = 12
	crown.rings = 1
	b.add(crown, Transform3D(hat_tilt, Vector3(0.1, 16.95, 0)), straw.darkened(0.08))
	var band := CylinderMesh.new()
	band.top_radius = 1.62
	band.bottom_radius = 1.66
	band.height = 0.4
	band.radial_segments = 12
	band.rings = 1
	b.add(band, Transform3D(hat_tilt, Vector3(0.05, 16.4, 0)), Color(0.5, 0.15, 0.12))
	for t in 6:
		var ta := TAU * float(t) / 6.0 + 0.4
		var td := Vector3(cos(ta), 0.35, sin(ta)).normalized()
		Flora.rod(b, 0.025, 0.05, 1.2, Vector3(cos(ta) * 3.0, 15.95, sin(ta) * 3.0), straw, 3, Basis(Quaternion(Vector3.UP, td)))
	# Two crows sitting on the arms.
	for s in [-1.0, 1.0]:
		var cp := Vector3(s * 4.6, 12.95, 0.0)
		var yaw := Basis(Vector3.UP, 0.3 * s)
		Flora.ball(b, 0.62, cp + Vector3(0, 0.45, 0), Vector3(1.0, 0.85, 1.6), Color(0.07, 0.07, 0.09), 8, 5, yaw)
		Flora.ball(b, 0.36, cp + yaw * Vector3(0, 0.95, 0.85), Vector3.ONE, Color(0.07, 0.07, 0.09), 7, 4)
		Flora.rod(b, 0.0, 0.1, 0.5, cp + yaw * Vector3(0, 0.95, 1.1), Color(0.3, 0.25, 0.12), 4, Basis(yaw * Vector3.RIGHT, PI / 2.0))
		Flora.rod(b, 0.0, 0.2, 1.1, cp + yaw * Vector3(0, 0.55, -0.9), Color(0.05, 0.05, 0.07), 4, Basis(yaw * Vector3.RIGHT, -PI / 2.0 - 0.3))   # tail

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
	mi.mesh = b.build()
	mi.material_override = vertex_color_mat()
	mi.visibility_range_end = Main.TREE_FADE_END
	mi.visibility_range_end_margin = 12.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	body.add_child(mi)
	# Solid parts: the post, the crossbar, the body and the head.
	var post := CylinderShape3D.new()
	post.radius = 0.55
	post.height = 18.0
	var post_cs := CollisionShape3D.new()
	post_cs.shape = post
	post_cs.position = Vector3(0, 8.0, 0)
	body.add_child(post_cs)
	var bar := BoxShape3D.new()
	bar.size = Vector3(13.0, 0.9, 0.9)
	var bar_cs := CollisionShape3D.new()
	bar_cs.shape = bar
	bar_cs.position = Vector3(0, 12.2, 0)
	body.add_child(bar_cs)
	var torso := CylinderShape3D.new()
	torso.radius = 1.6
	torso.height = 5.0
	var torso_cs := CollisionShape3D.new()
	torso_cs.shape = torso
	torso_cs.position = Vector3(0, 10.1, 0)
	body.add_child(torso_cs)
	var head := SphereShape3D.new()
	head.radius = 1.6
	var head_cs := CollisionShape3D.new()
	head_cs.shape = head
	head_cs.position = Vector3(0, 14.6, 0)
	body.add_child(head_cs)
	c.add_obstacle({"pos": Vector3(fx, gh, fz), "radius": 1.6})
