class_name TrapModels
extends RefCounted

# What the five traps look like, built from natural things at an ant's scale, with real materials and no glow:
#
#   Silk trap      a sheet web slung low between dry grass stubs: fine irregular threads, sagging in the
#                  middle, held out by guy lines, with a few beads of dew catching the light.
#   Resin trap     a pool of tree resin settled into a scrape: glossy amber, deep and dark in the middle,
#                  thin and golden at the rim, with grit and a twig half sunk in it and a few trapped bubbles.
#   Pit trap       a hole dug into the floor and covered over with dry grass stems laid crosswise and dead
#                  leaves, the dug-out soil heaped in clods round the rim, the dark of the pit showing through.
#   Acid trap      a swollen sac of formic acid half buried in the soil: pale, translucent and veined,
#                  wet beads beside it, earth heaped round its edges to hide it.
#   Collapse trap  a cairn of loosened stones propped on a twig, with a fibre trip line pegged across the floor.
#
# build(type, radius) returns the model with the ground at y = 0. Textures and the shared pieces (web,
# rock meshes) are made once and reused.

const Logs := preload("res://world_content/structures/log_maker.gd")

static var web_tex: ImageTexture
static var mats := {}

static func build(type: String, radius: float, seed_v: int = 0) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(type) + seed_v
	var root := Node3D.new()
	match type:
		"trap":
			silk_trap(root, radius, rng)
		"resin_trap":
			resin_trap(root, radius, rng)
		"pit_trap":
			pit_trap(root, radius, rng)
		"acid_trap":
			acid_trap(root, radius, rng)
		"collapse_trap":
			collapse_trap(root, radius, rng)
	return root

# ---------- Shared materials and pieces ----------

static func mat(key: String) -> StandardMaterial3D:
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"silk":
			m.albedo_texture = web_texture()
			m.albedo_color = Color(0.9, 0.92, 0.95, 0.85)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.3
			m.metallic_specular = 0.8
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		"thread":
			m.albedo_color = Color(0.9, 0.92, 0.95, 0.7)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.3
			m.metallic_specular = 0.8
		"dew":
			m.albedo_color = Color(0.85, 0.92, 1.0, 0.35)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.02
			m.metallic = 0.3
			m.metallic_specular = 1.0
			m.rim_enabled = true
			m.rim = 0.6
		"resin":
			m.vertex_color_is_srgb = true
			m.vertex_color_use_as_albedo = true
			m.albedo_color = Color(1, 1, 1, 0.9)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.metallic_specular = 0.9
			m.clearcoat_enabled = true
			m.clearcoat = 1.0
			m.clearcoat_roughness = 0.02
		"bubble":
			m.albedo_color = Color(1.0, 0.8, 0.5, 0.25)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.02
			m.metallic_specular = 1.0
		"pit":
			m.vertex_color_is_srgb = true
			m.vertex_color_use_as_albedo = true
			m.roughness = 1.0
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"leaf":
			m.vertex_color_is_srgb = true
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.9
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"straw":
			m.vertex_color_is_srgb = true
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.75
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"sac":
			m.albedo_texture = vein_texture()
			m.albedo_color = Color(0.62, 0.58, 0.3, 0.5)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.12
			m.metallic_specular = 0.9
			m.rim_enabled = true
			m.rim = 0.5
			m.rim_tint = 0.6
			m.subsurf_scatter_enabled = false
		"acid":
			m.albedo_color = Color(0.92, 0.95, 0.7, 0.5)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.02
			m.metallic_specular = 1.0
		"cord":
			m.albedo_color = Color(0.62, 0.55, 0.38)
			m.roughness = 0.9
	mats[key] = m
	return m

static func rock_mat(tint: Color) -> StandardMaterial3D:
	var key := "rock" + tint.to_html()
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true   # the rock's own banding and shades (rock_maker.gd)
	m.albedo_color = tint
	m.roughness = 0.95
	mats[key] = m
	return m

