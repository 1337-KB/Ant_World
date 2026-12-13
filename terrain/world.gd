class_name World
extends RefCounted

# Nothing below this height can be dug or smoothed, so the world has a floor.
const BEDROCK_Y := -77
const LEVEL_HALF_HEIGHT := 1.75

# Ground was taken away somewhere in this box (by digging, a raid tunnel or smoothing). Moulded mud listens, so a
# sculpture whose ground was dug out from under it can fall.
signal carved(lo: Vector3, hi: Vector3)

var chunks := {}
# Deep ground is generated a little after the ground near the surface (streaming.gd). Until it is, the layers
# below a column's generated ones do not exist yet, and they used to count as air: you could fall into them,
# see empty space through a tunnel wall where they sat, or dig into them. Now they count as solid stone
# until they are made. Column -> its lowest generated layer (streaming.gd col_deep_from, the same dictionary).
var pending_below := {}
static var stub: Chunk   # a solid stand-in for a chunk that is not made yet
var last_removed := 0.0   # volume of ground removed by the latest dig
var last_added := 0.0     # volume of ground added by the latest fill

static func world_to_chunk(wx: int, wy: int, wz: int) -> Vector3i:
	return Vector3i(
		floori(float(wx) / Chunk.SIZE),
		floori(float(wy) / Chunk.SIZE),
		floori(float(wz) / Chunk.SIZE)
	)

static func world_to_local(wx: int, wy: int, wz: int) -> Vector3i:
	return Vector3i(
		posmod(wx, Chunk.SIZE),
		posmod(wy, Chunk.SIZE),
		posmod(wz, Chunk.SIZE)
	)

func get_chunk(cpos: Vector3i) -> Chunk:
	return chunks.get(cpos)

# True for a chunk under the ground that has not been generated yet.
func is_pending(cpos: Vector3i) -> bool:
	var low = pending_below.get(Vector2i(cpos.x, cpos.z))
	return low != null and cpos.y < int(low) and not chunks.has(cpos)

static func solid_stub() -> Chunk:
	if stub == null:
		stub = Chunk.new()
		stub.density.fill(1.0)
		stub.material.fill(Blocks.STONE)
	return stub

func get_or_create_chunk(cpos: Vector3i) -> Chunk:
	if not chunks.has(cpos):
		chunks[cpos] = Chunk.new()
	return chunks[cpos]

# Missing chunks count as air, unless they are underground ground not generated yet (solid).
func get_density(wx: int, wy: int, wz: int) -> float:
	var cp := world_to_chunk(wx, wy, wz)
	var chunk := get_chunk(cp)
	if chunk == null:
		return 1.0 if is_pending(cp) else -1.0
	var l := world_to_local(wx, wy, wz)
	return chunk.get_density(l.x, l.y, l.z)

func get_material(wx: int, wy: int, wz: int) -> int:
	var cp := world_to_chunk(wx, wy, wz)
	var chunk := get_chunk(cp)
	if chunk == null:
		return Blocks.STONE if is_pending(cp) else Blocks.AIR
	var l := world_to_local(wx, wy, wz)
	return chunk.get_material(l.x, l.y, l.z)

func set_voxel(wx: int, wy: int, wz: int, d: float, mat: int) -> void:
	if is_pending(world_to_chunk(wx, wy, wz)):
		return   # not made yet: changing it would leave a chunk of empty air there for good
	var chunk := get_or_create_chunk(world_to_chunk(wx, wy, wz))
	var l := world_to_local(wx, wy, wz)
	chunk.set_voxel(l.x, l.y, l.z, d, mat)

# Carve a smooth tube between two points. A sphere is a tube of length zero.
# Returns the chunks whose meshes need rebuilding.
func dig_capsule(a: Vector3, b: Vector3, radius: float) -> Array[Vector3i]:
	var pad := int(ceil(radius)) + 1
	var lo := Vector3i(
		floori(minf(a.x, b.x)) - pad, floori(minf(a.y, b.y)) - pad, floori(minf(a.z, b.z)) - pad)
	var hi := Vector3i(
		floori(maxf(a.x, b.x)) + pad, floori(maxf(a.y, b.y)) + pad, floori(maxf(a.z, b.z)) + pad)
	var ab := b - a
	var len2 := ab.length_squared()
	var changed := false
	last_removed = 0.0

	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				if y < BEDROCK_Y:
					continue
				var p := Vector3(x, y, z)
				# Closest point on the segment a-b, then distance to it.
				var t := 0.0
				if len2 > 0.0001:
					t = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
				var dist := p.distance_to(a + ab * t)
				var old_d := get_density(x, y, z)
				var new_d := maxf(minf(old_d, dist - radius), -1.0)
				if new_d < old_d and not is_pending(world_to_chunk(x, y, z)):   # deep ground not made yet stays put
					var chunk := get_or_create_chunk(world_to_chunk(x, y, z))
					var l := world_to_local(x, y, z)
					chunk.set_density(l.x, l.y, l.z, new_d)
					changed = true
					# Density -1..1 maps to how solid the sample is, 0..1.
					last_removed += clampf(old_d * 0.5 + 0.5, 0.0, 1.0) - clampf(new_d * 0.5 + 0.5, 0.0, 1.0)

	if not changed:
		var empty: Array[Vector3i] = []
		return empty
	carved.emit(Vector3(lo), Vector3(hi))
	return _chunks_touching(lo, hi)

