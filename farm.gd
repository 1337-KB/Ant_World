class_name Farm
extends RefCounted

# Garden beds. Place a bed, plant a crop in it (press E next to it), keep it watered and harvest it.
# Crops grow only while the bed has water. Water drains slowly, so you have to come back with a full load.
#
# Keys: [E] next to a bed plants, waters or harvests. [,] (comma) chooses which crop to plant.

const CROPS := {
	"mushroom": {
		"label": "Food mushrooms", "seed": {"sugar": 3}, "grow": 90.0, "thirst": 0.10,
		"yield": "sugar", "amount": 12, "cap": Color(0.85, 0.35, 0.25), "stem": Color(0.92, 0.88, 0.78),
	},
	"moss": {
		"label": "Fiber moss", "seed": {"fiber": 3}, "grow": 60.0, "thirst": 0.07,
		"yield": "fiber", "amount": 15, "cap": Color(0.3, 0.62, 0.22), "stem": Color(0.22, 0.5, 0.18),
	},
	"crystal_bloom": {
		"label": "Crystal bloom", "seed": {"crystal": 1}, "grow": 150.0, "thirst": 0.16,
		"yield": "crystal", "amount": 4, "cap": Color(0.6, 0.55, 1.0), "stem": Color(0.4, 0.35, 0.85),
	},
}
const ORDER := ["mushroom", "moss", "crystal_bloom"]
const WATER_MAX := 30.0        # how much water a bed holds
const WATER_PER_TEND := 15.0   # taken from you each time you water it
const RANGE := 4.5

static var chosen := 0         # which crop you plant next

# ---------- Visual ----------

static func build_visual(p: Placeable, size: Vector3) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.3, 0.16)
	wood.roughness = 0.9
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.2, 0.13, 0.08)
	soil.roughness = 1.0
	p.farm_soil_mat = soil
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y * 0.8, size.z)
	base.mesh = bm
	base.material_override = soil
	base.position.y = -size.y * 0.1
	p.add_child(base)
	var t := size.y * 0.16
	for s in [Vector3(0, 0, size.z * 0.5 - t * 0.5), Vector3(0, 0, -size.z * 0.5 + t * 0.5)]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(size.x, size.y * 0.5, t)
		rail.mesh = rm
		rail.material_override = wood
		rail.position = Vector3(s.x, size.y * 0.15, s.z)
		p.add_child(rail)
	for s in [Vector3(size.x * 0.5 - t * 0.5, 0, 0), Vector3(-size.x * 0.5 + t * 0.5, 0, 0)]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(t, size.y * 0.5, size.z - t * 2.0)
		rail.mesh = rm
		rail.material_override = wood
		rail.position = Vector3(s.x, size.y * 0.15, 0)
		p.add_child(rail)
	p.crop_node = Node3D.new()
	p.crop_node.position.y = size.y * 0.3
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

# Rebuilds the plants to match how far along the crop is.
static func refresh_visual(p: Placeable) -> void:
	if p.crop_node == null:
		return
	for c in p.crop_node.get_children():
		c.queue_free()
	var wet := p.farm_water > 0.0
	p.farm_soil_mat.albedo_color = Color(0.13, 0.09, 0.06) if wet else Color(0.27, 0.18, 0.1)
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
	if not wet and not ripe:
		state = "thirsty, press E to water"
	p.farm_label.text = "%s\n%s" % [info["label"], state]
	p.farm_label.modulate = Color(1.0, 0.9, 0.4) if ripe else (Color(0.6, 0.85, 1.0) if wet else Color(1.0, 0.6, 0.45))

static func add_plant(parent: Node3D, crop: String, pos: Vector3, s: float, info: Dictionary, ripe: bool) -> void:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	match crop:
		"mushroom":
			var stem := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.07 * s
			cm.bottom_radius = 0.1 * s
			cm.height = 0.45 * s
			stem.mesh = cm
			stem.material_override = mat(info["stem"])
			stem.position.y = 0.22 * s
			n.add_child(stem)
			var cap := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.3 * s
			sm.height = 0.38 * s
			cap.mesh = sm
			cap.material_override = mat(info["cap"])
			cap.position.y = 0.48 * s
			n.add_child(cap)
			if ripe:
				for k in 3:
					var dot := MeshInstance3D.new()
					var dm := SphereMesh.new()
					dm.radius = 0.04
					dm.height = 0.08
					dot.mesh = dm
					dot.material_override = mat(Color(1, 0.95, 0.85))
					var da := TAU * float(k) / 3.0
					dot.position = Vector3(cos(da) * 0.15 * s, 0.62 * s, sin(da) * 0.15 * s)
					n.add_child(dot)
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

static func tick(p: Placeable, delta: float) -> void:
	if p.crop == "":
		return
	var info: Dictionary = CROPS[p.crop]
	var changed := false
	if p.farm_water > 0.0:
		p.farm_water = maxf(0.0, p.farm_water - float(info["thirst"]) * delta)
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
	var info: Dictionary = CROPS[ORDER[chosen]]
	m.show_message("Seed: %s (costs %s). Press E at an empty bed to plant." % [info["label"], cost_text(info["seed"])])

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
		var n := mini(int(info["amount"]), room)
		if n <= 0:
			m.show_message("You cannot carry any more %s. Store some first." % kind)
			return
		m.ant.set_carried(kind, m.ant.carried(kind) + float(n))
		p.crop = ""
		p.growth = 0.0
		refresh_visual(p)
		m.show_message("Harvested %d %s." % [n, kind])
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
