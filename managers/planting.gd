class_name Planting
extends Node

# Collecting seeds and planting them, so you can design the ground the way you want.
#
# Pulling up: walk up to a wildflower, fern, mushroom, clover, moss, bush, acorn or patch of grass and the label
# says "[E] pull up". Press E and it comes up and you keep its seeds (spores for mushrooms, ferns and moss; an acorn
# grows an oak). A bush takes a few bites. What you pull up stays gone (ground_cover.gd).
#
# Planting: press Shift+T to take out your seeds. [1-9] or the mouse wheel picks which, left click plants one where
# you aim, right click pulls up something you planted (you get the seed back). A planted seed starts as a sprout and
# grows to full size: a flower in about a minute, a bush in a few, an oak in ten. Sown grass comes up at once.
# Planted things are kept in the save and are rebuilt with the land around them, just like the wild ones, and they
# burn like the wild ones too.

const REACH := 9.0
const PULL_REACH := 1.3          # how close a plant must be to the spot you aim at
const PULL_FROM := 5.0           # and how far that spot can be from you
const BUSH_BITES := 3            # presses of E to chew through a bush
const SPORE_KINDS := [10, 12, 13, 14, 15, 16, 17, 18]   # moss, mushrooms and fern: spores, not seeds
const NO_SEED := [23, 24]        # leaf litter and twigs
const ACORN := 25
const BUSHES := [20, 21, 27]     # flora bushes: the small bush, dry shrub and hedge bush
const SOLID_FLORA := [7, 8, 28]  # barrel cactus (also in bloom) and saguaro: solid, planted with a body
const GRASS_RADIUS := 1.3        # how much ground one grass seed sows
const GROW := {"flower": 60.0, "spore": 45.0, "bush": 150.0, "shrub": 200.0, "oak": 600.0}

var m: Main
var on := false
var seeds := {}                  # seed kind -> how many: "f<flora id>", "grass", "shrub" or "oak"
var chosen := 0
var records := {}                # id -> {"kind", "pos", "yaw", "s", "t"}
var by_region := {}              # region key -> [id]
var nodes := {}                  # id -> the planted thing, while its region is loaded
var growing := {}                # id -> true for planted things still growing
var next_id := 1
var lock := false
var bites := 0
var bite_target = null   # the bush being chewed (untyped: it may be freed with its land)
var preview: MeshInstance3D
var preview_kind := ""
var hint := ""
var hint_t := 0.0
static var flora_mats := {}

func setup(main: Main) -> void:
	m = main
	preview = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.75
	tm.outer_radius = 1.0
	preview.mesh = tm
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_color = Color(0.6, 1.0, 0.5, 0.6)
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview.material_override = pm
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview.visible = false
	m.add_child(preview)

# The game's own clock, in seconds since the world began, so growing carries on across saves.
func clock() -> float:
	return (float(m.atmos.day_count) + m.atmos.day_time) * Main.DAY_LENGTH

# ---------- Seed kinds ----------

static func seed_of_flora(id: int) -> String:
	if NO_SEED.has(id):
		return ""
	if id == ACORN:
		return "oak"
	return "f%d" % id

static func label(kind: String) -> String:
	match kind:
		"grass": return "Grass seed"
		"shrub": return "Bush cutting"
		"oak": return "Acorn"
	var id := int(kind.substr(1))
	var name: String = Flora.NAMES[id]
	if SPORE_KINDS.has(id):
		return name.capitalize() + " spores"
	return name.capitalize() + " seeds"

static func grow_class(kind: String) -> String:
	match kind:
		"shrub", "oak", "grass":
			return kind
	var id := int(kind.substr(1))
	if BUSHES.has(id):
		return "bush"
	if SPORE_KINDS.has(id):
		return "spore"
	return "flower"

func owned() -> Array:
	var out: Array = []
	for k in seeds:
		if int(seeds[k]) > 0:
			out.append(k)
	out.sort()
	return out

