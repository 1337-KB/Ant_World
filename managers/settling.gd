class_name Settling
extends Node

# Shallow holes fill back in.
#
# Every dig is remembered as a "scar": where it was, how big, and when. A few minutes after the last dig in a
# spot, if the hole never went deeper than SHALLOW_DEPTH below the ground that was there, the earth slowly slumps
# back in, over a few seconds, until the ground is as it was. So digging for soil to make rocks does not leave
# the land pitted with holes.
#
# What stays:
#   - real tunnels and dens: any hole joined to a dig that went deeper than SHALLOW_DEPTH
#   - holes near your colony (the queen, or anything you have placed) and near you while you are close by
#   - ground you have added (filled or molded): settling only puts back ground that was taken away
# Scars are saved, so a hole you leave before saving still settles after you load.

const CELL := 3.0              # scars closer than this are one scar
const SETTLE_AFTER := 180.0    # seconds after the last dig in a spot before it starts to settle
const SHALLOW_DEPTH := 4.5     # a hole whose bottom never went this far below the original ground settles
const KEEP_NEAR_ANT := 12.0    # it does not settle while you are this close (you may be using it)
const KEEP_NEAR_COLONY := 9.0  # nor this close to the queen or anything you placed
const STEP := 0.35             # how much of the missing ground comes back each step (a few steps to fill)
const STEP_EVERY := 0.6        # seconds between steps while it settles
const CHECK_EVERY := 3.0
const INDEX_CELL := 16.0

var m: Main
var scars := {}                # Vector3i cell -> {"p": Vector3, "r": float, "bottom": float, "t": float}
var clock := 0.0               # seconds of play (saved scars keep their age)
var check_t := 0.0
var settling: Array = []       # cells now filling in
var step_t := 0.0
var buckets := {}              # spatial bucket -> scar keys whose expanded spheres overlap it
var scar_buckets := {}         # scar key -> its spatial buckets
var neighbor_checks := 0       # distance tests during the last readiness pass
var groups: Array[Dictionary] = []
var groups_dirty := true

func setup(main: Main) -> void:
	m = main

# Called for every dig (digging.gd).
func note_dig(point: Vector3, r: float) -> void:
	groups_dirty = true
	var key := Vector3i(floori(point.x / CELL), floori(point.y / CELL), floori(point.z / CELL))
	var s: Dictionary = scars.get(key, {})
	unindex_scar(key)
	var bottom := point.y - r
	if s.is_empty():
		scars[key] = {"p": point, "r": r, "bottom": bottom, "t": clock}
	else:
		s["t"] = clock
		s["r"] = maxf(float(s["r"]), r)
		if bottom < float(s["bottom"]):
			s["bottom"] = bottom
			s["p"] = point   # fill around the deepest part
			s.erase("surface")
	index_scar(key)
	settling.erase(key)   # dug again: it stops settling

func index_scar(key: Vector3i) -> void:
	var s: Dictionary = scars[key]
	var extent := Vector3.ONE * (float(s["r"]) + 0.5)
	var lo := Vector3i((((s["p"] as Vector3) - extent) / INDEX_CELL).floor())
	var hi := Vector3i((((s["p"] as Vector3) + extent) / INDEX_CELL).floor())
	var cells: Array[Vector3i] = []
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var cell := Vector3i(x, y, z)
				if not buckets.has(cell):
					buckets[cell] = {}
				buckets[cell][key] = true
				cells.append(cell)
	scar_buckets[key] = cells

func unindex_scar(key: Vector3i) -> void:
	for cell in scar_buckets.get(key, []):
		buckets[cell].erase(key)
		if buckets[cell].is_empty():
			buckets.erase(cell)
	scar_buckets.erase(key)

func nearby_keys(key: Vector3i) -> Dictionary:
	var candidates := {}
	for cell in scar_buckets[key]:
		candidates.merge(buckets[cell])
	return candidates

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	clock += delta
	check_t -= delta
	if check_t <= 0.0:
		check_t = CHECK_EVERY
		find_ready()
	if not settling.is_empty():
		step_t -= delta
		if step_t <= 0.0:
			step_t = STEP_EVERY
			for key in settling.duplicate():
				if not settle_step(key):
					settling.erase(key)
					unindex_scar(key)
					scars.erase(key)
					groups_dirty = true

# How far below the original ground a scar's hole reached.
func depth_of(s: Dictionary) -> float:
	var p: Vector3 = s["p"]
	if not s.has("surface"):
		s["surface"] = m.terrain.ground_height(p.x, p.z)
	return float(s["surface"]) - float(s["bottom"])

