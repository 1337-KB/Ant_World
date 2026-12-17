class_name SaveGame
extends Node

# Saving and loading. The world is made from a seed, so only what you CHANGED is saved:
# the chunks you dug or filled, your structures and what they hold, your inventory and class,
# the time, the map you have uncovered, and which termite colonies you destroyed.
#
# F5 saves by hand. The game also saves every minute and when you close the window.
# Shift+F9 deletes the save and starts a new world.

const PATH := "user://colony_save.dat"
const VERSION := 2
const TerrainStorage = preload("res://managers/terrain_store.gd")
const AUTOSAVE_SECONDS := 60.0
const SPAWN_CHECK_SECONDS := 0.5

var m: Main
var data := {}                 # what was read from disk. Empty on a new world.
var has_save := false
var chunk_cache := {}          # Vector3i -> one entry per changed chunk (see "Changed ground" below)
var dirty_chunks := {}         # chunks changed since they were last copied into the cache
var saved_chunks := {}         # saved chunks waiting for their column to be generated
var pending_things: Array = [] # saved structures waiting for the ground under them to exist
var timer := 0.0
var spawn_timer := 0.0
var task_id := -1
var disabled := false          # true while starting a new world, so nothing saves over it
var save_path := PATH
var terrain_store := TerrainStorage.new()
var terrain_failed := false
var pending_error := ""
var write_result := OK
var announce_pending := false
var page_retry_at := 0
var pending_pages: Array = []  # inline chunks from older saves, including columns not yet visited

func setup(main: Main) -> void:
	m = main

func _exit_tree() -> void:
	if task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(task_id)
		task_id = -1

# ---------- Reading ----------

func load_file() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		terrain_load_failed("The save file could not be opened. Saving is disabled to protect it; restore a backup of the save folder and restart.")
		return
	if f.get_length() <= 8:
		f.close()
		terrain_load_failed("The save file is incomplete. Saving is disabled; restore a backup of the save folder and restart.")
		return
	var raw_size := int(f.get_64())
	var packed := f.get_buffer(f.get_length() - f.get_position())
	f.close()
	if raw_size <= 0:
		terrain_load_failed("The save file has an invalid size. Saving is disabled; restore a backup of the save folder and restart.")
		return
	var raw := packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size:
		terrain_load_failed("The save file could not be read. Saving is disabled; restore a backup of the save folder and restart.")
		return
	var d = bytes_to_var(raw)
	if typeof(d) != TYPE_DICTIONARY or int(d.get("version", 0)) not in [1, VERSION] or not d.get("chunks", {}) is Dictionary:
		terrain_load_failed("The save file is invalid or from an unsupported version. Saving is disabled to protect it.")
		return
	data = d
	has_save = true
	chunk_cache = data.get("chunks", {})
	saved_chunks = chunk_cache.duplicate()
	pending_things = data.get("things", []).duplicate()
	pending_pages.clear()
	for cp in chunk_cache:
		if not (chunk_cache[cp] as Dictionary).has("file"):
			pending_pages.append(cp)

# Termite colonies you destroyed stay destroyed. Call after the noise is set up, before any ground exists.
func restore_early() -> void:
	if not has_save:
		return
	for cell in data.get("dead_mounds", []):
		var mm: Dictionary = m.terrain.mound_at_cell(cell)
		if not mm.is_empty():
			mm["dead"] = true
			mm["alive"] = false
	m.pop.restore_live_state(data.get("live_colonies", []))
	repair_old_ground()   # older saves kept whole chunks, which no longer line up with today's ground: see below
	m.atmos.day_time = float(data.get("day_time", m.atmos.day_time))
	m.atmos.day_count = int(data.get("day_count", m.atmos.day_count))
	if m.sleeping != null:
		m.sleeping.spawn_bed = data.get("bed", Vector3.INF)   # the nest chamber you respawn at
	m.raids.restore_state(data.get("raids", {}))
	m.journal.load_data(data.get("journal", {}))
	m.ant_colonies.restore_state(data)   # every rival ant nest of every colony (older saves only had the first, "rival")
	var pr: Dictionary = data.get("progress", {})
	if not pr.is_empty():
		m.progression.tier = int(pr.get("tier", 1))
		m.progression.done = (pr.get("done", {}) as Dictionary).duplicate()
		m.progression.colonies_destroyed = int(pr.get("colonies", 0))
		m.progression.great_destroyed = bool(pr.get("great", false))
		m.progression.farm_harvests = clampi(int(pr.get("farm_harvests", 0)), 0, Progression.FARM_YIELD_GOAL)
		m.progression.fungus_harvests = clampi(int(pr.get("fungus_harvests", 0)), 0, Progression.FARM_WATER_GOAL)
		for k in pr.get("relics_taken", []):
			m.content.relics_taken[k] = true
		for k in pr.get("guardians_beaten", []):
			m.content.guardians_beaten[k] = true
		for k in pr.get("vine_resin_taken", []):
			SwampVines.resin_taken[k] = true
		TermiteQueen.ward_up = not m.progression.done.has("relics")