# Build up solid ground in a sphere (the opposite of digging). New ground is dirt.
# Returns the chunks whose meshes need rebuilding.
func fill_sphere(center: Vector3, radius: float) -> Array[Vector3i]:
	var pad := int(ceil(radius)) + 1
	var c := Vector3i(floori(center.x), floori(center.y), floori(center.z))
	var lo := c - Vector3i.ONE * pad
	var hi := c + Vector3i.ONE * pad
	var changed := false
	last_added = 0.0
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				if y < BEDROCK_Y:
					continue
				var dist := Vector3(x, y, z).distance_to(center)
				var old_d := get_density(x, y, z)
				var new_d := minf(maxf(old_d, radius - dist), 1.0)
				if new_d > old_d:
					var mat := get_material(x, y, z)
					if old_d <= 0.0 and new_d > 0.0:
						mat = Blocks.DIRT
					set_voxel(x, y, z, new_d, mat)
					changed = true
					last_added += clampf(new_d * 0.5 + 0.5, 0.0, 1.0) - clampf(old_d * 0.5 + 0.5, 0.0, 1.0)
	if not changed:
		var empty: Array[Vector3i] = []
		return empty
	return _chunks_touching(lo, hi)

# Carve a shaped hole (see tunnel_shapes.gd): the shape's outline, at size r, laid across the direction `axis`
# (the way you aim) with its top toward `up`, and pushed r deep each way along the axis. Digging a stroke of
# these as you go makes a tunnel with that cross-section. Returns the chunks whose meshes need rebuilding;
# last_removed is set as for dig_capsule.
func dig_shape(center: Vector3, axis: Vector3, up: Vector3, r: float, shape: String) -> Array[Vector3i]:
	var w := axis.normalized()
	var u := up - w * up.dot(w)
	if u.length() < 0.1:
		var alt := Vector3.UP if absf(w.y) < 0.9 else Vector3.FORWARD
		u = alt - w * alt.dot(w)
	u = u.normalized()
	var x := u.cross(w).normalized()
	var pad := int(ceil(r * 1.6)) + 1
	var c := Vector3i(floori(center.x), floori(center.y), floori(center.z))
	var lo := c - Vector3i.ONE * pad
	var hi := c + Vector3i.ONE * pad
	var changed := false
	last_removed = 0.0
	for gx in range(lo.x, hi.x + 1):
		for gy in range(lo.y, hi.y + 1):
			if gy < BEDROCK_Y:
				continue
			for gz in range(lo.z, hi.z + 1):
				var d := Vector3(gx, gy, gz) - center
				var along := absf(d.dot(w)) - r
				if along > 1.0:
					continue
				var flat := TunnelShapes.sdf(shape, d.dot(x), d.dot(u), r)
				if flat > 1.0:
					continue
				var dist := maxf(flat, along)
				var old_d := get_density(gx, gy, gz)
				var new_d := maxf(minf(old_d, dist), -1.0)
				if new_d < old_d and not is_pending(world_to_chunk(gx, gy, gz)):
					var chunk := get_or_create_chunk(world_to_chunk(gx, gy, gz))
					var l := world_to_local(gx, gy, gz)
					chunk.set_density(l.x, l.y, l.z, new_d)
					changed = true
					last_removed += clampf(old_d * 0.5 + 0.5, 0.0, 1.0) - clampf(new_d * 0.5 + 0.5, 0.0, 1.0)
	if not changed:
		var empty: Array[Vector3i] = []
		return empty
	carved.emit(Vector3(lo), Vector3(hi))
	return _chunks_touching(lo, hi)

