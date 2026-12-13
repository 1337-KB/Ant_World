class_name Farm
extends RefCounted

# Garden beds. Place a bed, plant a crop in it (press E next to it), keep it watered and harvest it.
# Crops grow only while the bed has water. Water drains slowly, so you have to come back with a full load.
#
# Keys: [E] next to a bed plants, waters or harvests. [,] (comma) chooses which crop to plant.

const CROPS := {
	"mushroom": {
		"label": "Food mushrooms", "seed": {"sugar": 3}, "grow": 90.0, "thirst": 0.10,
		"yield": "sugar", "amount": 12, "cap": Color(0.42, 0.16, 0.11), "stem": Color(0.86, 0.83, 0.74),
	},
	"moss": {
		"label": "Fiber moss", "seed": {"fiber": 3}, "grow": 60.0, "thirst": 0.07,
		"yield": "fiber", "amount": 15, "cap": Color(0.3, 0.62, 0.22), "stem": Color(0.22, 0.5, 0.18),
	},
	"crystal_bloom": {
		"label": "Crystal bloom", "seed": {"crystal": 1}, "grow": 150.0, "thirst": 0.16,
		"yield": "crystal", "amount": 4, "cap": Color(0.6, 0.55, 1.0), "stem": Color(0.4, 0.35, 0.85),
	},
	"fungus": {
		"label": "Underground fungus", "seed": {"fiber": 3, "sugar": 2}, "grow": 120.0, "thirst": 0.10,
		"yield": "sugar", "amount": 16, "cap": Color(0.76, 0.72, 0.62), "stem": Color(0.9, 0.86, 0.73),
	},
}
const ORDER := ["mushroom", "moss", "crystal_bloom", "fungus"]
const WATER_MAX := 30.0        # how much water a bed holds
const WATER_PER_TEND := 15.0   # taken from you each time you water it
const RANGE := 4.5

static var chosen := 0         # which crop you plant next

# ---------- Visual ----------

static func build_visual(p: Placeable, size: Vector3) -> void:
	# A log raised bed full of tilled soil (furniture_model.gd). The soil darkens when it is watered.
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.2, 0.13, 0.08)
	soil.vertex_color_use_as_albedo = true
	soil.vertex_color_is_srgb = true
	soil.roughness = 1.0
	p.farm_soil_mat = soil
	var top := FurnitureModel.build_bed(p, size, soil)
	p.crop_node = Node3D.new()
	p.crop_node.position.y = top
	p.add_child(p.crop_node)
	p.farm_label = Label3D.new()
	p.farm_label.font_size = 36
	p.farm_label.pixel_size = 0.012
	p.farm_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	p.farm_label.no_depth_test = true
	p.farm_label.position = Vector3(0, size.y * 0.5 + 0.9, 0)
	p.add_child(p.farm_label)
	refresh_visual(p)