func add_seeds(kind: String, n: int) -> void:
	seeds[kind] = int(seeds.get(kind, 0)) + n
	m.show_message("+%d %s" % [n, label(kind).to_lower()])

# ---------- Mode and controls ----------

func toggle() -> void:
	on = not on
	lock = true
	if on:
		m.building.build_mode = false
		m.crafting.deselect()
		if m.mould != null:
			m.mould.on = false
		if m.paint != null:
			m.paint.on = false
		if owned().is_empty() and m.ant.role == 1:
			m.show_message("Planting. You have no seeds, and soldiers can't gather them: a worker pulls up plants for seeds.")
		elif owned().is_empty():
			m.show_message("Planting. You have no seeds yet: press E at a flower, bush, mushroom or grass to pull it up and keep its seeds.")
		else:
			m.show_message("Planting. [1-9] or mouse wheel: choose seeds, left click: plant, right click: pull up what you planted. [Shift+T] put away.")

func select(n: int) -> void:
	var list := owned()
	if n >= 0 and n < list.size():
		chosen = n

func wheel(up: bool) -> void:
	var list := owned()
	if list.is_empty():
		return
	chosen = (chosen + (1 if up else -1) + list.size()) % list.size()

func current() -> String:
	var list := owned()
	if list.is_empty():
		return ""
	chosen = clampi(chosen, 0, list.size() - 1)
	return list[chosen]

# The seeds in your hand show as a picture in the middle of the crosshair (vital_arcs.gd), so
# this only lists the controls.
func hud_text() -> String:
	var t := "\nPLANTING   "
	if owned().is_empty():
		t += "no seeds: press E at a plant to pull it up and keep its seeds"
	else:
		t += "[Left click] plant   [Right click] pull up   [Wheel or 1-9] change seeds   [Shift+T] put away"
	if hint != "":
		t += "\n" + hint
	return t

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	hint_t -= delta
	if hint_t <= 0.0:
		hint = ""
	grow_step()
	if on and (m.building.build_mode or m.crafting.held_type() != "" or (m.mould != null and m.mould.on) or (m.paint != null and m.paint.on)):
		on = false
	if not on:
		preview.visible = false
		return
	var hit = aim()
	preview.visible = hit != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if hit != null:
		preview.global_position = (hit as Vector3) + Vector3(0, 0.08, 0)
		var r := GRASS_RADIUS if current() == "grass" else 0.6
		preview.scale = Vector3(r, 1.0, r)

func aim():
	var cam := m.ant.camera
	return m.world.raycast(cam.global_position, -cam.global_transform.basis.z, REACH)

# A mouse click while planting.
func click(left: bool) -> void:
	var hit = aim()
	if hit == null:
		return
	var p: Vector3 = hit
	if not left:
		var id := nearest_planted(p, 1.6)
		if id < 0:
			m.show_message("Nothing you planted there.")
			return
		var kind: String = records[id]["kind"]
		remove(id)
		add_seeds(kind, 1)
		return
	var kind := current()
	if kind == "":
		m.show_message("You have no seeds. Press E at a plant to pull it up and keep its seeds.")
		return
	if m.water.water_surface_at(p + Vector3(0, 0.3, 0)) > -1.0e8:
		m.show_message("Seeds will not grow under water.")
		return
	seeds[kind] = int(seeds[kind]) - 1
	if kind == "grass":
		sow_grass(p)
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var rec := {"kind": kind, "pos": p, "yaw": rng.randf() * TAU, "s": rng.randf_range(0.85, 1.15), "t": clock()}
	var id := next_id
	next_id += 1
	records[id] = rec
	var key := m.stream.region_key(p.x, p.z)
	if not by_region.has(key):
		by_region[key] = []
	(by_region[key] as Array).append(id)
	spawn(id)