# Sprays dye (colour number id, or 0 to wash it off) on the ground's surface within radius of center: every
# sample close to the surface, inside or out, so the colour shows wherever the surface passes. Returns the
# chunks whose meshes need rebuilding.
func paint_sphere(center: Vector3, radius: float, id: int) -> Array[Vector3i]:
	var pad := int(ceil(radius)) + 1
	var c := Vector3i(floori(center.x), floori(center.y), floori(center.z))
	var lo := c - Vector3i.ONE * pad
	var hi := c + Vector3i.ONE * pad
	var changed := false
	var r2 := radius * radius
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				if Vector3(x, y, z).distance_squared_to(center) > r2:
					continue
				var chunk := get_chunk(world_to_chunk(x, y, z))
				if chunk == null:
					continue
				var l := world_to_local(x, y, z)
				if absf(chunk.get_density(l.x, l.y, l.z)) > 1.0:
					continue
				var i := l.x + l.z * Chunk.SIZE + l.y * Chunk.SIZE * Chunk.SIZE
				var old := 0 if chunk.paint.is_empty() else int(chunk.paint[i])
				if old == id:
					continue
				chunk.set_paint(l.x, l.y, l.z, id)
				changed = true
	if not changed:
		var empty: Array[Vector3i] = []
		return empty
	return _chunks_touching(lo, hi)

func dig_sphere(center: Vector3, radius: float) -> Array[Vector3i]:
	return dig_capsule(center, center, radius)

# The chamber floor is at center.y; axis points from the entrance into the room.
func dig_chamber(center: Vector3, axis: Vector3, width: float, depth: float, height: float, rectangular: bool) -> Array[Vector3i]:
	var forward := Vector3(axis.x, 0, axis.z).normalized()
	var right := Vector3.UP.cross(forward)
	var ex := absf(right.x) * width + absf(forward.x) * depth + 2.0
	var ez := absf(right.z) * width + absf(forward.z) * depth + 2.0
	var lo := Vector3i(floori(center.x - ex), floori(center.y - 1.0), floori(center.z - ez))
	var hi := Vector3i(ceili(center.x + ex), ceili(center.y + height + 1.0), ceili(center.z + ez))
	var changed := false
	last_removed = 0.0
	var empty: Array[Vector3i] = []
	if forward == Vector3.ZERO or width <= 0.0 or depth <= 0.0 or height <= 0.0 or lo.y < BEDROCK_Y:
		return empty
	var first := world_to_chunk(lo.x, lo.y, lo.z)
	var last := world_to_chunk(hi.x, hi.y, hi.z)
	for cx in range(first.x, last.x + 1):
		for cy in range(first.y, last.y + 1):
			for cz in range(first.z, last.z + 1):
				if is_pending(Vector3i(cx, cy, cz)):
					return empty
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.z, hi.z + 1):
			var offset := Vector3(x - center.x, 0, z - center.z)
			var side := absf(offset.dot(right))
			var along := absf(offset.dot(forward))
			if side > width + 1.0 or along > depth + 1.0:
				continue
			for y in range(maxi(lo.y, BEDROCK_Y), hi.y + 1):
				var dy := float(y) - center.y
				var distance: float
				if rectangular:
					distance = maxf(maxf(side - width, along - depth), maxf(-dy, dy - height))
				else:
					var q := Vector3(side / width, dy / height, along / depth)
					distance = maxf(-dy, (q.length() - 1.0) * minf(minf(width, depth), height))
				if distance > 1.0:
					continue
				var old := get_density(x, y, z)
				var value := maxf(minf(old, distance), -1.0)
				if value < old:
					var chunk := get_or_create_chunk(world_to_chunk(x, y, z))
					var local := world_to_local(x, y, z)
					chunk.set_density(local.x, local.y, local.z, value)
					last_removed += clampf(old * 0.5 + 0.5, 0.0, 1.0) - clampf(value * 0.5 + 0.5, 0.0, 1.0)
					changed = true
	if not changed:
		return empty
	carved.emit(Vector3(lo), Vector3(hi))
	return _chunks_touching(lo, hi)

