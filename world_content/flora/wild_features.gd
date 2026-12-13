class_name WildFeatures
extends RefCounted

# Small one-off places scattered between the landmarks, so the filler between them is not the same everywhere:
#   boulder field   a spill of rocks of all sizes, with moss and ferns (or dry scrub) between them
#   fallen trunk    a big tree that came down long ago, mossy, with ferns and fungi round it
#   mushroom ring   a fairy ring: one kind of mushroom standing in a circle
#   mossy hollow    a damp dip carpeted with moss, ferns and old leaves
#   snag stand      a few dead trees standing together where lightning or a storm killed them
# About one square in twelve gets one, picked to suit the biome. Each square uses its own dice, so nothing
# else moves. Nothing is added right round the spawn.

const CHANCE := 0.085          # share of squares with a feature
const CHANCE_NEAR := 0.05      # inside the start ring (Woodlands.START_R)
const CLEAR := 60.0            # nothing round the spawn, this far out

# Which features suit each biome, with weights.
const KINDS := {
	Main.FOREST: {"boulders": 1.0, "trunk": 1.2, "ring": 0.9, "hollow": 1.0, "snags": 0.5},
	Main.SWAMP: {"hollow": 1.4, "snags": 1.0, "ring": 0.4},
	Main.HIGHLANDS: {"boulders": 2.0, "snags": 0.6, "ring": 0.4},
	Main.TUNDRA: {"boulders": 2.0, "snags": 1.0},
	Main.PLAINS: {"boulders": 0.8, "ring": 1.2},
	Main.SAVANNA: {"boulders": 1.5, "snags": 0.6},
	Main.DESERT: {"boulders": 1.0},
}

static func region(c: Content, job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var rect := c.m.stream.region_rect(key)
	var mid := rect.get_center()
	var from_start := mid.distance_to(Main.STORAGE_XZ)
	if from_start < CLEAR:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 5150))
	if rng.randf() > (CHANCE_NEAR if from_start < Woodlands.START_R else CHANCE):
		return
	var x := rect.position.x + rng.randf_range(8.0, Main.REGION_SIZE - 8.0)
	var z := rect.position.y + rng.randf_range(8.0, Main.REGION_SIZE - 8.0)
	if not c.inland(x, z) or c.terrain.near_pool(x, z, 6.0) or c.terrain.on_grass_hill(x, z):
		return
	if c.terrain.streams != null and c.terrain.streams.near(x, z, 10.0):
		return
	var biome := c.terrain.biome_at(x, z)
	var kinds: Dictionary = KINDS.get(biome, {})
	if kinds.is_empty():
		return
	var total := 0.0
	for k in kinds:
		total += float(kinds[k])
	var r := rng.randf() * total
	var pick := ""
	for k in kinds:
		r -= float(kinds[k])
		if r <= 0.0:
			pick = k
			break
	match pick:
		"boulders": boulder_field(c, job, x, z, rng, biome)
		"trunk": fallen_trunk(c, job, x, z, rng)
		"ring": mushroom_ring(c, job, x, z, rng)
		"hollow": mossy_hollow(c, job, x, z, rng)
		"snags": snag_stand(c, job, x, z, rng)

static func flora(c: Content, job: Dictionary, species: int, x: float, z: float, rng: RandomNumberGenerator) -> void:
	c.add_flora_instance(job["flora"], species, x, z, rng)

static func boulder_field(c: Content, job: Dictionary, x: float, z: float, rng: RandomNumberGenerator, biome: int) -> void:
	# Big ones near the middle, smaller ones spilling out to one side, as if they rolled there.
	var spill := rng.randf() * TAU
	var placed := 0
	for i in rng.randi_range(6, 12):
		var d := rng.randf_range(0.0, 9.0)
		var a := spill + rng.randf_range(-1.2, 1.2) if d > 3.0 else rng.randf() * TAU
		var px := x + cos(a) * d
		var pz := z + sin(a) * d
		var size := lerpf(2.4, 0.6, d / 9.0) * rng.randf_range(0.7, 1.2)
		if c.near_obstacle(px, pz, size + 0.4) or c.terrain.near_pool(px, pz, 2.0):
			continue
		c.add_rock(px, pz, size, rng, biome)
		placed += 1
	if placed == 0:
		return
	# Between the stones: moss and ferns where it is damp, dry scrub where it is not.
	var damp := biome == Main.FOREST or biome == Main.HIGHLANDS or biome == Main.SWAMP
	for i in 26:
		var a := rng.randf() * TAU
		var d := rng.randf_range(1.0, 10.0)
		var species := (10 if rng.randf() < 0.6 else 18) if damp else (21 if biome != Main.TUNDRA else 26)
		flora(c, job, species, x + cos(a) * d, z + sin(a) * d, rng)

