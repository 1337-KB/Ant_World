class_name Streaming
extends RefCounted

# The world is much bigger than what exists at once. This is the part that keeps the right bit of it
# alive around the ant: generating terrain data in 16 x 16 columns near you, drawing a smaller ring
# of columns, building each chunk's mesh on worker threads, switching on collision only for ground
# you can touch, building scenery regions (grass, trees, rocks) as you near them, and forgetting
# far-away ground. Edited columns are paged to disk, so dug ground is still dug when you return.
# main.gd calls stream_world(), process_remesh_queue() and preload_world(); everything that changes
# the ground calls mark_edited() and queue_remesh().

var mesh_radius := Main.MESH_RADIUS   # columns of detailed ground drawn around you: Draw distance in the Esc menu (settings.gd)
var m: Main

var chunk_nodes := {}
var col_data := {}       # Vector2i column -> true once all its chunks are generated
var col_meshed := {}     # Vector2i column -> true while it is drawn
var data_wanted: Array = []
var stream_timer := 0.0
var region_nodes := {}   # Vector2i -> Node3D holding that square's grass, rocks and trees
var obstacles_by_region := {}   # region -> trees and boulders inside it
var region_queue: Array = []
var region_state := {}         # region key -> last shown/active/decor flags set on its node (so unchanged ones are skipped)
var region_done := {}
var region_ready := {}    # regions whose ground is completely drawn, so their grass and trees may show
var edited_cols := {}     # resident columns you have dug or filled; persist before evicting
var decor_sets := []
var remesh_queue: Array[Vector3i] = []   # chunks waiting to be rebuilt
var remesh_set := {}                    # the same chunks, for a quick 'is it already waiting' check
var remesh_focus := Vector3.ZERO        # the chunks nearest this point are rebuilt first
# Which scenery squares around you already show their real trees, for the stand-in trees (far_terrain.gd): one texel a
# square, MASK x MASK squares, moved along with you. Where a square is still loading its stand-ins stay up.
const MASK := 64
# Real trees, bushes, logs and rocks fade in over this long when they first show, while the stand-in trees over the
# same square fade out over the same time, so one hands over to the other instead of popping.
const APPEAR_MS := 1200.0
var fading: Array = []        # [GeometryInstance3D, start msec, uses the shader's dither (else its transparency)]
var ready_since := {}         # square -> msec when its real trees were ready (for the stand-ins' fade-out)
var mask_fading := false      # some square is still part way through the hand-over
var appear_shaders := {}      # Shader -> whether it has the `appear` dither (visuals/appear.gdshaderinc)
var ready_img: Image
var ready_tex: ImageTexture
var mask_corner := Vector2i(1 << 20, 1 << 20)   # the square at the mask's first texel
var col_surface := {}   # drawn column -> the lowest layer its ground surface reaches (layers below are deep underground)
var focus_until := 0    # msec: until then an edit's chunks (remesh_focus) go first, instead of the land you are heading into
var movement_wait_reason := ""
var fall_recoveries := 0

func setup(main: Main) -> void:
	m = main
	m.world.pending_below = col_deep_from   # deep ground not made yet counts as solid (world.gd is_pending)

# ---------- Terrain ----------

func generate_terrain() -> void:
	m.terrain.generate_river()
	# Pools and pockets are made per square as the ant gets near, and the terrain itself is
	# generated the same way. See the streaming section.

# The lowest chunk layer a column gets generated down to before you are near it.
var col_deep_from := {}   # column -> its lowest generated layer (CY_MIN once the deep ground is done too)
var deep_wanted: Array = []
# Retain the immutable surface samples only until the deep layers are built
# or the column is evicted. Saved edits are still applied per chunk.
var shallow_samples := {}

# The deep ground of a column was just generated, so the chunks that touch it are drawn again to include it. A chunk's
# mesh reads one layer above and below itself, so only layers down here and the old bottom layer can change; the
# surface layers above stay as they are. (Re-meshing every layer of nine columns kept the mesh queue hundreds long
# while you walked.)
func finish_deep(col: Vector2i) -> void:
	shallow_samples.erase(col)
	var top := int(col_deep_from.get(col, Main.HEIGHT_CHUNKS - 1))   # the lowest layer it had before
	col_deep_from[col] = Main.CY_MIN
	m.content.spawn_cave_contents(col)
	var list: Array = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var n := col + Vector2i(dx, dz)
			if col_meshed.has(n):
				for cy in range(Main.CY_MIN, mini(top + 1, Main.HEIGHT_CHUNKS)):
					if m.world.chunks.has(Vector3i(n.x, cy, n.y)):
						list.append(Vector3i(n.x, cy, n.y))
	if not list.is_empty():
		queue_remesh(list, remesh_focus, false)

# ---------- World streaming ----------
# The world is much bigger than what is built at once. Terrain data is generated in
# 16 x 16 columns near the ant, a smaller ring of columns is drawn, and columns left far
# behind are un-drawn. Distant edits are restored from disk when you return.

func col_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / Chunk.SIZE), floori(pos.z / Chunk.SIZE))

func col_in_world(c: Vector2i) -> bool:
	var m := int(Main.HALF / float(Chunk.SIZE))
	return c.x >= -m and c.x < m and c.y >= -m and c.y < m

func region_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / Main.REGION_SIZE), floori(z / Main.REGION_SIZE))

func region_rect(key: Vector2i) -> Rect2:
	return Rect2(Vector2(key) * Main.REGION_SIZE, Vector2(Main.REGION_SIZE, Main.REGION_SIZE))

func region_node(key: Vector2i) -> Node3D:
	if not region_nodes.has(key):
		var n := Node3D.new()
		m.add_child(n)
		region_nodes[key] = n
	return region_nodes[key]

# Columns within a radius of a center column, nearest first. The nearest-first order of the offsets
# never changes, so it is worked out once per radius and reused (sorting thousands of columns every
# few tenths of a second was a stutter of its own).
var offsets_cache := {}

func offsets_for(radius: float) -> Array:
	if not offsets_cache.has(radius):
		var list := []
		var r := ceili(radius)
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if Vector2(dx, dz).length() <= radius:
					list.append(Vector2i(dx, dz))
		list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return Vector2(a).length_squared() < Vector2(b).length_squared())
		offsets_cache[radius] = list
	return offsets_cache[radius]

func columns_around(center: Vector2i, radius: float) -> Array:
	var out := []
	for o in offsets_for(radius):
		var c: Vector2i = center + (o as Vector2i)
		if col_in_world(c):
			out.append(c)
	return out

# True if this column and all its neighbors have terrain data, so it can be drawn correctly.
func neighbors_have_data(c: Vector2i) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var n := c + Vector2i(dx, dz)
			if col_in_world(n) and not col_data.has(n):
				return false
	return true