# Scars that are old enough, shallow (with everything joined to them), and not where you or the colony are.
func find_ready() -> void:
	neighbor_checks = 0
	if scars.is_empty():
		groups.clear()
		groups_dirty = false
		return
	if groups_dirty:
		groups.clear()
		var done := {}
		for key in scars:
			if done.has(key):
				continue
			var joined_keys := joined(key)
			var deep := false
			for k in joined_keys:
				done[k] = true
				if not deep and depth_of(scars[k]) > SHALLOW_DEPTH:
					deep = true
			groups.append({"keys": joined_keys, "deep": deep})
		groups_dirty = false
	var ant_p := m.ant.global_position
	var active := {}
	for key in settling:
		active[key] = true
	for group in groups:
		if group["deep"]:
			continue
		var ok := true
		for k in group["keys"]:
			var s: Dictionary = scars[k]
			var p: Vector3 = s["p"]
			if clock - float(s["t"]) < SETTLE_AFTER \
					or p.distance_to(ant_p) < KEEP_NEAR_ANT or near_colony(p):
				ok = false
				break
		if ok:
			for k in group["keys"]:
				if not active.has(k):
					settling.append(k)
					active[k] = true

# Every scar joined to this one through scars that touch.
func joined(start: Vector3i) -> Array:
	var out: Array = [start]
	var seen := {start: true}
	var i := 0
	while i < out.size():
		var a: Dictionary = scars[out[i]]
		for k in nearby_keys(out[i]):
			if seen.has(k):
				continue
			var b: Dictionary = scars[k]
			neighbor_checks += 1
			var reach := float(a["r"]) + float(b["r"]) + 1.0
			if (a["p"] as Vector3).distance_squared_to(b["p"]) < reach * reach:
				seen[k] = true
				out.append(k)
		i += 1
	return out

func near_colony(p: Vector3) -> bool:
	if is_instance_valid(m.queen) and m.queen.global_position.distance_to(p) < KEEP_NEAR_COLONY:
		return true
	for pl in Registry.of("placeables"):
		if is_instance_valid(pl) and (pl as Node3D).global_position.distance_to(p) < KEEP_NEAR_COLONY:
			return true
	return false

# Puts back part of the missing ground round one scar. Returns false once there is nothing left to put back.
func settle_step(key: Vector3i) -> bool:
	var s: Dictionary = scars.get(key, {})
	if s.is_empty():
		return false
	var c: Vector3 = s["p"]
	var r := float(s["r"]) + 1.5
	if c.distance_to(m.ant.global_position) < r + 1.5:
		return true   # you walked into it: wait, so it never fills in on top of you
	var snap := m.content.surface_snapshot(c, r + 1.0)
	var res := restore(c, r)
	var changed: bool = res[0]
	var left: bool = res[1]
	var dirty: Dictionary = res[2]
	if changed:
		var list: Array[Vector3i] = []
		for k in dirty:
			list.append(k)
		# Neighbouring chunks share edge vertices, so rebuild those too.
		for k in dirty:
			for o in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
				if not dirty.has(k + o) and m.world.get_chunk(k + o) != null:
					list.append(k + o)
		m.stream.mark_edited(list)
		m.stream.queue_remesh(list, c)
		m.content.lift_from(snap)   # anything lying in the hole ends up on top of the ground again
		m.content.wake_pickups(c, r + 1.0)
		m.water.mark_water_dirty(c, r + 1.0)
	return left

# Moves the ground in a ball round c part of the way back to how it was made. Returns [changed, more left, chunks].
func restore(c: Vector3, r: float) -> Array:
	var lo := Vector3i(floori(c.x - r), floori(c.y - r), floori(c.z - r))
	var hi := Vector3i(floori(c.x + r), floori(c.y + r), floori(c.z + r))
	var changed := false
	var left := false
	var dirty := {}
	var n := Chunk.SIZE
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.z, hi.z + 1):
			for y in range(lo.y, hi.y + 1):
				if Vector3(x, y, z).distance_to(c) > r or y < World.BEDROCK_Y:
					continue
				var cp := World.world_to_chunk(x, y, z)
				if m.world.is_pending(cp) or m.world.get_chunk(cp) == null:
					if m.save.saved_chunks.has(cp):
						left = true   # a paged hole must wait, not lose its settling history
					continue
				var base: Array = m.save.untouched(cp)
				var l := World.world_to_local(x, y, z)
				var i := l.x + l.z * n + l.y * n * n
				var want: float = (base[0] as PackedFloat32Array)[i]
				var now := m.world.get_density(x, y, z)
				if want <= now + 0.001:
					continue   # nothing missing here (or you added ground): leave it
				var d := minf(want, now + maxf(STEP * (want - now), 0.15))
				m.world.set_voxel(x, y, z, d, int((base[1] as PackedByteArray)[i]))
				changed = true
				if want - d > 0.01:
					left = true
				dirty[cp] = true
	return [changed, left, dirty]

# ---------- Saving ----------

func save_state() -> Array:
	var out: Array = []
	for k in scars:
		var s: Dictionary = scars[k]
		out.append([s["p"], s["r"], s["bottom"], clock - float(s["t"])])
	return out

func restore_state(list: Array) -> void:
	scars.clear()
	settling.clear()
	buckets.clear()
	scar_buckets.clear()
	groups.clear()
	groups_dirty = true
	for e in list:
		var p: Vector3 = e[0]
		var key := Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))
		scars[key] = {"p": p, "r": float(e[1]), "bottom": float(e[2]), "t": clock - float(e[3])}
		index_scar(key)
