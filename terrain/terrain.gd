class_name Terrain
extends RefCounted

# How the ground, biomes, caves, termite mounds, lakes, rivers and underground pools are
# generated. Everything here is a pure function of the world seed. main.gd owns the streaming.

var m: Main
var world: World
var water: Water

func setup(main: Main) -> void:
	m = main
	world = main.world
	water = main.water

var noise := FastNoiseLite.new()
var temp_noise := FastNoiseLite.new()    # biomes: hot and cold
var moist_noise := FastNoiseLite.new()   # biomes: wet and dry
const HILL_HEIGHT := 22.0   # how far the rolling grass hills rise and fall around the plains level
var hill_noise := FastNoiseLite.new()    # shapes the big rolling grass hills on the plains
var ridge_noise := FastNoiseLite.new()   # shapes the rocky highlands
var open_noise := FastNoiseLite.new()    # where the forest opens up into plains (no longer used for biomes)
var biome_cells := FastNoiseLite.new()   # biomes: big regions, one biome each (see biome_weights)
var biome_warp := FastNoiseLite.new()    # bends the borders between those regions so they wander
const BIOME_CELL := 2600.0               # roughly how wide one biome region is
const BIOME_BLEND := 110.0               # biomes blend into each other over about twice this
var start_cell := 0.0   # the region round the start is always forest, as it has always been
const BIOME_SHARE := [0.24, 0.12, 0.13, 0.12, 0.12, 0.13, 0.14]   # how much of the land each biome gets: forest, desert, highlands, tundra, swamp, savanna, plains
var patch_noise := FastNoiseLite.new()
var polygon_noise := FastNoiseLite.new()   # tundra: the frozen ground cracked into big polygons (tundra_relief)
# Variety: the same biome is not the same everywhere. Slow noise fields give each stretch of land its own
# character (how tall the dunes are and which way they run, how jagged the highlands are, how wet the swamp
# is...), and a faster one gives the woods dense stands, thin patches and open ground inside one region.
# None of it applies near the start, which stays exactly as it always was (VARIETY_FROM, VARIETY_FULL).
var char_a := FastNoiseLite.new()
var char_b := FastNoiseLite.new()
var char_c := FastNoiseLite.new()
var stand_noise := FastNoiseLite.new()
const VARIETY_FROM := 1300.0
const VARIETY_FULL := 1800.0
var pocket_noise := FastNoiseLite.new()
var patch_noise2 := FastNoiseLite.new()
var soil_noise := FastNoiseLite.new()
var soil_noise2 := FastNoiseLite.new()
var cave_noise := FastNoiseLite.new()
var pockets := []   # water pockets: {pos, radii, rmin, level}
var rivers := []    # the river around the world, in short pieces
var streams: Streams   # the three long rivers that run from the highlands to the edge (streams.gd)
var pools := []     # surface pools: {x, z, radius, depth, rim, stock, ...}
var pool_cells := {}      # Vector2i -> pools in that square (made the first time it is looked at)
var pool_shapes := {}     # Vector2i -> the same pools frozen as they were made, for worker threads (see pools_at)
var pocket_cells := {}    # same for underground pockets
var mound_cells := {}     # same for termite mounds ({} when a square has none)
var rival_prims: Array = []     # the red ants' tunnels and chambers under their nests (rival.gd, dominion.gd), carved like a mound's
var rival_sites: Array = []     # the middle of each of those nests (Vector2)
# A chunk that is solid all through, and so are all its neighbors, has no surface to draw. Most of
# the deep ground is like this, so it is never meshed. Digging into it clears the mark.
var solid_chunks := {}

# Just where a mound stands and how big it is, without its inside. The far view uses this to draw
# every mound out to the horizon. It follows gen_mound_cell's first rolls exactly, so they agree.
var mound_sites: Dictionary = {}
var mound_noise := mound_lump_noise()   # the lumps and drips of chewed earth on a mound's outside (mound_lumps)


func setup_noise() -> void:
	noise.seed = 1234
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012       # wide, gentle hills (one rise every ~80 units)
	noise.fractal_octaves = 2
	noise.fractal_gain = 0.25     # the second layer is faint, so no small bumps

	# Biomes: big slow patterns, so each biome is a large region, found by exploring.
	temp_noise.seed = 4001
	temp_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	temp_noise.frequency = Main.BIOME_FREQ
	temp_noise.fractal_octaves = 2      # Godot's default is 5, which made biomes patchy at every scale
	temp_noise.fractal_gain = 0.2
	moist_noise.seed = 4002
	moist_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	moist_noise.frequency = Main.BIOME_FREQ
	moist_noise.fractal_octaves = 2
	moist_noise.fractal_gain = 0.2
	biome_cells.seed = 4010
	biome_cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	biome_cells.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	biome_cells.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	biome_cells.cellular_jitter = 0.85
	biome_cells.fractal_type = FastNoiseLite.FRACTAL_NONE   # one layer: Godot's default stacks five, which chops the regions small
	biome_cells.frequency = 1.0 / BIOME_CELL
	biome_warp.seed = 4011
	biome_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	biome_warp.frequency = 1.0 / 1100.0
	biome_warp.fractal_octaves = 2
	start_cell = region_value(Main.STORAGE_XZ.x, Main.STORAGE_XZ.y)
	open_noise.seed = 4004
	open_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	open_noise.frequency = Main.BIOME_FREQ * 1.2
	open_noise.fractal_octaves = 2
	open_noise.fractal_gain = 0.2
	hill_noise.seed = 4010
	hill_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hill_noise.frequency = 0.0065   # one swell of the rolling hills is roughly 140 units across
	hill_noise.fractal_octaves = 2
	hill_noise.fractal_gain = 0.25
	ridge_noise.seed = 4003
	ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridge_noise.frequency = 0.03
	for nz: Array in [[char_a, 4101, 1.0 / 1400.0], [char_b, 4102, 1.0 / 1700.0], [char_c, 4103, 1.0 / 1200.0], [stand_noise, 4104, 1.0 / 260.0]]:
		var fn: FastNoiseLite = nz[0]
		fn.seed = nz[1]
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = nz[2]
		fn.fractal_octaves = 2

	# Decides where the surface is grass, sand, or clay.
	patch_noise.seed = 77
	patch_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	patch_noise.frequency = 0.035

	# Decides where clay pockets hide underground.
	pocket_noise.seed = 5
	pocket_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	pocket_noise.frequency = 0.12

	# Surface patches of gravel.
	patch_noise2.seed = 91
	patch_noise2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	patch_noise2.frequency = 0.05

	# Random pockets of different earth underground: one big-scale, one smaller.
	cave_noise.seed = 404
	cave_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cave_noise.frequency = 0.045
	cave_noise.fractal_octaves = 3
	soil_noise.seed = 301
	soil_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	soil_noise.frequency = 0.07
	soil_noise.fractal_octaves = 2
	soil_noise2.seed = 302
	soil_noise2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	soil_noise2.frequency = 0.15

	polygon_noise.seed = 909
	polygon_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	polygon_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	polygon_noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	polygon_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB   # near 0 along the cracks between cells
	polygon_noise.frequency = 1.0 / 28.0

	# The long rivers are laid out once, from the same seed, before any ground is made.
	streams = Streams.new()
	streams.build(self, noise.seed)

# How much of each biome there is at a spot, as six numbers: desert, highlands, tundra,
# swamp, savanna, plains. Whatever is left over is forest. The start and the river zone are always
# forest-like.
#
# The land is cut into big regions about BIOME_CELL across (a cellular noise), and each region is one
# biome, so you walk a good while through a biome before the next one starts. The borders wander
# (biome_warp bends them) and blend over about 2 * BIOME_BLEND: the weights are the share of four
# nearby samples that fall in each biome.
func biome_weights(x: float, z: float) -> PackedFloat32Array:
	var w := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var wx := x + biome_warp.get_noise_2d(x, z) * 420.0
	var wz := z + biome_warp.get_noise_2d(x + 5003.0, z - 3011.0) * 420.0
	for o: Vector2 in [Vector2(BIOME_BLEND, 0.0), Vector2(-BIOME_BLEND, 0.0), Vector2(0.0, BIOME_BLEND), Vector2(0.0, -BIOME_BLEND)]:
		var v := biome_cells.get_noise_2d(wx + o.x, wz + o.y)
		var b := Main.FOREST if absf(v - start_cell) < 0.000001 else biome_of_cell(v)
		if b != Main.FOREST:
			w[b - 1] += 0.25
	var norm := smoothstep(320.0, 560.0, Vector2(x - 8.0, z - 8.0).length()) * smoothstep(4.0, 26.0, edge_dist(x, z))
	if norm < 1.0:
		for i in w.size():
			w[i] *= norm
	return w

# Terrain heights interpolate the existing biome weights on a small grid. The original weights
# remain unchanged for biome selection and materials, but their discrete steps cannot form cliffs.
const HEIGHT_BLEND_GRID := 32.0

func height_weight_corners(x: float, z: float) -> Array:
	var gx := floorf(x / HEIGHT_BLEND_GRID) * HEIGHT_BLEND_GRID
	var gz := floorf(z / HEIGHT_BLEND_GRID) * HEIGHT_BLEND_GRID
	return [biome_weights(gx, gz), biome_weights(gx + HEIGHT_BLEND_GRID, gz),
		biome_weights(gx, gz + HEIGHT_BLEND_GRID), biome_weights(gx + HEIGHT_BLEND_GRID, gz + HEIGHT_BLEND_GRID)]

func height_biome_weights(x: float, z: float, corners: Array = []) -> PackedFloat32Array:
	if corners.is_empty():
		corners = height_weight_corners(x, z)
	var fx := fposmod(x, HEIGHT_BLEND_GRID) / HEIGHT_BLEND_GRID
	var fz := fposmod(z, HEIGHT_BLEND_GRID) / HEIGHT_BLEND_GRID
	fx = smoothstep(0.0, 1.0, fx)
	fz = smoothstep(0.0, 1.0, fz)
	var result := PackedFloat32Array()
	result.resize(6)
	for i in result.size():
		result[i] = lerpf(lerpf(corners[0][i], corners[1][i], fx), lerpf(corners[2][i], corners[3][i], fx), fz)
	return result

# Which biome a region is, from its cell value (-1 to 1), by the shares in BIOME_SHARE.
func biome_of_cell(v: float) -> int:
	var u := fposmod((v + 1.0) * 0.5 * 5.37, 1.0)   # spread the values, so neighbouring regions differ
	var acc := 0.0
	for i in BIOME_SHARE.size():
		acc += float(BIOME_SHARE[i])
		if u < acc:
			return i
	return Main.PLAINS

# The cell value of the biome region at (x, z), with the same bent borders as biome_weights. Woodlands use it,
# so one region is one kind of woodland (woodlands.gd).
func region_value(x: float, z: float) -> float:
	var wx := x + biome_warp.get_noise_2d(x, z) * 420.0
	var wz := z + biome_warp.get_noise_2d(x + 5003.0, z - 3011.0) * 420.0
	return biome_cells.get_noise_2d(wx, wz)

# True anywhere on the plains, which are one wide field of rolling hills. Nothing but short grass grows there (content.gd checks this).
func on_grass_hill(x: float, z: float) -> bool:
	return biome_at(x, z) == Main.PLAINS

# Which biome a spot is in.
func biome_at(x: float, z: float) -> int:
	return biome_of_weights(biome_weights(x, z))

# The biome with the most weight, from weights already worked out.
func biome_of_weights(w: PackedFloat32Array) -> int:
	var best := 0.0
	var which := -1
	for i in w.size():
		if w[i] > best:
			best = w[i]
			which = i
	if best < 0.5:
		return Main.FOREST
	return which + 1   # weights start at DESERT, which is 1

# How much the land's own character shows here: 0 around the start (unchanged), 1 well away from it.
func variety(x: float, z: float) -> float:
	return smoothstep(VARIETY_FROM, VARIETY_FULL, Vector2(x - Main.STORAGE_XZ.x, z - Main.STORAGE_XZ.y).length())

# The character of the land here: three slow values from -1 to 1 (0 near the start, where nothing changes).
func character(x: float, z: float) -> Vector3:
	var v := variety(x, z)
	if v <= 0.0:
		return Vector3.ZERO
	return Vector3(char_a.get_noise_2d(x, z), char_b.get_noise_2d(x, z), char_c.get_noise_2d(x, z)) * clampf(v * 1.8, 0.0, 1.0) * 1.8

# The dune pattern at (x, z): -1 down in the hollow between dunes, 1 on a crest.
func dune_shape(x: float, z: float, bb := INF, vv := INF) -> float:
	if bb == INF:
		bb = clampf(character(x, z).y, -1.0, 1.0)
		vv = variety(x, z)
	var dune := sin(x * 0.11 + 1.7 * sin(z * 0.06)) * cos(z * 0.08 + 1.3 * sin(x * 0.05))
	var rx := x * 0.5 - z * 0.866
	var rz := x * 0.866 + z * 0.5
	var dune2 := sin(rx * 0.065 + 1.4 * sin(rz * 0.04)) * cos(rz * 0.05 + 1.1 * sin(rx * 0.03))
	return lerpf(dune, dune2, clampf(0.5 + 0.6 * bb, 0.0, 1.0) * vv)

# How far down in a hollow between dunes (x, z) is: 1 in the flat bottom, 0 on the slopes and crests.
# Out in a real dune sea the rock shows only there, where the sand has blown away to the hard ground beneath.
func dune_hollow(x: float, z: float) -> float:
	return 1.0 - smoothstep(-0.55, -0.1, dune_shape(x, z))

