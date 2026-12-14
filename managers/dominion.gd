class_name Dominion
extends RefCounted

# One rival ant colony and all its nests. There is one to each biome (ant_colonies.gd sets them up, each a different
# species: ant_species.gd), and all of a colony's nests stand well inside its own biome. Below, the forest's colony, the
# Rufa Thatch; the others work the same way, with their own names, colours and champion.
#
# The Rufa Thatch: the red wood ants (Formica rufa) who rule the forest. Seven of their nests (rival.gd) stand in it:
# six outlying nests and the capital, the farthest from your start. Taking a nest (killing its queen) makes it yours:
# you rest at it and wake there when you die (outposts.gd), and its store fills with sugar, resin and fiber. Each nest
# you take shows you the way to another. The capital's queen cannot be hurt while any outlying nest is still theirs, or
# while her champion, the Rufa Warden, lives. Take the capital and the forest is conquered: no more Rufa thieves or
# raids, and your ants learn their formic acid (a bigger acid tank: ACID_TANK_K).
# main.gd calls update() every frame; the forest's first nest is main.rival, where it has always stood. The other
# colonies have no first nest of their own: their nests gather round the heart of their biome nearest your start
# (find_heart), so you can reach each without crossing the whole world.

const BIOME := Main.FOREST            # the forest colony's biome: every Rufa nest stands well inside the forest (rival.gd INSIDE_MARGIN)
const OUTLYING := 6
const NEST_GAP := 260.0               # nests stand at least this far apart
const CAPITAL_DIST := Vector2(1000.0, 1400.0)   # the capital's distance from your start
const OUTLYING_DIST := Vector2(300.0, 1450.0)  # the outlying nests' distance from your start...
const OUTLYING_REACH := 950.0         # ...and at most this far from the capital
const CAPITAL_GROWN := 100            # the capital starts at full size (level 4)
const ACID_TANK_K := 1.25             # the reward for conquering the forest
const THIEF_PICK := 2.0               # seconds between choosing which nest sends thieves
# The other biomes' colonies (not the forest's): where their nests go round the heart of the biome.
const HEART_DIST := Vector2(700.0, 11000.0)   # the heart is at least this far from your start, and at most
const HEART_STEP := 200.0             # rings searched outward from the start
const HEART_MARGIN := 260.0           # the biome reaches this far round the heart on every side (less if none is that big)
const HEART_CAPITAL := 500.0          # the capital stands within this of the heart

var m: Main
var species: Dictionary = AntSpecies.forest()   # which colony this is (ant_species.gd)
var biome := BIOME
var absent := false                   # the world has no room for this colony (its biome is missing or too small)
var managed := false                  # ant_colonies.gd picks the thief nest and fills the map for every colony at once
var nests: Array[Rival] = []          # the outlying nests (the first is main.rival), then the capital
var capital: Rival
var warden_dead := false
var warden_hp := -1.0                 # the Warden's health when you last left her (-1: unhurt)
var conquered := false
var pick_clock := 0.0

func setup(main: Main, sp: Dictionary = {}) -> void:
	m = main
	nests.clear()
	if not sp.is_empty():
		species = sp
	biome = int(species["biome"])
	if biome != BIOME:
		setup_far()
		return
	var first := m.rival
	first.dominion = self
	nests.append(first)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(m.terrain.noise.seed) * 13 + 4243
	var start := Main.STORAGE_XZ
	capital = Rival.new()
	capital.dominion = self
	capital.capital = true
	capital.grown = CAPITAL_GROWN
	var at := find_spot(rng, func(x: float, z: float) -> bool:
		var d := Vector2(x, z).distance_to(start)
		return d >= CAPITAL_DIST.x and d <= CAPITAL_DIST.y)
	place(capital, at, rng)
	for i in OUTLYING - 1:
		var nest := Rival.new()
		nest.dominion = self
		var spot := find_spot(rng, func(x: float, z: float) -> bool:
			var d := Vector2(x, z).distance_to(start)
			return d >= OUTLYING_DIST.x and d <= OUTLYING_DIST.y and Vector2(x, z).distance_to(Vector2(capital.site.x, capital.site.z)) <= OUTLYING_REACH)
		place(nest, spot, rng)
	nests.append(capital)
	var all_prims: Array = []
	var sites: Array = []
	for n in nests:
		all_prims.append_array(n.prims)
		sites.append(Vector2(n.site.x, n.site.z))
	m.terrain.rival_prims = all_prims
	m.terrain.rival_sites = sites

## Every nest's tunnels and middle, for the terrain (ant_colonies.gd gathers all the colonies').
func prims() -> Array:
	var out: Array = []
	for n in nests:
		out.append_array(n.prims)
	return out

func sites() -> Array:
	var out: Array = []
	for n in nests:
		out.append(Vector2(n.site.x, n.site.z))
	return out