# A weathered stone (rock_maker.gd) of about radius r, half settled into the ground.
static func stone(root: Node3D, at: Vector3, r: float, tint: Color, rng: RandomNumberGenerator, squash: float = 1.0) -> MeshInstance3D:
	var rock := RockMaker.pick(0.4, rng)
	var mi := MeshInstance3D.new()
	mi.mesh = rock["mesh"]
	mi.material_override = rock_mat(tint)
	var s := r / 0.4
	mi.scale = Vector3(s, s * squash, s)
	mi.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	return mi

# A clod of dug soil: a stone shape, flattened, in earth colours.
static func clod(root: Node3D, at: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	var g := rng.randf_range(0.75, 1.0)
	stone(root, at, r, Color(0.5 * g, 0.38 * g, 0.26 * g), rng, rng.randf_range(0.45, 0.7))

# A dry twig or grass stem (log_maker.gd), from a toward b.
static func twig(root: Node3D, a: Vector3, b: Vector3, r: float, col: Color, seed_v: int) -> void:
	var length := a.distance_to(b)
	var mi := MeshInstance3D.new()
	mi.mesh = Logs.get_mesh(length, r, col, seed_v % 6, false)
	mi.material_override = Logs.material()
	root.add_child(mi)
	mi.position = (a + b) * 0.5
	var d := (b - a).normalized()
	# The log mesh lies along its own x axis.
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var z := d.cross(up).normalized()
	mi.basis = Basis(d, z.cross(d).normalized(), z)

# A thin straight line (a thread or cord) from a to b.
static func line(root: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 5
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.position = (a + b) * 0.5
	var d := (b - a).normalized()
	var side := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.basis = Basis(side, d, side.cross(d))

static func bead(root: Node3D, at: Vector3, r: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 1.7   # beads sit a little flattened
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	root.add_child(mi)

# A dead leaf, curled and a little crumpled, lying at `at` turned by yaw.
static func dead_leaf(root: Node3D, at: Vector3, length: float, yaw: float, rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var w := length * rng.randf_range(0.28, 0.4)
	var curl := rng.randf_range(0.15, 0.35) * length
	var base := Color(0.3, 0.19, 0.09).lerp(Color(0.45, 0.32, 0.15), rng.randf())
	for i in n:
		for k in 2:
			var t0 := float(i) / n
			var t1 := float(i + 1) / n
			var quad := []
			for t: float in [t0, t1]:
				var half := w * pow(sin(PI * t), 0.8)
				for s: float in [-1.0, 0.0, 1.0]:
					var x := (t - 0.5) * length
					var z := s * half
					var y := curl * (z / maxf(w, 0.001)) * (z / maxf(w, 0.001)) + 0.02 * sin(t * 9.0 + s * 2.0) + 0.04 * t * t
					quad.append(Vector3(x, y, z))
			var a: Vector3 = quad[k]
			var b: Vector3 = quad[k + 1]
			var c: Vector3 = quad[k + 3]
			var d: Vector3 = quad[k + 4]
			var col := base.darkened(0.15 if k == 0 else 0.0)
			for v: Vector3 in [a, c, b, b, c, d]:
				st.set_color(col)
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat("leaf")
	mi.position = at
	mi.rotation.y = yaw
	root.add_child(mi)

# ---------- Silk trap ----------

static func silk_trap(root: Node3D, R: float, rng: RandomNumberGenerator) -> void:
	# The sheet: a disc slung between anchors, highest at the rim and sagging toward the middle.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 8
	var segs := 36
	var rim := []
	for k in segs + 1:
		rim.append(R * (0.86 + 0.14 * sin(k * 2.7 + 1.3) * sin(k * 0.9)))
	for i in rings:
		for k in segs:
			var pts := []
			for dr: int in [0, 1]:
				for dk: int in [0, 1]:
					var t := float(i + dr) / rings
					var a := TAU * float(k + dk) / segs
					var r: float = float(rim[k + dk]) * t
					var h := 0.07 + 0.2 * t * t   # sags in the middle, lifted at the edge
					pts.append([Vector3(cos(a) * r, h, sin(a) * r), Vector2(0.5 + 0.5 * cos(a) * t, 0.5 + 0.5 * sin(a) * t)])
			for idx: int in [0, 2, 1, 1, 2, 3]:
				st.set_uv(pts[idx][1])
				st.add_vertex(pts[idx][0])
	st.generate_normals()
	var sheet := MeshInstance3D.new()
	sheet.mesh = st.commit()
	sheet.material_override = mat("silk")
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sheet)
	# Dry grass stubs round the edge hold it up, each with a guy line to the sheet.
	var stubs := 6
	for i in stubs:
		var a := TAU * (float(i) + rng.randf_range(-0.25, 0.25)) / stubs
		var dir := Vector3(cos(a), 0, sin(a))
		var foot := dir * R * rng.randf_range(1.02, 1.15)
		var top := foot + Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.3, 0.5), rng.randf_range(-0.08, 0.08)) + dir * rng.randf_range(0.0, 0.12)
		var knee := foot.lerp(top, 0.55) + dir * rng.randf_range(0.03, 0.08)
		var straw := Color(0.55, 0.47, 0.3).darkened(rng.randf_range(0.0, 0.3))
		twig(root, foot - Vector3(0, 0.05, 0), knee, 0.016, straw, i)
		twig(root, knee, top, 0.012, straw, i + 1)
		var edge := dir * R * 0.88 + Vector3(0, 0.25, 0)
		line(root, edge, top - Vector3(0, 0.04, 0), 0.004, mat("thread"))
		line(root, edge + Vector3(0, -0.03, 0), top - Vector3(0, 0.14, 0), 0.003, mat("thread"))
	# Dew on the threads.
	for i in 9:
		var a := rng.randf() * TAU
		var t := rng.randf_range(0.25, 0.9)
		var r := R * 0.86 * t
		bead(root, Vector3(cos(a) * r, 0.07 + 0.2 * t * t + 0.012, sin(a) * r), rng.randf_range(0.012, 0.028), mat("dew"))

# The web itself, drawn once: spokes that bend a little, a capture thread spiralling out between them
# in uneven turns, and stray cross threads in the outer part, as a real ground web is never neat.
static func web_texture() -> ImageTexture:
	if web_tex != null:
		return web_tex
	var size := 1024
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var c := Vector2(size, size) * 0.5 + Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 12))
	var spokes := 26
	var angles := []
	for i in spokes:
		angles.append(TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / spokes)
	var bend := []
	for i in spokes:
		bend.append(rng.randf_range(-0.12, 0.12))
	var spoke_at := func(i: int, r: float) -> Vector2:
		var a: float = angles[i % spokes] + float(bend[i % spokes]) * r / (size * 0.5) + 0.04 * sin(r * 0.05 + float(i))
		return c + Vector2(cos(a), sin(a)) * r
	for i in spokes:
		var prev: Vector2 = c
		for s in range(1, 25):
			var p: Vector2 = spoke_at.call(i, size * 0.49 * float(s) / 24.0)
			ink(img, prev, p, 0.42)
			prev = p
	# The spiral: from the hub outward, one spoke to the next, the gap widening unevenly.
	var r := size * 0.05
	var i := 0
	while r < size * 0.47:
		var a: Vector2 = spoke_at.call(i, r)
		r += size * rng.randf_range(0.0006, 0.0014)
		var b: Vector2 = spoke_at.call(i + 1, r)
		if rng.randf() > 0.06:   # now and then a gap where the thread has broken
			ink(img, a, b, 0.32)
		i += 1
	# Stray threads across the outer half.
	for k in 160:
		var a1 := rng.randf() * TAU
		var r1 := size * rng.randf_range(0.25, 0.48)
		var p1 := c + Vector2(cos(a1), sin(a1)) * r1
		var p2 := p1 + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * size * rng.randf_range(0.05, 0.18)
		ink(img, p1, p2, 0.22)
	img.generate_mipmaps()
	web_tex = ImageTexture.create_from_image(img)
	return web_tex

