class_name Flora
extends RefCounted

# Wildflowers, cacti, moss and mushrooms. Each kind is one small mesh with the colours baked into the
# vertices, so a whole meadow of one kind is a single cheap draw. Which kinds grow where depends on the
# biome (see WEIGHTS). Most kinds are modelled on real species in flora_models.gd; the lupine, red hot
# poker, small cacti and the leaf-card bushes are still built here.
#
# Sizes are for an ant: a flower is a bit taller than you, a mushroom cap is about your length.

const NAMES := [
	"daisy", "poppy", "lupine", "buttercup", "coneflower", "red hot poker", "cattail",
	"barrel cactus", "saguaro", "desert bloom", "moss", "saxifrage",
	"fly agaric", "porcini", "parasol", "mushroom cluster", "chanterelle", "glow mushroom",
	"fern", "clover", "bush", "dry shrub", "dandelion", "leaf litter", "twigs", "acorn", "snow tussock",
	"hedge bush", "flowering barrel cactus", "desert poppy",
]
const GLOW := 17   # this kind glows in the dark
const DESERT_MARIGOLD := 9
const DESERT_POPPY := 29

# How common each kind is in each biome: forest, desert, highlands, tundra, swamp, savanna, plains.
# The swamp is reeds, moss, ferns and fungus, with hardly any meadow flowers.
const WEIGHTS := [
	[3.0, 0.0, 3.0, 0.0, 0.0, 1.5, 4.0],   # daisy
	[2.0, 0.0, 1.0, 0.0, 0.0, 3.0, 3.0],   # corn poppy
	[2.0, 0.0, 3.0, 0.0, 0.0, 0.0, 1.0],   # lupine
	[2.0, 0.0, 1.0, 0.0, 0.2, 2.0, 4.0],   # buttercup
	[1.0, 0.0, 0.5, 0.0, 0.2, 2.0, 2.5],   # pink bloom
	[0.0, 0.0, 0.0, 0.0, 0.0, 3.0, 0.5],   # red hot poker (a grassland flower: none in the desert)
	[0.2, 0.0, 0.0, 0.0, 6.0, 0.0, 0.0],   # cattail
	[0.0, 2.2, 0.0, 0.0, 0.0, 0.3, 0.0],   # barrel cactus
	[0.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0],   # saguaro
	[0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],   # desert bloom (desert marigold): an occasional find, not a carpet
	[1.5, 0.0, 1.5, 0.5, 4.0, 0.0, 0.0],   # moss
	[0.0, 0.0, 1.0, 2.0, 0.0, 0.0, 0.0],   # saxifrage
	[3.0, 0.0, 2.5, 0.0, 0.5, 0.0, 0.0],   # fly agaric
	[2.5, 0.0, 1.5, 0.0, 1.5, 0.3, 0.0],   # porcini
	[1.5, 0.0, 1.0, 0.0, 0.0, 1.5, 0.6],   # parasol
	[2.0, 0.0, 1.0, 0.0, 2.0, 0.0, 0.0],   # mushroom cluster
	[1.0, 0.0, 1.5, 0.0, 0.0, 0.5, 0.0],   # chanterelle
	[1.0, 0.0, 0.5, 0.8, 3.0, 0.0, 0.0],   # glow mushroom
	[3.0, 0.0, 1.5, 0.0, 4.5, 0.0, 0.3],   # fern
	[2.0, 0.0, 2.0, 0.0, 0.2, 1.5, 4.0],   # clover
	[2.0, 0.5, 1.5, 0.3, 1.5, 1.0, 2.0],   # bush
	[0.0, 2.5, 0.0, 2.0, 0.0, 1.5, 0.0],   # dry shrub
	[1.5, 0.0, 1.0, 0.0, 0.0, 2.0, 4.0],   # dandelion
	[4.0, 0.0, 2.0, 0.0, 1.0, 0.5, 0.0],   # leaf litter
	[3.0, 0.5, 2.0, 1.0, 2.0, 1.0, 0.3],   # twigs
	[1.5, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0],   # acorn
	[0.0, 0.0, 1.5, 6.0, 0.0, 0.0, 0.0],   # snow tussock
	[3.0, 0.0, 1.5, 0.0, 1.5, 0.8, 0.8],   # hedge bush
	[0.0, 0.8, 0.0, 0.0, 0.0, 0.1, 0.0],   # flowering barrel cactus
	[0.0, 0.3, 0.0, 0.0, 0.0, 0.0, 0.0],   # desert poppy
]

# Patch size: how many grow together, and how far they spread (units).
const PATCH := [
	[3, 9, 2.4], [2, 6, 2.4], [3, 8, 2.2], [3, 9, 2.4], [2, 6, 2.4], [1, 4, 2.4], [3, 8, 2.0],
	[1, 2, 3.0], [1, 2, 4.0], [2, 5, 2.6], [2, 5, 2.2], [3, 8, 1.6],
	[1, 4, 1.4], [1, 3, 1.4], [1, 3, 1.8], [1, 2, 1.0], [1, 4, 1.4], [1, 3, 1.2],
	[1, 4, 2.0], [4, 12, 2.2], [1, 3, 2.6], [1, 3, 3.0], [2, 6, 2.2], [3, 9, 2.6], [2, 6, 2.4], [1, 3, 1.6], [3, 8, 2.0],
	[1, 3, 3.5],
	[1, 2, 3.0],
	[2, 5, 2.6],
]

static var meshes := {}

# ---------- Picking ----------

static func pick(biome: int, roll: float) -> int:
	var total := 0.0
	for i in WEIGHTS.size():
		total += float(WEIGHTS[i][biome])
	if total <= 0.0:
		return -1
	var r := roll * total
	for i in WEIGHTS.size():
		r -= float(WEIGHTS[i][biome])
		if r <= 0.0 and float(WEIGHTS[i][biome]) > 0.0:
			return i
	return 0

static func get_mesh(id: int) -> ArrayMesh:
	if not meshes.has(id):
		meshes[id] = build(id)
	return meshes[id]

static func make_material(id: int, fade_near: float, fade_far: float) -> Material:
	if id == 20 or id == 21 or id == 27:
		return FoliageCards.bush_material(fade_near, fade_far)   # leaf-card bushes
	if PlantSway.flora_sways(id):
		return PlantSway.flora_material(id, fade_near, fade_far)   # moves in the wind
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true   # vertex colours are written as normal (sRGB) colours
	m.roughness = 0.85
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	m.distance_fade_max_distance = fade_near
	m.distance_fade_min_distance = fade_far
	if id == GLOW:
		m.emission_enabled = true
		m.emission = Color(0.2, 0.95, 0.85)
		m.emission_energy_multiplier = 1.6
	return m

# ---------- Mesh building ----------

# PrimitiveMesh.get_mesh_arrays() builds the shape on the graphics card and reads it back, which stalls for a couple of
# milliseconds while the game is drawing (a cabin is a few hundred pieces). So each sphere, box and cylinder is read
# once at a standard size and kept; a piece of any size is that shape stretched to it. The stretch moves the normals
# exactly as the engine would have made them, since Builder.add turns them by the inverse of the stretch.
const SHAPE_CACHE_MAX := 1024
static var shapes := {}