# The hills before pools are carved into them, shaped further by the biome.
func base_height(x: float, z: float, w: PackedFloat32Array = PackedFloat32Array()) -> float:
	var n := noise.get_noise_2d(x, z)
	var ch := character(x, z)   # each stretch of land's own character (all 0 near the start)
	var a := clampf(ch.x, -1.0, 1.0)
	var bb := clampf(ch.y, -1.0, 1.0)
	var cc := clampf(ch.z, -1.0, 1.0)
	# Forest floor: from nearly level woods to properly hilly ones.
	var vv := variety(x, z)
	var h := clampf(Main.SURFACE_BASE + n * absf(n) * 12.0 * (1.0 + 0.85 * a), Main.SURFACE_BASE - 6.0 - vv, Main.SURFACE_BASE + 4.0 + 2.0 * vv)
	if w.is_empty():
		w = height_biome_weights(x, z)
	if w[0] + w[1] + w[2] + w[3] + w[4] + w[5] <= 0.0:
		return h
	# Desert: rolling dunes. Two dune patterns, one running the other way with a longer swell, mixed in
	# different amounts from place to place; the dunes are low ripples in some deserts and tall in others.
	var dune := dune_shape(x, z, bb, vv)
	h += w[0] * (dune * 4.0 * (1.0 + 0.7 * a) + 1.0)
	# Highlands: raised ridges with steep sides; jagged and tall in some places, low and rolling in others.
	var ridge := 1.0 - 2.0 * absf(ridge_noise.get_noise_2d(x, z))
	var crag := ridge_noise.get_noise_2d(x * 2.7 + 300.0, z * 2.7) * maxf(0.0, cc) * 3.0
	h += w[1] * (9.0 * (1.0 + 0.8 * a) * smoothstep(0.0, 0.25 - 0.1 * maxf(0.0, cc), ridge) + crag)
	# Tundra: flatter ground (some of it gently undulating). Swamp: low and wet, with more open water in
	# some places and more raised hummocks in others. Savanna: wide plains, flat or softly rolling.
	h = lerpf(h, Main.SURFACE_BASE - 1.0, w[2] * (0.7 - 0.3 * maxf(0.0, bb)))
	if w[2] > 0.0:
		h += w[2] * tundra_relief(x, z)
	var hummock := maxf(0.0, -cc) * 1.6 * (0.5 + 0.5 * stand_noise.get_noise_2d(x * 3.0, z * 3.0))
	h = lerpf(h, Main.SURFACE_BASE - 4.5 - 1.2 * a + hummock * 1.5, w[3] * 0.85)
	if w[3] > 0.0:
		var relief := swamp_relief(x, z)
		h += w[3] * relief
		# Deep in the swamp there is no land at all: open water over a drowned floor, with only the trees standing
		# out of it (swamp_flood). The leaf boat is the way across (rafting.gd).
		var flood := swamp_flood(w[3])
		if flood > 0.0:
			h = lerpf(h, Main.SURFACE_BASE + MARSH_LEVEL - SWAMP_DEPTH + relief * 0.3, flood)
	h = lerpf(h, Main.SURFACE_BASE + 0.5, w[4] * (0.92 - 0.3 * maxf(0.0, a)))   # savanna
	h = lerpf(h, Main.SURFACE_BASE + 1.0 + n * 3.0, w[5] * 0.85)   # plains: soft, rolling, open ground
	# Rolling grass hills across the plains: gentle in some stretches, big swells in others.
	h += w[5] * hill_noise.get_noise_2d(x, z) * HILL_HEIGHT * (1.0 + 0.65 * bb)
	return h

# ---------- Tundra ----------
# The tundra is not a flat white sheet. Its ground:
#   polygons  in wide patches, frozen soil cracks into big polygons (about 28 units across), the cracks sunk as shallow
#             trenches lined with sorted stones (surface_kind), the middles a little domed;
#   heaves    low frost humps pushed up by ice in the ground;
#   drifts    long snowdrifts, all lying the same way, carved by the wind;
#   pingos    every so often a big hill with an ice core (pingo_at), some with a collapsed crater on top,
#             and some hollowed into an ice cave (ice_cave_prims).
const DRIFT_ANGLE := 0.6   # the way the wind lays the drifts

# Where the cracked polygons show: in wide patches, with plain snow between.
func polygon_patch(x: float, z: float) -> float:
	return smoothstep(0.0, 0.25, hill_noise.get_noise_2d(x * 0.9 - 4100.0, z * 0.9 + 2700.0))

func tundra_relief(x: float, z: float) -> float:
	var patch := polygon_patch(x, z)
	var crack := polygon_noise.get_noise_2d(x, z) + 1.0       # 0 on a crack, rising toward each middle
	var trench := (1.0 - smoothstep(0.0, 0.12, crack)) * patch
	var dome := smoothstep(0.12, 0.7, crack) * 0.4 * patch
	var heave := maxf(0.0, hill_noise.get_noise_2d(x * 3.5 + 500.0, z * 3.5 - 800.0)) * 2.2
	var ca := cos(DRIFT_ANGLE)
	var sa := sin(DRIFT_ANGLE)
	var along := x * ca + z * sa
	var across := -x * sa + z * ca
	var drift := smoothstep(0.2, 0.6, hill_noise.get_noise_2d(along * 1.4 + 3000.0, across * 4.0)) * 3.0
	return dome + heave + drift - trench * 0.9 + pingo_height(x, z)

# How far into a polygon crack a spot is (1 in the middle of a crack), for the stones.
func tundra_crack(x: float, z: float) -> float:
	return (1.0 - smoothstep(0.0, 0.12, polygon_noise.get_noise_2d(x, z) + 1.0)) * polygon_patch(x, z)

const PINGO_CELL := 340.0
var pingo_cache := {}
var pingo_lock := Mutex.new()

# The pingo in this square of land, if it has one: {x, z, R, H, crater, cave}. Empty when it has none.
func pingo_in(cell: Vector2i) -> Dictionary:
	pingo_lock.lock()
	if pingo_cache.has(cell):
		var got: Dictionary = pingo_cache[cell]
		pingo_lock.unlock()
		return got
	pingo_lock.unlock()
	var rng := cell_rng(cell, 5353)
	var out := {}
	if rng.randf() < 0.55:
		var x := (float(cell.x) + rng.randf_range(0.25, 0.75)) * PINGO_CELL
		var z := (float(cell.y) + rng.randf_range(0.25, 0.75)) * PINGO_CELL
		if biome_weights(x, z)[2] > 0.9 and edge_dist(x, z) > Main.RIVER_WIDTH + 120.0 \
				and Vector2(x, z).distance_to(Main.STORAGE_XZ) > 400.0 \
				and (streams == null or not streams.near(x, z, 70.0)):
			out = {"x": x, "z": z, "R": rng.randf_range(40.0, 60.0), "H": rng.randf_range(13.0, 20.0),
				"crater": rng.randf() < 0.45, "cave": rng.randf() < 0.6}
	pingo_lock.lock()
	pingo_cache[cell] = out
	pingo_lock.unlock()
	return out

