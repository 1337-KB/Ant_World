class_name DebugTools
extends RefCounted

# Test helpers. The backslash key (\) teleports you to the next test spot (Shift+\ goes back): the start, grouped
# biome variants, the nearest lake shore and river, the nearest termite mound, the Great Mound, and a chunk corner far
# from the start (to test streaming). The world loads around you after the jump, and the ant waits
# on the spot until the ground under it is ready, so you will not fall through. Use these spots to
# check terrain edits, water, colonies and streaming after any big change.

var m: Main
var spots: Array = []
var current := -1

func setup(main: Main) -> void:
	m = main

func build_spots() -> void:
	spots.clear()
	spots.append({"name": "Start", "xz": Main.STORAGE_XZ})
	# The nearest long river (terrain/streams.gd), right after the start so Shift+\\ and \\ reach it fast.
	for rs in river_spots():
		spots.append(rs)
	var lake := nearest_lake()
	if lake.size() == 2:
		spots.append({"name": "Nearest lake shore", "xz": lake[0] + Vector2(float(lake[1]) + 4.0, 0.0)})
	# Meadows: the one by the start, and the nearest others.
	spots.append({"name": "Start glade", "xz": Vector2(Terrain.START_GLADE.x, Terrain.START_GLADE.y)})
	var other_glade := nearest_glade()
	if other_glade != Vector2.ZERO:
		spots.append({"name": "Nearest other glade", "xz": other_glade})
	var farm := nearest_farm()
	if farm != Vector2.ZERO:
		spots.append({"name": "Nearest corn field (scarecrow)", "xz": farm + Vector2(CornField.CLEAR - 3.0, 0.0)})
	var mound := nearest_mound()
	if not mound.is_empty():
		spots.append({"name": "Nearest termite mound", "xz": Vector2(float(mound["x"]), float(mound["z"])) + Vector2(float(mound["R"]) + 8.0, 0.0)})
	var great := m.terrain.mound_at_cell(Main.GREAT_CELL)
	if not great.is_empty():
		spots.append({"name": "Great Mound", "xz": Vector2(float(great["x"]), float(great["z"])) + Vector2(float(great["R"]) + 8.0, 0.0)})
	# The rival red ants' nest (rival.gd): just outside its doorway, so you face the way in.
	var rv: Rival = m.rival
	var door_xz := Vector2(cos(rv.door), sin(rv.door)) * (RedNest.R + 10.0)
	spots.append({"name": "Red ant nest", "xz": Vector2(rv.site.x, rv.site.z) + door_xz})
	var cap: Rival = m.dominion.capital
	if cap != null:
		var cap_door := Vector2(cos(cap.door), sin(cap.door)) * (RedNest.R + 10.0)
		spots.append({"name": "Rufa capital", "xz": Vector2(cap.site.x, cap.site.z) + cap_door})
	# Every other biome's ant colony (ant_colonies.gd): its capital.
	for d: Dominion in m.ant_colonies.list:
		if d == m.dominion or d.capital == null:
			continue
		var dc := d.capital
		spots.append({"name": "%s capital" % d.short(), "xz": Vector2(dc.site.x, dc.site.z) + Vector2(cos(dc.door), sin(dc.door)) * (RedNest.R + 10.0)})
	# The nearest spot of every biome, found by scanning outward from the start. The Output panel
	# also prints how much of the scanned world each biome covers.
	var nearest := {}
	var counts := {}
	var total := 0
	for ix in range(-70, 71):
		for iz in range(-70, 71):
			var p := Vector2(float(ix), float(iz)) * 60.0
			var b := m.terrain.biome_at(p.x, p.y)
			counts[b] = int(counts.get(b, 0)) + 1
			total += 1
			if b != Main.FOREST and (not nearest.has(b) or p.length() < (nearest[b] as Vector2).length()):
				nearest[b] = p
	for b in counts:
		print("[biome] %s: %.1f%% of the scanned area" % [Main.BIOME_NAMES[b], 100.0 * float(counts[b]) / float(total)])
	# A biome that is not within that area (the desert can be 6000 units out): a coarser search over the whole world.
	var biome_spots := {}
	for ix in range(-99, 100):
		for iz in range(-99, 100):
			var p := Vector2(float(ix), float(iz)) * 120.0
			var b := m.terrain.biome_at(p.x, p.y)
			consider_biome_spot(biome_spots, p, b)
			if b != Main.FOREST and not counts.has(b) and (not nearest.has(b) or p.length() < (nearest[b] as Vector2).length()):
				nearest[b] = p
	var variant_spots := grouped_biome_spots(biome_spots)
	variant_spots.reverse()
	for spot in variant_spots:
		spots.insert(1, spot)
	for b in nearest:
		spots.append({"name": "Nearest " + String(Main.BIOME_NAMES[b]), "xz": nearest[b]})
	var hills := nearest_hill()
	if hills != Vector2.ZERO:   # always true unless there is no plains at all
		spots.append({"name": "Nearest grass hill (top)", "xz": hills})
	for kind in [["skull", "bleached skull"], ["can", "rusty tin can"]]:
		var site := DesertLandmarks.find_nearest(m.content, kind[0], Main.STORAGE_XZ)
		if not site.is_empty():
			spots.append({"name": "Nearest " + kind[1], "xz": DesertLandmarks.viewpoint(site)})
		else:
			print("[desert] no %s found in the world" % kind[1])
	for kind in [["acacia", "weaver tree (acacia)"], ["baobab", "great baobab"]]:
		var site := SavannaLandmarks.find_nearest(m.content, kind[0], Main.STORAGE_XZ)
		if not site.is_empty():
			spots.append({"name": "Nearest " + kind[1], "xz": SavannaLandmarks.viewpoint(site)})
		else:
			print("[savanna] no %s found in the world" % kind[1])
	var circle := nearest_shrine(Main.HIGHLANDS)
	if circle != Vector3.INF:
		# Just outside the ring of stones, looking in at the altar (the Keeper waits inside). First in the list, so the
		# first press of the teleport key goes there.
		spots.insert(0, {"name": "Nearest highlands relic (stone circle)", "xz": Vector2(circle.x + circle.z + 6.0, circle.y)})
	else:
		print("[relic] no highlands stone circle found near the start")
	var valley := nearest_autumn_valley()
	if valley != Vector2.INF:
		# Out in one of its meadows, with the woods round it: first in the list, so the first press goes there.
		spots.insert(0, {"name": "Nearest Autumn valley (meadow)", "xz": valley})
	else:
		print("[woods] no Autumn valley found")
	for kind in [["hollow_log", "hollow log (forest)"], ["antler", "shed antler (tundra)"]]:
		var site := RareFinds.find_nearest(m.content, kind[0], Main.STORAGE_XZ)
		if not site.is_empty():
			spots.append({"name": "Nearest " + kind[1], "xz": RareFinds.viewpoint(site)})
		else:
			print("[rare] no %s found in the world" % kind[1])
	spots.append({"name": "River edge", "xz": Vector2(float(Main.HALF - Main.RIVER_WIDTH - 6), 0.0)})
	spots.append({"name": "Chunk corner far away", "xz": Vector2(640.0, 640.0)})

