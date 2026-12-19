class_name MoreTrees
extends RefCounted

# The trees that give each woodland its own look (world_content/woodlands.gd decides where each grows).
# Built exactly like the trees in trees.gd and oak_tree.gd: the wood is one merged mesh with the bark
# shader, and the leaves are camera-facing cards (foliage_cards.gd), each painted with a cluster of
# leaves, needles, strands, blossoms, spikes or fronds. Two or three draw calls per tree, built a few
# times per kind and shared (Trees.place).
#
#   birch       slim white trunks with black marks, often two or three together, airy yellow-green crowns
#   maple       a round crown in autumn red, orange or gold
#   redwood     a giant: a huge flared cinnamon trunk, bare for half its height, a narrow dark spire
#   cypress     bald cypress: a flared, buttressed base, "knees" round its foot, a flat feathery crown
#               and grey Spanish moss hanging from the branches
#   mangrove    a dense dark crown held up on a ring of arching stilt roots
#   baobab      a fat bottle trunk with stubby, root-like branches and a thin scatter of leaves
#   marula      a broad round crown, with yellow fruit lying in the grass under it
#   joshua      forked, shaggy arms each ending in a spiky rosette
#   palm        a date palm: a tall, ringed, slightly curved trunk, a head of drooping fronds and dates
#   larch       a conifer with soft golden needles and upturned branches
#   bristlecone short, gnarled and leaning, its needles all on the side away from the wind
#   snow_fir    a fir so loaded with snow that it is nearly white
#   dwarf_birch knee-high scrub in red, orange and green (you walk through it)
#   cherry      a low, spreading tree covered in pink blossom
#   hawthorn    a small, dense hedge tree, dark green flecked with white flowers (planted in rows)
#   poplar      a tall, narrow column (a Lombardy poplar), standing over the hedgerows

const KINDS := ["birch", "maple", "redwood", "cypress", "mangrove", "baobab", "marula", "joshua", "palm",
	"larch", "bristlecone", "snow_fir", "dwarf_birch", "cherry", "hawthorn", "poplar"]

static func make(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	match kind:
		"birch": return birch(rng)
		"maple": return maple(rng)
		"maple_red": return maple(rng, 0)   # always scarlet: the lone tree in a meadow (woodlands.gd)
		"redwood": return redwood(rng)
		"cypress": return cypress(rng)
		"mangrove": return mangrove(rng)
		"baobab": return baobab(rng)
		"marula": return marula(rng)
		"joshua": return joshua(rng)
		"palm": return palm(rng)
		"larch": return larch(rng)
		"bristlecone": return bristlecone(rng)
		"snow_fir": return snow_fir(rng)
		"dwarf_birch": return dwarf_birch(rng)
		"cherry": return cherry(rng)
		"hawthorn": return hawthorn(rng)
		_: return poplar(rng)

# ---------- Shared pieces ----------

static func rod(b: Flora.Builder, a: Vector3, to: Vector3, r0: float, r1: float, color: Color, seg: int = 6) -> void:
	OakTree.limb(b, a, to, r0, r1, color, seg)

static func shade(c: Color, k: float) -> Color:
	return Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0))

# Bright colours (autumn reds, blossom pinks, gold, fruit) are given as you would pick them on screen and
# converted here, so they come out as vivid as the existing greens rather than washed-out pastels.
static func lin(c: Color) -> Color:
	return c.srgb_to_linear()

# For those bright colours: toned down a little in screen colour, then converted. (Builder.add_card would
# also mute them, but it does so after the conversion, which turns red into pink.)
static func vivid(c: Color) -> Color:
	return lin(Look.mute(c, 0.35))

# A card like Builder.add_card, but with the colour used exactly as given.
static func raw_card(lb: Flora.Builder, centre: Vector3, card_size: float, color: Color, normal: Vector3) -> void:
	lb.has_cards = true
	var base := lb.verts.size()
	var corners := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k in 4:
		lb.verts.append(centre)
		lb.norms.append(normal)
		lb.cols.append(color)
		lb.uvs.append(corners[k])
		lb.uv2s.append(Vector2(card_size, 0.0))
	lb.idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

static func lin_pal(pal: Array) -> Array:
	return pal.map(func(c: Color) -> Color: return lin(c))

