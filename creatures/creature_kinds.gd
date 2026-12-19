class_name CreatureKinds
extends RefCounted

# Each kind of creature comes in a few real species, so the bugs of a far-off wood are not the ones at
# home. Where you are decides which you meet: every patch of land (about 120 units across) has a species
# of each kind that is common there, picked from what suits the biome and the kind of woodland
# (woodlands.gd), with now and then a stray of another. Round the spawn you always meet the familiar ones.
#
# A species is the same model recoloured (its colours turned round the colour wheel, made paler, darker,
# duller or richer), with its own size, toughness and speed. Recoloured meshes and materials are made
# once per species and shared; sculpted creatures change colour in their shader instead (species.gdshaderinc).
#   hue, sat, val   colour change: hue is added (0 to 1 round the wheel, only on coloured parts, so greys,
#                   blacks and whites stay), sat and val multiply
#   to_hue          instead of turning, every coloured part takes this hue (a red meadowhawk is red all over)
#   band            [from, to]: only colours with a hue in this range change (a beetle's shell, not its legs)
#   glow_only       only the glow changes colour (fireflies)
#   size, health, speed   multipliers
#   w               how common in each biome: forest, desert, highlands, tundra, swamp, savanna, plains
#   wood            extra weight in these kinds of woodland

const HOME := 300.0      # round the spawn, only the first species of each kind
const PATCH := 120.0     # the land is split into patches this big, each with its common species
const STRAY := 0.22      # share of creatures that are some other species that suits the place