# [arrays, stretch]: the primitive's arrays at a standard size, and the basis that stretches them to its own.
static func shape_of(prim: PrimitiveMesh) -> Array:
	var key := []
	var stretch := Basis.IDENTITY
	var standard: PrimitiveMesh = null
	if prim is SphereMesh:
		var s := prim as SphereMesh
		if s.radius > 0.0 and s.height > 0.0:
			var full := 1.0 if s.is_hemisphere else 2.0   # the standard sphere has radius 1
			key = ["sphere", s.radial_segments, s.rings, s.is_hemisphere, s.flip_faces]
			stretch = Basis.from_scale(Vector3(s.radius, s.height / full, s.radius))
			var unit := SphereMesh.new()
			unit.radius = 1.0
			unit.height = full
			unit.radial_segments = s.radial_segments
			unit.rings = s.rings
			unit.is_hemisphere = s.is_hemisphere
			standard = unit
	elif prim is BoxMesh:
		var b := prim as BoxMesh
		if b.size.x > 0.0 and b.size.y > 0.0 and b.size.z > 0.0:
			key = ["box", b.subdivide_width, b.subdivide_height, b.subdivide_depth, b.flip_faces]
			stretch = Basis.from_scale(b.size)
			var unit := BoxMesh.new()
			unit.subdivide_width = b.subdivide_width
			unit.subdivide_height = b.subdivide_height
			unit.subdivide_depth = b.subdivide_depth
			standard = unit
	elif prim is CylinderMesh:
		var c := prim as CylinderMesh
		var k := maxf(c.top_radius, c.bottom_radius)
		if k > 0.0 and c.height > 0.0:
			# Only how much it tapers is kept in the shape; its width and height are the stretch.
			key = ["cylinder", c.top_radius / k, c.bottom_radius / k, c.radial_segments, c.rings, c.cap_top, c.cap_bottom, c.flip_faces]
			stretch = Basis.from_scale(Vector3(k, c.height, k))
			var unit := CylinderMesh.new()
			unit.top_radius = c.top_radius / k
			unit.bottom_radius = c.bottom_radius / k
			unit.height = 1.0
			unit.radial_segments = c.radial_segments
			unit.rings = c.rings
			unit.cap_top = c.cap_top
			unit.cap_bottom = c.cap_bottom
			standard = unit
	if standard == null:
		return [prim.get_mesh_arrays(), Basis.IDENTITY]
	if not shapes.has(key):
		if shapes.size() >= SHAPE_CACHE_MAX:
			shapes.clear()
		standard.flip_faces = prim.flip_faces
		shapes[key] = standard.get_mesh_arrays()
	return [shapes[key], stretch]

class Builder:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var uvs := PackedVector2Array()    # only used by foliage cards (see foliage_cards.gd)
	var uv2s := PackedVector2Array()
	var has_cards := false
	var axis_ranges := []   # [first vertex, count, direction] for each limb, so the bark runs along the wood (oak_tree.gd)
	var card_kind := "leaf"   # which picture the cards use: "leaf" or "needle"

	func add(prim: PrimitiveMesh, xf: Transform3D, color: Color) -> void:
		color = Look.mute(color)   # natural, earthy tones (look.gd)
		var shape := Flora.shape_of(prim)
		var arrays: Array = shape[0]
		xf = Transform3D(xf.basis * (shape[1] as Basis), xf.origin)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var base := verts.size()
		var count := v.size()
		# Whole arrays at a time: going vertex by vertex here was most of the time it took to build a cabin or a tree.
		verts.append_array(xf * v)
		var nb := xf.basis.inverse().transposed()
		var s := nb.x.length()
		var tol := 1e-5 * s * s
		if absf(nb.y.length_squared() - s * s) < tol and absf(nb.z.length_squared() - s * s) < tol \
				and absf(nb.x.dot(nb.y)) < tol and absf(nb.x.dot(nb.z)) < tol and absf(nb.y.dot(nb.z)) < tol:
			norms.append_array(Transform3D(nb * (1.0 / s), Vector3.ZERO) * n)   # only turned (or evenly scaled): still unit length
		else:
			var tn := Transform3D(nb, Vector3.ZERO) * n
			for i in count:
				tn[i] = tn[i].normalized()
			norms.append_array(tn)
		var c := PackedColorArray()
		c.resize(count)
		c.fill(color)
		cols.append_array(c)
		var u := PackedVector2Array()
		u.resize(count)
		uvs.append_array(u)
		u.fill(Vector2(0.0, 1.0))   # y = 1 marks a solid part (stem, berry), not a leaf card
		uv2s.append_array(u)
		if base == 0:
			idx.append_array(ix)
		else:
			for i in ix:
				idx.append(base + i)

	# A leaf card: a flat square that the shader turns to face the camera. All four corners sit at `centre`;
	# the corner's picture position (UV) and the card's size (UV2.x) tell the shader where to push it out.
	func add_card(centre: Vector3, card_size: float, color: Color, normal: Vector3) -> void:
		color = Look.mute(color)
		has_cards = true
		var base := verts.size()
		var corners := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k in 4:
			verts.append(centre)
			norms.append(normal)
			cols.append(color)
			uvs.append(corners[k])
			uv2s.append(Vector2(card_size, 0.0))
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

	# Like add(), but the lighting normals point away from `centre`, as if the whole clump were one soft ball.
	# Each little leaf then shades with its neighbours instead of on its own, which is what makes a crown look
	# like a fluffy mass of leaves and not a heap of loose shards. blend: 0 keeps the leaf's own normals, 1 is fully radial.
	func add_radial(prim: PrimitiveMesh, xf: Transform3D, color: Color, centre: Vector3, blend: float) -> void:
		var first := verts.size()
		add(prim, xf, color)
		for i in range(first, verts.size()):
			var away := (verts[i] - centre).normalized()
			norms[i] = norms[i].lerp(away, blend).normalized()

	func build() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = idx
		if has_cards and uvs.size() == verts.size():
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		elif not axis_ranges.is_empty():
			# Wood: UV carries the direction each piece of wood runs (x and z of it; 0,0 means straight up).
			var ax := PackedVector2Array()
			ax.resize(verts.size())
			for rg in axis_ranges:
				var dv: Vector3 = rg[2]
				for k in range(int(rg[0]), int(rg[0]) + int(rg[1])):
					ax[k] = Vector2(dv.x, dv.z)
			arrays[Mesh.ARRAY_TEX_UV] = ax
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		# Cards sit on one point and are pushed out by the shader, so give the mesh a box that includes their size.
		if has_cards:
			var lo := verts[0]
			var hi := verts[0]
			var grow_by := 0.0
			for i in verts.size():
				lo = lo.min(verts[i])
				hi = hi.max(verts[i])
				grow_by = maxf(grow_by, uv2s[i].x)
			mesh.custom_aabb = AABB(lo, hi - lo).grow(grow_by)
		return mesh

# A rod standing on `base`, going up `h` (or along `axis`).
static func rod(b: Builder, top: float, bottom: float, h: float, base: Vector3, color: Color, seg: int = 6, tilt: Basis = Basis.IDENTITY) -> void:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	b.add(m, Transform3D(tilt, base + tilt.y * h * 0.5), color)

static func ball(b: Builder, r: float, pos: Vector3, scale: Vector3, color: Color, seg: int = 8, rings: int = 4, rot: Basis = Basis.IDENTITY) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = seg
	m.rings = rings
	b.add(m, Transform3D(rot * Basis.from_scale(scale), pos), color)