# ---------- Changed ground ----------
# A changed chunk is saved as the CHANGE you made to it: how much each sample's density moved away from the
# ground the world's code makes there ("d", a float per sample, almost all 0), and the material of any sample whose
# material you changed ("m", NO_CHANGE elsewhere). On loading, the change is laid on the ground as the code makes it
# today. So when the ground's shape is changed in an update (hills, rivers, woodlands), your tunnels and fills follow
# the new ground, instead of the saved chunk standing at the old height with cliffs round its edges and plants
# hanging over it. Entries with "k" are in this form; older saves held the whole chunk and are repaired on loading.

const NO_CHANGE := 255
var base := {}                 # Vector3i -> [density, material] of the untouched ground there, for working out changes
var col_caches := {}           # column -> ground heights, while working out untouched ground
var col_shift := {}            # column -> how far each spot of an old saved column was slid (repair_old_ground)

# The ground as the world's code makes it here, before anyone changed it. [density, material]
func untouched(cpos: Vector3i) -> Array:
	if base.has(cpos):
		return base[cpos]
	var col := Vector2i(cpos.x, cpos.z)
	if not col_caches.has(col):
		if col_caches.size() > 64:
			col_caches.clear()
		m.terrain.ready_pools(col)
		col_caches[col] = m.terrain.gen_column_cache(col)
	var cache: Dictionary = col_caches[col]
	var d := PackedFloat32Array()
	var mt := PackedByteArray()
	var job := m.terrain.prepare_chunk(cpos, cache)
	var chunk: Chunk = null
	if not job.is_empty():
		chunk = m.terrain.compute_chunk(job, cache)[0]
	if chunk != null:
		d = chunk.density
		mt = chunk.material
	else:
		var n := Chunk.SIZE * Chunk.SIZE * Chunk.SIZE
		d.resize(n)
		d.fill(-1.0)   # open air
		mt.resize(n)
	base[cpos] = [d, mt]
	return base[cpos]

# What to save for a changed chunk: its change from the untouched ground.
func change_of(cpos: Vector3i, chunk: Chunk) -> Dictionary:
	var b := untouched(cpos)
	var bd: PackedFloat32Array = b[0]
	var bm: PackedByteArray = b[1]
	var dd := PackedFloat32Array()
	dd.resize(bd.size())
	var mm := PackedByteArray()
	mm.resize(bd.size())
	mm.fill(NO_CHANGE)
	for i in bd.size():
		dd[i] = chunk.density[i] - bd[i]
		if chunk.material[i] != bm[i]:
			mm[i] = chunk.material[i]
	var e := {"k": 1, "d": dd.to_byte_array(), "m": mm}
	if not chunk.paint.is_empty():
		e["p"] = chunk.paint   # dye sprayed on it
	return e

