extends RefCounted

# The stand-in trees far off (far_terrain.gd draws them, past where the real trees fade out). Every kind of woodland is
# drawn with stand-ins of the trees that really grow in it, in the same shares and about as thick on the ground as the
# real ones, so walking toward a far wood you find the trees you saw: a birch grove's slim white trunks and airy crowns,
# a maple wood's round scarlet, orange and gold crowns, the open grassland's lone oaks, the snowy firs of the tundra.
# Each stand-in keeps its real tree's size and outline (trees.gd, more_trees.gd, oak_tree.gd) and its colours are painted
# into its mesh, darker underneath; it is a few hundred triangles at most, built once and shared by both far pictures (a
# plainer one for the horizon).

# For each kind of woodland (woodlands.gd TYPES): how thick its trees stand, against the forest's (1), and the stand-ins
# that grow there with their shares. Worked out from what woodlands.gd and content.gd plant: in each square, three tree
# sites in the forest, about one elsewhere, and six or seven in the swamp (drawn a little thinner so far swamps stay
# cheap); oaks stay well apart, redwoods and baobabs need room, cherries grow in little groves and hawthorns in hedges.
const STANDS := {
	# (the forest's woods match woodlands.gd FOREST_MIX: each led by its own trees with others mixed through it)
	"Mixed forest": [0.9, [["spruce", 0.3], ["oak", 0.16], ["birch", 0.25], ["maple", 0.25], ["redwood", 0.04]]],
	"Oak woodland": [0.5, [["oak", 0.5], ["birch", 0.2], ["spruce", 0.2], ["maple", 0.1]]],
	"Birch grove": [1.0, [["birch", 0.74], ["spruce", 0.12], ["maple", 0.08], ["oak", 0.06]]],
	"Autumn maple wood": [1.0, [["maple", 0.23], ["maple_scarlet", 0.22], ["maple_gold", 0.23], ["birch", 0.18], ["oak", 0.14]]],
	"Spruce taiga": [1.0, [["spruce", 0.78], ["birch", 0.16], ["maple", 0.06]]],
	"Ancient grove": [0.8, [["redwood", 0.42], ["spruce", 0.42], ["maple", 0.08], ["oak", 0.08]]],
	"Autumn valley": [0.6, [["spruce", 0.6], ["larch", 0.22], ["maple_scarlet", 0.06], ["maple", 0.06], ["maple_gold", 0.06]]],
	"Cypress swamp": [1.2, [["cypress", 0.82], ["willow", 0.18]]],
	"Cypress bayou": [1.2, [["cypress", 0.85], ["willow", 0.15]]],
	"Mangrove tangle": [1.2, [["mangrove", 0.82], ["willow", 0.18]]],
	"Acacia plain": [0.35, [["acacia", 1.0]]],
	"Baobab stand": [0.2, [["baobab", 0.45], ["acacia", 0.55]]],
	"Marula scrub": [0.23, [["marula", 1.0]]],
	"Cactus flats": [0.0, []],
	"Joshua tree desert": [0.23, [["joshua", 1.0]]],
	"Palm oasis": [0.18, [["palm", 1.0]]],
	"Pine slopes": [0.3, [["pine", 1.0]]],
	"Larch woods": [0.3, [["larch", 0.85], ["pine", 0.15]]],
	"Wind-bent ridge": [0.3, [["bristlecone", 0.85], ["pine", 0.15]]],
	"Dead woods": [0.3, [["dead", 0.92], ["frosted_pine", 0.08]]],
	"Snow-laden firs": [0.3, [["snow_fir", 0.9], ["dead", 0.1]]],
	"Dwarf birch scrub": [0.0, []],          # knee-high: nothing shows that far
	"Open grassland": [0.04, [["oak", 1.0]]],   # a lone oak now and then
	"Cherry blossom groves": [0.18, [["cherries", 1.0]]],
	"Hedgerow meadow": [0.14, [["hedge", 0.75], ["poplar", 0.25]]],
}
const NONE := [0.0, []]
const KINDS := ["spruce", "pine", "frosted_pine", "oak", "birch", "maple", "maple_scarlet", "maple_gold", "redwood", "cypress",
	"willow", "mangrove", "acacia", "baobab", "marula", "joshua", "palm", "larch", "bristlecone", "snow_fir", "dead",
	"cherries", "hedge", "poplar"]
