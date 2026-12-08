class_name Streams
extends RefCounted

# The three long rivers. Each leaves the river round the world's edge, winds inland through the forests,
# plains and hills to a wide bend a short walk from the start, and runs back out to the edge river further
# round. So six river mouths open off the edge river, and the land is crossed by what looks like six
# rivers. Built once from the world seed, before any ground.
#
# Each river is a path of points. Both ends meet the edge river, so the water lies at the edge river's
# level the whole way: low, grassy banks where the land is low, a broad green valley where it rises.
# RIFFLES are shallow rocky runs every few hundred units where the water speeds up and breaks white
# around the stones and gravel bars.
#
# Used by terrain.gd (ground height and surface), water.gd (swimming and drinking), river_water.gd (the
# flowing water), river_life.gd (rocks, rafts) and rafting.gd (the current and the leaf rafts).

const COUNT := 3
const STEP := 6.0              # distance between path points
const BEND_R := Vector2(1100.0, 1900.0)   # how far from the start each river's inland bend reaches
const LEVEL := Main.RIVER_LEVEL - 0.02    # the edge river's level (a hair under, so the two waters never flicker)
const KEEP_CLEAR := 450.0      # the rivers stay at least this far from the start
const HALF_WIDTH := 22.5       # the channel's average half-width (was 14: rivers were too narrow)
const DEPTH := 2.0             # water depth in the middle of the channel
const DIP_MIN := 2.0           # the smallest step down
const MIN_STRETCH := 260.0     # the shortest stretch between two dips
const BANK := 0.6              # the banks stand only this high above the water
const FLOODPLAIN := 7.0        # flat, grassy ground this wide beside each bank
const RAPIDS := 60.0           # the water just above a dip runs fast
const RIFFLE_EVERY := Vector2(320.0, 520.0)   # distance between riffles
const RIFFLE_LEN := 45.0       # half-length of a riffle
const CELL := 40.0             # size of the lookup grid
const MARGIN := 70.0           # how far from the channel the ground is still reshaped (a broad, gentle valley)

var terrain: Terrain
var paths: Array = []          # per river: PackedVector3Array of (x, z, arc length)
var widths: Array = []         # per river: PackedFloat32Array, half-width at each point
var stretches: Array = []      # per river: Array of {"from": s, "to": s, "level": y}
var dips: Array = []           # {"river", "s", "pos": Vector3 (at the lip, water level), "dir", "top", "bottom", "width"}
var riffles: Array = []        # per river: PackedFloat32Array of the s at the middle of each riffle
var rough_pts: Array = []      # per river: PackedFloat32Array, rapids_at() for each point
var grid := {}                 # Vector2i -> Array of Vector2i(river, point index)
var lengths: Array = []

func build(t: Terrain, seed_v: int) -> void:
	terrain = t
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + 1234
	var spin := rng.randf() * TAU
	for r in COUNT:
		var a_in := spin + TAU * float(r) / float(COUNT) + rng.randf_range(-0.2, 0.2)
		var a_out := a_in + rng.randf_range(0.75, 1.25)
		trace(r, a_in, a_out, rng)
	index()

# A point in the middle of the edge river, in direction angle from the middle of the world.
func edge_point(angle: float) -> Vector2:
	var d := Vector2(cos(angle), sin(angle))
	return d * (float(Main.HALF) - Main.RIVER_CENTER) / maxf(absf(d.x), absf(d.y))

