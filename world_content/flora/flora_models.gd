class_name FloraModels
extends RefCounted

# The ground plants and mushrooms, modelled on real species. Each kind is still one small mesh with its
# colours in the vertices (see Flora.Builder), shared by every plant of that kind through a MultiMesh, so a
# meadow stays cheap. Everything here is built from one shape maker, grid(), which bends a grid of points
# into a stem, a leaf, a petal or a cap and works out smooth lighting normals for it.
#
#   daisy           oxeye daisy: a ring of notched white ray florets round a domed yellow disc, toothed leaves, a bud
#   poppy           corn poppy: four crumpled scarlet petals with black blotches, a seed pod with a ribbed lid,
#                   dark stamens, a nodding hairy bud and feathery leaves
#   buttercup       meadow buttercup: a branching stem with glossy five-petal cups, a ring of stamens and
#                   deeply cut leaves
#   coneflower      purple coneflower: drooping pink rays under a spiky orange-brown cone
#   cattail         tall upright strap leaves and the brown velvet spike with its thin spike above
#   desert bloom    desert marigold: a woolly grey rosette with yellow layered flowers
#   desert poppy    orange-yellow cups above finely divided, blue-green leaves
#   moss            a domed cushion with spore capsules on red stalks
#   saxifrage       purple saxifrage: a tight grey-green cushion studded with five-petal flowers
#   fly agaric      a deep red cap fading to orange at the rim, torn cream veil patches, pale gills, a hanging
#                   skirt, a bulb with broken volva rings, and a younger domed one beside it
#   porcini         a fat netted club stem, a brown bun cap and a spongy pale underside of pores
#   parasol         a tall snakeskin stem with a ring, a wide cap of brown scales and a dark centre bump
#   mushroom cluster  honey fungus: a tuft of honey-brown caps on curved stems with rings
#   chanterelle     golden funnels with wavy edges and ridges running down the stem
#   glow mushroom   a tuft of small bell-capped bonnet mushrooms that glow
#   fern            lady fern: arching fronds of toothed leaflets and unrolling fiddleheads
#   clover          white clover: three-leaf clovers with pale chevrons and round heads of tiny florets
#   dandelion       a rosette of toothed leaves, a yellow flower and a seed clock of tiny parachutes
#   leaf litter     fallen oak, birch and maple-like leaves, curled, veined and in autumn colours
#   twigs           forked twigs with buds and lichen spots
#   acorn           a glossy striped acorn in its scaly cup, and a loose cup beside it
#   snow tussock    arching frost-tipped grass blades and feathery seed heads

const MUTE := 0.45   # how much of Look.mute() to apply: a little earthier, still colourful

# ---------- The shape maker ----------

# Bends a grid into a surface. pos(u, v) gives each point and col(u, v) its colour, with u along the shape
# (nu steps) and v across or around it (nv steps). wrap joins the last column to the first (a tube or cap).
# closed: normals point away from the middle of each row (tubes, caps, bulbs); otherwise the surface is a
# sheet (a leaf or petal) lit from above. Triangles are wound to match the normals.
static func grid(b: Flora.Builder, nu: int, nv: int, wrap: bool, closed: bool, pos: Callable, col: Callable) -> void:
	var cn := nv if wrap else nv + 1
	var pts := PackedVector3Array()
	pts.resize((nu + 1) * cn)
	var cls: Array[Color] = []
	cls.resize((nu + 1) * cn)
	for i in nu + 1:
		var u := float(i) / float(nu)
		for j in cn:
			var v := float(j) / float(nv)
			pts[i * cn + j] = pos.call(u, v)
			cls[i * cn + j] = col.call(u, v)
	var centres := PackedVector3Array()
	centres.resize(nu + 1)
	for i in nu + 1:
		var c := Vector3.ZERO
		for j in cn:
			c += pts[i * cn + j]
		centres[i] = c / float(cn)
	var first := b.verts.size()
	var nrm := PackedVector3Array()
	nrm.resize(pts.size())
	for i in nu + 1:
		var ip := mini(i + 1, nu)
		var im := maxi(i - 1, 0)
		for j in cn:
			var jp := (j + 1) % cn if wrap else mini(j + 1, cn - 1)
			var jm := (j - 1 + cn) % cn if wrap else maxi(j - 1, 0)
			var p := pts[i * cn + j]
			var n := (pts[ip * cn + j] - pts[im * cn + j]).cross(pts[i * cn + jp] - pts[i * cn + jm])
			var ref := Vector3.UP
			if closed:
				ref = p - centres[i]
				if ref.length_squared() < 1e-10:
					ref = p - centres[ip if i == 0 else im]
			if n.length_squared() < 1e-14:
				n = ref
			n = n.normalized()
			if n.dot(ref) < 0.0:
				n = -n
			nrm[i * cn + j] = n
			b.verts.append(p)
			b.norms.append(n)
			b.cols.append(Look.mute(cls[i * cn + j], MUTE))
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, 1.0))
	var cols_q := nv
	for i in nu:
		for j in cols_q:
			var a := i * cn + j
			var bq := i * cn + (j + 1) % cn
			var c := a + cn
			var d := bq + cn
			tri(b, first, pts, nrm, a, bq, c)
			tri(b, first, pts, nrm, bq, d, c)

# One triangle, wound so that its front face is the side its normals point to (Godot: clockwise is front).
static func tri(b: Flora.Builder, first: int, pts: PackedVector3Array, nrm: PackedVector3Array, a: int, c1: int, c2: int) -> void:
	var g := (pts[c1] - pts[a]).cross(pts[c2] - pts[a])
	if g.dot(nrm[a] + nrm[c1] + nrm[c2]) > 0.0:
		b.idx.append_array([first + a, first + c2, first + c1])
	else:
		b.idx.append_array([first + a, first + c1, first + c2])

static func solid(c: Color) -> Callable:
	return func(_u: float, _v: float) -> Color: return c

static func hash1(x: float) -> float:
	return fposmod(sin(x * 127.1 + 311.7) * 43758.5453, 1.0)

# ---------- Parts ----------

# A smooth curve through the points (Catmull-Rom), sampled at n + 1 evenly spaced steps.
static func curve_pts(pts: Array, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var segs := pts.size() - 1
	for i in n + 1:
		var t := float(i) / float(n) * float(segs)
		var k := mini(int(t), segs - 1)
		var f := t - float(k)
		var p0: Vector3 = pts[maxi(k - 1, 0)]
		var p1: Vector3 = pts[k]
		var p2: Vector3 = pts[k + 1]
		var p3: Vector3 = pts[mini(k + 2, segs)]
		out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * f + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f * f + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * f * f * f))
	return out

# A round stem along a curve through `pts`, radius r0 at the foot to r1 at the tip, coloured c0 to c1.
static func tube(b: Flora.Builder, pts: Array, r0: float, r1: float, c0: Color, c1: Color, seg: int = 5, rows: int = 8) -> void:
	var path := curve_pts(pts, rows)
	var tang := PackedVector3Array()
	for i in rows + 1:
		tang.append((path[mini(i + 1, rows)] - path[maxi(i - 1, 0)]).normalized())
	var side := tang[0].cross(Vector3.FORWARD if absf(tang[0].z) < 0.9 else Vector3.RIGHT).normalized()
	var sides := PackedVector3Array()
	for i in rows + 1:
		side = (side - tang[i] * side.dot(tang[i])).normalized()
		sides.append(side)
	grid(b, rows, seg, true, true,
		func(u: float, v: float) -> Vector3:
			var i := roundi(u * float(rows))
			var t := tang[i]
			var s := sides[i]
			var w := t.cross(s)
			var r := lerpf(r0, r1, u)
			var a := v * TAU
			return path[i] + (s * cos(a) + w * sin(a)) * r,
		func(u: float, _v: float) -> Color: return c0.lerp(c1, u))

# Leaf outlines: half width (0 to 1) along the leaf from its foot (u = 0) to its tip (u = 1).
const LANCE := 0     # long and pointed
const OVATE := 1     # egg-shaped
const STRAP := 2     # long, even width, blunt (grass, cattail, ray florets)
const HEART := 3     # wide with a notched tip (clover leaflets)
const TOOTHED := 4   # pointed with backward-pointing teeth (dandelion)
const LOBED := 5     # rounded lobes (oak)
const ROUND := 6     # broad and round (poppy and buttercup petals)
const SERRATE := 7   # small saw teeth along the edge (fern leaflets, daisy leaves)

static func outline(shape: int, u: float) -> float:
	match shape:
		LANCE:
			return pow(sin(PI * clampf(pow(u, 0.75), 0.0, 1.0)), 0.8)
		OVATE:
			return pow(sin(PI * clampf(pow(u, 0.8), 0.0, 1.0)), 0.75) * (1.0 - 0.25 * u)
		STRAP:
			return clampf(u * 8.0, 0.35, 1.0) * (1.0 if u < 0.82 else sqrt(maxf((1.0 - u) / 0.18, 0.0)))
		HEART:
			var w := pow(sin(PI * clampf(pow(u, 0.6), 0.0, 1.0)), 0.6)
			return w
		TOOTHED:
			var base := pow(sin(PI * clampf(pow(u, 0.7), 0.0, 1.0)), 0.9)
			var tooth := fposmod(u * 5.0, 1.0)
			return base * (0.45 + 0.55 * tooth) if u < 0.82 else base
		LOBED:
			var base2 := pow(sin(PI * clampf(pow(u, 0.85), 0.0, 1.0)), 0.7)
			return base2 * (0.62 + 0.38 * absf(cos(u * PI * 4.5)))
		ROUND:
			return pow(sin(PI * clampf(pow(u, 0.65), 0.0, 1.0)), 0.45)
		SERRATE:
			var base3 := pow(sin(PI * clampf(pow(u, 0.75), 0.0, 1.0)), 0.8)
			return base3 * (0.85 + 0.15 * fposmod(u * 9.0, 1.0))
	return sin(PI * u)