# ---------- The other biomes' colonies ----------

func setup_far() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(m.terrain.noise.seed) * 13 + 4243 + 977 * biome
	var heart := find_heart(rng)
	if heart == Vector2.INF:
		absent = true
		return
	capital = Rival.new()
	capital.dominion = self
	capital.capital = true
	capital.grown = CAPITAL_GROWN
	var at := find_spot_near(rng, heart, HEART_CAPITAL)
	if at == Vector3.INF:
		absent = true
		capital = null
		return
	place(capital, at, rng)
	var cxz := Vector2(at.x, at.z)
	for i in OUTLYING:
		var nest := Rival.new()
		nest.dominion = self
		var spot := find_spot_near(rng, cxz, OUTLYING_REACH)
		if spot == Vector3.INF:
			continue   # a small biome holds fewer nests
		place(nest, spot, rng)
	nests.append(capital)

## The heart of this colony's biome nearest your start: a spot the biome reaches far round on every side. Searched in
## rings outward from the start. Vector2.INF when the world has none of the biome.
func find_heart(rng: RandomNumberGenerator) -> Vector2:
	var start := Main.STORAGE_XZ
	var t := m.terrain
	var turn := rng.randf() * TAU
	for margin: float in [HEART_MARGIN, HEART_MARGIN * 0.5, Rival.INSIDE_MARGIN]:
		var r := HEART_DIST.x
		while r <= HEART_DIST.y:
			var n := clampi(int(r / 50.0), 24, 240)
			for i in n:
				var a := turn + TAU * float(i) / float(n)
				var x := start.x + cos(a) * r
				var z := start.y + sin(a) * r
				if t.edge_dist(x, z) < 300.0 + margin or t.biome_at(x, z) != biome:
					continue
				if m.rival.well_inside(x, z, biome, margin):
					return Vector2(x, z)
			r += HEART_STEP
	return Vector2.INF

## A good spot for a nest within `reach` of `around`, in this colony's biome and clear of its other nests: picky first,
## then closer together, nearer the biome's edge, and farther out. Vector3.INF when there is none.
func find_spot_near(rng: RandomNumberGenerator, around: Vector2, reach: float) -> Vector3:
	var t := m.terrain
	var flat := float(species.get("flat", 5.0))
	for pass_i in 4:
		var gap := NEST_GAP if pass_i < 2 else NEST_GAP * 0.7
		var margin := Rival.INSIDE_MARGIN if pass_i < 2 else Rival.INSIDE_MARGIN * 0.4
		var r := reach * (1.0 if pass_i < 3 else 1.8)
		for k in 220:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * r
			var x := around.x + cos(a) * d
			var z := around.y + sin(a) * d
			if not clear_of_nests(x, z, gap):
				continue
			if m.rival.ok_site(x, z, pass_i == 0, biome, margin, flat * (1.0 if pass_i < 2 else 1.6)):
				return Vector3(x, t.ground_height(x, z), z)
	return Vector3.INF

func place(nest: Rival, at: Vector3, rng: RandomNumberGenerator) -> void:
	var start := Main.STORAGE_XZ
	var toward := atan2(start.y - at.z, start.x - at.x)   # the doorway faces roughly toward your start
	nest.place(m, at, toward + rng.randf_range(-0.8, 0.8), rng.randi())
	if nest != capital:
		nests.append(nest)

# A good spot for a nest where `fits` says yes: well inside the forest, dry and level (rival.gd's ok_site), and clear
# of the other nests. Less fussy on later passes (closer together, nearer the forest's edge, then anywhere in the
# forest within reach), but always in the forest: a colony's nests never stand in another biome.
func find_spot(rng: RandomNumberGenerator, fits: Callable) -> Vector3:
	var t := m.terrain
	var start := Main.STORAGE_XZ
	for pass_i in 4:
		var gap := NEST_GAP if pass_i < 2 else NEST_GAP * 0.7
		var margin := Rival.INSIDE_MARGIN if pass_i < 2 else Rival.INSIDE_MARGIN * 0.4
		for k in 260:
			var a := rng.randf() * TAU
			var d := rng.randf_range(OUTLYING_DIST.x, CAPITAL_DIST.y * (1.0 if pass_i < 3 else 1.6))
			var x := start.x + cos(a) * d
			var z := start.y + sin(a) * d
			if (pass_i < 3 and not fits.call(x, z)) or not clear_of_nests(x, z, gap):
				continue
			if m.rival.ok_site(x, z, pass_i == 0, biome, margin):
				return Vector3(x, t.ground_height(x, z), z)
	# Nowhere fits: straight out from the start, past the last nest.
	var far := start + Vector2(CAPITAL_DIST.x, 0.0).rotated(rng.randf() * TAU)
	return Vector3(far.x, t.ground_height(far.x, far.y), far.y)