static func fallen_trunk(c: Content, job: Dictionary, x: float, z: float, rng: RandomNumberGenerator) -> void:
	if not c.forest_log_allowed(x, z) or c.near_obstacle(x, z, 9.0):
		return
	var length := rng.randf_range(11.0, 17.0)
	var radius := rng.randf_range(0.9, 1.4)
	var bark := Color(0.34, 0.26, 0.18).lerp(Color(0.42, 0.38, 0.32), rng.randf())
	WoodlandLandmarks.fallen_log(c, job, x, z, rng, length, radius, bark, "fallen")
	# Ferns, moss and fungi in the damp shade along it.
	for i in 22:
		var a := rng.randf() * TAU
		var d := rng.randf_range(length * 0.25, length * 0.6)
		var species: int = [18, 18, 10, 15, 23, 13][rng.randi() % 6]
		flora(c, job, species, x + cos(a) * d, z + sin(a) * d, rng)

static func mushroom_ring(c: Content, job: Dictionary, x: float, z: float, rng: RandomNumberGenerator) -> void:
	# One kind of mushroom, standing in a circle a few strides across: the underground fungus spreads
	# outward evenly and fruits only at its edge.
	var species: int = [14, 13, 16, 12][rng.randi() % 4]
	var radius := rng.randf_range(2.6, 5.0)
	var n := int(radius * 6.0)
	for i in n:
		var a := float(i) / float(n) * TAU + rng.randf_range(-0.08, 0.08)
		var d := radius + rng.randf_range(-0.35, 0.35)
		if rng.randf() < 0.15:
			continue   # gaps in the ring
		flora(c, job, species, x + cos(a) * d, z + sin(a) * d, rng)
	# The grass just inside the ring grows richer: a few clover tufts.
	for i in 8:
		var a := rng.randf() * TAU
		flora(c, job, 19, x + cos(a) * radius * 0.8, z + sin(a) * radius * 0.8, rng)

static func mossy_hollow(c: Content, job: Dictionary, x: float, z: float, rng: RandomNumberGenerator) -> void:
	# A damp patch about ten strides across: a carpet of moss, ferns round its rim, old leaves in drifts,
	# and a mossy stone or two.
	var radius := rng.randf_range(4.0, 6.5)
	for i in 46:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius
		flora(c, job, 10, x + cos(a) * d, z + sin(a) * d, rng)
	for i in 16:
		var a := rng.randf() * TAU
		var d := radius * rng.randf_range(0.75, 1.15)
		flora(c, job, 18, x + cos(a) * d, z + sin(a) * d, rng)
	for i in 10:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.0, radius)
		flora(c, job, 23 if rng.randf() < 0.7 else 15, x + cos(a) * d, z + sin(a) * d, rng)
	for i in rng.randi_range(1, 2):
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.5, radius * 0.6)
		var px := x + cos(a) * d
		var pz := z + sin(a) * d
		if not c.near_obstacle(px, pz, 1.5):
			c.add_rock(px, pz, rng.randf_range(0.7, 1.3), rng, Main.FOREST)

static func snag_stand(c: Content, job: Dictionary, x: float, z: float, rng: RandomNumberGenerator) -> void:
	# Three to five dead trees close together, with fallen twigs at their feet.
	for i in rng.randi_range(3, 5):
		var a := rng.randf() * TAU
		var d := 0.0 if i == 0 else rng.randf_range(4.0, 9.0)
		var px := x + cos(a) * d
		var pz := z + sin(a) * d
		if c.near_obstacle(px, pz, 3.0) or c.terrain.near_pool(px, pz, 3.0):
			continue
		c.add_dead_tree(px, pz, rng)
	for i in 14:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.5, 9.0)
		flora(c, job, 24, x + cos(a) * d, z + sin(a) * d, rng)