# A leaf or petal from `origin`, pointing along `dir` (which may rise or fall), `length` long and `width` wide.
#   droop   how far the tip bends down (as a share of the length)
#   cup     how far the edges curl up (as a share of the width); negative rolls them down
#   fold    a V along the midrib
#   wave    crinkles along the edge (poppy petals)
#   paint   colour at (u along, x across from -1 to 1); null = c0 to c1 with a pale midrib and veins
static func leaf(b: Flora.Builder, origin: Vector3, dir: Vector3, length: float, width: float, shape: int, droop: float, cup: float, c0: Color, c1: Color, fold: float = 0.1, wave: float = 0.0, paint: Variant = null, nu: int = 6, nv: int = 4) -> void:
	var f := dir.normalized()
	var side := Vector3.UP.cross(f)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := f.cross(side).normalized()
	if up.y < 0.0:
		up = -up
	var pnt: Callable
	if paint is Callable:
		pnt = paint
	else:
		pnt = func(u: float, x: float) -> Color:
			var c := c0.lerp(c1, u)
			var rib := 1.0 - smoothstep(0.0, 0.12, absf(x))
			var vein := (1.0 - smoothstep(0.0, 0.18, absf(fposmod(u * 5.0 - absf(x) * 0.9, 1.0) - 0.5))) * 0.5
			return c.lerp(c.lightened(0.18), clampf(rib * 0.7 + vein * 0.4, 0.0, 1.0)).darkened(0.15 * absf(x) * absf(x))
	grid(b, nu, nv, false, false,
		func(u: float, v: float) -> Vector3:
			var x := v * 2.0 - 1.0
			var hw := outline(shape, u) * width * 0.5
			var along := f * length * u + up * (-droop * length * u * u)
			var lift := up * (cup * width * x * x + fold * width * absf(x)) + up * wave * width * sin(u * 23.0 + x * 3.0) * absf(x)
			return origin + along + side * x * hw + lift,
		func(u: float, v: float) -> Color: return pnt.call(u, v * 2.0 - 1.0))

# A surface of revolution: pts are [radius, height, colour]. bump(angle, t) scales the radius (null for none).
static func lathe(b: Flora.Builder, pos: Vector3, pts: Array, seg: int = 14, bump: Variant = null, paint: Variant = null) -> void:
	var n := pts.size() - 1
	grid(b, n, seg, true, true,
		func(u: float, v: float) -> Vector3:
			var i := roundi(u * float(n))
			var p: Array = pts[i]
			var a := v * TAU
			var r := float(p[0])
			var y := float(p[1])
			if bump is Callable:
				var k: Vector2 = (bump as Callable).call(a, u)
				r *= k.x
				y += k.y
			return pos + Vector3(cos(a) * r, y, sin(a) * r),
		func(u: float, v: float) -> Color:
			var i := roundi(u * float(n))
			if paint is Callable:
				return (paint as Callable).call(v * TAU, u, pts[i][2])
			return pts[i][2])

# A small ellipsoid.
static func blob(b: Flora.Builder, pos: Vector3, r: Vector3, c: Color, seg: int = 6, rows: int = 4, basis: Basis = Basis.IDENTITY) -> void:
	grid(b, rows, seg, true, true,
		func(u: float, v: float) -> Vector3:
			var t := PI * u
			var a := v * TAU
			return pos + basis * Vector3(sin(t) * cos(a) * r.x, -cos(t) * r.y, sin(t) * sin(a) * r.z),
		solid(c))

# A small cone (a wart, a spine or a stamen tip), from `base` along `dir`.
static func spike(b: Flora.Builder, base: Vector3, dir: Vector3, length: float, r: float, c: Color, seg: int = 4) -> void:
	var t := dir.normalized()
	var s := t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := t.cross(s)
	grid(b, 2, seg, true, true,
		func(u: float, v: float) -> Vector3:
			var a := v * TAU
			var rr := r * (1.0 - u) * (1.15 if u > 0.0 else 1.0)
			return base + t * length * u + (s * cos(a) + w * sin(a)) * rr,
		func(u: float, _v: float) -> Color: return c.lightened(0.1 * u))

# A flower head: `count` petals around `centre`, each tilted up by `rise` and drooping by `droop`.
static func corolla(b: Flora.Builder, centre: Vector3, count: int, length: float, width: float, shape: int, rise: float, droop: float, cup: float, c0: Color, c1: Color, phase: float = 0.0, paint: Variant = null, wave: float = 0.0, nu: int = 5, nv: int = 3) -> void:
	for i in count:
		var a := phase + TAU * float(i) / float(count)
		var jit := hash1(float(i) + phase * 7.0)
		var d := Vector3(cos(a), rise + (jit - 0.5) * 0.12, sin(a))
		leaf(b, centre, d, length * (0.92 + 0.16 * jit), width, shape, droop, cup, c0, c1, 0.05, wave, paint, nu, nv)

# Golden-angle spots on a disc of radius r, from the middle outward.
static func golden(i: int, n: int, r: float) -> Vector2:
	var a := float(i) * 2.39996
	var d := sqrt((float(i) + 0.5) / float(n)) * r
	return Vector2(cos(a) * d, sin(a) * d)

# ---------- The kinds ----------

static func has(id: int) -> bool:
	return id in [0, 1, 3, 4, 6, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 22, 23, 24, 25, 26, 29]

static func build(b: Flora.Builder, id: int) -> void:
	var stem_g := Color(0.28, 0.44, 0.16)
	var leaf_g := Color(0.2, 0.38, 0.12)
	var leaf_l := Color(0.36, 0.55, 0.2)
	match id:
		0:
			daisy(b, stem_g, leaf_g, leaf_l)
		1:
			poppy(b, stem_g, leaf_g, leaf_l)
		3:
			buttercup(b, stem_g, leaf_g, leaf_l)
		4:
			coneflower(b, stem_g, leaf_g, leaf_l)
		6:
			cattail(b)
		9:
			desert_marigold(b)
		10:
			moss(b)
		11:
			saxifrage(b)
		12:
			fly_agaric(b)
		13:
			porcini(b)
		14:
			parasol(b)
		15:
			honey_fungus(b)
		16:
			chanterelle(b)
		17:
			bonnets(b)
		18:
			fern(b)
		19:
			clover(b)
		22:
			dandelion(b, stem_g, leaf_g, leaf_l)
		23:
			litter(b)
		24:
			twigs(b)
		25:
			acorn(b)
		26:
			tussock(b)
		29:
			desert_poppy(b)

# Leaves at the foot of a plant, spread round like a rosette.
static func rosette(b: Flora.Builder, n: int, length: float, width: float, shape: int, c0: Color, c1: Color, rise: float = 0.25, droop: float = 0.35, phase: float = 0.0) -> void:
	for i in n:
		var a := phase + float(i) * 2.39996
		var k := 0.8 + 0.4 * hash1(float(i) + phase)
		leaf(b, Vector3(0, 0.03, 0), Vector3(cos(a), rise, sin(a)), length * k, width * k, shape, droop, 0.08, c0, c1, 0.12, 0.0, null, 6, 4)

static func daisy(b: Flora.Builder, stem_g: Color, leaf_g: Color, leaf_l: Color) -> void:
	rosette(b, 5, 0.55, 0.2, SERRATE, leaf_g, leaf_l)
	tube(b, [Vector3.ZERO, Vector3(0.04, 0.5, 0.0), Vector3(-0.03, 1.0, 0.02), Vector3(0.0, 1.32, 0.0)], 0.035, 0.026, stem_g.darkened(0.1), stem_g)
	for k in 2:   # small toothed leaves clasping the stem
		var a := 0.8 + float(k) * 2.6
		leaf(b, Vector3(0.02, 0.45 + 0.3 * float(k), 0.0), Vector3(cos(a), 0.55, sin(a)), 0.32, 0.09, SERRATE, 0.25, 0.1, leaf_g, leaf_l)
	var c := Vector3(0.0, 1.33, 0.0)
	var ray := func(u: float, x: float) -> Color:
		var w := Color(0.97, 0.97, 0.94).darkened(0.05 * absf(x))
		return w.lerp(Color(0.86, 0.88, 0.6), (1.0 - smoothstep(0.0, 0.18, u)) * 0.7)
	corolla(b, c + Vector3(0, -0.012, 0), 11, 0.34, 0.085, STRAP, 0.08, 0.14, 0.12, Color.WHITE, Color.WHITE, 0.15, ray)
	corolla(b, c, 11, 0.32, 0.08, STRAP, 0.16, 0.1, 0.12, Color.WHITE, Color.WHITE, 0.43, ray)
	# The disc: a low dome of hundreds of tiny florets, ridged in the golden spiral.
	lathe(b, c, [[0.13, -0.025, Color(0.75, 0.55, 0.08)], [0.125, 0.01, Color(0.95, 0.74, 0.1)], [0.09, 0.045, Color(0.97, 0.78, 0.15)], [0.04, 0.06, Color(0.92, 0.7, 0.1)], [0.0, 0.062, Color(0.85, 0.62, 0.08)]], 18,
		func(a: float, t: float) -> Vector2: return Vector2(1.0, 0.006 * sin(a * 13.0 + t * 20.0)))
	# A closed bud on a side stem.
	tube(b, [Vector3(0.02, 0.7, 0.0), Vector3(0.18, 0.88, 0.05), Vector3(0.24, 1.02, 0.08)], 0.018, 0.014, stem_g, stem_g)
	lathe(b, Vector3(0.24, 1.02, 0.08), [[0.0, 0.0, Color(0.3, 0.45, 0.18)], [0.06, 0.03, Color(0.32, 0.48, 0.2)], [0.065, 0.08, Color(0.6, 0.66, 0.45)], [0.035, 0.12, Color(0.9, 0.9, 0.82)], [0.0, 0.13, Color(0.95, 0.95, 0.9)]], 8)