func consider_biome_spot(found: Dictionary, p: Vector2, biome: int) -> void:
	var terrain := m.terrain
	if not Woodlands.TYPES.has(biome):
		return
	var kind := Woodlands.name_at(terrain, p.x, p.y, biome)
	var distance := p.distance_squared_to(Main.STORAGE_XZ)
	if found.has(kind) and distance >= (found[kind] as Vector2).distance_squared_to(Main.STORAGE_XZ):
		return
	# Avoid isolated stands and biome borders so the surroundings show the intended variant.
	for offset in [Vector2(80, 0), Vector2(-80, 0), Vector2(0, 80), Vector2(0, -80)]:
		var q: Vector2 = p + offset
		if terrain.biome_at(q.x, q.y) != biome or Woodlands.name_at(terrain, q.x, q.y, biome) != kind:
			return
	if terrain.edge_dist(p.x, p.y) < Main.RIVER_WIDTH + 30.0 or terrain.near_pool(p.x, p.y, 1.3):
		return
	if terrain.streams != null and terrain.streams.near(p.x, p.y, 8.0):
		return
	if biome == Main.SWAMP and terrain.ground_height(p.x, p.y) < terrain.marsh_level() + 0.6:
		return
	found[kind] = p

func grouped_biome_spots(found: Dictionary) -> Array:
	var result := []
	for biome in [Main.DESERT, Main.FOREST, Main.SWAMP, Main.SAVANNA, Main.HIGHLANDS, Main.TUNDRA, Main.PLAINS]:
		for variant in Woodlands.TYPES[biome]:
			var kind: String = variant[0]
			if found.has(kind):
				result.append({"name": kind, "xz": found[kind]})
			else:
				print("[biome] no suitable %s test spot found" % kind)
	return result