const BARK := Color(0.2, 0.14, 0.09)
# Each stand-in is coloured from its real tree's own palette, then evened out so that, seen as far off as the handover
# under the game's own sun and sky (from all sides, morning, noon and afternoon), it looks on average as light as its
# real tree and its leaves the same hue: the real crown is darker than its colours (shadowed inner leaves, the gaps and
# grain of its leaf cards) but its leaves let the light through, and a sparse one shows its trunk. The bright autumn
# kinds (maples, larch) keep their leaves' own vivid hue rather than the paler average with the gaps and branches.
# GAIN evens out the leaves and needles, WOOD_GAIN the bark (its grain and grooves), more or less for a few kinds that
# are mostly trunk.
const WOOD_GAIN := 0.7
const WOOD_GAINS := {"redwood": 0.83, "mangrove": 0.42, "baobab": 0.83, "dead": 0.78}
const GAIN := {
	"spruce": Color(0.42, 0.424, 0.417), "pine": Color(0.92, 0.814, 0.983), "frosted_pine": Color(0.452, 0.424, 0.415),
	"oak": Color(0.895, 0.832, 0.889), "birch": Color(0.563, 0.528, 0.643), "maple": Color(0.384, 0.486, 1.443),
	"maple_scarlet": Color(0.402, 0.405, 1.45), "maple_gold": Color(0.347, 1.04, 1.696),
	"redwood": Color(0.423, 0.404, 0.436), "cypress": Color(0.678, 0.638, 0.731), "willow": Color(0.555, 0.544, 0.601),
	"mangrove": Color(0.626, 0.598, 0.625), "acacia": Color(0.84, 0.79, 0.965), "baobab": Color(0.536, 0.577, 0.575),
	"marula": Color(0.654, 0.588, 0.702), "joshua": Color(1.189, 1.1, 1.29), "palm": Color(0.489, 0.502, 0.468),
	"larch": Color(0.289, 0.304, 0.476), "bristlecone": Color(1.298, 1.107, 1.327), "snow_fir": Color(0.39, 0.39, 0.377),
	"cherries": Color(0.438, 0.675, 0.571), "hedge": Color(0.979, 0.824, 1.168), "poplar": Color(0.65, 0.581, 0.696),
}

static var meshes := {}
static var thickest := {}
static var gain := Color(1.0, 1.0, 1.0)   # while a kind is being built: its GAIN
static var wood_gain := WOOD_GAIN         # and its wood's

# What grows in this kind of woodland. One without an entry of its own grows like its biome's first.
static func stand_of(woodland: String, biome: int) -> Array:
	if STANDS.has(woodland):
		return STANDS[woodland]
	var types: Array = Woodlands.TYPES.get(biome, [])
	return STANDS.get(str(types[0][0]), NONE) if not types.is_empty() else NONE

# The thickest any woodland of this biome grows, so a far picture only asks which woodland a spot is in when a tree
# might stand there.
static func most(biome: int) -> float:
	if not thickest.has(biome):
		var m := 0.0
		for e: Array in Woodlands.TYPES.get(biome, []):
			m = maxf(m, float(stand_of(str(e[0]), biome)[0]))
		thickest[biome] = m
	return thickest[biome]

# Which stand-in, for a roll from 0 to 1.
static func pick(stand: Array, roll: float) -> String:
	var kinds: Array = stand[1]
	for e: Array in kinds:
		roll -= float(e[1])
		if roll <= 0.0:
			return e[0]
	return kinds.back()[0]

const BLOSSOM_TINTS: Array[Color] = [Color(1.0, 0.92, 0.96), Color(1.0, 1.0, 1.0), Color(1.04, 1.08, 1.06)]

# Each stand-in's own colour, multiplying the colours painted into its mesh: a little lighter or darker, cherries pinker
# or paler.
static func tint(kind: String, h: int, h2: int) -> Color:
	var g := 0.85 + 0.3 * float((h >> 16) & 255) / 255.0
	var c := Color(g, g, g)
	if kind == "cherries":
		c *= BLOSSOM_TINTS[(h2 >> 10) % 3]
	return c

# Which way a stand-in faces: any way, except that wind-bent bristlecones all lean away from the wind as the real ones
# do (they are built leaning), and hedges run along the field boundaries at `field` (woodlands.gd field_angle) or
# square across them.
static func yaw(kind: String, h2: int, field: float) -> float:
	match kind:
		"bristlecone":
			return 0.0
		"hedge":
			return -field - (PI * 0.5 if (h2 >> 20) & 1 == 1 else 0.0)
	return TAU * float((h2 >> 12) & 255) / 256.0

