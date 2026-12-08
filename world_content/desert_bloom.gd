class_name DesertBloom
extends Node3D

# After a sandstorm blows over in the desert, the desert blooms for a little while, the way a real one does after
# rain: desert marigolds and poppies push up out of the sand all around you, open, stay a few minutes, then wilt
# and dry back into the sand. Most of the time the desert has hardly any flowers (flora.gd).
# Watches the weather (weather.gd); the flowers are the ordinary flora meshes in a couple of MultiMeshes.

const RADIUS := 45.0          # how far round the ant they come up
const COUNT := 260
const GROW := 18.0            # seconds to come up and open
const HOLD := 210.0           # seconds in full bloom
const WILT := 35.0            # seconds to wilt away
const KINDS := [[9, 0.6], [1, 0.4]]   # desert marigold and poppy (flora.gd ids), and their shares

var m: Main
var was_sand := false
var t := -1.0                 # seconds since the bloom started; < 0 when there is none
var sets: Array = []          # [{"mmi", "xf": Array[Transform3D], "delay": Array[float]}]
var told := false
var step_t := 0.0

func setup(main: Main) -> void:
	m = main
	top_level = true

func desert_here(x: float, z: float) -> bool:
	return m.terrain.biome_at(x, z) == Main.DESERT

func _process(delta: float) -> void:
	if m == null or m.weather == null or m.ant == null:
		return
	var sand: bool = m.weather.kind == "sand"
	if was_sand and not sand:
		var a := m.ant.global_position
		if desert_here(a.x, a.z):
			start(a)
	was_sand = sand
	if t < 0.0:
		return
	t += delta
	step_t -= delta
	if step_t > 0.0:
		return
	step_t = 0.1   # a growing flower does not need updating every frame
	if t > GROW + HOLD + WILT + 4.0:
		clear()
		return
	for s in sets:
		var mm: MultiMesh = (s["mmi"] as MultiMeshInstance3D).multimesh
		var xfs: Array = s["xf"]
		var delays: Array = s["delay"]
		for i in xfs.size():
			var lt := t - float(delays[i])
			var grow := smoothstep(0.0, GROW, lt)
			var wilt := smoothstep(GROW + HOLD, GROW + HOLD + WILT, lt)
			var k := grow * (1.0 - wilt)
			var xf: Transform3D = xfs[i]
			# Wilting, it droops sideways as well as shrinking.
			var b := xf.basis * Basis(Vector3.RIGHT, wilt * 0.9)
			mm.set_instance_transform(i, Transform3D(b.scaled(Vector3(maxf(k, 0.001), maxf(k, 0.001), maxf(k, 0.001))), xf.origin))

func start(at: Vector3) -> void:
	clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var lists := {}
	for kd in KINDS:
		lists[kd[0]] = []
	var delays := {}
	for kd in KINDS:
		delays[kd[0]] = []
	for i in COUNT:
		var ang := rng.randf() * TAU
		var d := sqrt(rng.randf()) * RADIUS + 3.0
		var x := at.x + cos(ang) * d
		var z := at.z + sin(ang) * d
		if not desert_here(x, z) or m.content.near_obstacle(x, z, 0.8) or m.terrain.near_pool(x, z, 1.0):
			continue
		var kind: int = KINDS[0][0] if rng.randf() < float(KINDS[0][1]) else KINDS[1][0]
		var s := rng.randf_range(0.8, 1.15)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		(lists[kind] as Array).append(Transform3D(basis, Vector3(x, m.terrain.ground_height(x, z) - 0.05, z)))
		# Nearer ones first, so it spreads out from you; a little scatter in time too.
		(delays[kind] as Array).append(d / RADIUS * 6.0 + rng.randf() * 4.0)
	for kind in lists:
		var xfs: Array = lists[kind]
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Flora.get_mesh(kind)
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), (xfs[i] as Transform3D).origin))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = Flora.make_material(kind, Main.GRASS_FADE_START, Main.GRASS_FADE_END)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		sets.append({"mmi": mmi, "xf": xfs, "delay": delays[kind]})
	t = 0.0
	step_t = 0.0
	if not told:
		told = true
		m.show_message("The sandstorm has passed, and the desert is blooming. It won't last long.")

func clear() -> void:
	for s in sets:
		(s["mmi"] as Node).queue_free()
	sets.clear()
	t = -1.0