# Spots on the bank of the river nearest the start: calm water where the leaf rafts wait, and a stretch
# of rapids.
func river_spots() -> Array:
	var st: Streams = m.terrain.streams
	if st == null or st.paths.is_empty():
		return []
	var best_r := -1
	var best_i := 0
	var best_d := INF
	for r in st.paths.size():
		var pts: PackedVector3Array = st.paths[r]
		for i in range(0, pts.size(), 2):
			var d := Vector2(pts[i].x, pts[i].y).distance_to(Main.STORAGE_XZ)
			if d < best_d:
				best_d = d
				best_r = r
				best_i = i
	var pts: PackedVector3Array = st.paths[best_r]
	var wl: PackedFloat32Array = st.widths[best_r]
	var bank := func(i: int) -> Vector2:
		i = clampi(i, 0, pts.size() - 2)
		var t := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].y - pts[i].y).normalized()
		return Vector2(pts[i].x, pts[i].y) + Vector2(-t.y, t.x) * (wl[i] + 4.0)
	var out: Array = []
	# Searches outward from the bend nearest the start, both ways along the river.
	var find_i := func(_from_s: float, test: Callable) -> int:
		for k in pts.size():
			for i in [best_i + k, best_i - k]:
				if i >= 0 and i < pts.size() - 1 and test.call(pts[i].z):
					return i
		return -1
	# Calm water near the start, where the rafts wait.
	var ci: int = find_i.call(1200.0, func(sv: float) -> bool: return st.rapids_at(best_r, sv) < 0.02)
	if ci >= 0:
		out.append({"name": "River: calm water (leaf rafts)", "xz": bank.call(ci)})
	# A riffle: fast water breaking white over rocks and gravel bars.
	var fi: int = find_i.call(600.0, func(sv: float) -> bool: return st.rapids_at(best_r, sv) > 0.75)
	if fi >= 0:
		out.append({"name": "River: rapids", "xz": bank.call(fi)})
	if out.is_empty():
		out.append({"name": "River", "xz": bank.call(best_i)})
	return out

# The closest tall grass hill: scans outward from the start for the nearest spot well above the plains.
func nearest_hill() -> Vector2:
	var best := Vector2.ZERO
	var best_d := INF
	var tallest := Vector2.ZERO
	var tallest_h := -INF
	for ix in range(-60, 61):
		for iz in range(-60, 61):
			var p := Vector2(float(ix), float(iz)) * 30.0
			if m.terrain.biome_at(p.x, p.y) != Main.PLAINS:
				continue
			var h := m.terrain.ground_height(p.x, p.y)
			if h > tallest_h:
				tallest_h = h
				tallest = p
			if h > Main.SURFACE_BASE + 8.0 and p.length() < best_d:
				best_d = p.length()
				best = p
	print("[hills] nearest hill spot: %s, tallest plains ground found: %.1f (base %.1f)" % [str(best), tallest_h, Main.SURFACE_BASE])
	return best if best_d < INF else tallest   # if no hill is tall enough, still go to the highest plains ground

# The closest corn field, found by checking the map squares around the start.
func nearest_farm() -> Vector2:
	var best := Vector2.ZERO
	var best_d := INF
	for cx in range(-8, 9):
		for cz in range(-8, 9):
			var s: Dictionary = m.terrain.farm_site(Vector2i(cx, cz))
			if s.is_empty():
				continue
			var p := Vector2(float(s["x"]), float(s["z"]))
			if p.length() < best_d:
				best_d = p.length()
				best = p
	return best

