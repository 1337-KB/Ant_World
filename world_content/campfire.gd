class_name Campfire
extends Node3D

# A campfire you craft and place (resin and leaf fiber): a ring of pebbles round a little tent of twigs and dry
# leaves. It is lit when you place it and burns for CAMPFIRE_START seconds; press E beside it to feed it a leaf fiber
# (more time, and it lights again if it went out). The stones keep it from spreading and it never burns you unless you
# stand in it.
#   - Light: it lights the ground round it, warm and flickering.
#   - Safety: no creature comes within FEAR of a lit campfire (creature.gd), so it is a safe spot at night.
#   - Updraft: hot air rises above it. Glide over it on a dandelion seed and you are lifted (travel.gd).
# Placeable.gd builds one of these for a placed campfire and keeps its fuel in stock["fuel"], so it is saved.

const START_FUEL := 300.0      # seconds it burns when placed
const FUEL_PER_FIBER := 90.0
const MAX_FUEL := 600.0
const FEAR := 9.0              # creatures keep this far away from a lit campfire
const LIFT_RADIUS := 3.0       # the column of rising air
const LIFT := 16.0             # how hard it lifts you while gliding over it
const LIFT_HEIGHT := 40.0
const BURN_RADIUS := 0.8

var owner_p: Placeable
var flames: Node3D
var light: OmniLight3D
var embers: CPUParticles3D
var glow: MeshInstance3D
var t := randf() * 10.0

func setup(p: Placeable, size: Vector3) -> void:
	owner_p = p
	var base := -size.y * 0.5
	# The ring of pebbles.
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.5, 0.48, 0.45)
	stone.roughness = 0.95
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p.global_position) if p.is_inside_tree() else 7
	var pebble := SphereMesh.new()
	pebble.radius = 0.5
	pebble.height = 0.8
	pebble.radial_segments = 10
	pebble.rings = 6
	for i in 11:
		var a := TAU * float(i) / 11.0 + rng.randf_range(-0.1, 0.1)
		var mi := MeshInstance3D.new()
		mi.mesh = pebble
		mi.material_override = stone
		mi.position = Vector3(cos(a) * 1.05, base + 0.12, sin(a) * 1.05)
		mi.scale = Vector3(rng.randf_range(0.42, 0.55), rng.randf_range(0.32, 0.45), rng.randf_range(0.42, 0.55))
		mi.rotation.y = rng.randf() * TAU
		add_child(mi)
	# A tent of twigs leaning together over a bed of embers.
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.32, 0.22, 0.14)
	wood.roughness = 0.9
	var twig := CylinderMesh.new()
	twig.top_radius = 0.045
	twig.bottom_radius = 0.07
	twig.height = 1.5
	twig.radial_segments = 6
	for i in 7:
		var a := TAU * float(i) / 7.0 + rng.randf_range(-0.2, 0.2)
		var mi := MeshInstance3D.new()
		mi.mesh = twig
		mi.material_override = wood
		var foot := Vector3(cos(a) * 0.55, base + 0.05, sin(a) * 0.55)
		var top := Vector3(0, base + 1.05, 0)
		mi.position = (foot + top) * 0.5
		mi.basis = Basis(Quaternion(Vector3.UP, (top - foot).normalized())).scaled(Vector3.ONE * ((top - foot).length() / 1.5))
		add_child(mi)
	var bed := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.75
	disc.bottom_radius = 0.8
	disc.height = 0.08
	bed.mesh = disc
	var em := StandardMaterial3D.new()
	em.albedo_color = Color(0.08, 0.05, 0.04)
	em.emission_enabled = true
	em.emission = Color(1.0, 0.35, 0.08)
	em.emission_energy_multiplier = 1.5
	bed.material_override = em
	bed.position = Vector3(0, base + 0.04, 0)
	add_child(bed)
	glow = bed
	flames = FlameFX.make(1.4, 2.4, 3)
	flames.position = Vector3(0, base + 0.1, 0)
	add_child(flames)
	embers = Effects.make(10, 1.8, 0.08, true,
		[Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.4, 0.08, 0.9), Color(0.8, 0.1, 0.02, 0.0)], [1.0, 0.8, 0.0])
	embers.direction = Vector3.UP
	embers.spread = 25.0
	embers.initial_velocity_min = 2.0
	embers.initial_velocity_max = 4.0
	embers.gravity = Vector3(0.3, 0.6, 0.1)
	embers.position = Vector3(0, base + 0.6, 0)
	add_child(embers)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.58, 0.25)
	light.omni_range = 14.0
	light.shadow_enabled = false
	light.position = Vector3(0, base + 1.3, 0)
	add_child(light)
	if not p.stock.has("fuel"):
		p.stock["fuel"] = START_FUEL
	Registry.add(self, "campfires")

func fuel() -> float:
	return float(owner_p.stock.get("fuel", 0.0))

func lit() -> bool:
	return fuel() > 0.0

# E beside it: a leaf fiber for more time.
func feed(m: Main) -> void:
	if int(m.ant.inventory["fiber"]) <= 0:
		m.show_message("Feed the campfire leaf fiber to keep it burning. You have none.")
		return
	if fuel() > MAX_FUEL - FUEL_PER_FIBER * 0.5:
		m.show_message("The campfire is burning well (%d s left)." % int(fuel()))
		return
	m.ant.inventory["fiber"] = int(m.ant.inventory["fiber"]) - 1
	owner_p.stock["fuel"] = minf(fuel() + FUEL_PER_FIBER, MAX_FUEL)
	m.show_message("You fed the campfire. It will burn for %d more seconds." % int(fuel()))

func _process(delta: float) -> void:
	if owner_p == null:
		return
	t += delta
	var f := fuel()
	if f > 0.0:
		owner_p.stock["fuel"] = maxf(0.0, f - delta)
	var power := clampf(f / 20.0, 0.0, 1.0)   # it dies down over its last few seconds
	FlameFX.set_power(flames, maxf(power, 0.0))
	flames.visible = power > 0.01
	embers.emitting = power > 0.2
	light.visible = power > 0.01
	light.light_energy = (2.4 + sin(t * 15.0) * 0.3 + sin(t * 23.0 + 1.1) * 0.25 + randf() * 0.2) * maxf(power, 0.15)
	(glow.material_override as StandardMaterial3D).emission_energy_multiplier = 0.15 + 1.4 * power

# Rising hot air at a point: how hard it pushes up (0 when not over a lit campfire or a big fire).
static func updraft_at(p: Vector3) -> float:
	var up := 0.0
	for c in Registry.of("campfires"):
		if not is_instance_valid(c):
			continue
		var cf := c as Campfire
		if cf == null or not cf.lit():
			continue
		var off := p - cf.global_position
		if off.y < -1.0 or off.y > LIFT_HEIGHT:
			continue
		var d := Vector2(off.x, off.z).length()
		if d < LIFT_RADIUS:
			up = maxf(up, LIFT * (1.0 - d / LIFT_RADIUS) * (1.0 - off.y / LIFT_HEIGHT))
	for f in Registry.of("fires"):
		if not is_instance_valid(f):
			continue
		var fire := f as Fire
		if fire == null or fire.out:
			continue
		var off2 := p - fire.global_position
		if off2.y < -1.0 or off2.y > 25.0:
			continue
		var d2 := Vector2(off2.x, off2.z).length()
		if d2 < 2.5:
			up = maxf(up, 11.0 * (1.0 - d2 / 2.5) * (1.0 - off2.y / 25.0))
	return up

func _exit_tree() -> void:
	Registry.remove(self, "campfires")
