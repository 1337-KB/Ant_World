class_name AntColonies
extends RefCounted

# Every rival ant colony in the world, one to each biome (ant_species.gd), each run by its own dominion.gd: the forest's
# Rufa Thatch (main.dominion, whose first nest is main.rival) and the colonies of the desert, highlands, tundra, swamp,
# savanna and plains. All of a colony's nests stand well inside its own biome.
# This keeps what is shared between them: the terrain carves every nest's tunnels, the map shows every nest you have
# found, only the one living nest nearest your queen (of any colony) sends thieves, and night raids come from the
# nearest colony that is big enough. main.gd calls setup() after main.rival and main.dominion, and update() every frame.

const THIEF_PICK := 2.0

var m: Main
var list: Array[Dominion] = []        # the forest's first, then the others in ant_species.gd's order
var pick_clock := 0.0

func setup(main: Main) -> void:
	m = main
	list.clear()
	m.dominion.managed = true
	list.append(m.dominion)
	for sp: Dictionary in AntSpecies.LIST:
		if int(sp["biome"]) == Dominion.BIOME:
			continue
		var d := Dominion.new()
		d.managed = true
		d.setup(m, sp)
		if not d.absent:
			list.append(d)
	var all_prims: Array = []
	var sites: Array = []
	for d in list:
		all_prims.append_array(d.prims())
		sites.append_array(d.sites())
	m.terrain.rival_prims = all_prims
	m.terrain.rival_sites = sites

func of(id: String) -> Dominion:
	for d in list:
		if d.species["id"] == id:
			return d
	return null

func all_nests() -> Array[Rival]:
	var out: Array[Rival] = []
	for d in list:
		out.append_array(d.nests)
	return out

# ---------- Content and the terrain ----------

func blocks(x: float, z: float) -> bool:
	for d in list:
		if d.blocks(x, z):
			return true
	return false

func region(job: Dictionary) -> void:
	for d in list:
		d.region(job)

# ---------- Every frame ----------

func update(delta: float) -> void:
	pick_clock -= delta
	if pick_clock <= 0.0:
		pick_clock = THIEF_PICK
		pick_thief_nest()
	for d in list:
		d.update(delta)
	var entries: Array = []
	for d in list:
		entries.append_array(d.map_entries())
	m.world_map.rival_nests = entries

# Only the one living nest nearest your queen sends thieves, whichever colony it belongs to.
func pick_thief_nest() -> void:
	var source: Rival = null
	if is_instance_valid(m.queen):
		var q := m.queen.global_position
		var best_d := INF
		for n in all_nests():
			if n.dead:
				continue
			var dd := Vector2(q.x - n.site.x, q.z - n.site.z).length()
			if dd < best_d:
				best_d = dd
				source = n
	for n in all_nests():
		n.sends_thieves = n == source

# ---------- Your nests: resting and waking ----------

func home_spots() -> Array:
	var out: Array = []
	for d in list:
		out.append_array(d.home_spots())
	return out

func resting_at(p: Vector3) -> Rival:
	for d in list:
		var n := d.resting_at(p)
		if n != null:
			return n
	return null

# ---------- Night raids (raids.gd) ----------

func raid_ready() -> bool:
	for d in list:
		if d.raid_ready():
			return true
	return false

func raid_chance() -> float:
	var best := 0.0
	for d in list:
		best = maxf(best, d.raid_chance())
	return best

## The nest whose ants raid your queen: the nearest one, of any colony, that can.
func raid_nest() -> Rival:
	var best: Rival = null
	var best_d := INF
	var q: Vector3 = m.queen.global_position if is_instance_valid(m.queen) else m.storage_pos
	for n in all_nests():
		if not n.raid_ready():
			continue
		var dd := Vector2(q.x - n.site.x, q.z - n.site.z).length()
		if dd < best_d:
			best_d = dd
			best = n
	return best if best != null else m.rival

# ---------- Totals (journal.gd, progression.gd) ----------

func taken_total() -> int:
	var k := 0
	for d in list:
		k += d.taken_count() + (1 if d.conquered else 0)
	return k

func nest_total() -> int:
	var k := 0
	for d in list:
		k += d.nests.size()
	return k

func conquered_count() -> int:
	var k := 0
	for d in list:
		if d.conquered:
			k += 1
	return k

## One line per colony: the ones you have found (any nest seen), and the forest's always.
func progress_text() -> String:
	var lines := PackedStringArray()
	var unknown := 0
	for d in list:
		if d == m.dominion or d.conquered or d.nests.any(func(n: Rival) -> bool: return n.seen):
			lines.append(d.progress_text())
		else:
			unknown += 1
	if unknown > 0:
		lines.append("%d more ant colon%s rule other lands, not yet found." % [unknown, "y" if unknown == 1 else "ies"])
	return "\n".join(lines)

# ---------- Saving ----------

## The forest's colony saves under "dominion" as before; the others here, by their species id.
func save_state() -> Dictionary:
	var out := {}
	for d in list:
		if d != m.dominion:
			out[d.species["id"]] = d.save_state()
	return out

## `data` is the whole save.
func restore_state(data: Dictionary) -> void:
	m.dominion.restore_state(data)   # (older saves only had the first nest, "rival")
	var saved: Dictionary = data.get("ant_colonies", {})
	for d in list:
		if d != m.dominion and saved.has(d.species["id"]):
			d.restore_own(saved[d.species["id"]])
