class_name GroundCover
extends Node

# What grows on the ground, where you have changed it. The world's grass, flowers, bushes and trees come from its seed
# and are rebuilt the same every time you come back, so anything you burn, pull up or plant is remembered here and laid
# over the rebuilt scenery:
#   - cells: one per square unit of ground. CLEARED means nothing grows there any more (burnt or pulled up), so the
#     grass blades, flowers and meadow tufts that would stand there are left out. Burnt ground is also turned from turf
#     to plain soil in the terrain itself, so it looks bare, and stays that way for good.
#   - plants: bushes and trees by where they stand: BURNT (a charred trunk is left, a bush is gone) or GONE.
# Planting (seeds you collect) is in planting.gd; it also clears cells it plants in, so the wild grass does not grow
# through your garden.

const CLEARED := 1
const GRASSED := 2               # grass you sowed yourself, wherever it is (see planting.gd)
const BURNT := "burnt"
const GONE := "gone"
const TURF := [Blocks.GRASS, Blocks.MEADOW, Blocks.DRY_GRASS]

static var current: GroundCover  # so burning plants can report in without a path to main

var m: Main
var cells := {}                  # Vector2i (square unit) -> CLEARED or GRASSED
var plants := {}                 # plant key (see plant_key) -> BURNT or GONE
var pulled := {}                 # single wild flowers, ferns and mushrooms you pulled up, by plant key

func setup(main: Main) -> void:
	m = main
	current = self

static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x), floori(z))

func state_at(x: float, z: float) -> int:
	return int(cells.get(cell_of(x, z), 0))

func is_cleared(x: float, z: float) -> bool:
	return state_at(x, z) == CLEARED

# A bush's or tree's key: where it stands, to a quarter unit, so the same plant is found again when rebuilt.
static func plant_key(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x * 4.0), roundi(z * 4.0))

# ---------- Burning and clearing ----------

# Fire burns the ground cover in a circle: grass and flowers go for good, and the turf under them turns to soil.
# Returns how much it burnt (grass-covered squares plus flowers), which is what feeds the fire.
func burn(center: Vector3, radius: float) -> int:
	var burnt := clear(center, radius, true)
	return burnt

# Clears a circle of ground cover. With to_soil the turf becomes plain soil (fire); pulling plants up leaves the turf.
func clear(center: Vector3, radius: float, to_soil: bool) -> int:
	var count := 0
	var r := ceili(radius)
	var c := cell_of(center.x, center.z)
	var changed := false
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var cell := c + Vector2i(dx, dz)
			var mid := Vector2(cell) + Vector2(0.5, 0.5)
			if mid.distance_to(Vector2(center.x, center.z)) > radius:
				continue
			if int(cells.get(cell, 0)) == CLEARED:
				continue
			if has_grass(mid.x, mid.y):
				count += 1
			cells[cell] = CLEARED
			changed = true
	count += hide_flora(center, radius)
	if m.planting != null:
		count += m.planting.remove_in(center, radius)   # flowers you planted burn too
	if changed:
		m.hill_grass.invalidate_area(center, radius)
		if to_soil:
			turf_to(center, radius, Blocks.DIRT)
	return count

# How much there is to burn round a point: grass-covered squares and flowers. Changes nothing.
func fuel(center: Vector3, radius: float) -> int:
	var count := m.dig.fuel_near(center, radius)
	var r := ceili(radius)
	var c := cell_of(center.x, center.z)
	for dx in range(-r, r + 1, 2):
		for dz in range(-r, r + 1, 2):
			var mid := Vector2(c + Vector2i(dx, dz)) + Vector2(0.5, 0.5)
			if mid.distance_to(Vector2(center.x, center.z)) <= radius and has_grass(mid.x, mid.y):
				count += 1
	return count

# Whether grass grows at a spot: the wild grass of grassy ground you have not cleared, or grass you sowed.
func has_grass(x: float, z: float) -> bool:
	var st := state_at(x, z)
	if st == GRASSED:
		return true
	if st == CLEARED:
		return false
	return TURF.has(m.terrain.surface_kind(x, z)) and m.content.inland(x, z)

# Hides the flowers, ferns and meadow tufts in a circle (not pebbles or solid cacti). Returns how many.
func hide_flora(center: Vector3, radius: float) -> int:
	var count := 0
	for decor in m.stream.decor_sets:
		var rect: Rect2 = decor["rect"]
		if not rect.grow(radius + 1.0).has_point(Vector2(center.x, center.z)) or decor.has("bodies"):
			continue
		var mm: MultiMesh = decor["mm"]
		var pos: Array = decor["pos"]
		var hidden: Array = decor["hidden"]
		for i in pos.size():
			if hidden[i] == 1:
				continue
			var p: Vector3 = pos[i]
			if Vector2(p.x - center.x, p.z - center.z).length() > radius:
				continue
			hidden[i] = 1
			count += 1
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), p))
	return count

