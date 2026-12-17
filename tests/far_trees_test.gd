extends SceneTree

# The far stand-in trees (far_trees.gd, drawn by far_terrain.gd) are the trees of each kind of woodland: every woodland
# has its stand, every kind builds, a far picture of one woodland plants only that woodland's trees and about as thickly
# as it really grows, and hedgerows run along the field boundaries or square across them as the real ones do.

const FarTrees := preload("res://terrain/far_trees.gd")
const FIELD := 0.6   # the angle the test meadow's field boundaries run at

var error := ""

func _initialize() -> void:
	run.call_deferred()

# A far picture of flat ground that is all one kind of woodland, built at once.
func picture(biome: int, woodland: String) -> FarTerrain:
	var ft := FarTerrain.new()
	ft.radius = 400.0
	ft.step = 8.0
	ft.tree_skip = 40.0
	ft.height_fn = func(_x: float, _z: float) -> float: return 50.0
	ft.kind_fn = func(_x: float, _z: float) -> int: return Blocks.GRASS
	ft.edge_fn = func(_x: float, _z: float) -> float: return 10000.0
	ft.biome_fn = func(_x: float, _z: float) -> int: return biome
	ft.woodland_fn = func(_x: float, _z: float, _b: int) -> String: return woodland
	ft.field_fn = func(_x: float, _z: float) -> float: return FIELD
	root.add_child(ft)
	ft.update(Vector2.ZERO)
	while not ft.job.is_empty():
		ft.update(Vector2.ZERO)
	return ft

# How many stand-ins of each kind a picture planted.
func counts(ft: FarTerrain) -> Dictionary:
	var out := {}
	for kind: String in ft.tree_nodes:
		var mm := (ft.tree_nodes[kind] as MultiMeshInstance3D).multimesh
		if mm != null and mm.instance_count > 0:
			var species := kind.get_slice(":", 0)
			out[species] = int(out.get(species, 0)) + mm.instance_count
	return out

func total(c: Dictionary) -> int:
	var t := 0
	for kind: String in c:
		t += int(c[kind])
	return t

func only(c: Dictionary, allowed: Array, woodland: String) -> void:
	check(total(c) > 0, "A far " + woodland + " has no stand-in trees.")
	for kind: String in c:
		check(kind in allowed, "A far %s has a %s among its stand-ins." % [woodland, kind])

func run() -> void:
	# Every kind of woodland has its stand-ins, made of kinds that exist, in shares that add up.
	var woodlands := []
	for biome: int in Woodlands.TYPES:
		for e: Array in Woodlands.TYPES[biome]:
			woodlands.append(str(e[0]))
			check(FarTrees.STANDS.has(str(e[0])), "No far stand-in trees for " + str(e[0]) + ".")
	for woodland: String in FarTrees.STANDS:
		check(woodland in woodlands, "Far stand-in trees for a woodland that does not exist: " + woodland + ".")
		var stand: Array = FarTrees.STANDS[woodland]
		var shares := 0.0
		for e: Array in stand[1]:
			check(str(e[0]) in FarTrees.KINDS, "Unknown far stand-in kind " + str(e[0]) + ".")
			shares += float(e[1])
		check((stand[1] as Array).is_empty() or absf(shares - 1.0) < 0.01, "The far stand-in shares of %s add up to %.2f." % [woodland, shares])
	# Every kind builds, plain or coarse, its parts marked as wood (0), needles (0.5) or leaves (1).
	for kind: String in FarTrees.KINDS:
		for coarse: bool in [false, true]:
			var mesh := FarTrees.mesh(kind, coarse)
			check(mesh.get_surface_count() == 1 and mesh.surface_get_array_len(0) >= 3, "The far %s stand-in is empty." % kind)
			if mesh.get_surface_count() == 1:
				for c: Color in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
					if absf(c.a - roundf(c.a * 2.0) * 0.5) > 0.01:   # (vertex colours are kept to 8 bits)
						check(false, "The far %s stand-in has a part that is neither wood, needles nor leaves." % kind)
						break

	# A far picture of a woodland shows its own trees: led by its own kind, with the few others real woods have
	# mixed through them (woodlands.gd FOREST_MIX).
	var birch := picture(Main.FOREST, "Birch grove")
	var birch_count := counts(birch)
	only(birch_count, ["birch", "spruce", "maple", "oak"], "birch grove")
	check(int(birch_count.get("birch", 0)) * 10 > total(birch_count) * 6, "A far birch grove is not mostly birches.")
	birch.free()
	var maple := picture(Main.FOREST, "Autumn maple wood")
	var maple_count := counts(maple)
	only(maple_count, ["maple", "maple_scarlet", "maple_gold", "birch", "oak"], "maple wood")
	check(maple_count.has("maple") and maple_count.has("maple_scarlet") and maple_count.has("maple_gold"),
		"A far maple wood is not orange, scarlet and gold.")
	check(int(maple_count.get("birch", 0)) * 3 < total(maple_count), "A far maple wood is mostly birches.")
	maple.free()
	var firs := picture(Main.TUNDRA, "Snow-laden firs")
	only(counts(firs), ["snow_fir", "dead"], "snow-laden fir wood")
	firs.free()
	# Knee-high scrub shows nothing that far off, and open grassland only the odd lone oak.
	var scrub := picture(Main.TUNDRA, "Dwarf birch scrub")
	check(counts(scrub).is_empty(), "Far dwarf birch scrub has stand-in trees.")
	scrub.free()
	var grass := picture(Main.PLAINS, "Open grassland")
	var grass_count := counts(grass)
	only(grass_count, ["oak"], "open grassland")
	check(total(grass_count) * 10 < total(birch_count), "Far open grassland is wooded.")
	grass.free()
	# Hedgerows run along the meadow's field boundaries, or square across them. (Read from what is planted: a headless
	# test cannot read instances back from a MultiMesh.)
	var meadow := picture(Main.PLAINS, "Hedgerow meadow")
	only(counts(meadow), ["hedge", "poplar"], "hedgerow meadow")
	var planted := []
	for ix in range(-50, 51):
		for iz in range(-50, 51):
			meadow.plant_stand_in(float(ix) * 8.0, float(iz) * 8.0, 50.0, planted)
	var along := 0
	var across := 0
	for t: Array in planted:
		if t[5] != "hedge":
			continue
		var run_dir := Basis(Vector3.UP, float(t[6])).x   # each hedge is built along +X, then turned (make_stand_ins)
		var off := fposmod(atan2(run_dir.z, run_dir.x) - FIELD, PI)
		if off < 0.01 or off > PI - 0.01:
			along += 1
		elif absf(off - PI * 0.5) < 0.01:
			across += 1
		else:
			check(false, "A far hedgerow runs at an angle to the field boundaries.")
	check(along > 0 and across > 0, "Far hedgerows do not run both along and across the fields.")
	meadow.free()

	if error != "":
		printerr("[far-trees-test] FAIL: " + error)
		quit(1)
	else:
		print("[far-trees-test] PASS")
		quit(0)

func check(condition: bool, message: String) -> void:
	if not condition and error == "":
		error = message