# A soft single-pixel line of silk.
static func ink(img: Image, a: Vector2, b: Vector2, strength: float) -> void:
	var steps := int(a.distance_to(b) * 1.5) + 1
	for s in steps + 1:
		var p := a.lerp(b, float(s) / steps)
		var x := int(p.x)
		var y := int(p.y)
		if x < 1 or y < 1 or x >= img.get_width() - 1 or y >= img.get_height() - 1:
			continue
		var fx := p.x - x
		var fy := p.y - y
		for o in [[0, 0, (1.0 - fx) * (1.0 - fy)], [1, 0, fx * (1.0 - fy)], [0, 1, (1.0 - fx) * fy], [1, 1, fx * fy]]:
			var px: int = x + o[0]
			var py: int = y + o[1]
			var cov: float = float(o[2]) * strength
			var cur := img.get_pixel(px, py)
			img.set_pixel(px, py, Color(1, 1, 1, minf(1.0, cur.a + cov)))

# ---------- Resin trap ----------

static func resin_trap(root: Node3D, R: float, rng: RandomNumberGenerator) -> void:
	# The pool: a low dome with a rounded lip, its outline wandering; dark and deep amber at the middle,
	# thin and golden at the rim.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	var rings := 10
	var nz := FastNoiseLite.new()
	nz.seed = rng.randi()
	nz.frequency = 1.6
	var outline := []
	for k in segs + 1:
		var a := TAU * float(k) / segs
		outline.append(R * 0.9 * (0.82 + 0.18 * nz.get_noise_2d(cos(a), sin(a))))
	var deep := Color(0.3, 0.1, 0.01, 0.97)
	var thin := Color(0.78, 0.45, 0.1, 0.75)
	for i in rings:
		for k in segs:
			var q := []
			for dr: int in [0, 1]:
				for dk: int in [0, 1]:
					var t := float(i + dr) / rings
					var a := TAU * float(k + dk) / segs
					var rr: float = float(outline[k + dk]) * t
					var h := 0.07 * pow(maxf(0.0, 1.0 - pow(t, 6.0)), 0.5)   # flat top, rounded lip
					q.append([Vector3(cos(a) * rr, h + 0.005, sin(a) * rr), deep.lerp(thin, pow(t, 3.0))])
			for idx: int in [0, 2, 1, 1, 2, 3]:
				st.set_color(q[idx][1])
				st.add_vertex(q[idx][0])
	st.generate_normals()
	var pool := MeshInstance3D.new()
	pool.mesh = st.commit()
	pool.material_override = mat("resin")
	root.add_child(pool)
	# Grit and a bit of twig caught in it, half sunk; small trapped bubbles on top.
	for i in 3:
		var a := rng.randf() * TAU
		var r := R * rng.randf_range(0.2, 0.6)
		stone(root, Vector3(cos(a) * r, 0.02, sin(a) * r), rng.randf_range(0.05, 0.09), Color(0.32, 0.29, 0.25), rng, 0.7)
	var ta := rng.randf() * TAU
	var tp := Vector3(cos(ta), 0, sin(ta)) * R * 0.45
	twig(root, tp + Vector3(0, 0.04, 0), tp + Vector3(cos(ta + 1.6), 0, sin(ta + 1.6)) * 0.5 + Vector3(0, 0.06, 0), 0.02, Color(0.4, 0.3, 0.2), 3)
	for i in 5:
		var a := rng.randf() * TAU
		var r := R * rng.randf_range(0.1, 0.6)
		bead(root, Vector3(cos(a) * r, 0.075, sin(a) * r), rng.randf_range(0.015, 0.035), mat("bubble"))
	# The rim of the scrape it settled in.
	for i in 9:
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / 9.0
		var r := R * rng.randf_range(0.92, 1.05)
		clod(root, Vector3(cos(a) * r, 0.0, sin(a) * r), rng.randf_range(0.07, 0.13), rng)