func pingo_near(x: float, z: float) -> Dictionary:
	var c := Vector2i(floori(x / PINGO_CELL), floori(z / PINGO_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var pg := pingo_in(c + Vector2i(dx, dz))
			if not pg.is_empty() and Vector2(x - float(pg["x"]), z - float(pg["z"])).length() < float(pg["R"]):
				return pg
	return {}

# The pingo whose land this spot is near (a little past its foot), for the cave and its decorations.
func pingo_near_any(x: float, z: float) -> Dictionary:
	var c := Vector2i(floori(x / PINGO_CELL), floori(z / PINGO_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var pg := pingo_in(c + Vector2i(dx, dz))
			if not pg.is_empty() and Vector2(x - float(pg["x"]), z - float(pg["z"])).length() < float(pg["R"]) + 24.0:
				return pg
	return {}

func pingo_height(x: float, z: float) -> float:
	var pg := pingo_near(x, z)
	if pg.is_empty():
		return 0.0
	var d := Vector2(x - float(pg["x"]), z - float(pg["z"])).length() / float(pg["R"])
	var h := float(pg["H"]) * pow(maxf(0.0, 1.0 - d * d), 1.3)
	if pg["crater"]:
		h -= float(pg["H"]) * 0.35 * (1.0 - smoothstep(0.0, 0.28, d))   # the top has fallen in where the ice melted
	return h

# An ice cave inside a pingo: a wide, low chamber in its heart, reached by a tunnel from its flank.
func ice_cave_prims(pg: Dictionary) -> Array:
	if pg.is_empty() or not pg["cave"]:
		return []
	if pg.has("prims"):
		return pg["prims"]
	var x := float(pg["x"])
	var z := float(pg["z"])
	var R := float(pg["R"])
	var H := float(pg["H"])
	var foot := Main.SURFACE_BASE - 1.0
	var ang := fposmod(x * 0.017 + z * 0.031, TAU)
	var door := Vector2(x, z) + Vector2(cos(ang), sin(ang)) * R * 0.85
	var door_y := base_height(door.x, door.y) - 0.6   # the tunnel's middle just under the ground on the flank, so it opens there
	var mid := Vector3(x, foot + H * 0.3, z)
	var prims := [
		make_chamber(mid, Vector3(R * 0.34, H * 0.24, R * 0.3)),
		make_tunnel(Vector3(door.x, door_y, door.y), Vector3(x + cos(ang) * R * 0.3, foot + H * 0.22, z + sin(ang) * R * 0.3), 2.2),
	]
	pg["prims"] = prims
	pg["mid"] = mid
	return prims

# The swamp's own ups and downs, added on top of its low, wet ground, so it is never one flat sheet:
#   hollows   wide shallow dips (about 50 to 80 units across) where water stands after rain;
#   sloughs   narrow winding channels running between them, in some stretches;
#   tussocks  small raised clumps of sedge and root, a little above the rest.
# Negative values are dips. swamp_dip() says how far down into a dip a spot is (for the mud).
func swamp_relief(x: float, z: float) -> float:
	var hollow := smoothstep(0.12, 0.5, hill_noise.get_noise_2d(x * 2.2 + 900.0, z * 2.2 - 400.0))
	# Channels only wind through some stretches, not everywhere.
	var runs := smoothstep(0.05, 0.35, hill_noise.get_noise_2d(x * 0.8 - 2100.0, z * 0.8 + 1300.0))
	var slough := (1.0 - smoothstep(0.02, 0.06, absf(moist_noise.get_noise_2d(x * 5.0 - 700.0, z * 5.0 + 250.0)))) * runs
	var tussock := maxf(0.0, pocket_noise.get_noise_2d(x * 0.7 + 300.0, z * 0.7 - 120.0)) * (1.0 - hollow) * (1.0 - slough)
	return -hollow * 3.4 - slough * 2.2 + tussock * 1.0

func swamp_dip(x: float, z: float) -> float:
	return clampf(-swamp_relief(x, z) / 2.0, 0.0, 1.0)

# How far under the water the swamp's ground has gone, from its swamp weight: none at its edges (banks, tussocks,
# hollows as before), all of it in its heart, where the floor lies SWAMP_DEPTH under the water: too deep to wade.
const SWAMP_DEPTH := 3.0
const FLOOD_FROM := 0.3
const FLOOD_FULL := 0.55
func swamp_flood(w_swamp: float) -> float:
	return smoothstep(FLOOD_FROM, FLOOD_FULL, w_swamp)

# Under the swamp's open water here (nothing that stands on land goes here: content.gd inland).
func swamp_flooded(x: float, z: float) -> bool:
	if biome_weights(x, z)[3] < FLOOD_FROM:
		return false
	return ground_height(x, z) < marsh_level_at(x, z) - 0.2

# How much thickets and thin patches show here: full where the land's character changes, half strength
# inside that from about 450 units out (only trees and undergrowth, never the ground's shape), and none
# round the spawn.
func stand_weight(x: float, z: float) -> float:
	var d := Vector2(x - Main.STORAGE_XZ.x, z - Main.STORAGE_XZ.y).length()
	return maxf(variety(x, z), 0.5 * smoothstep(450.0, 900.0, d))

# How thick the trees grow here, from about 0.15 (thin, open ground) to 1.8 (a dense stand). 1 round the
# spawn. Changes over a couple of hundred units, so within one woodland you walk through thickets, thin
# patches and back again.
func stand_density(x: float, z: float) -> float:
	var dry := 1.0 - ARID_THIN * smoothstep(0.02, 0.22, aridity(x, z))
	return woods_density(x, z) * dry

func woods_density(x: float, z: float) -> float:
	var v := stand_weight(x, z)
	if v <= 0.0:
		return 1.0
	var s := stand_noise.get_noise_2d(x, z) * 1.6
	var d := 1.0
	if s > 0.0:
		d = 1.0 + smoothstep(0.15, 0.6, s) * 0.8
	else:
		d = 1.0 - smoothstep(0.1, 0.65, -s) * 0.85
	return lerpf(1.0, d, v)

# Woods thin out toward the desert: the land beside the dunes is dry, so the pines on the highlands (and the
# trees of any other biome) give way to bare slopes over several hundred units, instead of a dense conifer
# forest standing right at the edge of the sand. aridity() is how much desert lies around a spot (0..1): the
# share of desert among points out to ARID_REACH, read off a coarse grid and blended between its corners so it
# changes smoothly. The desert itself is not thinned (its Joshua trees and palms keep their own density).
# stand_density() carries it, so the real trees, the undergrowth and the far stand-ins all agree.
const ARID_THIN := 0.96
const ARID_CELL := 160.0
const ARID_REACH := 1000.0
var arid_cache := {}

func aridity(x: float, z: float) -> float:
	if biome_at(x, z) == Main.DESERT:
		return 0.0
	var gx := x / ARID_CELL
	var gz := z / ARID_CELL
	var ix := floori(gx)
	var iz := floori(gz)
	var fx := gx - float(ix)
	var fz := gz - float(iz)
	var a := lerpf(arid_corner(ix, iz), arid_corner(ix + 1, iz), fx)
	var b := lerpf(arid_corner(ix, iz + 1), arid_corner(ix + 1, iz + 1), fx)
	return lerpf(a, b, fz)

func arid_corner(ix: int, iz: int) -> float:
	var key := Vector2i(ix, iz)
	if arid_cache.has(key):
		return arid_cache[key]
	var c := Vector2(float(ix), float(iz)) * ARID_CELL
	var hits := 0.0
	var total := 0.0
	for ring in [0.0, ARID_REACH * 0.25, ARID_REACH * 0.55, ARID_REACH]:
		var count := 1 if ring == 0.0 else 8
		var wgt := 1.0 - 0.5 * float(ring) / ARID_REACH   # nearer desert counts more
		for k in count:
			var a := TAU * (float(k) + 0.5 * float(ring > ARID_REACH * 0.5)) / float(count)
			var q := c + Vector2(cos(a), sin(a)) * float(ring)
			total += wgt
			if biome_at(q.x, q.y) == Main.DESERT:
				hits += wgt
	var v := hits / total
	arid_cache[key] = v
	return v

# How far inside the world's edge a spot is. 0 at the very edge.
func edge_dist(x: float, z: float) -> float:
	return float(Main.HALF) - maxf(absf(x), absf(z))

# The real ground height. Around each pool the ground is flattened to a level rim,
# then a shallow bowl is pressed into the middle of it.
const ANTLION_RADIUS := 5.5
const ANTLION_DEPTH := 2.2

func antlion_candidate(key: Vector2i) -> Vector2:
	var roll := hash(Vector3i(key.x, key.y, 19741)) & 0x7fffffff
	if roll % 10 >= 2:
		return Vector2.INF
	var hx := hash(Vector3i(key.x, key.y, 19742)) & 0x7fffffff
	var hz := hash(Vector3i(key.x, key.y, 19743)) & 0x7fffffff
	return Vector2(key) * Main.REGION_SIZE + Vector2(8.0 + float(hx % 1600) / 100.0, 8.0 + float(hz % 1600) / 100.0)

func antlion_site(key: Vector2i) -> Vector2:
	var site := antlion_candidate(key)
	if site == Vector2.INF or biome_at(site.x, site.y) != Main.DESERT:
		return Vector2.INF
	if edge_dist(site.x, site.y) < float(Main.HALF - Main.LAND) + ANTLION_RADIUS:
		return Vector2.INF
	if streams != null and streams.near(site.x, site.y, ANTLION_RADIUS + 2.0):
		return Vector2.INF
	if near_pool(site.x, site.y, 2.0):
		return Vector2.INF
	return site

# ---------- The fighting ground round a stone circle ----------
# The highlands relic stands in a ring of standing stones, guarded by the Keeper of the Stones (content.gd
# region_relic). The ground round it is levelled into a wide, flat fighting ground: flat out to ARENA_FLAT from the
# circle's middle, easing back into the hills by ARENA_EDGE. The ground is built on worker threads before any of the
# relic's own checks can run, so this works the spot out the same way content.gd relic_spot does, from the region's
# own dice, and keeps only what is safe to read from any thread (biome, river, pools). Content only ever puts a circle
# where there is a fighting ground (relic_spot asks arena_at), so every circle stands on one.
const ARENA_FLAT := 40.0
const ARENA_EDGE := 58.0
var arena_cache := {}
var arena_lock := Mutex.new()

# Vector3(x, z, level) of the fighting ground in region `key`, or Vector3.INF if it has none.
func arena_at(key: Vector2i) -> Vector3:
	arena_lock.lock()
	var cached = arena_cache.get(key)
	arena_lock.unlock()
	if cached != null:
		return cached
	var out := Vector3.INF
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) ^ 77041   # the same dice as content.gd relic_spot
	if rng.randf() <= Content.RELIC_CHANCE:
		var lo := Vector2(key) * Main.REGION_SIZE
		var x := rng.randf_range(lo.x + 6.0, lo.x + Main.REGION_SIZE - 6.0)
		var z := rng.randf_range(lo.y + 6.0, lo.y + Main.REGION_SIZE - 6.0)
		if biome_at(x, z) == Main.HIGHLANDS and edge_dist(x, z) > float(Main.HALF - Main.LAND) + ARENA_EDGE \
				and (streams == null or not streams.near(x, z, ARENA_EDGE)) and not near_pool(x, z, ARENA_EDGE):
			out = Vector3(x, z, base_height(x, z))
	arena_lock.lock()
	arena_cache[key] = out
	arena_lock.unlock()
	return out

# The fighting grounds that could reach into a block of ARENA_BLOCK x ARENA_BLOCK regions, worked out once per block:
# the ground height is asked for constantly, and nearly every block has none.
const ARENA_BLOCK := 4
var arena_blocks := {}

func arenas_near(x: float, z: float) -> Array:
	var span := Main.REGION_SIZE * ARENA_BLOCK
	var b := Vector2i(floori(x / span), floori(z / span))
	arena_lock.lock()
	var cached = arena_blocks.get(b)
	arena_lock.unlock()
	if cached != null:
		return cached
	var list := []
	var reach := ceili(ARENA_EDGE / Main.REGION_SIZE)
	for kx in range(b.x * ARENA_BLOCK - reach, (b.x + 1) * ARENA_BLOCK + reach):
		for kz in range(b.y * ARENA_BLOCK - reach, (b.y + 1) * ARENA_BLOCK + reach):
			var a := arena_at(Vector2i(kx, kz))
			if a != Vector3.INF:
				list.append(a)
	arena_lock.lock()
	arena_blocks[b] = list
	arena_lock.unlock()
	return list

func flatten_arena(x: float, z: float, h: float) -> float:
	for a: Vector3 in arenas_near(x, z):
		var d := Vector2(x - a.x, z - a.y).length()
		if d < ARENA_EDGE:
			h = lerpf(h, a.z, 1.0 - smoothstep(ARENA_FLAT, ARENA_EDGE, d))
	return h

func ground_height(x: float, z: float, w: PackedFloat32Array = PackedFloat32Array()) -> float:
	var h := flatten_arena(x, z, base_height(x, z, w))
	for p in pools_at(x, z):
		var px: float = p["x"]
		var pz: float = p["z"]
		var r: float = p["radius"]
		var d := pool_dist(p, x, z)
		if d > r * 1.9:
			continue
		var flat := 1.0 - smoothstep(r, r * 1.9, d)
		h = lerpf(h, float(p["rim"]), flat)
		var deep_from := 0.45 if p.get("lake", false) else 0.3   # lakes keep their full depth over a wider middle, room for the big fish
		h -= float(p["depth"]) * (1.0 - smoothstep(r * deep_from, r, d))
		if p.has("island"):
			# An island: a low mound rising out of the lake, its top a little above the water.
			var isl: Vector3 = p["island"]
			var di := Vector2(x - isl.x, z - isl.z).length()
			var top := float(p["level0"]) + 1.2 + 0.6 * smoothstep(isl.y, 0.0, di)
			h = lerpf(h, maxf(h, top), 1.0 - smoothstep(isl.y * 0.7, isl.y * 1.6, di))

	# The long rivers cut their channels through the land.
	if streams != null:
		h = streams.carve(x, z, h)

	# The river runs all the way around the edge, with a high wall of ground on its far side.
	var e := edge_dist(x, z)
	if e < Main.RIVER_WIDTH + 8.0:
		var channel := 1.0 - smoothstep(5.0, 10.0, absf(e - Main.RIVER_CENTER))
		h = lerpf(h, Main.RIVER_BED_Y, channel)
		h += 14.0 * (1.0 - smoothstep(0.0, 4.0, e))
	var key := Vector2i(floori(x / Main.REGION_SIZE), floori(z / Main.REGION_SIZE))
	var candidate := antlion_candidate(key)
	if candidate != Vector2.INF:
		var distance := candidate.distance_to(Vector2(x, z))
		if distance < ANTLION_RADIUS and antlion_site(key) != Vector2.INF:
			h -= ANTLION_DEPTH * pow(1.0 - distance / ANTLION_RADIUS, 1.2)
	return h

# What the very top layer of ground is made of at this spot.
func surface_kind(x: float, z: float, w: PackedFloat32Array = PackedFloat32Array()) -> int:
	var e := edge_dist(x, z)
	if e < Main.RIVER_WIDTH - 1.0:
		return Blocks.MUD    # riverbed
	if e < Main.RIVER_WIDTH + 6.0:
		return Blocks.SAND   # banks
	if streams != null:
		var sk := streams.surface(x, z)
		if sk >= 0:
			return sk   # a long river's bed and banks
	for p in pools_at(x, z):
		var px: float = p["x"]
		var pz: float = p["z"]
		var r: float = p["radius"]
		var d := pool_dist(p, x, z)
		if p.get("lake", false):
			var lt := LakeTypes.of(p)
			var shores: Array = lt["shores"]
			if p.has("island"):
				var isl: Vector3 = p["island"]
				var di := Vector2(x - isl.x, z - isl.z).length()
				if di < isl.y * 0.75:
					return Blocks.GRASS if lt["shores"][0] != Blocks.SAND else Blocks.SAND   # the island's top
				if di < isl.y * 1.05:
					return int(shores[0])   # its shore
			if d < r * 0.8:
				# The lake bed: sand and gravel in the shallows, where waves wash the silt away, then patches of
				# sand on silt, then soft dark silt in the deep with the odd gravel bar. Stony lakes are stony all
				# the way down; bog lakes and waterholes are silt nearly everywhere.
				var pn := patch_noise2.get_noise_2d(x, z)
				var kind := str(p.get("type", "clear"))
				if kind == "tarn" or kind == "icy":
					return Blocks.STONE if pn > 0.4 else Blocks.GRAVEL
				if kind == "bog" or kind == "waterhole":
					return Blocks.SAND if pn > 0.65 and d > r * 0.6 else Blocks.MUD
				if d > r * 0.64:
					return Blocks.GRAVEL if pn > 0.3 else Blocks.SAND
				if d > r * 0.42:
					return Blocks.SAND if pn > 0.15 else Blocks.MUD
				return Blocks.GRAVEL if pn > 0.6 else Blocks.MUD
			# The bank: its kind's shore, the materials mixed in stretches round the lake, wider for sandy
			# oases and muddy waterholes.
			var reach := 0.97 if shores[0] == Blocks.SAND or shores[0] == Blocks.MUD and shores.size() == 1 else 0.88
			if d < r * reach:
				var ang := atan2(z - float(p["z"]), x - float(p["x"]))
				var pick := int(floor((sin(ang * 3.0 + float(p["x"]) * 0.01) * 0.5 + 0.5 + 0.3 * patch_noise2.get_noise_2d(x * 2.0, z * 2.0)) * float(shores.size()) * 0.999))
				return int(shores[clampi(pick, 0, shores.size() - 1)])
			continue
		if d < r * 1.1:
			return Blocks.MUD
		if d < r * 1.5:
			return Blocks.SAND
	match biome_of_weights(w) if not w.is_empty() else biome_at(x, z):
		Main.DESERT:
			return Blocks.GRAVEL if patch_noise2.get_noise_2d(x, z) > 0.5 else Blocks.SAND
		Main.HIGHLANDS:
			# Upland moor: rough turf with patches of tawny tussock grass, in the hollows and on the gentler
			# ground, broken by bare rock outcrops and aprons of scree (gravel) round them.
			var moor := patch_noise.get_noise_2d(x * 0.6, z * 0.6)
			var pn2 := patch_noise2.get_noise_2d(x, z)
			if moor < -0.12:
				return Blocks.DRY_GRASS if pn2 > 0.35 else Blocks.GRASS
			if moor < 0.05 and pn2 < 0.0:
				return Blocks.GRAVEL
			return Blocks.GRAVEL if pn2 > 0.1 else Blocks.STONE
		Main.TUNDRA:
			if tundra_crack(x, z) > 0.45:
				return Blocks.GRAVEL   # sorted stones line the polygon cracks
			return Blocks.GRAVEL if patch_noise2.get_noise_2d(x, z) > 0.55 else Blocks.SNOW
		Main.SWAMP:
			if swamp_dip(x, z) > 0.45:
				return Blocks.MUD   # the bottoms of the hollows and sloughs are bare mud
			return Blocks.GRASS if patch_noise.get_noise_2d(x, z) > 0.0 else Blocks.MUD
		Main.SAVANNA:
			return Blocks.CLAY if patch_noise2.get_noise_2d(x, z) > 0.45 else Blocks.DRY_GRASS
		Main.PLAINS:
			return Blocks.MEADOW   # short, fresh turf all over the rolling hills
	# Forest ground is all grass. Loose sand, clay and gravel patches used to dot it, but their stepped square edges
	# stood out against the soft green turf, so they were removed. Sand stays at lakes, rivers and in the desert.
	return Blocks.GRASS

# Ground height and surface kind for every spot in one column, worked out once.
func gen_column_cache(col: Vector2i) -> Dictionary:
	var size := Chunk.SIZE
	var hs := PackedFloat32Array()
	var ks := PackedInt32Array()
	hs.resize(size * size)
	ks.resize(size * size)
	var top := -1000.0
	var low := 1000.0
	var height_corners := height_weight_corners(col.x * size, col.y * size)
	for lx in size:
		for lz in size:
			var x := col.x * size + lx
			var z := col.y * size + lz
			var w := biome_weights(x, z)
			var gh := ground_height(x, z, height_biome_weights(x, z, height_corners))
			hs[lx * size + lz] = gh
			ks[lx * size + lz] = surface_kind(x, z, w)
			top = maxf(top, gh)
			low = minf(low, gh)
	return {"h": hs, "k": ks, "max": top, "min": low}

func shallow_layer(col: Vector2i, cache: Dictionary) -> int:
	var margin := Main.DEEP_SHALLOW
	var mx := (float(col.x) + 0.5) * Chunk.SIZE
	var mz := (float(col.y) + 0.5) * Chunk.SIZE
	var ms := mound_site(Vector2i(floori(mx / Main.MOUND_CELL), floori(mz / Main.MOUND_CELL)))
	if not ms.is_empty() and Vector2(mx - float(ms["x"]), mz - float(ms["z"])).length() < float(ms["R"]) + 60.0:
		margin = Main.DEEP_NEAR_MOUND
	for rs: Vector2 in rival_sites:
		if Vector2(mx, mz).distance_to(rs) < 60.0:
			margin = Main.DEEP_NEAR_MOUND   # the red ants live down there too
			break
	return clampi(floori((float(cache["min"]) - margin) / Chunk.SIZE), Main.CY_MIN, Main.HEIGHT_CHUNKS - 1)

# Filling a chunk from the height function is split in three so the heavy middle part can run on a worker thread:
#   prepare_chunk (main thread): looks up the pockets and mounds that touch the chunk. These use caches that fill in
#                 the first time they are asked, which is not safe from two threads at once.
#   compute_chunk (any thread): the voxel loop. It only reads fixed noise and the lists made by prepare_chunk, and builds
#                 a brand new Chunk, touching nothing shared. Returns [chunk or null, all voxels solid].
#   commit_chunk  (main thread): puts the finished chunk into the world.
# Chunks that are all open air are never created, so the empty sky costs nothing.
func prepare_chunk(cpos: Vector3i, cache: Dictionary) -> Dictionary:
	var origin := cpos * Chunk.SIZE
	var near := pockets_near_chunk(cpos)
	var mound := mounds_near_chunk(cpos)
	var cones: Array = mound.get("cones", [])
	if cones.is_empty() and float(origin.y) - 1.0 > float(cache["max"]):
		return {}   # all open sky
	# The worker threads get their own copies. The water code keeps adding fields to the live pocket
	# records on the main thread (its mesh, rebuild flags...), and a dictionary that grows while another
	# thread reads it can briefly lose keys: that was the "Invalid access to 'rmin'" (and 'x') error.
	var rprims := []
	if not rival_prims.is_empty():
		var lo := Vector3(origin)
		var hi := lo + Vector3.ONE * Chunk.SIZE
		for pr in rival_prims:
			if aabb_hits(pr["lo"], pr["hi"], lo, hi):
				rprims.append(pr)
	var iprims := []
	var cmid := Vector3(origin) + Vector3.ONE * float(Chunk.SIZE) * 0.5
	var pg := pingo_near_any(cmid.x, cmid.z)
	if not pg.is_empty():
		var lo2 := Vector3(origin)
		var hi2 := lo2 + Vector3.ONE * Chunk.SIZE
		for pr in ice_cave_prims(pg):
			if aabb_hits(pr["lo"], pr["hi"], lo2, hi2):
				iprims.append(pr)
	return {"cpos": cpos, "near": snapshot(near), "cones": snapshot(cones), "prims": snapshot(mound.get("prims", [])), "dead": mound.get("dead", false), "rprims": snapshot(rprims), "iprims": snapshot(iprims)}

static func snapshot(list: Array) -> Array:
	var out := []
	for d in list:
		out.append((d as Dictionary).duplicate() if d is Dictionary else d)
	return out

func compute_chunk(job: Dictionary, cache: Dictionary) -> Array:
	var cpos: Vector3i = job["cpos"]
	var size := Chunk.SIZE
	var origin := cpos * size
	var near: Array = job["near"]
	var cones: Array = job["cones"]
	var prims: Array = job["prims"]
	var rprims: Array = job.get("rprims", [])
	var iprims: Array = job.get("iprims", [])
	var dead_mound: bool = job["dead"]
	var chunk: Chunk = null
	var all_solid := true   # stays true while every voxel in this chunk is fully solid
	# The deep earth and the caves change slowly, so their noise is sampled once per 2x2x2 block of voxels, not once per voxel.
	var blk := size / 2
	var blk_have := PackedByteArray()
	var blk_a := PackedFloat32Array()
	var blk_b := PackedFloat32Array()
	var blk_p := PackedFloat32Array()
	var blk_c := PackedFloat32Array()
	blk_have.resize(blk * blk * blk)
	blk_a.resize(blk * blk * blk)
	blk_b.resize(blk * blk * blk)
	blk_p.resize(blk * blk * blk)
	blk_c.resize(blk * blk * blk)
	var hs: PackedFloat32Array = cache["h"]
	var ks: PackedInt32Array = cache["k"]
	for lx in size:
		for lz in size:
			var x := origin.x + lx
			var z := origin.z + lz
			var h := hs[lx * size + lz]
			var kind := ks[lx * size + lz]
			var under := kind if (kind != Blocks.GRASS and kind != Blocks.MEADOW and kind != Blocks.SNOW and kind != Blocks.DRY_GRASS) else Blocks.DIRT
			var apron := NAN   # worked out when first needed (apron_at)
			for ly in size:
				var y := origin.y + ly
				var depth := h - y
				var in_mound := false
				var md_best := -INF
				for cn in cones:
					md_best = mound_join(md_best, cone_depth(cn, x, y, z))
				if md_best > -3.0 and md_best < 3.0:
					md_best += mound_lumps(x, y, z)   # only near the surface: deeper in or farther out they change nothing
				if md_best > depth:
					depth = md_best
					in_mound = true
				if depth <= -1.0:
					all_solid = false
					continue   # open air; a new chunk already starts as air
				if chunk == null:
					chunk = Chunk.new()
				var dens := clampf(depth, -1.0, 1.0)
				var mat := Blocks.AIR
				var bi := (lx >> 1) + (lz >> 1) * blk + (ly >> 1) * blk * blk
				if depth >= 12.0 and not in_mound and blk_have[bi] == 0:
					var sx := float(origin.x + (lx & ~1)) + 1.0
					var sy := float(origin.y + (ly & ~1)) + 1.0
					var sz := float(origin.z + (lz & ~1)) + 1.0
					blk_a[bi] = soil_noise.get_noise_3d(sx, sy, sz)
					blk_b[bi] = soil_noise2.get_noise_3d(sx, sy, sz)
					blk_p[bi] = pocket_noise.get_noise_3d(sx, sy, sz)
					blk_c[bi] = cave_noise.get_noise_3d(sx, sy * 1.6, sz)
					blk_have[bi] = 1
				if depth > 0.0:
					if in_mound:
						mat = Blocks.DEAD_MOUND if dead_mound else Blocks.MOUND
					elif depth >= 12.0:
						# Deep ground: the same rules as soil_at, from the block's noise.
						if depth < 30.0 and blk_p[bi] > 0.45:
							mat = Blocks.CLAY
						elif blk_b[bi] > 0.6:
							mat = Blocks.GRAVEL
						elif blk_a[bi] > 0.55:
							mat = Blocks.CHALK
						else:
							mat = Blocks.STONE
					else:
						mat = soil_at(x, y, z, depth, kind, under)
						# Round a mound's foot, a ragged apron of the same chewed earth spills onto the ground, so the
						# mound grows out of it instead of standing on the grass with a hard, blocky edge.
						if not cones.is_empty() and depth < 4.0:
							if is_nan(apron):
								apron = apron_at(cones, x, h, z)
							if apron > 0.0:
								mat = Blocks.DEAD_MOUND if dead_mound else Blocks.MOUND

				# Water pockets: carve a cavity, and stain the earth around it dark and damp.
				var damp := false
				for p in near:
					var q: Vector3 = (Vector3(x, y, z) - p["pos"]) / p["radii"]
					var sdf: float = (q.length() - 1.0) * float(p["rmin"])
					if sdf < dens:
						dens = clampf(sdf, -1.0, 1.0)
					if sdf < 2.5:
						damp = true
				if damp and dens > 0.0:
					mat = Blocks.MUD

				# Caves: random pockets of air deep underground, wide and low, never open to the surface.
				if not in_mound and depth > 10.0 and y > World.BEDROCK_Y + 4:
					# Most of the ground is nowhere near a cave, which the block's rough value shows, so only look closely near one.
					if depth < 12.0 or blk_c[bi] > Main.CAVE_THRESHOLD - 0.25:
						var cave_n := cave_noise.get_noise_3d(float(x), float(y) * 1.6, float(z))
						if cave_n > Main.CAVE_THRESHOLD:
							dens = minf(dens, clampf((Main.CAVE_THRESHOLD - cave_n) * 14.0, -1.0, 1.0))

				# Termite tunnels and chambers: carved out, with chewed mound earth for walls.
				for pr in prims:
					var sdf2 := prim_sdf(pr, x, y, z)
					if sdf2 < dens:
						dens = clampf(sdf2, -1.0, 1.0)
					if sdf2 < 1.8 and dens > 0.0:
						mat = Blocks.DEAD_MOUND if dead_mound else Blocks.MOUND

				# The red ants' nest: tunnels and chambers dug into the plain soil, with packed earth walls.
				for pr in rprims:
					var sdf3 := prim_sdf(pr, x, y, z)
					if sdf3 < dens:
						dens = clampf(sdf3, -1.0, 1.0)
					if sdf3 < 1.2 and dens > 0.0 and mat != Blocks.STONE:
						mat = Blocks.DIRT

				# Ice caves inside the pingos: carved out, with packed snow and ice for walls.
				for pr in iprims:
					var sdf4 := prim_sdf(pr, x, y, z)
					if sdf4 < dens:
						dens = clampf(sdf4, -1.0, 1.0)
					if sdf4 < 1.5 and dens > 0.0:
						mat = Blocks.SNOW

				if dens < 1.0:
					all_solid = false
				var vi := lx + lz * size + ly * size * size   # straight into the chunk's arrays, no bounds checks
				chunk.density[vi] = dens
				chunk.material[vi] = mat
	return [chunk, all_solid and chunk != null]

func commit_chunk(cpos: Vector3i, res: Array) -> void:
	var chunk: Chunk = res[0]
	if chunk == null:
		return
	if not world.chunks.has(cpos):   # never replace ground that something has already changed
		world.chunks[cpos] = chunk
	if res[1]:
		solid_chunks[cpos] = true

# All three steps in a row on this thread.
func fill_chunk(cpos: Vector3i, cache: Dictionary) -> void:
	var job := prepare_chunk(cpos, cache)
	if not job.is_empty():
		commit_chunk(cpos, compute_chunk(job, cache))

func is_buried_solid(cpos: Vector3i) -> bool:
	if not solid_chunks.has(cpos):
		return false
	for oy in range(-1, 2):
		for oz in range(-1, 2):
			for ox in range(-1, 2):
				var n := cpos + Vector3i(ox, oy, oz)
				if n.y < Main.CY_MIN:
					continue   # below the bottom of the world: nobody sees that side
				if not solid_chunks.has(n):
					return false
	return true

# ---------- Termite mounds ----------
# The world is split into big squares. Each may hold one mound, decided from the square's own
# number the first time anything looks there. A mound is a tapered tower of mound earth,
# hollowed out inside by tunnels and chambers, with the queen's cell deep underground.
# The shapes are worked out here as simple solids and hollows; fill_chunk builds them in.
#
# The outside is rolled from its own dice (dress_mound), so every mound's inside is laid out exactly as before. It is
# modelled on the cathedral mounds of Macrotermes: a broad, buttressed base (the old dome, which the rooms are sized
# to, so it never comes in) out of which rises a tall main chimney, a little off centre, with a few lesser spires
# fused round it on the shoulders. Everything is fluted with vertical ridges and grooves where the rain runs down,
# and ringed with the bulges of each season's building (MOUND_RINGS); the parts melt into each other (mound_join)
# instead of meeting in creases, and the foot spreads into buttresses and a skirt of spoil. Lumps and drips of
# chewed earth cover it all (mound_lumps). The tips are rounded: termites close their chimneys.
const MOUND_TAPER := 0.5        # the main body's dome
const SPIRE_TAPER := 1.3        # (older mounds' spires; kept for the far view of saved worlds)
const TOWER_TAPER := 0.8        # the main chimney and the spires: thick for most of their height, then rounding off
const TOWER_HEIGHT := 2.0       # the main chimney's top, in the old dome's heights above its buried foot
const TOWER_WIDTH := 0.46       # its radius at the foot, as a share of the body's
const MOUND_RINGS := 0.1        # how far the bulges of each season's building stand out, as a share of the radius
const MOUND_BLEND := 3.0        # how far apart two parts start to melt into each other
const RIDGE_SPACING := 6.5      # how far apart the main body's ridges are where it leaves the ground
const MOUND_LUMP := 1.3         # how far the lumps of chewed earth stand out
const MOUND_LOOK_SALT := 7121

func mound_at_cell(cell: Vector2i) -> Dictionary:
	if not mound_cells.has(cell):
		mound_cells[cell] = gen_mound_cell(cell)
	return mound_cells[cell]

func mound_near(x: float, z: float) -> Dictionary:
	return mound_at_cell(Vector2i(floori(x / Main.MOUND_CELL), floori(z / Main.MOUND_CELL)))

# Is this spot on or close to a mound? Used to keep trees, grass and so on off it.
func near_mound(x: float, z: float, margin: float) -> bool:
	var mnd := mound_near(x, z)
	if mnd.is_empty():
		return false
	return Vector2(x - float(mnd["x"]), z - float(mnd["z"])).length() < float(mnd["R"]) + margin + 6.0

# The mound whose shapes could touch this chunk (a mound always fits inside its own square).
func mounds_near_chunk(cpos: Vector3i) -> Dictionary:
	var mnd := mound_at_cell(Vector2i(floori(float(cpos.x * Chunk.SIZE) / Main.MOUND_CELL), floori(float(cpos.z * Chunk.SIZE) / Main.MOUND_CELL)))
	if mnd.is_empty():
		return {}
	var lo := Vector3(cpos * Chunk.SIZE)
	var hi := lo + Vector3.ONE * Chunk.SIZE
	var cones := []
	var spill := Vector3(1, 0, 1) * (APRON_REACH + APRON_RAGGED + 1.0)   # (its apron reaches past its own box)
	for cn in mnd["cones"]:
		if aabb_hits(cn["lo"] - spill, cn["hi"] + spill, lo, hi):
			cones.append(cn)
	var prims := []
	for pr in mnd["prims"]:
		if aabb_hits(pr["lo"], pr["hi"], lo, hi):
			prims.append(pr)
	if cones.is_empty() and prims.is_empty():
		return {}
	return {"cones": cones, "prims": prims, "dead": mnd["dead"]}

func aabb_hits(a_lo: Vector3, a_hi: Vector3, b_lo: Vector3, b_hi: Vector3) -> bool:
	return a_lo.x <= b_hi.x and a_hi.x >= b_lo.x and a_lo.y <= b_hi.y and a_hi.y >= b_lo.y and a_lo.z <= b_hi.z and a_hi.z >= b_lo.z

# How far inside a mound's body or one of its spires this point is (negative outside, -2 for "not near").
func cone_depth(cn: Dictionary, x: float, y: float, z: float, any_distance := false) -> float:
	var yr := y - float(cn["y0"])
	var hh := float(cn["H"])
	if any_distance:
		yr = clampf(yr, 0.0, hh)   # (for the apron: how far out from the foot, wherever the ground is)
	elif yr < 0.0 or yr > hh:
		return -2.0
	var lean: Vector2 = cn.get("lean", Vector2.ZERO)
	var dx := x - float(cn["x"]) - lean.x * yr
	var dz := z - float(cn["z"]) - lean.y * yr
	var rr2 := dx * dx + dz * dz
	var rmax := float(cn["rmax"])
	if rr2 > rmax * rmax and not any_distance:
		return -2.0
	var t := 1.0 - yr / hh   # 1 at the foot, 0 at the top
	var r0 := float(cn["R"])
	var spire: bool = cn.get("spire", false)
	var rad: float
	if cn.get("tower", false):
		# A chimney: nearly straight-sided low down, then rounding over to a closed, blunt top.
		rad = r0 * pow(t, TOWER_TAPER) * (0.82 + 0.18 * t)
		rad = maxf(rad, 2.0 * sqrt(clampf(t * 5.0, 0.0, 1.0)))   # never thinner than the ground can show, rounded off
		var ph := float(cn.get("phase", 0.0))
		rad *= 1.0 + MOUND_RINGS * (0.6 * sin(yr * 0.42 + ph * 3.0) + 0.4 * sin(yr * 0.97 + ph * 7.0))   # a season's building each
	elif spire:
		var rim := float(cn.get("rim", 0.0))
		rad = rim + (r0 - rim) * pow(t, SPIRE_TAPER)
	else:
		rad = r0 * pow(t, MOUND_TAPER)
	var n := int(cn.get("ridges", 0))
	if n > 0:
		var phase := float(cn["phase"])
		var ang := atan2(dz, dx) + 0.2 * sin(yr * 0.19 + phase)   # the ridges wander a little on their way down
		var ridge := absf(sin(ang * float(n) * 0.5 + phase))      # round-backed ridges between sharp grooves
		var grow := rad * float(cn["ridge_k"]) * (0.35 + 0.65 * t) * ridge
		if not spire:
			grow += r0 * float(cn["lobe_k"]) * t * t * (0.5 + 0.5 * sin(ang * float(cn["lobes"]) + phase * 2.3))   # buttresses
			grow += float(cn["flare"]) * (1.0 - smoothstep(0.0, 4.5, yr - 8.0))   # the skirt of spoil at the ground
		rad += grow
	return rad - sqrt(rr2)

# The spilled earth round a mound's foot: positive within the apron, which reaches out APRON_REACH from the foot
# (give or take APRON_RAGGED, with the noise, so its edge wanders like real spoil), thinning to bare grass.
const APRON_REACH := 2.6
const APRON_RAGGED := 1.6
func apron_at(cones: Array, x: float, h: float, z: float) -> float:
	var gap := -INF   # how far inside the nearest part's foot (negative: outside it)
	for cn in cones:
		if cn.get("tower", false) or cn.get("spire", false):
			continue   # chimneys and spires stand on the mound, not on the ground
		gap = maxf(gap, cone_depth(cn, x, h, z, true))
	if gap == -INF:
		return -1.0
	var ragged := mound_noise.get_noise_2d(x * 1.7 + 311.0, z * 1.7 - 97.0)
	return gap + APRON_REACH + APRON_RAGGED * ragged

# Lumps and drips of chewed earth on a mound's outside, as extra depth: always outward, so no room inside comes any
# nearer the air. Read by the chunk workers; the noise is only ever read.
func mound_lumps(x: float, y: float, z: float) -> float:
	var lump := mound_noise.get_noise_3d(x, y, z)
	var drip := mound_noise.get_noise_3d(x * 2.1 + 57.0, y * 0.4, z * 2.1)   # stretched up and down
	return MOUND_LUMP * clampf(0.45 + 0.6 * lump + 0.35 * drip, 0.0, 1.0)

static func mound_lump_noise() -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = 9191
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.15
	n.fractal_octaves = 2
	n.fractal_gain = 0.4
	return n

# The union of two parts of a mound, melted together where they meet instead of meeting in a crease. -2 means
# "not near this part" (cone_depth), which must not swell the other.
static func mound_join(a: float, b: float) -> float:
	if a <= -1.9 or b <= -1.9:
		return maxf(a, b)
	var h := maxf(MOUND_BLEND - absf(a - b), 0.0) / MOUND_BLEND
	return maxf(a, b) + h * h * MOUND_BLEND * 0.25

# Distance to a hollow (negative inside it): an egg-shaped chamber or a round tunnel.
func prim_sdf(p: Dictionary, x: float, y: float, z: float) -> float:
	var c: Vector3 = p["c"]
	if int(p["t"]) == 0:
		var r: Vector3 = p["r"]
		var q := Vector3((x - c.x) / r.x, (y - c.y) / r.y, (z - c.z) / r.z)
		return (q.length() - 1.0) * float(p["rmin"])
	var b: Vector3 = p["b"]
	var pa := Vector3(x, y, z) - c
	var ba := b - c
	var h := clampf(pa.dot(ba) / float(p["len2"]), 0.0, 1.0)
	return (pa - ba * h).length() - float(p["rad"])

func make_chamber(c: Vector3, r: Vector3) -> Dictionary:
	var pad := 4.0
	return {"t": 0, "c": c, "r": r, "rmin": minf(r.x, minf(r.y, r.z)),
		"lo": c - r - Vector3.ONE * pad, "hi": c + r + Vector3.ONE * pad}

func make_tunnel(a: Vector3, b: Vector3, rad: float) -> Dictionary:
	var pad := rad + 3.0
	return {"t": 1, "c": a, "b": b, "rad": rad, "len2": maxf(a.distance_squared_to(b), 0.001),
		"lo": Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z)) - Vector3.ONE * pad,
		"hi": Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z)) + Vector3.ONE * pad}