# The closest glade (other than the one by the start), found by checking the map squares around the start.
func nearest_glade() -> Vector2:
	var best := Vector2.ZERO
	var best_d := INF
	for cx in range(-6, 7):
		for cz in range(-6, 7):
			var s: Dictionary = m.terrain.glade_site(Vector2i(cx, cz))
			if s.is_empty() or Vector2(float(s["x"]), float(s["z"])).is_equal_approx(Vector2(Terrain.START_GLADE.x, Terrain.START_GLADE.y)):
				continue
			var p := Vector2(float(s["x"]), float(s["z"]))
			if p.length() < best_d:
				best_d = p.length()
				best = p
	return best

func nearest_lake() -> Array:
	var best := []
	var best_d := INF
	for cx in range(-4, 5):
		for cz in range(-4, 5):
			for lk in m.terrain.pools_at((float(cx) + 0.5) * Main.POOL_CELL, (float(cz) + 0.5) * Main.POOL_CELL):
				if lk.get("lake", false):
					var p := Vector2(float(lk["x"]), float(lk["z"]))
					if p.length() < best_d:
						best_d = p.length()
						best = [p, float(lk["radius"])]
	return best

func nearest_mound() -> Dictionary:
	var best := {}
	var best_d := INF
	for cx in range(-12, 13):
		for cz in range(-12, 13):
			var cell := Vector2i(cx, cz)
			if cell == Main.GREAT_CELL:
				continue
			var mc := m.terrain.mound_at_cell(cell)
			if mc.is_empty():
				continue
			var d := Vector2(float(mc["x"]), float(mc["z"])).length()
			if d < best_d:
				best_d = d
				best = mc
	return best

# Period key: a dragonfly appears high in front of you (awake even at night), for testing.
func force_dragonfly() -> void:
	var cam := m.ant.camera
	var spot := m.ant.global_position - cam.global_transform.basis.z * 20.0
	spot.y = m.terrain.ground_height(spot.x, spot.z) + 10.0
	var d := m.pop.spawn_dragonfly(spot)
	d.set_active(true)

# Semicolon key: a tunnel worm bursts out of the ground a few steps in front of you, for testing.
func force_worm() -> void:
	var cam := m.ant.camera
	var spot := m.ant.global_position - cam.global_transform.basis.z * 5.0 + m.ant.basis.y * 0.8
	m.pop.spawn_worm(spot)

# Slash key: a boss bursts out in front of you, cycling spider, beetle, centipede, worm, mantis, scorpion. For testing.
var boss_index := 0
func force_boss() -> void:
	var cam := m.ant.camera
	var spot := m.ant.global_position - cam.global_transform.basis.z * 14.0
	spot.y = m.terrain.ground_height(spot.x, spot.z) + 0.5
	var kinds := ["spider", "beetle", "centipede", "worm", "mantis", "scorpion"]
	var kind: String = kinds[boss_index % kinds.size()]
	boss_index += 1
	if kind == "worm":
		m.pop.spawn_worm(m.ant.global_position - cam.global_transform.basis.z * 6.0 + m.ant.basis.y * 0.8, true)
	else:
		m.pop.spawn_boss(kind, spot)

# The nearest relic shrine of a biome to the start, searched region by region in widening rings, as
# Vector3(x, z, radius), or Vector3.INF if there is none within reach.
# The nearest open meadow inside an "Autumn valley" wood (woodlands.gd valley_tree), with the wood's edge close by:
# ring by ring outward from the start, coarse, then the meadow spot nearest a wood edge within that patch.
func nearest_autumn_valley() -> Vector2:
	var t := m.terrain
	var valley := Woodlands.TYPES[Main.FOREST].map(func(e: Array) -> String: return e[0]).find("Autumn valley")
	if valley < 0:
		return Vector2.INF
	var start := Main.STORAGE_XZ
	for ring in range(1, 140):
		var r := float(ring) * 90.0
		var n := maxi(8, int(TAU * r / 90.0))
		for k in n:
			var a := TAU * float(k) / float(n)
			var p := start + Vector2(cos(a), sin(a)) * r
			if absf(p.x) > Main.HALF - 300 or absf(p.y) > Main.HALF - 300:
				continue
			if t.biome_at(p.x, p.y) != Main.FOREST or Woodlands.index_at(t, p.x, p.y, Main.FOREST) != valley:
				continue
			# In this valley wood: look round for a meadow spot that has woods within 50 units.
			for tries in 200:
				var q := p + Vector2(fmod(float(tries) * 37.0, 400.0) - 200.0, fmod(float(tries) * 53.0, 400.0) - 200.0)
				if t.char_a.get_noise_2d(q.x * 4.0 + 300.0, q.y * 4.0 - 900.0) < Woodlands.VALLEY_MEADOW + 0.15:
					continue
				if Woodlands.index_at(t, q.x, q.y, Main.FOREST) != valley or t.biome_at(q.x, q.y) != Main.FOREST:
					continue
				for d in [Vector2(50, 0), Vector2(-50, 0), Vector2(0, 50), Vector2(0, -50)]:
					var e: Vector2 = q + d
					if t.char_a.get_noise_2d(e.x * 4.0 + 300.0, e.y * 4.0 - 900.0) < Woodlands.VALLEY_MEADOW:
						print("[woods] Autumn valley meadow at (%.0f, %.0f), %.0f from the start" % [q.x, q.y, q.distance_to(start)])
						return q
	return Vector2.INF

