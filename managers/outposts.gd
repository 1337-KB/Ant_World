class_name Outposts
extends Node
## Outposts: small satellite nests you build out in the world, so expeditions can push further
## step by step instead of always walking home to the queen.
## - Craft "Outpost nest" and place it at least MIN_GAP units from your queen and other outposts.
##   You can have up to MAX of them. They only work while your colony has a queen.
## - Respawn: when you die you wake at whichever is closer to where you fell, the queen or an outpost (or a nest you took
##   from the red ants, dominion.gd, which you can also rest at, queen or not).
## - Rest: stand beside one to heal, catch your breath (sprint energy) and shake off poison.
## - Storage: press E beside it for a small store of your own (like a box, but smaller).
## - Map: each one shows as a wine token with the Fihankra (the walled compound) symbol.

const MAX := 4
const MIN_GAP := 120.0          # how far from your queen and from each other they must be
const REST_R := 6.0             # how close counts as resting at it
const HEAL := 5.0               # health per second while resting
const SPAWN_LIFT := 2.5

var m: Main
var hint := ""
var last_spot := "the start"    # where you last respawned, for the message

func setup(main: Main) -> void:
	m = main
	m.ant.pick_spawn = pick_spawn

# The outposts that are built right now (placed ones, plus saved ones whose ground is not loaded yet).
func positions() -> Array:
	var out: Array = []
	for node in Registry.of("placeables"):
		var p := node as Placeable
		if p != null and is_instance_valid(p) and p.type == "outpost" and not p.is_queued_for_deletion():
			out.append(p.global_position)
	if m.save != null:
		for t in m.save.pending_things:
			if t.get("kind", "") == "placeable" and t.get("type", "") == "outpost":
				out.append((t["xf"] as Transform3D).origin)
	return out

# Built plus still in your hotbar: you can own up to MAX.
func owned() -> int:
	return positions().size() + int(m.crafting.items.get("outpost", 0))

# Why an outpost cannot go here, or "" if it can.
func placement_problem(at: Vector3) -> String:
	if not is_instance_valid(m.queen):
		return "Place your queen first. An outpost is part of a colony."
	if at.distance_to(m.queen.global_position) < MIN_GAP:
		return "Too close to your queen. Outposts go out in the world, at least %d units away (you are %d)." % [int(MIN_GAP), int(at.distance_to(m.queen.global_position))]
	for p in positions():
		if at.distance_to(p) < MIN_GAP:
			return "Too close to another outpost (at least %d units apart)." % int(MIN_GAP)
	return ""

# Where to respawn. With a queen: the nest chamber you last slept in, or else whichever of the queen, your outposts and
# the nests taken from rival ants (dominion.gd) is nearest to where you fell. Without a queen there is no home to wake
# in: you wake somewhere random in the world (random_spot), and have to find your way.
func pick_spawn(died_at: Vector3) -> Vector3:
	if not is_instance_valid(m.queen):
		last_spot = "a strange place, far from home"
		return random_spot()
	# The nest chamber you last used comes first (sleeping.gd).
	if m.sleeping != null:
		var bed := m.sleeping.respawn_spot()
		if bed != Vector3.INF:
			last_spot = "your nest chamber"
			return bed
	var best: Vector3 = m.ant.spawn_point
	var best_d := INF
	last_spot = "the start"
	if is_instance_valid(m.queen):
		best_d = died_at.distance_to(m.queen.global_position)
		last_spot = "your queen"
		for p: Vector3 in positions():
			var d := died_at.distance_to(p)
			if d < best_d:
				best_d = d
				best = p + Vector3.UP * SPAWN_LIFT
				last_spot = "your outpost"
	for p: Vector3 in m.ant_colonies.home_spots():   # a taken nest is a whole nest: it works without a queen
		var d := died_at.distance_to(p)
		if d < best_d:
			best_d = d
			best = p + Vector3.UP * SPAWN_LIFT
			last_spot = "the nest you took"
	return best

const RANDOM_EDGE := 600.0    # a random waking spot keeps this far inside the world's edge
const RANDOM_TRIES := 300

