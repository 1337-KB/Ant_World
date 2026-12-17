class_name Gathering
extends Node

# Picking things up by hand. When a resource pile (pickup.gd) or a small find (find.gd: dew, crumbs,
# aphids) is within reach, a glowing ring shows under it and a label above it says what it is and
# "[E] pick up". Press E to take as much as you can carry (a soldier, who carries no food, eats sugar on
# the spot instead). Nothing is picked up by just walking over it.

const EXTRA_REACH := 0.6     # a little more than the old automatic reach, so E is easy to hit
const LABELS := {
	"sugar": "Sugar", "pebble": "Pebbles", "fiber": "Leaf fiber", "silk": "Spider silk", "resin": "Resin",
	"crystal": "Cave crystal", "relic": "Biome relic", "glow": "Firefly glow", "shell": "Pearl shell",
	"berry": "Elderberries (purple dye)", "petal": "Buttercup petals (yellow dye)", "ochre": "Red ochre (red dye)",
	"woad": "Woad (blue dye)", "chalk": "Chalk (white dye)", "charcoal": "Charcoal (black dye)", "henna": "Henna (orange dye)", "ash": "Wood ash (feeds a garden bed)",
	"scent": "Termite scent (Shift+Z to wear it in a mound)",
}

var m: Main
var target: Node3D = null    # what E would pick up right now
var plant_target := {}       # or the plant E would pull up (planting.gd)
var plant_t := 0.0
var label: Label3D
var ring: MeshInstance3D
var spin := 0.0

func setup(main: Main) -> void:
	m = main
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0016
	label.font_size = 30
	label.outline_size = 10
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.modulate = Color(1.0, 0.97, 0.85)
	label.visible = false
	add_child(label)
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.82
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.95, 0.7, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	add_child(ring)

func reach() -> float:
	return Ant.PICKUP_RANGE * m.ant.stat("pickup") + EXTRA_REACH

func _process(delta: float) -> void:
	var ant := m.ant
	target = null
	if ant == null or ant.controls_locked:
		hide_marker()
		return
	var center := ant.global_position + ant.basis.y * 0.4 * Ant.BODY_SCALE
	var best := reach()
	for node in Registry.of("pickups"):
		var p := node as Pickup
		if p == null or p.amount <= 0:
			continue
		var d := p.global_position.distance_to(center)
		if d < best:
			best = d
			target = p
	for node in Registry.of("finds"):
		var f := node as Find
		if f == null or not f.ready_to_give():
			continue
		var d := f.global_position.distance_to(center)
		if d < best:
			best = d
			target = f
	if target == null:
		plant_t -= delta
		if plant_t <= 0.0:
			plant_t = 0.12
			plant_target = {}
			var cam := ant.camera
			var hit = m.world.raycast(cam.global_position, -cam.global_transform.basis.z, Planting.PULL_FROM + 4.0)
			if hit != null and (hit as Vector3).distance_to(ant.global_position) < Planting.PULL_FROM and ant.role != 1:   # soldiers do not gather seeds
				plant_target = m.planting.pull_target(hit)
		if plant_target.is_empty():
			hide_marker()
			return
		var kind: String = plant_target["kind"]
		var what := Planting.label(kind)
		var name := "Grass" if kind == "grass" else ("Bush" if kind == "shrub" else ("Acorn" if kind == "oak" else String(Flora.NAMES[int(kind.substr(1))]).capitalize()))
		label.text = "%s\n[E] pull up (%s)" % [name, what.to_lower()]
		label.visible = true
		label.global_position = (plant_target["pos"] as Vector3) + Vector3(0, 0.6, 0)
		ring.visible = false
		return
	plant_target = {}
	var size := 0.4
	var text := ""
	if target is Pickup:
		var p := target as Pickup
		size = float(Pickup.KINDS[p.kind]["size"])
		var name: String = LABELS.get(p.kind, p.kind.capitalize())
		text = "%s  x%d\n[E] pick up" % [name, p.amount]
		if ant.carry_cap(p.kind) <= 0.0:
			text = "%s  x%d\n%s" % [name, p.amount, "[E] eat" if p.kind == "sugar" else "your class cannot carry this"]
		elif ant.carried(p.kind) >= ant.carry_cap(p.kind):
			text = "%s  x%d\nyou are full" % [name, p.amount]
	else:
		var f := target as Find
		var info: Dictionary = Find.KINDS[f.kind]
		var what := {"dew": "Dew drop", "crumb": "Sweet crumb", "aphid": "Aphid"}[f.kind] as String
		var verb := "milk for honeydew" if f.kind == "aphid" else ("drink" if f.kind == "dew" else "pick up")
		text = "%s\n[E] %s" % [what, verb]
		if ant.carried(info["give"]) >= ant.carry_cap(info["give"]):
			text = "%s\nyou are full" % what
		size = 0.35
	label.text = text
	label.visible = true
	label.global_position = target.global_position + Vector3(0, size + 0.9, 0)
	spin += delta
	ring.visible = true
	ring.global_position = target.global_position + Vector3(0, -size * 0.8 + 0.08, 0)
	ring.rotation = Vector3(0, spin, 0)
	var pulse := 1.0 + 0.08 * sin(spin * 5.0)
	ring.scale = Vector3(size * 2.2 * pulse, 0.5, size * 2.2 * pulse)

func hide_marker() -> void:
	label.visible = false
	ring.visible = false

# E was pressed. Picks up the marked thing; true if there was one (so E does nothing else this time).
func try_pick() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var ant := m.ant
	if target is Pickup:
		var p := target as Pickup
		if p.sealed != "":
			m.show_message(p.sealed)
			return true
		var cap := int(ant.carry_cap(p.kind))
		if cap <= 0:
			# A soldier carries no food, but eats sugar on the spot when hurt.
			if p.kind == "sugar" and ant.eat_cd <= 0.0 and ant.eating <= 0.0 and (ant.health < ant.max_health or ant.poison_time > 0.0):
				if p.take(1) > 0:
					ant.start_eating()
			else:
				m.show_message("Your class cannot carry %s." % LABELS.get(p.kind, p.kind))
			return true
		var have: int = ant.inventory[p.kind]
		var space := cap - have
		if space <= 0:
			m.show_message("You cannot carry any more %s. Store some in a box first." % LABELS.get(p.kind, p.kind).to_lower())
			return true
		var got := p.take(space)
		ant.inventory[p.kind] = have + got
		m.show_message("+%d %s" % [got, LABELS.get(p.kind, p.kind).to_lower()])
		return true
	var f := target as Find
	var info: Dictionary = Find.KINDS[f.kind]
	var kind: String = info["give"]
	var have2 := ant.carried(kind)
	var room := ant.carry_cap(kind) - have2
	if room < 1.0:
		m.show_message("You cannot carry any more %s." % kind)
		return true
	var amount := minf(float(info["amount"]), room)
	ant.set_carried(kind, have2 + amount)
	m.show_message("+%d %s (%s)" % [roundi(amount), kind, info["label"]])
	if f.kind == "dew":
		Effects.water_splash(m, f.global_position)
	f.taken()
	return true