static func poppy(b: Flora.Builder, stem_g: Color, leaf_g: Color, leaf_l: Color) -> void:
	var hairy := stem_g.lerp(Color(0.6, 0.65, 0.45), 0.2)
	rosette(b, 4, 0.6, 0.22, TOOTHED, leaf_g, leaf_l, 0.3, 0.3, 1.0)
	tube(b, [Vector3.ZERO, Vector3(0.06, 0.45, 0.02), Vector3(0.0, 0.95, -0.03), Vector3(0.03, 1.36, 0.0)], 0.032, 0.025, hairy.darkened(0.1), hairy)
	var c := Vector3(0.03, 1.37, 0.0)
	var petal := func(u: float, x: float) -> Color:
		var red := Color(0.86, 0.08, 0.04).lerp(Color(0.95, 0.2, 0.08), u)
		var blotch := 1.0 - smoothstep(0.12, 0.24, u + absf(x) * 0.08)
		return red.lerp(Color(0.06, 0.03, 0.04), blotch).darkened(0.08 * absf(x))
	# Four broad petals: two outer, two inner, cupped and crinkled like tissue paper.
	corolla(b, c, 2, 0.4, 0.5, ROUND, 0.75, 0.15, 0.32, Color.WHITE, Color.WHITE, 0.3, petal, 0.07, 6, 5)
	corolla(b, c + Vector3(0, 0.025, 0), 2, 0.36, 0.46, ROUND, 1.1, 0.1, 0.36, Color.WHITE, Color.WHITE, 0.3 + PI * 0.5, petal, 0.07, 6, 5)
	# The seed pod with its flat ribbed lid, and a ring of dark stamens.
	lathe(b, c, [[0.0, 0.0, Color(0.35, 0.5, 0.3)], [0.06, 0.02, Color(0.4, 0.55, 0.35)], [0.065, 0.08, Color(0.45, 0.58, 0.38)], [0.08, 0.1, Color(0.2, 0.15, 0.2)], [0.0, 0.115, Color(0.25, 0.18, 0.25)]], 10,
		func(a: float, t: float) -> Vector2: return Vector2(1.0 + (0.12 * absf(sin(a * 4.0)) if t > 0.7 else 0.0), 0.0))
	for k in 12:
		var a := TAU * float(k) / 12.0
		spike(b, c + Vector3(cos(a) * 0.06, 0.02, sin(a) * 0.06), Vector3(cos(a), 1.6, sin(a)), 0.09, 0.012, Color(0.08, 0.05, 0.08), 3)
	# A nodding bud on a hooked stalk.
	tube(b, [Vector3(0.0, 0.0, 0.0), Vector3(-0.08, 0.5, 0.05), Vector3(-0.2, 0.95, 0.1), Vector3(-0.3, 1.02, 0.12), Vector3(-0.34, 0.94, 0.13)], 0.02, 0.015, hairy, hairy)
	blob(b, Vector3(-0.35, 0.86, 0.13), Vector3(0.06, 0.09, 0.06), Color(0.42, 0.55, 0.3), 7, 5)

static func buttercup(b: Flora.Builder, stem_g: Color, leaf_g: Color, leaf_l: Color) -> void:
	# Deeply cut basal leaves: each a fan of three toothed lobes on a stalk.
	for k in 3:
		var a := 0.5 + float(k) * 2.2
		var d := Vector3(cos(a), 0.0, sin(a))
		var tip := d * 0.28 + Vector3(0, 0.22, 0)
		tube(b, [Vector3(0, 0.02, 0), d * 0.15 + Vector3(0, 0.18, 0), tip], 0.012, 0.009, stem_g, stem_g, 4, 4)
		for l in 3:
			var la := a + (float(l) - 1.0) * 0.75
			leaf(b, tip, Vector3(cos(la), 0.2, sin(la)), 0.24, 0.16, TOOTHED, 0.3, 0.1, leaf_g, leaf_l)
	tube(b, [Vector3.ZERO, Vector3(0.0, 0.5, 0.0), Vector3(0.02, 1.02, 0.0)], 0.028, 0.02, stem_g.darkened(0.1), stem_g)
	tube(b, [Vector3(0.0, 0.55, 0.0), Vector3(0.12, 0.72, 0.04), Vector3(0.22, 0.86, 0.06)], 0.016, 0.014, stem_g, stem_g, 4, 5)
	tube(b, [Vector3(0.0, 0.62, 0.0), Vector3(-0.12, 0.72, -0.06), Vector3(-0.18, 0.76, -0.1)], 0.014, 0.012, stem_g, stem_g, 4, 4)
	var gloss := func(u: float, x: float) -> Color:
		return Color(0.98, 0.78, 0.04).lerp(Color(1.0, 0.92, 0.35), smoothstep(0.4, 0.75, u) * (1.0 - absf(x)) * 0.8).darkened(0.12 * (1.0 - u))
	for fl in [[Vector3(0.02, 1.03, 0.0), 1.0], [Vector3(0.22, 0.87, 0.06), 0.85]]:
		var c: Vector3 = fl[0]
		var s: float = fl[1]
		corolla(b, c, 5, 0.22 * s, 0.22 * s, ROUND, 0.6, 0.05, 0.3, Color.WHITE, Color.WHITE, 0.4, gloss, 0.0, 5, 4)
		blob(b, c + Vector3(0, 0.035 * s, 0), Vector3(0.04, 0.03, 0.04) * s, Color(0.55, 0.65, 0.2), 6, 3)
		for k in 10:
			var a := TAU * float(k) / 10.0
			spike(b, c + Vector3(cos(a) * 0.035 * s, 0.02 * s, sin(a) * 0.035 * s), Vector3(cos(a), 1.2, sin(a)), 0.06 * s, 0.008, Color(0.95, 0.75, 0.1), 3)
	blob(b, Vector3(-0.18, 0.79, -0.1), Vector3(0.04, 0.045, 0.04), Color(0.5, 0.6, 0.22), 6, 4)

static func coneflower(b: Flora.Builder, stem_g: Color, leaf_g: Color, leaf_l: Color) -> void:
	rosette(b, 4, 0.7, 0.2, LANCE, leaf_g, leaf_l, 0.35, 0.4)
	tube(b, [Vector3.ZERO, Vector3(0.05, 0.7, 0.0), Vector3(-0.02, 1.4, 0.03), Vector3(0.0, 1.86, 0.0)], 0.04, 0.03, stem_g.darkened(0.15), stem_g)
	for k in 3:
		var a := float(k) * 2.4
		leaf(b, Vector3(0.0, 0.5 + 0.35 * float(k), 0.0), Vector3(cos(a), 0.4, sin(a)), 0.42 - 0.06 * float(k), 0.12, LANCE, 0.3, 0.1, leaf_g, leaf_l)
	var c := Vector3(0.0, 1.86, 0.0)
	var ray := func(u: float, x: float) -> Color:
		return Color(0.72, 0.22, 0.48).lerp(Color(0.9, 0.5, 0.7), u).darkened(0.1 * absf(x)).lerp(Color(0.55, 0.15, 0.3), (1.0 - smoothstep(0.0, 0.2, u)) * 0.6)
	# Drooping rays, the way a mature coneflower holds them.
	corolla(b, c, 13, 0.42, 0.1, STRAP, -0.25, 0.25, -0.05, Color.WHITE, Color.WHITE, 0.0, ray)
	# The cone: a tall dome covered in sharp orange-brown chaff.
	lathe(b, c, [[0.13, -0.02, Color(0.45, 0.2, 0.06)], [0.135, 0.05, Color(0.6, 0.28, 0.06)], [0.1, 0.14, Color(0.75, 0.38, 0.08)], [0.05, 0.19, Color(0.68, 0.34, 0.07)], [0.0, 0.2, Color(0.45, 0.25, 0.08)]], 16)
	for i in 30:
		var g := golden(i, 30, 0.12)
		var r := g.length() / 0.12
		var y := 0.2 * (1.0 - r * r * 0.85)
		spike(b, c + Vector3(g.x, y, g.y), Vector3(g.x * 4.0, 1.0, g.y * 4.0), 0.05, 0.012, Color(0.85, 0.42, 0.08), 3)

static func cattail(b: Flora.Builder) -> void:
	# Long strap leaves standing almost upright, arching slightly outward at the top.
	for k in 6:
		var a := float(k) * 2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var ln := 2.2 + 0.5 * hash1(float(k))
		leaf(b, Vector3(d.x * 0.04, 0.0, d.z * 0.04), (Vector3.UP * 4.0 + d).normalized(), ln, 0.12, STRAP, 0.18, 0.15, Color(0.24, 0.42, 0.16), Color(0.4, 0.58, 0.26), 0.25, 0.0, null, 8, 2)
	tube(b, [Vector3.ZERO, Vector3(0.0, 1.2, 0.0), Vector3(0.02, 2.4, 0.0)], 0.035, 0.022, Color(0.32, 0.46, 0.2), Color(0.42, 0.52, 0.26), 5, 6)
	# The velvety brown female spike, then a bare gap and the thin pale male spike above.
	var fuzz := func(a: float, t: float, c: Color) -> Color: return c.darkened(0.08 * hash1(a * 5.0 + t * 31.0))
	lathe(b, Vector3(0.02, 0.0, 0.0), [[0.03, 1.78, Color(0.3, 0.2, 0.1)], [0.095, 1.84, Color(0.38, 0.22, 0.1)], [0.11, 1.95, Color(0.44, 0.27, 0.12)], [0.11, 2.2, Color(0.42, 0.25, 0.11)], [0.1, 2.32, Color(0.38, 0.22, 0.1)], [0.03, 2.38, Color(0.3, 0.2, 0.1)]], 12, null, fuzz)
	lathe(b, Vector3(0.02, 0.0, 0.0), [[0.02, 2.46, Color(0.65, 0.55, 0.32)], [0.035, 2.5, Color(0.75, 0.65, 0.4)], [0.03, 2.72, Color(0.72, 0.62, 0.38)], [0.0, 2.78, Color(0.6, 0.5, 0.3)]], 8)

