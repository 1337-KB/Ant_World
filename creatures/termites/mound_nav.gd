class_name MoundNav
extends RefCounted

# The way round inside a termite mound. The mound is dug from tunnels (straight pieces between
# waypoints) that run from room to room (terrain.gd builds them). Those pieces are a ready-made map:
# every tunnel end is a point, and two points are joined when one tunnel runs between them. Termites
# walk this map instead of heading straight for where they want to go (which only walks them into a
# wall), so a worker really carries its load down the tunnels to the larder, and soldiers come for
# you through the tunnels wherever you are.
#
# The map is made once per mound, from the colony's own description, and kept in it as col["nav"].
# A* finds the way; Walker (below) follows it, step by step, for one termite.

const MERGE := 0.75       # tunnel ends this close together are the same point
const STEEP := 1.25       # tunnels steeper than this (rise over run) are air shafts: nobody walks those
const NEAR_NODE := 5.5    # a point this close to the map counts as inside the tunnels

static func nav(col: Dictionary) -> Dictionary:
	if col.has("nav"):
		return col["nav"]
	var pts: Array = []
	var adj: Array = []
	var find := func(p: Vector3) -> int:
		for i in pts.size():
			if (pts[i] as Vector3).distance_to(p) < MERGE:
				return i
		pts.append(p)
		adj.append([])
		return pts.size() - 1
	for pr: Dictionary in col.get("prims", []):
		if int(pr["t"]) != 1:
			continue
		var a: Vector3 = pr["c"]
		var b: Vector3 = pr["b"]
		var run := Vector2(b.x - a.x, b.z - a.z).length()
		if absf(b.y - a.y) > maxf(run, 0.01) * STEEP:
			continue
		var ia: int = find.call(a)
		var ib: int = find.call(b)
		if ia == ib:
			continue
		if not (adj[ia] as Array).has(ib):
			(adj[ia] as Array).append(ib)
			(adj[ib] as Array).append(ia)
	var n := {"pts": pts, "adj": adj}
	col["nav"] = n
	return n

# The map point nearest to p (index), or -1 when the map is empty.
static func nearest(col: Dictionary, p: Vector3) -> int:
	var n := nav(col)
	var pts: Array = n["pts"]
	var best := -1
	var best_d := INF
	for i in pts.size():
		var d := (pts[i] as Vector3).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best

# True when p is in the mound's tunnels and rooms (close to the map, below the mound's top).
static func inside(col: Dictionary, p: Vector3) -> bool:
	if Vector2(p.x - float(col["x"]), p.z - float(col["z"])).length() > float(col["R"]) + 50.0:
		return false
	var i := nearest(col, p)
	if i < 0:
		return false
	return (nav(col)["pts"][i] as Vector3).distance_to(p) < NEAR_NODE

# The map point to start from or aim for at p: the nearest one it can actually walk to in a straight
# line (nothing solid in between), not one on the far side of a wall. `cast` is a creature's ray
# test; without one, simply the nearest.
static func nearest_open(col: Dictionary, p: Vector3, cast: Callable) -> int:
	if not cast.is_valid():
		return nearest(col, p)
	var pts: Array = nav(col)["pts"]
	var order: Array = []
	for i in pts.size():
		order.append([(pts[i] as Vector3).distance_squared_to(p), i])
	order.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for k in mini(8, order.size()):
		var i: int = order[k][1]
		var q: Vector3 = pts[i]
		var from := p + Vector3.UP * 0.6
		var hit: Dictionary = cast.call(from, q)
		if hit.is_empty():
			return i
	return order[0][1] if not order.is_empty() else -1