# Walks the river from the edge river, inland past a bend a short walk from the start, and back out to
# the edge river further round, winding as it goes.
func trace(r: int, a_in: float, a_out: float, rng: RandomNumberGenerator) -> void:
	var pts := PackedVector3Array()
	var wid := PackedFloat32Array()
	var p := edge_point(a_in)
	var a_mid := (a_in + a_out) * 0.5
	var bend := Main.STORAGE_XZ + Vector2(cos(a_mid), sin(a_mid)) * rng.randf_range(BEND_R.x, BEND_R.y)
	var targets := [bend, edge_point(a_out)]
	var s := 0.0
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var ph3 := rng.randf() * TAU
	var heading := (bend - p).normalized()
	while true:
		var target: Vector2 = targets[0]
		if targets.size() > 1 and p.distance_to(target) < 450.0:
			targets.pop_front()
			target = targets[0]
		# Toward the next target, swinging from side to side in long bends, and never near the start.
		var swing := 0.9 * sin(s / 190.0 + ph1) + 0.45 * sin(s / 67.0 + ph2)
		var want := (target - p).normalized().rotated(swing)
		var from_start := p - Main.STORAGE_XZ
		if from_start.length() < KEEP_CLEAR + 200.0:
			want = want.lerp(from_start.normalized(), 1.0 - (from_start.length() - KEEP_CLEAR) / 200.0).normalized()
		heading = heading.lerp(want, 0.22).normalized()
		pts.append(Vector3(p.x, p.y, s))
		wid.append(HALF_WIDTH + 4.0 * sin(s / 97.0 + ph3) + 1.3 * sin(s / 31.0 + ph1))   # about 34 to 55 units across
		if (targets.size() == 1 and s > 400.0 and terrain.edge_dist(p.x, p.y) < Main.RIVER_CENTER + 1.0) or pts.size() > 8000:
			break
		p += heading * STEP
		s += STEP
	paths.append(pts)
	widths.append(wid)
	lengths.append(s)
	# Both ends meet the edge river, so the whole river lies at its level: one long stretch, no drops.
	stretches.append([{"from": 0.0, "to": s + 1.0, "level": LEVEL}])
	var length := s
	var n := pts.size()
	# Riffles in the long calm runs, clear of the dips.
	var rf := PackedFloat32Array()
	var at := rng.randf_range(RIFFLE_EVERY.x, RIFFLE_EVERY.y) * 0.6
	while at < length - 100.0:
		var clear := true
		for dp in dips:
			if int(dp["river"]) == r and absf(float(dp["s"]) - at) < RAPIDS + RIFFLE_LEN + 30.0:
				clear = false
		if clear:
			rf.append(at)
		at += rng.randf_range(RIFFLE_EVERY.x, RIFFLE_EVERY.y)
	riffles.append(rf)
	# How rough the water is at every point, worked out once.
	var rp := PackedFloat32Array()
	rp.resize(n)
	for i in n:
		var si := pts[i].z
		var v := 0.0
		var nd := next_dip(r, si)
		if not nd.is_empty():
			v = 1.0 - smoothstep(0.0, RAPIDS, float(nd["s"]) - si)
		for q in rf:
			var k := absf(si - q)
			if k < RIFFLE_LEN:
				v = maxf(v, 0.8 * (1.0 - smoothstep(RIFFLE_LEN * 0.4, RIFFLE_LEN, k)))
		rp[i] = v
	rough_pts.append(rp)

func add_dip(r: int, i: int, top: float, bottom: float) -> void:
	var pts: PackedVector3Array = paths[r]
	var a := pts[maxi(i - 1, 0)]
	var b := pts[mini(i + 1, pts.size() - 1)]
	var dir := Vector3(b.x - a.x, 0.0, b.y - a.y).normalized()
	dips.append({"river": r, "s": pts[i].z, "pos": Vector3(pts[i].x, top, pts[i].y), "dir": dir,
		"top": top, "bottom": bottom, "width": float((widths[r] as PackedFloat32Array)[i])})

# Files every path point in the lookup grid, in each square its reshaped ground reaches.
func index() -> void:
	for r in paths.size():
		var pts: PackedVector3Array = paths[r]
		for i in pts.size():
			var reach := float((widths[r] as PackedFloat32Array)[i]) + MARGIN + STEP
			var lo := Vector2i(floori((pts[i].x - reach) / CELL), floori((pts[i].y - reach) / CELL))
			var hi := Vector2i(floori((pts[i].x + reach) / CELL), floori((pts[i].y + reach) / CELL))
			for cx in range(lo.x, hi.x + 1):
				for cz in range(lo.y, hi.y + 1):
					var c := Vector2i(cx, cz)
					if not grid.has(c):
						grid[c] = []
					grid[c].append(Vector2i(r, i))

# Where (x, z) is relative to the nearest river: {} when no river is near, otherwise
# {"river", "d" (distance from the middle of the channel), "s" (how far along), "w" (half-width),
#  "level" (water level), "tangent" (downstream, flat), "center" (nearest point on the middle line)}.
func sample(x: float, z: float) -> Dictionary:
	var list = grid.get(Vector2i(floori(x / CELL), floori(z / CELL)))
	if list == null:
		return {}
	# The nearest path point first (cheap), then the exact nearest spot on the two segments either side of it.
	var q := Vector2(x, z)
	var near_d := INF
	var near_e := Vector2i(-1, -1)
	for e: Vector2i in list:
		var pt: Vector3 = paths[e.x][e.y]
		var dd := (pt.x - x) * (pt.x - x) + (pt.y - z) * (pt.y - z)
		if dd < near_d:
			near_d = dd
			near_e = e
	if near_e.x < 0:
		return {}
	var r := near_e.x
	var pts: PackedVector3Array = paths[r]
	var best_d := INF
	var best := {}
	for i in [near_e.y - 1, near_e.y]:
		if i < 0 or i + 1 >= pts.size():
			continue
		var a := Vector2(pts[i].x, pts[i].y)
		var b := Vector2(pts[i + 1].x, pts[i + 1].y)
		var ab := b - a
		var t := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var c := a + ab * t
		var d := q.distance_to(c)
		if d < best_d:
			best_d = d
			var wl: PackedFloat32Array = widths[r]
			var s := lerpf(pts[i].z, pts[i + 1].z, t)
			best = {"river": r, "d": d, "s": s, "w": lerpf(wl[i], wl[i + 1], t), "tangent": Vector3(ab.x, 0.0, ab.y).normalized(), "center": c, "i": i}
	if best.is_empty():
		return {}
	best["level"] = level_at(r, float(best["s"]))
	return best