# The mesh of one kind of stand-in, in real units, standing on its origin. `coarse` ones (for the horizon) are plainer.
static func mesh(kind: String, coarse: bool) -> ArrayMesh:
	var key := kind + ("/coarse" if coarse else "")
	if not meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		gain = GAIN.get(kind, Color(1.0, 1.0, 1.0))
		wood_gain = WOOD_GAINS.get(kind, WOOD_GAIN)
		build(st, kind, coarse)
		gain = Color(1.0, 1.0, 1.0)
		wood_gain = WOOD_GAIN
		var m := st.commit()
		# Grown like the real trees (Trees.grow), the crown taken to start a little under halfway up.
		var top := m.get_aabb().end.y
		var f := Trees.grow_frame(top * 0.45, top)
		meshes[key] = Trees.grow_mesh(m, f)
	return meshes[key]

static func build(st: SurfaceTool, kind: String, coarse: bool) -> void:
	var seg := 6 if coarse else 8       # round each crown
	var rings := 4 if coarse else 5     # down each crown
	var around := 5 if coarse else 7    # round each conifer
	var sides := 4 if coarse else 5     # round each trunk and limb
	var bark := wood(BARK)
	match kind:
		"spruce":
			# Skirts of drooping branches, widest low down, narrowing to a spire.
			var g := needles(Color(0.09, 0.26, 0.14))
			var u := shade(g, 0.6)
			lathe(st, [Vector2(0.9, 0.0), Vector2(0.8, 6.5), Vector2(8.4, 3.6), Vector2(2.3, 12.0), Vector2(6.9, 9.8),
				Vector2(1.9, 18.0), Vector2(5.4, 16.0), Vector2(1.5, 24.0), Vector2(4.0, 22.3), Vector2(1.1, 30.0),
				Vector2(2.6, 28.8), Vector2(0.0, 37.5)],
				[bark, u, shade(g, 0.88), u, shade(g, 0.96), u, shade(g, 1.04), u, shade(g, 1.12), u, shade(g, 1.2)], around)
		"pine", "frosted_pine":
			# A Scots pine: a tall bare trunk, red-brown above, under a high, flat-topped crown of needle pads.
			var g := needles(Color(0.08, 0.28, 0.14) if kind == "pine" else Color(0.6, 0.76, 0.74))
			rod(st, Vector3.ZERO, Vector3(0.0, 19.0, 0.0), 1.4, 1.0, bark, sides)
			rod(st, Vector3(0.0, 19.0, 0.0), Vector3(0.3, 27.5, 0.2), 1.0, 0.35, wood(Color(0.46, 0.27, 0.14)), sides)
			crown(st, Vector3(0.0, 21.5, 0.0), Vector3(7.5, 3.0, 7.0), g, seg, rings)
			crown(st, Vector3(2.0, 24.8, -1.5), Vector3(5.6, 2.8, 5.2), g, seg, rings)
			crown(st, Vector3(-1.8, 27.2, 1.2), Vector3(4.0, 2.2, 3.8), g, seg, rings)
		"oak":
			# A short, thick trunk under a huge round crown, wider than it is tall.
			var g := leaves(Color(0.16, 0.27, 0.08))
			rod(st, Vector3.ZERO, Vector3(0.3, 9.5, 0.2), 2.9, 2.1, bark, sides)
			crown(st, Vector3(0.0, 25.0, 0.0), Vector3(17.0, 14.0, 17.0), g, seg, rings)
			crown(st, Vector3(7.5, 30.0, 5.0), Vector3(10.0, 8.5, 10.0), g, seg, rings)
			crown(st, Vector3(-8.0, 29.0, -5.5), Vector3(9.5, 8.0, 9.5), g, seg, rings)
		"birch":
			# Two slim white trunks leaning apart, each with a narrow, airy crown in its top half.
			var g := leaves(Color(0.42, 0.56, 0.14))
			var white := wood(Color(0.88, 0.87, 0.82))
			rod(st, Vector3.ZERO, Vector3(0.8, 14.0, 0.0), 0.85, 0.6, white, sides)
			rod(st, Vector3(0.8, 14.0, 0.0), Vector3(1.6, 29.0, 0.2), 0.6, 0.25, white, sides)
			rod(st, Vector3(1.3, 0.0, 1.0), Vector3(0.4, 12.5, 1.8), 0.7, 0.5, white, sides)
			rod(st, Vector3(0.4, 12.5, 1.8), Vector3(-1.0, 25.0, 2.6), 0.5, 0.2, white, sides)
			crown(st, Vector3(1.4, 21.5, 0.1), Vector3(6.0, 7.8, 5.8), g, seg, rings)
			crown(st, Vector3(-0.8, 18.8, 2.4), Vector3(5.0, 6.6, 5.0), g, seg, rings)
		"maple", "maple_scarlet", "maple_gold":
			# A round, full crown on a short trunk, flame orange, scarlet or gold like the real ones (each kind its own
			# GAIN), as vivid as they are.
			var g := MoreTrees.vivid(Color(0.95, 0.38, 0.04))
			g.a = 1.0
			rod(st, Vector3.ZERO, Vector3(0.2, 9.5, 0.1), 1.9, 1.35, wood(Color(0.3, 0.27, 0.24)), sides)
			crown(st, Vector3(0.0, 20.5, 0.0), Vector3(11.0, 9.5, 11.0), g, seg, rings)
			crown(st, Vector3(3.0, 26.5, -2.0), Vector3(6.5, 5.0, 6.5), g, seg, rings)
			crown(st, Vector3(-6.0, 18.5, 3.5), Vector3(6.0, 5.5, 6.0), g, seg, rings)
		"redwood":
			# A giant: a flared cinnamon trunk bare for half its height, then a narrow, dark spire.
			var g := needles(Color(0.06, 0.2, 0.1))
			var u := shade(g, 0.6)
			var red := wood(Color(0.42, 0.18, 0.1))
			lathe(st, [Vector2(6.8, 0.0), Vector2(5.0, 5.0), Vector2(3.9, 40.0), Vector2(9.6, 38.5), Vector2(2.8, 48.0),
				Vector2(8.2, 46.0), Vector2(2.3, 56.0), Vector2(6.6, 54.5), Vector2(1.8, 64.0), Vector2(5.0, 62.8),
				Vector2(1.3, 72.0), Vector2(3.3, 71.0), Vector2(0.0, 82.0)],
				[red, red, u, shade(g, 0.88), u, shade(g, 0.96), u, shade(g, 1.04), u, shade(g, 1.12), u, shade(g, 1.2)], around)
		"cypress":
			# Bald cypress: a flared foot, a straight trunk and a flat-topped crown of level branches, grey with moss
			# below.
			var g := needles(Color(0.2, 0.32, 0.1))
			var moss := needles(Color(0.4, 0.43, 0.36))
			var grey_bark := wood(Color(0.38, 0.3, 0.24))
			lathe(st, [Vector2(3.6, 0.0), Vector2(1.6, 6.0), Vector2(0.6, 15.0), Vector2(6.4, 14.6), Vector2(8.2, 18.0),
				Vector2(8.0, 23.0), Vector2(6.8, 28.0), Vector2(4.2, 31.0), Vector2(0.0, 32.0)],
				[grey_bark, grey_bark, shade(moss, 0.65), moss, shade(g, 0.92), g, shade(g, 1.12), shade(g, 1.2)], around)
		"willow":
			# A weeping dome: curtains of leaves hanging from a wide crown nearly to the ground.
			var g := leaves(Color(0.47, 0.6, 0.19))
			lathe(st, [Vector2(1.9, 0.0), Vector2(1.4, 7.0), Vector2(10.5, 2.2), Vector2(13.0, 7.0), Vector2(13.6, 12.0),
				Vector2(12.0, 16.5), Vector2(8.0, 19.6), Vector2(3.0, 21.0), Vector2(0.0, 21.3)],
				[wood(Color(0.2, 0.17, 0.14)), shade(g, 0.45), shade(g, 0.82), shade(g, 0.94), g, shade(g, 1.1), shade(g, 1.18),
				shade(g, 1.22)], around)
		"mangrove":
			# A dense, dark, low crown held up on a tangle of stilt roots.
			var g := leaves(Color(0.1, 0.26, 0.1))
			var root := wood(Color(0.36, 0.3, 0.25))
			lathe(st, [Vector2(6.2, 0.0), Vector2(2.0, 3.4), Vector2(1.1, 4.4)], [root, root], around)
			rod(st, Vector3(0.0, 4.2, 0.0), Vector3(0.2, 10.0, 0.1), 1.1, 0.8, root, sides)
			crown(st, Vector3(0.0, 13.2, 0.0), Vector3(10.0, 4.6, 10.0), g, seg, rings)
			crown(st, Vector3(3.0, 15.4, -2.0), Vector3(5.5, 3.0, 5.5), g, seg, rings)
		"acacia":
			# A leaning, forked trunk under a wide, thin, flat-topped umbrella of leaves.
			var g := leaves(Color(0.33, 0.45, 0.12))
			var trunk := wood(Color(0.32, 0.23, 0.15))
			var fork := Vector3(2.0, 14.0, 0.6)
			rod(st, Vector3.ZERO, Vector3(1.4, 8.0, 0.4), 1.2, 0.95, trunk, sides)
			rod(st, Vector3(1.4, 8.0, 0.4), fork, 0.95, 0.7, trunk, sides)
			var lobes := [Vector3(-4.5, 20.2, 2.0), Vector3(5.2, 20.8, -1.0), Vector3(0.6, 21.4, -4.8), Vector3(1.8, 20.6, 5.2),
				Vector3(-1.0, 22.0, -0.6)]
			var sizes := [Vector3(6.2, 1.5, 5.6), Vector3(6.8, 1.6, 6.0), Vector3(5.6, 1.4, 5.0), Vector3(5.4, 1.3, 5.0),
				Vector3(6.0, 1.6, 6.0)]
			for i in lobes.size():
				var c: Vector3 = lobes[i]
				if i < 4:
					rod(st, fork, Vector3(c.x * 0.8, c.y - 0.9, c.z * 0.8), 0.45, 0.25, trunk, sides)
				crown(st, c, sizes[i], g, seg, rings - 1, 1.3)
		"baobab":
			# A fat bottle of a trunk, smooth and pinkish grey, under a small, spreading tangle of stubby branches with a
			# thin scatter of leaves.
			var trunk := wood(Color(0.45, 0.39, 0.34))
			var top := leaves(Color(0.4, 0.42, 0.26))
			lathe(st, [Vector2(5.6, 0.0), Vector2(6.2, 3.0), Vector2(5.5, 8.0), Vector2(4.4, 12.5), Vector2(2.8, 17.0)],
				[trunk, trunk, trunk, trunk], around + 3)
			for k in 6:
				var a := 0.3 + TAU * float(k) / 6.0
				var tip := Vector3(cos(a) * 6.5, 21.0 + 1.2 * sin(float(k) * 2.3), sin(a) * 6.5)
				rod(st, Vector3(cos(a) * 1.6, 16.5, sin(a) * 1.6), tip, 0.9, 0.35, trunk, sides - 1)
				blob(st, tip + Vector3(0.0, 0.5, 0.0), Vector3(2.4, 1.3, 2.4), shade(top, 1.15), shade(top, 0.7), seg - 2, 3)
		"marula":
			# A broad, flattened round crown on a short trunk that forks into a few limbs.
			var g := leaves(Color(0.2, 0.38, 0.1))
			var trunk := wood(Color(0.42, 0.38, 0.33))
			rod(st, Vector3.ZERO, Vector3(0.3, 6.6, 0.2), 1.6, 1.2, trunk, sides)
			for a: float in [0.3, 2.4, 4.4]:
				rod(st, Vector3(0.3, 6.6, 0.2), Vector3(cos(a) * 5.0, 11.5, sin(a) * 5.0), 0.8, 0.45, trunk, sides)
			crown(st, Vector3(0.0, 13.2, 0.0), Vector3(9.6, 3.6, 9.6), g, seg, rings)
			crown(st, Vector3(4.5, 14.6, 2.0), Vector3(5.0, 2.6, 5.0), g, seg, rings)
			crown(st, Vector3(-4.0, 14.2, -3.0), Vector3(5.0, 2.5, 5.0), g, seg, rings)
		"joshua":
			# Forked, shaggy arms, each ending in a spiky green rosette over a skirt of dead leaves.
			var shaggy := wood(Color(0.34, 0.27, 0.19))
			var green := needles(Color(0.42, 0.52, 0.2))
			var dead := wood(Color(0.56, 0.45, 0.29))
			var fork := Vector3(0.3, 6.3, 0.0)
			rod(st, Vector3.ZERO, fork, 1.2, 1.0, shaggy, sides)
			for k in 3:
				var a := 0.4 + TAU * float(k) / 3.0
				var d := Vector3(cos(a), 0.0, sin(a))
				var p1 := fork + d * 2.8 + Vector3(0.0, 1.5, 0.0)
				var p2 := p1 + d * 0.5 + Vector3(0.0, 3.0, 0.0)
				var p3 := p2 + d * 1.0 + Vector3(0.0, 1.4 + 0.5 * float(k), 0.0)
				rod(st, fork, p1, 0.55, 0.5, shaggy, sides)
				rod(st, p1, p2, 0.5, 0.45, shaggy, sides)
				rod(st, p2, p3, 0.45, 0.4, shaggy, sides)
				blob(st, p3 - Vector3(0.0, 1.0, 0.0), Vector3(1.4, 1.1, 1.4), dead, shade(dead, 0.7), seg - 2, 3)
				crown(st, p3 + Vector3(0.0, 0.4, 0.0), Vector3(1.9, 1.5, 1.9), green, seg - 2, 3)
		"palm":
			# A tall, gently curved trunk under a burst of long fronds arching out and drooping.
			var g := needles(Color(0.36, 0.48, 0.18))
			var trunk := wood(Color(0.42, 0.34, 0.24))
			var line := [Vector3.ZERO, Vector3(0.4, 7.0, 0.0), Vector3(1.3, 14.0, 0.0), Vector3(2.6, 21.0, 0.0)]
			for k in 3:
				rod(st, line[k], line[k + 1], lerpf(1.05, 0.8, float(k) / 3.0), lerpf(1.05, 0.8, float(k + 1) / 3.0), trunk, sides)
			var head := Vector3(2.6, 21.5, 0.0)
			blob(st, head, Vector3(1.5, 1.2, 1.5), shade(g, 0.8), shade(g, 0.5), seg - 2, 3)
			var fronds := 7 if coarse else 9
			for k in fronds:
				var a := 0.2 + TAU * float(k) / float(fronds)
				frond(st, head, Vector3(cos(a), 0.0, sin(a)), 9.0, 1.7, g, shade(g, 1.2))
		"larch":
			# A slim golden cone of level branches, as vivid as the real ones.
			var g := MoreTrees.vivid(Color(0.95, 0.72, 0.2).lerp(Color(0.62, 0.66, 0.24), 0.17))
			g.a = 0.5
			var u := shade(g, 0.6)
			lathe(st, [Vector2(0.8, 0.0), Vector2(0.7, 6.4), Vector2(7.0, 5.8), Vector2(2.2, 11.2), Vector2(5.6, 10.0),
				Vector2(1.7, 16.2), Vector2(4.3, 15.0), Vector2(1.3, 21.2), Vector2(3.0, 20.2), Vector2(0.9, 26.2),
				Vector2(1.7, 25.4), Vector2(0.0, 32.5)],
				[wood(Color(0.38, 0.25, 0.18)), u, shade(g, 0.88), u, shade(g, 0.96), u, shade(g, 1.04), u, shade(g, 1.12), u,
				shade(g, 1.2)], around)
		"bristlecone":
			# Short and gnarled, its trunk bent over downwind and its needles all on the sheltered side, leaning the same
			# way as every real one (more_trees.gd WIND).
			var w := MoreTrees.WIND.normalized()
			var s := w.cross(Vector3.UP).normalized()
			var silver := wood(Color(0.62, 0.58, 0.52))
			var g := needles(Color(0.08, 0.2, 0.12))
			var line := [Vector3.ZERO, w * 0.6 + Vector3(0.0, 5.0, 0.0), w * 2.0 + Vector3(0.0, 10.0, 0.0), w * 4.0 + Vector3(0.0, 14.0, 0.0)]
			var radii := [1.6, 1.2, 0.8, 0.45]
			for k in 3:
				rod(st, line[k], line[k + 1], radii[k], radii[k + 1], silver, sides)
			crown(st, w * 4.8 + Vector3(0.0, 13.6, 0.0), Vector3(3.4, 2.0, 2.6), g, seg, rings - 1)
			crown(st, w * 3.6 + s * 1.5 + Vector3(0.0, 10.2, 0.0), Vector3(2.8, 1.7, 2.2), g, seg, rings - 1)
			crown(st, w * 3.0 - s * 1.6 + Vector3(0.0, 7.8, 0.0), Vector3(2.4, 1.5, 2.0), g, seg, rings - 1)
		"snow_fir":
			# A slim fir so loaded with snow that it is nearly white, dark green only under each tier.
			var snow := needles(Color(0.85, 0.88, 0.92))
			var dark := needles(Color(0.1, 0.2, 0.16))
			lathe(st, [Vector2(0.5, 0.0), Vector2(0.45, 1.2), Vector2(4.4, 1.0), Vector2(1.5, 4.8), Vector2(3.9, 4.0),
				Vector2(1.3, 8.4), Vector2(3.3, 7.6), Vector2(1.1, 12.0), Vector2(2.6, 11.3), Vector2(0.9, 15.6),
				Vector2(1.8, 15.0), Vector2(0.0, 20.6)],
				[bark, dark, shade(snow, 0.92), dark, shade(snow, 0.96), dark, snow, dark, shade(snow, 1.04), dark,
				shade(snow, 1.08)], around)
		"dead":
			# A bare, grey, snapped trunk with crooked branches.
			var grey := wood(Color(0.42, 0.38, 0.34))
			rod(st, Vector3.ZERO, Vector3(0.6, 10.0, 0.3), 1.5, 0.95, grey, sides)
			rod(st, Vector3(0.6, 10.0, 0.3), Vector3(1.2, 20.0, 0.6), 0.95, 0.35, grey, sides)
			for l: Vector2 in [Vector2(8.0, 0.0), Vector2(11.0, 2.4), Vector2(13.0, 4.5), Vector2(15.5, 1.1), Vector2(17.5, 3.4)]:
				var from := Vector3(0.06 * l.x, l.x, 0.03 * l.x)
				var d := Vector3(cos(l.y), 0.0, sin(l.y))
				var mid := from + d * 3.0 + Vector3(0.0, 2.5, 0.0)
				var tip := mid + d.rotated(Vector3.UP, 0.6) * 2.6 + Vector3(0.0, 2.2, 0.0)
				rod(st, from, mid, 0.45, 0.28, grey, sides - 1)
				rod(st, mid, tip, 0.28, 0.1, grey, sides - 1)
		"cherries":
			# A little grove of three low, spreading trees covered in pink blossom, as vivid as the real ones.
			var g := MoreTrees.vivid(Color(0.94, 0.58, 0.72))
			g.a = 1.0
			var trunk := wood(Color(0.3, 0.16, 0.13))
			for t: Vector4 in [Vector4(0.0, 0.0, 0.0, 1.0), Vector4(10.5, 0.0, 3.5, 0.9), Vector4(3.0, 0.0, -10.0, 0.85)]:
				var o := Vector3(t.x, 0.0, t.z)
				var k := t.w
				rod(st, o, o + Vector3(0.4, 5.0, 0.2) * k, 1.3 * k, 1.0 * k, trunk, sides)
				crown(st, o + Vector3(0.0, 12.0, 0.0) * k, Vector3(9.0, 3.6, 9.0) * k, g, seg, rings)
				crown(st, o + Vector3(2.5, 14.0, -2.0) * k, Vector3(5.0, 2.6, 5.0) * k, g, seg, rings)
		"hedge":
			# A hedgerow: a row of small, dense hawthorns along a field boundary (built along +X).
			var g := leaves(Color(0.14, 0.28, 0.08))
			for k in 5:
				var c := Vector3(-15.0 + 7.5 * float(k), 4.0 + 0.3 * sin(float(k) * 2.1), 0.4 * cos(float(k) * 1.7))
				crown(st, c, Vector3(4.6, 3.2 + 0.3 * sin(float(k) * 1.3), 3.5), g, seg - 2, rings - 1)
		_:
			# poplar: a tall, narrow column.
			var g := leaves(Color(0.2, 0.36, 0.1))
			lathe(st, [Vector2(0.9, 0.0), Vector2(0.8, 5.5), Vector2(2.4, 5.5), Vector2(4.2, 9.5), Vector2(4.7, 14.5),
				Vector2(4.4, 20.0), Vector2(3.4, 26.0), Vector2(2.0, 31.0), Vector2(0.0, 35.0)],
				[wood(Color(0.32, 0.3, 0.26)), shade(g, 0.5), shade(g, 0.82), shade(g, 0.94), g, shade(g, 1.08), shade(g, 1.15),
				shade(g, 1.2)], around)