func make_cone(x: float, z: float, y0: float, rad: float, height: float) -> Dictionary:
	var cn := {"x": x, "z": z, "y0": y0, "R": rad, "H": height}
	cone_bounds(cn)
	return cn

# The reach and box of a body or spire, with room for everything that grows out of it.
func cone_bounds(cn: Dictionary) -> void:
	var widest := maxf(float(cn["R"]), float(cn.get("rim", 0.0)))
	var reach := widest * (1.0 + float(cn.get("ridge_k", 0.0)) + float(cn.get("lobe_k", 0.0))) + float(cn.get("flare", 0.0)) + MOUND_LUMP + 1.0
	var lean: Vector2 = cn.get("lean", Vector2.ZERO) * float(cn["H"])
	cn["rmax"] = reach
	cn["lo"] = Vector3(float(cn["x"]) + minf(lean.x, 0.0) - reach, float(cn["y0"]) - 1.0, float(cn["z"]) + minf(lean.y, 0.0) - reach)
	cn["hi"] = Vector3(float(cn["x"]) + maxf(lean.x, 0.0) + reach, float(cn["y0"]) + float(cn["H"]) + 1.0, float(cn["z"]) + maxf(lean.y, 0.0) + reach)

func mound_biome_allowed(x: float, z: float, radius: float) -> bool:
	for off: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN,
			Vector2(0.707, 0.707), Vector2(-0.707, 0.707), Vector2(0.707, -0.707), Vector2(-0.707, -0.707)]:
		var point := Vector2(x, z) + off * radius * 1.2
		if biome_at(point.x, point.y) == Main.SWAMP:
			return false
	return true