static func desert_marigold(b: Flora.Builder) -> void:
	var wool0 := Color(0.5, 0.56, 0.46)
	var wool1 := Color(0.7, 0.74, 0.64)
	rosette(b, 9, 0.5, 0.24, LOBED, wool0, wool1, 0.2, 0.25)
	var stems := [[Vector3(0.1, 0.0, 0.04), 1.25], [Vector3(-0.12, 0.0, 0.02), 0.95], [Vector3(0.0, 0.0, -0.12), 1.1]]
	for i in 3:
		var s: Vector3 = stems[i][0]
		var h: float = stems[i][1]
		var top := s + Vector3(s.x * 1.5, h, s.z * 1.5)
		tube(b, [s, s + Vector3(0.0, h * 0.5, 0.0), top], 0.02, 0.016, wool0, wool1, 4, 5)
		var ray := func(u: float, x: float) -> Color: return Color(0.97, 0.8, 0.08).lerp(Color(1.0, 0.9, 0.3), u).darkened(0.08 * absf(x))
		corolla(b, top, 10, 0.17, 0.07, STRAP, 0.1, 0.12, 0.1, Color.WHITE, Color.WHITE, float(i), ray, 0.0, 4, 2)
		corolla(b, top + Vector3(0, 0.012, 0), 10, 0.14, 0.065, STRAP, 0.25, 0.1, 0.1, Color.WHITE, Color.WHITE, float(i) + 0.3, ray, 0.0, 4, 2)
		lathe(b, top, [[0.055, 0.0, Color(0.85, 0.6, 0.05)], [0.045, 0.03, Color(0.95, 0.72, 0.1)], [0.0, 0.04, Color(0.85, 0.6, 0.05)]], 10)

static func desert_poppy(b: Flora.Builder) -> void:
	var green := Color(0.34, 0.48, 0.38)
	var pale := Color(0.49, 0.62, 0.5)
	for i in 6:
		var a := float(i) * 2.39996
		var direction := Vector3(cos(a), 0.22, sin(a))
		var tip := direction * 0.32 + Vector3.UP * 0.08
		tube(b, [Vector3.ZERO, tip], 0.012, 0.008, green, pale, 4, 4)
		for side in [-1, 0, 1]:
			var angle := a + float(side) * 0.55
			leaf(b, tip, Vector3(cos(angle), 0.18, sin(angle)), 0.28, 0.045, LANCE, 0.15, 0.05, green, pale)
	for i in 3:
		var a := float(i) * TAU / 3.0 + 0.5
		var base := Vector3(cos(a) * 0.08, 0.0, sin(a) * 0.08)
		var top := Vector3(cos(a) * 0.18, 0.85 + float(i) * 0.1, sin(a) * 0.18)
		tube(b, [base, base.lerp(top, 0.5), top], 0.018, 0.012, green, pale, 4, 5)
		var petals := func(u: float, x: float) -> Color:
			return Color(0.98, 0.52, 0.05).lerp(Color(1.0, 0.78, 0.17), u).darkened(0.06 * absf(x))
		corolla(b, top, 4, 0.28, 0.34, ROUND, 0.9, 0.08, 0.28, Color.WHITE, Color.WHITE, a, petals, 0.02, 6, 5)
		blob(b, top + Vector3.UP * 0.03, Vector3(0.035, 0.045, 0.035), Color(0.88, 0.65, 0.1), 6, 4)
		for k in 6:
			var sa := TAU * float(k) / 6.0
			spike(b, top + Vector3(cos(sa) * 0.03, 0.02, sin(sa) * 0.03), Vector3(cos(sa), 1.5, sin(sa)), 0.065, 0.007, Color(0.95, 0.73, 0.12), 3)

static func moss(b: Flora.Builder) -> void:
	# A cushion of countless tiny leafy shoots: a bumpy dome, dark in the hollows and bright on the tips.
	var bump := func(a: float, t: float) -> Vector2:
		var n := sin(a * 7.0 + t * 9.0) * 0.5 + sin(a * 13.0 - t * 17.0) * 0.3 + sin(a * 23.0 + t * 29.0) * 0.2
		return Vector2(1.0 + 0.05 * n, 0.03 * n * t)
	var paint := func(a: float, t: float, c: Color) -> Color:
		var n := sin(a * 7.0 + t * 9.0) * 0.5 + sin(a * 13.0 - t * 17.0) * 0.3 + sin(a * 23.0 + t * 29.0) * 0.2
		return c.lerp(Color(0.5, 0.65, 0.18), clampf(n * 0.5 + 0.2, 0.0, 0.6))
	lathe(b, Vector3.ZERO, [[0.72, -0.02, Color(0.1, 0.18, 0.06)], [0.7, 0.06, Color(0.16, 0.3, 0.08)], [0.6, 0.15, Color(0.22, 0.4, 0.1)], [0.42, 0.22, Color(0.28, 0.48, 0.12)], [0.2, 0.26, Color(0.3, 0.5, 0.13)], [0.0, 0.27, Color(0.3, 0.5, 0.13)]], 24, bump, paint)
	# Spore capsules on thin red-brown stalks, leaning every which way.
	for i in 16:
		var g := golden(i, 16, 0.55)
		var r := g.length() / 0.72
		var base := Vector3(g.x, 0.27 * (1.0 - r * r) + 0.01, g.y)
		var lean := Vector3(g.x * 0.5 + (hash1(float(i)) - 0.5) * 0.2, 1.0, g.y * 0.5 + (hash1(float(i) + 9.0) - 0.5) * 0.2).normalized()
		var h := 0.28 + 0.12 * hash1(float(i) * 3.0)
		var top := base + lean * h
		tube(b, [base, base + lean * h * 0.5 + Vector3(0.02, 0, 0), top], 0.008, 0.006, Color(0.5, 0.18, 0.08), Color(0.7, 0.3, 0.1), 3, 3)
		var tilt := Basis(Quaternion(Vector3.UP, (lean + Vector3(lean.x, 0, lean.z) * 2.0).normalized()))
		blob(b, top + tilt * Vector3(0, 0.03, 0), Vector3(0.02, 0.04, 0.02), Color(0.45, 0.32, 0.12), 5, 3, tilt)

static func saxifrage(b: Flora.Builder) -> void:
	# A tight mat of tiny overlapping leaf rosettes.
	var bump := func(a: float, t: float) -> Vector2: return Vector2(1.0 + 0.06 * sin(a * 11.0 + t * 13.0), 0.02 * sin(a * 17.0 - t * 11.0))
	lathe(b, Vector3.ZERO, [[0.5, -0.02, Color(0.14, 0.22, 0.12)], [0.48, 0.06, Color(0.24, 0.34, 0.2)], [0.38, 0.13, Color(0.3, 0.4, 0.26)], [0.2, 0.18, Color(0.34, 0.44, 0.28)], [0.0, 0.19, Color(0.34, 0.44, 0.28)]], 18, bump)
	var petal := func(u: float, x: float) -> Color: return Color(0.6, 0.2, 0.62).lerp(Color(0.82, 0.46, 0.86), u).darkened(0.1 * absf(x))
	for k in 13:
		var g := golden(k, 13, 0.4)
		var r := g.length() / 0.5
		var c := Vector3(g.x, 0.19 * (1.0 - r * r) + 0.04, g.y)
		corolla(b, c, 5, 0.075, 0.065, ROUND, 0.5, 0.03, 0.25, Color.WHITE, Color.WHITE, float(k), petal, 0.0, 3, 2)
		blob(b, c + Vector3(0, 0.012, 0), Vector3(0.012, 0.01, 0.012), Color(0.95, 0.8, 0.3), 4, 2)

# A mushroom stem: a tapered column from foot radius r0 to top radius r1, with an optional bulb.
static func stipe(b: Flora.Builder, pos: Vector3, h: float, r0: float, r1: float, c: Color, bulb: float = 1.0, paint: Variant = null, bend: Vector3 = Vector3.ZERO) -> void:
	var pts := [[r0 * bulb * 0.8, 0.0, c.darkened(0.15)], [r0 * bulb, h * 0.06, c.darkened(0.08)], [r0 * maxf(bulb * 0.8, 1.0), h * 0.16, c], [lerpf(r0, r1, 0.5), h * 0.5, c], [r1, h * 0.95, c.lightened(0.04)], [r1 * 0.9, h, c.lightened(0.04)]]
	if bend == Vector3.ZERO:
		lathe(b, pos, pts, 10, null, paint)
		return
	# A curved stem: the same profile swept along a gentle arc.
	var n := pts.size() - 1
	grid(b, n, 10, true, true,
		func(u: float, v: float) -> Vector3:
			var i := roundi(u * float(n))
			var p: Array = pts[i]
			var t := float(p[1]) / h
			var a := v * TAU
			return pos + bend * (t * t) + Vector3(cos(a) * float(p[0]), float(p[1]), sin(a) * float(p[0])),
		func(u: float, v: float) -> Color:
			var i := roundi(u * float(n))
			if paint is Callable:
				return (paint as Callable).call(v * TAU, u, pts[i][2])
			return pts[i][2])