# A single smooth petal (or leaf): a rounded oval strip from `origin` outward along `dir` (horizontal), cupped
# across its width and drooping at the tip. Colours run from `c0` at the base to `c1` at the tip. Double-sided
# (the flower materials draw both faces).
static func petal(b: Builder, origin: Vector3, dir: Vector3, length: float, width: float, lift: float, droop: float, c0: Color, c1: Color) -> void:
	var side := Vector3.UP.cross(dir).normalized()
	var us := [0.0, 0.22, 0.5, 0.76, 0.93, 1.0]
	var ws := [0.3, 0.8, 1.0, 0.82, 0.48, 0.0]
	var first := b.verts.size()
	for r in us.size():
		var u: float = us[r]
		var hw: float = width * 0.5 * ws[r]
		var along := origin + dir * (length * u) + Vector3(0, lift * length * u - droop * length * u * u, 0)
		var col := Look.mute(c0.lerp(c1, u))
		var n := (Vector3.UP + dir * (-lift + 2.0 * droop * u) * 0.6).normalized()
		if r == us.size() - 1:
			b.verts.append(along)
			b.norms.append(n)
			b.cols.append(col)
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, 1.0))
		else:
			for sgn in [-1.0, 1.0]:
				b.verts.append(along + side * hw * float(sgn) + Vector3(0, hw * 0.35, 0))   # cupped: the edges curl up
				b.norms.append((n + side * float(sgn) * -0.35).normalized())
				b.cols.append(col)
				b.uvs.append(Vector2.ZERO)
				b.uv2s.append(Vector2(0.0, 1.0))
	for r in us.size() - 2:
		var a := first + r * 2
		b.idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var l := first + (us.size() - 2) * 2
	b.idx.append_array([l, l + 1, l + 2])

# A ring of petals around a centre point, with an optional second, shorter ring in between.
static func petal_ring(b: Builder, count: int, centre: Vector3, length: float, width: float, lift: float, droop: float, c0: Color, c1: Color, phase: float = 0.0) -> void:
	for i in count:
		var a := phase + TAU * float(i) / float(count)
		var shade_k := 0.94 + 0.06 * float(i % 2)
		petal(b, centre, Vector3(cos(a), 0, sin(a)), length, width, lift, droop, c0 * shade_k, c1 * shade_k)

# Two or three slim leaves at the foot of a stem.
static func stem_leaves(b: Builder, n: int, length: float, seed_v: float) -> void:
	for i in n:
		var a := seed_v + TAU * float(i) / float(n)
		petal(b, Vector3(0, 0.1, 0), Vector3(cos(a), 0, sin(a)), length, length * 0.3, 0.25, 0.45, Color(0.2, 0.46, 0.14), Color(0.34, 0.6, 0.2))

# A flower centre: a domed disc ringed with tiny seeds.
static func flower_disc(b: Builder, pos: Vector3, r: float, col: Color, ring_col: Color) -> void:
	ball(b, r, pos, Vector3(1, 0.55, 1), col, 9, 4)
	for i in 8:
		var a := TAU * float(i) / 8.0
		ball(b, r * 0.2, pos + Vector3(cos(a) * r * 0.62, r * 0.18, sin(a) * r * 0.62), Vector3.ONE, ring_col, 4, 2)

# A curved leaf frond with pairs of small leaflets along it (ferns).
static func frond(b: Builder, origin: Vector3, dir: Vector3, length: float, lift: float, droop: float, c0: Color, c1: Color, pairs: int) -> void:
	petal(b, origin, dir, length, 0.07, lift, droop, c0, c1)
	var side := Vector3.UP.cross(dir).normalized()
	for i in pairs:
		var u := 0.18 + 0.78 * float(i) / float(pairs)
		var p := origin + dir * (length * u) + Vector3(0, lift * length * u - droop * length * u * u, 0)
		var ll := length * 0.3 * (1.0 - 0.65 * u)
		for sgn in [-1.0, 1.0]:
			var ld := (dir * 0.55 + side * float(sgn) * 0.85).normalized()
			petal(b, p, ld, ll, ll * 0.4, 0.05, 0.2, c0.lerp(c1, u), c1)


static func petals(b: Builder, count: int, ring: float, y: float, r: float, scale: Vector3, color: Color) -> void:
	for i in count:
		var a := float(i) * TAU / float(count)
		ball(b, r, Vector3(cos(a) * ring, y, sin(a) * ring), scale, color, 5, 3, Basis(Vector3.UP, -a))

# A smooth surface of revolution around the up axis, drawn ring by ring from a profile. Each profile point is
# [radius, height, colour] (add a fourth value `true` to give that ring a gill pattern). Normals follow the
# profile, so caps and stems shade smoothly instead of in flat facets.
static func lathe(b: Builder, pos: Vector3, pts: Array, seg: int = 20) -> void:
	var n := pts.size()
	var first := b.verts.size()
	for i in n:
		var p: Array = pts[i]
		var pa: Array = pts[maxi(i - 1, 0)]
		var pb: Array = pts[mini(i + 1, n - 1)]
		var dr: float = float(pb[0]) - float(pa[0])
		var dy: float = float(pb[1]) - float(pa[1])
		var nr := dy
		var ny := -dr
		if absf(nr) + absf(ny) < 0.00001:
			nr = 1.0
			ny = 0.0
		var col: Color = p[2]
		var gills: bool = p.size() > 3 and bool(p[3])
		for j in seg:
			var a := TAU * float(j) / float(seg)
			var ca := cos(a)
			var sa := sin(a)
			var k := (0.82 + 0.18 * float(j % 2)) if gills else 1.0
			b.verts.append(pos + Vector3(ca * float(p[0]), float(p[1]), sa * float(p[0])))
			b.norms.append(Vector3(ca * nr, ny, sa * nr).normalized())
			b.cols.append(Look.mute(Color(col.r * k, col.g * k, col.b * k)))
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, 1.0))
	for i in n - 1:
		for j in seg:
			var a0 := first + i * seg + j
			var b0 := first + i * seg + (j + 1) % seg
			var c0 := a0 + seg
			var d0 := b0 + seg
			b.idx.append_array([a0, b0, c0, b0, d0, c0])   # clockwise seen from outside, so the front face (and its lighting) points outward

# A mushroom: a stem that swells at the foot and narrows under the cap, and a smooth domed cap with a darker
# gilled underside and a lighter top. `flat` is how squat the cap is; `stem_r` the stem's thickness.
static func mushroom(b: Builder, pos: Vector3, h: float, cap_r: float, stem_color: Color, cap_color: Color, flat: float = 0.55, stem_r: float = -1.0) -> void:
	var sr := stem_r if stem_r > 0.0 else cap_r * 0.24
	var ch := cap_r * flat * 1.25
	var foot := stem_color.darkened(0.2)
	lathe(b, pos, [
		[sr * 1.35, 0.0, foot],
		[sr * 1.1, h * 0.12, stem_color.darkened(0.1)],
		[sr * 0.85, h * 0.5, stem_color],
		[sr * 0.9, h * 0.9, stem_color.lightened(0.05)],
		[sr * 1.0, h, stem_color.lightened(0.05)],
	], 10)
	var gill := cap_color.lerp(Color(0.85, 0.75, 0.6), 0.55).darkened(0.25)
	lathe(b, pos, [
		[sr * 1.0, h + ch * 0.04, gill, true],
		[cap_r * 0.45, h + ch * 0.02, gill, true],
		[cap_r * 0.9, h - ch * 0.08, gill, true],
		[cap_r * 1.0, h + ch * 0.08, cap_color.darkened(0.12)],
		[cap_r * 0.97, h + ch * 0.32, cap_color],
		[cap_r * 0.85, h + ch * 0.62, cap_color.lightened(0.04)],
		[cap_r * 0.62, h + ch * 0.86, cap_color.lightened(0.08)],
		[cap_r * 0.3, h + ch * 1.0, cap_color.lightened(0.12)],
		[0.0, h + ch * 1.03, cap_color.lightened(0.12)],
	], 20)