# ---------- Building blocks, coloured as they are built ----------

# A colour for each kind of part, toned like the real trees' (Look.mute). Its alpha tells the shader what the part is
# (far_terrain.gd TREE_SHADER): wood, evergreen needles or fronds that never turn, or leaves that turn in autumn where
# the real woods do.
static func wood(c: Color) -> Color:
	var t := Look.mute(c)
	t.a = 0.0
	return t

static func needles(c: Color) -> Color:
	var t := Look.mute(c)
	t.a = 0.5
	return t

static func leaves(c: Color) -> Color:
	var t := Look.mute(c)
	t.a = 1.0
	return t

static func shade(c: Color, k: float) -> Color:
	return Color(minf(c.r * k, 1.0), minf(c.g * k, 1.0), minf(c.b * k, 1.0), c.a)

static func vert(st: SurfaceTool, p: Vector3, n: Vector3, c: Color) -> void:
	var k := gain if c.a > 0.0 else Color(wood_gain, wood_gain, wood_gain)   # see GAIN
	st.set_color(Color(c.r * k.r, c.g * k.g, c.b * k.b, c.a))
	st.set_normal(n)
	st.add_vertex(p)

# A solid of revolution from (radius, height) points, bottom to top, each band between two points in its own colour,
# with smooth outward normals (bands that run outward and down face down: the undersides of drooping skirts).
static func lathe(st: SurfaceTool, points: Array, cols: Array, segments: int) -> void:
	for i in points.size() - 1:
		var p0: Vector2 = points[i]
		var p1: Vector2 = points[i + 1]
		var col: Color = cols[mini(i, cols.size() - 1)]
		var slope := (p0.x - p1.x) / maxf(p1.y - p0.y, 0.001)
		for j in segments:
			var a0 := TAU * float(j) / float(segments)
			var a1 := TAU * float(j + 1) / float(segments)
			var n0 := Vector3(cos(a0), slope, sin(a0)).normalized()
			var n1 := Vector3(cos(a1), slope, sin(a1)).normalized()
			var v00 := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var v01 := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var v10 := Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			var v11 := Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			if p0.x > 0.0:
				vert(st, v00, n0, col)
				vert(st, v10, n0, col)
				vert(st, v01, n1, col)
			if p1.x > 0.0:
				vert(st, v01, n1, col)
				vert(st, v10, n0, col)
				vert(st, v11, n1, col)