const SPECIES := {
	"spider": [
		{"name": "Wolf spider", "w": [3.0, 0.5, 2.0, 0.5, 1.0, 1.0, 2.0]},
		{"name": "Sand wolf spider", "hue": 0.02, "sat": 0.5, "val": 1.55, "size": 0.9, "health": 0.85, "speed": 1.15,
			"w": [0.2, 3.0, 0.5, 0.0, 0.0, 3.0, 1.5]},
		{"name": "Fishing spider", "sat": 0.6, "val": 0.55, "size": 1.15, "health": 1.2, "speed": 1.05,
			"w": [0.5, 0.0, 0.3, 0.0, 4.0, 0.0, 0.2], "wood": {"Cypress bayou": 2.0, "Cypress swamp": 2.0, "Mangrove tangle": 2.0}},
		{"name": "Rusty wolf spider", "hue": -0.02, "sat": 1.6, "val": 1.1,
			"w": [1.0, 0.0, 0.5, 0.0, 0.0, 0.5, 0.5], "wood": {"Autumn maple wood": 4.0, "Oak woodland": 1.5, "Larch woods": 2.0}},
		{"name": "Frost spider", "sat": 0.15, "val": 1.25, "size": 0.95,
			"w": [0.0, 0.0, 1.5, 4.0, 0.0, 0.0, 0.0], "wood": {"Snow-laden firs": 2.0, "Spruce taiga": 2.0}},
		{"name": "Striped wolf spider", "hue": 0.08, "sat": 1.3, "val": 1.4, "size": 0.9, "speed": 1.1,
			"w": [1.0, 0.5, 0.5, 0.0, 0.5, 1.0, 2.0], "wood": {"Birch grove": 3.0, "Cherry blossom groves": 2.0}},
	],
	"beetle": [
		{"name": "Golden ground beetle", "w": [3.0, 0.0, 2.0, 0.5, 1.0, 1.0, 2.0]},
		{"name": "Violet ground beetle", "hue": 0.55, "val": 0.8, "band": [0.14, 0.42],
			"w": [1.5, 0.0, 1.0, 0.5, 0.5, 0.0, 0.5], "wood": {"Ancient grove": 3.0, "Spruce taiga": 1.5}},
		{"name": "Copper beetle", "hue": -0.13, "sat": 1.1, "band": [0.14, 0.42],
			"w": [1.0, 0.5, 1.0, 0.0, 0.0, 2.0, 1.0], "wood": {"Autumn maple wood": 3.0, "Oak woodland": 2.0}},
		{"name": "Black ground beetle", "sat": 0.2, "val": 0.4, "health": 1.15, "speed": 0.95,
			"w": [1.0, 0.0, 1.0, 2.0, 1.5, 0.0, 0.5]},
		{"name": "Darkling beetle", "hue": -0.1, "sat": 0.3, "val": 0.5, "size": 0.9, "speed": 0.9, "band": [0.14, 0.42],
			"w": [0.0, 4.0, 0.0, 0.0, 0.0, 2.0, 0.0]},
		{"name": "Tiger beetle", "hue": 0.32, "sat": 1.1, "val": 0.95, "band": [0.14, 0.42], "size": 0.85, "health": 0.8, "speed": 1.3,
			"w": [0.5, 0.5, 0.5, 0.0, 1.0, 0.5, 2.0], "wood": {"Birch grove": 2.0, "Hedgerow meadow": 2.0}},
	],
	"centipede": [
		{"name": "Redheaded centipede", "w": [3.0, 0.5, 1.5, 0.0, 1.0, 1.0, 1.0]},
		{"name": "Tiger centipede", "hue": 0.05, "val": 1.25,
			"w": [0.5, 2.0, 0.5, 0.0, 0.0, 3.0, 1.0]},
		{"name": "Blue-legged centipede", "to_hue": 0.6, "sat": 0.9, "val": 0.85, "band": [0.07, 0.2],
			"w": [0.5, 0.0, 0.5, 0.0, 3.0, 0.0, 0.0], "wood": {"Cypress bayou": 2.0, "Mangrove tangle": 2.0}},
		{"name": "Stone centipede", "sat": 0.55, "val": 0.75, "size": 0.8, "health": 0.8, "speed": 1.2,
			"w": [1.5, 0.0, 3.0, 2.0, 0.5, 0.0, 0.5]},
		{"name": "Desert giant centipede", "hue": 0.05, "sat": 0.6, "val": 1.4, "size": 1.2, "health": 1.25, "speed": 0.95,
			"w": [0.0, 3.0, 0.0, 0.0, 0.0, 1.0, 0.0]},
	],
	"dragonfly": [
		{"name": "Green darner", "w": [2.0, 0.0, 1.0, 0.0, 2.0, 1.0, 2.0]},
		{"name": "Red meadowhawk", "to_hue": 0.01, "sat": 1.3, "band": [0.2, 0.72], "size": 0.85, "speed": 1.1,
			"w": [1.0, 1.0, 1.0, 0.0, 0.5, 2.0, 2.0], "wood": {"Autumn maple wood": 3.0}},
		{"name": "Blue dasher", "to_hue": 0.58, "band": [0.2, 0.72],
			"w": [1.0, 0.0, 0.5, 0.0, 3.0, 0.5, 1.0]},
		{"name": "Golden-ringed dragonfly", "to_hue": 0.13, "sat": 1.2, "val": 1.1, "band": [0.2, 0.72], "size": 1.15, "health": 1.15,
			"w": [1.0, 0.5, 2.0, 0.0, 0.0, 1.0, 0.5]},
		{"name": "Emerald dragonfly", "to_hue": 0.4, "sat": 1.2, "val": 0.75, "band": [0.2, 0.72],
			"w": [2.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.5], "wood": {"Ancient grove": 2.0, "Spruce taiga": 2.0}},
	],
	"firefly": [
		{"name": "Eastern firefly", "w": [3.0, 0.0, 1.0, 0.0, 2.0, 1.0, 2.0]},
		{"name": "Amber firefly", "hue": -0.1, "glow_only": true,
			"w": [1.0, 0.0, 1.0, 0.0, 0.5, 2.0, 1.0], "wood": {"Autumn maple wood": 2.0}},
		{"name": "Blue ghost firefly", "hue": 0.35, "sat": 0.8, "glow_only": true, "size": 0.85,
			"w": [1.0, 0.0, 0.5, 0.0, 2.0, 0.0, 0.0], "wood": {"Ancient grove": 4.0, "Spruce taiga": 2.0, "Cypress bayou": 2.0}},
		{"name": "Pale firefly", "hue": 0.08, "sat": 0.7, "glow_only": true,
			"w": [1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0]},
	],
}

# Which species of `kind` lives at (x, z).
static func pick(m: Main, kind: String, x: float, z: float) -> int:
	var list: Array = SPECIES.get(kind, [])
	if list.size() < 2 or Vector2(x, z).distance_to(Main.STORAGE_XZ) < HOME:
		return 0
	var biome := m.terrain.biome_at(x, z)
	var wood := Woodlands.name_at(m.terrain, x, z, biome)
	var weights: Array = []
	var total := 0.0
	for s: Dictionary in list:
		var w := float((s["w"] as Array)[clampi(biome, 0, 6)])
		w *= float((s.get("wood", {}) as Dictionary).get(wood, 1.0))
		weights.append(w)
		total += w
	if total <= 0.0:
		return 0
	# The patch's common species, fixed by where the patch is; a stray now and then.
	var cell := Vector2i(floori(x / PATCH), floori(z / PATCH))
	var roll := float(hash(Vector3i(cell.x, cell.y, kind.hash())) % 100000) / 100000.0
	if randf() < STRAY:
		roll = randf()
	var r := roll * total
	for i in weights.size():
		r -= float(weights[i])
		if r <= 0.0 and float(weights[i]) > 0.0:
			return i
	return 0