func clear_of_nests(x: float, z: float, gap: float) -> bool:
	for n in nests:
		if Vector2(x - n.site.x, z - n.site.z).length() < gap:
			return false
	if capital != null and capital.prims.size() > 0 and Vector2(x - capital.site.x, z - capital.site.z).length() < gap:
		return false
	return true

func outlying() -> Array[Rival]:
	var out: Array[Rival] = []
	for n in nests:
		if n != capital:
			out.append(n)
	return out

func taken_count() -> int:
	var k := 0
	for n in outlying():
		if n.dead:
			k += 1
	return k

# ---------- Content and the terrain ----------

## The nests' clearings: nothing else is built there (content.gd's inland() asks).
func blocks(x: float, z: float) -> bool:
	for n in nests:
		if n.blocks(x, z):
			return true
	return false

func region(job: Dictionary) -> void:
	for n in nests:
		n.region(job)

# ---------- The capital ----------

func capital_guarded() -> bool:
	return not conquered and (taken_count() < outlying_count() or not warden_dead)

func guard_message() -> void:
	if taken_count() < outlying_count():
		m.show_message("Your bites glance off her. The %s queen is guarded while her daughter nests stand: you have taken %d of %d." % [short(), taken_count(), outlying_count()])
	else:
		m.show_message("Your bites glance off her. Defeat her champion, the %s, first." % champion())

func warden_beaten(at: Vector3) -> void:
	if warden_dead:
		return
	warden_dead = true
	for kind in ["sugar", "resin", "resin", "silk"]:
		capital.drop(kind, 4, at + Vector3(randf_range(-1.5, 1.5), 1.0, randf_range(-1.5, 1.5)))
	if taken_count() >= outlying_count():
		m.show_message("BOSS DEFEATED: %s. The %s queen is unguarded!" % [champion(), short()])
	else:
		m.show_message("BOSS DEFEATED: %s. Her queen is still guarded while %d daughter nests stand." % [champion(), outlying_count() - taken_count()])

# ---------- Taking nests ----------

func first_sight(nest: Rival) -> String:
	if nest == capital:
		return "The %s capital! The %s' queen of queens lives here. She is guarded while any of their other nests stand." % [short(), species["ants"]]
	return "A %s nest! The %s rule the %s. Kill a nest's queen, deep inside, and the nest is yours." % [species["name"], species["ants"], land()]

func nest_taken(nest: Rival) -> void:
	if nest == capital:
		conquer()
		return
	var left := outlying_count() - taken_count()
	var text := "The %s queen is dead and her nest is yours (%d of %d taken). Rest there, wake there, and its store will fill with sugar, resin and fiber." % [short(), taken_count(), outlying_count()]
	var next := nearest_unseen(Vector2(nest.site.x, nest.site.z), left > 0)
	if next != null:
		next.seen = true
		var dir := m.progression.compass(Vector2(next.site.x - nest.site.x, next.site.z - nest.site.z))
		if next == capital:
			text += " Every trail in its tunnels leads to the %s capital, to the %s. It is on your map." % [short(), dir]
		else:
			text += " Scent trails in its tunnels lead to another %s nest, to the %s. It is on your map." % [short(), dir]
	elif left == 0:
		text += " All their daughter nests are yours: the capital stands alone."
	m.show_message(text)

## The nearest nest you have not found yet: outlying nests first, then the capital once they are all taken.
func nearest_unseen(from: Vector2, outlying_only: bool) -> Rival:
	var best: Rival = null
	var best_d := INF
	for n in nests:
		if n.seen or n.dead or (outlying_only and n == capital):
			continue
		var d := from.distance_to(Vector2(n.site.x, n.site.z))
		if d < best_d:
			best_d = d
			best = n
	return best

func conquer() -> void:
	if conquered:
		return
	conquered = true
	if species["reward"] != "acid":
		m.show_message("THE %s IS CONQUERED! You rule the %s now: no more %s thieves or raids, and their capital is your nest." % [String(species["name"]).to_upper(), land(), short()])
		return
	m.show_message("THE RUFA THATCH IS CONQUERED! The forest is yours: no more red ant thieves or raids, and their capital is your nest. Your ants have learned the red wood ants' formic acid: your acid tank holds 25% more.")
	if m.upgrades != null:
		m.upgrades.apply_stats(false)

## The acid tank multiplier this dominion gives (upgrades.gd).
func acid_tank_k() -> float:
	return ACID_TANK_K if conquered and species["reward"] == "acid" else 1.0

# ---------- Your nests: resting and waking ----------