# True once the ground at this spot is drawn and solid.
func ground_ready(pos: Vector3) -> bool:
	if m.save.terrain_failed:
		return false
	var c := col_of(pos)
	if not col_in_world(c):
		return true
	if not col_meshed.has(c):
		return false
	# Only the ground at your own height matters. Deep layers being redrawn far below you must not freeze you.
	var my_layer := floori(pos.y / Chunk.SIZE)
	for k in range(-1, 2):
		var layer := Vector3i(c.x, my_layer + k, c.y)
		if remesh_set.has(layer) or mesh_inflight.has(layer):
			return false
	ensure_solid(c)
	return true

func on_column_data(col: Vector2i) -> void:
	col_data[col] = true
	try_queue_region(Vector2i(floori(col.x / 2.0), floori(col.y / 2.0)))

# A region (2 x 2 columns) gets its trees, grass and creatures once all its ground exists.
func try_queue_region(key: Vector2i) -> void:
	if region_done.has(key):
		return
	for dx in 2:
		for dz in 2:
			var c := Vector2i(key.x * 2 + dx, key.y * 2 + dz)
			if col_in_world(c) and not col_data.has(c):
				return
	region_done[key] = true
	region_queue.append(key)

# The waiting region to build next: the nearest to the ant, and ahead of it first while it walks, so the land you are
# heading into fills in before the land beside and behind you. Regions left out past the terrain data are dropped (and
# asked for again if you come back), so walking never leaves a backlog of land behind you. Null when none wait.
func next_region() -> Variant:
	var here := Vector2.ZERO
	var heading := Vector2.ZERO
	if m.ant != null:
		here = Vector2(m.ant.global_position.x, m.ant.global_position.z)
		var v := Vector2(m.ant.velocity.x, m.ant.velocity.z)
		if v.length() > 1.0:
			heading = v.normalized()
		here += lead()
	var keep := float(mesh_radius + Main.DATA_RADIUS - Main.MESH_RADIUS + 2) * Chunk.SIZE
	var best := -1
	var best_score := INF
	var i := 0
	while i < region_queue.size():
		var key: Vector2i = region_queue[i]
		var off := (Vector2(key) + Vector2(0.5, 0.5)) * Main.REGION_SIZE - here
		if off.length() > keep:
			region_queue.remove_at(i)
			region_done.erase(key)
			continue
		var score := off.length() - 0.6 * off.dot(heading)
		if score < best_score:
			best_score = score
			best = i
		i += 1
	if best < 0:
		return null
	var next: Vector2i = region_queue[best]
	region_queue.remove_at(best)
	return next

func mark_edited(chunks: Array) -> void:
	for c in chunks:
		m.terrain.solid_chunks.erase(c)
		edited_cols[Vector2i(c.x, c.z)] = true
		m.save.note_edited(c)
	m.hill_grass.invalidate(chunks)

# Terrain data is generated a whole column at a time. The main thread does the quick preparation (the column's heights
# and the pockets and mounds that touch each chunk) and commits the finished chunks; the heavy voxel loop runs on worker
# threads (Terrain.compute_chunk). Nothing shared is touched by the workers, they only return new chunks.
const MAX_GEN_JOBS_MIN := 2
# One worker per spare processor thread, up to 12 (a 16-thread laptop chip had 10 of them sitting idle at the old cap of 6).
var max_gen_jobs := clampi(OS.get_processor_count() - 2, MAX_GEN_JOBS_MIN, 12)
# Generation and meshing share the same pool. Leave room for rendering and
# physics during play, but keep both queues at full speed while loading.
var play_jobs_per_queue := clampi(OS.get_processor_count() / 4, 1, 4)
var worker_tasks: Array[int] = []

func collect_workers(shutdown := false) -> void:
	for i in range(worker_tasks.size() - 1, -1, -1):
		var task := worker_tasks[i]
		if shutdown or WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			worker_tasks.remove_at(i)

var gen_mutex := Mutex.new()
var gen_done: Array = []       # finished columns, as {"job", "results"}
var gen_inflight := {}         # Vector3i(col.x, col.y, 0 shallow / 1 deep) -> true while a worker has it

func gen_worker(job: Dictionary) -> void:
	var results: Array = []
	for layer in job["layers"]:
		results.append([layer[0], m.terrain.compute_chunk(layer[1], job["cache"])])
	job["results"] = results
	gen_mutex.lock()
	gen_done.append(job)
	gen_mutex.unlock()

# Stage one, on a worker: the column's ground heights and surface kinds (256 spots, a lot of noise).
func gen_cache_worker(job: Dictionary) -> void:
	job["cache"] = m.terrain.gen_column_cache(job["col"])
	gen_mutex.lock()
	gen_done.append(job)
	gen_mutex.unlock()

# Makes a column's deep ground right now, waiting for it (digging calls this when you are about to dig into
# deep ground that has not been made yet, so there is never a hole or a gap to fall through). It usually
# takes a few hundredths of a second, and only happens when you dig down faster than it is made anyway.
func make_deep_now(col: Vector2i) -> void:
	if not col_data.has(col) or int(col_deep_from.get(col, Main.CY_MIN)) <= Main.CY_MIN:
		return
	deep_wanted.erase(col)
	deep_wanted.push_front(col)
	var until := Time.get_ticks_msec() + 3000
	while not m.save.terrain_failed and int(col_deep_from.get(col, Main.CY_MIN)) > Main.CY_MIN and Time.get_ticks_msec() < until:
		gen_step(1.0e9)
		if int(col_deep_from.get(col, Main.CY_MIN)) > Main.CY_MIN:
			OS.delay_msec(1)
	if not deep_wanted.is_empty() and deep_wanted[0] == col:
		deep_wanted.pop_front()

func gen_busy() -> bool:
	return not m.save.terrain_failed and (not gen_inflight.is_empty() or not data_wanted.is_empty() or not deep_wanted.is_empty())