# A mushroom cap over a stem top at `top`: radius r, height h, gill colour, cap colour. paint/bump as lathe.
static func cap(b: Flora.Builder, top: Vector3, r: float, h: float, gill: Color, c: Color, shape: float = 1.0, paint: Variant = null, bump: Variant = null, gills: bool = true) -> void:
	var g := func(a: float, t: float, col: Color) -> Color:
		if t < 0.36 and gills:
			return col.darkened(0.18 * absf(sin(a * 22.0)))
		if paint is Callable:
			return (paint as Callable).call(a, t, col)
		return col
	lathe(b, top, [
		[r * 0.14, -h * 0.02, gill], [r * 0.5, -h * 0.06, gill], [r * 0.88, -h * 0.12, gill],
		[r * 1.0, -h * 0.08, c.darkened(0.12)], [r * 1.0, h * 0.12, c.darkened(0.05)],
		[r * lerpf(0.97, 0.9, shape - 1.0), h * 0.42, c], [r * lerpf(0.8, 0.7, shape - 1.0), h * 0.72, c.lightened(0.05)],
		[r * 0.45, h * 0.94, c.lightened(0.08)], [0.0, h, c.lightened(0.1)],
	], 18, bump, g)

# The height of a cap's top (as a share of its height) at a distance d (0 to 1 of its radius) from the middle,
# following the profile cap() uses.
static func cap_height(d: float) -> float:
	var prof := [[0.0, 1.0], [0.45, 0.94], [0.8, 0.72], [0.97, 0.42], [1.0, 0.12]]
	for k in prof.size() - 1:
		var a: Array = prof[k]
		var c: Array = prof[k + 1]
		if d <= float(c[0]):
			return lerpf(float(a[1]), float(c[1]), (d - float(a[0])) / (float(c[0]) - float(a[0])))
	return 0.12

static func fly_agaric(b: Flora.Builder) -> void:
	# A mature fruit body with its cap opened out almost flat, and a younger one still domed beside it.
	# Real fly agarics are a deep, slightly glossy blood red that fades to orange at the rim, and the
	# "spots" are torn, fluffy cream patches of the veil, uneven in size and partly washed off by rain.
	var stem_c := Color(0.86, 0.83, 0.74)
	var soil := Color(0.32, 0.24, 0.17)
	var h := 0.95
	agaric_stem(b, Vector3.ZERO, h, 0.12, 0.085, 0.21, stem_c, soil, Vector3(0.04, 0.0, -0.03), 1.0)
	agaric_cap(b, Vector3(0.04, h, -0.03), 0.62, 0.27, 0.0, 0.07, 1.0, 46, 0.0)
	# The younger one: shorter, its cap still a deep dome crowded with veil patches.
	var yp := Vector3(0.56, 0.0, 0.3)
	agaric_stem(b, yp, 0.42, 0.09, 0.07, 0.15, stem_c, soil, Vector3(-0.03, 0.0, 0.02), 0.0)
	agaric_cap(b, yp + Vector3(-0.03, 0.42, 0.02), 0.27, 0.24, 0.85, 0.04, 2.3, 34, 0.35)

# A fly agaric stem on `foot`: height h, radius r0 low down to r1 under the cap, a bulb of radius bulb_r with
# broken rings of veil round it, earth on its foot, a slight lean, and a hanging skirt if skirt > 0.
static func agaric_stem(b: Flora.Builder, foot: Vector3, h: float, r0: float, r1: float, bulb_r: float, c: Color, soil: Color, lean: Vector3, skirt: float) -> void:
	var dirt := func(a: float, t: float, col: Color) -> Color:
		var fib := 0.06 * absf(sin(a * 13.0 + t * 3.0)) + 0.04 * sin(a * 29.0 - t * 5.0)   # fine lengthwise fibres
		var shag := 0.08 * smoothstep(0.3, 0.0, t) * absf(sin(t * 40.0 + a * 2.0))         # torn scales low down
		return col.darkened(fib + shag).lerp(soil, smoothstep(0.12, 0.0, t) * 0.75)
	# The bulb.
	lathe(b, foot, [[bulb_r * 0.7, -0.02, soil], [bulb_r, h * 0.06, c.darkened(0.2)], [bulb_r * 0.95, h * 0.14, c.darkened(0.08)], [r0 * 1.05, h * 0.24, c]], 14,
		func(a: float, t: float) -> Vector2: return Vector2(1.0 + 0.06 * sin(a * 3.0 + 1.0) + 0.04 * sin(a * 7.0), 0.0), dirt)
	stipe(b, foot + Vector3(0, h * 0.2, 0), h * 0.8, r0, r1, c, 1.0, dirt, lean)
	# Broken rings of the volva: torn cream crusts round the top of the bulb.
	for ring in 2:
		var y := h * (0.1 + 0.07 * float(ring))
		var rr := bulb_r * (0.98 - 0.12 * float(ring))
		for k in 7:
			if hash1(float(k) * 3.1 + float(ring) * 7.7 + foot.x * 13.0) < 0.3:
				continue   # gaps where the ring broke
			var a := (float(k) + hash1(float(k) * 1.7 + float(ring))) * TAU / 7.0
			var out := Vector3(cos(a), 0.0, sin(a))
			var bas := Basis(out.cross(Vector3.UP).normalized(), Vector3.UP, out)
			blob(b, foot + out * rr + Vector3(0, y, 0), Vector3(0.05 + 0.03 * hash1(float(k) + 0.3), 0.022, 0.018) * (h / 0.95 * 0.6 + 0.4),
				Color(0.84, 0.8, 0.68).darkened(0.1 * hash1(float(k) * 5.0)), 6, 3, bas)
	if skirt <= 0.0:
		return
	# The skirt: a thin ring hanging from high on the stem, its lower edge ragged and a little yellow.
	var top := foot + lean * 0.56   # where the curved stem has got to at skirt height
	lathe(b, top, [[r1 * 1.08, h * 0.84, c], [r1 * 1.6, h * 0.8, c], [r1 * 2.3, h * 0.71, c.darkened(0.04)], [r1 * 2.45, h * 0.64, Color(0.86, 0.8, 0.58)]], 18,
		func(a: float, t: float) -> Vector2: return Vector2(1.0 + (0.08 * sin(a * 5.0) + 0.05 * sin(a * 11.0 + 2.0)) * t, (0.025 * sin(a * 6.0 + 1.0) - 0.02 * absf(sin(a * 13.0))) * t),
		func(a: float, t: float, col: Color) -> Color: return col.darkened(0.08 * absf(sin(a * 31.0)) * t))