static func build(id: int) -> ArrayMesh:
	var b := Builder.new()
	if FloraModels.has(id):
		FloraModels.build(b, id)
		return b.build()
	var green := Color(0.25, 0.5, 0.18)
	var dark_green := Color(0.2, 0.42, 0.16)
	match id:
		0:   # daisy: two rings of rounded white petals around a seeded yellow disc, on a stout stem with leaves
			rod(b, 0.035, 0.05, 1.3, Vector3.ZERO, Color(0.24, 0.5, 0.16), 6)
			stem_leaves(b, 3, 0.7, 0.4)
			var c := Vector3(0, 1.3, 0)
			petal_ring(b, 12, c + Vector3(0, -0.02, 0), 0.42, 0.17, 0.06, 0.16, Color(0.9, 0.88, 0.7), Color(1.0, 1.0, 0.98), 0.13)
			petal_ring(b, 12, c, 0.4, 0.16, 0.12, 0.12, Color(0.92, 0.9, 0.72), Color(1.0, 1.0, 1.0))
			flower_disc(b, c + Vector3(0, 0.02, 0), 0.15, Color(0.95, 0.74, 0.12), Color(0.8, 0.55, 0.08))
		1:   # poppy: four big cupped red petals around a dark centre
			rod(b, 0.03, 0.045, 1.3, Vector3.ZERO, Color(0.24, 0.48, 0.16), 6)
			stem_leaves(b, 2, 0.6, 1.0)
			var pc := Vector3(0, 1.38, 0)
			petal_ring(b, 4, pc, 0.42, 0.46, 0.55, 0.1, Color(0.6, 0.04, 0.05), Color(0.92, 0.12, 0.08), 0.4)
			petal_ring(b, 4, pc + Vector3(0, 0.04, 0), 0.36, 0.4, 0.5, 0.1, Color(0.65, 0.05, 0.05), Color(0.97, 0.18, 0.1), 1.2)
			ball(b, 0.09, pc + Vector3(0, 0.08, 0), Vector3(1, 0.8, 1), Color(0.1, 0.06, 0.06), 6, 3)
		2:   # lupine: a tall spike of pea-shaped florets in whorls, smaller toward the tip, over fans of slim leaves
			rod(b, 0.03, 0.055, 2.0, Vector3.ZERO, Color(0.22, 0.46, 0.15), 6)
			# Palmate leaves at the foot: a fan of slim leaflets on each of two leaf stalks.
			for lf in 3:
				var la := 0.5 + float(lf) * 2.1
				var ld := Vector3(cos(la), 0.0, sin(la))
				var lbase := ld * 0.35 + Vector3(0, 0.3, 0)
				rod(b, 0.012, 0.02, 0.4, Vector3.ZERO, Color(0.26, 0.5, 0.17), 4, Basis(Quaternion(Vector3.UP, (ld + Vector3.UP * 0.9).normalized())))
				for k in 7:
					var fa := la + (float(k) - 3.0) * 0.32
					petal(b, lbase, Vector3(cos(fa), 0, sin(fa)), 0.55, 0.11, 0.18, 0.4, Color(0.18, 0.4, 0.12), Color(0.3, 0.55, 0.2))
			var levels := 14
			for lv in levels:
				var f01 := float(lv) / float(levels - 1)
				var y := 0.85 + f01 * 1.15
				var sz := 1.0 - 0.55 * f01
				for fl in 3:
					var a1 := float(lv) * 2.4 + float(fl) * TAU / 3.0
					var d1 := Vector3(cos(a1), 0, sin(a1))
					var tone := 0.5 + 0.5 * sin(float(lv * 3 + fl) * 1.7)
					var c0 := Color(0.32, 0.22, 0.7).lerp(Color(0.62, 0.3, 0.7), tone * 0.5)
					var c1 := Color(0.55, 0.42, 0.95).lerp(Color(0.85, 0.6, 0.95), tone * 0.5)
					var o := Vector3(0, y + 0.02 * float(fl), 0) + d1 * 0.05
					# Two wings spreading and a standard petal standing up, like a tiny pea flower.
					for w in [-0.45, 0.45]:
						var wd := Vector3(cos(a1 + float(w)), 0, sin(a1 + float(w)))
						petal(b, o, wd, 0.17 * sz, 0.1 * sz, 0.35, 0.1, c0, c1)
					petal(b, o + Vector3(0, 0.02, 0), d1, 0.15 * sz, 0.11 * sz, 0.9, 0.0, c0.lightened(0.1), c1.lightened(0.15))
			for bud in 3:   # unopened buds at the very tip
				var ba := float(bud) * 2.1
				ball(b, 0.05, Vector3(cos(ba) * 0.04, 2.05 + 0.03 * float(bud), sin(ba) * 0.04), Vector3(1, 1.3, 1), Color(0.5, 0.4, 0.8), 5, 3)
		3:   # buttercup: five glossy round yellow petals in a shallow cup
			rod(b, 0.03, 0.04, 1.0, Vector3.ZERO, Color(0.24, 0.5, 0.16), 6)
			stem_leaves(b, 2, 0.5, 2.0)
			petal_ring(b, 5, Vector3(0, 1.02, 0), 0.3, 0.3, 0.35, 0.08, Color(0.9, 0.7, 0.05), Color(1.0, 0.88, 0.12), 0.2)
			ball(b, 0.07, Vector3(0, 1.06, 0), Vector3(1, 0.7, 1), Color(0.95, 0.8, 0.3), 6, 3)
		4:   # pink bloom: two rings of soft pink petals, a gold centre
			rod(b, 0.03, 0.045, 1.9, Vector3.ZERO, Color(0.24, 0.48, 0.16), 6)
			stem_leaves(b, 3, 0.8, 0.7)
			var bc := Vector3(0, 1.9, 0)
			petal_ring(b, 8, bc, 0.4, 0.22, 0.15, 0.14, Color(0.85, 0.3, 0.55), Color(1.0, 0.65, 0.82), 0.2)
			petal_ring(b, 8, bc + Vector3(0, 0.03, 0), 0.3, 0.2, 0.35, 0.08, Color(0.9, 0.4, 0.62), Color(1.0, 0.78, 0.88), 0.6)
			ball(b, 0.09, bc + Vector3(0, 0.05, 0), Vector3(1, 0.7, 1), Color(0.98, 0.78, 0.2), 6, 3)
		5:   # red hot poker: a dense torch of drooping tubular florets, orange-red on top fading to yellow below
			rod(b, 0.03, 0.05, 1.5, Vector3.ZERO, Color(0.24, 0.48, 0.16), 6)
			for lf in 5:
				var la := float(lf) * 1.3
				petal(b, Vector3(0, 0.05, 0), Vector3(cos(la), 0, sin(la)), 1.3, 0.1, 0.65, 0.6, Color(0.2, 0.42, 0.13), Color(0.32, 0.55, 0.2))
			var lv_n := 20
			for lv in lv_n:
				var t := float(lv) / float(lv_n - 1)
				var y := 1.0 + t * 1.2
				var col := Color(0.98, 0.78, 0.15).lerp(Color(0.95, 0.25, 0.07), smoothstep(0.25, 0.95, t))
				var rr := 0.1 * (1.0 - 0.45 * t)
				for k in 5:
					var a1 := float(lv) * 0.9 + TAU * float(k) / 5.0
					petal(b, Vector3(cos(a1) * 0.04, y, sin(a1) * 0.04), Vector3(cos(a1), 0, sin(a1)), 0.2 * (1.0 - 0.4 * t), rr, -0.55, 0.0, col.darkened(0.08), col.lightened(0.06))
			ball(b, 0.06, Vector3(0, 2.22, 0), Vector3(1, 1.4, 1), Color(0.95, 0.25, 0.07), 5, 3)
		6:   # cattail: tall blade leaves and a velvet brown seed head on a stalk
			rod(b, 0.035, 0.05, 2.4, Vector3.ZERO, Color(0.35, 0.5, 0.2), 6)
			lathe(b, Vector3.ZERO, [[0.0, 1.85, Color(0.3, 0.17, 0.09)], [0.07, 1.9, Color(0.34, 0.2, 0.1)], [0.11, 2.1, Color(0.4, 0.23, 0.11)], [0.11, 2.45, Color(0.36, 0.2, 0.1)], [0.07, 2.6, Color(0.3, 0.17, 0.09)], [0.0, 2.63, Color(0.28, 0.16, 0.08)]], 10)
			rod(b, 0.012, 0.02, 0.4, Vector3(0, 2.6, 0), Color(0.6, 0.5, 0.3), 4)
			for lf in 4:
				var la := float(lf) * 1.6 + 0.3
				petal(b, Vector3(0, 0.1, 0), Vector3(cos(la), 0, sin(la)), 2.0 - 0.2 * float(lf), 0.14, 0.9, 0.5, Color(0.22, 0.45, 0.14), Color(0.36, 0.58, 0.22))
		7:   # barrel cactus: ribbed, with thorns (cactus_maker.gd)
			CactusMaker.fill_small(b, 0)
		28:  # flowering barrel cactus: the same, crowned with a ring of cup flowers
			CactusMaker.fill_small(b, 2)
		8:   # small saguaro: ribbed, two arms, thorns
			CactusMaker.fill_small(b, 1)
		9:   # desert bloom: a rosette of grey-green leaves with yellow daisy-like flowers on slim stems
			for k in 9:
				var a9 := float(k) * 0.7
				petal(b, Vector3(0, 0.08, 0), Vector3(cos(a9), 0, sin(a9)), 0.55, 0.2, 0.3, 0.5, Color(0.36, 0.44, 0.28), Color(0.55, 0.63, 0.42))
			var stems := [Vector3(0.12, 0.0, 0.05), Vector3(-0.15, 0.0, 0.0), Vector3(0.0, 0.0, -0.14)]
			var hs := [1.3, 1.0, 1.15]
			for i in 3:
				var s: Vector3 = stems[i]
				rod(b, 0.018, 0.03, float(hs[i]), s, Color(0.4, 0.5, 0.28), 4)
				var fc := s + Vector3(0, float(hs[i]) + 0.02, 0)
				petal_ring(b, 8, fc, 0.17, 0.08, 0.25, 0.1, Color(0.95, 0.7, 0.1), Color(1.0, 0.88, 0.25), float(i))
				ball(b, 0.06, fc + Vector3(0, 0.02, 0), Vector3(1, 0.6, 1), Color(0.75, 0.45, 0.08), 6, 3)
		10:  # moss cushion
			ball(b, 0.7, Vector3(0, 0.05, 0), Vector3(1, 0.3, 1), Color(0.22, 0.45, 0.2), 9, 4)
			for i in 5:
				var a := float(i) * 1.9
				ball(b, 0.22, Vector3(cos(a) * 0.35, 0.16, sin(a) * 0.35), Vector3(1, 0.5, 1), Color(0.34, 0.6, 0.26), 6, 3)
		11:  # purple saxifrage: a tight cushion of tiny rosettes dotted with five-petal flowers
			ball(b, 0.45, Vector3(0, 0.04, 0), Vector3(1, 0.4, 1), Color(0.26, 0.4, 0.24), 9, 4)
			for k in 12:
				var a11 := float(k) * 2.4
				var r11 := 0.08 + 0.3 * fmod(float(k) * 0.37, 1.0)
				var fp := Vector3(cos(a11) * r11, 0.17 * (1.0 - r11), sin(a11) * r11)
				petal_ring(b, 5, fp + Vector3(0, 0.08, 0), 0.1, 0.07, 0.15, 0.05, Color(0.5, 0.22, 0.7), Color(0.8, 0.5, 0.95), float(k))
		12:  # fly agaric: red with white spots
			mushroom(b, Vector3.ZERO, 0.9, 0.55, Color(0.95, 0.93, 0.85), Color(0.85, 0.1, 0.08), 0.7, 0.14)
			var ch12 := 0.55 * 0.7 * 1.25
			for i in 9:
				var a2 := float(i) * 2.4
				var fr := 0.25 + 0.5 * fmod(float(i) * 0.37, 1.0)
				var sy := 0.9 + ch12 * (1.0 - fr * fr) * 0.95 + 0.02
				ball(b, 0.07, Vector3(cos(a2) * 0.55 * fr, sy, sin(a2) * 0.55 * fr), Vector3(1, 0.5, 1), Color(0.97, 0.96, 0.9), 6, 3)
		13:  # porcini: a fat pale stem and a big brown cap
			mushroom(b, Vector3.ZERO, 0.7, 0.5, Color(0.9, 0.82, 0.65), Color(0.5, 0.3, 0.15), 0.6, 0.2)
		14:  # parasol: tall and thin with a wide pale cap and a brown boss
			mushroom(b, Vector3.ZERO, 1.7, 0.6, Color(0.9, 0.85, 0.75), Color(0.85, 0.78, 0.65), 0.45, 0.06)
			ball(b, 0.1, Vector3(0, 1.7 + 0.6 * 0.45 * 1.25 + 0.02, 0), Vector3(1, 0.6, 1), Color(0.5, 0.35, 0.25), 6, 3)
		15:  # a cluster of small brown mushrooms
			var data := [[0.0, 0.0, 0.9, 0.38], [0.45, 0.15, 0.6, 0.28], [-0.4, 0.25, 0.5, 0.24], [0.1, -0.45, 0.7, 0.3]]
			for i in data.size():
				var d: Array = data[i]
				var cap := Color(0.55, 0.35, 0.2) if i % 2 == 0 else Color(0.62, 0.42, 0.26)
				mushroom(b, Vector3(float(d[0]), 0.0, float(d[1])), float(d[2]), float(d[3]), Color(0.9, 0.85, 0.72), cap)
		16:  # chanterelle: wavy golden funnels that run from stem to cap
			for p in [[0.0, 0.0, 1.0], [0.4, 0.2, 0.7], [-0.3, 0.3, 0.55]]:
				var s: float = p[2]
				var cb := Color(0.95, 0.62, 0.14)
				lathe(b, Vector3(float(p[0]), 0.0, float(p[1])), [
					[0.1 * s, 0.0, cb.darkened(0.25)], [0.09 * s, 0.22 * s, cb.darkened(0.1)], [0.16 * s, 0.42 * s, cb], [0.3 * s, 0.56 * s, cb.lightened(0.05)],
					[0.31 * s, 0.6 * s, cb.lightened(0.1)], [0.24 * s, 0.58 * s, cb.lightened(0.15)], [0.1 * s, 0.5 * s, cb.darkened(0.1)], [0.0, 0.47 * s, cb.darkened(0.2)],
				], 12)
		17:  # glow mushrooms
			var gdata := [[0.0, 0.0, 0.7, 0.34], [0.38, 0.1, 0.45, 0.22], [-0.3, 0.25, 0.35, 0.18]]
			for i in gdata.size():
				var d: Array = gdata[i]
				mushroom(b, Vector3(float(d[0]), 0.0, float(d[1])), float(d[2]), float(d[3]), Color(0.55, 0.9, 0.9), Color(0.2, 0.9, 0.82), 0.6)
		18:  # fern: a spray of arching fronds, each with rows of small leaflets
			for i in 7:
				var a18 := float(i) * TAU / 7.0 + 0.3
				var flen := 1.0 + 0.2 * float(i % 2)
				var c18 := Color(0.07, 0.3, 0.09) if i % 2 == 0 else Color(0.1, 0.36, 0.12)   # deep greens: pale ones bleach out in strong sun
				frond(b, Vector3(0, 0.05, 0), Vector3(cos(a18), 0, sin(a18)), flen, 0.85, 0.9, c18, c18.lightened(0.1), 6)
		19:  # clover: low trefoil leaves with round fluffy flower heads
			for i in 6:
				var a19 := float(i) * 1.1
				var rr := 0.12 + 0.22 * float(i % 3)
				var lc := Vector3(cos(a19) * rr, 0.06, sin(a19) * rr)
				petal_ring(b, 3, lc, 0.14, 0.13, 0.15, 0.08, Color(0.16, 0.42, 0.14), Color(0.3, 0.58, 0.2), float(i))
			for i in 3:
				var a2 := float(i) * 2.1 + 0.4
				var sp := Vector3(cos(a2) * 0.3, 0.0, sin(a2) * 0.3)
				rod(b, 0.012, 0.016, 0.4, sp, Color(0.25, 0.5, 0.2), 4)
				var hc := Color(0.97, 0.9, 0.95) if i % 2 == 0 else Color(0.9, 0.5, 0.7)
				var hp := sp + Vector3(0, 0.44, 0)
				ball(b, 0.08, hp, Vector3.ONE, hc, 7, 4)
				petal_ring(b, 7, hp + Vector3(0, -0.03, 0), 0.11, 0.05, 0.35, 0.15, hc.darkened(0.1), hc)
		20:  # bush: a dome of leaf cards with a few berries
			leafy_cards(b, 0.95, 1.05, 20, Color(0.06, 0.18, 0.07), Color(0.24, 0.46, 0.12), 20)
			for i in 7:
				var a := float(i) * 2.4
				ball(b, 0.07, Vector3(cos(a) * 0.85, 0.45 + 0.14 * float(i % 3), sin(a) * 0.85), Vector3.ONE, Color(0.75, 0.1, 0.15) if i % 2 == 0 else Color(0.35, 0.1, 0.45), 5, 3)
		21:  # dry shrub: a low sage bush of grey-green leaf cards
			leafy_cards(b, 0.8, 0.7, 16, Color(0.2, 0.25, 0.14), Color(0.56, 0.62, 0.4), 21)
		22:  # dandelion puff: a ball of fine seed spokes, each tipped with a pale tuft, over a rosette of toothed leaves
			rod(b, 0.025, 0.035, 1.4, Vector3.ZERO, Color(0.3, 0.5, 0.2), 5)
			for k in 7:
				var a22 := float(k) * 0.9
				frond(b, Vector3(0, 0.05, 0), Vector3(cos(a22), 0, sin(a22)), 0.75, 0.3, 0.5, Color(0.2, 0.44, 0.14), Color(0.34, 0.58, 0.2), 3)
			var pc := Vector3(0, 1.5, 0)
			ball(b, 0.06, pc, Vector3.ONE, Color(0.7, 0.7, 0.55), 5, 3)
			var golden := 2.39996
			for k in 24:
				var yy := 1.0 - 2.0 * (float(k) + 0.5) / 24.0
				var rr := sqrt(1.0 - yy * yy)
				var dir := Vector3(cos(golden * float(k)) * rr, yy, sin(golden * float(k)) * rr)
				rod(b, 0.004, 0.01, 0.24, pc, Color(0.9, 0.9, 0.84), 3, Basis(Quaternion(Vector3.UP, dir)))
				ball(b, 0.045, pc + dir * 0.27, Vector3.ONE, Color(0.97, 0.97, 0.95), 5, 3)
		23:  # fallen leaves lying flat
			var leaf_colors := [Color(0.72, 0.42, 0.12), Color(0.55, 0.3, 0.1), Color(0.8, 0.65, 0.15), Color(0.62, 0.2, 0.1), Color(0.45, 0.4, 0.12)]
			for i in 6:
				var a := float(i) * 2.1
				var rr := 0.15 + 0.5 * fmod(float(i) * 0.41, 1.0)
				ball(b, 0.3, Vector3(cos(a) * rr, 0.03 + 0.01 * float(i), sin(a) * rr), Vector3(1.0, 0.06, 0.55), leaf_colors[i % 5], 6, 3, Basis(Vector3.UP, a * 1.7))
		24:  # twigs lying on the ground
			for i in 4:
				var a := float(i) * 0.9 + 0.2
				var tw := Basis(Vector3.UP, a) * Basis(Vector3(0, 0, 1), PI / 2.0)
				var tlen := 0.9 + 0.4 * float(i % 3)
				rod(b, 0.02, 0.028, tlen, Vector3(cos(a) * 0.1, 0.03, sin(a) * 0.1) + tw.y * tlen * -0.5, Color(0.42, 0.32, 0.22) if i % 2 == 0 else Color(0.36, 0.28, 0.2), 4, tw)
		25:  # acorn with its cap
			ball(b, 0.2, Vector3(0, 0.18, 0), Vector3(0.9, 1.2, 0.9), Color(0.62, 0.42, 0.2), 7, 4)
			ball(b, 0.2, Vector3(0, 0.36, 0), Vector3(1.05, 0.6, 1.05), Color(0.36, 0.22, 0.12), 7, 3)
			rod(b, 0.012, 0.03, 0.1, Vector3(0, 0.42, 0), Color(0.3, 0.2, 0.1), 4)
		26:  # snow tussock: a clump of pale grass blades
			for i in 11:
				var a := float(i) * 2.4
				var rr := 0.12 + 0.08 * float(i % 3)
				var tilt := Basis(Vector3.UP, a) * Basis(Vector3(0, 0, 1), -0.35 - 0.1 * float(i % 4))
				rod(b, 0.0, 0.05, 1.0 + 0.2 * float(i % 3), Vector3(cos(a) * rr, 0, sin(a) * rr), Color(0.72, 0.7, 0.42) if i % 2 == 0 else Color(0.82, 0.8, 0.55), 4, tilt)
		27:  # hedge bush: a dense dome of leaf cards, dark inside and sunlit on top
			leafy_cards(b, 1.7, 1.9, 38, Color(0.05, 0.16, 0.06), Color(0.24, 0.44, 0.11), 27)
	return b.build()