# Stage two, on the main thread: with the heights known, works out which layers the column has and prepares each one,
# then hands the column's voxel work to a worker.
func gen_start_layers(job: Dictionary) -> void:
	var found: Vector2i = job["col"]
	var cache: Dictionary = job["cache"]
	var from_cy: int
	var to_cy: int
	if job["deep"]:
		if not col_deep_from.has(found) or not col_data.has(found):
			gen_inflight.erase(Vector3i(found.x, found.y, 1))   # the column was forgotten (you went far away) while its job ran
			return
		from_cy = Main.CY_MIN
		to_cy = int(col_deep_from[found])
	else:
		from_cy = m.terrain.shallow_layer(found, cache)
		col_deep_from[found] = from_cy
		if from_cy > Main.CY_MIN:
			shallow_samples[found] = cache
		to_cy = Main.HEIGHT_CHUNKS
	var layers: Array = []
	for cy in range(from_cy, to_cy):
		var cpos := Vector3i(found.x, cy, found.y)
		if m.save.apply_saved_chunk(cpos):   # your dug version of it, if you changed it
			continue
		if m.save.terrain_failed:
			gen_inflight.erase(Vector3i(found.x, found.y, 1 if job["deep"] else 0))
			return
		var prep := m.terrain.prepare_chunk(cpos, cache)
		if not prep.is_empty():
			layers.append([cpos, prep])
	job["layers"] = layers
	job["stage"] = 1
	worker_tasks.append(WorkerThreadPool.add_task(gen_worker.bind(job)))

# Picks up finished work, then starts workers on the next columns, within a time budget for the main-thread parts.
func gen_step(budget_ms: float) -> void:
	collect_workers()
	if m.save.terrain_failed:
		return
	var start := Time.get_ticks_usec()
	gen_mutex.lock()
	var done := gen_done
	gen_done = []
	gen_mutex.unlock()
	var used := 0
	for job in done:
		if used > 0 and (Time.get_ticks_usec() - start) / 1000.0 > budget_ms:
			break
		used += 1
		var col: Vector2i = job["col"]
		if int(job["stage"]) == 0:
			gen_start_layers(job)
			if m.save.terrain_failed:
				return
			continue
		gen_inflight.erase(Vector3i(col.x, col.y, 1 if job["deep"] else 0))
		if job["deep"] and not col_data.has(col):
			continue   # forgotten while it was being built: drop it, it is built again if you come back
		for r in job["results"]:
			m.terrain.commit_chunk(r[0], r[1])
		if job["deep"]:
			finish_deep(col)
		else:
			on_column_data(col)
	if used < done.size():
		gen_mutex.lock()
		gen_done = done.slice(used) + gen_done
		gen_mutex.unlock()
	if (Time.get_ticks_usec() - start) / 1000.0 > budget_ms:
		return
	var limit := max_gen_jobs if m.loading else mini(max_gen_jobs, play_jobs_per_queue)
	while gen_inflight.size() < limit:
		var found = null
		var deep := false
		while not deep_wanted.is_empty():   # ground right around you comes first
			var dc: Vector2i = deep_wanted.pop_front()
			if col_data.has(dc) and int(col_deep_from.get(dc, Main.CY_MIN)) > Main.CY_MIN and not gen_inflight.has(Vector3i(dc.x, dc.y, 1)):
				found = dc
				deep = true
				break
		if found == null:
			while not data_wanted.is_empty():
				var c: Vector2i = data_wanted.pop_front()
				if not col_data.has(c) and not gen_inflight.has(Vector3i(c.x, c.y, 0)):
					found = c
					break
		if found == null:
			return
		m.terrain.ready_pools(found)
		var job := {"col": found, "deep": deep, "stage": 0}
		gen_inflight[Vector3i(found.x, found.y, 1 if deep else 0)] = true
		if deep and shallow_samples.has(found):
			job["cache"] = shallow_samples[found]
			gen_start_layers(job)
			if m.save.terrain_failed:
				return
		else:
			worker_tasks.append(WorkerThreadPool.add_task(gen_cache_worker.bind(job)))
		if (Time.get_ticks_usec() - start) / 1000.0 > budget_ms:
			return

# Runs generation to the end, waiting for the workers. Only used while the game is opening.
func gen_sync() -> void:
	while true:
		gen_step(1.0e9)
		if not gen_busy():
			return
		OS.delay_msec(2)

# Rank by distance to the entire sprint path, including the one-column
# border that each mesh needs. Don't skip the ground directly underfoot.
func order_surface(cc: Vector2i, travel: Vector2) -> void:
	if travel.length_squared() <= 1.0 or data_wanted.size() < 2:
		return
	var path := (travel * (5.0 / Chunk.SIZE)).limit_length(5.0)
	var direction := travel.normalized()
	var buckets := {}
	for c: Vector2i in data_wanted:
		var offset := Vector2(c - cc)
		var nearest := path * clampf(offset.dot(path) / path.length_squared(), 0.0, 1.0)
		var score := offset.distance_to(nearest) + 0.20 * offset.length() + 0.25 * maxf(0.0, -offset.dot(direction))
		var rank := -1 if offset.length_squared() <= 2.0 else int(score * 4.0)
		if not buckets.has(rank):
			buckets[rank] = []
		buckets[rank].append(c)
	var ranks := buckets.keys()
	ranks.sort()
	data_wanted.clear()
	for rank in ranks:
		data_wanted.append_array(buckets[rank])