func nearest_shrine(biome: int) -> Vector3:
	var here := m.stream.region_key(Main.STORAGE_XZ.x, Main.STORAGE_XZ.y)
	for r in 120:
		var best := Vector3.INF
		var best_d := INF
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue   # only the ring at distance r
				var sh = m.content.shrine_at(here + Vector2i(dx, dz))
				if sh == null or m.terrain.biome_at(sh.x, sh.y) != biome:
					continue
				var d := Vector2(sh.x, sh.y).distance_to(Main.STORAGE_XZ)
				if d < best_d:
					best_d = d
					best = sh
		if best != Vector3.INF:
			return best
	return Vector3.INF

func teleport(step: int) -> void:
	if spots.is_empty():
		build_spots()
	current = posmod(current + step, spots.size())
	var s: Dictionary = spots[current]
	var xz: Vector2 = s["xz"]
	if m.rafting != null and m.rafting.riding:
		m.rafting.end_ride()
	if m.rides != null and m.rides.creature != null:
		m.rides.dismount(false)
	var y := m.terrain.ground_height(xz.x, xz.y) + 3.0
	m.ant.global_position = Vector3(xz.x, y, xz.y)
	m.ant.velocity = Vector3.ZERO
	m.ui.show_spot("Test spot %d/%d: %s (%d, %d)" % [current + 1, spots.size(), s["name"], int(xz.x), int(xz.y)])

# Prints the closest mounds to the start in the Output panel, so you can walk straight to one.
func print_nearest_mounds() -> void:
	var found := []
	for cx in range(-12, 13):
		for cz in range(-12, 13):
			var mc := m.terrain.mound_at_cell(Vector2i(cx, cz))
			if not mc.is_empty():
				found.append(Vector2(float(mc["x"]), float(mc["z"])))
	found.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length() < b.length())
	print("Nearest termite mounds (x, z):")
	for i in mini(6, found.size()):
		print("  ", found[i].round(), "  distance ", int(found[i].length()))

# Prints the closest corn fields to the start in the Output panel, so you can walk straight to one.
func print_nearest_farms() -> void:
	var found := []
	for cx in range(-8, 9):
		for cz in range(-8, 9):
			var s: Dictionary = m.terrain.farm_site(Vector2i(cx, cz))
			if not s.is_empty():
				found.append(Vector2(float(s["x"]), float(s["z"])))
	found.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length() < b.length())
	print("Corn fields found: %d. Nearest (x, z):" % found.size())
	for i in mini(5, found.size()):
		print("  ", found[i].round(), "  distance ", int(found[i].length()))

func print_nearest_lakes() -> void:
	var found := []
	for cx in range(-4, 5):
		for cz in range(-4, 5):
			for lk in m.terrain.pools_at((float(cx) + 0.5) * Main.POOL_CELL, (float(cz) + 0.5) * Main.POOL_CELL):
				if lk.get("lake", false):
					found.append(Vector2(float(lk["x"]), float(lk["z"])))
	found.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length() < b.length())
	print("Nearest lakes (x, z):")
	for i in mini(5, found.size()):
		print("  ", found[i].round(), "  distance ", int(found[i].length()))

# ---------- What am I standing on? (Backspace) ----------