## Where you wake at a taken nest: just outside its doorway.
func home_spots() -> Array:
	var out: Array = []
	for n in nests:
		if n.dead:
			var p := n.site + Vector3(cos(n.door), 0.0, sin(n.door)) * (RedNest.R + 3.0)
			p.y = m.terrain.ground_height(p.x, p.z)
			out.append(p)
	return out

## A taken nest you are resting at: inside its dome or by its doorway.
func resting_at(p: Vector3) -> Rival:
	for n in nests:
		if not n.dead:
			continue
		if Vector2(p.x - n.site.x, p.z - n.site.z).length() < RedNest.R + 5.0 and absf(p.y - n.site.y) < 12.0:
			return n
	return null

# ---------- Every frame ----------

func update(delta: float) -> void:
	if not managed:
		pick_clock -= delta
		if pick_clock <= 0.0:
			pick_clock = THIEF_PICK
			pick_thief_nest()
	for n in nests:
		n.update(delta)
	if not managed:
		publish_map()

# Only the living nest nearest your queen sends thieves, so seven nests do not all come at once.
func pick_thief_nest() -> void:
	var source: Rival = null
	if is_instance_valid(m.queen):
		source = nearest_living(m.queen.global_position)
	for n in nests:
		n.sends_thieves = n == source

func nearest_living(p: Vector3) -> Rival:
	var best: Rival = null
	var best_d := INF
	for n in nests:
		if n.dead:
			continue
		var d := Vector2(p.x - n.site.x, p.z - n.site.z).length()
		if d < best_d:
			best_d = d
			best = n
	return best

func publish_map() -> void:
	m.world_map.rival_nests = map_entries()

func map_entries() -> Array:
	var list: Array = []
	for n in nests:
		if n.seen:
			list.append(n.map_entry())
	return list

func progress_text() -> String:
	var who := "The %s (%s of the %s)" % [species["name"], species["ants"], land()]
	var acid: bool = species["reward"] == "acid"
	if conquered:
		return who + (": conquered. Your acid tank holds 25% more." if acid else ": conquered.")
	var capital_text := "their capital is guarded" if capital_guarded() else "their capital is open: kill the queen"
	if taken_count() >= outlying_count() and not warden_dead:
		capital_text = "their capital's %s still stands" % champion()
	return "%s: %d of %d nests taken; %s.%s" % [who, taken_count(), outlying_count(), capital_text,
		" Conquer them for a 25% bigger acid tank." if acid else ""]

# ---------- Names ----------

func short() -> String:
	return String(species["short"])

func champion() -> String:
	return String(species["champion"])

## The colony's land, in words: "forest", "desert"...
func land() -> String:
	return ["forest", "desert", "highlands", "tundra", "swamp", "savanna", "plains"][clampi(biome, 0, 6)]

## How many outlying nests there are (a small biome may hold fewer than OUTLYING).
func outlying_count() -> int:
	return nests.size() - (1 if capital != null else 0)

# ---------- Night raids (raids.gd) ----------

func raid_ready() -> bool:
	for n in nests:
		if n.raid_ready():
			return true
	return false

func raid_chance() -> float:
	var best := 0.0
	for n in nests:
		if n.raid_ready():
			best = maxf(best, n.raid_chance())
	return best

## The nest whose ants raid your queen: the nearest one that can.
func raid_nest() -> Rival:
	var best: Rival = null
	var best_d := INF
	var q: Vector3 = m.queen.global_position if is_instance_valid(m.queen) else m.storage_pos
	for n in nests:
		if not n.raid_ready():
			continue
		var d := Vector2(q.x - n.site.x, q.z - n.site.z).length()
		if d < best_d:
			best_d = d
			best = n
	return best if best != null else m.rival

# ---------- Saving ----------

func save_state() -> Dictionary:
	var list: Array = []
	for n in nests:
		list.append(n.save_state())
	var hp := warden_hp
	for c in Registry.of("creatures"):
		var r := c as RedAnt
		if r != null and r.is_boss and not warden_dead and r.health > 0.0 and r.rival != null and r.rival.dominion == self:
			hp = r.health   # the Warden is here now: keep her health as it is
	return {"nests": list, "warden_dead": warden_dead, "conquered": conquered, "warden_hp": hp}

## `data` is the whole save. Older saves only had the first nest ("rival").
func restore_state(data: Dictionary) -> void:
	var d: Dictionary = data.get("dominion", {})
	if d.is_empty():
		m.rival.restore_state(data.get("rival", {}))
		return
	restore_own(d)

## One colony's own part of the save (save_state()).
func restore_own(d: Dictionary) -> void:
	var list: Array = d.get("nests", [])
	for i in mini(list.size(), nests.size()):
		nests[i].restore_state(list[i])
	warden_dead = bool(d.get("warden_dead", false))
	warden_hp = float(d.get("warden_hp", -1.0))
	conquered = bool(d.get("conquered", false))