# Called while ground is generated: puts your changes into a chunk. True if it did.
func apply_saved_chunk(cpos: Vector3i) -> bool:
	if not saved_chunks.has(cpos):
		return false
	var e := terrain_store.read_entry(saved_chunks[cpos])
	if e.is_empty():
		terrain_load_failed()
		return false
	if not valid_chunk_entry(e):
		push_error("A saved terrain chunk has invalid sample arrays.")
		terrain_load_failed()
		return false
	var chunk := m.world.get_or_create_chunk(cpos)
	if e.has("k"):
		var b := untouched(cpos)
		var bd: PackedFloat32Array = b[0]
		var bm: PackedByteArray = b[1]
		var dd := (e["d"] as PackedByteArray).to_float32_array()
		var mm: PackedByteArray = e["m"]
		var d := PackedFloat32Array()
		d.resize(bd.size())
		var mt := bm.duplicate()
		for i in bd.size():
			d[i] = clampf(bd[i] + dd[i], -1.0, 1.0)
			if mm[i] != NO_CHANGE:
				mt[i] = mm[i]
			elif d[i] > 0.0 and bd[i] <= 0.0:
				mt[i] = Blocks.DIRT   # ground you filled where the untouched ground is open air
		chunk.density = d
		chunk.material = mt
	else:
		chunk.density = (e["d"] as PackedByteArray).to_float32_array()
		chunk.material = e["m"]
	if e.has("p"):
		chunk.paint = e["p"]
	saved_chunks.erase(cpos)
	m.stream.edited_cols[Vector2i(cpos.x, cpos.z)] = true
	return true

func valid_chunk_entry(e: Dictionary) -> bool:
	var count := Chunk.SIZE * Chunk.SIZE * Chunk.SIZE
	return e.get("d") is PackedByteArray and e["d"].size() == count * 4 \
		and e.get("m") is PackedByteArray and e["m"].size() == count \
		and (not e.has("p") or (e["p"] is PackedByteArray and e["p"].size() == count))

func terrain_load_failed(reason: String = "Saved terrain could not be loaded. Saving is disabled to protect your world. Restore its terrain_chunks folder and restart.") -> void:
	terrain_failed = true
	disabled = true
	pending_error = reason
	push_error(pending_error)

func paging_failed() -> void:
	pending_error = "Edited terrain could not be paged to disk. It has been kept in memory; check available disk space."
	page_retry_at = Time.get_ticks_msec() + 5000

# Old saves can contain years of unvisited edits. Move those payloads out of all loaded-save aliases too.
func migrate_pending(budget_ms: float = 1.0) -> void:
	if Time.get_ticks_msec() < page_retry_at:
		return
	var start := Time.get_ticks_usec()
	while not pending_pages.is_empty() and (Time.get_ticks_usec() - start) / 1000.0 < budget_ms:
		var cp: Vector3i = pending_pages.back()
		var entry: Dictionary = chunk_cache[cp]
		if not entry.has("file") and not dirty_chunks.has(cp):
			var reference := terrain_store.write_entry(entry)
			if reference.is_empty():
				paging_failed()
				return
			chunk_cache[cp] = reference
			if saved_chunks.has(cp) and is_same(saved_chunks[cp], entry):
				saved_chunks[cp] = reference
			if m.world.get_chunk(cp) == null:
				base.erase(cp)
		pending_pages.pop_back()

# Only references remain after a far-away column has been persisted. Partial work resumes next tick.
func page_column(col: Vector2i, budget_ms: float = 2.0) -> Error:
	if Time.get_ticks_msec() < page_retry_at:
		return ERR_BUSY
	var start := Time.get_ticks_usec()
	for cy in range(Main.CY_MIN, Main.HEIGHT_CHUNKS):
		var cp := Vector3i(col.x, cy, col.y)
		var chunk := m.world.get_chunk(cp)
		if dirty_chunks.has(cp) and chunk != null:
			chunk_cache[cp] = change_of(cp, chunk)
		if chunk_cache.has(cp) and not (chunk_cache[cp] as Dictionary).has("file"):
			var reference := terrain_store.write_entry(chunk_cache[cp])
			if reference.is_empty():
				paging_failed()
				return ERR_CANT_CREATE
			chunk_cache[cp] = reference
		dirty_chunks.erase(cp)
		base.erase(cp)
		if (Time.get_ticks_usec() - start) / 1000.0 >= budget_ms:
			return ERR_BUSY
	for cy in range(Main.CY_MIN, Main.HEIGHT_CHUNKS):
		var cp := Vector3i(col.x, cy, col.y)
		if chunk_cache.has(cp):
			saved_chunks[cp] = chunk_cache[cp]
	col_caches.erase(col)
	return OK

