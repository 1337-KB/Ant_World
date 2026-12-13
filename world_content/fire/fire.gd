class_name Fire
extends Node3D

# A fire the ant lit with resin. It burns for a while, hurts anything standing in it,
# and spreads across grass. Water puts it out (hold J), and rain damps it down and slowly puts it out.
# Lightning sometimes starts one (weather.gd).

const BURN_TIME := 45.0          # no fire lasts longer than this, however much there is to burn
const FUEL_PER_ITEM := 0.12     # seconds of burning each blade of grass or flower adds
const FUEL_MAX := 14.0
const MIN_BURN := 4.0
const SPREAD_INTERVAL := 3.0
const SPREAD_CHANCE := 0.65
const DAMAGE_RADIUS := 2.0
const ANT_DPS := 10.0
const CREATURE_DPS := 20.0
const QUEEN_DPS := 5.0
const QUEEN_RADIUS := 3.6
const DOUSE_NEEDED := 1.2       # seconds of water to put it out
# Rain damps fires: they spread far less, and the rain slowly puts them out (about 12 seconds).
const RAIN_DOUSE := 0.1         # how fast the rain wets a fire, against a hose of water at 1.0
const RAIN_SPREAD := 0.15       # spread chance while it rains, instead of SPREAD_CHANCE
static var raining := false     # set every frame by weather.gd

var ant: Ant
var queen_getter: Callable      # returns the colony's queen, or null
var spread_cb: Callable         # (position, reach) -> void. Main decides if it can spread there.
var burn_cb: Callable           # (position, radius) -> int. Burns the plants there and says how many.
var heat_cb: Callable           # (position, seconds) -> void. Heats nearby bushes and trees.
var fuel := 3.0                 # seconds it can keep burning; grass and flowers add more
var burn_timer := randf() * 0.5
var life := 0.0
var wet := 0.0
var spread_timer := 0.0
var out := false
var flames: Node3D               # the flames and smoke (flame_fx.gd)
var embers: CPUParticles3D
var smoulder := 0.0              # once it has burnt out it smoulders this long before only ash is left
const SMOULDER_TIME := 4.0
var light: OmniLight3D
var seed_t := randf() * 100.0

func _notification(what: int) -> void:
	Registry.track_transform(self, "fires", what)

func _ready() -> void:
	Registry.add(self, "fires")

	flames = FlameFX.make(2.6, 3.2, 3)
	FlameFX.set_power(flames, 0.2)
	add_child(flames)

	embers = Effects.make(10, 1.8, 0.1, true,
		[Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.4, 0.08, 0.9), Color(0.8, 0.1, 0.02, 0.0)], [1.0, 0.8, 0.0])
	embers.direction = Vector3.UP
	embers.spread = 35.0
	embers.initial_velocity_min = 2.0
	embers.initial_velocity_max = 4.5
	embers.gravity = Vector3(0.6, 0.5, 0.2)
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = 0.5
	embers.position.y = 0.4
	add_child(embers)

	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 2.5
	light.omni_range = 7.5
	light.shadow_enabled = false
	light.position.y = 0.9
	add_child(light)

func douse(delta: float) -> void:
	wet += delta
	if wet >= DOUSE_NEEDED:
		put_out()

func put_out() -> void:
	if out:
		return
	out = true
	var scorch := get_parent()
	Effects.ash(scorch, global_position, 2.6)
	Registry.remove(self, "fires")
	embers.emitting = false
	if wet >= DOUSE_NEEDED:
		Effects.steam(get_parent(), global_position)   # water makes steam and puts it out at once
		flames.visible = false
		light.visible = false
		get_tree().create_timer(2.5).timeout.connect(queue_free)
	else:
		smoulder = SMOULDER_TIME   # a fire that ran out of fuel dies down to a glow first
		leave_ash()

const ASH_CHANCE := 0.4
# A fire that burns itself out sometimes leaves a little heap of wood ash, which feeds a garden bed (farm.gd).
func leave_ash() -> void:
	if randf() > ASH_CHANCE or GroundCover.current == null:
		return
	for pk in Registry.of("pickups"):
		var other := pk as Pickup
		if other != null and other.kind == "ash" and other.global_position.distance_to(global_position) < 4.0:
			return
	var m: Main = GroundCover.current.m
	var key := m.stream.region_key(global_position.x, global_position.z)
	if not m.stream.region_nodes.has(key):
		return
	var p := Pickup.new()
	p.kind = "ash"
	p.amount = randi_range(1, 3)
	p.home = global_position + Vector3(0, 0.15, 0)
	p.freeze = true
	m.stream.region_node(key).add_child(p)
	p.global_position = p.home

func _physics_process(delta: float) -> void:
	if out:
		if smoulder > 0.0:
			smoulder -= delta
			var k := clampf(smoulder / SMOULDER_TIME, 0.0, 1.0)
			FlameFX.set_power(flames, 0.18 * k)
			light.light_energy = 0.9 * k * (0.8 + 0.2 * sin(life * 9.0))
			life += delta
			if smoulder <= 0.0:
				queue_free()
		return
	life += delta
	if life >= BURN_TIME:
		put_out()
		return
	if raining:
		douse(delta * RAIN_DOUSE)   # the rain slowly puts it out
		if out:
			return
	# It eats what is around it. Plants add fuel; with nothing left it shrinks and goes out.
	burn_timer -= delta
	if burn_timer <= 0.0:
		burn_timer = 0.7
		if burn_cb.is_valid():
			fuel = minf(fuel + float(burn_cb.call(global_position, DAMAGE_RADIUS + 0.4)) * FUEL_PER_ITEM, FUEL_MAX)
		if heat_cb.is_valid():
			heat_cb.call(global_position, 0.7)
	fuel -= delta
	if fuel <= 0.0 and life > MIN_BURN:
		put_out()
		return
	var fade := clampf(fuel / 3.0, 0.35, 1.0) * clampf(life / 1.2, 0.2, 1.0)   # it takes a moment to catch
	# The glow flickers in a few overlapping rhythms, like a real flame.
	var t := life * 1.0 + seed_t
	light.light_energy = (2.1 + sin(t * 17.0) * 0.35 + sin(t * 29.0 + 1.3) * 0.3 + randf() * 0.25) * fade
	light.position.y = 0.9 + sin(t * 11.0) * 0.08
	FlameFX.set_power(flames, fade)
	embers.scale = Vector3.ONE * fade

	# Burns what stands in it.
	if is_instance_valid(ant):
		var off := ant.global_position - global_position
		if Vector2(off.x, off.z).length() < DAMAGE_RADIUS and absf(off.y) < 2.5:
			ant.take_damage(ANT_DPS * delta)
	for c in Registry.of("creatures"):
		var cr := c as Creature
		if cr.active and cr.global_position.distance_to(global_position) < DAMAGE_RADIUS:
			cr.take_damage(CREATURE_DPS * delta)
			cr.scorched()   # it shudders in pain and runs
	if queen_getter.is_valid():
		var q = queen_getter.call()
		if is_instance_valid(q) and q.global_position.distance_to(global_position) < QUEEN_RADIUS:
			q.take_damage(QUEEN_DPS * delta)

	spread_timer += delta
	if spread_timer >= SPREAD_INTERVAL:
		spread_timer = 0.0
		if randf() < (RAIN_SPREAD if raining else SPREAD_CHANCE) and spread_cb.is_valid():
			spread_cb.call(global_position, 1.0)