func level_at(r: int, s: float) -> float:
	for st in stretches[r]:
		if s < float(st["to"]):
			return float(st["level"])
	return Main.RIVER_LEVEL

# The next dip downstream of s on river r, or {}.
func next_dip(r: int, s: float) -> Dictionary:
	var best := {}
	for dp in dips:
		if int(dp["river"]) == r and float(dp["s"]) >= s and (best.is_empty() or float(dp["s"]) < float(best["s"])):
			best = dp
	return best

# How rough the water is at s: 1 in the rapids just above a dip and in the middle of a riffle, 0 on calm water.
func rapids_at(r: int, s: float) -> float:
	var rp: PackedFloat32Array = rough_pts[r]
	var f := clampf(s / STEP, 0.0, float(rp.size() - 1))
	var i := mini(int(f), rp.size() - 2)
	return lerpf(rp[i], rp[i + 1], f - float(i))

# The ground at (x, z) with the river carved in, given the ground h0 there without it.
func carve(x: float, z: float, h0: float) -> float:
	var sm := sample(x, z)
	if sm.is_empty():
		return h0
	var d: float = sm["d"]
	var w: float = sm["w"]
	if d > w + MARGIN:
		return h0
	var level: float = sm["level"]
	var r: int = sm["river"]
	var s: float = sm["s"]
	# The bed: rounded, deepest in the middle and shallower over the riffles; a deeper pool below each dip,
	# and a lip at the top of each dip, level with the water, so each stretch holds its own water.
	var rough := rapids_at(r, s)
	var depth := DEPTH * (1.0 - 0.35 * rough)
	var bed := level - depth * (1.0 - 0.6 * pow(minf(d / w, 1.0), 2.0))
	for dp in dips:
		if int(dp["river"]) != r:
			continue
		var ds := s - float(dp["s"])
		if ds > -1.6 and ds <= 0.0:
			bed = maxf(bed, float(dp["top"]) - 0.35)   # the rocky lip, just under the water
		elif ds > 0.0 and ds < 12.0:
			bed -= 1.2 * (1.0 - ds / 12.0)   # the plunge pool
	var top := level + BANK
	var shaped: float
	if d < w:
		shaped = bed
	elif d < w + 2.5:
		shaped = lerpf(bed, top, smoothstep(w, w + 2.5, d))   # a short, gentle bank
	else:
		shaped = top + 0.25 * smoothstep(w + 2.5, w + 2.5 + FLOODPLAIN, d)   # the flat meadow beside it
	# Then back to the lie of the land: a broad, gentle valley where the land is higher, a low rise where lower.
	var out := w + 2.5 + FLOODPLAIN
	if d <= out:
		return shaped
	return lerpf(shaped, h0, smoothstep(out, w + MARGIN, d))

# The top layer of ground near a river: -1 when the river does not decide it (the biome's own ground,
# so grass grows right to the water's edge).
func surface(x: float, z: float) -> int:
	var sm := sample(x, z)
	if sm.is_empty():
		return -1
	var d: float = sm["d"]
	var w: float = sm["w"]
	if d > w + 1.6:
		return -1
	var rough := rapids_at(int(sm["river"]), float(sm["s"]))
	if d < w:
		return Blocks.GRAVEL if rough > 0.2 or terrain.patch_noise2.get_noise_2d(x, z) > 0.3 else Blocks.MUD
	# The water's edge: a pebbly shore beside rough water, otherwise the meadow comes right down to it.
	return Blocks.GRAVEL if rough > 0.2 or terrain.patch_noise2.get_noise_2d(x * 1.7, z * 1.7) > 0.45 else -1

# True near a river: nothing should be placed or grow here (trees, lakes, mounds, rocks...).
func near(x: float, z: float, margin: float = 4.0) -> bool:
	var sm := sample(x, z)
	return not sm.is_empty() and float(sm["d"]) < float(sm["w"]) + margin

# Kept for older saves of the water list; the long rivers no longer use flood-filled water.
func owns(body: Dictionary, x: float, z: float) -> bool:
	var sm := sample(x, z)
	if sm.is_empty() or int(sm["river"]) != int(body.get("river", -1)):
		return false
	var s: float = sm["s"]
	return s >= float(body.get("s_from", 0.0)) - 0.5 and s < float(body.get("s_to", 0.0)) + 0.5

# How fast the water flows here (downstream, flat). Zero outside the channel.
func flow_at(sm: Dictionary) -> Vector3:
	if sm.is_empty() or float(sm["d"]) > float(sm["w"]) + 0.5:
		return Vector3.ZERO
	var speed := 5.5 + 5.5 * rapids_at(int(sm["river"]), float(sm["s"]))   # the rapids and riffles run fast
	speed *= clampf(10.0 / maxf(float(sm["w"]), 3.0), 0.75, 1.4)   # faster where the channel narrows
	speed *= 1.0 - 0.4 * smoothstep(0.5, 1.0, float(sm["d"]) / float(sm["w"]))   # slower near the banks
	return (sm["tangent"] as Vector3) * speed