func mound_height(roll: float, ground: float, great: bool) -> float:
	var available := 100.0 - ground
	var full_height := minf(68.0 if great else roll, available)
	# Eight units are buried; retain ten above ground to cover the entrance hall.
	return minf(available, maxf(18.0, full_height * 0.45))

func mound_site(cell: Vector2i) -> Dictionary:
	if mound_sites.has(cell):
		return mound_sites[cell]
	var site := {}
	var rng := cell_rng(cell, 9090)
	var great := cell == Main.GREAT_CELL
	var origin := Vector2(cell) * float(Main.MOUND_CELL)
	var x := origin.x + rng.randf_range(64.0, Main.MOUND_CELL - 64.0)
	var z := origin.y + rng.randf_range(64.0, Main.MOUND_CELL - 64.0)
	var chance := float(Main.MOUND_CHANCE[biome_at(x, z)]) * smoothstep(Main.MOUND_START_CLEAR, 400.0, Vector2(x, z).length())
	if rng.randf() <= chance or great:
		for t in (60 if great else 8):
			x = origin.x + rng.randf_range(64.0, Main.MOUND_CELL - 64.0)
			z = origin.y + rng.randf_range(64.0, Main.MOUND_CELL - 64.0)
			var rad := rng.randf_range(15.0, 25.0)
			if great:
				rad = 34.0
			if edge_dist(x, z) < 140.0:
				continue
			if not mound_biome_allowed(x, z, rad):
				continue
			if streams != null and streams.near(x, z, rad + 70.0):
				continue   # no termite mounds on the long rivers
			var wet := false
			for p in pools_at(x, z):
				if Vector2(x - float(p["x"]), z - float(p["z"])).length() < float(p["radius"]) * 1.5 + rad + 12.0:
					wet = true
			if wet:
				continue
			var gh := ground_height(x, z)
			if not great and (gh < 40.0 or gh > 54.0):
				continue
			var flat := true
			for off in [Vector2(rad, 0), Vector2(-rad, 0), Vector2(0, rad), Vector2(0, -rad)]:
				if absf(ground_height(x + off.x, z + off.y) - gh) > (9.0 if great else 4.0):
					flat = false
			if flat:
				var hh := mound_height(rng.randf_range(34.0, 52.0), gh, great)
				site = {"x": x, "z": z, "gh": gh, "R": rad, "H": hh}
				break
	if great and site.is_empty():
		var fx := origin.x + float(Main.MOUND_CELL) * 0.5
		var fz := origin.y + float(Main.MOUND_CELL) * 0.5
		if mound_biome_allowed(fx, fz, 34.0):
			var fgh := ground_height(fx, fz)
			site = {"x": fx, "z": fz, "gh": fgh, "R": 34.0, "H": mound_height(68.0, fgh, true)}
	mound_sites[cell] = site
	return site

# Every mound within reach of the far view, as {x, z, gh, R, H}.
func far_mounds(center: Vector2, radius: float) -> Array:
	var out := []
	var lo := Vector2i(floori((center.x - radius) / Main.MOUND_CELL), floori((center.y - radius) / Main.MOUND_CELL))
	var hi := Vector2i(floori((center.x + radius) / Main.MOUND_CELL), floori((center.y + radius) / Main.MOUND_CELL))
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var st := mound_site(Vector2i(cx, cz))
			if not st.is_empty():
				out.append(st)
	return out

# The lowest height a flying creature should use here: the ground, or the water surface over a pool or lake,
# so fireflies and dragonflies never end up under the water.
func air_floor(x: float, z: float) -> float:
	var g := ground_height(x, z)
	for p in pools_at(x, z):
		if pool_dist(p, x, z) < float(p["radius"]) * 1.05:
			g = maxf(g, float(p["level0"]))
	if biome_weights(x, z)[3] >= FLOOD_FROM:
		g = maxf(g, marsh_level_at(x, z))   # over the swamp's open water
	return g

# The water level of a lake at this spot, or a huge negative number when it is not over a lake.
func far_lake_level(x: float, z: float) -> float:
	for p in pools_at(x, z):
		if p.get("lake", false) and pool_dist(p, x, z) < float(p["radius"]) * 0.8:
			if p.has("island"):
				var isl: Vector3 = p["island"]
				if Vector2(x - isl.x, z - isl.z).length() < isl.y:
					continue   # the island stands out of the water
			return float(p["level0"])
	if streams != null:
		var sm := streams.sample(x, z)
		if not sm.is_empty() and float(sm["d"]) < float(sm["w"]) * 1.3:
			return float(sm["level"])   # the rivers, seen from far away
	if biome_weights(x, z)[3] >= FLOOD_FROM and base_height(x, z) < marsh_level() - 0.2:
		return marsh_level()   # the swamp's open water, seen from far away
	return -1.0e9