# Saves from before the change above held each changed chunk whole, shaped by the ground code of the day it was
# saved. Where the ground code has moved the surface since, those chunks no longer meet the ground around them.
# This lines them up again, once, column by column: it finds how far the old surface sits above or below today's
# (using only spots that still have their natural top, so pits you dug are not mistaken for the shift), smooths
# that, slides the whole saved column up or down by it, and stores the result in the new form.
const REPAIR_RADIUS := 4
const TOPSOIL := [Blocks.GRASS, Blocks.MEADOW, Blocks.DRY_GRASS, Blocks.SNOW, Blocks.SAND, Blocks.MUD]   # only ever on top

func repair_old_ground() -> void:
	var cols := {}
	for cp in chunk_cache:
		if not (chunk_cache[cp] as Dictionary).has("k"):
			if not cols.has(Vector2i(cp.x, cp.z)):
				cols[Vector2i(cp.x, cp.z)] = []
			cols[Vector2i(cp.x, cp.z)].append(cp)
	if cols.is_empty():
		return
	var t := Time.get_ticks_msec()
	var moved := 0
	for col: Vector2i in cols:
		if repair_column(col, cols[col]):
			moved += 1
		if terrain_failed:
			return
	# Whatever stood on the old ground moves with it.
	for t2 in pending_things:
		if t2.has("xf"):
			var xf: Transform3D = t2["xf"]
			xf.origin.y -= shift_at(xf.origin)
			t2["xf"] = xf
	var a: Dictionary = data.get("ant", {})
	if a.has("xf"):
		var axf: Transform3D = a["xf"]
		axf.origin.y -= shift_at(axf.origin)
		a["xf"] = axf
	if a.get("spawn") is Vector3:
		var sp: Vector3 = a["spawn"]
		sp.y -= shift_at(sp)
		a["spawn"] = sp
	saved_chunks = chunk_cache.duplicate()
	for k in base.keys():
		if not chunk_cache.has(k):
			base.erase(k)
	col_caches.clear()
	print("Save repair: %d old columns, %d moved to meet today's ground, %d ms" % [cols.size(), moved, Time.get_ticks_msec() - t])

# How far the old ground at this spot was slid down (negative: up) by the repair.
func shift_at(p: Vector3) -> float:
	var col := Vector2i(floori(p.x / Chunk.SIZE), floori(p.z / Chunk.SIZE))
	if not col_shift.has(col):
		return 0.0
	var lx := clampi(floori(p.x) - col.x * Chunk.SIZE, 0, Chunk.SIZE - 1)
	var lz := clampi(floori(p.z) - col.y * Chunk.SIZE, 0, Chunk.SIZE - 1)
	return (col_shift[col] as PackedFloat32Array)[lx + lz * Chunk.SIZE]

# The density at world height y in this column: the saved chunk where there is one, else the untouched ground.
func _stack_at(col: Vector2i, saved: Dictionary, lx: int, lz: int, y: int) -> float:
	var cy := floori(y / float(Chunk.SIZE))
	if cy < Main.CY_MIN:
		return 1.0
	if cy >= Main.HEIGHT_CHUNKS:
		return -1.0
	var ly := y - cy * Chunk.SIZE
	var i := lx + lz * Chunk.SIZE + ly * Chunk.SIZE * Chunk.SIZE
	if saved.has(cy):
		return (saved[cy][0] as PackedFloat32Array)[i]
	# Above the highest saved chunk: if the saved ground was open to the sky there, so was the old ground above it
	# (the untouched ground there today may have risen since).
	var top_cy := -999
	for k in saved:
		top_cy = maxi(top_cy, int(k))
	if cy > top_cy and top_cy != -999:
		var ti := lx + lz * Chunk.SIZE + (Chunk.SIZE - 1) * Chunk.SIZE * Chunk.SIZE
		if (saved[top_cy][0] as PackedFloat32Array)[ti] <= 0.0:
			return -1.0
	return (untouched(Vector3i(col.x, cy, col.y))[0] as PackedFloat32Array)[i]

func _mat_at(col: Vector2i, saved: Dictionary, lx: int, lz: int, y: int) -> int:
	var cy := clampi(floori(y / float(Chunk.SIZE)), Main.CY_MIN, Main.HEIGHT_CHUNKS - 1)
	var ly := clampi(y - cy * Chunk.SIZE, 0, Chunk.SIZE - 1)
	var i := lx + lz * Chunk.SIZE + ly * Chunk.SIZE * Chunk.SIZE
	if saved.has(cy):
		return (saved[cy][1] as PackedByteArray)[i]
	return (untouched(Vector3i(col.x, cy, col.y))[1] as PackedByteArray)[i]