# Grass is sown straight into the ground: the wild grass system grows it there from now on (hill_grass.gd).
func sow_grass(p: Vector3) -> void:
	var r := ceili(GRASS_RADIUS)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var cell := GroundCover.cell_of(p.x, p.z) + Vector2i(dx, dz)
			if (Vector2(cell) + Vector2(0.5, 0.5)).distance_to(Vector2(p.x, p.z)) <= GRASS_RADIUS:
				m.cover.cells[cell] = GroundCover.GRASSED
	m.cover.turf_to(p, GRASS_RADIUS, Blocks.GRASS)
	m.hill_grass.invalidate_area(p, GRASS_RADIUS + 1.0)

# ---------- The planted things ----------

func spawn(id: int) -> void:
	var rec: Dictionary = records[id]
	var kind: String = rec["kind"]
	var p: Vector3 = rec["pos"]
	var key := m.stream.region_key(p.x, p.z)
	if not m.stream.region_nodes.has(key):
		return   # the land there is not loaded; it is planted when it is (region)
	var node: Node3D = null
	var rng := RandomNumberGenerator.new()
	rng.seed = id
	match kind:
		"shrub":
			node = m.content.add_shrub(p.x, p.z, rng, true)
		"oak":
			node = Trees.place(m.content, p.x, p.z, rng, "oak")
		_:
			var fid := int(kind.substr(1))
			if not flora_mats.has(fid):
				flora_mats[fid] = Flora.make_material(fid, Main.GRASS_FADE_START, Main.GRASS_FADE_END)
			var mi := MeshInstance3D.new()
			mi.mesh = Flora.get_mesh(fid)
			mi.material_override = flora_mats[fid]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.stream.region_node(key).add_child(mi)
			mi.global_position = Vector3(p.x, m.terrain.ground_height(p.x, p.z) - 0.1, p.z)
			mi.rotation.y = float(rec["yaw"])
			if SOLID_FLORA.has(fid) or BUSHES.has(fid):
				mi.set_meta("leafy", true)
			node = mi
	if node == null:
		return
	node.set_meta("planted", id)
	nodes[id] = node
	node.set_meta("base_scale", node.scale * float(rec["s"]))
	growing[id] = true
	grow_one(id)

# How far along a planted thing is, 0 (just planted) to 1 (fully grown).
func grown(id: int) -> float:
	var rec: Dictionary = records[id]
	var g: float = GROW.get(grow_class(rec["kind"]), 60.0)
	return clampf((clock() - float(rec["t"])) / g, 0.0, 1.0)

func grow_one(id: int) -> void:
	var n = nodes.get(id)   # untyped: it may have been freed with its land
	if n == null or not is_instance_valid(n):
		growing.erase(id)
		return
	var k := grown(id)
	n.scale = (n.get_meta("base_scale") as Vector3) * lerpf(0.18, 1.0, k * k * (3.0 - 2.0 * k))
	if k >= 1.0:
		growing.erase(id)

var grow_t := 0.0
func grow_step() -> void:
	grow_t -= get_process_delta_time()
	if grow_t > 0.0:
		return
	grow_t = 0.25
	for id in growing.keys():
		grow_one(id)

func nearest_planted(p: Vector3, within: float) -> int:
	var best := -1
	var best_d := within
	for id in nodes:
		var n = nodes[id]   # untyped: it may have been freed with its land
		if not is_instance_valid(n):
			continue
		var d := Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length()
		if d < best_d:
			best_d = d
			best = id
	return best