# A fly agaric cap over `top`: radius r, height ch. dome 0 is an opened, nearly flat cap; 1 a young deep dome.
# tilt leans it, seed varies its shape, warts is how many veil patches it can carry and fresh (0 to 1) makes
# them bigger and denser, as on a young cap the rain has not washed yet.
static func agaric_cap(b: Flora.Builder, top: Vector3, r: float, ch: float, dome: float, tilt: float, seed: float, warts: int, fresh: float) -> void:
	var tilt_a := seed * 2.3
	var wob := func(a: float) -> float:
		return 1.0 + 0.045 * sin(a * 2.0 + seed) + 0.03 * sin(a * 3.0 + seed * 2.0) + 0.015 * sin(a * 7.0 + seed * 3.0)
	var hgt := func(d: float) -> float:   # top of the cap at a share d of its radius
		return lerpf(cap_height(d), 0.1 + 0.9 * sqrt(maxf(0.0, 1.0 - d * d)), dome)
	var surf := func(d: float, a: float) -> Vector3:
		var w: float = wob.call(a)
		return top + Vector3(cos(a) * d * r * w, ch * float(hgt.call(d)) + tilt * r * d * cos(a - tilt_a), sin(a) * d * r * w)
	# Colours: dark blood red in the middle, scarlet across, washed orange at the rim, with soft blotches.
	var centre_c := Color(0.34, 0.05, 0.035)
	var mid_c := Color(0.5, 0.08, 0.045)
	var rim_c := Color(0.6, 0.2, 0.07)
	var gill_c := Color(0.9, 0.87, 0.76)
	var NU := 26
	var NV := 56
	grid(b, NU, NV, true, true,
		func(u: float, v: float) -> Vector3:
			var a := v * TAU
			var w: float = wob.call(a)
			if u < 0.38:   # the underside, from the stem out to the rim
				var k := u / 0.38
				var d := lerpf(0.15, 0.96, k)
				return top + Vector3(cos(a) * d * r * w, -ch * (0.03 + 0.12 * k * k) + tilt * r * d * cos(a - tilt_a), sin(a) * d * r * w)
			if u < 0.46:   # rolling over the rim
				var k := (u - 0.38) / 0.08
				var d := 0.96 + 0.04 * sin(k * PI)
				var y := lerpf(-ch * 0.15, ch * float(hgt.call(1.0)), k)
				return top + Vector3(cos(a) * d * r * w, y + tilt * r * d * cos(a - tilt_a), sin(a) * d * r * w)
			var d := 1.0 - (u - 0.46) / 0.54
			return surf.call(d, a),
		func(u: float, v: float) -> Color:
			var a := v * TAU
			if u < 0.38:
				var k := u / 0.38
				# Crowded free gills: thin pale plates with darker gaps, shaded deeper toward the stem.
				return gill_c.darkened(0.1 * absf(sin(a * float(NV) * 0.25)) + 0.14 * (1.0 - k))
			var d := 1.0 if u < 0.46 else 1.0 - (u - 0.46) / 0.54
			var c := centre_c.lerp(mid_c, smoothstep(0.0, 0.55, d)).lerp(rim_c, smoothstep(0.78, 1.0, d) * (0.55 - 0.3 * dome))
			var blot := sin(a * 3.0 + d * 6.0 + seed) * 0.5 + sin(a * 5.0 - d * 9.0 + seed * 2.0) * 0.35 + (hash1(a * 3.7 + d * 11.0 + seed) - 0.5) * 0.3
			c = c.darkened(0.07 * blot) if blot > 0.0 else c.lightened(-0.05 * blot)
			# Faint grooves at the rim of an opened cap.
			c = c.darkened(0.08 * absf(sin(a * float(NV) * 0.25)) * smoothstep(0.84, 1.0, d) * (1.0 - dome))
			return c)
	# The veil patches: flat, torn, fluffy crusts, crowded toward the middle and thinning out toward the rim.
	for i in warts:
		var hd := hash1(float(i) * 1.37 + seed * 5.1)
		var d := sqrt(hd) * lerpf(0.9, 0.94, dome)
		if hash1(float(i) * 9.13 + seed) < d * d * (0.45 - 0.3 * fresh):
			continue   # washed off by rain, more often near the rim
		var a := hash1(float(i) * 4.71 + seed * 2.9) * TAU
		var p: Vector3 = surf.call(d, a)
		var e := 0.03
		var px: Vector3 = surf.call(minf(d + e, 1.0), a) - surf.call(maxf(d - e, 0.0), a)
		var pz: Vector3 = surf.call(d, a + e) - surf.call(d, a - e)
		var n := pz.cross(px).normalized()
		if n.y < 0.0:
			n = -n
		var side := px.normalized()
		var fwd := n.cross(side).normalized()
		side = fwd.cross(n).normalized()
		var spin := Basis(n, hash1(float(i) * 2.2) * TAU)
		var size := (0.016 + 0.05 * pow(hash1(float(i) * 6.6 + seed), 1.6)) * (1.15 - 0.45 * d) * (r / 0.62 * 0.55 + 0.45) * (1.0 + 0.5 * fresh)
		var squash := 0.55 + 0.45 * hash1(float(i) * 8.8)
		var col := Color(0.88, 0.85, 0.74).lerp(Color(0.84, 0.76, 0.56), hash1(float(i) * 3.3 + seed) * 0.6).darkened(0.08 * hash1(float(i) * 7.4))
		var bas := spin * Basis(side, n, fwd)
		var thick := size * (0.32 + 0.25 * fresh)
		blob(b, p - n * size * 0.12, Vector3(size, thick, size * squash), col, 7, 3, bas)
		# Most patches are torn: a smaller lobe off one side breaks up the round outline.
		if hash1(float(i) * 5.5 + seed) < 0.7:
			var off := bas.x * size * (0.55 + 0.3 * hash1(float(i) * 1.9)) + bas.z * size * 0.3 * (hash1(float(i) * 2.8) - 0.5)
			blob(b, p + off - n * size * 0.14, Vector3(size * 0.55, thick * 0.8, size * 0.45), col.darkened(0.04), 6, 3, bas)

static func porcini(b: Flora.Builder) -> void:
	var stem := Color(0.86, 0.8, 0.62)
	# A fat club stem covered in a fine pale net.
	var net := func(a: float, t: float, c: Color) -> Color:
		var m := absf(sin(a * 9.0 + t * 6.0)) * absf(sin(a * 9.0 - t * 6.0 + 1.0))
		return c.lerp(Color(0.97, 0.94, 0.85), smoothstep(0.0, 0.08, 0.08 - m) * smoothstep(0.2, 0.6, t))
	lathe(b, Vector3.ZERO, [[0.16, 0.0, stem.darkened(0.2)], [0.25, 0.1, stem.darkened(0.08)], [0.26, 0.22, stem], [0.21, 0.42, stem], [0.16, 0.62, stem.lightened(0.05)], [0.14, 0.7, stem.lightened(0.05)]], 14, null, net)
	var cap_c := Color(0.48, 0.28, 0.13)
	var bun := func(a: float, t: float, c: Color) -> Color:
		if t < 0.36:
			return Color(0.9, 0.85, 0.55).darkened(0.1 * hash1(a * 13.0 + t * 7.0))   # a sponge of pores, not gills
		if t < 0.46:
			return c.lerp(Color(0.85, 0.8, 0.65), 0.5)   # the thin pale rim
		return c.darkened(0.06 * sin(a * 3.0 + t * 5.0))
	cap(b, Vector3(0, 0.68, 0), 0.52, 0.34, Color(0.9, 0.85, 0.55), cap_c, 1.0, bun, null, false)
	# A smaller young one leaning against it.
	lathe(b, Vector3(-0.38, 0.0, 0.2), [[0.08, 0.0, stem.darkened(0.2)], [0.13, 0.08, stem], [0.12, 0.25, stem], [0.08, 0.35, stem]], 10, null, net)
	cap(b, Vector3(-0.38, 0.34, 0.2), 0.24, 0.2, Color(0.9, 0.86, 0.6), cap_c.lightened(0.05), 1.0, bun, null, false)

static func parasol(b: Flora.Builder) -> void:
	var base := Color(0.92, 0.88, 0.78)
	var snake := func(a: float, t: float, c: Color) -> Color:
		var band := absf(sin(t * 38.0 + sin(a * 2.0) * 0.8))
		return c.lerp(Color(0.5, 0.38, 0.26), smoothstep(0.55, 0.9, band) * smoothstep(0.05, 0.2, t) * (1.0 - smoothstep(0.8, 0.95, t)) * 0.75)
	lathe(b, Vector3.ZERO, [[0.1, 0.0, base.darkened(0.2)], [0.13, 0.06, base], [0.07, 0.25, base], [0.055, 1.0, base], [0.05, 1.7, base.lightened(0.05)]], 9, null, snake)
	# The thick double ring, loose on the stem.
	lathe(b, Vector3.ZERO, [[0.05, 1.32, base], [0.1, 1.33, base], [0.11, 1.3, base.darkened(0.1)], [0.1, 1.27, base], [0.05, 1.26, base]], 12)
	var top := Vector3(0, 1.7, 0)
	var r := 0.68
	var scales := func(a: float, t: float, c: Color) -> Color:
		if t > 0.86:
			return Color(0.42, 0.3, 0.2)   # the dark centre bump
		var ring := absf(sin(t * 26.0))
		var patch := smoothstep(0.5, 0.95, ring * (0.6 + 0.4 * absf(sin(a * 11.0 + t * 7.0))))
		return c.lerp(Color(0.55, 0.42, 0.3), patch * 0.8)
	cap(b, top, r, 0.25, Color(0.96, 0.94, 0.88), Color(0.9, 0.84, 0.72), 1.0, scales,
		func(a: float, t: float) -> Vector2: return Vector2(1.0 + (0.03 * sin(a * 9.0) if t > 0.3 and t < 0.6 else 0.0), (0.05 if t > 0.85 else 0.0)))

static func honey_fungus(b: Flora.Builder) -> void:
	var stem := Color(0.85, 0.74, 0.55)
	var honey := Color(0.78, 0.55, 0.22)
	var data := [[0.0, 0.0, 0.95, 0.3, 0.0], [0.14, 0.08, 0.8, 0.26, 0.7], [-0.12, 0.1, 0.7, 0.24, 2.2], [0.04, -0.15, 0.75, 0.25, 4.0], [0.2, -0.1, 0.55, 0.2, 5.4], [-0.18, -0.08, 0.5, 0.18, 3.1]]
	var dark_centre := func(a: float, t: float, c: Color) -> Color:
		return c.lerp(Color(0.45, 0.28, 0.12), smoothstep(0.7, 1.0, t) * 0.8).darkened(0.08 * absf(sin(a * 17.0 + t * 23.0)) * smoothstep(0.5, 0.8, t))
	for d: Array in data:
		var foot := Vector3(float(d[0]), 0.0, float(d[1]))
		var h := float(d[2])
		var cr := float(d[3])
		var out := Vector3(cos(float(d[4])), 0.0, sin(float(d[4]))) * (0.12 + 0.3 * absf(float(d[0]) + float(d[1])))
		stipe(b, foot, h, 0.06, 0.045, stem.darkened(0.1), 1.0, null, out)
		var top := foot + out + Vector3(0, h, 0)
		lathe(b, top, [[0.045, -0.12, Color(0.95, 0.9, 0.72)], [0.08, -0.14, Color(0.95, 0.88, 0.65)]], 10)
		cap(b, top, cr, cr * 0.55, Color(0.92, 0.85, 0.66), honey, 1.0, dark_centre)

static func chanterelle(b: Flora.Builder) -> void:
	var gold := Color(0.96, 0.66, 0.16)
	for p in [[Vector3.ZERO, 1.0, 0.0], [Vector3(0.42, 0.0, 0.18), 0.72, 1.7], [Vector3(-0.3, 0.0, 0.3), 0.58, 3.6]]:
		var s: float = p[1]
		var ph: float = p[2]
		var wavy := func(a: float, t: float) -> Vector2:
			var lobe := sin(a * 5.0 + ph) * 0.6 + sin(a * 3.0 + ph * 2.0) * 0.4
			return Vector2(1.0 + 0.12 * lobe * smoothstep(0.4, 0.7, t), 0.06 * s * lobe * smoothstep(0.45, 0.75, t))
		var ridges := func(a: float, t: float, c: Color) -> Color:
			if t < 0.55:
				return c.darkened(0.15 * absf(sin(a * 18.0)) * smoothstep(0.15, 0.5, t))   # false gills running down the stem
			return c
		lathe(b, p[0], [
			[0.1 * s, 0.0, gold.darkened(0.3)], [0.09 * s, 0.2 * s, gold.darkened(0.15)], [0.14 * s, 0.4 * s, gold.darkened(0.05)],
			[0.27 * s, 0.56 * s, gold], [0.36 * s, 0.62 * s, gold.lightened(0.08)], [0.34 * s, 0.66 * s, gold.lightened(0.12)],
			[0.24 * s, 0.63 * s, gold.lightened(0.05)], [0.1 * s, 0.55 * s, gold.darkened(0.08)], [0.0, 0.52 * s, gold.darkened(0.15)],
		], 18, wavy, ridges)