# The top surface at a spot: [height (between samples), material of the top solid sample], or [] if none.
func _top(col: Vector2i, saved: Dictionary, untouched_only: bool, lx: int, lz: int, from_y: int) -> Array:
	var none := {}
	var src := none if untouched_only else saved
	for y in range(from_y, Main.CY_MIN * Chunk.SIZE - 1, -1):
		var d0 := _stack_at(col, src, lx, lz, y)
		if d0 > 0.0:
			var d1 := _stack_at(col, src, lx, lz, y + 1)
			return [y + d0 / maxf(d0 - d1, 0.0001), _mat_at(col, src, lx, lz, y)]
	return []

func repair_column(col: Vector2i, chunks: Array) -> bool:
	var S := Chunk.SIZE
	var saved := {}   # layer -> [density, material]
	for cp in chunks:
		var e := terrain_store.read_entry(chunk_cache[cp])
		if not valid_chunk_entry(e):
			terrain_load_failed()
			return false
		saved[cp.y] = [(e["d"] as PackedByteArray).to_float32_array(), e["m"]]
	# How far the old surface sits from today's, where the old top is still natural ground.
	var raw := PackedFloat32Array()
	raw.resize(S * S)
	var natural := PackedByteArray()
	natural.resize(S * S)
	var any := false
	# Start looking for the surface just above the highest ground there could be, not at the top of the sky.
	if not col_caches.has(col):
		m.terrain.ready_pools(col)
		col_caches[col] = m.terrain.gen_column_cache(col)
	var from_y := floori(float(col_caches[col]["max"])) + 3
	for cy in saved:
		var sd: PackedFloat32Array = saved[cy][0]
		for i in range(sd.size() - 1, -1, -1):
			if sd[i] > 0.0:
				from_y = maxi(from_y, cy * S + i / (S * S) + 1)
				break
	from_y = mini(from_y, Main.HEIGHT_CHUNKS * S - 2)
	for lz in S:
		for lx in S:
			var a := _top(col, saved, false, lx, lz, from_y)
			var b := _top(col, saved, true, lx, lz, from_y)
			if a.is_empty() or b.is_empty():
				continue
			raw[lx + lz * S] = float(a[0]) - float(b[0])
			if int(a[1]) == int(b[1]) or TOPSOIL.has(int(a[1])):
				natural[lx + lz * S] = 1   # still the ground's own top, not a floor you dug down to or soil you filled
				any = true
	if not any:
		return _store_column(col, chunks, saved, PackedFloat32Array())
	# Smooth it: the middle value of the natural spots nearby, so a few odd spots do not count.
	var shift := PackedFloat32Array()
	shift.resize(S * S)
	var moved := false
	for lz in S:
		for lx in S:
			var vals: Array = []
			var r := REPAIR_RADIUS
			while vals.size() < 5 and r <= S:
				vals.clear()
				for oz in range(maxi(0, lz - r), mini(S, lz + r + 1)):
					for ox in range(maxi(0, lx - r), mini(S, lx + r + 1)):
						if natural[ox + oz * S] == 1:
							vals.append(raw[ox + oz * S])
				r *= 2
			if vals.is_empty():
				continue
			vals.sort()
			var v: float = vals[vals.size() / 2]
			if absf(v) < 0.35:
				v = 0.0
			shift[lx + lz * S] = clampf(v, -16.0, 16.0)
			if v != 0.0:
				moved = true
	return _store_column(col, chunks, saved, shift if moved else PackedFloat32Array())

