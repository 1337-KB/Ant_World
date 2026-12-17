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
#   (bank plants are in BANKS below)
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

# What grows on each kind of lake's bank (content.gd region_shore): [how thick (0 to 1), how far out from the shore
# (times the lake's radius, from the water's edge at about 0.8), and the mix by flora kind (flora.gd NAMES)].
# Cattails (6) only grow right at the water's edge; up the bank the rest of the mix grows. Bushes (27 hedge, 20 berry)
# are kept rare, so the shore stays open. Each lake also gets its own look on top (bank_look): bare, lush or in between,
# with open stretches round it.
const BANKS := {
	"clear": [0.55, 1.2, {6: 3.0, 18: 2.0, 0: 2.0, 3: 1.5, 2: 1.0, 27: 0.5, 20: 0.4}],
	"bog": [0.85, 1.25, {6: 5.0, 10: 2.5, 18: 2.0, 20: 0.5, 27: 0.3}],
	"green": [0.85, 1.2, {6: 3.0, 19: 2.0, 0: 2.0, 3: 2.0, 22: 1.5, 27: 0.4, 20: 0.4}],
	"reed": [1.0, 1.15, {6: 7.0, 18: 1.5, 1: 0.6, 27: 0.3}],
	"oasis": [0.5, 1.15, {6: 1.5, 29: 2.0, 9: 1.0, 20: 0.4}],
	"waterhole": [0.3, 1.15, {21: 2.0, 6: 0.8}],
	"tarn": [0.35, 1.15, {11: 2.0, 10: 2.0, 18: 1.0, 26: 0.5}],
	"icy": [0.25, 1.15, {26: 3.0, 11: 1.0, 10: 1.0}],
}

static func bank_of(p: Dictionary) -> Array:
	return BANKS.get(str(p.get("type", "clear")), BANKS["clear"])

## One lake's own look, the same every time it loads (from where it is): [how thick, against its kind's
## (0.15 bare, up to 1.5 lush), how many open stretches round it, where they start].
static func bank_look(p: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([roundi(float(p.get("x", 0.0))), roundi(float(p.get("z", 0.0))), 9173])
	var roll := rng.randf()
	var thick := rng.randf_range(0.6, 1.1)
	if roll < 0.2:
		thick = 0.15    # a bare shore: a few plants here and there
	elif roll < 0.4:
		thick = 1.5     # a lush one
	return [thick, rng.randi_range(2, 4), rng.randf() * TAU]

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