# Plan a shallow horizontal floor edit before spending resources. The outer sample ring blends
# into the existing terrain; the center uses the same plane density at every x/z.
func plan_floor_level(center: Vector3, radius: float) -> Dictionary:
	var pad := ceili(radius)
	var lo := Vector3i(floori(center.x) - pad, floori(center.y - 2.0), floori(center.z) - pad)
	var hi := Vector3i(ceili(center.x) + pad, ceili(center.y + 2.0), ceili(center.z) + pad)
	var edits := {}
	var added := 0.0
	var removed := 0.0
	var floors := 0
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.z, hi.z + 1):
			var distance := Vector2(float(x) - center.x, float(z) - center.z).length()
			var weight := smoothstep(0.0, 1.0, clampf(radius - distance, 0.0, 1.0))
			if weight <= 0.0:
				continue
			var top := Vector3(x, center.y + LEVEL_HALF_HEIGHT, z)
			while top.y > center.y + 0.25 and sample_density(top) > 0.0:
				top.y -= 0.1
			if top.y <= center.y + 0.25:
				continue
			var surface = raycast(top, Vector3.DOWN, top.y - (center.y - LEVEL_HALF_HEIGHT), 0.1)
			if surface == null:
				continue
			floors += 1
			for y in range(lo.y, hi.y + 1):
				if y < BEDROCK_Y or float(y) > top.y or absf(float(y) - center.y) > LEVEL_HALF_HEIGHT or is_pending(world_to_chunk(x, y, z)):
					continue
				var old := get_density(x, y, z)
				var target := clampf(center.y - float(y), -1.0, 1.0)
				var value := lerpf(old, target, weight)
				if absf(value - old) < 0.0001:
					continue
				var change := clampf(value * 0.5 + 0.5, 0.0, 1.0) - clampf(old * 0.5 + 0.5, 0.0, 1.0)
				if change > 0.0:
					added += change
				else:
					removed -= change
				var material := get_material(x, y, z)
				if old <= 0.0 and value > 0.0:
					material = Blocks.DIRT
				edits[Vector3i(x, y, z)] = [value, material]
	return {"edits": edits, "added": added, "removed": removed, "lo": lo, "hi": hi, "floors": floors}

func plan_wall_level(center: Vector3, radius: float, normal: Vector3) -> Dictionary:
	# Traverse voxel columns along the dominant normal axis, including for diagonal walls.
	var along_x := absf(normal.x) >= absf(normal.z)
	var major := normal.x if along_x else normal.z
	var minor := normal.z if along_x else normal.x
	var tangent := Vector3(-normal.z, 0.0, normal.x)
	var pad := ceili(radius + LEVEL_HALF_HEIGHT) + 1
	var lo := Vector3i(floori(center.x) - pad, floori(center.y) - pad, floori(center.z) - pad)
	var hi := Vector3i(ceili(center.x) + pad, ceili(center.y) + pad, ceili(center.z) + pad)
	var edits := {}
	var added := 0.0
	var removed := 0.0
	var surfaces := 0
	var minor_center := center.z if along_x else center.x
	var major_center := center.x if along_x else center.z
	var minor_lo := lo.z if along_x else lo.x
	var minor_hi := hi.z if along_x else hi.x
	for y in range(lo.y, hi.y + 1):
		if y < BEDROCK_Y:
			continue
		for side in range(minor_lo, minor_hi + 1):
			var on_plane := major_center - minor * (side - minor_center) / major
			var plane_point := Vector3(on_plane, y, side) if along_x else Vector3(side, y, on_plane)
			var offset := plane_point - center
			var distance := Vector2(offset.dot(tangent), offset.y).length()
			var weight := smoothstep(0.0, 1.0, clampf(radius - distance, 0.0, 1.0))
			if weight <= 0.0:
				continue
			var air_distance := LEVEL_HALF_HEIGHT
			while air_distance > 0.25 and sample_density(plane_point + normal * air_distance) > 0.0:
				air_distance -= 0.1
			if air_distance <= 0.25:
				continue
			var surface = raycast(plane_point + normal * air_distance, -normal, air_distance + LEVEL_HALF_HEIGHT, 0.1)
			if surface == null:
				continue
			surfaces += 1
			var span := LEVEL_HALF_HEIGHT / absf(major)
			for axis in range(floori(on_plane - span), ceili(on_plane + span) + 1):
				var pos := Vector3i(axis, y, side) if along_x else Vector3i(side, y, axis)
				var signed_distance := (Vector3(pos) - center).dot(normal)
				if absf(signed_distance) > LEVEL_HALF_HEIGHT or signed_distance > air_distance or is_pending(world_to_chunk(pos.x, pos.y, pos.z)):
					continue
				var old := get_density(pos.x, pos.y, pos.z)
				var target := clampf(-signed_distance, -1.0, 1.0)
				var value := lerpf(old, target, weight)
				if absf(value - old) < 0.0001:
					continue
				var change := clampf(value * 0.5 + 0.5, 0.0, 1.0) - clampf(old * 0.5 + 0.5, 0.0, 1.0)
				if change > 0.0:
					added += change
				else:
					removed -= change
				var material := get_material(pos.x, pos.y, pos.z)
				if old <= 0.0 and value > 0.0:
					material = Blocks.DIRT
				edits[pos] = [value, material]
	return {"edits": edits, "added": added, "removed": removed, "lo": lo, "hi": hi, "floors": surfaces}