func remove(id: int) -> void:
	var rec: Dictionary = records.get(id, {})
	if rec.is_empty():
		return
	var n = nodes.get(id)
	if n != null and is_instance_valid(n):
		Registry.remove(n, "plants")
		Registry.remove(n, "bushes")
		(n as Node).queue_free()
	nodes.erase(id)
	growing.erase(id)
	records.erase(id)
	var key := m.stream.region_key((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
	if by_region.has(key):
		(by_region[key] as Array).erase(id)

# Fire took a planted bush or tree (plant_burn.gd, through ground_cover.gd).
func forget(n: Node3D) -> void:
	var id := int(n.get_meta("planted", -1))
	if records.has(id):
		var rec: Dictionary = records[id]
		records.erase(id)
		nodes.erase(id)
		growing.erase(id)
		var key := m.stream.region_key((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
		if by_region.has(key):
			(by_region[key] as Array).erase(id)

# Fire burns planted flowers in a circle. Returns how many went.
func remove_in(center: Vector3, radius: float) -> int:
	var gone: Array = []
	for id in nodes:
		var n = nodes[id]   # untyped: it may have been freed with its land
		if not is_instance_valid(n) or n.is_in_group("plants") or Registry.of("plants").has(n):
			continue   # bushes and trees burn on their own (plant_burn.gd)
		var d := Vector2(n.global_position.x - center.x, n.global_position.z - center.z).length()
		if d <= radius:
			gone.append(id)
	for id in gone:
		remove(id)
	return gone.size()

# The ground under something you planted rose (smoothing or filling): remember where it stands now.
func moved(id: int, to: Vector3) -> void:
	if records.has(id):
		records[id]["pos"] = to

# Ground was dug away (content.gd wake_pickups): anything you planted that is now standing on nothing comes
# loose, and you get its seed back rather than leaving it hanging in the air.
func uproot_unsupported(center: Vector3, radius: float) -> void:
	var gone: Array = []
	for id in nodes:
		var n = nodes[id]
		if not is_instance_valid(n):
			continue
		var p: Vector3 = (n as Node3D).global_position
		if Vector2(p.x - center.x, p.z - center.z).length() > radius + 1.5:
			continue
		var below: Vector3 = p - (n as Node3D).global_transform.basis.y * 0.3
		if m.world.sample_density(below) <= 0.0 and m.world.sample_density(p - Vector3(0, 0.3, 0)) <= 0.0:
			gone.append(id)
	for id in gone:
		var rec: Dictionary = records.get(id, {})
		if rec.has("kind"):
			add_seeds(String(rec["kind"]), 1)
		var n = nodes.get(id)
		if n != null and is_instance_valid(n):
			Effects.dust(m, (n as Node3D).global_position, 0.4, Color(0.42, 0.33, 0.24))
		remove(id)

# A region of land was built: put back what you planted there (content.gd).
func region(job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	for id in by_region.get(key, []):
		if not nodes.has(id) or not is_instance_valid(nodes[id]):
			spawn(id)

# ---------- Pulling plants up ----------

# The plant E would pull up near a spot: a wild flower (decor), a bush, or grass. {kind, label, pos, ...} or empty.
func pull_target(p: Vector3) -> Dictionary:
	var best := {}
	var best_d := PULL_REACH
	# Bushes, wild or planted.
	for n in Registry.of("bushes"):
		if not is_instance_valid(n):
			continue
		var b := n as Node3D
		if b == null or not b.has_meta("seed_kind"):
			continue
		var d := Vector2(b.global_position.x - p.x, b.global_position.z - p.z).length() - float(b.get_meta("bush_r", 1.5)) * 0.6
		if d < best_d:
			best_d = maxf(d, 0.0)
			best = {"type": "bush", "node": b, "kind": "shrub", "pos": b.global_position + Vector3(0, 1.4, 0)}
	# Planted flowers and acorn sprouts.
	for id in nodes:
		var n = nodes[id]   # untyped: it may have been freed with its land
		if not is_instance_valid(n) or Registry.of("plants").has(n):
			continue
		var d := Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length()
		if d < best_d * 0.7:
			best_d = d / 0.7
			best = {"type": "planted", "id": id, "kind": records[id]["kind"], "pos": n.global_position + Vector3(0, 0.8, 0)}
	# Wild flowers, ferns, mushrooms, acorns and the small bushes.
	for decor in m.stream.decor_sets:
		if decor.has("bodies") or not decor.has("species"):
			continue
		var kind := seed_of_flora(int(decor["species"]))
		if kind == "":
			continue
		var rect: Rect2 = decor["rect"]
		if not rect.grow(PULL_REACH).has_point(Vector2(p.x, p.z)):
			continue
		var pos: Array = decor["pos"]
		var hidden: Array = decor["hidden"]
		for i in pos.size():
			if hidden[i] == 1:
				continue
			var q: Vector3 = pos[i]
			var d := Vector2(q.x - p.x, q.z - p.z).length()
			if d < best_d * 0.7:
				best_d = d / 0.7
				best = {"type": "decor", "decor": decor, "i": i, "kind": kind, "pos": q + Vector3(0, 0.8, 0)}
	if best.is_empty() and on and m.cover.has_grass(p.x, p.z):   # grass only while you have your seeds out
		best = {"type": "grass", "kind": "grass", "pos": p + Vector3(0, 0.5, 0)}
	return best

# E at a plant: pull it up and keep its seeds. True if E was used.
func pull(t: Dictionary) -> bool:
	if t.is_empty() or m.ant.role == 1:
		return false   # soldiers do not gather seeds; workers do
	if t.has("node") and not is_instance_valid(t["node"]):
		return false   # the bush went with its land as you walked on
	match String(t["type"]):
		"bush":
			var b: Node3D = t["node"]
			if bite_target != b:
				bite_target = b
				bites = 0
			bites += 1
			if bites < BUSH_BITES:
				m.show_message("Chewing through the bush... (%d/%d)" % [bites, BUSH_BITES])
				Effects.dust(m, b.global_position + Vector3(0, 0.6, 0), 0.6, Color(0.3, 0.45, 0.2))
				return true
			bite_target = null
			if b.has_meta("planted"):
				remove(int(b.get_meta("planted")))
			else:
				m.cover.plants[GroundCover.plant_key(b.global_position.x, b.global_position.z)] = GroundCover.GONE
				Registry.remove(b, "plants")
				Registry.remove(b, "bushes")
				b.queue_free()
			Effects.dust(m, b.global_position + Vector3(0, 0.6, 0), 1.2, Color(0.3, 0.45, 0.2))
			add_seeds("shrub", 2)
			m.journal.plant_pulled("shrub")
		"planted":
			var id: int = t["id"]
			var kind: String = records[id]["kind"]
			var full := grown(id) >= 1.0
			remove(id)
			add_seeds(kind, 2 if full else 1)
			m.journal.plant_pulled(kind)
		"decor":
			var decor: Dictionary = t["decor"]
			var i: int = t["i"]
			var q: Vector3 = decor["pos"][i]
			decor["hidden"][i] = 1
			(decor["mm"] as MultiMesh).set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), q))
			m.cover.pulled[GroundCover.plant_key(q.x, q.z)] = true
			Effects.dust(m, q + Vector3(0, 0.3, 0), 0.5, Color(0.4, 0.33, 0.25))
			add_seeds(String(t["kind"]), 1 if String(t["kind"]) == "oak" else 2)
			m.journal.plant_pulled(String(t["kind"]))
		"grass":
			var p: Vector3 = t["pos"]
			m.cover.clear(p, 1.0, false)
			Effects.dust(m, p, 0.6, Color(0.35, 0.45, 0.2))
			add_seeds("grass", 1)
	return true

# ---------- Saving ----------

func save_state() -> Dictionary:
	var list: Array = []
	for id in records:
		var r: Dictionary = records[id]
		list.append([id, r["kind"], r["pos"], r["yaw"], r["s"], r["t"]])
	return {"seeds": seeds.duplicate(), "planted": list, "next": next_id}

func restore_state(d: Dictionary) -> void:
	seeds = (d.get("seeds", {}) as Dictionary).duplicate()
	next_id = int(d.get("next", 1))
	for e in d.get("planted", []):
		var id: int = e[0]
		records[id] = {"kind": e[1], "pos": e[2], "yaw": e[3], "s": e[4], "t": e[5]}
		var key := m.stream.region_key((e[2] as Vector3).x, (e[2] as Vector3).z)
		if not by_region.has(key):
			by_region[key] = []
		(by_region[key] as Array).append(id)