static func bonnets(b: Flora.Builder) -> void:
	# A tuft of small bonnet mushrooms (like Mycena) with bell caps on long thin stems. The material glows.
	var stem := Color(0.55, 0.85, 0.82)
	var capc := Color(0.3, 0.92, 0.8)
	for i in 7:
		var a := float(i) * 2.39996
		var d := 0.06 + 0.18 * hash1(float(i))
		var foot := Vector3(cos(a) * d, 0.0, sin(a) * d)
		var h := 0.45 + 0.4 * hash1(float(i) + 3.0)
		var lean := Vector3(cos(a), 0.0, sin(a)) * (0.08 + 0.12 * d)
		stipe(b, foot, h, 0.028, 0.02, stem, 1.0, null, lean)
		var top := foot + lean + Vector3(0, h, 0)
		var cr := 0.11 + 0.08 * hash1(float(i) + 7.0)
		var striate := func(aa: float, t: float, c: Color) -> Color: return c.darkened(0.15 * absf(sin(aa * 10.0)) * smoothstep(0.4, 0.8, t))
		lathe(b, top, [[0.02, 0.0, capc.darkened(0.2)], [cr * 0.8, -0.03, capc.darkened(0.15)], [cr, -0.02, capc], [cr * 0.9, cr * 0.5, capc], [cr * 0.6, cr * 1.0, capc.lightened(0.1)], [cr * 0.25, cr * 1.25, capc.lightened(0.15)], [0.0, cr * 1.3, capc.lightened(0.2)]], 12, null, striate)

static func fern(b: Flora.Builder) -> void:
	var dark := Color(0.12, 0.3, 0.1)
	var light := Color(0.3, 0.52, 0.2)
	for i in 6:
		var a := float(i) * TAU / 6.0 + 0.3
		var d := Vector3(cos(a), 0.0, sin(a))
		var ln := 1.15 + 0.2 * hash1(float(i))
		var rise := 0.95
		var droop := 0.75
		var path := []
		for k in 5:
			var u := float(k) / 4.0
			path.append(d * ln * u + Vector3(0, rise * ln * u - droop * ln * u * u, 0) + Vector3(0, 0.03, 0))
		tube(b, path, 0.014, 0.005, Color(0.3, 0.4, 0.18), Color(0.35, 0.5, 0.2), 3, 6)
		var side := Vector3.UP.cross(d).normalized()
		var pairs := 8
		for k in pairs:
			var u := 0.16 + 0.8 * float(k) / float(pairs)
			var p := d * ln * u + Vector3(0, rise * ln * u - droop * ln * u * u + 0.03, 0)
			var pl := ln * 0.32 * sin(PI * clampf(u * 0.95 + 0.05, 0.0, 1.0)) * (1.0 - 0.3 * u)
			for sgn in [-1.0, 1.0]:
				var ld := (d * 0.45 + side * float(sgn) + Vector3(0, 0.15 - 0.5 * u, 0)).normalized()
				leaf(b, p, ld, pl, pl * 0.38, SERRATE, 0.25, 0.08, dark.lerp(light, u * 0.5), light, 0.12, 0.0, null, 4, 2)
	# Fiddleheads: young fronds still rolled up in a tight spiral.
	for f in 2:
		var base := Vector3(0.05 * (1.0 - 2.0 * float(f)), 0.0, 0.04)
		var pts := [base, base + Vector3(0.0, 0.25, 0.0), base + Vector3(0.0, 0.45, 0.02)]
		for k in 7:
			var t := float(k) / 6.0
			var ang := t * TAU * 1.3
			var rr := 0.07 * (1.0 - t * 0.75)
			pts.append(base + Vector3(sin(ang) * rr * 0.4, 0.48 + sin(ang) * rr, 0.02 + (1.0 - cos(ang)) * rr))
		tube(b, pts, 0.022, 0.01, Color(0.3, 0.45, 0.18), Color(0.42, 0.58, 0.25), 4, 12)

static func clover(b: Flora.Builder) -> void:
	var chevron := func(u: float, x: float) -> Color:
		var c := Color(0.18, 0.42, 0.14).lerp(Color(0.28, 0.52, 0.2), u)
		var band := 1.0 - smoothstep(0.0, 0.1, absf(u - 0.45 - absf(x) * 0.15))
		return c.lerp(Color(0.7, 0.78, 0.6), band * 0.6 * (1.0 - absf(x) * 0.6))
	for i in 7:
		var a := float(i) * 2.39996
		var dist := 0.12 + 0.3 * hash1(float(i))
		var h := 0.2 + 0.2 * hash1(float(i) + 4.0)
		var top := Vector3(cos(a) * dist, h, sin(a) * dist)
		tube(b, [Vector3(cos(a) * dist * 0.6, 0.0, sin(a) * dist * 0.6), top], 0.01, 0.008, Color(0.32, 0.5, 0.22), Color(0.32, 0.5, 0.22), 3, 2)
		for l in 3:
			var la := a + TAU * float(l) / 3.0
			leaf(b, top, Vector3(cos(la), 0.12, sin(la)), 0.15, 0.15, HEART, 0.1, 0.15, Color.WHITE, Color.WHITE, 0.08, 0.0, chevron, 4, 3)
	# Round heads made of many tiny drooping florets.
	for i in 3:
		var a := float(i) * 2.1 + 0.4
		var foot := Vector3(cos(a) * 0.25, 0.0, sin(a) * 0.25)
		var top := foot + Vector3(0.02, 0.5 + 0.06 * float(i), 0.0)
		tube(b, [foot, top], 0.011, 0.009, Color(0.32, 0.5, 0.22), Color(0.38, 0.55, 0.26), 3, 2)
		var hc := Color(0.97, 0.95, 0.92) if i != 1 else Color(0.92, 0.7, 0.8)
		blob(b, top + Vector3(0, 0.04, 0), Vector3(0.045, 0.04, 0.045), hc.darkened(0.15), 6, 4)
		for k in 14:
			var g := golden(k, 14, 1.0)
			var dir := Vector3(g.x, 1.0 - g.length() * 1.3, g.y).normalized()
			var col := hc.darkened(0.25) if dir.y < -0.1 else hc   # the oldest florets droop and brown underneath
			spike(b, top + Vector3(0, 0.04, 0) + dir * 0.03, dir, 0.065, 0.016, col, 3)

static func dandelion(b: Flora.Builder, stem_g: Color, leaf_g: Color, leaf_l: Color) -> void:
	rosette(b, 7, 0.7, 0.2, TOOTHED, leaf_g, leaf_l, 0.15, 0.2, 0.4)
	var hollow := Color(0.45, 0.5, 0.3)
	# A yellow flower head on a short stalk.
	tube(b, [Vector3(0.03, 0.0, 0.0), Vector3(0.1, 0.4, 0.03), Vector3(0.15, 0.85, 0.06)], 0.022, 0.02, hollow, hollow.lightened(0.1), 5, 5)
	var fc := Vector3(0.15, 0.86, 0.06)
	var yel := func(u: float, x: float) -> Color: return Color(0.98, 0.78, 0.05).lerp(Color(1.0, 0.88, 0.2), u).darkened(0.08 * absf(x))
	lathe(b, fc + Vector3(0, -0.06, 0), [[0.02, 0.0, Color(0.3, 0.45, 0.2)], [0.07, 0.04, Color(0.32, 0.48, 0.22)], [0.08, 0.07, Color(0.35, 0.5, 0.22)]], 8)
	corolla(b, fc, 14, 0.15, 0.04, STRAP, 0.05, 0.08, 0.05, Color.WHITE, Color.WHITE, 0.0, yel, 0.0, 3, 2)
	corolla(b, fc + Vector3(0, 0.01, 0), 12, 0.11, 0.04, STRAP, 0.35, 0.05, 0.05, Color.WHITE, Color.WHITE, 0.25, yel, 0.0, 3, 2)
	corolla(b, fc + Vector3(0, 0.02, 0), 9, 0.06, 0.035, STRAP, 0.9, 0.0, 0.05, Color.WHITE, Color.WHITE, 0.5, yel, 0.0, 3, 2)
	# The seed clock: a ball of seeds, each a thin beak topped with a tiny parachute.
	tube(b, [Vector3(-0.03, 0.0, 0.0), Vector3(-0.06, 0.7, -0.02), Vector3(-0.05, 1.42, -0.02)], 0.022, 0.018, hollow, hollow.lightened(0.15), 5, 5)
	var pc := Vector3(-0.05, 1.45, -0.02)
	blob(b, pc, Vector3(0.04, 0.035, 0.04), Color(0.55, 0.45, 0.3), 6, 3)
	var n := 34
	for k in n:
		var yy := 1.0 - 2.0 * (float(k) + 0.5) / float(n)
		if yy < -0.55:
			continue   # the underside is where seeds have already blown away
		var rr := sqrt(1.0 - yy * yy)
		var dir := Vector3(cos(2.39996 * float(k)) * rr, yy, sin(2.39996 * float(k)) * rr)
		var tip := pc + dir * 0.24
		spike(b, tip, -dir, 0.2, 0.004, Color(0.85, 0.85, 0.78), 3)
		parachute(b, tip, dir, 0.05)