# Scenery rebuilt over ground you cleared stays cleared (content.gd calls this for every new set of flowers or tufts).
func recheck_decor(decor: Dictionary) -> void:
	if (cells.is_empty() and pulled.is_empty()) or decor.has("bodies"):
		return
	var rect: Rect2 = decor["rect"]
	var any := not pulled.is_empty()
	for cx in range(floori(rect.position.x), floori(rect.end.x)):
		for cz in range(floori(rect.position.y), floori(rect.end.y)):
			if cells.has(Vector2i(cx, cz)):
				any = true
				break
		if any:
			break
	if not any:
		return
	var mm: MultiMesh = decor["mm"]
	var pos: Array = decor["pos"]
	var hidden: Array = decor["hidden"]
	for i in pos.size():
		var p: Vector3 = pos[i]
		if hidden[i] == 0 and (cells.has(cell_of(p.x, p.z)) or pulled.has(plant_key(p.x, p.z))):
			hidden[i] = 1
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), p))

# Changes the turf at the surface in a circle to another ground (soil when burnt, grass when sown), in the terrain itself,
# so it is saved with the rest of your changes to the ground.
func turf_to(center: Vector3, radius: float, mat: int) -> void:
	var w := m.world
	var dirty := {}
	var r := ceili(radius)
	var cx := floori(center.x)
	var cz := floori(center.z)
	for x in range(cx - r, cx + r + 1):
		for z in range(cz - r, cz + r + 1):
			if Vector2(x - center.x, z - center.z).length() > radius + 0.5:
				continue
			var gh := floori(m.terrain.ground_height(x, z))
			for y in range(gh - 3, gh + 3):
				var cpos := World.world_to_chunk(x, y, z)
				var chunk := w.get_chunk(cpos)
				if chunk == null:
					continue
				var l := World.world_to_local(x, y, z)
				var cur := chunk.get_material(l.x, l.y, l.z)
				var want := mat
				if mat == Blocks.DIRT and not TURF.has(cur):
					continue   # only turf burns to soil
				if mat != Blocks.DIRT and cur != Blocks.DIRT and not TURF.has(cur):
					continue   # grass only takes on soil and turf
				if cur == want or chunk.get_density(l.x, l.y, l.z) <= 0.0:
					continue
				chunk.set_voxel(l.x, l.y, l.z, chunk.get_density(l.x, l.y, l.z), want)
				dirty[cpos] = true
	if dirty.is_empty():
		return
	var list: Array = dirty.keys()
	# The meshes either side of a chunk edge read across it, so their neighbours are redrawn too.
	var around := {}
	for c in list:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for dy in range(-1, 2):
					var n: Vector3i = c + Vector3i(dx, dy, dz)
					if w.chunks.has(n):
						around[n] = true
	m.stream.mark_edited(list)
	m.stream.queue_remesh(around.keys(), center)

# ---------- Bushes and trees ----------

# A burnt or uprooted plant, remembered by where it stands.
func note_plant(n: Node3D, state: String) -> void:
	if n.has_meta("planted") and m.planting != null:
		m.planting.forget(n)   # one you planted: its record goes
		return
	if not n.has_meta("cover_key"):
		return
	plants[n.get_meta("cover_key")] = state

# Called for every bush and tree as it is built: one you burnt or pulled up is put back the way you left it.
func check_plant(n: Node3D, x: float, z: float) -> void:
	var key := plant_key(x, z)
	n.set_meta("cover_key", key)
	if plants.has(key):
		apply_plant.call_deferred(n, String(plants[key]))   # once its branches and leaves are added

# n is left untyped: this runs a frame later, and by then the land (and the plant) may have been
# unloaded as you walked on. A freed node can't be passed through a typed parameter.
func apply_plant(plant, state: String) -> void:
	if not is_instance_valid(plant):
		return
	var n := plant as Node3D
	Registry.remove(n, "plants")
	Registry.remove(n, "bushes")
	if state == GONE:
		n.queue_free()
		return
	n.set_meta("burnt", true)
	var bare := true
	for c in n.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.has_meta("leafy") or mi.mesh is SphereMesh or (mi.mesh is CylinderMesh and (mi.mesh as CylinderMesh).top_radius < 0.05):
				mi.visible = false
			else:
				mi.material_override = PlantBurn.charcoal()
				bare = false
	if bare:
		n.queue_free()   # a bush burns away completely

# ---------- Saving ----------

func save_state() -> Dictionary:
	var flat := PackedInt32Array()
	for c in cells:
		flat.append(c.x)
		flat.append(c.y)
		flat.append(int(cells[c]))
	return {"cells": flat, "plants": plants.duplicate(), "pulled": pulled.keys()}

func restore_state(d: Dictionary) -> void:
	var flat: PackedInt32Array = d.get("cells", PackedInt32Array())
	for i in range(0, flat.size() - 2, 3):
		cells[Vector2i(flat[i], flat[i + 1])] = flat[i + 2]
	plants = (d.get("plants", {}) as Dictionary).duplicate()
	for k in d.get("pulled", []):
		pulled[k] = true