func apply_floor_level(plan: Dictionary) -> Array[Vector3i]:
	var edits: Dictionary = plan["edits"]
	last_added = float(plan["added"])
	last_removed = float(plan["removed"])
	if edits.is_empty():
		var empty: Array[Vector3i] = []
		return empty
	for p: Vector3i in edits:
		var edit: Array = edits[p]
		set_voxel(p.x, p.y, p.z, float(edit[0]), int(edit[1]))
	var lo: Vector3i = plan["lo"]
	var hi: Vector3i = plan["hi"]
	if last_removed > 0.0:
		carved.emit(Vector3(lo), Vector3(hi))
	return _chunks_touching(lo, hi)

# Blur the density field around a point. Rough surfaces get rounder.
func smooth_sphere(center: Vector3, radius: float, strength: float = 0.5) -> Array[Vector3i]:
	var pad := int(ceil(radius)) + 1
	var c := Vector3i(floori(center.x), floori(center.y), floori(center.z))
	var lo := c - Vector3i.ONE * pad
	var hi := c + Vector3i.ONE * pad

	# Read everything first, write after, so one voxel's new value
	# doesn't change the average used by its neighbor.
	var edits := {}
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				if y < BEDROCK_Y:
					continue
				var falloff := 1.0 - Vector3(x, y, z).distance_to(center) / radius
				if falloff <= 0.0:
					continue
				var sum := 0.0
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						for dz in range(-1, 2):
							sum += get_density(x + dx, y + dy, z + dz)
				var avg := sum / 27.0
				var old_d := get_density(x, y, z)
				edits[Vector3i(x, y, z)] = lerpf(old_d, avg, strength * falloff)

	for pos in edits:
		var chunk := get_chunk(world_to_chunk(pos.x, pos.y, pos.z))
		if chunk == null:
			continue
		var l := world_to_local(pos.x, pos.y, pos.z)
		chunk.set_density(l.x, l.y, l.z, edits[pos])
	if not edits.is_empty():
		carved.emit(Vector3(lo), Vector3(hi))
	return _chunks_touching(lo, hi)

# Every existing chunk whose mesh could change when samples in lo..hi change.
# A mesh reads one sample past its edges, so pad by 1.
func _chunks_touching(lo: Vector3i, hi: Vector3i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	var cmin := world_to_chunk(lo.x - 1, lo.y - 1, lo.z - 1)
	var cmax := world_to_chunk(hi.x + 1, hi.y + 1, hi.z + 1)
	for ccx in range(cmin.x, cmax.x + 1):
		for ccy in range(cmin.y, cmax.y + 1):
			for ccz in range(cmin.z, cmax.z + 1):
				var cpos := Vector3i(ccx, ccy, ccz)
				if chunks.has(cpos):
					result.append(cpos)
	return result

# Density at any point, blended smoothly between the 8 surrounding samples.
func sample_density(p: Vector3) -> float:
	var x0 := floori(p.x)
	var y0 := floori(p.y)
	var z0 := floori(p.z)
	var fx := p.x - x0
	var fy := p.y - y0
	var fz := p.z - z0
	var d00 := lerpf(get_density(x0, y0, z0), get_density(x0 + 1, y0, z0), fx)
	var d10 := lerpf(get_density(x0, y0 + 1, z0), get_density(x0 + 1, y0 + 1, z0), fx)
	var d01 := lerpf(get_density(x0, y0, z0 + 1), get_density(x0 + 1, y0, z0 + 1), fx)
	var d11 := lerpf(get_density(x0, y0 + 1, z0 + 1), get_density(x0 + 1, y0 + 1, z0 + 1), fx)
	return lerpf(lerpf(d00, d10, fy), lerpf(d01, d11, fy), fz)

# March along a ray in small steps. Returns the first solid point, or null.
func raycast(origin: Vector3, dir: Vector3, max_dist: float, step: float = 0.1) -> Variant:
	var d := dir.normalized()
	var t := 0.0
	while t <= max_dist:
		var p := origin + d * t
		if sample_density(p) > 0.0:
			return p
		t += step
	return null