static func info(kind: String, species: int) -> Dictionary:
	var list: Array = SPECIES.get(kind, [])
	return list[species] if species >= 0 and species < list.size() else {}

# A colour after the species' change. Coloured parts turn round the wheel; greys, blacks and whites only
# get lighter or darker.
static func recolour(c: Color, s: Dictionary) -> Color:
	var colourful := clampf(c.s * 1.8, 0.0, 1.0)
	var k := 1.0   # how much this colour changes at all
	if s.has("band"):
		var band: Array = s["band"]
		k = smoothstep(float(band[0]) - 0.04, float(band[0]), c.h) * (1.0 - smoothstep(float(band[1]), float(band[1]) + 0.04, c.h))
		k *= colourful
		if k <= 0.0:
			return c
	var h := c.h
	if s.has("to_hue"):
		h = fposmod(h + angle_difference(h * TAU, float(s["to_hue"]) * TAU) / TAU * colourful * k, 1.0)
	else:
		h = fposmod(h + float(s.get("hue", 0.0)) * colourful * k, 1.0)
	var sat := clampf(c.s * lerpf(1.0, float(s.get("sat", 1.0)), k), 0.0, 1.0)
	var v := clampf(c.v * lerpf(1.0, float(s.get("val", 1.0)), k), 0.0, 1.0)
	return Color.from_hsv(h, sat, v, c.a)

static var meshes := {}      # "mesh id:kind:species" -> recoloured mesh
static var mats := {}        # "material id:kind:species" -> recoloured material

static func recolour_mesh(mesh: Mesh, kind: String, species: int, s: Dictionary) -> Mesh:
	var am := mesh as ArrayMesh
	if am == null:
		return mesh
	var key := "%d:%s:%d" % [mesh.get_instance_id(), kind, species]
	if meshes.has(key):
		return meshes[key]
	var painted := false
	for i in am.get_surface_count():
		if am.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR:
			painted = true
	if not painted:
		meshes[key] = mesh   # nothing to recolour (a dragonfly's wings): no need to read it back from the graphics card
		return mesh
	var out := ArrayMesh.new()
	for i in am.get_surface_count():
		var arrays := am.surface_get_arrays(i)
		var cols = arrays[Mesh.ARRAY_COLOR]
		if cols is PackedColorArray and not (cols as PackedColorArray).is_empty():
			var pc: PackedColorArray = cols
			for k in pc.size():
				pc[k] = recolour(pc[k], s)
			arrays[Mesh.ARRAY_COLOR] = pc
		out.add_surface_from_arrays(am.surface_get_primitive_type(i), arrays)
		var sm := am.surface_get_material(i)
		if sm != null:
			out.surface_set_material(i, sm)
	meshes[key] = out
	return out

static func recolour_mat(mat: Material, kind: String, species: int, s: Dictionary, glow_only: bool) -> Material:
	var sm := mat as StandardMaterial3D
	if sm == null:
		return mat
	var key := "%d:%s:%d" % [mat.get_instance_id(), kind, species]
	if mats.has(key):
		return mats[key]
	var out := sm.duplicate() as StandardMaterial3D
	if not glow_only:
		out.albedo_color = recolour(sm.albedo_color, s)
	if sm.emission_enabled:
		var e := sm.emission
		out.emission = Color.from_hsv(fposmod(e.h + float(s.get("hue", 0.0)), 1.0), clampf(e.s * float(s.get("sat", 1.0)), 0.0, 1.0), e.v)
		if glow_only:
			out.albedo_color = Color.from_hsv(fposmod(sm.albedo_color.h + float(s.get("hue", 0.0)), 1.0), sm.albedo_color.s, sm.albedo_color.v, sm.albedo_color.a)
	mats[key] = out
	return out