# ---------- Pit trap ----------

static func pit_trap(root: Node3D, R: float, rng: RandomNumberGenerator) -> void:
	# The opening: earth shading into the dark of the pit, seen between the stems.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 40
	var rings := 6
	var hole := R * 0.78
	for i in rings:
		for k in segs:
			var q := []
			for dr: int in [0, 1]:
				for dk: int in [0, 1]:
					var t := float(i + dr) / rings
					var a := TAU * float(k + dk) / segs
					var rr := hole * t * (1.0 + 0.06 * sin(a * 5.0 + 1.0))
					var col := Color(0.02, 0.015, 0.01, 1.0).lerp(Color(0.3, 0.22, 0.14, 0.0), pow(t, 2.5))
					q.append([Vector3(cos(a) * rr, 0.012, sin(a) * rr), col])
			for idx: int in [0, 2, 1, 1, 2, 3]:
				st.set_color(q[idx][1])
				st.add_vertex(q[idx][0])
	st.generate_normals()
	var dark := MeshInstance3D.new()
	dark.mesh = st.commit()
	dark.material_override = mat("pit")
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dark)
	# Dry grass stems laid across it, two ways, sagging a little in the middle.
	var straw := Color(0.5, 0.42, 0.26)
	for layer in 2:
		var base := rng.randf() * PI
		var count := 7
		for i in count:
			var a := base + layer * PI * 0.5 + rng.randf_range(-0.12, 0.12)
			var off := (float(i) - (count - 1) * 0.5) / (count - 1) * hole * 1.6 + rng.randf_range(-0.05, 0.05)
			var dir := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-dir.z, 0, dir.x)
			var half := sqrt(maxf(0.05, R * R - off * off)) * rng.randf_range(1.0, 1.15)
			var bow := side * rng.randf_range(-0.12, 0.12)
			blade(root, side * off - dir * half + bow, side * off + dir * half - bow, 0.05 + 0.03 * layer, rng.randf_range(0.02, 0.032), straw.darkened(rng.randf_range(0.0, 0.3)))
	# Leaf litter on top.
	for i in 4:
		var a := rng.randf() * TAU
		var r := R * rng.randf_range(0.0, 0.7)
		dead_leaf(root, Vector3(cos(a) * r, 0.11, sin(a) * r), rng.randf_range(0.35, 0.6), rng.randf() * TAU, rng)
	# The dug soil heaped round it.
	for i in 14:
		var a := TAU * (float(i) + rng.randf_range(-0.35, 0.35)) / 14.0
		var r := R * rng.randf_range(0.92, 1.12)
		clod(root, Vector3(cos(a) * r, 0.0, sin(a) * r), rng.randf_range(0.08, 0.16), rng)