# Decides what to generate, draw and un-draw for an ant standing at this spot.
func stream_update(center: Vector3, data_r: float, mesh_r: float) -> void:
	var cc := col_of(center)

	data_wanted = []
	var columns := columns_around(cc, data_r)
	for c in columns:
		if not col_data.has(c):
			data_wanted.append(c)
	# While you are moving, the ground ahead of you is generated before the ground beside and behind you.
	var travel := Vector2(m.ant.velocity.x, m.ant.velocity.z) if m.ant != null else Vector2.ZERO
	order_surface(cc, travel)
	# Surface layers already include at least 24 units of soil. Delay the
	# outer cave ring while running above it. Digging can still force any
	# column via make_deep_now, and underground travel keeps the full ring.
	var deep_radius := Main.DEEP_COLS
	if not m.loading and travel.length_squared() > 16.0 and center.y >= m.terrain.ground_height(center.x, center.z) - 4.0:
		deep_radius = 2.5
	deep_wanted = []
	for c in columns_around(cc, deep_radius):
		if col_data.has(c) and int(col_deep_from.get(c, Main.CY_MIN)) > Main.CY_MIN:
			deep_wanted.append(c)

	# Resident columns can outlive their scenery, so their regions need asking for again.
	for c in columns:
		if col_data.has(c):
			try_queue_region(Vector2i(floori(c.x / 2.0), floori(c.y / 2.0)))

	var added := false
	for c in columns_around(cc, mesh_r):
		if col_meshed.has(c):
			if hidden_cols.has(c):
				show_col(c, true)   # drawn before and only hidden: back at once, nothing to rebuild
			continue
		if not neighbors_have_data(c):
			continue
		col_meshed[c] = true
		col_surface[c] = surface_layer(c)
		for cy in range(Main.CY_MIN, Main.HEIGHT_CHUNKS):
			var cp := Vector3i(c.x, cy, c.y)
			if m.world.chunks.has(cp) and not remesh_set.has(cp):
				remesh_set[cp] = true
				guarded.erase(cp)
				remesh_queue.append(cp)
				added = true
	if added:   # new ground to draw: put the whole line back in order around where you are now and where you are heading
		order_remesh_queue(center)

	# Columns just past the drawn area are hidden, not freed (MESH_KEEP), so turning back shows them at once. Farther
	# ones are un-drawn; their data stays.
	for c in col_meshed.keys():
		var dist := Vector2(c - cc).length()
		if dist > mesh_r + 1.5 and dist <= mesh_r + 1.5 + MESH_KEEP:
			if not hidden_cols.has(c):
				show_col(c, false)
			continue
		if dist > mesh_r + 1.5:
			col_meshed.erase(c)
			hidden_cols.erase(c)
			col_surface.erase(c)
			for cy in range(Main.CY_MIN, Main.HEIGHT_CHUNKS):
				var cpos := Vector3i(c.x, cy, c.y)
				if chunk_nodes.has(cpos):
					chunk_nodes[cpos].queue_free()
					chunk_nodes.erase(cpos)
				remesh_queue.erase(cpos)
				remesh_set.erase(cpos)

	update_collision(cc)

	# Grass, rocks, trees and creatures are shown over ground that is drawn, and run only fairly close to you.
	for key in region_nodes:
		var rn: Node3D = region_nodes[key]
		var shown := region_ground_built(key)
		var active := false
		var decor := false
		for dx in 2:
			for dz in 2:
				var rc := Vector2i(key.x * 2 + dx, key.y * 2 + dz)
				var rd := Vector2(rc - cc).length()
				if rd <= Main.ACTIVE_COLS:
					active = true
				if rd <= Main.GRASS_COLS:
					decor = true
		# Only touch the nodes when something changed: walking through hundreds of regions every update caused
		# a hitch several times a second.
		var state := (1 if shown else 0) | (2 if active else 0) | (4 if decor else 0) | (rn.get_child_count() << 3)   # new grass or trees count as a change
		if int(region_state.get(key, -1)) == state:
			continue
		region_state[key] = state
		if shown:
			fade_in_new(rn)
		rn.visible = shown
		for ch in rn.get_children():
			if ch is MultiMeshInstance3D:
				ch.visible = decor
		rn.process_mode = Node.PROCESS_MODE_INHERIT if (shown and active) else Node.PROCESS_MODE_DISABLED

	evict_far(center, cc)
	update_ready_mask(center)

	m.water.stream(center)

# Starts the fade-in of everything new in a square that is showing: each child not yet faded (trees, bushes, logs,
# rocks; not the animals, which come and go on their own). Things that draw with the `appear` dither use it; the rest
# fade through their transparency.
func fade_in_new(rn: Node3D) -> void:
	var now := Time.get_ticks_msec()
	var kids := rn.get_children()
	var from: int = rn.get_meta("appeared_upto", 0)
	if from > kids.size():
		from = 0   # something left the square since: look over it all again (the faded ones are marked)
	if from >= kids.size():
		return
	rn.set_meta("appeared_upto", kids.size())
	for k in range(from, kids.size()):
		var ch: Node = kids[k]
		if ch.has_meta("appeared") or ch is CharacterBody3D or ch is Creature:
			continue
		ch.set_meta("appeared", true)
		var stack: Array[Node] = [ch]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			stack.append_array(n.get_children())
			var g := n as GeometryInstance3D
			if g == null or not g.visible:
				continue
			var dither := uses_appear(g)
			if dither:
				g.set_instance_shader_parameter("appear", 0.0)
			elif g.transparency == 0.0:
				g.transparency = 1.0
			else:
				continue   # something that sets its own see-through look: leave it be
			fading.append([g, now, dither])

func uses_appear(g: GeometryInstance3D) -> bool:
	var mat := g.material_override as ShaderMaterial
	if mat == null or mat.shader == null:
		return false
	if not appear_shaders.has(mat.shader):
		appear_shaders[mat.shader] = mat.shader.code.contains("appear.gdshaderinc")
	return appear_shaders[mat.shader]

# Ends every fade at once (used when the game opens: what was built behind the loading screen is just there).
func finish_fades() -> void:
	for f: Array in fading:
		if is_instance_valid(f[0]):
			if f[2]:
				(f[0] as GeometryInstance3D).set_instance_shader_parameter("appear", 1.0)
			else:
				(f[0] as GeometryInstance3D).transparency = 0.0
	fading.clear()
	for key in ready_since:
		ready_since[key] = -100000
	if m.ant != null:
		update_ready_mask(m.ant.global_position)

# Moves every fade-in along, and the stand-ins' fade-out with it.
func step_fades() -> void:
	if not fading.is_empty():
		var now := Time.get_ticks_msec()
		var i := 0
		while i < fading.size():
			var f: Array = fading[i]
			var g = f[0]
			if not is_instance_valid(g):
				fading.remove_at(i)
				continue
			var v := smoothstep(0.0, 1.0, float(now - int(f[1])) / APPEAR_MS)
			if f[2]:
				(g as GeometryInstance3D).set_instance_shader_parameter("appear", v)
			else:
				(g as GeometryInstance3D).transparency = 1.0 - v
			if v >= 1.0:
				fading.remove_at(i)
				continue
			i += 1
	if mask_fading and m.ant != null:
		update_ready_mask(m.ant.global_position)

# Marks every square whose real trees are built and showing; the rest are loading (or too far to have real trees).
func update_ready_mask(center: Vector3) -> void:
	if ready_img == null:
		ready_img = Image.create(MASK, MASK, false, Image.FORMAT_R8)
		ready_tex = ImageTexture.create_from_image(ready_img)
		for ft: FarTerrain in [m.mid_terrain, m.far_terrain]:
			if ft != null and ft.tree_mat != null:
				ft.tree_mat.set_shader_parameter("ready_mask", ready_tex)
				ft.tree_mat.set_shader_parameter("mask_span", float(MASK) * Main.REGION_SIZE)
				ft.tree_mat.set_shader_parameter("use_mask", true)
	var here := region_key(center.x, center.z)
	if (here - (mask_corner + Vector2i(MASK / 2, MASK / 2))).length() > MASK / 6:
		mask_corner = here - Vector2i(MASK / 2, MASK / 2)
		for ft: FarTerrain in [m.mid_terrain, m.far_terrain]:
			if ft != null and ft.tree_mat != null:
				ft.tree_mat.set_shader_parameter("mask_origin", Vector2(mask_corner) * Main.REGION_SIZE)
	ready_img.fill(Color.BLACK)
	var now := Time.get_ticks_msec()
	mask_fading = false
	var queued := {}
	for k in region_queue:
		queued[k] = true
	var building: Vector2i = m.content.region_job.get("key", Vector2i(1 << 29, 1 << 29))
	for key: Vector2i in region_nodes:
		var t := key - mask_corner
		if t.x < 0 or t.y < 0 or t.x >= MASK or t.y >= MASK:
			continue
		var rn: Node3D = region_nodes[key]
		if rn.visible and key != building and not queued.has(key) and region_done.has(key):
			if not ready_since.has(key):
				ready_since[key] = now
			var v := clampf(float(now - int(ready_since[key])) / APPEAR_MS, 0.0, 1.0)
			if v < 1.0:
				mask_fading = true
			ready_img.set_pixel(t.x, t.y, Color(v, v, v))
		else:
			ready_since.erase(key)
	ready_tex.update(ready_img)