# A bush built the same way as an oak crown: cards that face the camera, each painted with a cluster of leaves
# (see foliage_cards.gd), lit as one soft dome. A few stems show low down. Positions come from a fixed seed, so
# every bush of a kind is the same mesh.
static func leafy_cards(b: Builder, rx: float, h: float, count: int, dark: Color, light: Color, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919
	for i in 6:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.1, rx * 0.45)
		Trees.rod(b, Vector3(cos(a) * d * 0.3, 0.0, sin(a) * d * 0.3), Vector3(cos(a) * d, h * 0.4, sin(a) * d), 0.05, 0.03, Color(0.2, 0.13, 0.08), 4)
	var centre := Vector3(0, h * 0.35, 0)
	for i in 3:   # dark cards deep inside, so no light shows through
		var cp := Vector3(rng.randf_range(-0.3, 0.3) * rx, h * rng.randf_range(0.3, 0.55), rng.randf_range(-0.3, 0.3) * rx)
		b.add_card(cp, rx * 1.3, dark.darkened(0.2), Vector3.UP)
	for i in count:
		var yaw := rng.randf() * TAU
		var lat := acos(rng.randf_range(0.05, 1.0))   # 0 at the top, PI/2 at the rim
		var dir := Vector3(sin(lat) * cos(yaw), cos(lat), sin(lat) * sin(yaw))
		var shell := rng.randf_range(0.6, 1.0)
		var pos := Vector3(dir.x * rx * shell, maxf(0.2, dir.y * h * shell), dir.z * rx * shell)
		var tint := clampf(pos.y / h * 0.9 + rng.randf_range(-0.2, 0.25), 0.0, 1.0)
		var col := dark.lerp(light, tint * tint + 0.1)
		if rng.randf() < 0.08:
			col = Color(0.45, 0.5, 0.12)
		var nrm := ((pos - centre).normalized() + Vector3.UP * 0.25).normalized()
		b.add_card(pos, rx * rng.randf_range(0.7, 1.0), col, nrm)