# An ellipsoid round c with radii r, coloured from `under` at its bottom to `top` at its top.
static func blob(st: SurfaceTool, c: Vector3, r: Vector3, top: Color, under: Color, seg: int, rings: int) -> void:
	for j in rings:
		var v0 := PI * float(j) / float(rings)
		var v1 := PI * float(j + 1) / float(rings)
		for i in seg:
			var u0 := TAU * float(i) / float(seg)
			var u1 := TAU * float(i + 1) / float(seg)
			var q := [Vector3(sin(v0) * cos(u0), cos(v0), sin(v0) * sin(u0)), Vector3(sin(v0) * cos(u1), cos(v0), sin(v0) * sin(u1)),
				Vector3(sin(v1) * cos(u1), cos(v1), sin(v1) * sin(u1)), Vector3(sin(v1) * cos(u0), cos(v1), sin(v1) * sin(u0))]
			var tris := []
			if j > 0:
				tris.append([q[0], q[1], q[2]])   # (at the poles one of the two would have no area)
			if j < rings - 1:
				tris.append([q[0], q[2], q[3]])
			for tri: Array in tris:
				for d: Vector3 in tri:
					vert(st, c + d * r, Vector3(d.x / r.x, d.y / r.y, d.z / r.z).normalized(), under.lerp(top, d.y * 0.5 + 0.5))