# A region's grass, trees and rocks only show once all its ground is drawn, so nothing hangs in the
# air over ground that has not appeared yet. Once ready it stays ready until the ground is un-drawn.
func region_ground_built(key: Vector2i) -> bool:
	var ready: bool = region_ready.get(key, false)
	for dx in 2:
		for dz in 2:
			var rc := Vector2i(key.x * 2 + dx, key.y * 2 + dz)
			if not col_in_world(rc):
				continue
			if not col_meshed.has(rc) or hidden_cols.has(rc):   # (a hidden column's scenery hides too: the stand-ins show)
				region_ready.erase(key)
				return false
			if ready:
				continue
			# Only the ground you can see matters: trees need not wait for the deep layers far underground.
			for cy in range(int(col_surface.get(rc, Main.CY_MIN)), Main.HEIGHT_CHUNKS):
				var cp := Vector3i(rc.x, cy, rc.y)
				if remesh_set.has(cp) or mesh_inflight.has(cp):
					return false
	region_ready[key] = true
	return true

# ---------- Forgetting what is far behind ----------
# Without this, memory would grow with every step. Far terrain, scenery and water drawings are
# thrown away and rebuilt identically if you come back. Ground you dug is never forgotten.

func evict_far(center: Vector3, cc: Vector2i) -> void:
	var done := 0
	var start := Time.get_ticks_usec()
	for c in col_data.keys():
		if (Time.get_ticks_usec() - start) / 1000.0 >= 2.0:
			break
		if Vector2(c - cc).length() <= Main.EVICT_COLS or col_meshed.has(c) \
				or gen_inflight.has(Vector3i(c.x, c.y, 0)) or gen_inflight.has(Vector3i(c.x, c.y, 1)):
			continue
		if edited_cols.has(c) and m.save.page_column(c) != OK:
			continue
		col_data.erase(c)
		shallow_samples.erase(c)
		col_deep_from.erase(c)
		edited_cols.erase(c)
		m.save.col_caches.erase(c)
		for cy in range(Main.CY_MIN, Main.HEIGHT_CHUNKS):
			var cp := Vector3i(c.x, cy, c.y)
			m.world.chunks.erase(cp)
			m.terrain.solid_chunks.erase(cp)
			m.save.base.erase(cp)
		done += 1
		if done >= 8:
			break

	var far := (Main.EVICT_COLS + 1.0) * Chunk.SIZE
	var here := Vector2(center.x, center.z)
	evict_list.clear()
	for key in region_nodes.keys():
		var mid := (Vector2(key) + Vector2(0.5, 0.5)) * Main.REGION_SIZE
		if mid.distance_to(here) > far:
			evict_list.append(key)

	m.water.forget_far(here, far)

# Frees one region left far behind each frame (evict_far lists them every stream update). A region holds hundreds of
# nodes (trees, grass, creatures and their dens), and freeing several in one frame was a hitch while you walked.
var evict_list: Array = []

func evict_step() -> void:
	var far := (Main.EVICT_COLS + 1.0) * Chunk.SIZE
	while not evict_list.is_empty():
		var key: Vector2i = evict_list.pop_back()
		if not region_nodes.has(key):
			continue
		if m.ant != null:
			var mid := (Vector2(key) + Vector2(0.5, 0.5)) * Main.REGION_SIZE
			if mid.distance_to(Vector2(m.ant.global_position.x, m.ant.global_position.z)) <= far:
				continue   # you came back (a teleport) since it was listed
		region_nodes[key].queue_free()
		region_nodes.erase(key)
		region_state.erase(key)
		region_done.erase(key)
		region_ready.erase(key)
		obstacles_by_region.erase(key)
		var kept := []
		for d in decor_sets:
			var rect: Rect2 = d["rect"]
			if region_key(rect.position.x + 1.0, rect.position.y + 1.0) != key:
				kept.append(d)
		decor_sets = kept
		return

# What the ant's biome does to it, and a message on crossing into a new one.
# Blocking load of the area around the start, so the game opens on solid ground.
func preload_world(center: Vector3) -> void:
	stream_update(center, 7.0, 5.0)
	gen_sync()
	stream_update(center, 7.0, 5.0)
	gen_sync()   # the deep ground around the start, so nothing is left to build once the game opens
	stream_update(center, 7.0, 5.0)
	m.content.region_step(1.0e9)
	while not remesh_queue.is_empty():
		var first: Vector3i = remesh_queue.pop_front()
		remesh_set.erase(first)
		build_chunk_node(first)

# preload_world, a little at a time, for the loading screen: it hands back to the engine every few tenths of a second
# (so the screen is drawn) and tells `report` how far it has got, 0 to 1. The ground it builds is the same.
const LOAD_SLICE_MS := 120
func preload_world_staged(center: Vector3, report: Callable) -> void:
	var tree := m.get_tree()
	var t := Time.get_ticks_msec()
	for pass_i in 2:
		stream_update(center, 7.0, 5.0)
		var total := maxi(data_wanted.size() + gen_inflight.size(), 1)
		while gen_busy():
			gen_step(1.0e9)
			OS.delay_msec(2)
			if Time.get_ticks_msec() - t > LOAD_SLICE_MS:
				var left := data_wanted.size() + gen_inflight.size()
				report.call(0.45 * (float(pass_i) + 1.0 - float(left) / float(total)) / 2.0)
				await tree.process_frame
				t = Time.get_ticks_msec()
	stream_update(center, 7.0, 5.0)
	var regions := maxi(region_queue.size(), 1)
	while not region_queue.is_empty() or not m.content.region_job.is_empty():
		m.content.region_step(float(LOAD_SLICE_MS))
		report.call(0.45 + 0.35 * (1.0 - float(region_queue.size()) / float(regions)))
		await tree.process_frame
	var chunks := maxi(remesh_queue.size(), 1)
	t = Time.get_ticks_msec()
	while not remesh_queue.is_empty():
		var first: Vector3i = remesh_queue.pop_front()
		remesh_set.erase(first)
		build_chunk_node(first)
		if Time.get_ticks_msec() - t > LOAD_SLICE_MS:
			report.call(0.8 + 0.2 * (1.0 - float(remesh_queue.size()) / float(chunks)))
			await tree.process_frame
			t = Time.get_ticks_msec()
	report.call(1.0)