func gen_mound_cell(cell: Vector2i) -> Dictionary:
	var rng := cell_rng(cell, 9090)
	var great := cell == Main.GREAT_CELL   # the Great Mound: always there, bigger, and the final boss
	var origin := Vector2(cell) * float(Main.MOUND_CELL)
	# One roll decides whether this square has a mound: unlikely near the start, likelier far out.
	var x := origin.x + rng.randf_range(64.0, Main.MOUND_CELL - 64.0)
	var z := origin.y + rng.randf_range(64.0, Main.MOUND_CELL - 64.0)
	var chance := float(Main.MOUND_CHANCE[biome_at(x, z)]) * smoothstep(Main.MOUND_START_CLEAR, 400.0, Vector2(x, z).length())
	if rng.randf() > chance and not great:
		return {}
	var rad := 0.0
	var gh := 0.0
	var found := false
	for t in (60 if great else 8):
		x = origin.x + rng.randf_range(64.0, Main.MOUND_CELL - 64.0)
		z = origin.y + rng.randf_range(64.0, Main.MOUND_CELL - 64.0)
		rad = rng.randf_range(15.0, 25.0)
		if great:
			rad = 34.0
		if edge_dist(x, z) < 140.0:
			continue
		if not mound_biome_allowed(x, z, rad):
			continue
		var wet := false
		for p in pools_at(x, z):
			if Vector2(x - float(p["x"]), z - float(p["z"])).length() < float(p["radius"]) * 1.5 + rad + 12.0:
				wet = true
		if wet:
			continue
		gh = ground_height(x, z)
		if not great and (gh < 40.0 or gh > 54.0):
			continue
		var flat := true
		for off in [Vector2(rad, 0), Vector2(-rad, 0), Vector2(0, rad), Vector2(0, -rad)]:
			if absf(ground_height(x + off.x, z + off.y) - gh) > (9.0 if great else 4.0):
				flat = false
		if flat:
			found = true
			break
	if not found and great:
		x = origin.x + float(Main.MOUND_CELL) * 0.5
		z = origin.y + float(Main.MOUND_CELL) * 0.5
		rad = 34.0
		gh = ground_height(x, z)
		found = mound_biome_allowed(x, z, rad)
	if not found:
		return {}

	var height := mound_height(rng.randf_range(34.0, 52.0), gh, great)
	var y0 := gh - 8.0   # the base is buried, so the mound grows out of the ground
	var cones := [make_cone(x, z, y0, rad, height)]
	for i in rng.randi_range(2, 5):   # a few smaller spires leaning against the main tower
		var a := rng.randf() * TAU
		var sx := x + cos(a) * rad * rng.randf_range(0.5, 0.75)
		var sz := z + sin(a) * rad * rng.randf_range(0.5, 0.75)
		var sr := rad * rng.randf_range(0.3, 0.5)
		var tall := rng.randf_range(0.4, 0.75)   # the same rolls in the same order as ever, so the rooms come out the same
		cones.append(make_cone(sx, sz, y0, sr, height * lerpf(0.72, 0.9, (tall - 0.4) / 0.35)))

	# The layout inside. Every mound is different: how deep it goes, how far it spreads, how many
	# rooms it has, and how they join. Rooms sit on several levels. They are linked by winding
	# tunnels, with side loops and dead ends. The queen's cell is on the deepest level, far from
	# the entrance, and reached only through a guarded antechamber.
	var levels := rng.randi_range(5, 6)
	var ly := []
	for i in levels:
		ly.append(gh + 2.5 - i * 6.5)
	var spread := rng.randf_range(30.0, 44.0)
	var a0 := rng.randf() * TAU
	var dir0 := Vector2(cos(a0), sin(a0))
	var eo2 := Vector2(x, z) + dir0 * (rad + 4.0)
	var ei2 := Vector2(x, z) + dir0 * (rad * 0.45)
	var eo := Vector3(eo2.x, ground_height(eo2.x, eo2.y) + 1.5, eo2.y)
	var ei := Vector3(ei2.x, gh + 1.5, ei2.y)

	var chambers := []   # each: {"c", "r", "lvl", "role"}
	var edges := []      # pairs of chamber indexes joined by a tunnel
	var prims := []
	var hall_r := Vector3(rng.randf_range(5.5, 7.5), 4.5, rng.randf_range(5.5, 7.5))
	chambers.append({"c": Vector3(x, ly[0], z), "r": hall_r, "lvl": 0, "role": "hall"})
	prims.append(make_tunnel(eo, ei, 2.4))                                     # the door
	prims.append(make_tunnel(ei, Vector3(x, ly[0], z), 2.2))
	prims.append(make_chamber(chambers[0]["c"], hall_r))

	# The royal cell: deepest level, far to one side. Placed first so nothing crowds it.
	var aq := rng.randf() * TAU
	var royal_r := Vector3(8.5, 4.2, 7.0)
	var qc := Vector3(x + cos(aq) * spread * rng.randf_range(0.8, 1.0), ly[levels - 1], z + sin(aq) * spread * rng.randf_range(0.8, 1.0))
	chambers.append({"c": qc, "r": royal_r, "lvl": levels - 1, "role": "royal"})
	var royal_i := 1
	prims.append(make_chamber(qc, royal_r))

	# Its antechamber, where the guards wait.
	var ante_i := -1
	var to_center := (Vector3(x, qc.y, z) - qc).normalized()
	for t in 16:
		var rot := to_center.rotated(Vector3.UP, rng.randf_range(-1.4, 1.4))
		var ap := qc + rot * 17.0
		var ar := Vector3(4.4, 3.0, 4.4)
		if mound_place(chambers, ap, ar, 3.0):
			chambers.append({"c": ap, "r": ar, "lvl": levels - 1, "role": "antechamber"})
			ante_i = chambers.size() - 1
			prims.append(make_chamber(ap, ar))
			break
	if ante_i < 0:   # very unlikely: put it straight toward the center
		var ap2 := qc + to_center * 17.0
		chambers.append({"c": ap2, "r": Vector3(4.4, 3.0, 4.4), "lvl": levels - 1, "role": "antechamber"})
		ante_i = chambers.size() - 1
		prims.append(make_chamber(ap2, Vector3(4.4, 3.0, 4.4)))

	# Rooms inside the tower itself, around the great hall.
	var galleries := rng.randi_range(3, 4)
	for i in galleries:
		for t in 20:
			var ga := rng.randf() * TAU
			var gd := rad * rng.randf_range(0.3, 0.45)
			var gr := Vector3(rng.randf_range(3.2, 4.4), 3.0, rng.randf_range(3.2, 4.4))
			var gp := Vector3(x + cos(ga) * gd, ly[0] + rng.randf_range(-0.5, 2.0), z + sin(ga) * gd)
			if mound_place(chambers, gp, gr, 2.0):
				chambers.append({"c": gp, "r": gr, "lvl": 0, "role": "larder" if i == 0 else "sleep"})
				prims.append(make_chamber(gp, gr))
				break
	# Rooms on the lower levels.
	var roles := ["nursery", "sleep", "fungus", "store", "empty", "nursery"]
	for lvl in range(1, levels):
		for i in rng.randi_range(3, 5):
			for t in 30:
				var ra := rng.randf() * TAU
				var rd := rng.randf_range(8.0, spread)
				var rr := Vector3(rng.randf_range(3.2, 5.2), rng.randf_range(2.6, 3.4), rng.randf_range(3.2, 5.2))
				var rp := Vector3(x + cos(ra) * rd, ly[lvl] + rng.randf_range(-1.0, 1.0), z + sin(ra) * rd)
				if mound_place(chambers, rp, rr, 3.0):
					chambers.append({"c": rp, "r": rr, "lvl": lvl, "role": roles[rng.randi() % roles.size()]})
					prims.append(make_chamber(rp, rr))
					break

	# Join them: each room links to the nearest room already joined, on its own level or next to it.
	var avoid_c := qc
	var avoid_r := royal_r * 1.25
	var joined := [0]
	var order := []
	for i in chambers.size():
		if i != 0 and i != royal_i:
			order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		var ca: Dictionary = chambers[a]
		var cb: Dictionary = chambers[b]
		if int(ca["lvl"]) != int(cb["lvl"]):
			return int(ca["lvl"]) < int(cb["lvl"])
		return Vector2((ca["c"] as Vector3).x - x, (ca["c"] as Vector3).z - z).length() < Vector2((cb["c"] as Vector3).x - x, (cb["c"] as Vector3).z - z).length())
	for i in order:
		var ci: Dictionary = chambers[i]
		# Nearest joined room, strongly preferring the same or the next level, so the way down is a chain.
		var cands := joined.duplicate()
		cands.sort_custom(func(a: int, b: int) -> bool:
			var pa := (chambers[a]["c"] as Vector3).distance_to(ci["c"]) + 40.0 * maxf(0.0, absf(float(chambers[a]["lvl"]) - float(ci["lvl"])) - 1.0)
			var pb := (chambers[b]["c"] as Vector3).distance_to(ci["c"]) + 40.0 * maxf(0.0, absf(float(chambers[b]["lvl"]) - float(ci["lvl"])) - 1.0)
			return pa < pb)
		var best := -1
		var best_pts := []
		for j in cands:
			var pts := mound_path(chambers[j]["c"], ci["c"], rng)
			if i == ante_i or mound_path_clear(pts, avoid_c, avoid_r):
				best = j
				best_pts = pts
				break
		if best < 0:
			best = cands[0]
			best_pts = mound_path(chambers[best]["c"], ci["c"], rng)
		mound_add_path(prims, best_pts, rng.randf_range(1.7, 2.1))
		edges.append([best, i])
		joined.append(i)
	# The only way into the royal cell is from its antechamber.
	mound_add_path(prims, mound_path(chambers[ante_i]["c"], qc, rng), 2.1)
	edges.append([ante_i, royal_i])

	# A few extra loops, so there is more than one way around.
	for t in 6:
		var i2 := rng.randi_range(0, chambers.size() - 1)
		var j2 := rng.randi_range(0, chambers.size() - 1)
		if i2 == j2 or i2 == royal_i or j2 == royal_i:
			continue
		if absi(int(chambers[i2]["lvl"]) - int(chambers[j2]["lvl"])) > 1:
			continue
		if (chambers[i2]["c"] as Vector3).distance_to(chambers[j2]["c"]) > 26.0:
			continue
		var pts2 := mound_path(chambers[i2]["c"], chambers[j2]["c"], rng)
		if mound_path_clear(pts2, avoid_c, avoid_r):
			mound_add_path(prims, pts2, 1.6)
			edges.append([i2, j2])

	# Dead ends: tunnels that wander off and stop, some with a little room at the end.
	for t in rng.randi_range(4, 8):
		var di := rng.randi_range(0, chambers.size() - 1)
		if di == royal_i or di == ante_i:
			continue
		var dc: Vector3 = chambers[di]["c"]
		var da := rng.randf() * TAU
		var dl := rng.randf_range(7.0, 14.0)
		var de := dc + Vector3(cos(da) * dl, rng.randf_range(-2.0, 1.5), sin(da) * dl)
		if Vector2(de.x - x, de.z - z).length() > spread + 6.0:
			continue
		var dpts := mound_path(dc, de, rng)
		if not mound_path_clear(dpts, avoid_c, avoid_r):
			continue
		mound_add_path(prims, dpts, 1.4)
		if rng.randf() < 0.6:
			var er := Vector3(rng.randf_range(2.2, 3.2), 2.2, rng.randf_range(2.2, 3.2))
			if mound_place(chambers, de, er, 1.5):
				chambers.append({"c": de, "r": er, "lvl": int(chambers[di]["lvl"]), "role": "empty"})
				prims.append(make_chamber(de, er))

	# Chimneys: air shafts rising through the tower.
	for i in rng.randi_range(1, 3):
		var ca := rng.randf() * TAU
		var cx2 := x + cos(ca) * rad * 0.22
		var cz2 := z + sin(ca) * rad * 0.22
		prims.append(make_tunnel(Vector3(x, ly[0], z), Vector3(cx2, ly[0] + 3.0, cz2), 1.5))
		prims.append(make_tunnel(Vector3(cx2, ly[0] + 3.0, cz2), Vector3(cx2, gh + (height - 8.0) * rng.randf_range(0.5, 0.72), cz2), 1.5))

	# Pick out the rooms the colony uses.
	var hall: Vector3 = chambers[0]["c"]
	var larder := hall
	var sleepers := []
	var nurseries := []
	var posts := [ei, mound_floor(chambers[0])]
	for i in chambers.size():
		var chm: Dictionary = chambers[i]
		match String(chm["role"]):
			"larder":
				larder = chm["c"]
			"sleep":
				sleepers.append(chm["c"])
			"nursery":
				nurseries.append(chm["c"])
	posts.append(mound_floor(chambers[ante_i]))
	posts.append(Vector3(qc.x + 4.5, qc.y - 3.9, qc.z))
	posts.append(Vector3(qc.x - 4.5, qc.y - 3.9, qc.z + 2.0))
	for k in 3:   # guards in random rooms on the way down
		if chambers.size() > 4:
			posts.append(mound_floor(chambers[rng.randi_range(2, chambers.size() - 1)]))

	# Sealed rooms: no tunnel leads to them. You only find one by digging into it. They hold the
	# colony's spare nurseries and fungus gardens, and nothing walks there.
	for i in rng.randi_range(3, 5):
		for t in 40:
			var sa := rng.randf() * TAU
			var sd := rng.randf_range(6.0, spread)
			var sl := rng.randi_range(1, levels - 1)
			var sr := Vector3(rng.randf_range(3.0, 4.6), rng.randf_range(2.4, 3.2), rng.randf_range(3.0, 4.6))
			var sp := Vector3(x + cos(sa) * sd, ly[sl] + rng.randf_range(-1.0, 1.0), z + sin(sa) * sd)
			if not mound_place(chambers, sp, sr, 3.0):
				continue
			var open := false
			for pr in prims:
				if prim_sdf(pr, sp.x, sp.y, sp.z) < maxf(sr.x, sr.z) + 1.5:
					open = true
					break
			if open:
				continue
			var rq := Vector3((sp.x - qc.x) / (royal_r.x * 2.2), (sp.y - qc.y) / (royal_r.y * 2.2), (sp.z - qc.z) / (royal_r.z * 2.2))
			if rq.length() < 1.0:
				continue
			chambers.append({"c": sp, "r": sr, "lvl": sl, "role": "sealed"})
			prims.append(make_chamber(sp, sr))
			break

	dress_mound(cell, cones, prims, x, z, rad, height, y0, a0)
	return {
		"kind": "mound", "great": great, "x": x, "z": z, "gh": gh, "R": rad, "H": height, "royal_r": royal_r,
		"center": Vector3(x, gh, z), "cones": cones, "prims": prims,
		"alive": true, "dead": false, "alerted": false,
		"stock": {"sugar": 0, "pebble": 0, "fiber": 0},
		"workers": 0, "soldiers": 0, "alarm_until": 0.0,
		"entrance_out": eo, "entrance_in": ei, "hall": hall, "larder": larder,
		"queen_pos": Vector3(qc.x, qc.y - 3.9, qc.z), "royal": qc,
		"nurseries": nurseries, "sleepers": sleepers, "posts": posts,
		"chambers": chambers,   # every room with its role, for the life inside (creatures/termites/mound_life.gd)
	}

# The outside of a mound (see the notes at the top of this section), from its own dice. The spires keep where they
# stand and how wide their feet are; the crown of turrets and the chimneys come after the rooms, so they never move one.
func dress_mound(cell: Vector2i, cones: Array, prims: Array, x: float, z: float, rad: float, height: float, y0: float, door: float) -> void:
	var look := cell_rng(cell, MOUND_LOOK_SALT)
	var body: Dictionary = cones[0]
	var r_ground := rad * sqrt(maxf(0.05, 1.0 - 8.0 / height))   # the dome's radius where it leaves the ground
	body["ridges"] = clampi(roundi(TAU * r_ground / RIDGE_SPACING), 7, 24)
	body["phase"] = look.randf() * TAU
	body["ridge_k"] = look.randf_range(0.11, 0.15)
	body["lobes"] = look.randi_range(3, 5)
	body["lobe_k"] = look.randf_range(0.06, 0.1)
	body["flare"] = rad * look.randf_range(0.06, 0.09)
	cone_bounds(body)
	var top := minf(y0 + height * TOWER_HEIGHT, 100.0 - 2.0)
	# The main chimney, a little off centre (never over the doorway).
	var ta := door + PI + look.randf_range(-1.2, 1.2)
	var td := rad * look.randf_range(0.06, 0.16)
	var tower := make_cone(x + cos(ta) * td, z + sin(ta) * td, y0, rad * TOWER_WIDTH * look.randf_range(0.92, 1.1), top - y0)
	tower["tower"] = true
	tower["spire"] = true
	tower["ridges"] = look.randi_range(9, 13)
	tower["phase"] = look.randf() * TAU
	tower["ridge_k"] = look.randf_range(0.14, 0.19)
	tower["lean"] = Vector2(cos(ta), sin(ta)) * look.randf_range(0.0, 0.025)
	tower["rim"] = 0.0
	cone_bounds(tower)
	# The lesser spires on the shoulders: fatter and taller than the old ones, each its own height, all below the
	# chimney, leaning out a little.
	for i in range(1, cones.size()):
		var sp: Dictionary = cones[i]
		var out := Vector2(float(sp["x"]) - x, float(sp["z"]) - z)
		var pull := look.randf_range(0.65, 0.85)   # drawn in toward the chimney, so they rise as one cluster
		sp["x"] = x + out.x * pull
		sp["z"] = z + out.y * pull
		sp["R"] = float(sp["R"]) * look.randf_range(0.75, 0.95)
		sp["H"] = minf((top - y0) * look.randf_range(0.5, 0.78), top - y0 - 3.0)
		dress_spire(sp, out.normalized(), look)
		sp["tower"] = true
		cone_bounds(sp)
	cones.append(tower)

func dress_spire(sp: Dictionary, out: Vector2, look: RandomNumberGenerator) -> void:
	sp["spire"] = true
	sp["ridges"] = look.randi_range(5, 8)
	sp["phase"] = look.randf() * TAU
	sp["ridge_k"] = look.randf_range(0.1, 0.16)
	sp["lean"] = out * look.randf_range(0.02, 0.06)    # leaning out a little, away from the body
	sp["vent"] = false
	sp["rim"] = 0.0
	cone_bounds(sp)

# The height of a mound's old dome this far from its middle.
func mound_dome_y(y0: float, rad: float, height: float, d: float) -> float:
	return y0 + height * (1.0 - minf(1.0, d * d / (rad * rad)))

# True when a new room at c with radii r fits without touching the rooms already there.
func mound_place(chambers: Array, c: Vector3, r: Vector3, gap: float) -> bool:
	for o in chambers:
		var oc: Vector3 = o["c"]
		var orr: Vector3 = o["r"]
		var dxz := Vector2(c.x - oc.x, c.z - oc.z).length()
		var reach := maxf(r.x, r.z) + maxf(orr.x, orr.z) + gap
		if dxz < reach and absf(c.y - oc.y) < r.y + orr.y + 2.0:
			return false
	return true

# A winding route between two points: a few waypoints pushed sideways, so tunnels curve.
func mound_path(a: Vector3, b: Vector3, rng: RandomNumberGenerator) -> Array:
	var pts := [a]
	var dist := a.distance_to(b)
	var n := clampi(int(dist / 8.0), 2, 5)
	var d := b - a
	var side := Vector3(-d.z, 0.0, d.x).normalized()
	for i in range(1, n):
		var t := float(i) / float(n)
		var p := a.lerp(b, t) + side * rng.randf_range(-0.22, 0.22) * dist
		p.y += rng.randf_range(-1.2, 1.2)
		pts.append(p)
	pts.append(b)
	return pts

# True when no part of the route runs through the protected ellipsoid (the royal cell's surroundings).
func mound_path_clear(pts: Array, c: Vector3, r: Vector3) -> bool:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		for k in 7:
			var p := a.lerp(b, float(k) / 6.0)
			var q := Vector3((p.x - c.x) / r.x, (p.y - c.y) / r.y, (p.z - c.z) / r.z)
			if q.length() < 1.0:
				return false
	return true

func mound_add_path(prims: Array, pts: Array, rad: float) -> void:
	for i in pts.size() - 1:
		prims.append(make_tunnel(pts[i], pts[i + 1], rad))

# Where something standing in a room stands: just above its floor.
func mound_floor(chm: Dictionary) -> Vector3:
	var c: Vector3 = chm["c"]
	var r: Vector3 = chm["r"]
	return Vector3(c.x, c.y - r.y + 1.2, c.z)