## Somewhere random in the world to wake up: on dry, fairly level ground, out of lakes, ponds and rivers, and clear of
## rival ant nests (their clearings, ant_colonies.gd).
func random_spot() -> Vector3:
	var t := m.terrain
	var reach := float(Main.HALF) - RANDOM_EDGE
	for i in RANDOM_TRIES:
		var x := randf_range(-reach, reach)
		var z := randf_range(-reach, reach)
		if t.near_pool(x, z, 1.4) or m.ant_colonies.blocks(x, z):
			continue
		var sm := t.streams.sample(x, z)
		if not sm.is_empty() and float(sm["d"]) < float(sm["w"]) + 8.0:
			continue
		var h := t.ground_height(x, z)
		var slope := maxf(absf(t.ground_height(x + 3.0, z) - h), absf(t.ground_height(x, z + 3.0) - h))
		if slope > 2.0 or (i < RANDOM_TRIES / 2 and h < t.ground_height(x + 12.0, z) - 6.0):
			continue   # steep, or (while there is choice) the bottom of a pit
		return Vector3(x, h + SPAWN_LIFT, z)
	return m.ant.spawn_point   # (no dry ground found at all: the start)

# Where home is from p: your queen, your nearest outpost or taken nest, or the start with no queen.
func home_from(p: Vector3) -> Vector3:
	if not is_instance_valid(m.queen):
		return m.ant.spawn_point
	var best: Vector3 = m.queen.global_position
	for o: Vector3 in positions() + m.ant_colonies.home_spots():
		if o.distance_to(p) < best.distance_to(p):
			best = o
	return best

