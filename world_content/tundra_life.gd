class_name TundraLife
extends Node3D

# The small life of the tundra that is not worth a creature each.
#   Snow fleas: on mild days swarms of tiny blue-black springtails speckle the snow like pepper. They
#   sit still until something comes near, then flick themselves into the air in every direction and
#   land a little way off. An ant walking through a swarm snaps one up now and then: a mouthful of food.
# Swarms are kept around the ant while it is out on the tundra by day, and dropped once left behind.

const SWARMS := 3
const SWARM_FLEAS := 70
const SWARM_RADIUS := 3.2
const SPAWN_NEAR := 14.0
const SPAWN_FAR := 32.0
const FORGET_AT := 48.0
const STARTLE := 2.6          # fleas this close to the ant hop away
const HOP_UP := Vector2(4.0, 6.5)
const HOP_OUT := Vector2(2.0, 4.0)
const GRAVITY := 16.0
const IDLE_HOP := 0.05        # chance per second that a calm flea hops on its own
const EAT_RANGE := 0.9
const EAT_FILL := 3.0         # fullness from one flea
const EAT_GAP := 5.0          # seconds between mouthfuls

var m: Main
var swarms: Array = []        # each: {"mmi", "fleas": Array of {"p", "v", "air", "gone"}}
var eat_cd := 0.0
var told := false
var flea_mesh: Mesh
var flea_mat: StandardMaterial3D
var check_t := 0.0

func setup(main: Main) -> void:
	m = main
	top_level = true
	var cap := CapsuleMesh.new()
	cap.radius = 0.06
	cap.height = 0.26
	cap.radial_segments = 6
	cap.rings = 2
	flea_mesh = cap
	flea_mat = StandardMaterial3D.new()
	flea_mat.albedo_color = Color(0.1, 0.12, 0.2)
	flea_mat.roughness = 0.35
	flea_mat.metallic_specular = 0.7

func tundra_here(x: float, z: float) -> bool:
	return m.terrain.biome_weights(x, z)[2] > 0.6

func _physics_process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	eat_cd -= delta
	var ap := m.ant.global_position
	check_t -= delta
	if check_t <= 0.0:
		check_t = 1.0
		manage_swarms(ap)
	for s in swarms:
		step_swarm(s, ap, delta)

func manage_swarms(ap: Vector3) -> void:
	for i in range(swarms.size() - 1, -1, -1):
		var c: Vector3 = swarms[i]["center"]
		if Vector2(c.x - ap.x, c.z - ap.z).length() > FORGET_AT:
			(swarms[i]["mmi"] as Node).queue_free()
			swarms.remove_at(i)
	var day := m.atmos != null and not m.atmos.night_creatures
	if not day:
		return
	if swarms.size() >= SWARMS or not tundra_here(ap.x, ap.z):
		return
	var a := randf() * TAU
	var d := randf_range(SPAWN_NEAR, SPAWN_FAR)
	var cx := ap.x + cos(a) * d
	var cz := ap.z + sin(a) * d
	if not tundra_here(cx, cz) or not m.stream.ground_ready(Vector3(cx, 0, cz)):
		return
	make_swarm(Vector3(cx, m.terrain.ground_height(cx, cz), cz))

func make_swarm(center: Vector3) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = flea_mesh
	mm.instance_count = SWARM_FLEAS
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = flea_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	var fleas := []
	for i in SWARM_FLEAS:
		var r := SWARM_RADIUS * sqrt(randf())
		var a := randf() * TAU
		var x := center.x + cos(a) * r
		var z := center.z + sin(a) * r
		fleas.append({"p": Vector3(x, m.terrain.ground_height(x, z) + 0.05, z), "v": Vector3.ZERO, "air": false,
				"gone": false, "yaw": randf() * TAU})
	swarms.append({"center": center, "mmi": mmi, "fleas": fleas})

func step_swarm(s: Dictionary, ap: Vector3, delta: float) -> void:
	var mm: MultiMesh = (s["mmi"] as MultiMeshInstance3D).multimesh
	var fleas: Array = s["fleas"]
	var near := Vector2(s["center"].x - ap.x, s["center"].z - ap.z).length() < SWARM_RADIUS + 10.0
	for i in fleas.size():
		var f: Dictionary = fleas[i]
		if f["gone"]:
			continue
		var p: Vector3 = f["p"]
		if f["air"]:
			var v: Vector3 = f["v"]
			v.y -= GRAVITY * delta
			p += v * delta
			f["v"] = v
			f["spin"] = float(f.get("spin", 0.0)) + delta * 25.0
			if v.y < 0.0:
				var g := m.terrain.ground_height(p.x, p.z) + 0.05
				if p.y <= g:
					p.y = g
					f["air"] = false
					f["spin"] = 0.0
			f["p"] = p
		else:
			var off := p - ap
			if near and off.length() < STARTLE:
				var out := Vector3(off.x, 0, off.z).normalized() if Vector2(off.x, off.z).length() > 0.05 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
				hop(f, out * randf_range(HOP_OUT.x, HOP_OUT.y) + Vector3(0, randf_range(HOP_UP.x, HOP_UP.y), 0))
				if off.length() < EAT_RANGE and eat_cd <= 0.0 and m.ant.fullness < Ant.FULL_MAX:
					eat(f)
			elif randf() < IDLE_HOP * delta:
				var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
				# Idle hops drift back toward the middle of the swarm so it does not slowly spread out.
				var home: Vector3 = s["center"]
				if Vector2(p.x - home.x, p.z - home.z).length() > SWARM_RADIUS:
					dir = Vector3(home.x - p.x, 0, home.z - p.z).normalized()
				hop(f, dir * randf_range(0.8, 1.6) + Vector3(0, randf_range(2.0, 3.0), 0))
		var b := Basis(Vector3.UP, float(f["yaw"]))
		if f["air"]:
			b = b * Basis(Vector3.RIGHT, float(f.get("spin", 0.0)))
		else:
			b = b * Basis(Vector3.RIGHT, PI * 0.5)   # lying along the snow
		mm.set_instance_transform(i, Transform3D(b, f["p"]))

func hop(f: Dictionary, v: Vector3) -> void:
	f["air"] = true
	f["v"] = v
	f["yaw"] = atan2(v.x, v.z)

func eat(f: Dictionary) -> void:
	f["gone"] = true
	f["p"] = Vector3(0, -10000, 0)
	eat_cd = EAT_GAP
	m.ant.fullness = minf(Ant.FULL_MAX, m.ant.fullness + EAT_FILL)
	if not told:
		told = true
		m.show_message("Snow fleas! You snapped one up. Each one is only a mouthful, but they are everywhere on warm days.")