func stream_world(delta: float) -> void:
	if m.save.terrain_failed:
		m.ant.velocity = Vector3.ZERO
		m.ant.set_physics_process(false)
		return
	# The ant waits while the ground under it is still being built.
	# While the loading screen is up (main.gd settle_world) you are held still behind it.
	var grounded := ground_ready(m.ant.global_position) and not m.loading
	if not grounded:
		movement_wait_reason = "terrain underfoot" if not m.loading else "loading"
	elif not m.ant.is_physics_processing():
		movement_wait_reason = ""
	if not grounded and m.ant.is_physics_processing():
		m.ant.velocity = Vector3.ZERO
	m.ant.set_physics_process(grounded)

	# Invisible walls at the edge of the world.
	var lim := float(Main.HALF) - 1.5
	var ap := m.ant.global_position
	if absf(ap.x) > lim or absf(ap.z) > lim:
		m.ant.global_position = Vector3(clampf(ap.x, -lim, lim), ap.y, clampf(ap.z, -lim, lim))

	# Building the world shares the frame with everything else. When frames are already slow it takes
	# less time, so the game stays playable and the ground fills in a little later; standing still it
	# takes more, so the ground catches up quickly.
	var frame_ms := delta * 1000.0
	var share := clampf(remap(frame_ms, 17.0, 40.0, 1.0, 0.35), 0.35, 1.0)
	if m.ant.velocity.length() < 1.0 and frame_ms < 25.0:
		share = 2.0   # standing still with frames to spare: catch up faster (on a slow computer it would only slow the game)
	if m.loading:
		share = 6.0   # behind the loading screen: nothing to keep smooth, so build as fast as it can
	guard_ant()
	step_fades()
	var t_gen := m.perf.mark()
	gen_step(Main.GEN_BUDGET_MS * share)
	m.perf.add("terrain data", t_gen)
	var t_reg := m.perf.mark()
	m.content.region_step(Main.REGION_BUDGET_MS * share)
	evict_step()
	m.perf.add("regions", t_reg)
	stream_timer -= delta
	if stream_timer <= 0.0:
		stream_timer = 0.3
		var t_su := m.perf.mark()
		stream_update(m.ant.global_position, mesh_radius + Main.DATA_RADIUS - Main.MESH_RADIUS, mesh_radius)
		m.perf.add("stream update", t_su)

# ---------- Chunks ----------

# Edited chunks are rebuilt a few per frame instead of all at once, so a dig or
# smooth never freezes the game. The chunks nearest the edit go first.
func queue_remesh(chunks: Array, point: Vector3, edit := true) -> void:
	remesh_focus = point
	if edit:
		focus_until = Time.get_ticks_msec() + 1500
	for c in chunks:
		guarded.erase(c)
		if not remesh_set.has(c):
			remesh_set[c] = true
			# Chunks near the point (your digging, or the ground around you) jump the line.
			if (Vector3(c * Chunk.SIZE) + Vector3.ONE * (Chunk.SIZE * 0.5)).distance_to(point) < 48.0:
				remesh_queue.push_front(c)
			else:
				remesh_queue.append(c)

# Chunk meshes are built on worker threads, a few at a time, so building them never stalls a frame.
# The main thread looks up each chunk's neighbors, hands them to a worker, and later picks up the
# finished mesh. Digging queues the chunk again, so a result that is already out of date is replaced.
# Build each chunk's collision shape on the worker as well. If the physics engine ever complains about threads, set this
# to false: the shape is then made on the main thread from the same ready-made triangles (still cheaper than before).
const SHAPE_IN_WORKER := true
const APPLY_BUDGET_MS := 4.0   # time per frame spent putting finished chunks into the world; the rest wait their turn
var max_mesh_jobs := clampi(OS.get_processor_count() - 1, 3, 12)   # one worker per spare processor thread, up to 12
var mesh_mutex := Mutex.new()
var mesh_done: Array = []     # finished meshes, as [chunk, mesh]
var mesh_inflight := {}       # chunks a worker is building right now

func mesh_worker(cpos: Vector3i, near: Array) -> void:
	var mesh := SurfaceMesher.build_with(near, cpos)
	if mesh != null and SHAPE_IN_WORKER:
		var faces: PackedVector3Array = mesh.get_meta("faces", PackedVector3Array())
		if not faces.is_empty():
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces)
			mesh.set_meta("shape", shape)
	mesh_mutex.lock()
	mesh_done.append([cpos, mesh])
	mesh_mutex.unlock()