func nearest(dist: float) -> Placeable:
	var best: Placeable = null
	var best_d := dist
	for node in Registry.of("placeables"):
		var p := node as Placeable
		if p == null or not is_instance_valid(p) or p.type != "outpost":
			continue
		var d := p.global_position.distance_to(m.ant.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best

func _process(delta: float) -> void:
	hint = ""
	var o := nearest(REST_R)
	var taken = m.ant_colonies.resting_at(m.ant.global_position) if o == null else null
	if o == null and taken == null:
		return
	if o != null and not is_instance_valid(m.queen):
		hint = "This outpost is cold: your colony has no queen."
		return
	var ant := m.ant
	var healing := ant.health < ant.max_health
	ant.health = minf(ant.max_health, ant.health + HEAL * delta)
	ant.energy = minf(ant.energy_max, ant.energy + 30.0 * delta)
	ant.exhausted = false
	ant.poison_time = 0.0
	if taken != null:
		hint = "Resting at the nest you took from the %s%s   Its store chamber is below" % [taken.short(), "  (healing)" if healing else ""]
	else:
		hint = "Resting at your outpost%s   [E] outpost store" % ("  (healing)" if healing else "")

# ---- The look: a small soil mound with a doorway, thatched with leaves, a glowing bead by the door
# and a wine pennant on a grass stalk, so you can spot it from a distance and by night. ----

static func build_model(p: Node3D, size: Vector3) -> void:
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.42, 0.3, 0.19)
	soil.roughness = 1.0
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.04, 0.03)
	dark.roughness = 1.0
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.36, 0.46, 0.18)
	leaf.roughness = 0.8
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dry := StandardMaterial3D.new()
	dry.albedo_color = Color(0.62, 0.48, 0.24)
	dry.roughness = 0.9
	dry.cull_mode = BaseMaterial3D.CULL_DISABLED
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.55, 0.53, 0.5)
	stone.roughness = 0.9
	var base_y := -size.y * 0.5
	# The mound.
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 20
	sm.rings = 10
	dome.mesh = sm
	dome.material_override = soil
	dome.scale = Vector3(size.x, size.y * 1.6, size.z)
	dome.position.y = base_y
	p.add_child(dome)
	# The doorway, facing +Z.
	var door := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 0.5
	dm.height = 1.0
	door.mesh = dm
	door.material_override = dark
	door.scale = Vector3(size.x * 0.3, size.y * 0.42, 0.25)
	door.position = Vector3(0, base_y + size.y * 0.2, size.z * 0.44)
	p.add_child(door)
	# Leaves laid over the top like thatch, each lying flat on the dome.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var rx := size.x * 0.5
	var ry := size.y * 0.8
	var rz := size.z * 0.5
	var leaf_mesh := SphereMesh.new()
	leaf_mesh.radius = 0.5
	leaf_mesh.height = 1.0
	leaf_mesh.radial_segments = 10
	leaf_mesh.rings = 5
	for ring in [[0.95, 7], [0.55, 9], [0.25, 10]]:
		var e: float = ring[0]
		var count: int = ring[1]
		for i in count:
			var a := TAU * float(i) / float(count) + rng.randf_range(-0.25, 0.25) + e
			if e < 0.6 and absf(wrapf(a - PI * 0.5, -PI, PI)) < 0.5:
				continue   # leave the doorway clear
			var pos := Vector3(cos(a) * cos(e) * rx, sin(e) * ry, sin(a) * cos(e) * rz)
			var n := Vector3(pos.x / (rx * rx), pos.y / (ry * ry), pos.z / (rz * rz)).normalized()
			var t := Vector3(-cos(a) * sin(e) * rx, cos(e) * ry, -sin(a) * sin(e) * rz).normalized()
			var leaf_node := MeshInstance3D.new()
			leaf_node.mesh = leaf_mesh
			leaf_node.material_override = dry if rng.randf() < 0.3 else leaf
			leaf_node.basis = Basis.looking_at(-t, n).scaled_local(Vector3(size.x * 0.2, 0.04, size.x * 0.42))
			leaf_node.position = Vector3(pos.x, base_y + pos.y + 0.02, pos.z) + n * 0.02
			leaf_node.rotate_object_local(Vector3.UP, rng.randf_range(-0.35, 0.35))
			p.add_child(leaf_node)
	# A ring of pebbles round the foot.
	for i in 12:
		var a2 := TAU * float(i) / 12.0
		if absf(wrapf(a2 - PI * 0.5, -PI, PI)) < 0.35:
			continue
		var peb := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 0.5
		pm.height = 1.0
		pm.radial_segments = 8
		pm.rings = 4
		peb.mesh = pm
		peb.material_override = stone
		var s := rng.randf_range(0.18, 0.28)
		peb.scale = Vector3(s, s * 0.7, s * 1.1)
		peb.position = Vector3(cos(a2) * size.x * 0.52, base_y + 0.05, sin(a2) * size.z * 0.52)
		p.add_child(peb)
	# A glowing bead by the door, so you can find it at night.
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.8, 0.85)
	glow.emission_enabled = true
	glow.emission = Color(0.95, 0.45, 0.6)
	glow.emission_energy_multiplier = 2.0
	var bead := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.14
	bm.height = 0.28
	bead.mesh = bm
	bead.material_override = glow
	bead.position = Vector3(size.x * 0.24, base_y + 0.22, size.z * 0.5)   # on a pebble beside the door
	p.add_child(bead)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.7)
	light.light_energy = 1.2
	light.omni_range = 10.0
	light.shadow_enabled = false
	light.position = bead.position + Vector3(0, 0.2, 0.2)
	p.add_child(light)
	# A tall grass stalk flying the colony's wine pennant.
	var stalk_mat := StandardMaterial3D.new()
	stalk_mat.albedo_color = Color(0.5, 0.45, 0.25)
	var stalk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.06
	cm.height = size.y * 2.6
	stalk.mesh = cm
	stalk.material_override = stalk_mat
	stalk.position = Vector3(-size.x * 0.25, base_y + size.y * 1.3, -size.z * 0.1)
	p.add_child(stalk)
	var wine := StandardMaterial3D.new()
	wine.albedo_color = Color("72243E")
	wine.roughness = 0.7
	wine.cull_mode = BaseMaterial3D.CULL_DISABLED
	var flag := MeshInstance3D.new()
	var fm := PrismMesh.new()
	fm.size = Vector3(0.7, 0.45, 0.02)
	flag.mesh = fm
	flag.material_override = wine
	flag.rotation.z = -PI * 0.5
	flag.position = stalk.position + Vector3(0.36, size.y * 1.1, 0)
	p.add_child(flag)