# What the earth is made of at one point. Mostly layered, with random pockets
# of other kinds, so no stretch of ground is the same all the way through.
func soil_at(x: float, y: float, z: float, depth: float, kind: int, under: int) -> int:
	if depth < 1.5:
		return kind
	# The first few units below the surface are plain soil. Pockets of clay, gravel and sand start deeper, so
	# they cannot poke through slopes and hollows as grey-brown patches in the grass.
	if depth < 4.0:
		return under

	var a := soil_noise.get_noise_3d(x, y, z)    # big patches
	var b := soil_noise2.get_noise_3d(x, y, z)   # smaller patches

	# Subsoil: the usual soil with pockets of clay, gravel, sand, and dark loam.
	if depth < 12.0:
		if a > 0.45:
			return Blocks.CLAY
		if b > 0.5:
			return Blocks.GRAVEL
		if b < -0.55:
			return Blocks.SAND
		if a < -0.6:
			return Blocks.MUD
		return under

	# Deep ground: stone, with pockets of clay, gravel, and chalk.
	if depth < 30.0 and pocket_noise.get_noise_3d(x, y, z) > 0.45:
		return Blocks.CLAY
	if b > 0.6:
		return Blocks.GRAVEL
	if a > 0.55:
		return Blocks.CHALK
	return Blocks.STONE

# ---------- Surface pools ----------
# The world is split into big squares. Each square may hold one pool, decided from the square's
# own number the first time anything looks there, so the same pool is always in the same place.

# ---------- Glades ----------
# Open meadows in the middle of the forest: no trees or boulders, thick grass, and plenty of
# flowers and mushrooms (see region_glade in content.gd). There is one a short walk from where you
# start, and others turn up here and there in forest country. Each is found from its own square of
# the map, so it is the same every time.
const GLADE_CELL := 360
const START_GLADE := Vector3(-87.0, 118.0, 70.0)   # x, z, radius: a big one near the start
var glade_sites := {}

func glade_site(cell: Vector2i) -> Dictionary:
	if glade_sites.has(cell):
		return glade_sites[cell]
	var site := {}
	var start_cell := Vector2i(floori(START_GLADE.x / float(GLADE_CELL)), floori(START_GLADE.y / float(GLADE_CELL)))
	if cell == start_cell:
		# The big glade near the start holds a log cabin, its door facing the starting spot.
		site = {"x": START_GLADE.x, "z": START_GLADE.y, "R": START_GLADE.z, "cabin": true, "yaw": atan2(95.0, -110.0)}
	else:
		var rng := cell_rng(cell, 4242)
		var origin := Vector2(cell) * float(GLADE_CELL)
		var x := origin.x + rng.randf_range(90.0, float(GLADE_CELL) - 90.0)
		var z := origin.y + rng.randf_range(90.0, float(GLADE_CELL) - 90.0)
		var rad := rng.randf_range(45.0, 85.0)
		if rng.randf() < 0.55 and biome_at(x, z) == Main.FOREST and edge_dist(x, z) > 160.0 and (streams == null or not streams.near(x, z, rad + 40.0)):
			var wet := false
			for p in pools_at(x, z):
				if Vector2(x - float(p["x"]), z - float(p["z"])).length() < float(p["radius"]) * 1.5 + rad:
					wet = true
			if not wet:
				site = {"x": x, "z": z, "R": rad, "cabin": rng.randf() < 0.5, "yaw": rng.randf() * TAU}   # about half of the glades hold a cabin
	glade_sites[cell] = site
	return site

# 1 in the heart of a glade, fading to 0 at its ragged edge. 0 everywhere else.
func glade_at(x: float, z: float) -> float:
	var cx := floori(x / float(GLADE_CELL))
	var cz := floori(z / float(GLADE_CELL))
	var best := 0.0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var s := glade_site(Vector2i(cx + dx, cz + dz))
			if s.is_empty():
				continue
			var rad: float = s["R"]
			var d := Vector2(x - float(s["x"]), z - float(s["z"])).length()
			d += noise.get_noise_2d(x * 0.04, z * 0.04) * rad * 0.18   # an uneven edge, not a perfect circle
			best = maxf(best, 1.0 - smoothstep(rad * 0.7, rad, d))
	return best