# Slides each saved chunk of the column by the shift (if any) and stores it in the new form.
func _store_column(col: Vector2i, chunks: Array, saved: Dictionary, shift: PackedFloat32Array) -> bool:
	var S := Chunk.SIZE
	if not shift.is_empty():
		col_shift[col] = shift
	for cp in chunks:
		var e := terrain_store.read_entry(chunk_cache[cp])
		if not valid_chunk_entry(e):
			terrain_load_failed()
			return false
		var chunk := Chunk.new()
		if shift.is_empty():
			chunk.density = saved[cp.y][0]
			chunk.material = saved[cp.y][1]
		else:
			for lz in S:
				for lx in S:
					var sh := shift[lx + lz * S]
					for ly in S:
						var i := lx + lz * S + ly * S * S
						if sh == 0.0:
							chunk.density[i] = (saved[cp.y][0] as PackedFloat32Array)[i]
							chunk.material[i] = (saved[cp.y][1] as PackedByteArray)[i]
							continue
						# The old ground that now belongs at this height: from sh higher (or lower) in the old column.
						var ys := float(cp.y * S + ly) + sh
						var y0 := floori(ys)
						var fr := ys - y0
						var d0 := _stack_at(col, saved, lx, lz, y0)
						var d1 := _stack_at(col, saved, lx, lz, y0 + 1)
						chunk.density[i] = lerpf(d0, d1, fr)
						chunk.material[i] = _mat_at(col, saved, lx, lz, y0 + (1 if fr > 0.5 else 0))
		if e.has("p"):
			chunk.paint = e["p"]
		chunk_cache[cp] = change_of(cp, chunk)
	return not shift.is_empty()

func restore_ant() -> void:
	if not has_save:
		return
	var a: Dictionary = data.get("ant", {})
	if a.is_empty():
		return
	var ant: Ant = m.ant
	ant.global_transform = a["xf"]
	ant.role = int(a.get("role", 0))
	if m.upgrades != null:
		m.upgrades.restore_state(data.get("upgrades", {}))   # your ant's level and XP (upgrades.gd)
		m.upgrades.set_values()   # before health, which depends on the level
	ant.max_health = ant.stat("health")
	ant.health = minf(float(a.get("health", ant.max_health)), ant.max_health)
	var inv: Dictionary = a.get("inv", {})
	for k in inv:
		if ant.inventory.has(k):
			ant.inventory[k] = int(inv[k])
	ant.armor = clampi(int(a.get("armor", 0)), 0, Ant.ARMOR_MAX)
	ant.armor_wear = float(a.get("armor_wear", 0.0))
	ant.umbrella_wear = float(a.get("umbrella_wear", 0.0))
	ant.umbrella_age = float(a.get("umbrella_age", 0.0))
	ant.show_armor()
	ant.soil = float(a.get("soil", 0.0))
	ant.water = float(a.get("water", 0.0))
	ant.energy = float(a.get("energy", ant.energy))
	ant.fullness = float(a.get("fullness", Ant.FULL_MAX))
	ant.acid = float(a.get("acid", ant.acid))
	ant.rocks = int(a.get("rocks", 0))
	ant.acid_bombs = clampi(int(a.get("acid_bombs", 0)), 0, ant.acid_bomb_cap())
	ant.selected_ammo = Ant.Ammo.ACID_BOMB if int(a.get("selected_ammo", Ant.Ammo.ROCK)) == Ant.Ammo.ACID_BOMB else Ant.Ammo.ROCK
	ant.seeds = int(a.get("seeds", 0))
	ant.spawn_point = a.get("spawn", ant.spawn_point)
	ant.apply_role_look()
	if m.upgrades != null:
		m.upgrades.apply_stats()   # anything over the carrying limit is set down beside you
	if m.settling != null:
		m.settling.restore_state(data.get("scars", []))   # holes still waiting to fill in
	if data.has("trail"):
		m.pheromone.restore_state(data["trail"])   # your scent trails and highways

func restore_crafting() -> void:
	if not has_save:
		return
	var c: Dictionary = data.get("craft", {})
	if c.is_empty():
		return
	m.crafting.items = (c["items"] as Dictionary).duplicate()
	var slots: Array = c["slots"]
	for i in mini(slots.size(), m.crafting.slots.size()):
		m.crafting.slots[i] = slots[i]
	m.crafting.fill_free_slots()   # anything an older save left without a slot gets a free one
	m.crafting.refresh_hotbar()

func restore_map() -> void:
	if not has_save:
		return
	var mp: Dictionary = data.get("map", {})
	if mp.is_empty():
		return
	var wm: WorldMap = m.world_map
	var img := Image.new()
	if img.load_png_from_buffer(mp.get("fog", PackedByteArray())) == OK:
		img.convert(Image.FORMAT_RGBA8)
		if img.get_size() == wm.fog_img.get_size():
			wm.fog_img = img
			wm.fog_tex.update(img)
	wm.lakes.clear()
	for l in mp.get("lakes", []):
		if m.terrain.lake_center_at(l["pos"]):
			wm.lakes.append(l)   # lakes charted before the lakes were remade are not on the map any more
	wm.mounds.clear()
	for md in mp.get("mounds", []):
		if m.terrain.mound_center_at(md["pos"]):
			wm.mounds.append(md)   # nor mounds that no longer stand there
	wm.pigments = mp.get("pigments", []).duplicate()