# ---------- Bark ----------

static func hash1(x: float) -> float:
	return fposmod(sin(x * 12.9898 + 78.233) * 43758.5453, 1.0)

# A tree trunk or log from `start` along the unit vector `axis`. The surface is ridged like real bark: long ridges
# run along it, with grooves between, and cross-cracks every so often. Ridges are painted lighter and grooves darker,
# and the upward-facing side picks up patches of moss. Normals are smooth, so it reads as one rounded piece of wood.
static func bark_trunk(b: Builder, start: Vector3, axis: Vector3, length: float, r0: float, r1: float, base: Color, seed_v: float, seg: int = 24, rows: int = 16, moss: float = 0.5) -> void:
	axis = axis.normalized()
	var ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	var v := axis.cross(u).normalized()
	var first := b.verts.size()
	var moss_col := Color(0.24, 0.42, 0.16)
	for i in rows + 1:
		var t := float(i) / float(rows)
		for j in seg:
			var ang := TAU * float(j) / float(seg)
			var radial := u * cos(ang) + v * sin(ang)
			# Long ridges (whole turns of the circle), a finer set, and cracks across the trunk.
			var ridge := 0.055 * sin(ang * 7.0 + seed_v + t * 2.5) + 0.035 * sin(ang * 13.0 + seed_v * 2.3 - t * 4.0)
			var crack := 0.03 * sin(t * length * 2.2 + ang * 3.0 + seed_v * 1.7) * maxf(0.0, sin(ang * 5.0 + seed_v))
			var r := lerpf(r0, r1, t) * (1.0 + ridge - crack)
			var shade := clampf(0.86 + ridge * 4.5 - crack * 5.0 + 0.1 * (hash1(float(i * 31 + j) + seed_v) - 0.5), 0.5, 1.2)
			var col := Color(base.r * shade, base.g * shade, base.b * shade)
			var up_facing := radial.y
			if moss > 0.0 and up_facing > 0.25:
				var patch := hash1(floorf(t * length * 0.7) * 7.0 + floorf(ang * 1.2) + seed_v)
				if patch < moss * up_facing * 1.6:
					col = col.lerp(moss_col, 0.75)
			b.verts.append(start + axis * (length * t) + radial * r)
			b.norms.append(radial)
			b.cols.append(Look.mute(col))
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, 1.0))
	# Wind the faces so they point outward.
	var p0: Vector3 = b.verts[first]
	var p_up: Vector3 = b.verts[first + seg]
	var p_next: Vector3 = b.verts[first + 1]
	var geo := (p_up - p0).cross(p_next - p0)
	var flip := geo.dot(b.norms[first]) > 0.0
	for i in rows:
		for j in seg:
			var a0 := first + i * seg + j
			var b0 := first + i * seg + (j + 1) % seg
			var c0 := a0 + seg
			var d0 := b0 + seg
			if flip:
				b.idx.append_array([a0, b0, c0, b0, d0, c0])
			else:
				b.idx.append_array([a0, c0, b0, b0, c0, d0])