# The species' version of a sculpted creature's material: the same shader told how to change the colours
# (species.gdshaderinc). Its baked mesh is left alone, so making a species is instant and it keeps its detail levels.
static func species_mat(mat: ShaderMaterial, kind: String, species: int, s: Dictionary) -> Material:
	var key := "%d:%s:%d" % [mat.get_instance_id(), kind, species]
	if mats.has(key):
		return mats[key]
	var out := mat.duplicate() as ShaderMaterial
	out.set_shader_parameter("species_on", true)
	out.set_shader_parameter("species_hue", float(s.get("hue", 0.0)))
	out.set_shader_parameter("species_to_hue", float(s["to_hue"]) if s.has("to_hue") else -1.0)
	out.set_shader_parameter("species_sat", float(s.get("sat", 1.0)))
	out.set_shader_parameter("species_val", float(s.get("val", 1.0)))
	var band: Array = s.get("band", [-1.0, 2.0])
	out.set_shader_parameter("species_band", Vector2(float(band[0]), float(band[1])))
	mats[key] = out
	return out

# A sculpted part (sculpt_rig.gd) takes its species from its materials; true when this mesh was one.
static func dress_sculpted(mi: MeshInstance3D, kind: String, species: int, s: Dictionary) -> bool:
	var tinted := false
	for i in mi.get_surface_override_material_count():
		var sm := mi.get_surface_override_material(i) as ShaderMaterial
		if sm != null and sm.has_meta("species_tint"):
			mi.set_surface_override_material(i, species_mat(sm, kind, species, s))
			tinted = true
	return tinted

# The kinds built in code (spiders and dragonflies) are recoloured on their shared meshes, which are read back from the
# graphics card and repainted vertex by vertex: tens of milliseconds for each species the first time it is met, out in
# the world. warm() makes every species' meshes while the game opens instead, on a model of each kind it then frees.
static func warm(parent: Node) -> void:
	for kind: String in ["spider", "dragonfly"]:
		var model: Node3D = SpiderModel.new() if kind == "spider" else DragonflyModel.new()
		parent.add_child(model)
		var list: Array = SPECIES[kind]
		for species in range(1, list.size()):
			var s: Dictionary = list[species]
			var glow_only := bool(s.get("glow_only", false))
			var stack: Array[Node] = [model]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				stack.append_array(n.get_children())
				var mi := n as MeshInstance3D
				if mi == null:
					continue
				if not glow_only and mi.mesh != null:
					recolour_mesh(mi.mesh, kind, species, s)
				if mi.material_override != null:
					recolour_mat(mi.material_override, kind, species, s, glow_only)
		model.free()

# Turns a freshly made creature into its species. Returns old material -> new, for scripts that keep a
# material of their own (the firefly's glow).
static func dress(c: Creature, kind: String, species: int) -> Dictionary:
	c.kind_species = species
	var s := info(kind, species)
	c.species_name = str(s.get("name", ""))
	if kind == "beetle" and c is Beetle and c.model != null:
		c.model.apply_species(species)
	var swapped := {}
	if species == 0 or s.is_empty():
		return swapped
	var glow_only := bool(s.get("glow_only", false))
	var stack: Array = [c]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var mi := n as MeshInstance3D
		if mi != null:
			if not glow_only and mi.mesh != null and not dress_sculpted(mi, kind, species, s):
				mi.mesh = recolour_mesh(mi.mesh, kind, species, s)
			if mi.material_override != null:
				var old := mi.material_override
				mi.material_override = recolour_mat(old, kind, species, s, glow_only)
				swapped[old] = mi.material_override
		var li := n as OmniLight3D
		if li != null:
			var lc := li.light_color
			li.light_color = Color.from_hsv(fposmod(lc.h + float(s.get("hue", 0.0)), 1.0), clampf(lc.s * float(s.get("sat", 1.0)), 0.0, 1.0), lc.v)
		for ch in n.get_children():
			stack.append(ch)
	# Size, toughness and speed.
	var size_k := float(s.get("size", 1.0))
	if absf(size_k - 1.0) > 0.01:
		if c.get("body_root") is Node3D:
			c.resize(c.size * size_k)
		elif c.get("model") is Node3D:
			(c.get("model") as Node3D).scale *= size_k
			c.hit_radius *= size_k
	var hp := float(s.get("health", 1.0))
	c.max_health *= hp
	c.health = c.max_health
	var sp := float(s.get("speed", 1.0))
	c.path_speed *= sp
	c.flee_speed *= sp
	if "wander_speed" in c:
		c.set("wander_speed", float(c.get("wander_speed")) * sp)
	return swapped