# A flat dry grass blade from a to b, lifted h off the ground and sagging toward the middle.
static func blade(root: Node3D, a: Vector3, b: Vector3, h: float, w: float, col: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dir := (b - a).normalized()
	var side := Vector3(-dir.z, 0, dir.x) * w * 0.5
	var n := 8
	for i in n:
		var pts := []
		for t: float in [float(i) / n, float(i + 1) / n]:
			var p := a.lerp(b, t) + Vector3(0, h - 0.04 * sin(PI * t), 0)
			var twist := side.rotated(dir, 0.4 * sin(t * 5.0))
			pts.append(p - twist)
			pts.append(p + twist)
		for idx: int in [0, 2, 1, 1, 2, 3]:
			st.set_color(col.lightened(0.08 if idx % 2 == 0 else 0.0))
			st.add_vertex(pts[idx])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat("straw")
	root.add_child(mi)

# ---------- Acid trap ----------

static func acid_trap(root: Node3D, R: float, rng: RandomNumberGenerator) -> void:
	# The sac: a swollen, lopsided bladder, its lower part in the ground.
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 32
	sm.rings = 16
	var arrays := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var nz := FastNoiseLite.new()
	nz.seed = rng.randi()
	nz.frequency = 1.3
	for i in verts.size():
		var v := verts[i]
		verts[i] = v * (1.0 + 0.12 * nz.get_noise_3dv(v))   # lumpy, not a ball
	arrays[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	var sac := MeshInstance3D.new()
	sac.mesh = st.commit()
	sac.material_override = mat("sac")
	sac.scale = Vector3(R * 0.42, 0.22, R * 0.34)
	sac.rotation.y = rng.randf() * TAU
	sac.position.y = 0.02
	root.add_child(sac)
	# Earth heaped over its edges, and crumbs scattered round.
	for i in 12:
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / 12.0
		var r := R * rng.randf_range(0.45, 0.62)
		clod(root, Vector3(cos(a) * r, 0.0, sin(a) * r), rng.randf_range(0.1, 0.17), rng)
	for i in 10:
		var a := rng.randf() * TAU
		var r := R * rng.randf_range(0.65, 1.0)
		clod(root, Vector3(cos(a) * r, 0.0, sin(a) * r), rng.randf_range(0.04, 0.07), rng)
	# Wet beads of acid that have seeped out.
	for i in 4:
		var a := rng.randf() * TAU
		var r := R * rng.randf_range(0.35, 0.55)
		bead(root, Vector3(cos(a) * r, 0.02, sin(a) * r), rng.randf_range(0.02, 0.04), mat("acid"))

# Faint branching veins over a pale membrane.
static func vein_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var nz := FastNoiseLite.new()
	nz.frequency = 0.02
	nz.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	nz.fractal_octaves = 3
	for y in size:
		for x in size:
			var v := nz.get_noise_2d(x, y) * 0.5 + 0.5
			var vein := smoothstep(0.82, 0.95, v)
			img.set_pixel(x, y, Color(1, 1, 1).lerp(Color(0.62, 0.55, 0.3), vein * 0.8))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ---------- Collapse trap ----------

static func collapse_trap(root: Node3D, R: float, rng: RandomNumberGenerator) -> void:
	# The loose stones, piled on the prop.
	var prop_top := Vector3(rng.randf_range(-0.1, 0.1), 0.3, rng.randf_range(-0.1, 0.1))
	twig(root, Vector3(0.15, 0.0, -0.05), prop_top, 0.03, Color(0.45, 0.36, 0.25), 2)
	var tints := [Color(0.32, 0.29, 0.25), Color(0.27, 0.25, 0.22), Color(0.36, 0.32, 0.27)]
	stone(root, prop_top + Vector3(0, 0.12, 0), 0.24, tints[0], rng, 0.75)
	for i in 6:
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / 6.0
		var r := rng.randf_range(0.28, 0.5)
		stone(root, Vector3(cos(a) * r, 0.06, sin(a) * r), rng.randf_range(0.12, 0.22), tints[i % 3], rng, 0.8)
	for i in 5:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.55, R * 0.9)
		stone(root, Vector3(cos(a) * r, 0.02, sin(a) * r), rng.randf_range(0.05, 0.09), tints[i % 3], rng, 0.8)
	# The trip line: a fibre cord pegged across the floor, tied off at the prop.
	var ta := rng.randf() * TAU
	var dir := Vector3(cos(ta), 0, sin(ta))
	var peg_a := dir * R * 0.95
	var peg_b := -dir * R * 0.95
	for p: Vector3 in [peg_a, peg_b]:
		twig(root, p - Vector3(0, 0.04, 0), p + Vector3(0, 0.16, 0) + dir * 0.03, 0.022, Color(0.5, 0.4, 0.28), 4)
	var mid := Vector3(prop_top.x * 0.5, 0.06, prop_top.z * 0.5)
	line(root, peg_a + Vector3(0, 0.08, 0), mid, 0.008, mat("cord"))
	line(root, mid, peg_b + Vector3(0, 0.08, 0), 0.008, mat("cord"))
	line(root, mid, prop_top * 0.6 + Vector3(0.15, 0.0, -0.05) * 0.4, 0.007, mat("cord"))