# For tracking down things you bump into but cannot see: lists everything solid within a few units of the ant, what
# it is, where it belongs, and whether anything of it is drawn (hidden, see-through, still fading in, or no mesh).
# Shown on screen, printed, and written to ghost_probe.txt in the project folder (and user://) so it can be sent on.
func probe_under() -> void:
	var a := m.ant
	var space := a.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 4.0
	q.shape = sphere
	q.transform = Transform3D(Basis(), a.global_position)
	q.exclude = [a.get_rid()]
	q.collide_with_areas = false
	var hits := space.intersect_shape(q, 32)
	var ray := PhysicsRayQueryParameters3D.create(a.global_position + Vector3.UP, a.global_position + Vector3.DOWN * 6.0, 0xFFFFFFFF, [a.get_rid()])
	var below := space.intersect_ray(ray)
	var lines := PackedStringArray()
	lines.append("Ant at %s, biome %d, day %d %s" % [str(a.global_position.snapped(Vector3.ONE * 0.1)), m.terrain.biome_at(a.global_position.x, a.global_position.z),
		m.atmos.day_count, str(Time.get_datetime_string_from_system())])
	if not below.is_empty():
		lines.append("Straight below: %s at %s" % [describe(below["collider"]), str((below["position"] as Vector3).snapped(Vector3.ONE * 0.1))])
	var seen := {}
	for h: Dictionary in hits:
		var c: Object = h["collider"]
		if c == null or seen.has(c.get_instance_id()):
			continue
		seen[c.get_instance_id()] = true
		lines.append("Near: " + describe(c))
	var text := "\n".join(lines)
	print("[ghost-probe]\n" + text)
	for path in ["res://ghost_probe.txt", "user://ghost_probe.txt"]:
		var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
		if f != null:
			f.seek_end()
			f.store_string(text + "\n\n")
			f.close()
	m.show_message("Probe: %d solid things near you. Written to ghost_probe.txt." % seen.size())

func describe(c: Object) -> String:
	var n := c as Node
	if n == null:
		return str(c)
	if n is StaticBody3D and n.get_parent() is MeshInstance3D and m.stream.chunk_nodes.values().has(n.get_parent()):
		return "terrain ground"
	# The thing it belongs to: the child of a region square, or of main.
	var item: Node = n
	var regions: Array = m.stream.region_nodes.values()
	while item.get_parent() != null and item.get_parent() != m and not regions.has(item.get_parent()):
		item = item.get_parent()
	var scr = item.get_script()
	var kind: String = item.get_class()
	if scr != null:
		kind = (scr as Script).get_global_name() if (scr as Script).get_global_name() != "" else (scr as Script).resource_path.get_file()
	var drawn := 0
	var hidden := 0
	var faded := 0
	var meshes := 0
	var stack: Array[Node] = [item]
	while not stack.is_empty():
		var x: Node = stack.pop_back()
		stack.append_array(x.get_children())
		var g := x as GeometryInstance3D
		if g == null:
			continue
		meshes += 1
		if not g.is_visible_in_tree():
			hidden += 1
		elif g.transparency > 0.9 or (m.stream.uses_appear(g) and float(g.get_instance_shader_parameter("appear")) < 0.1):
			faded += 1
		else:
			drawn += 1
	var where := "region" if regions.has(item.get_parent()) else "main"
	var pos := (item as Node3D).global_position if item is Node3D else Vector3.ZERO
	var shapes := PackedStringArray()
	for ch in n.get_children():
		var cs := ch as CollisionShape3D
		if cs != null and cs.shape != null:
			var bb := cs.shape.get_debug_mesh().get_aabb()
			shapes.append("%s%s %s" % [cs.shape.get_class().trim_suffix("Shape3D"), " (off)" if cs.disabled else "", str(bb.size.snapped(Vector3.ONE * 0.1))])
	var metas := PackedStringArray()
	for k in n.get_meta_list():
		metas.append(str(k))
	return "%s (%s, body %s) in %s at %s: %d meshes, %d drawn, %d hidden, %d see-through; shapes [%s]; meta [%s]; process %s" % [kind, item.name,
		n.name, where, str(pos.snapped(Vector3.ONE * 0.1)), meshes, drawn, hidden, faded, ", ".join(shapes), ", ".join(metas), "on" if n.can_process() else "off"]