# The lowest layer a column's ground surface reaches, from the generated heights at its middle and corners (digging
# only goes down from there, and the chunks you dig are queued again anyway).
func surface_layer(c: Vector2i) -> int:
	var lo := INF
	for o: Vector2 in [Vector2(0.5, 0.5), Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var p := (Vector2(c) + o) * Chunk.SIZE
		lo = minf(lo, m.terrain.ground_height(p.x, p.y))
	return clampi(floori((lo - 4.0) / Chunk.SIZE), Main.CY_MIN, Main.HEIGHT_CHUNKS - 1)

# The faster you move, the further ahead of you the building is aimed: where you will be in a moment (sprinting,
# gliding or springing off a grass blade), so the land you are about to reach is the land being built.
const LEAD_SECONDS := 1.2
const LEAD_MAX := 40.0
func lead() -> Vector2:
	if m.ant == null:
		return Vector2.ZERO
	return Vector2(m.ant.velocity.x, m.ant.velocity.z).limit_length(LEAD_MAX / LEAD_SECONDS) * LEAD_SECONDS

# Puts the chunks waiting for a mesh in the order they are built: the ground you can see before the deep layers far
# underground (nothing on the surface waits for those), and the nearest first, the land you are heading into before
# the land beside and behind you. Sorted into buckets 8 units apart, so it costs next to nothing even for a long line.
const DEEP_PENALTY := 160.0   # a deep chunk waits behind visible ground this much farther away
func order_remesh_queue(center: Vector3) -> void:
	if remesh_queue.size() < 2:
		return
	var here := Vector2(center.x, center.z) + lead()
	var heading := Vector2.ZERO
	if m.ant != null:
		var v := Vector2(m.ant.velocity.x, m.ant.velocity.z)
		if v.length() > 1.0:
			heading = v.normalized()
	var my_layer := floori(center.y / Chunk.SIZE)
	var buckets := {}
	for c in remesh_queue:
		var off := (Vector2(c.x, c.z) + Vector2(0.5, 0.5)) * Chunk.SIZE - here
		var score := off.length() - 0.6 * off.dot(heading)
		var surf: int = col_surface.get(Vector2i(c.x, c.z), Main.CY_MIN)
		if c.y < surf and absi(c.y - my_layer) > 1:   # deep underground, and not the layers around you
			score += DEEP_PENALTY + float(surf - c.y) * Chunk.SIZE
		var b := maxi(0, int(score / 8.0) + 40)
		if not buckets.has(b):
			buckets[b] = []
		buckets[b].append(c)
	var keys := buckets.keys()
	keys.sort()
	var out: Array[Vector3i] = []
	for b in keys:
		for c: Vector3i in buckets[b]:
			out.append(c)
	remesh_queue = out

# Picks up finished meshes, then starts workers on the waiting chunk nearest the last edit or the ant.
func process_remesh_queue() -> void:
	mesh_mutex.lock()
	var done := mesh_done
	mesh_done = []
	mesh_mutex.unlock()
	var t_apply := Time.get_ticks_usec()
	var used := 0
	for r in done:
		var cp: Vector3i = r[0]
		if used > 0 and (Time.get_ticks_usec() - t_apply) / 1000.0 > APPLY_BUDGET_MS:
			break   # out of time: this one and the rest are picked up next frame
		used += 1
		mesh_inflight.erase(cp)
		if col_meshed.has(Vector2i(cp.x, cp.z)):   # skip chunks whose column was unloaded meanwhile
			var t_ap := m.perf.mark()
			apply_chunk_mesh(cp, r[1])
			m.perf.add("mesh apply", t_ap)
	if used < done.size():
		mesh_mutex.lock()
		mesh_done = done.slice(used) + mesh_done
		mesh_mutex.unlock()

	var started := 0
	var limit := max_mesh_jobs if m.loading else mini(max_mesh_jobs, play_jobs_per_queue)
	if not m.loading and m.ant != null and not remesh_queue.is_empty():
		prioritize_collision(m.ant.global_position)
		# A small extra batch when the queue exceeds a full strip of ground.
		if remesh_queue.size() > 48:
			limit = mini(max_mesh_jobs, limit + 2)
	while mesh_inflight.size() < limit and started < 8 and not remesh_queue.is_empty():
		var best := -1
		var best_d := INF
		# Right after an edit (digging, a collapse), the chunks nearest it go first. Otherwise the line is kept in order
		# (order_remesh_queue): the visible ground ahead of you first, deep layers last, so take the first free one.
		var editing := Time.get_ticks_msec() < focus_until
		for i in mini(remesh_queue.size(), 300 if editing else 40):
			var c: Vector3i = remesh_queue[i]
			if mesh_inflight.has(c):
				continue   # a worker has it; it goes again after that one finishes
			if not editing:
				best = i
				break
			var d := (Vector3(c * Chunk.SIZE) + Vector3.ONE * (Chunk.SIZE * 0.5)).distance_squared_to(remesh_focus)
			if d < best_d:
				best_d = d
				best = i
		if best < 0:
			break
		var nxt: Vector3i = remesh_queue[best]
		remesh_queue.remove_at(best)
		remesh_set.erase(nxt)
		if not col_meshed.has(Vector2i(nxt.x, nxt.z)):
			continue
		if m.terrain.is_buried_solid(nxt) or m.world.get_chunk(nxt) == null:
			free_chunk_node(nxt)   # deep, solid and hidden: nothing to draw
			continue
		mesh_inflight[nxt] = true
		started += 1
		worker_tasks.append(WorkerThreadPool.add_task(mesh_worker.bind(nxt, SurfaceMesher.neighbors_of(m.world, nxt))))

# The three layers checked by ground_ready can include a buried layer
# requeued after a cave job. Never let it sit behind distant surface work.
func prioritize_collision(pos: Vector3) -> void:
	var center := World.world_to_chunk(floori(pos.x), floori(pos.y), floori(pos.z))
	var urgent: Array[Vector3i] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for dy in range(-1, 2):
				var cp := center + Vector3i(dx, dy, dz)
				if remesh_set.has(cp) and not mesh_inflight.has(cp):
					if dx == 0 and dz == 0:
						urgent.push_front(cp)
					else:
						urgent.append(cp)
	if urgent.is_empty():
		return
	urgent.reverse()
	for cp in urgent:
		remesh_queue.erase(cp)
		remesh_queue.push_front(cp)

# Ground right around the ant must always be solid. A chunk that has no mesh yet (deep ground that was
# only just made, so you could dig straight into it) would have nothing to stand on until its turn in
# the mesh queue, and you would drop through it. So any chunk next to the ant that is waiting for its
# first mesh is built at once, here, collision and all.
var guarded := {}
var safe_pos := Vector3.INF     # where the ant last stood on solid ground
var last_ant_pos := Vector3.INF

# The safety net: if the ant ends up well below where it last stood, and on the way it went into solid
# earth (so it went through the ground, not down a real hole or off a ledge), put it back. Whatever the
# cause, falling through the ground into the void below never happens. Teleports are left alone.
# It follows the path the ant really took, frame by frame, not a straight line from where it last stood:
# a spring grass jump arcs up and over a hill to land lower down, and a straight line from the blade to the
# landing spot runs through that hill, which used to send you back to the blade just as you landed.
var went_into_ground := false   # since it last stood, the ant passed into solid earth

func catch_fall() -> void:
	var a := m.ant
	var p := a.global_position
	var prev := last_ant_pos
	if prev != Vector3.INF and p.distance_to(prev) > 8.0:
		safe_pos = Vector3.INF   # a teleport or respawn: start again from here
		went_into_ground = false
		prev = Vector3.INF
	last_ant_pos = p
	var eye := Vector3(0, 0.4, 0)
	var standing := a.is_on_floor() or bool(a.get("attached"))
	if standing and m.world.sample_density(p + eye) <= 0.0:
		safe_pos = p
		went_into_ground = false
		return
	if safe_pos == Vector3.INF:
		return
	# Did this frame's move take it into the ground? (Inside earth now, or the step passed through it.)
	if not went_into_ground:
		if m.world.sample_density(p + eye) > 0.0:
			went_into_ground = true
		elif prev != Vector3.INF and prev.distance_to(p) > 0.25:
			if m.world.raycast(prev + eye, (p - prev).normalized(), prev.distance_to(p), 0.2) != null:
				went_into_ground = true
	if p.y > safe_pos.y - 3.0 or not went_into_ground:
		return   # not far down, or it only flew or fell through open air: a real jump or fall
	a.global_position = safe_pos + Vector3(0, 0.3, 0)
	fall_recoveries += 1
	print("[movement] Terrain fall recovery: %s -> %s" % [p, a.global_position])
	a.velocity = Vector3.ZERO
	last_ant_pos = a.global_position
	went_into_ground = false
	guarded.clear()   # make sure the ground round it is solid now

func guard_ant() -> void:
	if m.ant == null:
		return
	catch_fall()
	var p := m.ant.global_position
	var c := World.world_to_chunk(floori(p.x), floori(p.y), floori(p.z))
	var built := 0
	for dy in [-1, 0, 1, -2]:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cp: Vector3i = c + Vector3i(dx, dy, dz)
				if chunk_nodes.has(cp) or guarded.has(cp) or not (remesh_set.has(cp) or mesh_inflight.has(cp)):
					continue   # already drawn and solid, nothing to draw, or built here already
				if m.world.get_chunk(cp) == null or m.terrain.is_buried_solid(cp):
					continue
				build_chunk_node(cp)
				guarded[cp] = true   # until it is queued again (dug again): an empty mesh is not rebuilt every frame
				if remesh_set.has(cp):
					remesh_set.erase(cp)
					remesh_queue.erase(cp)   # done: no need for the queue to make it again
				built += 1
				if built >= 3:
					return

# Ground columns kept drawn but hidden just past the drawn area (stream_update), so coming back costs nothing.
const MESH_KEEP := 5.0
var hidden_cols := {}

func show_col(c: Vector2i, on: bool) -> void:
	if on:
		hidden_cols.erase(c)
	else:
		hidden_cols[c] = true
	for cy in range(Main.CY_MIN, Main.HEIGHT_CHUNKS):
		var cpos := Vector3i(c.x, cy, c.y)
		if chunk_nodes.has(cpos):
			(chunk_nodes[cpos] as Node3D).visible = on

func free_chunk_node(cpos: Vector3i) -> void:
	if chunk_nodes.has(cpos):
		chunk_nodes[cpos].queue_free()
		chunk_nodes.erase(cpos)

# Builds a chunk's mesh right now on this thread. Only used while the game is opening.
func build_chunk_node(cpos: Vector3i) -> void:
	free_chunk_node(cpos)
	if m.terrain.is_buried_solid(cpos):
		return
	apply_chunk_mesh(cpos, SurfaceMesher.build(m.world, cpos))

func apply_chunk_mesh(cpos: Vector3i, mesh: ArrayMesh) -> void:
	free_chunk_node(cpos)
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m.material
	mi.position = Vector3(cpos * Chunk.SIZE)
	m.add_child(mi)
	chunk_nodes[cpos] = mi
	if hidden_cols.has(Vector2i(cpos.x, cpos.z)):
		mi.visible = false   # finished building after its column was hidden
	# Ground near you is solid. Far ground is only a picture until you get close.
	if m.ant == null or chunk_dist(cpos, col_of(m.ant.global_position)) <= Main.COLLISION_COLS:
		attach_collision(mi)
	if m.ant != null:
		mi.cast_shadow = shadow_setting(chunk_dist(cpos, col_of(m.ant.global_position)))

# Ground casts shadows only this many columns (16 units each) round you. Every ground piece that casts one is drawn
# again into each shadow slice, and there are often 1,500 pieces in view: far hills' shadows on themselves are not
# missed. Set by the graphics level (graphics.gd).
var ground_shadow_cols := 99.0

func shadow_setting(d: float) -> GeometryInstance3D.ShadowCastingSetting:
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if d <= ground_shadow_cols else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func update_ground_shadows() -> void:
	if m == null or m.ant == null:
		return
	var cc := col_of(m.ant.global_position)
	for cpos in chunk_nodes:
		(chunk_nodes[cpos] as MeshInstance3D).cast_shadow = shadow_setting(chunk_dist(cpos, cc))

func chunk_dist(cpos: Vector3i, cc: Vector2i) -> float:
	return Vector2(cpos.x - cc.x, cpos.z - cc.y).length()

# True if at least one triangle has some area. Faces come three points to a triangle.
func has_real_triangle(faces: PackedVector3Array) -> bool:
	var i := 0
	while i + 2 < faces.size():
		if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length_squared() > 1e-8:
			return true
		i += 3
	return false

func attach_collision(mi: MeshInstance3D) -> void:
	if mi.has_meta("solid"):
		return
	mi.set_meta("solid", true)
	var t_col := m.perf.mark()
	var mesh := mi.mesh as ArrayMesh
	var shape: ConcavePolygonShape3D = null
	if mesh.has_meta("shape"):
		shape = mesh.get_meta("shape")   # made on the worker
	elif mesh.has_meta("faces"):
		var faces: PackedVector3Array = mesh.get_meta("faces")
		if faces.is_empty():
			return   # a sliver with no area: there is nothing to stand on, and the physics engine would only complain
		shape = ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
	else:
		shape = mesh.create_trimesh_shape()   # old path, for meshes made without ready-made triangles
		if not has_real_triangle(shape.get_faces()):
			return
		shape.backface_collision = true
	if shape == null:
		return
	var body := StaticBody3D.new()
	body.set_meta("ground", true)   # creatures can scramble up banks of ground (creature.gd bank_ok), not rocks or trees
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	mi.add_child(body)
	m.perf.add("collision", t_col)

# Makes ground solid as you approach it, and drops the collision of ground you left behind.
func update_collision(cc: Vector2i) -> void:
	var added := 0
	for cpos in chunk_nodes:
		var mi: MeshInstance3D = chunk_nodes[cpos]
		var d := chunk_dist(cpos, cc)
		var sh := shadow_setting(d)
		if mi.cast_shadow != sh:
			mi.cast_shadow = sh
		if d <= Main.COLLISION_COLS:
			if not mi.has_meta("solid") and added < 8:
				attach_collision(mi)
				added += 1
		elif d > Main.COLLISION_COLS + 2.0 and mi.has_meta("solid"):
			mi.remove_meta("solid")
			for ch in mi.get_children():
				ch.queue_free()

# The ground under something is only safe to stand on once it is solid.
func ensure_solid(c: Vector2i) -> void:
	for cy in range(Main.CY_MIN, Main.HEIGHT_CHUNKS):
		var cpos := Vector3i(c.x, cy, c.y)
		if chunk_nodes.has(cpos):
			attach_collision(chunk_nodes[cpos])

# The look of the ground: every kind of earth gets its own surface detail, and the ground fades into
# the distant land. All of it lives in terrain_look.gd.
func setup_terrain_material() -> void:
	TerrainLook.setup(m.material)
