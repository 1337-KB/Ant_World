class_name Registry
extends RefCounted

# One central list of the things many systems need to look through: creatures, pickups, fires,
# traps, containers, placeables, pieces and landed rocks. Before, each system asked the whole
# scene tree "give me everything in group X" every time. Now each object signs itself in once
# when it is created and is removed automatically when it leaves the world, and everyone reads
# the same ready-made list.
#
# Use:  Registry.add(self, "creatures")      when the object is created
#       for c in Registry.of("creatures"):   to look through them
# Removal is automatic (it hooks the node's tree_exiting signal).

static var sets: Dictionary = {}

static func add(node: Node, kind: String) -> void:
	if not sets.has(kind):
		sets[kind] = {}
	var bucket: Dictionary = sets[kind]
	if bucket.has(node):
		return
	bucket[node] = true
	# An object can be removed by hand and added again later (a rock picked up and thrown), so the
	# hook may already be there.
	var hook := Registry.remove.bind(node, kind)
	if not node.tree_exiting.is_connected(hook):
		node.tree_exiting.connect(hook, CONNECT_ONE_SHOT)

static func remove(node: Node, kind: String) -> void:
	if sets.has(kind):
		var bucket: Dictionary = sets[kind]
		bucket.erase(node)

# Drops anything in this list that has already been freed (a node freed while it was outside the tree
# never sends tree_exiting, so it can be left behind). Takes no node argument, because passing a freed
# object to a typed parameter is itself an error.
static func prune(kind: String) -> void:
	if not sets.has(kind):
		return
	var bucket: Dictionary = sets[kind]
	for k in bucket.keys():
		if not is_instance_valid(k):
			bucket.erase(k)

static func of(kind: String) -> Array:
	if not sets.has(kind):
		return []
	var bucket: Dictionary = sets[kind]
	var out := bucket.keys()
	# Something freed without ever leaving the scene tree properly (made and freed off-screen, or freed
	# while its land was being unloaded) never sent tree_exiting, so it can still be listed. Hand out only
	# live ones, and drop the rest: callers do `x is Creature` and similar, which errors on a freed object.
	var dead := false
	for k in out:
		if not is_instance_valid(k):
			dead = true
			break
	if dead:
		prune(kind)
		out = bucket.keys()
	return out

static func count(kind: String) -> int:
	if not sets.has(kind):
		return 0
	var bucket: Dictionary = sets[kind]
	return bucket.size()

static func clear_all() -> void:
	sets.clear() 	 	