# A crown of leaves: lighter on top where the sun falls, darker in its shade underneath.
static func crown(st: SurfaceTool, c: Vector3, r: Vector3, g: Color, seg: int, rings: int, top: float = 1.2) -> void:
	blob(st, c, r, shade(g, top), shade(g, 0.6), seg, maxi(rings, 3))

# A tapered rod from a to b (trunks and limbs).
static func rod(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides: int) -> void:
	var axis := (b - a).normalized()
	var x := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
	var y := x.cross(axis).normalized()
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := x * cos(a0) + y * sin(a0)
		var d1 := x * cos(a1) + y * sin(a1)
		vert(st, a + d0 * ra, d0, col)
		vert(st, b + d0 * rb, d0, col)
		vert(st, b + d1 * rb, d1, col)
		vert(st, a + d0 * ra, d0, col)
		vert(st, b + d1 * rb, d1, col)
		vert(st, a + d1 * ra, d1, col)

# A palm frond: a narrowing strip rising a little out of the head, then arching over and drooping to its tip.
static func frond(st: SurfaceTool, head: Vector3, dir: Vector3, length: float, width: float, col: Color, tip: Color) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	var pts: Array[Vector3] = []
	for k in 4:
		var t := float(k) / 3.0
		pts.append(head + dir * length * t + Vector3.UP * length * (0.3 * sin(PI * t * 0.7) - 0.75 * t * t))
	for k in 3:
		var w0 := width * (1.0 - 0.8 * float(k) / 3.0)
		var w1 := width * (1.0 - 0.8 * float(k + 1) / 3.0)
		var c0 := col.lerp(tip, float(k) / 3.0)
		var c1 := col.lerp(tip, float(k + 1) / 3.0)
		var n := (pts[k + 1] - pts[k]).cross(side).normalized()
		if n.y < 0.0:
			n = -n
		vert(st, pts[k] - side * w0, n, c0)
		vert(st, pts[k + 1] - side * w1, n, c1)
		vert(st, pts[k + 1] + side * w1, n, c1)
		vert(st, pts[k] - side * w0, n, c0)
		vert(st, pts[k + 1] + side * w1, n, c1)
		vert(st, pts[k] + side * w0, n, c0)