# ---------- Per frame ----------

func _process(delta: float) -> void:
	if m != null and m.ant != null and pending_error != "":
		m.show_message(pending_error)
		pending_error = ""
	if task_id >= 0 and WorkerThreadPool.is_task_completed(task_id):
		finish_write()
	if disabled or m == null or m.ant == null:
		return
	migrate_pending()
	timer += delta
	if timer >= AUTOSAVE_SECONDS:
		timer = 0.0
		save_now(false, false)
	spawn_timer -= delta
	if spawn_timer <= 0.0 and not pending_things.is_empty():
		spawn_timer = SPAWN_CHECK_SECONDS
		spawn_ready_things()

func note_edited(cpos: Vector3i) -> void:
	dirty_chunks[cpos] = true

# Saved structures appear once the ground under them exists, so they never fall into empty space.
func spawn_ready_things() -> void:
	for t in pending_things.duplicate():
		var pos: Vector3 = (t["xf"] as Transform3D).origin
		var col: Vector2i = m.stream.col_of(pos)
		if not m.stream.col_data.has(col):
			continue
		var layer := floori(pos.y / float(Chunk.SIZE))
		if layer - 1 < int(m.stream.col_deep_from.get(col, Main.CY_MIN)) and int(m.stream.col_deep_from.get(col, Main.CY_MIN)) > Main.CY_MIN:
			continue
		pending_things.erase(t)
		if t["kind"] == "piece":
			m.building.spawn_piece(t["type"], t["xf"])
		else:
			var p: Placeable = m.building.spawn_placeable(t["type"], t["xf"])
			p.stock = (t.get("stock", {}) as Dictionary).duplicate()
			p.health = float(t.get("health", p.health))
			p.uses_left = int(t.get("uses", p.uses_left))
			p.defense_uses = int(t.get("duses", p.defense_uses))
			if p.type == "garden_bed":
				p.crop = str(t.get("crop", ""))
				p.growth = float(t.get("growth", 0.0))
				p.farm_water = float(t.get("fwater", 0.0))
				Farm.refresh_visual(p)
			if p.has_method("update_health_label"):
				p.update_health_label()

# ---------- Writing ----------