static func mat(c: Color, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m

static var wine_meshes: Array = [null, null]
static var wine_mat: StandardMaterial3D = null

# A food mushroom (wine cap): a white stem with a thick split ring and a broad wine-red cap, smooth and a
# little uneven, with grey-violet gills. stage 1 is a ripe one, its cap opened flatter and faded at the rim.
static func wine_cap_mesh(stage: int) -> ArrayMesh:
	if wine_meshes[stage] != null:
		return wine_meshes[stage]
	var b := Flora.Builder.new()
	var stem := Color(0.86, 0.83, 0.74)
	var open := float(stage)
	FloraModels.stipe(b, Vector3.ZERO, 0.45, 0.075, 0.06, stem, 1.3,
		func(a: float, t: float, c: Color) -> Color: return c.darkened(0.05 * absf(sin(a * 11.0 + t * 4.0))).lerp(Color(0.32, 0.24, 0.17), smoothstep(0.15, 0.0, t) * 0.7))
	# The ring, split into cogs on its underside.
	FloraModels.lathe(b, Vector3.ZERO, [[0.062, 0.36, stem], [0.1, 0.35, stem], [0.12, 0.32, stem.darkened(0.05)], [0.1, 0.3, stem.darkened(0.12)]], 14,
		func(a: float, t: float) -> Vector2: return Vector2(1.0 + 0.12 * absf(sin(a * 4.0)) * t, 0.0))
	var wine := Color(0.42, 0.16, 0.11)
	var rim := Color(0.58, 0.38, 0.26)
	var paint := func(a: float, t: float, c: Color) -> Color:
		var blot := 0.06 * sin(a * 3.0 + t * 7.0) + 0.04 * sin(a * 7.0 - t * 5.0)
		return c.lerp(rim, smoothstep(0.75, 0.25, t) * (0.25 + 0.35 * open)).darkened(blot)
	FloraModels.cap(b, Vector3(0, 0.45, 0), 0.3 + 0.03 * open, 0.2 - 0.06 * open, Color(0.46, 0.4, 0.42), wine, 1.0, paint,
		func(a: float, t: float) -> Vector2: return Vector2(1.0 + 0.04 * sin(a * 2.0 + 1.0) + 0.025 * sin(a * 5.0), 0.0))
	wine_meshes[stage] = b.build()
	return wine_meshes[stage]

static func wine_cap_material() -> StandardMaterial3D:
	if wine_mat == null:
		wine_mat = StandardMaterial3D.new()
		wine_mat.vertex_color_use_as_albedo = true
		wine_mat.vertex_color_is_srgb = true
		wine_mat.roughness = 0.75
	return wine_mat

# Rebuilds the plants to match how far along the crop is.
static func refresh_visual(p: Placeable) -> void:
	if p.crop_node == null:
		return
	for c in p.crop_node.get_children():
		c.queue_free()
	var wet := p.farm_water > 0.0
	p.farm_soil_mat.albedo_color = Color(0.3, 0.22, 0.17) if wet else Color(0.62, 0.48, 0.36)   # times the soil's own colour
	if p.crop == "":
		p.farm_label.text = "Empty bed"
		return
	var info: Dictionary = CROPS[p.crop]
	var prog := clampf(p.growth, 0.0, 1.0)
	var ripe := prog >= 1.0
	var size: Vector3 = Crafting.RECIPES["garden_bed"]["size"]
	var count := 5
	var rng := RandomNumberGenerator.new()
	rng.seed = p.get_instance_id()
	for i in count:
		var a := TAU * float(i) / float(count) + rng.randf() * 0.5
		var r := 0.0 if i == 0 else size.x * 0.28
		var pos := Vector3(cos(a) * r, 0, sin(a) * r)
		var s := lerpf(0.25, 1.0, prog) * rng.randf_range(0.85, 1.15)
		add_plant(p.crop_node, p.crop, pos, s, info, ripe)
	var state := "RIPE, press E to harvest" if ripe else "%d%%" % roundi(prog * 100.0)
	if p.farm_paused and not ripe:
		state = "needs an underground bed"
	elif not wet and not ripe:
		state = "thirsty, press E to water"
	p.farm_label.text = "%s\n%s" % [info["label"], state]
	p.farm_label.modulate = Color(1.0, 0.9, 0.4) if ripe else (Color(0.6, 0.85, 1.0) if wet else Color(1.0, 0.6, 0.45))

static func add_plant(parent: Node3D, crop: String, pos: Vector3, s: float, info: Dictionary, ripe: bool) -> void:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	match crop:
		"fungus":
			for k in 3:
				var mound := MeshInstance3D.new()
				var mesh := SphereMesh.new()
				mesh.radius = 0.12 * s
				mesh.height = 0.16 * s
				mound.mesh = mesh
				mound.material_override = mat(Color(info["cap"]).lerp(Color(info["stem"]), float(k) * 0.3))
				var angle := TAU * float(k) / 3.0
				mound.position = Vector3(cos(angle) * 0.1 * s, 0.08 * s, sin(angle) * 0.1 * s)
				n.add_child(mound)
		"mushroom":
			# Wine caps, the mushroom people grow in garden beds: a burgundy-brown cap that pales with age.
			var mi := MeshInstance3D.new()
			mi.mesh = wine_cap_mesh(1 if ripe else 0)
			mi.material_override = wine_cap_material()
			mi.scale = Vector3.ONE * s
			mi.rotation.y = float(parent.get_child_count()) * 2.4
			n.add_child(mi)
		"moss":
			for k in 4:
				var tuft := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.0
				cm.bottom_radius = 0.09 * s
				cm.height = 0.5 * s
				tuft.mesh = cm
				tuft.material_override = mat(Color(info["cap"]).lerp(Color(0.5, 0.8, 0.3), float(k) * 0.12))
				var ta := TAU * float(k) / 4.0
				tuft.position = Vector3(cos(ta) * 0.1 * s, 0.25 * s, sin(ta) * 0.1 * s)
				tuft.rotation = Vector3(sin(ta) * 0.35, 0, -cos(ta) * 0.35)
				n.add_child(tuft)
		"crystal_bloom":
			for k in 3:
				var cr := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.0
				cm.bottom_radius = 0.1 * s
				cm.height = (0.55 - float(k) * 0.12) * s
				cm.radial_segments = 5
				cr.mesh = cm
				cr.material_override = mat(info["cap"], 1.8 if ripe else 0.4)
				var ca := TAU * float(k) / 3.0
				cr.position = Vector3(cos(ca) * 0.1 * s, 0.28 * s, sin(ca) * 0.1 * s)
				cr.rotation = Vector3(sin(ca) * 0.3, 0, -cos(ca) * 0.3)
				n.add_child(cr)

# ---------- Growth ----------

const ASH_TIME := 180.0      # how long a dressing of wood ash keeps a bed growing faster
const ASH_SPEED := 1.75     # and how much faster
const FUNGUS_DEPTH := 2.0

static func underground(p: Placeable) -> bool:
	var pos := p.global_position
	if pos != p.farm_ground_position:
		p.farm_ground_position = pos
		p.farm_underground = pos.y <= p.farm_main.terrain.ground_height(pos.x, pos.z) - FUNGUS_DEPTH
	return p.farm_underground

static func tick(p: Placeable, delta: float) -> void:
	if p.crop == "":
		return
	var paused := p.crop == "fungus" and not underground(p)
	if paused != p.farm_paused:
		p.farm_paused = paused
		refresh_visual(p)
	if paused:
		return
	var info: Dictionary = CROPS[p.crop]
	var ash_t := float(p.stock.get("ash_t", 0.0))
	if ash_t > 0.0:
		p.stock["ash_t"] = maxf(0.0, ash_t - delta)
		delta *= ASH_SPEED   # wood ash: potash and lime, so the crop grows faster for a while
	var changed := false
	if p.farm_water > 0.0:
		p.farm_water = maxf(0.0, p.farm_water - float(info["thirst"]) * delta * p.farm_main.progression.farm_water_rate())
		if p.growth < 1.0:
			var before := int(p.growth * 8.0)
			p.growth = minf(1.0, p.growth + delta / float(info["grow"]))
			if int(p.growth * 8.0) != before or p.growth >= 1.0:
				changed = true
		if p.farm_water <= 0.0:
			changed = true
	if changed:
		refresh_visual(p)

# ---------- Tending ----------

static func nearest_bed(m: Main) -> Placeable:
	var best: Placeable = null
	var best_d := RANGE
	for c in Registry.of("placeables"):
		if not is_instance_valid(c):
			continue   # already freed: check before casting
		var p := c as Placeable
		if p == null or p.type != "garden_bed":
			continue
		var d := m.ant.global_position.distance_to(p.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best

static func cycle(m: Main) -> void:
	chosen = (chosen + 1) % ORDER.size()
	# The crop's picture, name and cost show in the middle of the crosshair (vital_arcs.gd).
	m.show_message("Press E at an empty bed to plant it.")

static func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k in cost:
		parts.append("%d %s" % [int(cost[k]), str(k)])
	return ", ".join(parts)

# Plants, waters or harvests the bed. Returns true if it did something (or explained why not).
static func tend(m: Main, p: Placeable) -> void:
	if p.crop == "":
		var crop: String = ORDER[chosen]
		var seed_info: Dictionary = CROPS[crop]
		if crop == "fungus" and not underground(p):
			m.show_message("Underground fungus needs a garden bed at least 2 units below the surface.")
			return
		var cost: Dictionary = seed_info["seed"]
		for k in cost:
			if m.ant.carried(k) < float(cost[k]):
				m.show_message("Planting %s needs %s on you. Press [,] to pick another seed." % [seed_info["label"], cost_text(cost)])
				return
		for k in cost:
			m.ant.set_carried(k, m.ant.carried(k) - float(cost[k]))
		p.crop = crop
		p.growth = 0.0
		refresh_visual(p)
		m.show_message("Planted %s. Water the bed so it grows (E again)." % seed_info["label"])
		return
	var info: Dictionary = CROPS[p.crop]
	if p.growth >= 1.0:
		var kind: String = info["yield"]
		var room := int(m.ant.carry_cap(kind) - m.ant.carried(kind))
		var remaining := int(p.stock.get("farm_harvest_left", m.progression.farm_yield(int(info["amount"]))))
		var n := mini(remaining, room)
		if n <= 0:
			m.show_message("You cannot carry any more %s. Store some first." % kind)
			return
		m.ant.set_carried(kind, m.ant.carried(kind) + float(n))
		remaining -= n
		if remaining > 0:
			p.stock["farm_harvest_left"] = remaining
			m.show_message("Harvested %d %s. %d remains in the bed." % [n, kind, remaining])
			return
		p.stock.erase("farm_harvest_left")
		var reward := m.progression.farm_harvested(p.crop)
		p.crop = ""
		p.growth = 0.0
		p.farm_paused = false
		refresh_visual(p)
		var message := "Harvested %d %s." % [n, kind]
		if reward != "":
			message += " " + reward + "."
		m.show_message(message)
		return
	if int(m.ant.inventory.get("ash", 0)) > 0 and float(p.stock.get("ash_t", 0.0)) <= 0.0:
		# A dressing of wood ash: it grows faster for a while. One at a time; more would only sour the soil.
		m.ant.inventory["ash"] = int(m.ant.inventory["ash"]) - 1
		p.stock["ash_t"] = ASH_TIME
		m.show_message("You dug wood ash into the bed. %s grows faster for the next few minutes." % info["label"])
		return
	if p.farm_water >= WATER_MAX - 1.0:
		m.show_message("The bed is already wet. %s is %d%% grown." % [info["label"], roundi(p.growth * 100.0)])
		return
	var give := minf(WATER_PER_TEND, minf(m.ant.water, WATER_MAX - p.farm_water))
	if give < 1.0:
		m.show_message("You have no water on you. Drink at a pool first (hold F).")
		return
	m.ant.water -= give
	p.farm_water += give
	refresh_visual(p)
	m.show_message("Watered the bed.")