static func flat(v: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length() > 0.01 else Vector3.RIGHT

# A crown: cards spread through an egg around `centre`, a few dark ones deep inside so no sky shows
# through, the rest lighter toward the outside and the top. Lit as one soft ball (normals point out).
# pal: [dark, mid, light] and an optional accent colour used by `accent_chance` of the cards.
static func crown(lb: Flora.Builder, centre: Vector3, R: float, Ry: float, count: int, size: Vector2, pal: Array, rng: RandomNumberGenerator, accent: Color = Color(0, 0, 0, 0), accent_chance: float = 0.0, bright: bool = false) -> void:
	var dark: Color = pal[0]
	var mid: Color = pal[1]
	var light: Color = pal[2]
	for i in count / 5:
		var p := centre + Vector3(rng.randf_range(-0.45, 0.45) * R, rng.randf_range(-0.4, 0.3) * Ry, rng.randf_range(-0.45, 0.45) * R)
		put(lb, p, rng.randf_range(size.x, size.y) * 1.15, dark, ((p - centre).normalized() + Vector3.UP * 0.2).normalized(), bright)
	for i in count:
		var dir := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		if dir.length() < 0.05:
			continue
		dir = dir.normalized()
		var k := pow(rng.randf(), 0.45)   # mostly out in the shell of the crown
		var p := centre + Vector3(dir.x * R, dir.y * Ry, dir.z * R) * k
		var top := clampf((p.y - (centre.y - Ry)) / (2.0 * Ry), 0.0, 1.0)
		var lit := clampf(k * 0.55 + top * 0.45 + rng.randf_range(-0.12, 0.12), 0.0, 1.0)
		var col := mid.lerp(light, lit) if lit > 0.5 else dark.lerp(mid, lit * 2.0)
		if accent_chance > 0.0 and rng.randf() < accent_chance:
			col = accent.lerp(col, rng.randf_range(0.0, 0.3))
		put(lb, p, rng.randf_range(size.x, size.y), col, ((p - centre).normalized() + Vector3.UP * 0.25).normalized(), bright)

static func put(lb: Flora.Builder, p: Vector3, size: float, col: Color, nrm: Vector3, bright: bool) -> void:
	if bright:
		raw_card(lb, p, size, vivid(col), nrm)
	else:
		lb.add_card(p, size, col, nrm)

# Branches that fork a few times; the tips are collected for leaves.
static func branch(wb: Flora.Builder, rng: RandomNumberGenerator, start: Vector3, dir: Vector3, length: float, radius: float, depth: int, max_depth: int, bark: Color, tips: Array, spread: float = 0.6, rise: float = 0.1) -> void:
	var tip := start + dir * length
	rod(wb, start, tip, radius, radius * 0.65, bark, 7 if depth == 0 else 5)
	if depth >= max_depth:
		tips.append(tip)
		return
	var kids := 3 if rng.randf() < 0.35 else 2
	var around := rng.randf() * TAU
	for k in kids:
		var axis := dir.cross(Vector3.UP)
		if axis.length() < 0.05:
			axis = Vector3.RIGHT
		axis = axis.normalized().rotated(dir, around + TAU * float(k) / float(kids))
		var cd := dir.rotated(axis, rng.randf_range(spread * 0.6, spread * 1.2))
		cd.y = maxf(cd.y, rise)
		branch(wb, rng, tip, cd.normalized(), length * rng.randf_range(0.65, 0.82), radius * 0.62, depth + 1, max_depth, bark, tips, spread, rise)

# A tree with extra meshes (Spanish moss, blossom over leaves...) keeps them in v["extra"]: [mesh, material].
static func extra(v: Dictionary, b: Flora.Builder, mat: Material) -> void:
	if b.has_cards or b.verts.size() > 0:
		var list: Array = v.get("extra", [])
		list.append([b.build(), mat])
		v["extra"] = list

# ---------- Forest ----------

static func birch(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var stems := 1 if rng.randf() < 0.45 else rng.randi_range(2, 3)   # birches often grow in twos and threes
	var H := rng.randf_range(26.0, 34.0)
	var r := rng.randf_range(0.7, 0.95)
	var white := Color(0.88, 0.87, 0.82)
	var mark := Color(0.1, 0.09, 0.08)
	var pal := [Color(0.16, 0.24, 0.06), Color(0.42, 0.56, 0.14), Color(0.72, 0.82, 0.3)]
	var top_y := 0.0
	for s in stems:
		var a := rng.randf() * TAU
		var base := Vector3(cos(a), 0, sin(a)) * (0.0 if stems == 1 else rng.randf_range(0.6, 1.4))
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.5, 2.5) * (0.4 if stems == 1 else 1.0)
		var h := H * rng.randf_range(0.85, 1.0)
		# The trunk in a few pieces along its gentle curve: chalk white, greyer and darker at the foot. The bark
		# shader draws the dark dashes and scars (the lower alpha marks it as birch bark, oak_tree.gd).
		var pieces := 7
		var prev := base
		for k in pieces:
			var t := float(k + 1) / float(pieces)
			var p := base + lean * t * t + Vector3(0, h * t, 0)
			var col := white
			if t <= 1.0 / float(pieces) + 0.001:
				col = mark.lerp(white, 0.55)   # old birches are dark and rough at the base
			col.a = 0.5
			rod(wb, prev, p, r * lerpf(1.0, 0.25, t - 1.0 / pieces), r * lerpf(1.0, 0.25, t), col, 10)
			prev = p
		# Slender, slightly drooping branches in the top half, light crowns at their ends.
		var crown_c := base + lean + Vector3(0, h * 0.72, 0)
		for i in rng.randi_range(5, 7):
			var t := rng.randf_range(0.45, 0.92)
			var from := base + lean * t * t + Vector3(0, h * t, 0)
			var b := rng.randf() * TAU
			var dir := Vector3(cos(b), rng.randf_range(0.25, 0.7), sin(b)).normalized()
			var tip := from + dir * rng.randf_range(3.0, 6.0) * (1.2 - t)
			rod(wb, from, tip, r * 0.22, r * 0.06, white.lerp(mark, 0.4), 4)
			crown(lb, tip + Vector3(0, -0.4, 0), 2.6, 2.2, 7, Vector2(1.8, 2.5), pal, rng)
		crown(lb, crown_c, 6.5, h * 0.26, 42, Vector2(1.9, 2.6), pal, rng, Color(0.85, 0.75, 0.2), 0.08)
		top_y = maxf(top_y, h)
	return Trees.pack(wb, lb, H * 0.4, top_y + 2.0, 0.5, r * (1.6 if stems > 1 else 1.0), H * 0.6, shapes)

static func maple(rng: RandomNumberGenerator, force := -1) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var H := rng.randf_range(26.0, 34.0)
	var r := rng.randf_range(1.3, 1.8)
	var trunk_h := H * 0.3
	var bark := Color(0.3, 0.27, 0.24)
	# Each tree turns its own colour: scarlet, flame orange or gold.
	var palettes := [
		[Color(0.35, 0.03, 0.02), Color(0.78, 0.1, 0.04), Color(1.0, 0.3, 0.1)],
		[Color(0.4, 0.1, 0.02), Color(0.95, 0.38, 0.04), Color(1.0, 0.6, 0.12)],
		[Color(0.4, 0.22, 0.02), Color(0.92, 0.62, 0.06), Color(1.0, 0.85, 0.25)]]
	var pal: Array = palettes[rng.randi() % palettes.size()] if force < 0 else palettes[force]
	var other: Array = palettes[rng.randi() % palettes.size()] if force < 0 else palettes[force]
	rod(wb, Vector3.ZERO, Vector3(0, trunk_h, 0), r * 1.35, r, bark, 12)
	var tips: Array = []
	var mains := rng.randi_range(3, 4)
	var spin := rng.randf() * TAU
	for i in mains:
		var a := spin + TAU * float(i) / float(mains)
		branch(wb, rng, Vector3(0, trunk_h, 0), Vector3(cos(a), 1.1, sin(a)).normalized(), H * 0.22, r * 0.65, 0, 2, bark, tips, 0.55, 0.15)
	var cy := trunk_h + (H - trunk_h) * 0.55
	for t: Vector3 in tips:
		crown(lb, t, 3.6, 3.0, 9, Vector2(2.3, 3.2), pal, rng, other[1], 0.2, true)
	crown(lb, Vector3(0, cy, 0), 11.0, (H - trunk_h) * 0.45, 60, Vector2(2.4, 3.3), pal, rng, other[1], 0.2, true)
	return Trees.pack(wb, lb, trunk_h, H + 2.0, 0.5, r, trunk_h + 2.0, shapes)

static func redwood(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.4)
	lb.card_kind = "needle"
	var H := rng.randf_range(72.0, 92.0)
	var r := rng.randf_range(4.2, 5.4)
	var bark := Color(0.5, 0.22, 0.12)   # thick, fibrous, cinnamon-red
	# A great flared foot, then a straight column.
	rod(wb, Vector3.ZERO, Vector3(0, 6, 0), r * 1.7, r * 1.15, bark.darkened(0.1), 16)
	rod(wb, Vector3(0, 6, 0), Vector3(0, H * 0.5, 0), r * 1.15, r * 0.7, bark, 14)
	rod(wb, Vector3(0, H * 0.5, 0), Vector3(0, H, 0), r * 0.7, r * 0.1, bark, 10)
	for i in 6:
		var a := TAU * float(i) / 6.0 + rng.randf_range(-0.2, 0.2)
		var d := Vector3(cos(a), 0, sin(a))
		rod(wb, d * r * 0.9 + Vector3(0, 4, 0), d * r * 2.3 + Vector3(0, 0.6, 0), r * 0.5, r * 0.2, bark.darkened(0.15), 6)
	# Short drooping branches only in the top half, the crown a narrow spire.
	var col := Color(0.06, 0.2, 0.1)
	var y := H * 0.48
	while y < H * 0.98:
		var t := (y - H * 0.48) / (H * 0.5)
		var reach := lerpf(10.0, 2.0, t)
		var n := 7
		var spin := rng.randf() * TAU
		for i in n:
			var a := spin + TAU * float(i) / float(n)
			var start := Vector3(0, y, 0)
			var tip := start + Vector3(cos(a), -0.25, sin(a)).normalized() * reach * rng.randf_range(0.8, 1.1)
			rod(wb, start, start.lerp(tip, 0.8), 0.45 * (1.0 - t * 0.6), 0.1, bark, 4)
			Trees.needle_cards(lb, start, tip, shade(col, rng.randf_range(0.85, 1.15)), rng)
			for k in 3:   # big, dark sprays filling in round the branch, so the crown reads as one dense spire
				var cp := start.lerp(tip, rng.randf_range(0.2, 0.9)) + Vector3(0, rng.randf_range(-0.6, 0.6), 0)
				lb.add_card(cp, rng.randf_range(4.5, 6.0), shade(col, rng.randf_range(0.6, 0.95)), (flat(cp) + Vector3.UP * 0.4).normalized())
		y += lerpf(3.4, 2.4, t)
	return Trees.pack(wb, lb, H * 0.45, H, 0.25, r, H * 0.5, shapes)

# ---------- Swamp ----------

static func cypress(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var moss := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	lb.card_kind = "needle"
	moss.card_kind = "willow"
	var H := rng.randf_range(26.0, 34.0)
	var r := rng.randf_range(1.2, 1.6)
	var bark := Color(0.38, 0.3, 0.24)
	# The swollen, fluted base that bald cypresses grow in wet ground, then a straight trunk.
	for i in 7:
		var a := TAU * float(i) / 7.0 + rng.randf_range(-0.2, 0.2)
		var d := Vector3(cos(a), 0, sin(a))
		rod(wb, d * r * 2.6, d * r * 0.6 + Vector3(0, H * 0.2, 0), r * 0.7, r * 0.3, bark, 6)
	rod(wb, Vector3.ZERO, Vector3(0, H * 0.22, 0), r * 2.4, r * 1.05, bark, 12)
	rod(wb, Vector3(0, H * 0.22, 0), Vector3(0, H, 0), r * 1.05, r * 0.2, bark, 10)
	# Knees: knobbly wooden cones poking up from the roots all round.
	for i in rng.randi_range(5, 8):
		var a := rng.randf() * TAU
		var d := rng.randf_range(r * 3.5, r * 7.0)
		var p := Vector3(cos(a) * d, -0.3, sin(a) * d)
		var h := rng.randf_range(0.9, 2.2)
		# Knobbly and rounded, not neat cones: a fat foot, a narrower neck and a blunt top.
		rod(wb, p, p + Vector3(0, h * 0.55, 0), rng.randf_range(0.6, 0.9), 0.4, bark.darkened(0.3), 7)
		rod(wb, p + Vector3(0, h * 0.55, 0), p + Vector3(rng.randf_range(-0.25, 0.25), h, rng.randf_range(-0.25, 0.25)), 0.4, 0.3, bark.darkened(0.25), 7)
	# Level branches high up, a broad, flat-topped, feathery crown, and moss hanging off the branches.
	var green := Color(0.2, 0.32, 0.1)
	var grey := Color(0.4, 0.43, 0.36)
	var spin := rng.randf() * TAU
	for i in 12:
		var t := float(i) / 11.0
		var a := spin + float(i) * 2.4
		var y := H * lerpf(0.5, 0.9, t)
		var start := Vector3(0, y, 0)
		var reach := lerpf(9.5, 5.0, t) * rng.randf_range(0.85, 1.15)
		var tip := start + Vector3(cos(a), rng.randf_range(0.05, 0.25), sin(a)) * reach
		rod(wb, start, tip, 0.5, 0.12, bark, 5)
		# A flat spray of feathery needles along the top of the branch.
		for k in 7:
			var cp := start.lerp(tip, rng.randf_range(0.25, 1.05)) + Vector3(rng.randf_range(-1.4, 1.4), rng.randf_range(0.2, 1.4), rng.randf_range(-1.4, 1.4))
			var lit := clampf((cp.y - H * 0.5) / (H * 0.45), 0.0, 1.0)
			lb.add_card(cp, rng.randf_range(3.4, 4.6), shade(green, lerpf(0.65, 1.3, lit) * rng.randf_range(0.85, 1.15)), (flat(cp) + Vector3.UP * 0.7).normalized())
		# Spanish moss: thin grey beards hanging in twos and threes under the branch.
		if rng.randf() < 0.75:
			for k in rng.randi_range(1, 3):
				var hp := start.lerp(tip, rng.randf_range(0.3, 0.95)) + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
				var cs := rng.randf_range(1.8, 2.6)
				var yy := hp.y - 0.3
				for q in rng.randi_range(1, 2):
					moss.add_card(Vector3(hp.x, yy - cs * 0.5, hp.z), cs, shade(grey, rng.randf_range(0.85, 1.15)), (flat(hp) + Vector3.UP * 0.3).normalized())
					yy -= cs * 0.75
	var v := Trees.pack(wb, lb, H * 0.45, H + 2.0, 0.3, r * 1.5, H * 0.5, shapes)
	extra(v, moss, FoliageCards.willow_material())
	return v

static func mangrove(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var H := rng.randf_range(15.0, 20.0)
	var r := rng.randf_range(0.9, 1.2)
	var bark := Color(0.36, 0.3, 0.25)
	var hub := Vector3(0, H * 0.24, 0)
	# The trunk starts above the water, held up on a tangle of stilt roots that arch out and down.
	rod(wb, hub, Vector3(0, H * 0.55, 0), r, r * 0.7, bark, 10)
	var roots := rng.randi_range(12, 16)
	for i in roots:
		var a := TAU * float(i) / float(roots) + rng.randf_range(-0.25, 0.25)
		var d := Vector3(cos(a), 0, sin(a))
		var reach := rng.randf_range(3.0, 6.5)
		var top := hub + d * r * 0.4 + Vector3(0, rng.randf_range(-0.8, 2.5), 0)
		var hump := top + d * reach * 0.35 + Vector3(0, rng.randf_range(0.6, 1.4), 0)   # up and out first...
		var knee := top + d * reach * 0.75 + Vector3(0, -top.y * 0.45, 0)              # ...then curving down
		var foot := d * reach + Vector3(0, -0.6, 0)
		var rr := r * rng.randf_range(0.16, 0.24)
		rod(wb, top, hump, rr * 1.2, rr, bark, 5)
		rod(wb, hump, knee, rr, rr * 0.9, bark, 5)
		rod(wb, knee, foot, rr * 0.9, rr * 0.8, bark, 5)
	var tips: Array = []
	for i in 5:
		var a := TAU * float(i) / 5.0 + rng.randf_range(-0.3, 0.3)
		branch(wb, rng, Vector3(0, H * 0.52, 0), Vector3(cos(a), 0.7, sin(a)).normalized(), H * 0.22, r * 0.5, 0, 1, bark, tips, 0.6, 0.15)
	var pal := [Color(0.03, 0.09, 0.04), Color(0.1, 0.26, 0.1), Color(0.24, 0.42, 0.16)]   # dark, glossy leaves
	for t: Vector3 in tips:
		crown(lb, t, 3.6, 2.6, 9, Vector2(2.4, 3.2), pal, rng)
	crown(lb, Vector3(0, H * 0.74, 0), 10.0, H * 0.22, 60, Vector2(2.4, 3.3), pal, rng)
	return Trees.pack(wb, lb, H * 0.5, H + 1.5, 0.4, r * 1.2, H * 0.6, shapes)

# ---------- Savanna ----------

static func baobab(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var H := rng.randf_range(20.0, 26.0)
	var r := rng.randf_range(4.2, 5.6)
	var bark := Color(0.55, 0.48, 0.42)   # smooth, pinkish grey
	# The bottle: swelling out low down, then narrowing to the crown.
	var prof := [[0.0, 1.05], [0.15, 1.12], [0.35, 1.0], [0.55, 0.82], [0.72, 0.6], [0.8, 0.5]]
	for k in prof.size() - 1:
		var a: Array = prof[k]
		var b: Array = prof[k + 1]
		rod(wb, Vector3(0, H * float(a[0]), 0), Vector3(0, H * float(b[0]), 0), r * float(a[1]), r * float(b[1]), shade(bark, rng.randf_range(0.95, 1.05)), 18)
	# Stubby branches at the top, crooked like roots held up to the sky.
	var tips: Array = []
	var top := Vector3(0, H * 0.8, 0)
	for i in rng.randi_range(6, 8):
		var a := rng.randf() * TAU
		var from := top + Vector3(cos(a) * r * 0.3, 0, sin(a) * r * 0.3)
		branch(wb, rng, from, Vector3(cos(a), rng.randf_range(0.5, 1.0), sin(a)).normalized(), rng.randf_range(4.0, 6.0), r * 0.18, 0, 2, bark, tips, 0.8, 0.0)
	var pal := [Color(0.12, 0.2, 0.05), Color(0.3, 0.45, 0.12), Color(0.5, 0.62, 0.2)]
	for t: Vector3 in tips:
		if rng.randf() < 0.65:
			crown(lb, t, 1.6, 1.2, 4, Vector2(1.6, 2.2), pal, rng)   # thin tufts: a baobab is never thickly leaved
	var v := Trees.pack(wb, lb, H * 0.75, H + 6.0, 0.3, r, H * 0.75, shapes)
	v["obstacle_r"] = r * 1.6
	return v

static func marula(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var H := rng.randf_range(15.0, 20.0)
	var r := rng.randf_range(1.1, 1.5)
	var bark := Color(0.42, 0.38, 0.33)
	var fork := Vector3(rng.randf_range(-0.5, 0.5), H * 0.38, rng.randf_range(-0.5, 0.5))
	rod(wb, Vector3.ZERO, fork, r * 1.3, r * 0.9, bark, 10)
	var tips: Array = []
	for i in 4:
		var a := TAU * float(i) / 4.0 + rng.randf_range(-0.3, 0.3)
		branch(wb, rng, fork, Vector3(cos(a), 0.85, sin(a)).normalized(), H * 0.24, r * 0.6, 0, 2, bark, tips, 0.6, 0.12)
	var pal := [Color(0.06, 0.13, 0.04), Color(0.2, 0.38, 0.1), Color(0.45, 0.6, 0.2)]
	for t: Vector3 in tips:
		crown(lb, t, 2.8, 2.0, 6, Vector2(2.0, 2.8), pal, rng)
	crown(lb, Vector3(0, H * 0.74, 0), 9.5, H * 0.18, 44, Vector2(2.2, 3.0), pal, rng)
	# Ripe yellow fruit lying in the grass under the crown.
	for i in rng.randi_range(8, 14):
		var a := rng.randf() * TAU
		var d := rng.randf_range(2.0, 8.0)
		var sm := SphereMesh.new()
		sm.radius = 0.32
		sm.height = 0.6
		sm.radial_segments = 8
		sm.rings = 4
		lb.add(sm, Transform3D(Basis.IDENTITY, Vector3(cos(a) * d, 0.95, sin(a) * d)), lin(Color(1.0, 0.82, 0.18).lerp(Color(0.75, 0.62, 0.12), rng.randf())))
	return Trees.pack(wb, lb, H * 0.5, H + 1.5, 0.4, r, fork.y, shapes)

# ---------- Desert ----------

static func joshua(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	lb.card_kind = "spike"
	var H := rng.randf_range(12.0, 16.0)
	var r := rng.randf_range(0.9, 1.2)
	var bark := Color(0.3, 0.24, 0.17)   # shaggy with old dead leaves
	var fork := Vector3(rng.randf_range(-0.6, 0.6), H * 0.45, rng.randf_range(-0.6, 0.6))
	rod(wb, Vector3.ZERO, fork, r * 1.2, r, bark, 9)
	var tips: Array = []
	var arms := rng.randi_range(3, 5)
	var spin := rng.randf() * TAU
	for i in arms:
		# Each arm zig-zags: out and up, then up, then out again, sometimes forking near the end.
		var a := spin + TAU * float(i) / float(arms) + rng.randf_range(-0.4, 0.4)
		var d := Vector3(cos(a), 0, sin(a))
		var p0 := fork
		var p1 := p0 + d * rng.randf_range(2.2, 3.4) + Vector3(0, rng.randf_range(1.0, 2.0), 0)
		var p2 := p1 + d * rng.randf_range(0.2, 0.8) + Vector3(0, rng.randf_range(2.4, 3.6), 0)
		var rr := r * 0.45
		rod(wb, p0, p1, rr, rr * 0.9, bark, 7)
		rod(wb, p1, p2, rr * 0.9, rr * 0.8, bark, 7)
		if rng.randf() < 0.5:
			var side := d.rotated(Vector3.UP, rng.randf_range(0.9, 1.6) * (1.0 if rng.randf() < 0.5 else -1.0))
			var p3 := p2 + side * rng.randf_range(1.2, 2.0) + Vector3(0, rng.randf_range(0.8, 1.6), 0)
			var p4 := p2 + d * rng.randf_range(0.6, 1.4) + Vector3(0, rng.randf_range(1.2, 2.2), 0)
			rod(wb, p2, p3, rr * 0.75, rr * 0.7, bark, 6)
			rod(wb, p2, p4, rr * 0.75, rr * 0.7, bark, 6)
			tips.append(p3)
			tips.append(p4)
		else:
			var p3 := p2 + d * rng.randf_range(0.8, 1.6) + Vector3(0, rng.randf_range(1.0, 1.8), 0)
			rod(wb, p2, p3, rr * 0.8, rr * 0.7, bark, 6)
			tips.append(p3)
	var green := Color(0.42, 0.52, 0.2)
	var dead := Color(0.5, 0.4, 0.26)
	for t: Vector3 in tips:
		# A spiky rosette of stiff blades at the end of each arm, and a shaggy skirt of dead ones under it.
		lb.add_card(t + Vector3(0, -1.2, 0), 3.4, shade(dead, rng.randf_range(0.85, 1.1)), Vector3.UP)
		lb.add_card(t + Vector3(0, 0.0, 0), 4.4, shade(green, 0.75), Vector3.UP)
		lb.add_card(t + Vector3(0, 1.0, 0), 5.0, shade(green, rng.randf_range(0.95, 1.15)), Vector3.UP)
	var v := Trees.pack(wb, lb, H * 0.4, H + 2.0, 0.15, r, fork.y, shapes)
	return v

static func palm(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	lb.card_kind = "frond"
	var H := rng.randf_range(18.0, 25.0)
	var r := rng.randf_range(0.75, 0.95)
	var bark := Color(0.42, 0.34, 0.24)
	# A tall trunk that curves a little, ringed with old frond scars.
	var bend := Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0)).normalized() * H * rng.randf_range(0.05, 0.12)
	var prev := Vector3.ZERO
	var rings := 16
	for k in rings:
		var t := float(k + 1) / float(rings)
		var p := bend * t * t + Vector3(0, H * t, 0)
		rod(wb, prev, p, r * lerpf(1.25, 0.85, t - 1.0 / rings), r * lerpf(1.25, 0.85, t), shade(bark, 1.03 if k % 2 == 0 else 0.92), 9)
		prev = p
	var head := bend + Vector3(0, H, 0)
	var green := Color(0.36, 0.48, 0.18)
	# The fronds: cards painted with drooping fronds, arching out and down all round the head.
	# Each card shows a whole fan of fronds springing from a point 8% above its middle, so the cards are
	# centred just under the head and the fronds seem to burst out of it, whichever way you look.
	for i in 4:
		var a := TAU * float(i) / 4.0 + rng.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		var size := rng.randf_range(19.0, 22.0)
		var cp := head + d * rng.randf_range(0.2, 0.5) + Vector3(0, 0.6 - size * 0.08 + rng.randf_range(-0.3, 0.3), 0)
		lb.add_card(cp, size, shade(green, rng.randf_range(0.75, 1.15)), (d + Vector3.UP * 0.6).normalized())
	# Bunches of orange dates hanging under the fronds.
	for i in rng.randi_range(3, 5):
		var a := rng.randf() * TAU
		var p := head + Vector3(cos(a) * 1.0, -1.2, sin(a) * 1.0)
		for k in 6:
			var sm := SphereMesh.new()
			sm.radius = 0.22
			sm.height = 0.44
			sm.radial_segments = 6
			sm.rings = 3
			lb.add(sm, Transform3D(Basis.IDENTITY, p + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.9, 0.0), rng.randf_range(-0.4, 0.4))), lin(Color(0.95, 0.5, 0.1).lerp(Color(0.6, 0.25, 0.08), rng.randf())))
	return Trees.pack(wb, lb, H * 0.8, H + 3.0, 0.5, r, H * 0.8, shapes)

# ---------- Highlands ----------

static func larch(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	lb.card_kind = "needle"
	var H := rng.randf_range(28.0, 36.0)
	var r := rng.randf_range(0.9, 1.25)
	var bark := Color(0.38, 0.25, 0.18)
	rod(wb, Vector3.ZERO, Vector3(0, H, 0), r * 1.2, r * 0.1, bark, 8)
	var gold := Color(0.95, 0.72, 0.2)
	var green := Color(0.62, 0.66, 0.24)
	var y := H * 0.2
	while y < H * 0.96:
		var t := (y - H * 0.2) / (H * 0.76)
		var reach := lerpf(7.0, 1.0, pow(t, 0.9))
		var spin := rng.randf() * TAU
		for i in 4:
			var a := spin + TAU * float(i) / 4.0 + rng.randf_range(-0.3, 0.3)
			var start := Vector3(0, y, 0)
			# Larch branches sag and then turn up at the tips.
			var tip := start + Vector3(cos(a), rng.randf_range(0.0, 0.25), sin(a)).normalized() * reach
			rod(wb, start, tip, 0.18, 0.04, bark, 4)
			for k in 4:
				var cp := start.lerp(tip, rng.randf_range(0.3, 1.0)) + Vector3(0, rng.randf_range(-0.2, 0.6), 0)
				var c := gold.lerp(green, rng.randf() * 0.35)
				raw_card(lb, cp, rng.randf_range(2.2, 3.2), vivid(shade(c, lerpf(0.7, 1.05, t) * rng.randf_range(0.9, 1.1))), (flat(cp) + Vector3.UP * 0.5).normalized())
		y += lerpf(2.6, 1.8, t)
	for k in 3:
		raw_card(lb, Vector3(0, H * (0.94 + 0.02 * float(k)), 0), 2.4 - 0.5 * float(k), vivid(gold), Vector3.UP)
	return Trees.pack(wb, lb, H * 0.2, H, 0.35, r, H * 0.8, shapes)

# Short, gnarled and leaning downwind, with all its needles on the sheltered side. Every one leans the same
# way (no random turn when placed), so a whole ridge looks combed by the wind.
const WIND := Vector3(1.0, 0.0, 0.35)

static func bristlecone(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	lb.card_kind = "needle"
	var H := rng.randf_range(12.0, 17.0)
	var r := rng.randf_range(1.3, 1.9)
	var wind := WIND.normalized()
	var silver := Color(0.62, 0.58, 0.52)   # bare, sun-bleached wood
	var rust := Color(0.48, 0.28, 0.16)     # the strip of living bark
	# A twisted trunk in short crooked pieces, bent over with the wind.
	var prev := Vector3.ZERO
	var pieces := 6
	var tips: Array = []
	for k in pieces:
		var t := float(k + 1) / float(pieces)
		var p := wind * H * 0.28 * t * t + Vector3(rng.randf_range(-0.5, 0.5), H * t, rng.randf_range(-0.5, 0.5))
		rod(wb, prev, p, r * lerpf(1.0, 0.35, t - 1.0 / pieces), r * lerpf(1.0, 0.35, t), silver if k % 2 == 0 else rust, 9)
		if k >= 2:
			var side := wind.cross(Vector3.UP).normalized() * (1.0 if k % 2 == 0 else -1.0)
			branch(wb, rng, p, (wind + side * 0.6 + Vector3.UP * 0.3).normalized(), rng.randf_range(2.5, 4.0), r * 0.3, 0, 1, rust, tips, 0.5, -0.1)
		prev = p
	tips.append(prev)
	var col := Color(0.08, 0.2, 0.12)
	for t: Vector3 in tips:
		for k in 5:
			var cp: Vector3 = t + wind * rng.randf_range(0.0, 1.8) + Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.5, 0.6), rng.randf_range(-0.9, 0.9))
			lb.add_card(cp, rng.randf_range(2.6, 3.6), shade(col, rng.randf_range(0.8, 1.2)), (wind * 0.5 + Vector3.UP).normalized())
	# A few dead, bleached spikes sticking up into the wind.
	for k in 2:
		var from := Vector3(0, H * rng.randf_range(0.4, 0.7), 0) + wind * H * 0.2
		rod(wb, from, from + (-wind * 0.6 + Vector3.UP).normalized() * rng.randf_range(2.5, 4.0), r * 0.2, 0.05, silver, 5)
	var v := Trees.pack(wb, lb, H * 0.3, H + 2.0, 0.15, r, H * 0.5, shapes)
	v["no_spin"] = true
	return v

# ---------- Tundra ----------

static func snow_fir(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	lb.card_kind = "needle"
	var H := rng.randf_range(16.0, 24.0)
	var r := rng.randf_range(0.8, 1.1)
	var bark := Color(0.28, 0.22, 0.18)
	rod(wb, Vector3.ZERO, Vector3(0, H, 0), r, r * 0.12, bark, 8)
	var snow := Color(0.9, 0.93, 0.96)
	var under := Color(0.1, 0.2, 0.16)
	# A slim, dense column: snow piled on every tier, dark green showing only underneath.
	var y := H * 0.06
	while y < H * 0.97:
		var t := (y - H * 0.06) / (H * 0.91)
		var reach := lerpf(4.2, 0.8, pow(t, 0.8)) * rng.randf_range(0.9, 1.1)
		var spin := rng.randf() * TAU
		for i in 5:
			var a := spin + TAU * float(i) / 5.0
			var d := Vector3(cos(a), 0, sin(a))
			lb.add_card(Vector3(0, y - 0.5, 0) + d * reach * 0.6, rng.randf_range(2.4, 3.0), shade(under, rng.randf_range(0.8, 1.2)), (d + Vector3.UP * 0.2).normalized())
			lb.add_card(Vector3(0, y + 0.3, 0) + d * reach * 0.7, rng.randf_range(2.6, 3.4), shade(snow, rng.randf_range(0.88, 1.0)), (d + Vector3.UP).normalized())
		y += 1.4
	lb.add_card(Vector3(0, H, 0), 2.2, snow, Vector3.UP)
	return Trees.pack(wb, lb, 0.0, H, 0.15, r, H * 0.9, shapes)

static func dwarf_birch(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var stem := Color(0.42, 0.2, 0.14)
	var pal := [Color(0.5, 0.1, 0.04), Color(0.85, 0.3, 0.08), Color(0.98, 0.6, 0.18)]   # turning red and orange
	var bright := true
	if rng.randf() < 0.35:
		pal = [Color(0.12, 0.2, 0.05), Color(0.35, 0.48, 0.12), Color(0.6, 0.7, 0.25)]   # some still green
		bright = false
	for i in rng.randi_range(5, 8):
		var a := rng.randf() * TAU
		var tip := Vector3(cos(a) * rng.randf_range(0.6, 2.2), rng.randf_range(1.6, 2.8), sin(a) * rng.randf_range(0.6, 2.2))
		rod(wb, Vector3(cos(a) * 0.3, 0, sin(a) * 0.3), tip, 0.09, 0.03, stem, 4)
		crown(lb, tip, 1.0, 0.6, 4, Vector2(1.1, 1.5), pal, rng, Color(0, 0, 0, 0), 0.0, bright)
	crown(lb, Vector3(0, 1.2, 0), 2.2, 0.8, 14, Vector2(1.1, 1.6), pal, rng, Color(0, 0, 0, 0), 0.0, bright)
	var v := Trees.pack(wb, lb, 0.0, 3.0, 0.15, 0.3, 1.0, [])
	v["no_collide"] = true   # knee-high scrub: you push through it
	return v

# ---------- Plains ----------

static func cherry(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	lb.card_kind = "blossom"
	var H := rng.randf_range(14.0, 19.0)
	var r := rng.randf_range(1.0, 1.4)
	var bark := Color(0.3, 0.16, 0.13)   # dark, reddish and shiny
	var fork := Vector3(rng.randf_range(-0.6, 0.6), H * 0.3, rng.randf_range(-0.6, 0.6))
	rod(wb, Vector3.ZERO, fork, r * 1.25, r * 0.9, bark, 10)
	var tips: Array = []
	for i in rng.randi_range(4, 5):
		var a := rng.randf() * TAU
		branch(wb, rng, fork, Vector3(cos(a), 0.7, sin(a)).normalized(), H * 0.26, r * 0.55, 0, 2, bark, tips, 0.65, 0.05)
	var pal := [Color(0.62, 0.3, 0.42), Color(0.94, 0.58, 0.72), Color(1.0, 0.8, 0.88)]
	for t: Vector3 in tips:
		crown(lb, t, 3.0, 1.8, 8, Vector2(2.0, 2.8), pal, rng, Color(1.0, 0.95, 0.96), 0.15, true)
	crown(lb, Vector3(0, H * 0.72, 0), 9.0, H * 0.2, 40, Vector2(2.1, 2.9), pal, rng, Color(1.0, 0.95, 0.96), 0.15, true)
	return Trees.pack(wb, lb, H * 0.45, H + 1.5, 0.4, r, fork.y, shapes)

static func hawthorn(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var H := rng.randf_range(6.0, 8.0)
	var r := rng.randf_range(0.5, 0.7)
	var bark := Color(0.3, 0.25, 0.2)
	rod(wb, Vector3.ZERO, Vector3(0, H * 0.3, 0), r, r * 0.8, bark, 7)
	var pal := [Color(0.04, 0.1, 0.03), Color(0.14, 0.28, 0.08), Color(0.32, 0.46, 0.14)]
	# Dense and dark, a hedge tree more than a tree, flecked with white flowers.
	crown(lb, Vector3(0, H * 0.6, 0), 3.6, H * 0.38, 34, Vector2(2.0, 2.7), pal, rng, Color(0.98, 0.96, 0.9), 0.22)
	return Trees.pack(wb, lb, H * 0.2, H + 1.0, 0.25, r, H * 0.3, shapes)

static func poplar(rng: RandomNumberGenerator) -> Dictionary:
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var H := rng.randf_range(30.0, 38.0)
	var r := rng.randf_range(1.0, 1.3)
	var bark := Color(0.32, 0.3, 0.26)
	rod(wb, Vector3.ZERO, Vector3(0, H * 0.92, 0), r * 1.2, r * 0.2, bark, 9)
	var pal := [Color(0.05, 0.12, 0.04), Color(0.2, 0.36, 0.1), Color(0.44, 0.58, 0.18)]
	# Branches sweep straight up, so the whole crown is a tall, thin flame shape.
	for k in 6:
		var y := H * lerpf(0.2, 0.85, float(k) / 5.0)
		var w := lerpf(4.6, 2.2, float(k) / 5.0)
		crown(lb, Vector3(0, y, 0), w, 3.6, 20, Vector2(2.2, 3.0), pal, rng)
	return Trees.pack(wb, lb, H * 0.15, H + 1.0, 0.45, r, H * 0.5, shapes)

# ---------- Card pictures for the new kinds ----------
# Painted once in code, like the leaf, needle and willow pictures in foliage_cards.gd, and used with the
# same camera-facing card shader.

static var mats := {}

static func card_material(kind: String) -> ShaderMaterial:
	if mats.has(kind):
		return mats[kind]
	var m := ShaderMaterial.new()
	m.shader = FoliageCards.material().shader
	match kind:
		"spike":
			m.set_shader_parameter("leaf_tex", spike_texture())
			m.set_shader_parameter("can_turn", 0.0)
			m.set_shader_parameter("sway", 0.08)
		"frond":
			m.set_shader_parameter("leaf_tex", frond_texture())
			m.set_shader_parameter("can_turn", 0.0)
			m.set_shader_parameter("sway", 0.45)
		_:
			m.set_shader_parameter("leaf_tex", blossom_texture())
			m.set_shader_parameter("sway", 0.25)
	mats[kind] = m
	return m

static func blank(size: int) -> Image:
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img

# A Joshua tree rosette: stiff, pointed blades fanning out from the middle, most of them upward.
static var spike_tex: ImageTexture
static func spike_texture() -> ImageTexture:
	if spike_tex != null:
		return spike_tex
	var size := 128
	var img := blank(size)
	var rng := RandomNumberGenerator.new()
	rng.seed = 919
	var mid := Vector2(size * 0.5, size * 0.62)
	for i in 70:
		var ang := -PI * 0.5 + rng.randf_range(-1.6, 1.6) * (0.6 if rng.randf() < 0.6 else 1.0)
		var dir := Vector2(cos(ang), sin(ang))
		var length := rng.randf_range(26.0, 56.0)
		var shade_v := rng.randf_range(0.65, 1.0)
		var s := 0.0
		while s < length:
			var w := 2.4 * (1.0 - s / length) + 0.4
			FoliageCards.plot(img, mid.x + dir.x * s, mid.y + dir.y * s, w, shade_v * (0.75 + 0.25 * s / length))
			s += 0.6
	img.generate_mipmaps()
	spike_tex = ImageTexture.create_from_image(img)
	return spike_tex

# A palm head seen side-on: long fronds arching out of the middle and drooping down, each a midrib with
# narrow leaflets along both sides.
static var frond_tex: ImageTexture
static func frond_texture() -> ImageTexture:
	if frond_tex != null:
		return frond_tex
	var size := 256
	var img := blank(size)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1201
	var mid := Vector2(size * 0.5, size * 0.42)
	for i in 11:
		var ang := lerpf(-PI * 1.08, PI * 0.08, float(i) / 10.0) + rng.randf_range(-0.06, 0.06)
		var dir := Vector2(cos(ang), sin(ang))
		var length := rng.randf_range(100.0, 118.0) * (0.65 + 0.35 * absf(cos(ang)))   # the upright middle fronds are the young, short ones
		var shade_v := rng.randf_range(0.75, 1.0)
		var p := mid
		var s := 0.0
		var k := 0
		while s < length:
			dir = (dir + Vector2(0, 0.016)).normalized()   # the frond arches over and droops toward its tip
			p += dir * 1.0
			FoliageCards.plot(img, p.x, p.y, 1.3, shade_v * 0.7)
			if k % 5 == 0 and s > 8.0:
				var nrm := Vector2(-dir.y, dir.x)
				for side: float in [-1.0, 1.0]:
					var ll := 22.0 * sin(PI * s / length) + 4.0
					var t := 0.0
					while t < ll:
						var q := p + (nrm * side * 0.8 + dir * 0.3 + Vector2(0, 0.35)).normalized() * t
						FoliageCards.plot(img, q.x, q.y, 1.4 * (1.0 - t / ll) + 0.4, shade_v * (0.8 + 0.2 * t / ll))
						t += 0.7
			s += 1.0
			k += 1
	img.generate_mipmaps()
	frond_tex = ImageTexture.create_from_image(img)
	return frond_tex

# A spray of blossom: lots of little five-petalled flowers with darker middles, packed in a round cluster.
static var blossom_tex: ImageTexture
static func blossom_texture() -> ImageTexture:
	if blossom_tex != null:
		return blossom_tex
	var size := 128
	var img := blank(size)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for i in 40:
		var ang := rng.randf() * TAU
		var rad := sqrt(rng.randf()) * 0.4 * float(size)
		var c := Vector2(size * 0.5 + cos(ang) * rad, size * 0.5 + sin(ang) * rad)
		var fr := rng.randf_range(5.0, 8.0)
		var shade_v := clampf(0.75 + 0.3 * (1.0 - c.y / float(size)) + rng.randf_range(-0.1, 0.1), 0.5, 1.0)
		var spin := rng.randf() * TAU
		for k in 5:
			var a := spin + TAU * float(k) / 5.0
			var pc := c + Vector2(cos(a), sin(a)) * fr * 0.55
			FoliageCards.plot(img, pc.x, pc.y, fr * 0.5, shade_v)
		FoliageCards.plot(img, c.x, c.y, fr * 0.22, shade_v * 0.55)
	img.generate_mipmaps()
	blossom_tex = ImageTexture.create_from_image(img)
	return blossom_tex