# The way from one point to another, as a list of points to walk through, ending at `to`.
static func route(col: Dictionary, from: Vector3, to: Vector3, cast: Callable = Callable()) -> Array:
	var n := nav(col)
	var pts: Array = n["pts"]
	var adj: Array = n["adj"]
	var s := nearest_open(col, from, cast)
	var g := nearest_open(col, to, cast)
	if s < 0 or g < 0:
		return [to]
	if s == g:
		return [pts[s], to]
	# A* over the tunnel ends.
	var open := {s: true}
	var came := {}
	var cost := {s: 0.0}
	var guess := {s: (pts[s] as Vector3).distance_to(pts[g])}
	while not open.is_empty():
		var cur := -1
		var cur_f := INF
		for k: int in open:
			if float(guess[k]) < cur_f:
				cur_f = guess[k]
				cur = k
		if cur == g:
			break
		open.erase(cur)
		for nb: int in adj[cur]:
			var c2: float = float(cost[cur]) + (pts[cur] as Vector3).distance_to(pts[nb])
			if c2 < float(cost.get(nb, INF)):
				cost[nb] = c2
				came[nb] = cur
				guess[nb] = c2 + (pts[nb] as Vector3).distance_to(pts[g])
				open[nb] = true
	if not came.has(g):
		return [to]   # not joined (a sealed room): head straight there
	var out: Array = [to]
	var k2 := g
	while k2 != s:
		out.push_front(pts[k2])
		k2 = came[k2]
	out.push_front(pts[s])
	return out

# How far it is to walk from one point to another through the tunnels (a rough number).
static func walk_dist(col: Dictionary, from: Vector3, to: Vector3) -> float:
	var r := route(col, from, to)
	var d := 0.0
	var prev := from
	for p: Vector3 in r:
		d += prev.distance_to(p)
		prev = p
	return d

# A random room point within `reach` of p, for patrols and chores.
static func spot_near(col: Dictionary, p: Vector3, reach: float) -> Vector3:
	var pts: Array = nav(col)["pts"]
	var choices: Array = []
	for q: Vector3 in pts:
		if q.distance_to(p) < reach:
			choices.append(q)
	if choices.is_empty():
		return p
	return choices[randi() % choices.size()]

# Follows routes for one termite. Call go() every frame with where it wants to be; it plans the way
# through the tunnels, walks it point by point, and plans again when the goal moves or it gets stuck.
class Walker extends RefCounted:
	var c          # the termite (a Crawler)
	var col: Dictionary
	var path: Array = []
	var goal := Vector3.INF
	var replan := 0.0
	var best := INF
	var stuck := 0.0

	func _init(creature, colony: Dictionary) -> void:
		c = creature
		col = colony

	func clear() -> void:
		path.clear()
		goal = Vector3.INF

	# Walks toward `target` by the tunnels. True once it is there.
	func go(target: Vector3, speed: float, delta: float, replan_every: float = 3.0) -> bool:
		var pos: Vector3 = c.global_position
		replan -= delta
		if path.is_empty() or target.distance_to(goal) > 2.5 or replan <= 0.0 or stuck > 2.5:
			goal = target
			replan = maxf(replan_every, 3.0)
			stuck = 0.0
			best = INF
			path = MoundNav.route(col, pos, target, Callable(c, "cast"))
		# Past a point already (it is nearer the one after): drop it.
		while path.size() >= 2 and pos.distance_to(path[1]) < (path[0] as Vector3).distance_to(path[1]):
			path.pop_front()
		while path.size() >= 2 and flat(pos, path[0]) < 1.6 and absf((path[0] as Vector3).y - pos.y) < 4.5:
			path.pop_front()
		var next: Vector3 = path[0] if not path.is_empty() else target
		if path.size() <= 1 and flat(pos, target) < 1.4 and absf(target.y - pos.y) < 5.0:
			return true
		var d := pos.distance_to(next)
		if d < best - 0.3:
			best = d
			stuck = 0.0
		else:
			stuck += delta
		c.walk_toward(next, speed, delta)
		return false

	static func flat(a: Vector3, b: Vector3) -> float:
		return Vector2(a.x - b.x, a.z - b.z).length()
