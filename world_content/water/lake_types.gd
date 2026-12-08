class_name LakeTypes
extends RefCounted

# Kinds of lake, each a real sort of water body with its own water, shore, plants, bed and fish.
# terrain.gd gives every lake a "type" (picked from its biome) and, for lakes nobody has dug beside, its own
# size, depth and sometimes an island. content.gd and lake_bed.gd dress it by the numbers here, and water.gd
# colours its water.
#   shallow, deep   water colour over the shallows and the deep (linear, as the water shader wants)
#   murk            how fast the water clouds with depth (0.35 was every lake before)
#   shores          what the bank is made of: surface kinds mixed round the lake
#   plants          how many water plants, against the old number, and the mix [pondweed, tape grass, milfoil]
#   lilies          lily pad clusters, against the old number
#   bed             what lies on the bed: weights for [cobbles, boulders, branches, litter, shells, stonewort]
#   fish            [aggressive share, weights for pumpkinseed, shiner, perch]
#   size, depth     ranges for lakes that may be reshaped
#   island          chance of an island
const TYPES := {
	"clear": {"name": "Clear lake", "shallow": Color(0.16, 0.34, 0.4), "deep": Color(0.01, 0.06, 0.13), "murk": 0.18,
		"shores": [Blocks.GRAVEL, Blocks.SAND, Blocks.STONE], "plants": [0.4, [1.0, 1.0, 0.3]], "lilies": 0.4,
		"bed": [3.0, 1.5, 0.6, 0.3, 1.2, 1.5], "fish": [0.25, [0.5, 1.0, 2.0]], "size": [38.0, 60.0], "depth": [14.0, 18.0], "island": 0.35},
	"bog": {"name": "Bog lake", "shallow": Color(0.3, 0.16, 0.04), "deep": Color(0.05, 0.025, 0.006), "murk": 0.75,
		"shores": [Blocks.MUD, Blocks.GRASS], "plants": [0.8, [0.6, 1.5, 0.5]], "lilies": 2.5,
		"bed": [0.2, 0.2, 2.0, 3.0, 0.6, 0.5], "fish": [0.1, [1.5, 1.0, 0.3]], "size": [30.0, 50.0], "depth": [10.0, 13.0], "island": 0.2},
	"green": {"name": "Weedy pond", "shallow": Color(0.18, 0.3, 0.1), "deep": Color(0.03, 0.08, 0.03), "murk": 0.6,
		"shores": [Blocks.MUD, Blocks.GRASS, Blocks.SAND], "plants": [1.8, [0.8, 1.0, 2.0]], "lilies": 1.2,
		"bed": [0.6, 0.3, 1.0, 1.5, 1.2, 2.0], "fish": [0.15, [2.0, 1.5, 0.5]], "size": [30.0, 52.0], "depth": [10.0, 14.0], "island": 0.2},
	"reed": {"name": "Reed lake", "shallow": Color(0.2, 0.28, 0.18), "deep": Color(0.04, 0.08, 0.06), "murk": 0.45,
		"shores": [Blocks.MUD, Blocks.GRASS], "plants": [1.3, [1.0, 1.5, 1.0]], "lilies": 1.0,
		"bed": [0.5, 0.3, 2.0, 1.5, 1.0, 1.5], "fish": [0.2, [1.0, 1.0, 1.0]], "size": [40.0, 60.0], "depth": [9.0, 12.0], "island": 0.3},
	"oasis": {"name": "Oasis", "shallow": Color(0.15, 0.42, 0.42), "deep": Color(0.01, 0.13, 0.17), "murk": 0.22,
		"shores": [Blocks.SAND], "plants": [0.5, [0.5, 1.5, 0.3]], "lilies": 0.3,
		"bed": [1.0, 0.5, 0.2, 0.1, 1.0, 1.0], "fish": [0.1, [1.0, 2.0, 0.5]], "size": [28.0, 40.0], "depth": [10.0, 13.0], "island": 0.0},
	"waterhole": {"name": "Waterhole", "shallow": Color(0.32, 0.25, 0.15), "deep": Color(0.1, 0.07, 0.04), "murk": 1.0,
		"shores": [Blocks.MUD], "plants": [0.2, [0.3, 1.0, 0.2]], "lilies": 0.0,
		"bed": [0.5, 0.5, 0.5, 0.2, 0.6, 0.2], "fish": [0.3, [0.5, 1.0, 0.5]], "size": [30.0, 45.0], "depth": [9.0, 11.0], "island": 0.0},
	"tarn": {"name": "Mountain lake", "shallow": Color(0.14, 0.3, 0.38), "deep": Color(0.01, 0.05, 0.12), "murk": 0.15,
		"shores": [Blocks.STONE, Blocks.GRAVEL], "plants": [0.3, [1.0, 1.0, 0.2]], "lilies": 0.0,
		"bed": [3.0, 2.5, 0.2, 0.1, 0.5, 1.2], "fish": [0.35, [0.3, 1.0, 2.0]], "size": [32.0, 55.0], "depth": [15.0, 18.0], "island": 0.3},
	"icy": {"name": "Frozen lake", "shallow": Color(0.2, 0.34, 0.4), "deep": Color(0.02, 0.07, 0.12), "murk": 0.2,
		"shores": [Blocks.GRAVEL, Blocks.SNOW], "plants": [0.2, [1.0, 1.0, 0.2]], "lilies": 0.0,
		"bed": [2.5, 1.5, 0.2, 0.1, 0.4, 0.6], "fish": [0.3, [0.3, 1.0, 2.0]], "size": [35.0, 58.0], "depth": [13.0, 17.0], "island": 0.15},
}

# Which kinds suit each biome: forest, desert, highlands, tundra, swamp, savanna, plains.
const BY_BIOME := [
	{"clear": 1.0, "bog": 1.0, "green": 1.0, "reed": 0.8},
	{"oasis": 1.0},
	{"tarn": 1.0, "clear": 0.4},
	{"icy": 1.0},
	{"bog": 2.0, "reed": 2.0, "green": 1.0},
	{"waterhole": 1.0},
	{"green": 1.5, "reed": 1.5, "clear": 0.5},
]

# Chance a square of each biome holds a lake, for the biomes that had none before (forest and plains keep
# Main.LAKE_CHANCE).
const NEW_LAKE_CHANCE := [0.0, 0.12, 0.2, 0.0, 0.3, 0.15, 0.0]   # no lakes in the frozen tundra

static func pick(biome: int, rng: RandomNumberGenerator) -> String:
	var opts: Dictionary = BY_BIOME[clampi(biome, 0, 6)]
	var total := 0.0
	for k in opts:
		total += float(opts[k])
	var r := rng.randf() * total
	for k in opts:
		r -= float(opts[k])
		if r <= 0.0:
			return k
	return "clear"

static func of(p: Dictionary) -> Dictionary:
	return TYPES.get(str(p.get("type", "clear")), TYPES["clear"])

# A weighted pick from a list of weights, returning the index.
static func weighted(weights: Array, roll: float) -> int:
	var total := 0.0
	for w in weights:
		total += float(w)
	var r := roll * total
	for i in weights.size():
		r -= float(weights[i])
		if r <= 0.0:
			return i
	return weights.size() - 1