# Is this spot on or close to a log cabin (its walls, porch and yard)? Trees, grass and flowers keep out.
func cabin_near(x: float, z: float, margin: float = 0.0) -> bool:
	var cx := floori(x / float(GLADE_CELL))
	var cz := floori(z / float(GLADE_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var s := glade_site(Vector2i(cx + dx, cz + dz))
			if s.is_empty() or not s.get("cabin", false):
				continue
			var l := cabin_local(s, x, z)
			if absf(l.x) < Cabin.W * 0.5 + 2.5 + margin and l.y > -Cabin.D * 0.5 - 2.5 - margin and l.y < Cabin.D * 0.5 + 9.0 + margin:
				return true
	return false

# A world position as seen from the cabin's own frame: x across the front, y toward the door (the front).
func cabin_local(site: Dictionary, x: float, z: float) -> Vector2:
	var yaw: float = site["yaw"]
	var dx := x - float(site["x"])
	var dz := z - float(site["z"])
	return Vector2(dx * cos(yaw) - dz * sin(yaw), dx * sin(yaw) + dz * cos(yaw))

# ---------- Corn fields ----------
# A big square corn field now and then on the plains, with a scarecrow in the middle (see corn_field.gd).
# Each is found from its own square of the map, so it is the same every time.
const FARM_CELL := 720
const FARM_HALF := 50.0
var farm_sites := {}

func farm_site(cell: Vector2i) -> Dictionary:
	if farm_sites.has(cell):
		return farm_sites[cell]
	var site := {}
	var rng := cell_rng(cell, 9191)
	var near_start := absi(cell.x) <= 1 and absi(cell.y) <= 1
	if near_start or rng.randf() < 0.85:
		var origin := Vector2(cell) * float(FARM_CELL)
		# Two passes: first only real plains. Near the start, if no plains fit, a clearing in the forest will do,
		# so there is always a field to find without a long trek.
		for pass_i in 2:
			if pass_i == 1 and (not near_start or not site.is_empty()):
				break
			for attempt in 40:
				var x := origin.x + rng.randf_range(120.0, float(FARM_CELL) - 120.0)
				var z := origin.y + rng.randf_range(120.0, float(FARM_CELL) - 120.0)
				if edge_dist(x, z) < 200.0 or Vector2(x, z).distance_to(Main.STORAGE_XZ) < 150.0 or (streams != null and streams.near(x, z, FARM_HALF + 60.0)):
					continue
				var cb := biome_at(x, z)
				if cb != Main.PLAINS and not (pass_i == 1 and cb == Main.FOREST):
					continue
				if farm_fits(x, z, pass_i == 1):
					site = {"x": x, "z": z, "half": FARM_HALF}
					break
			if not site.is_empty():
				break
	farm_sites[cell] = site
	return site

# Is there room for a whole field here: no water, meadow, mound or cabin under it, flat enough, and on friendly ground?
func farm_fits(x: float, z: float, loose: bool) -> bool:
	var lo := INF
	var hi := -INF
	for ox in [-1.0, 0.0, 1.0]:
		for oz in [-1.0, 0.0, 1.0]:
			var px: float = x + ox * FARM_HALF
			var pz: float = z + oz * FARM_HALF
			var b := biome_at(px, pz)
			if b != Main.PLAINS and b != Main.FOREST:
				return false
			if near_pool(px, pz, 1.9) or glade_at(px, pz) > 0.0 or near_mound(px, pz, 25.0) or cabin_near(px, pz, 10.0):
				return false
			var gh := ground_height(px, pz)
			lo = minf(lo, gh)
			hi = maxf(hi, gh)
	return hi - lo < (12.0 if loose else 9.0)

# Is this spot inside a corn field (with a margin around it)? Trees, shrubs and flowers keep out.
func farm_near(x: float, z: float, margin: float = 0.0) -> bool:
	var cx := floori(x / float(FARM_CELL))
	var cz := floori(z / float(FARM_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var s := farm_site(Vector2i(cx + dx, cz + dz))
			if s.is_empty():
				continue
			var h: float = s["half"] + margin
			if absf(x - float(s["x"])) < h and absf(z - float(s["z"])) < h:
				return true
	return false

func cell_rng(cell: Vector2i, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cell.x, cell.y, salt))
	return rng

# How far out a lake reaches in a direction, as a share of its radius (0.68 to 1.0). Each lake has
# its own mix of lobes, so no two share a shape.
func lake_reach(p: Dictionary, angle: float) -> float:
	var w: PackedFloat32Array = p["wob"]
	var h := 0.0
	for k in 6:
		h += w[k * 2] * cos(float(k + 1) * (angle - w[k * 2 + 1]))
	return 0.35 + 0.65 * clampf((h - w[12]) / maxf(w[13] - w[12], 0.001), 0.0, 1.0)

# A random lake outline: six waves of different counts, stretched so the lake's shortest reach is
# 35% of its radius and its longest is 100%. That gives bays, fingers and peninsulas.
func make_lake_wobble(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	for k in 6:
		w.append(rng.randf_range(0.4, 1.0) / (1.0 + 0.35 * float(k)))
		w.append(rng.randf_range(0.0, TAU))
	var lo := 1e9
	var hi := -1e9
	for i in 90:
		var a := TAU * float(i) / 90.0
		var h := 0.0
		for k in 6:
			h += w[k * 2] * cos(float(k + 1) * (a - w[k * 2 + 1]))
		lo = minf(lo, h)
		hi = maxf(hi, h)
	w.append(lo)
	w.append(hi)
	return w

# Distance from a pool's middle, stretched so a lake's odd outline counts as a circle of its radius.
static var pool_dist_warned := false
func pool_dist(p: Dictionary, x: float, z: float) -> float:
	if not p.has("x"):
		# Not a pool or lake (a river piece, or nothing at all): treat it as far away instead of crashing.
		# The first time, say where the call came from, so the caller can be fixed.
		if not pool_dist_warned:
			pool_dist_warned = true
			push_warning("pool_dist got a water body with no middle (kind: %s). Called from: %s" % [str(p.get("kind", "none")), str(get_stack())])
		return INF
	var dx := x - float(p["x"])
	var dz := z - float(p["z"])
	var d := sqrt(dx * dx + dz * dz)
	if not p.get("lake", false):
		return d
	return d / lake_reach(p, atan2(dz, dx))

func lake_outline(p: Dictionary) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 48:
		var a := TAU * float(i) / 48.0
		var rr := float(p["radius"]) * lake_reach(p, a)
		pts.append(Vector2(float(p["x"]) + cos(a) * rr, float(p["z"]) + sin(a) * rr))
	return pts

# Worker threads read the ground height too (a column's heights are worked out on a worker), so the cache of pools is
# guarded by a lock. A square's pools are always made on the main thread first (see ready_pools), so a worker only ever
# reads a finished list. The water (water.gd) keeps its own state in the pools as it fills, draws and drains them,
# adding and removing keys on the main thread (its mesh, the cells it covers, the level it shows), and a dictionary
# changing while another thread reads it can lose a key from under the reader. So a worker is given frozen copies of
# the pools as they were made instead, which nothing writes to: the same middles, sizes, depths, rims, kinds, islands
# and outlines, as these never change once a pool is made.
var pool_lock := Mutex.new()

func pools_at(x: float, z: float) -> Array:
	var cell := Vector2i(floori(x / Main.POOL_CELL), floori(z / Main.POOL_CELL))
	pool_lock.lock()
	if not pool_cells.has(cell):
		gen_pool_cell(cell)
	var list: Array = pool_cells[cell] if OS.get_thread_caller_id() == OS.get_main_thread_id() else pool_shapes[cell]
	pool_lock.unlock()
	return list

# Makes sure the pools for every square this column touches exist. Main thread only, before a worker measures the column.
func ready_pools(col: Vector2i) -> void:
	var x0 := float(col.x * Chunk.SIZE)
	var z0 := float(col.y * Chunk.SIZE)
	var s := float(Chunk.SIZE)
	pools_at(x0, z0)
	pools_at(x0 + s, z0)
	pools_at(x0, z0 + s)
	pools_at(x0 + s, z0 + s)

# ---------- Lakes ----------
# Lakes are few and big. The world is split into LAKE_CELL squares (four pool squares across); each may hold one
# lake, LAKE_RADIUS across (its outline has bays and fingers down to 35% of that), so a lake is a real landmark
# you can see across rather than a pond every few hundred units. A lake is made once, with its square, and handed
# to every pool square its banks reach into, so ground_height() and everything else that asks pools_at() finds it
# wherever you stand by it.
# Lakes are never in the desert or the frozen tundra, nor on their borders: the lake and all its banks must be clear
# of both. The water stands LAKE_FREEBOARD below the bank, so you can walk straight in from a low, gently sloping
# shore; the bank's height is the lowest ground round the shore, so the lake sits in a hollow instead of on a mound.
# The square holding the start always gets one, a short walk away.
# Ground you have already dug is never put under a lake (dug_near): saved ground keeps the shape it was made with.
const LAKE_CELL := 1024
const LAKE_CHANCE := 0.4                         # chance a square in a lake biome holds a lake
const LAKE_RADIUS := Vector2(85.0, 150.0)
const LAKE_FREEBOARD := 0.7                      # how far below its bank the water stands
const LAKE_BIOME_CHANCE := [1.0, 0.0, 0.7, 0.0, 0.9, 0.6, 0.8]   # forest, desert, highlands, tundra, swamp, savanna, plains
var lake_cells := {}                             # Vector2i -> the lake in that LAKE_CELL square, or {} for none

func lake_in(lcell: Vector2i) -> Dictionary:
	if not lake_cells.has(lcell):
		lake_cells[lcell] = make_lake(lcell)
	return lake_cells[lcell]

# Puts every lake whose banks reach into this pool square into its list. True if there was one.
func add_lakes_touching(cell: Vector2i, list: Array) -> bool:
	var rect := Rect2(Vector2(cell) * float(Main.POOL_CELL), Vector2.ONE * float(Main.POOL_CELL))
	var lc := Vector2i(floori(rect.get_center().x / LAKE_CELL), floori(rect.get_center().y / LAKE_CELL))
	var found := false
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var lake := lake_in(lc + Vector2i(dx, dz))
			if lake.is_empty():
				continue
			var c := Vector2(float(lake["x"]), float(lake["z"]))
			var reach := float(lake["radius"]) * 1.9 + 4.0
			var nearest := Vector2(clampf(c.x, rect.position.x, rect.end.x), clampf(c.y, rect.position.y, rect.end.y))
			if nearest.distance_to(c) < reach:
				list.append(lake)
				found = true
	return found

# Is there desert or frozen tundra at, or around, a lake of this size here?
func lake_too_dry_or_cold(x: float, z: float, radius: float) -> bool:
	for ring in [0.0, radius, radius * 2.1]:
		var n := 1 if ring == 0.0 else 12
		for k in n:
			var a := TAU * float(k) / float(n)
			var w := biome_weights(x + cos(a) * ring, z + sin(a) * ring)
			if w[0] > 0.02 or w[2] > 0.02:
				return true
	return false

func make_lake(lcell: Vector2i) -> Dictionary:
	var rng := cell_rng(lcell, 4246)
	var origin := Vector2(lcell) * float(LAKE_CELL)
	var start := Rect2(origin, Vector2.ONE * float(LAKE_CELL)).has_point(Main.STORAGE_XZ)
	var mid := origin + Vector2.ONE * float(LAKE_CELL) * 0.5
	var roll := rng.randf()
	if not start and roll > LAKE_CHANCE * float(LAKE_BIOME_CHANCE[clampi(biome_at(mid.x, mid.y), 0, 6)]):
		return {}
	for t in 14:
		var radius := rng.randf_range(LAKE_RADIUS.x, LAKE_RADIUS.y)
		# The lake and its banks stay inside its own square, so two lakes never meet whatever order they are made in.
		var margin := radius * 1.9 + 20.0
		var x := origin.x + rng.randf_range(margin, LAKE_CELL - margin)
		var z := origin.y + rng.randf_range(margin, LAKE_CELL - margin)
		if start:
			# A smaller one a short walk from the start (which sits at this square's corner): the start stays dry ground.
			radius = rng.randf_range(LAKE_RADIUS.x, LAKE_RADIUS.x + 25.0)
			margin = radius * 1.9 + 20.0
			x = origin.x + rng.randf_range(margin, margin + 200.0)
			z = origin.y + rng.randf_range(margin, margin + 200.0)
		if edge_dist(x, z) < Main.RIVER_WIDTH + radius * 1.9 + 10.0:
			continue
		if streams != null and streams.near(x, z, radius * 1.9 + 30.0):
			continue   # lakes keep clear of the long rivers
		if Vector2(x, z).distance_to(Main.STORAGE_XZ) < radius * 1.9 + 30.0:
			continue
		if lake_too_dry_or_cold(x, z, radius):
			continue
		if dug_near(x, z, radius * 1.9 + 16.0):
			continue
		var wob := make_lake_wobble(rng)
		var p := {"kind": "pool", "lake": true, "x": x, "z": z, "radius": radius, "wob": wob}
		# The bank: the lowest ground just outside the shore, all the way round, so the lake lies in a hollow.
		var rim := INF
		for k in 24:
			var a := TAU * float(k) / 24.0
			var rr := radius * lake_reach(p, a) * 1.15
			rim = minf(rim, base_height(x + cos(a) * rr, z + sin(a) * rr))
		rim = minf(rim, base_height(x, z))
		var kind := LakeTypes.pick(biome_at(x, z), rng)
		p["type"] = kind
		var dp: Array = LakeTypes.of(p)["depth"]
		var depth := rng.randf_range(float(dp[0]), float(dp[1])) * 1.2
		var bound := radius * 1.12 + 2.0
		p.merge({
			"depth": depth, "rim": rim,
			"stock": radius * radius * 10.0, "stock_max": radius * radius * 10.0,
			"floor": rim - depth,
			"level0": rim - LAKE_FREEBOARD,
			"bound": Vector2(bound, bound), "seed": Vector2(x, z),
			"built": false, "dirty": false,
		})
		if rng.randf() < float(LakeTypes.of(p)["island"]):
			var ia := rng.randf() * TAU
			var id := rng.randf_range(0.05, 0.25)
			p["island"] = Vector3(x + cos(ia) * radius * id, radius * rng.randf_range(0.08, 0.14), z + sin(ia) * radius * id)
		water.unbuilt_water.append(p)
		return p
	return {}

# Is a lake's middle here (within a unit)? For the map, to drop lakes charted before the lakes were remade.
func lake_center_at(pos: Vector2) -> bool:
	for p in pools_at(pos.x, pos.y):
		if p.get("lake", false) and Vector2(float(p["x"]), float(p["z"])).distance_to(pos) < 1.0:
			return true
	return false

# Is a termite mound's middle here (within a unit)? For the map, likewise.
func mound_center_at(pos: Vector2) -> bool:
	var mnd := mound_near(pos.x, pos.y)
	return not mnd.is_empty() and Vector2(float(mnd["x"]), float(mnd["z"])).distance_to(pos) < 1.0

# Is there ground you have dug (saved in your game) within `reach` of (x, z)?
func dug_near(x: float, z: float, reach: float) -> bool:
	if m == null or m.save == null:
		return false
	var cs := float(Chunk.SIZE)
	for k in m.save.chunk_cache:
		var cp: Vector3i = k
		if Vector2((float(cp.x) + 0.5) * cs - x, (float(cp.z) + 0.5) * cs - z).length() < reach + cs:
			return true
	return false

func gen_pool_cell(cell: Vector2i) -> void:
	gen_pool_cell_inner(cell)
	gen_marsh(cell, pool_cells[cell])
	var frozen := []
	for p: Dictionary in pool_cells[cell]:
		var copy := p.duplicate()
		copy.make_read_only()
		frozen.append(copy)
	frozen.make_read_only()
	pool_shapes[cell] = frozen

# ---------- Swamp water ----------
# A swamp lies at the water table: still, dark water stands in every hollow and slough, and in the wide low
# stretches the ground goes under altogether, leaving tussocks, roots and trunks poking out. Each 64-unit square
# of swamp gets one body of water (water.gd, kind "marsh"). A shared water table slopes down near river
# outlets, so neighbouring squares still meet without a step. Water fills below that line, starting from
# the low spots found here. It keeps clear of pools and lakes, which have their own water.
const MARSH_SQ := 64
const MARSH_LEVEL := -3.6   # below Main.SURFACE_BASE: floods low ground while leaving raised islands

func marsh_level() -> float:
	return Main.SURFACE_BASE + MARSH_LEVEL

func marsh_level_at(x: float, z: float) -> float:
	if streams == null:
		return marsh_level()
	return streams.water_table(x, z, marsh_level())

func gen_marsh(cell: Vector2i, pools: Array) -> void:
	if water == null:
		return
	var origin := Vector2(cell) * float(Main.POOL_CELL)
	var n := int(Main.POOL_CELL / MARSH_SQ)
	var level := marsh_level()
	for i in n:
		for j in n:
			var o := origin + Vector2(i, j) * float(MARSH_SQ)
			var mid := o + Vector2.ONE * float(MARSH_SQ) * 0.5
			if biome_weights(mid.x, mid.y)[3] < FLOOD_FROM:
				continue   # not swamp here
			if edge_dist(mid.x, mid.y) < Main.RIVER_WIDTH + 60.0:
				continue
			var seeds := []
			for gx in 8:
				for gz in 8:
					var x := o.x + 4.0 + float(gx) * 8.0
					var z := o.y + 4.0 + float(gz) * 8.0
					if base_height(x, z) > marsh_level_at(x, z) - 0.4:
						continue
					var clear := true
					for q in pools:
						var r := float(q["radius"])
						if Vector2(x - float(q["x"]), z - float(q["z"])).length() < r * 1.9 + 4.0:
							clear = false
					if clear and (streams == null or not streams.near(x, z, 6.0)):
						seeds.append(Vector2i(roundi(x), roundi(z)))
			if seeds.is_empty():
				continue
			var half := float(MARSH_SQ) * 0.5
			var p := {
				"kind": "marsh", "type": "bog", "x": mid.x, "z": mid.y, "radius": half, "depth": 4.5,
				"rim": level, "seeds": seeds,
				"stock": 1.0e9, "stock_max": 1.0e9,
				"floor": level - 4.5, "level0": level,
				"bound": Vector2(half - 0.5, half - 0.5), "seed": mid,
				"built": false, "dirty": false,
			}
			water.unbuilt_water.append(p)

func gen_pool_cell_inner(cell: Vector2i) -> void:
	var list := []
	pool_cells[cell] = list
	var rng := cell_rng(cell, 777)
	var origin := Vector2(cell) * float(Main.POOL_CELL)
	if add_lakes_touching(cell, list):
		return   # a lake reaches into this square: no small pool beside it
	if rng.randf() > Main.POOL_CHANCE:
		return
	for t in 8:
		var x := origin.x + rng.randf_range(30.0, Main.POOL_CELL - 30.0)   # always well inside its square
		var z := origin.y + rng.randf_range(30.0, Main.POOL_CELL - 30.0)
		var radius := rng.randf_range(5.0, 8.0)
		var depth := rng.randf_range(5.0, 7.5)   # deep enough to dive in
		if edge_dist(x, z) < Main.RIVER_WIDTH + 30.0:
			continue
		if streams != null and streams.near(x, z, radius * 1.5 + 25.0):
			continue
		if Vector2(x, z).distance_to(Main.STORAGE_XZ) < radius + 14.0:
			continue
		var wb := biome_weights(x, z)
		if wb[1] > 0.05 or wb[0] > 0.3 or wb[2] > 0.3:
			continue   # no pools on rocky ridges, deep in the desert or in the frozen tundra
		if wb[3] < 0.5 and wb[4] < 0.5 and wb[5] < 0.5 and rng.randf() > 0.3:
			continue   # pools are likelier in the swamp and the savanna
		if wb[4] >= 0.5:
			radius = rng.randf_range(10.0, 14.0)   # a savanna waterhole: wide and shallow
			depth = rng.randf_range(2.2, 3.0)
		var rim := base_height(x, z)
		var bound := radius * 1.5 + 2.0
		var p := {
			"kind": "pool", "x": x, "z": z, "radius": radius, "depth": depth, "rim": rim,
			"stock": radius * radius * 10.0, "stock_max": radius * radius * 10.0,
			"floor": rim - depth,                 # lowest point of the bowl
			"level0": rim - 0.25 * depth,         # water line when the pool is full
			"bound": Vector2(bound, bound), "seed": Vector2(x, z),
			"built": false, "dirty": false,       # drawn once the terrain around it exists
		}
		list.append(p)
		water.unbuilt_water.append(p)
		return

func near_pool(x: float, z: float, factor: float = 1.3) -> bool:
	for p in pools_at(x, z):
		var px: float = p["x"]
		var pz: float = p["z"]
		var r: float = p["radius"]
		var f := factor
		if p.get("lake", false):
			f = 1.0 + (factor - 1.0) * 0.25   # a big lake only needs a thin margin kept clear, so its banks can be planted
		if pool_dist(p, x, z) < r * f:
			return true
	return false

# ---------- The river ----------
# A river runs around the whole world and is its boundary. It is built from short pieces,
# each a body of water like a pool, so each one is drawn only when the ground near it is.

func generate_river() -> void:
	var seg := 25   # cells along the river per piece. Odd, so each piece has a middle cell.
	var across := int(Main.RIVER_WIDTH / 2.0)   # half-width of a piece, in cells
	var c := int(Main.RIVER_CENTER)
	# North and south pieces run the full width. East and west skip the corners the others cover.
	var sides := [
		{"axis": "x", "lo": -Main.HALF, "hi": Main.HALF - 1, "pos": Main.HALF - c},
		{"axis": "x", "lo": -Main.HALF, "hi": Main.HALF - 1, "pos": -(Main.HALF - c)},
		{"axis": "z", "lo": -(Main.HALF - Main.RIVER_WIDTH) + 1, "hi": Main.HALF - Main.RIVER_WIDTH - 1, "pos": Main.HALF - c},
		{"axis": "z", "lo": -(Main.HALF - Main.RIVER_WIDTH) + 1, "hi": Main.HALF - Main.RIVER_WIDTH - 1, "pos": -(Main.HALF - c)},
	]
	for side in sides:
		var a: int = side["lo"]
		while a <= int(side["hi"]):
			var b: int = mini(a + seg - 1, int(side["hi"]))
			var mid := int((a + b) / 2.0)
			var half := int((b - a) / 2.0)
			var seed_v := Vector2(mid, side["pos"]) if side["axis"] == "x" else Vector2(side["pos"], mid)
			var bound := Vector2(half, across) if side["axis"] == "x" else Vector2(across, half)
			rivers.append({
				"seed": seed_v, "bound": bound,
				"kind": "river", "floor": Main.RIVER_BED_Y, "level0": Main.RIVER_LEVEL,
				"stock": 1.0e12, "stock_max": 1.0e12,   # a river never runs dry
				"built": false, "dirty": false,
			})
			water.unbuilt_rivers.append(rivers[rivers.size() - 1])
			a = b + 1
	# The long rivers' water is drawn straight from their paths (river_water.gd), so it needs no ground data.

# ---------- Water pockets ----------

func pockets_at_cell(cell: Vector2i) -> Array:
	if not pocket_cells.has(cell):
		gen_pocket_cell(cell)
	return pocket_cells[cell]

# Pockets are sealed cavities underground that you find by digging. Each square makes its own.
func gen_pocket_cell(cell: Vector2i) -> void:
	var list := []
	pocket_cells[cell] = list
	var rng := cell_rng(cell, 2024)
	var origin := Vector2(cell) * float(Main.POCKET_CELL)
	for t in Main.POCKET_TRIES:
		var x := origin.x + rng.randf_range(11.0, Main.POCKET_CELL - 11.0)   # keeps each pocket inside its square
		var z := origin.y + rng.randf_range(11.0, Main.POCKET_CELL - 11.0)
		var radii := Vector3(
			rng.randf_range(3.0, 6.5), rng.randf_range(2.0, 3.5), rng.randf_range(3.0, 6.5))
		if edge_dist(x, z) < Main.HALF - Main.LAND + 8:
			continue
		var h := ground_height(x, z)
		var min_y := World.BEDROCK_Y + radii.y + 3.0
		var max_y := h - radii.y - Main.POCKET_MIN_DEPTH   # only deep down
		if max_y <= min_y:
			continue
		var y := rng.randf_range(min_y, max_y)
		var pos := Vector3(x, y, z)
		var clear := true
		for other in list:
			var other_pos: Vector3 = other["pos"]
			if other_pos.distance_to(pos) < 12.0:
				clear = false
				break
		if not clear:
			continue
		var p := {
			"kind": "pocket", "pos": pos, "radii": radii,
			"rmin": minf(radii.x, minf(radii.y, radii.z)),
			"level": y - radii.y * 0.2,   # water fills the lower part of the cavity
			"stock": radii.x * radii.z * 4.0,
			"stock_max": radii.x * radii.z * 4.0,
			"floor": y - radii.y, "level0": y - radii.y * 0.2,
			"bound": Vector2(radii.x + 2.0, radii.z + 2.0), "seed": Vector2(x, z),
			"built": false, "dirty": false,
		}
		list.append(p)
		water.unbuilt_water.append(p)

func pockets_near_chunk(cpos: Vector3i) -> Array:
	var cell := Vector2i(floori(float(cpos.x * Chunk.SIZE) / Main.POCKET_CELL), floori(float(cpos.z * Chunk.SIZE) / Main.POCKET_CELL))
	var lo := Vector3(cpos * Chunk.SIZE)
	var hi := lo + Vector3.ONE * Chunk.SIZE
	var margin := 4.0
	var result := []
	for p in pockets_at_cell(cell):
		var pos: Vector3 = p["pos"]
		var r: Vector3 = p["radii"]
		if pos.x + r.x + margin < lo.x or pos.x - r.x - margin > hi.x:
			continue
		if pos.y + r.y + margin < lo.y or pos.y - r.y - margin > hi.y:
			continue
		if pos.z + r.z + margin < lo.z or pos.z - r.z - margin > hi.z:
			continue
		result.append(p)
	return result
