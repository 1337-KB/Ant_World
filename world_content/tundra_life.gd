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
	flea_mesh = build_flea_mesh()
	flea_mat = build_flea_material()

static func build_flea_material() -> StandardMaterial3D:
	return BugParts.chitin(Color(0.13, 0.15, 0.24), 0.9, 0.0, 0.0, 30.0)   # matte and finely granular

# One snow flea (a springtail), facing -Z with its feet at the origin: a plump, segmented blue-black body, a round
# head with short four-jointed antennae, six stubby legs, and the forked spring folded under the tail, which is
# what flicks it into the air. All in one small mesh, so a whole swarm draws as one batch.
static func build_flea_mesh() -> ArrayMesh:
	var parts: Array = []   # [mesh, transform]
	var body := BugParts._shape(10, 8,
		func(t: float) -> Vector3: return Vector3(0, 0.062 + 0.01 * sin(PI * t), lerpf(-0.1, 0.15, t)),
		func(t: float) -> Vector2:
			# Blunt at the front, where the head sits close against it, and round at the tail: a plump cylinder.
			var r := pow(maxf(sin(PI * (0.04 + 0.92 * t)), 0.0), 0.3) * lerpf(0.92, 1.05, smoothstep(0.0, 0.6, t))
			r *= 1.0 - 0.08 * pow(absf(cos(PI * t * 4.5)), 8.0)   # shallow grooves between the segments
			return Vector2(0.058 * r, 0.052 * r),
		BugParts.one,
		func(t: float, a: float) -> Color:
			var groove := pow(absf(cos(PI * t * 4.5)), 8.0)
			return Color.WHITE * (1.0 - 0.3 * groove) * (0.75 if sin(a) < 0.0 else 1.0), 2.0)
	parts.append([body, Transform3D.IDENTITY])
	var head := BugParts._shape(6, 8,
		func(t: float) -> Vector3: return Vector3(0, 0, lerpf(0.04, -0.04, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * t), 0.0))
			return Vector2(0.052 * r, 0.047 * r),
		BugParts.one, func(_t: float, _a: float) -> Color: return Color(0.85, 0.85, 0.85), 2.0)
	parts.append([head, Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, 0.055, -0.115))])
	for side in [-1.0, 1.0]:
		parts.append(limb_part(Vector3(side * 0.024, 0.08, -0.14), Vector3(side * 0.055, 0.1, -0.2), 0.012, 0.01, 4))
		for i in 3:
			var z := -0.06 + 0.04 * float(i)
			parts.append(limb_part(Vector3(side * 0.028, 0.03, z), Vector3(side * 0.042, 0.0, z + 0.006), 0.011, 0.009, 2))
	parts.append(limb_part(Vector3(0, 0.022, 0.13), Vector3(0, 0.012, 0.05), 0.012, 0.006, 0))
	var st := SurfaceTool.new()
	for part: Array in parts:
		st.append_from(part[0], 0, part[1])
	return st.commit()

static func limb_part(from: Vector3, to: Vector3, r0: float, r1: float, beads: int) -> Array:
	var mesh := BugParts.limb(from.distance_to(to), [0.0, r0, 1.0, r1], Color(0.8, 0.8, 0.82), Color(-1, 0, 0), 0, beads, 4, 4)
	var node := Node3D.new()
	BugParts.place(node, from, to)
	var xf := node.transform
	node.free()
	return [mesh, xf]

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
		fleas.append({"p": Vector3(x, m.terrain.ground_height(x, z) + 0.005, z), "v": Vector3.ZERO, "air": false,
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
				var g := m.terrain.ground_height(p.x, p.z) + 0.005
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
		mm.set_instance_transform(i, Transform3D(b, f["p"]))

func hop(f: Dictionary, v: Vector3) -> void:
	f["air"] = true
	f["v"] = v
	f["yaw"] = atan2(-v.x, -v.z)   # the model faces -Z: it lands facing the way it jumped

func eat(f: Dictionary) -> void:
	f["gone"] = true
	f["p"] = Vector3(0, -10000, 0)
	eat_cd = EAT_GAP
	m.ant.fullness = minf(Ant.FULL_MAX, m.ant.fullness + EAT_FILL)
	if not told:
		told = true
		m.show_message("Snow fleas! You snapped one up. Each one is only a mouthful, but they are everywhere on warm days.")