# A flat cut end with growth rings: pale wood and darker rings, and a dark centre if `hollow` is more than 0.
static func wood_disc(b: Builder, centre: Vector3, normal: Vector3, radius: float, pale: Color, dark: Color, hollow: float = 0.0, seg: int = 24) -> void:
	normal = normal.normalized()
	var ref := Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT
	var u := normal.cross(ref).normalized()
	var v := normal.cross(u).normalized()
	var rings := 7
	var first := b.verts.size()
	b.verts.append(centre)
	b.norms.append(normal)
	b.cols.append(Look.mute(Color(0.18, 0.12, 0.08) if hollow > 0.0 else dark))
	b.uvs.append(Vector2.ZERO)
	b.uv2s.append(Vector2(0.0, 1.0))
	for k in range(1, rings + 1):
		var f := float(k) / float(rings)
		var col := pale if k % 2 == 0 else pale.lerp(dark, 0.55)
		if k == rings:
			col = dark   # the bark edge
		if hollow > 0.0 and f < hollow:
			col = Color(0.14, 0.09, 0.06)
		for j in seg:
			var ang := TAU * float(j) / float(seg)
			var wob := 1.0 + 0.03 * sin(ang * 5.0 + float(k))
			b.verts.append(centre + (u * cos(ang) + v * sin(ang)) * radius * f * wob)
			b.norms.append(normal)
			b.cols.append(Look.mute(col))
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, 1.0))
	var p0: Vector3 = b.verts[first]
	var p1: Vector3 = b.verts[first + 1]
	var p2: Vector3 = b.verts[first + 2]
	var flip := (p1 - p0).cross(p2 - p0).dot(normal) > 0.0
	for j in seg:
		var j2 := (j + 1) % seg
		if flip:
			b.idx.append_array([first, first + 1 + j2, first + 1 + j])
		else:
			b.idx.append_array([first, first + 1 + j, first + 1 + j2])
	for k in range(1, rings):
		for j in seg:
			var j2 := (j + 1) % seg
			var a0 := first + 1 + (k - 1) * seg + j
			var b0 := first + 1 + (k - 1) * seg + j2
			var c0 := first + 1 + k * seg + j
			var d0 := first + 1 + k * seg + j2
			if flip:
				b.idx.append_array([a0, b0, c0, b0, d0, c0])
			else:
				b.idx.append_array([a0, c0, b0, b0, c0, d0])