func capture() -> Dictionary:
	# Copy any chunks changed since the last save into the cache.
	for c in dirty_chunks:
		var chunk := m.world.get_chunk(c)
		if chunk != null:
			chunk_cache[c] = change_of(c, chunk)
	dirty_chunks.clear()

	var things: Array = []
	for p in Registry.of("placeables"):
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			continue
		things.append({
			"kind": "placeable", "type": p.type, "xf": p.global_transform,
			"stock": p.stock.duplicate(), "health": p.health, "uses": p.uses_left, "duses": p.defense_uses,
			"crop": p.crop, "growth": p.growth, "fwater": p.farm_water,
		})
	for p in Registry.of("pieces"):
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			continue
		things.append({"kind": "piece", "type": p.type, "xf": p.global_transform})
	things.append_array(pending_things)

	var dead: Array = []
	for cell in m.terrain.mound_cells:
		var mm: Dictionary = m.terrain.mound_cells[cell]
		if not mm.is_empty() and mm.get("dead", false):
			dead.append(cell)

	var ant: Ant = m.ant
	var wm: WorldMap = m.world_map
	return {
		"version": VERSION,
		"chunks": chunk_cache.duplicate(),
		"things": things,
		"ant": {
			"xf": ant.global_transform, "health": ant.health, "role": ant.role,
			"inv": ant.inventory.duplicate(), "soil": ant.soil, "water": ant.water,
			"armor": ant.armor, "armor_wear": ant.armor_wear, "umbrella_wear": ant.umbrella_wear, "umbrella_age": ant.umbrella_age, "energy": ant.energy, "fullness": ant.fullness, "acid": ant.acid, "rocks": ant.rocks, "acid_bombs": ant.acid_bombs, "selected_ammo": ant.selected_ammo, "spawn": ant.spawn_point, "seeds": ant.seeds,
		},
		"craft": {"items": m.crafting.items.duplicate(), "slots": m.crafting.slots.duplicate()},
		"day_time": m.atmos.day_time,
		"day_count": m.atmos.day_count,
		"bed": m.sleeping.spawn_bed if m.sleeping != null else Vector3.INF,
		"upgrades": m.upgrades.save_state() if m.upgrades != null else {},
		"scars": m.settling.save_state() if m.settling != null else [],
		"progress": {"tier": m.progression.tier, "done": m.progression.done.duplicate(), "colonies": m.progression.colonies_destroyed, "great": m.progression.great_destroyed, "relics_taken": m.content.relics_taken.keys(), "guardians_beaten": m.content.guardians_beaten.keys(), "vine_resin_taken": SwampVines.resin_taken.keys(), "farm_harvests": m.progression.farm_harvests, "fungus_harvests": m.progression.fungus_harvests},
		"journal": m.journal.save_data(),
		"rival": m.rival.save_state(),
		"dominion": m.dominion.save_state(),
		"ant_colonies": m.ant_colonies.save_state(),
		"dead_mounds": dead,
		"live_colonies": m.pop.live_colony_state(),
		"raids": m.raids.save_state(),
		"travel_encounters": m.travel.encounters.save_state() if m.travel != null else {},
		"trail": m.pheromone.save_state(),
		"sculpt": m.mould.save_state() if m.mould != null else {},
		"signs": m.paint.save_state() if m.paint != null else {},
		"cover": m.cover.save_state(),
		"planting": m.planting.save_state(),
		"map": {"fog": wm.fog_img.save_png_to_buffer(), "lakes": wm.lakes.duplicate(true), "mounds": wm.mounds.duplicate(true), "pigments": wm.pigments.duplicate(true)},
	}

# Collecting the data is quick. Compressing and writing it happens on another thread, so there is no hitch.
func save_now(announce: bool = true, wait: bool = false) -> void:
	if disabled or m == null or m.ant == null or m.crafting == null:
		return
	if task_id >= 0:
		if not WorkerThreadPool.is_task_completed(task_id):
			if not wait:
				return
		finish_write()
	var d := capture()
	if wait:
		write_result = write_file(d)
		report_write(announce)
	else:
		announce_pending = announce
		task_id = WorkerThreadPool.add_task(write_async.bind(d))

func finish_write() -> void:
	WorkerThreadPool.wait_for_task_completion(task_id)
	task_id = -1
	report_write(announce_pending)
	announce_pending = false

func report_write(announce: bool) -> void:
	if write_result != OK:
		m.show_message("Saving failed. Your previous save was kept; check available disk space.")
	elif announce:
		m.show_message("Game saved.")

func write_async(d: Dictionary) -> void:
	write_result = write_file(d)

func write_file(d: Dictionary) -> Error:
	var references := {}
	for cp in d.get("chunks", {}):
		var reference := terrain_store.write_entry(d["chunks"][cp])
		if reference.is_empty():
			return ERR_CANT_CREATE
		references[cp] = reference
	d = d.duplicate()
	d["chunks"] = references
	var raw := var_to_bytes(d)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var temporary := save_path + ".tmp"
	var f := FileAccess.open(temporary, FileAccess.WRITE)
	if f == null:
		var error := FileAccess.get_open_error()
		push_error("Could not write the save file: " + error_string(error))
		return error
	f.store_64(raw.size())
	f.store_buffer(packed)
	f.flush()
	var error := f.get_error()
	f.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary, save_path)
	if error != OK:
		push_error("Could not replace the save file: " + error_string(error))
	return error

func new_world() -> void:
	disabled = true
	if task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(task_id)
		task_id = -1
	if FileAccess.file_exists(save_path):
		var error := DirAccess.remove_absolute(save_path)
		if error != OK:
			disabled = terrain_failed
			m.show_message("Could not delete the save: " + error_string(error))
			return
	var error := terrain_store.clear()
	if error != OK:
		push_warning("Some old terrain files could not be deleted: " + error_string(error))
	get_tree().reload_current_scene()
