class_name AntSpecies
extends RefCounted

# The rival ant colonies, one to each biome (dominion.gd runs each). Every colony is a real kind of ant that lives in
# that sort of land, with its own colours, its own nests (the dome tinted to what it builds with) and its own champion
# guarding the capital's queen. All of a colony's nests stand well inside its own biome.
#
#   id          the colony's key in your save
#   biome       Main.FOREST and the rest
#   name        what the colony calls itself, and short: the name in short messages ("a Rufa nest")
#   ants        what kind of ants they are, in plain words
#   champion    the name of the capital queen's champion
#   body, chest, dark   the ants' colours (head and gaster, thorax, the dark parts)
#   nest        what this kind builds its nest with, over the dome's thatch (alpha: how much of it)
#   flat        how uneven the ground under a nest may be (rival.gd ok_site): more in the dunes and the hills
#   reward      what conquering the colony gives you ("acid": a 25% bigger acid tank); "" for none yet

const LIST := [
	{"id": "rufa", "biome": Main.FOREST, "name": "Rufa Thatch", "short": "Rufa", "ants": "red wood ants",
		"champion": "Rufa Warden", "body": Color(0.38, 0.1, 0.045), "chest": Color(0.44, 0.12, 0.05),
		"dark": Color(0.11, 0.05, 0.035), "nest": Color(1, 1, 1, 0), "flat": 5.0, "reward": "acid"},
	{"id": "silver", "biome": Main.DESERT, "name": "Silvershine", "short": "Silvershine", "ants": "silver desert ants",
		"champion": "Mirage Sentinel", "body": Color(0.62, 0.62, 0.6), "chest": Color(0.7, 0.7, 0.68),
		"dark": Color(0.3, 0.29, 0.27), "nest": Color(0.86, 0.74, 0.52, 0.8), "flat": 8.0, "reward": ""},
	{"id": "gravel", "biome": Main.HIGHLANDS, "name": "Gravelcrown", "short": "Gravelcrown", "ants": "harvester ants",
		"champion": "Gravel Marshal", "body": Color(0.55, 0.27, 0.11), "chest": Color(0.5, 0.24, 0.1),
		"dark": Color(0.42, 0.19, 0.08), "nest": Color(0.56, 0.55, 0.53, 0.75), "flat": 9.0, "reward": ""},
	{"id": "frost", "biome": Main.TUNDRA, "name": "Frostline", "short": "Frostline", "ants": "black cold-country ants",
		"champion": "Rimeguard", "body": Color(0.06, 0.06, 0.07), "chest": Color(0.09, 0.09, 0.11),
		"dark": Color(0.03, 0.03, 0.04), "nest": Color(0.84, 0.88, 0.94, 0.7), "flat": 6.0, "reward": ""},
	{"id": "ember", "biome": Main.SWAMP, "name": "Ember Raft", "short": "Ember", "ants": "fire ants",
		"champion": "Ember Matron", "body": Color(0.78, 0.32, 0.08), "chest": Color(0.82, 0.36, 0.1),
		"dark": Color(0.36, 0.13, 0.04), "nest": Color(0.3, 0.25, 0.16, 0.75), "flat": 6.0, "reward": ""},
	{"id": "matabele", "biome": Main.SAVANNA, "name": "Matabele Host", "short": "Matabele", "ants": "Matabele raider ants",
		"champion": "Raidmaster", "body": Color(0.08, 0.06, 0.05), "chest": Color(0.12, 0.09, 0.07),
		"dark": Color(0.04, 0.03, 0.02), "nest": Color(0.66, 0.36, 0.2, 0.6), "flat": 6.0, "reward": ""},
	{"id": "meadow", "biome": Main.PLAINS, "name": "Yellow Meadow", "short": "Meadow", "ants": "yellow meadow ants",
		"champion": "Meadow Keeper", "body": Color(0.7, 0.5, 0.12), "chest": Color(0.76, 0.56, 0.16),
		"dark": Color(0.36, 0.24, 0.06), "nest": Color(0.46, 0.56, 0.24, 0.55), "flat": 6.0, "reward": ""},
]

static func forest() -> Dictionary:
	return LIST[0]

static func of(id: String) -> Dictionary:
	for s: Dictionary in LIST:
		if s["id"] == id:
			return s
	return LIST[0]