# A shelf of bracket fungus stuck to the side of a log or stump.
static func bracket_fungus(b: Builder, pos: Vector3, out: Vector3, size: float, col: Color) -> void:
	for k in 3:
		var f := 1.0 - float(k) * 0.25
		ball(b, size * f, pos + Vector3.UP * float(k) * size * 0.45 + out * float(k) * size * 0.08, Vector3(1.0, 0.18, 0.8), col.lerp(Color(0.95, 0.9, 0.8), float(k) * 0.15), 8, 3, Basis(Vector3.UP, atan2(out.x, out.z)))

# ---------- Landmarks ----------
# Bigger, solid things to find and steer by. kind: 0 fallen log, 1 hollow stump, 2 bottle cap, 3 giant acorn.
# variant picks a colour (caps) or wood tone.

const LANDMARK_WEIGHTS := [
	[3.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],   # fallen log: forest only
	[3.0, 0.0, 2.0, 0.0, 1.0, 0.5, 0.0],   # hollow stump (none on the plains)
	[1.0, 1.5, 1.0, 1.0, 1.0, 1.5, 0.0],   # bottle cap (none on the plains)
	[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],   # giant acorn (taken out)
]

static func pick_landmark(biome: int, roll: float) -> int:
	var total := 0.0
	for i in LANDMARK_WEIGHTS.size():
		total += float(LANDMARK_WEIGHTS[i][biome])
	if total <= 0.0:
		return -1
	var r := roll * total
	var last := -1
	for i in LANDMARK_WEIGHTS.size():
		if float(LANDMARK_WEIGHTS[i][biome]) <= 0.0:
			continue
		last = i
		r -= float(LANDMARK_WEIGHTS[i][biome])
		if r <= 0.0:
			return i
	return last

static func landmark_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	return m

static func get_landmark_mesh(kind: int, variant: int) -> ArrayMesh:
	var key := 1000 + kind * 10 + variant
	if not meshes.has(key):
		meshes[key] = build_landmark(kind, variant)
	return meshes[key]

static func build_landmark(kind: int, variant: int) -> ArrayMesh:
	var b := Builder.new()
	match kind:
		0:   # fallen log, lying along X, about 7 long
			var bark := Color(0.36, 0.24, 0.15) if variant == 0 else Color(0.5, 0.43, 0.34)
			var pale := Color(0.74, 0.58, 0.38)
			bark_trunk(b, Vector3(-3.5, 0.9, 0), Vector3.RIGHT, 7.0, 0.95, 0.85, bark, 1.7 + float(variant), 26, 18, 0.5)
			wood_disc(b, Vector3(3.5, 0.9, 0), Vector3.RIGHT, 0.83, pale, bark.darkened(0.3))
			wood_disc(b, Vector3(-3.5, 0.9, 0), Vector3.LEFT, 0.93, pale.darkened(0.15), bark.darkened(0.35), 0.18)
			# Moss clumps, a broken branch stub, bracket fungi and the odd fallen leaf.
			ball(b, 0.35, Vector3(0.5, 1.75, 0.1), Vector3(2.2, 0.35, 1.0), Color(0.24, 0.5, 0.2), 8, 4)
			ball(b, 0.3, Vector3(-1.8, 1.7, -0.1), Vector3(1.6, 0.35, 1.0), Color(0.3, 0.55, 0.22), 8, 4)
			ball(b, 0.22, Vector3(2.4, 1.72, 0.2), Vector3(1.4, 0.4, 1.0), Color(0.2, 0.44, 0.17), 7, 3)
			bark_trunk(b, Vector3(-1.2, 1.4, 0.2), Vector3(0.1, 0.7, 0.55).normalized(), 0.9, 0.2, 0.14, bark, 4.2, 10, 3, 0.0)
			wood_disc(b, Vector3(-1.2, 1.4, 0.2) + Vector3(0.1, 0.7, 0.55).normalized() * 0.9, Vector3(0.1, 0.7, 0.55), 0.14, pale, bark.darkened(0.3), 0.0, 10)
			bracket_fungus(b, Vector3(1.8, 1.0, 0.82), Vector3(0.0, 0.2, 1.0), 0.32, Color(0.95, 0.6, 0.2))
			bracket_fungus(b, Vector3(-0.8, 0.85, -0.86), Vector3(0.0, 0.2, -1.0), 0.27, Color(0.9, 0.5, 0.18))
			ball(b, 0.2, Vector3(1.0, 1.55, -0.55), Vector3(1.0, 0.35, 0.8), Color(0.12, 0.08, 0.06), 6, 3)   # a knot hole
		1:   # hollow stump
			var wood := Color(0.36, 0.24, 0.15) if variant == 0 else Color(0.5, 0.43, 0.34)
			bark_trunk(b, Vector3.ZERO, Vector3.UP, 1.7, 1.15, 0.95, wood, 2.9 + float(variant), 24, 8, 0.4)
			wood_disc(b, Vector3(0, 1.7, 0), Vector3.UP, 0.93, Color(0.74, 0.58, 0.38), wood.darkened(0.3), 0.55)
			for i in 4:
				var a := float(i) * 1.6 + 0.3
				ball(b, 0.4, Vector3(cos(a) * 1.08, 0.2, sin(a) * 1.08), Vector3(1.6, 0.6, 0.7), wood.darkened(0.1), 6, 3, Basis(Vector3.UP, -a))
			ball(b, 0.3, Vector3(0.5, 1.75, 0.6), Vector3(1.3, 0.4, 1.0), Color(0.24, 0.5, 0.2), 6, 3)
			bracket_fungus(b, Vector3(0.0, 0.9, 1.08), Vector3(0.0, 0.2, 1.0), 0.3, Color(0.95, 0.6, 0.2))
			mushroom(b, Vector3(-0.9, 1.2, 0.5), 0.35, 0.2, Color(0.84, 0.8, 0.68), Color(0.5, 0.2, 0.1))   # a small brick cap
		2:   # bottle cap, half buried
			var cols := [Color(0.78, 0.12, 0.1), Color(0.12, 0.35, 0.75), Color(0.15, 0.6, 0.25)]
			var c: Color = cols[variant % 3]
			rod(b, 1.5, 1.5, 0.55, Vector3.ZERO, c, 20)
			rod(b, 1.25, 1.25, 0.05, Vector3(0, 0.52, 0), c.darkened(0.25), 20)
			rod(b, 0.55, 0.55, 0.03, Vector3(0, 0.56, 0), Color(0.95, 0.93, 0.85), 14)
			for i in 14:
				var a := float(i) * TAU / 14.0
				ball(b, 0.1, Vector3(cos(a) * 1.5, 0.28, sin(a) * 1.5), Vector3(0.6, 2.4, 0.6), c.lightened(0.15), 4, 3)
		3:   # giant acorn
			ball(b, 1.0, Vector3(0, 1.2, 0), Vector3(1.0, 1.25, 1.0), Color(0.64, 0.44, 0.2), 10, 6)
			ball(b, 1.05, Vector3(0, 2.2, 0), Vector3(1.08, 0.65, 1.08), Color(0.36, 0.22, 0.12), 10, 5)
			rod(b, 0.08, 0.16, 0.5, Vector3(0, 2.6, 0), Color(0.3, 0.2, 0.1), 6)
			ball(b, 0.1, Vector3(0, 0.1, 0), Vector3(1.0, 0.8, 1.0), Color(0.3, 0.2, 0.1), 6, 3)
	return b.build()
