extends RefCounted

const CELL := 16.0
var buckets := {}
var entries := {}
var sequence := 0

func bounds(point: Vector3, radius: float) -> Rect2i:
	var lo := Vector2i(floori((point.x - radius) / CELL), floori((point.z - radius) / CELL))
	var hi := Vector2i(floori((point.x + radius) / CELL), floori((point.z + radius) / CELL))
	return Rect2i(lo, hi - lo + Vector2i.ONE)

func add(node: Node3D, radius: float) -> void:
	var id := node.get_instance_id()
	entries[id] = {"node": node, "radius": radius, "order": sequence}
	sequence += 1
	update(node)

func update(node: Node3D, radius: float = -1.0) -> void:
	var id := node.get_instance_id()
	if not entries.has(id):
		return
	var entry: Dictionary = entries[id]
	if radius >= 0.0:
		entry["radius"] = radius
	var point := node.global_position if node.is_inside_tree() else node.position
	var rect := bounds(point, float(entry["radius"]))
	if entry.get("rect") == rect:
		return
	unlink(id)
	entry["rect"] = rect
	for x in range(rect.position.x, rect.end.x):
		for z in range(rect.position.y, rect.end.y):
			var cell := Vector2i(x, z)
			if not buckets.has(cell):
				buckets[cell] = {}
			buckets[cell][id] = true

func unlink(id: int) -> void:
	var entry: Dictionary = entries[id]
	if not entry.has("rect"):
		return
	var rect: Rect2i = entry["rect"]
	for x in range(rect.position.x, rect.end.x):
		for z in range(rect.position.y, rect.end.y):
			var cell := Vector2i(x, z)
			buckets[cell].erase(id)
			if buckets[cell].is_empty():
				buckets.erase(cell)

func remove(id: int) -> void:
	if entries.has(id):
		unlink(id)
		entries.erase(id)

func prune() -> void:
	for id in entries.keys():
		if not is_instance_valid(entries[id]["node"]):
			remove(id)

# Broad-phase candidates only. Callers retain their exact distance and height rules.
func nearby(point: Vector3, radius: float) -> Array:
	var rect := bounds(point, radius)
	var found := {}
	for x in range(rect.position.x, rect.end.x):
		for z in range(rect.position.y, rect.end.y):
			var cell := Vector2i(x, z)
			for id in buckets.get(cell, {}):
				found[id] = entries[id]
	var ordered: Array = []
	if found.size() * 2 >= entries.size():
		# Crowded queries should not sort most of the population just to recover registry order.
		for id in entries:
			if found.has(id):
				ordered.append(entries[id])
	else:
		ordered = found.values()
		ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["order"]) < int(b["order"]))
	var out: Array = []
	var dead := false
	for entry: Dictionary in ordered:
		var node: Variant = entry["node"]
		if is_instance_valid(node):
			out.append(node)
		else:
			dead = true
	if dead:
		prune()
	return out
