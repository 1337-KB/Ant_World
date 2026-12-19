class_name Woodlands
extends RefCounted

# Each biome is split into a few kinds of woodland, so two forests far apart can look nothing alike.
# Every biome region (about 2,600 units across, see terrain.gd biome_weights) is given one kind for its biome. Trees near a patch's edge sample a slightly
# shifted spot, so neighbouring kinds mix along the border instead of meeting in a straight line.
# The start keeps the woods it always had ("Mixed forest" and the other first entries).
#
# The first entry in each list is the biome's original planting (content.gd add_plant does it). The others
# are planted here, mostly with the trees in more_trees.gd. The number is how common the kind is.

const START_R := 1600.0        # around the start, every biome keeps its original woods...
const STAND_FROM := 450.0      # ...except for the odd stand of another kind, from this far out (none round the spawn)
const EDGE_MIX := 110.0        # how far trees near a border reach into the neighbouring patch

const TYPES := {
	Main.FOREST: [["Mixed forest", 1.0], ["Oak woodland", 1.0], ["Birch grove", 1.0], ["Autumn maple wood", 1.0], ["Spruce taiga", 1.0], ["Ancient grove", 0.35],
		["Autumn valley", 0.9]],
	Main.SWAMP: [["Cypress swamp", 1.0], ["Cypress bayou", 1.0], ["Mangrove tangle", 0.45]],
	Main.SAVANNA: [["Acacia plain", 1.0], ["Baobab stand", 0.8], ["Marula scrub", 1.0]],
	Main.DESERT: [["Cactus flats", 1.0], ["Joshua tree desert", 1.0], ["Palm oasis", 0.6]],
	Main.HIGHLANDS: [["Pine slopes", 1.0], ["Larch woods", 1.0], ["Wind-bent ridge", 0.8]],
	Main.TUNDRA: [["Dead woods", 1.0], ["Snow-laden firs", 1.0], ["Dwarf birch scrub", 1.0]],
	Main.PLAINS: [["Open grassland", 1.0], ["Cherry blossom groves", 0.9], ["Hedgerow meadow", 1.0]],
}

# Which kind of woodland (an index into TYPES[biome]) grows at (x, z).
static func index_at(terrain: Terrain, x: float, z: float, biome: int) -> int:
	if not TYPES.has(biome):
		return 0
	var from_start := Vector2(x, z).distance_to(Main.STORAGE_XZ)
	if from_start < START_R:
		# Inside the start ring the original woods stay, but from STAND_FROM out a stand of another kind of
		# woodland (a couple of hundred units across) grows here and there, a little more often further out.
		var kinds := (TYPES[biome] as Array).size()
		if from_start < STAND_FROM or kinds < 2:
			return 0
		var stand := terrain.char_c.get_noise_2d(x * 4.0 + 1700.0, z * 4.0 - 300.0)
		if stand < lerpf(0.4, 0.26, smoothstep(STAND_FROM, START_R, from_start)):
			return 0
		return 1 + int(absf(terrain.char_b.get_noise_2d(x * 2.0 - 500.0, z * 2.0 + 800.0)) * 10.0) % (kinds - 1)
	var k: int = region_kinds(terrain).get(terrain.region_value(x, z), 0)
	var n := (TYPES[biome] as Array).size()
	# Here and there inside a woodland grows a stand of another kind (a few hundred units across), so one
	# region is not the same thing all the way through. Away from the start only, like the rest.
	if n > 1 and terrain.variety(x, z) > 0.5:
		var st: float = terrain.char_c.get_noise_2d(x * 5.0 + 900.0, z * 5.0 - 700.0)
		if st > 0.42:
			k = (k + 1 + int(absf(terrain.char_a.get_noise_2d(x * 3.0, z * 3.0)) * 10.0) % (n - 1)) % n
	return k if k < n else 0   # (on a border, the neighbouring region's biome may have fewer kinds)

# Which woodland each biome region gets: worked out once by visiting every region in the world, then dealing the
# kinds out to each biome's regions in proportion to their weights, at least one of each, shuffled from the world
# seed. So every kind of woodland exists somewhere, however few regions a biome has.
static var kinds_by_region := {}
static var kinds_seed := -1