# A pappus: a little star of fine white hairs.
static func parachute(b: Flora.Builder, at: Vector3, dir: Vector3, r: float) -> void:
	var s := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := dir.cross(s)
	var first := b.verts.size()
	var c := Look.mute(Color(0.98, 0.98, 0.96), MUTE)
	b.verts.append(at)
	b.norms.append(dir)
	b.cols.append(c)
	b.uvs.append(Vector2.ZERO)
	b.uv2s.append(Vector2(0.0, 1.0))
	for k in 10:   # fine hairs: each a thin sliver from the middle out
		for e in [-0.09, 0.09]:
			var a := TAU * float(k) / 10.0 + float(e)
			b.verts.append(at + (s * cos(a) + w * sin(a)) * r + dir * r * 0.4)
			b.norms.append(dir)
			b.cols.append(c)
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, 1.0))
	for k in 10:
		b.idx.append_array([first, first + 1 + k * 2, first + 2 + k * 2])

static func litter(b: Flora.Builder) -> void:
	var tones := [Color(0.85, 0.5, 0.16), Color(0.7, 0.4, 0.16), Color(0.9, 0.7, 0.25), Color(0.78, 0.3, 0.12), Color(0.62, 0.48, 0.24), Color(0.58, 0.38, 0.18)]
	var shapes := [LOBED, OVATE, LOBED, SERRATE, OVATE, LOBED, LANCE]
	for i in 7:
		var a := float(i) * 2.1
		var rr := 0.1 + 0.5 * hash1(float(i) * 1.7)
		var origin := Vector3(cos(a) * rr, 0.02 + 0.012 * float(i), sin(a) * rr)
		var yaw := a * 1.7 + float(i)
		var c: Color = tones[i % tones.size()]
		var dried := func(u: float, x: float) -> Color:
			var spot := smoothstep(0.75, 0.95, hash1(floor(u * 6.0) * 3.0 + floor(x * 3.0)))
			var rib := 1.0 - smoothstep(0.0, 0.1, absf(x))
			var vein := (1.0 - smoothstep(0.0, 0.14, absf(fposmod(u * 6.0 - absf(x) * 1.1, 1.0) - 0.5))) * 0.5
			return c.lerp(c.darkened(0.35), smoothstep(0.6, 1.0, absf(x)) * 0.5).lerp(c.lightened(0.25), clampf(rib + vein * 0.5, 0.0, 1.0)).lerp(Color(0.25, 0.15, 0.08), spot * 0.5)
		var ln := 0.5 + 0.2 * hash1(float(i) + 2.0)
		var start := origin - Vector3(cos(yaw), 0.0, sin(yaw)) * ln * 0.5
		leaf(b, start, Vector3(cos(yaw), 0.0, sin(yaw)), ln, ln * 0.6, shapes[i], -0.03, 0.1 * (0.4 + hash1(float(i))), Color.WHITE, Color.WHITE, 0.08, 0.0, dried, 6, 4)
		tube(b, [start, start - Vector3(cos(yaw), -0.01, sin(yaw)) * 0.1], 0.008, 0.005, c.darkened(0.3), c.darkened(0.3), 3, 1)

static func twigs(b: Flora.Builder) -> void:
	var barks := [Color(0.42, 0.32, 0.22), Color(0.36, 0.28, 0.2), Color(0.5, 0.42, 0.34)]
	for i in 3:
		var a := float(i) * 2.2 + 0.3
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3.UP.cross(d)
		var c: Color = barks[i]
		var start := -d * 0.6 + side * (float(i) - 1.0) * 0.2 + Vector3(0, 0.03, 0)
		var mid := start + d * 0.6 + side * 0.06 + Vector3(0, 0.03, 0)
		var end := start + d * 1.25 - side * 0.04 + Vector3(0, 0.02, 0)
		tube(b, [start, mid, end], 0.03, 0.012, c.darkened(0.1), c, 5, 6)
		var fork := mid + side * 0.3 * (1.0 if i % 2 == 0 else -1.0) + d * 0.25 + Vector3(0, 0.04, 0)
		tube(b, [mid, (mid + fork) * 0.5 + Vector3(0, 0.02, 0), fork], 0.016, 0.008, c, c.lightened(0.05), 4, 4)
		blob(b, end, Vector3(0.018, 0.018, 0.03), Color(0.35, 0.22, 0.12), 5, 3, Basis(Quaternion(Vector3.BACK, d)))
		blob(b, fork, Vector3(0.014, 0.014, 0.025), Color(0.35, 0.22, 0.12), 5, 3)
		for k in 3:   # crusts of pale green lichen
			var p := start.lerp(end, 0.2 + 0.3 * float(k)) + Vector3(0, 0.025, 0)
			blob(b, p, Vector3(0.035, 0.012, 0.03), Color(0.62, 0.7, 0.5), 5, 2)

static func acorn(b: Flora.Builder) -> void:
	var nut := Color(0.72, 0.5, 0.22)
	var stripes := func(a: float, t: float, c: Color) -> Color:
		return c.darkened(0.12 * smoothstep(0.6, 1.0, absf(sin(a * 6.0)))).lerp(Color(0.75, 0.6, 0.3), smoothstep(0.85, 1.0, 1.0 - t) * 0.3)
	# Built standing up, then tipped over onto its side.
	var pos := Vector3.ZERO
	var first := b.verts.size()
	lathe(b, pos, [[0.0, 0.0, nut.darkened(0.3)], [0.008, 0.0, nut.darkened(0.3)], [0.014, 0.04, nut.darkened(0.15)], [0.1, 0.16, nut], [0.155, 0.32, nut.lightened(0.05)], [0.165, 0.46, nut], [0.16, 0.54, nut.darkened(0.05)]], 14, null, stripes)
	# The scaly cup and its short stalk.
	var scaly := func(a: float, t: float) -> Vector2: return Vector2(1.0 + 0.1 * absf(sin(a * 8.0 + t * 12.0)) * absf(sin(t * 18.0)), 0.0)
	var cup_c := Color(0.58, 0.48, 0.34)
	var shade := func(a: float, t: float, c: Color) -> Color: return c.darkened(0.35 * absf(sin(t * 18.0)) * absf(sin(a * 8.0 + t * 12.0)))
	lathe(b, pos, [[0.16, 0.44, cup_c.lightened(0.1)], [0.185, 0.48, cup_c], [0.18, 0.56, cup_c], [0.12, 0.62, cup_c.darkened(0.1)], [0.03, 0.65, cup_c.darkened(0.2)]], 14, scaly, shade)
	tube(b, [Vector3(0, 0.63, 0), Vector3(0.01, 0.7, 0.0), Vector3(0.03, 0.74, 0.0)], 0.022, 0.016, cup_c.darkened(0.25), cup_c.darkened(0.25), 4, 2)
	lay_down(b, first, b.verts.size(), Basis(Vector3(0, 0, 1), PI * 0.5 - 0.12), Vector3(0.3, 0.16, 0.0))
	# A loose cup lying upside down beside it.
	lathe(b, Vector3(0.35, 0.0, 0.18), [[0.04, 0.0, cup_c.darkened(0.2)], [0.14, 0.04, cup_c.darkened(0.1)], [0.19, 0.12, cup_c], [0.18, 0.16, cup_c.lightened(0.1)], [0.14, 0.13, Color(0.62, 0.52, 0.38)], [0.0, 0.07, Color(0.55, 0.45, 0.32)]], 12, scaly, shade)

# Turns part of the mesh (vertices from..to) by `basis` and moves it by `offset`.
static func lay_down(b: Flora.Builder, from: int, to: int, basis: Basis, offset: Vector3) -> void:
	for i in range(from, to):
		b.verts[i] = basis * b.verts[i] + offset
		b.norms[i] = (basis * b.norms[i]).normalized()

static func tussock(b: Flora.Builder) -> void:
	var straw := Color(0.72, 0.68, 0.45)
	var frost := func(u: float, x: float) -> Color:
		var c := Color(0.42, 0.45, 0.28).lerp(straw, smoothstep(0.0, 0.5, u))
		return c.lerp(Color(0.95, 0.97, 1.0), smoothstep(0.75, 1.0, u) * 0.7).darkened(0.1 * absf(x))
	for i in 26:
		var a := float(i) * 2.39996
		var rr := 0.04 + 0.12 * hash1(float(i))
		var lean := 0.25 + 0.45 * hash1(float(i) + 5.0)
		var d := Vector3(cos(a) * lean, 1.0, sin(a) * lean).normalized()
		leaf(b, Vector3(cos(a) * rr, 0.0, sin(a) * rr), d, 1.0 + 0.4 * hash1(float(i) + 1.0), 0.05, STRAP, 0.3 + 0.4 * lean, 0.3, Color.WHITE, Color.WHITE, 0.2, 0.0, frost, 6, 2)
	# Feathery seed heads on stiff stalks.
	for k in 4:
		var a := float(k) * 1.7 + 0.5
		var top := Vector3(cos(a) * 0.25, 1.55 + 0.15 * hash1(float(k)), sin(a) * 0.25)
		tube(b, [Vector3(cos(a) * 0.04, 0.0, sin(a) * 0.04), top * Vector3(0.5, 0.55, 0.5), top], 0.01, 0.006, straw.darkened(0.1), straw, 3, 4)
		for j in 6:
			var t := float(j) / 5.0
			var p := top + Vector3(0, -0.25 * t, 0)
			var ja := a + float(j) * 2.3
			spike(b, p, Vector3(cos(ja) * 0.6, 1.0, sin(ja) * 0.6), 0.12 - 0.04 * t, 0.02, Color(0.82, 0.78, 0.6), 3)