static func region_kinds(terrain: Terrain) -> Dictionary:
	if kinds_seed == terrain.noise.seed:
		return kinds_by_region
	kinds_seed = terrain.noise.seed
	kinds_by_region = {}
	var regions := {}   # biome -> list of region values
	var seen := {}
	var step := 150.0
	var y := -float(Main.HALF)
	while y < float(Main.HALF):
		var x := -float(Main.HALF)
		while x < float(Main.HALF):
			var v := terrain.region_value(x, y)
			if not seen.has(v):
				seen[v] = true
				var b := Main.FOREST if absf(v - terrain.start_cell) < 0.000001 else terrain.biome_of_cell(v)
				if absf(v - terrain.start_cell) >= 0.000001:
					if not regions.has(b):
						regions[b] = []
					regions[b].append(v)
			x += step
		y += step
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.noise.seed + 4711
	for b in regions:
		if not TYPES.has(b):
			continue
		var list: Array = regions[b]
		list.sort()
		var types: Array = TYPES[b]
		var total := 0.0
		for e in types:
			total += float(e[1])
		var deck: Array = []
		for i in types.size():
			var n := maxi(1, roundi(float(list.size()) * float(types[i][1]) / total))
			for k in n:
				deck.append(i)
		# Shuffle with the world's dice.
		for i in range(deck.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t = deck[i]
			deck[i] = deck[j]
			deck[j] = t
		for i in list.size():
			kinds_by_region[list[i]] = deck[i % deck.size()]
	return kinds_by_region

static func name_at(terrain: Terrain, x: float, z: float, biome: int) -> String:
	if not TYPES.has(biome):
		return ""
	return str(TYPES[biome][index_at(terrain, x, z, biome)][0])

# The angle hedgerows run at in this patch, so each meadow has its own field pattern.
static func field_angle(terrain: Terrain, x: float, z: float) -> float:
	var v := (terrain.region_value(x, z) + 1.0) * 0.5
	return v * PI * 40.0

# ---------- What makes each woodland feel like its own place ----------
# ground: the floor colour multiplier (1 = unchanged), a carpet colour (fallen leaves, needles, moss, petals)
#         and how much of the floor it covers. Painted by the ground shader (terrain_look.gd) from a map of the
#         whole world, so borders blend smoothly; the grass blades (hill_grass.gd) take the same floor colour.
# light:  a tint on the sun and haze, and extra mist that hangs in the woods all day.
# under:  how thick the undergrowth is (1 = as before), and which ground plants grow more or less here
#         (species numbers as in flora.gd NAMES).
const LOOK := {
	"Oak woodland": {"ground": [Color(1.05, 0.97, 0.85), Color(0.36, 0.22, 0.09), 0.35], "light": [Color(1.04, 1.0, 0.92), 0.0],
		"under": [1.1, {25: 5.0, 23: 2.5, 13: 2.0, 20: 1.5, 0: 0.5}]},
	"Birch grove": {"ground": [Color(1.18, 1.18, 1.0), Color(0.62, 0.56, 0.24), 0.2], "light": [Color(1.07, 1.07, 1.0), 0.0],
		"under": [0.7, {0: 4.0, 19: 2.0, 14: 1.5, 3: 1.0, 18: 0.3, 23: 0.5, 20: 0.4, 27: 0.4}]},
	"Autumn maple wood": {"ground": [Color(1.08, 0.9, 0.72), Color(0.45, 0.11, 0.03), 0.6], "light": [Color(1.12, 0.98, 0.8), 0.15],
		"under": [0.9, {23: 5.0, 16: 2.0, 24: 2.0, 0: 0.2, 2: 0.2, 3: 0.2, 19: 0.3}]},
	"Spruce taiga": {"ground": [Color(0.72, 0.72, 0.66), Color(0.3, 0.18, 0.09), 0.6], "light": [Color(0.88, 0.93, 0.96), 0.35],
		"under": [1.5, {10: 3.0, 12: 3.0, 15: 2.0, 24: 2.0, 18: 1.5, 0: 0.15, 1: 0.15, 2: 0.15, 3: 0.15, 4: 0.15, 22: 0.15}]},
	"Ancient grove": {"ground": [Color(0.7, 0.95, 0.7), Color(0.12, 0.24, 0.05), 0.55], "light": [Color(0.84, 0.96, 0.88), 0.7],
		"under": [1.6, {18: 5.0, 10: 4.0, 17: 2.5, 15: 1.5, 0: 0.1, 1: 0.1, 2: 0.1, 3: 0.1, 4: 0.1, 22: 0.1}]},
	"Cypress swamp": {"ground": [Color(0.91, 1.0, 0.83), Color(0.24, 0.27, 0.12), 0.22], "light": [Color(0.98, 1.02, 0.94), 0.2],
		"under": [1.0, {6: 2.0, 18: 1.7, 10: 1.2}]},
	"Cypress bayou": {"ground": [Color(0.8, 0.85, 0.75), Color(0.1, 0.08, 0.05), 0.3], "light": [Color(0.92, 0.98, 0.9), 0.45],
		"under": [1.3, {6: 0.8, 18: 1.5, 17: 2.0, 15: 1.7}]},
	"Mangrove tangle": {"ground": [Color(0.85, 0.82, 0.75), Color(0.16, 0.12, 0.07), 0.35], "light": [Color(0.95, 1.0, 0.95), 0.2],
		"under": [0.8, {6: 1.4, 18: 0.7, 23: 2.0, 24: 1.7}]},
	"Acacia plain": {"ground": [Color(1.05, 1.0, 0.88), Color(0.57, 0.43, 0.22), 0.14], "light": [Color(1.04, 1.02, 0.94), 0.0],
		"under": [0.8, {5: 1.8, 21: 1.4, 9: 0.7}]},
	"Baobab stand": {"ground": [Color(1.12, 0.9, 0.75), Color(0.48, 0.22, 0.1), 0.35], "light": [Color(1.1, 0.98, 0.85), 0.0],
		"under": [0.65, {21: 1.8, 23: 2.0, 5: 0.5}]},
	"Marula scrub": {"ground": [Color(0.95, 1.05, 0.85), Color(0.6, 0.48, 0.12), 0.15], "light": [Color(1.02, 1.02, 0.95), 0.0],
		"under": [1.2, {20: 2.0, 27: 1.8, 5: 1.4, 21: 0.7}]},
	"Cactus flats": {"ground": [Color(1.08, 1.02, 0.92), Color(0.76, 0.57, 0.34), 0.08], "light": [Color(1.04, 1.01, 0.94), 0.0],
		"under": [0.65, {7: 1.4, 8: 1.3, 21: 0.55}]},
	"Joshua tree desert": {"ground": [Color(0.94, 0.9, 0.84), Color(0.38, 0.29, 0.22), 0.32], "light": [Color(1.02, 1.0, 0.97), 0.0],
		"under": [1.1, {7: 0.65, 8: 0.4, 21: 2.2, 28: 0.7}]},
	"Palm oasis": {"ground": [Color(1.0, 1.08, 0.85), Color(0.42, 0.3, 0.12), 0.2], "light": [Color(1.08, 1.02, 0.9), 0.0],
		"under": [1.2, {}]},
	"Pine slopes": {"ground": [Color(0.91, 0.98, 0.88), Color(0.25, 0.27, 0.15), 0.2], "light": [Color(0.98, 1.01, 0.98), 0.08],
		"under": [1.0, {18: 1.6, 10: 1.5, 24: 1.3}]},
	"Larch woods": {"ground": [Color(1.05, 0.98, 0.8), Color(0.6, 0.4, 0.08), 0.55], "light": [Color(1.08, 1.02, 0.88), 0.1],
		"under": [1.1, {23: 2.2, 24: 1.6, 13: 1.5, 18: 0.7}]},
	"Wind-bent ridge": {"ground": [Color(0.9, 0.9, 0.92), Color(0.5, 0.52, 0.45), 0.25], "light": [Color(0.95, 0.98, 1.05), 0.2],
		"under": [0.6, {11: 2.2, 26: 1.8, 18: 0.4, 23: 0.4}]},
	"Dead woods": {"ground": [Color(0.95, 0.96, 1.0), Color(0.53, 0.56, 0.55), 0.16], "light": [Color(0.96, 0.98, 1.02), 0.1],
		"under": [0.7, {21: 1.7, 24: 1.8, 26: 0.8}]},
	"Snow-laden firs": {"ground": [Color(0.95, 0.98, 1.06), Color(0.85, 0.9, 0.96), 0.3], "light": [Color(0.94, 0.97, 1.06), 0.25],
		"under": [0.85, {26: 1.7, 10: 2.0, 21: 0.5}]},
	"Dwarf birch scrub": {"ground": [Color(1.05, 0.92, 0.85), Color(0.5, 0.16, 0.05), 0.35], "light": [Color(1.03, 0.99, 0.95), 0.0],
		"under": [1.2, {21: 2.2, 11: 1.8, 26: 0.8}]},
	"Open grassland": {"ground": [Color(1.02, 1.04, 0.91), Color(0.47, 0.5, 0.21), 0.08], "light": [Color(1.02, 1.02, 0.96), 0.0],
		"under": [0.65, {0: 1.5, 22: 1.4}]},
	"Cherry blossom groves": {"ground": [Color(1.05, 1.02, 1.0), Color(0.85, 0.5, 0.6), 0.45], "light": [Color(1.06, 1.0, 1.02), 0.0],
		"under": [1.0, {0: 1.5, 19: 1.5}]},
	"Hedgerow meadow": {"ground": [Color(0.95, 1.08, 0.9), Color(0.2, 0.3, 0.08), 0.0], "light": [Color(1.0, 1.02, 0.98), 0.0],
		"under": [1.1, {3: 2.0, 0: 1.5, 19: 2.0}]},
}

const MAP_SIZE := 256                 # pixels across the whole world (about 94 units each)
static var tint_img: Image            # rgb: floor colour / 2, a: carpet cover
static var over_img: Image            # rgb: carpet colour
static var light_img: Image           # rgb: light tint / 2, a: extra mist
static var light_here := Color(0.5, 0.5, 0.5, 0.0)   # the light at the ant, sampled by atmosphere.gd

static func look_of(terrain: Terrain, x: float, z: float, biome: int) -> Dictionary:
	return LOOK.get(name_at(terrain, x, z, biome), {})

# Paints the maps of the whole world and hands them to the ground and grass shaders. Called once at start-up.
static func setup(m: Main) -> void:
	tint_img = Image.create(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_RGBA8)
	over_img = Image.create(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_RGBA8)
	light_img = Image.create(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_RGBA8)
	var span := float(Main.HALF) * 2.0
	for py in MAP_SIZE:
		for px in MAP_SIZE:
			var x := (float(px) + 0.5) / MAP_SIZE * span - float(Main.HALF)
			var z := (float(py) + 0.5) / MAP_SIZE * span - float(Main.HALF)
			var look := look_of(m.terrain, x, z, m.terrain.biome_at(x, z))
			if look.is_empty():
				tint_img.set_pixel(px, py, Color(0.5, 0.5, 0.5, 0.0))
				over_img.set_pixel(px, py, Color(0, 0, 0, 1))
				light_img.set_pixel(px, py, Color(0.5, 0.5, 0.5, 0.0))
				continue
			var g: Array = look["ground"]
			var tc: Color = g[0]
			var oc: Color = g[1]
			var lc: Color = look["light"][0]
			tint_img.set_pixel(px, py, Color(tc.r * 0.5, tc.g * 0.5, tc.b * 0.5, float(g[2])))
			over_img.set_pixel(px, py, Color(oc.r, oc.g, oc.b, 1.0))
			light_img.set_pixel(px, py, Color(lc.r * 0.5, lc.g * 0.5, lc.b * 0.5, float(look["light"][1])))
	var tint_tex := ImageTexture.create_from_image(tint_img)
	var over_tex := ImageTexture.create_from_image(over_img)
	for mat: ShaderMaterial in [m.material]:
		mat.set_shader_parameter("wl_tint", tint_tex)
		mat.set_shader_parameter("wl_over", over_tex)
		mat.set_shader_parameter("wl_half", float(Main.HALF))
		mat.set_shader_parameter("wl_on", 1.0)

# The floor colour at (x, z) (1 = unchanged), for the grass blades (hill_grass.gd tints each tile by it).
static func ground_tint_at(x: float, z: float) -> Color:
	if tint_img == null:
		return Color(1, 1, 1)
	var c := sample(tint_img, x, z)
	return Color(c.r * 2.0, c.g * 2.0, c.b * 2.0)

static func sample(img: Image, x: float, z: float) -> Color:
	var f := (Vector2(x, z) + Vector2.ONE * float(Main.HALF)) / (float(Main.HALF) * 2.0) * MAP_SIZE - Vector2(0.5, 0.5)
	var i := Vector2i(clampi(floori(f.x), 0, MAP_SIZE - 2), clampi(floori(f.y), 0, MAP_SIZE - 2))
	var t := (f - Vector2(i)).clamp(Vector2.ZERO, Vector2.ONE)
	var a := img.get_pixel(i.x, i.y).lerp(img.get_pixel(i.x + 1, i.y), t.x)
	var b := img.get_pixel(i.x, i.y + 1).lerp(img.get_pixel(i.x + 1, i.y + 1), t.x)
	return a.lerp(b, t.y)

# The light tint and mist at (x, z), blended smoothly between neighbouring map pixels.
static func light_at(x: float, z: float) -> Color:
	if light_img == null:
		return Color(0.5, 0.5, 0.5, 0.0)
	return sample(light_img, x, z)

# Undergrowth: how many tries to plant ground plants here (1 = as before) and which plant.
static func undergrowth(terrain: Terrain, x: float, z: float, biome: int) -> float:
	var look := look_of(terrain, x, z, biome)
	return 1.0 if look.is_empty() else float(look["under"][0])

static func pick_flora(terrain: Terrain, x: float, z: float, biome: int, roll: float) -> int:
	var look := look_of(terrain, x, z, biome)
	if look.is_empty() or (look["under"][1] as Dictionary).is_empty():
		return Flora.pick(biome, roll)
	var mult: Dictionary = look["under"][1]
	var total := 0.0
	for i in Flora.WEIGHTS.size():
		total += float(Flora.WEIGHTS[i][biome]) * float(mult.get(i, 1.0))
	if total <= 0.0:
		return -1
	var r := roll * total
	for i in Flora.WEIGHTS.size():
		var w := float(Flora.WEIGHTS[i][biome]) * float(mult.get(i, 1.0))
		r -= w
		if r <= 0.0 and w > 0.0:
			return i
	return 0

# Plants something at (x, z) for its woodland. False when it is the biome's original planting, which
# content.gd then does as before.
# ---------- The forest's woods ----------
# Each kind of wood is led by its own trees but has others mixed through it, the way real woods blend: birch in the
# oak wood, a maple or two among the spruce. The mixed forest (round the start) has them all together, with now and
# then a giant redwood standing over the rest. And the trees are of all ages: young ones coming up between the big
# ones, and the odd dead snag still standing (forest_tree).
const FOREST_MIX := {
	"Mixed forest": {"oak": 0.26, "spruce": 0.26, "birch": 0.22, "maple": 0.22, "redwood": 0.04},
	"Oak woodland": {"oak": 0.62, "birch": 0.16, "spruce": 0.14, "maple": 0.08},
	"Birch grove": {"birch": 0.74, "spruce": 0.12, "maple": 0.08, "oak": 0.06},
	"Autumn maple wood": {"maple": 0.68, "birch": 0.18, "oak": 0.14},
	"Spruce taiga": {"spruce": 0.78, "birch": 0.16, "maple": 0.06},
	"Ancient grove": {"redwood": 0.42, "spruce": 0.42, "maple": 0.08, "oak": 0.08},
}
const YOUNG := 0.2          # this share of trees are young (half to two thirds grown)
const SNAG := 0.05          # and this share are dead, still standing
const REDWOOD_ROOM := 18.0

static func forest_tree(c: Content, x: float, z: float, rng: RandomNumberGenerator, wood: String) -> void:
	var mix: Dictionary = FOREST_MIX[wood]
	var r := rng.randf()
	var kind := "oak"
	for k in mix:
		r -= float(mix[k])
		if r <= 0.0:
			kind = k
			break
	var age_roll := rng.randf()
	if age_roll < SNAG:
		if c.inland(x, z) and not c.terrain.near_pool(x, z, 2.5):
			c.add_dead_tree(x, z, rng)
		return
	var age := rng.randf_range(0.45, 0.7) if age_roll < SNAG + YOUNG else rng.randf_range(0.9, 1.1)
	match kind:
		"oak":
			c.add_round_tree(x, z, rng, null, age)
		"spruce":
			c.add_spruce(x, z, rng, age)
		"redwood":
			if age < 0.8 or not c.near_obstacle(x, z, REDWOOD_ROOM):
				tree(c, x, z, rng, "redwood", age)
		_:
			tree(c, x, z, rng, kind, age)

# ---------- Autumn valley ----------
# Mountain-valley woods in autumn: dark spruce, with golden larches and red, orange and gold maples growing through it
# in clumps (not one here and one there), and open sunlit meadows between the woods. Now and then a single scarlet
# maple stands alone out in a meadow.
const VALLEY_MEADOW := 0.28     # above this (a slow noise) the ground is open meadow
const VALLEY_CLUMP := 0.12      # above this (another) the trees are the autumn-coloured ones
const LONE_TREE := 0.025        # the chance a tree spot out in a meadow gets the lone red maple
const LONE_ROOM := 40.0

static func valley_tree(c: Content, x: float, z: float, rng: RandomNumberGenerator) -> void:
	var t := c.terrain
	var meadow := t.char_a.get_noise_2d(x * 4.0 + 300.0, z * 4.0 - 900.0)   # meadows a few hundred units across
	if meadow > VALLEY_MEADOW:
		# Open meadow. Its edge is ragged: a few trees stray out from the wood into it.
		if meadow < VALLEY_MEADOW + 0.06 and rng.randf() < 0.3:
			pass
		elif rng.randf() < LONE_TREE and not c.near_obstacle(x, z, LONE_ROOM) and meadow > VALLEY_MEADOW + 0.12:
			tree(c, x, z, rng, "maple_red", rng.randf_range(0.8, 1.0))
			return
		else:
			return
	var clump := t.stand_noise.get_noise_2d(x * 1.5 - 400.0, z * 1.5 + 250.0)   # clumps of a hundred units or so
	var r := rng.randf()
	var age := rng.randf_range(0.45, 0.7) if rng.randf() < YOUNG else rng.randf_range(0.9, 1.1)
	if clump > VALLEY_CLUMP:
		if r < 0.55:
			tree(c, x, z, rng, "larch", age)
		elif r < 0.88:
			tree(c, x, z, rng, "maple", age)
		elif r < 0.95:
			tree(c, x, z, rng, "birch", age)
		else:
			c.add_spruce(x, z, rng, age)
	else:
		if r < 0.82:
			c.add_spruce(x, z, rng, age)
		elif r < 0.95:
			tree(c, x, z, rng, "larch", age)
		else:
			c.add_dead_tree(x, z, rng)

static func plant(c: Content, x: float, z: float, rng: RandomNumberGenerator, biome: int) -> bool:
	var w := index_at(c.terrain, x + rng.randf_range(-EDGE_MIX, EDGE_MIX), z + rng.randf_range(-EDGE_MIX, EDGE_MIX), biome)
	var wood := str(TYPES[biome][w][0]) if TYPES.has(biome) else ""
	if wood == "Autumn valley":
		valley_tree(c, x, z, rng)
		return true
	if FOREST_MIX.has(wood):
		forest_tree(c, x, z, rng, wood)
		return true
	if w == 0:
		return false
	var roll := rng.randf()
	match wood:
		"Cypress bayou":
			swamp_tree(c, x, z, rng, "cypress")
		"Mangrove tangle":
			swamp_tree(c, x, z, rng, "mangrove")
		"Baobab stand":
			if roll < 0.35:
				if not c.near_obstacle(x, z, 20.0):
					tree(c, x, z, rng, "baobab")
			elif roll < 0.65:
				c.add_acacia(x, z, rng)
			else:
				c.add_shrub(x, z, rng)
		"Marula scrub":
			if roll < 0.65:
				tree(c, x, z, rng, "marula")
			else:
				c.add_shrub(x, z, rng)
		"Joshua tree desert":
			if roll < 0.75:
				tree(c, x, z, rng, "joshua")
			else:
				c.add_cactus(x, z, rng)
		"Palm oasis":
			if roll < 0.6 or c.terrain.near_pool(x, z, 30.0):
				tree(c, x, z, rng, "palm")
			else:
				c.add_cactus(x, z, rng)
		"Larch woods":
			if roll < 0.85:
				tree(c, x, z, rng, "larch")
			else:
				c.add_pine(x, z, rng, Color(0.08, 0.28, 0.14))
		"Wind-bent ridge":
			if roll < 0.85:
				tree(c, x, z, rng, "bristlecone")
			else:
				c.add_pine(x, z, rng, Color(0.08, 0.28, 0.14))
		"Snow-laden firs":
			if roll < 0.9:
				tree(c, x, z, rng, "snow_fir")
			else:
				c.add_dead_tree(x, z, rng)
		"Dwarf birch scrub":
			# A patch of knee-high scrub.
			for k in rng.randi_range(3, 6):
				var a := rng.randf() * TAU
				var d := rng.randf_range(0.0, 6.0)
				tree(c, x + cos(a) * d, z + sin(a) * d, rng, "dwarf_birch")
		"Cherry blossom groves":
			if roll < 0.5:
				# Cherries grow in little groves of three or four.
				for k in rng.randi_range(2, 4):
					var a := rng.randf() * TAU
					var d := 0.0 if k == 0 else rng.randf_range(9.0, 14.0)
					var px := x + cos(a) * d
					var pz := z + sin(a) * d
					if k == 0 or not c.near_obstacle(px, pz, 6.0):
						tree(c, px, pz, rng, "cherry")
			else:
				c.add_shrub(x, z, rng)
		"Hedgerow meadow":
			if roll < 0.3:
				hedge(c, x, z, rng)
			elif roll < 0.4:
				tree(c, x, z, rng, "poplar")
			else:
				c.add_shrub(x, z, rng)
		_:
			return false
	return true

# ---------- Swamp trees ----------
# Swamps are bald cypress, as in a real southern swamp (or mangrove in a mangrove tangle). Willows grow where they do
# in life: on the banks of open water and streams, and round the swamp's drier edges where it meets other land, with
# only the odd one out in the deep swamp.
const WILLOW_BANK := 8.0       # this close to a pool's edge is its bank
const WILLOW_STREAM := 10.0    # and this close to a stream
const WILLOW_EDGE := 0.55      # below this much swamp (biome weight), it is the swamp's edge
const WILLOW_STRAY := 0.05     # the chance of a willow anywhere else

static func swamp_tree(c: Content, x: float, z: float, rng: RandomNumberGenerator, kind: String) -> void:
	if willow_spot(c, x, z, rng):
		c.add_willow(x, z, rng)
	else:
		tree(c, x, z, rng, kind)

static func willow_spot(c: Content, x: float, z: float, rng: RandomNumberGenerator) -> bool:
	var stray := rng.randf() < WILLOW_STRAY
	if c.terrain.near_pool(x, z, WILLOW_BANK):
		return true
	if c.terrain.streams != null and c.terrain.streams.near(x, z, WILLOW_STREAM):
		return true
	if float(c.terrain.biome_weights(x, z)[3]) < WILLOW_EDGE:
		return true
	return stray

static func tree(c: Content, x: float, z: float, rng: RandomNumberGenerator, kind: String, age := 1.0) -> void:
	if c.terrain.near_pool(x, z, 2.5) or not c.inland(x, z):
		return
	if c.terrain.streams != null and c.terrain.streams.near(x, z, 6.0):
		return
	Trees.place(c, x, z, rng, kind, Color.WHITE, age)

# A row of hawthorns along the field boundary, the way old hedgerows divide a meadow.
static func hedge(c: Content, x: float, z: float, rng: RandomNumberGenerator) -> void:
	var a := field_angle(c.terrain, x, z)
	if rng.randf() < 0.5:
		a += PI * 0.5   # the fields are squared off: hedges run one way or across it
	var d := Vector2(cos(a), sin(a))
	var n := rng.randi_range(6, 10)
	for k in n:
		var p := Vector2(x, z) + d * (float(k) - float(n) * 0.5) * 5.5 + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6))
		if c.near_obstacle(p.x, p.y, 3.0) and k > 0:
			continue
		tree(c, p.x, p.y, rng, "hawthorn")
