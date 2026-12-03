class_name Pigments
extends RefCounted

# Pigments for dye. Each colour comes from one thing found in rare patches in its home biome. The three whose
# home biomes lie far from the start (savanna, swamp, desert) also grow in a nearer second biome, so every colour
# can be had within about a thousand units, though it still takes travelling to collect them all. No patch grows
# within START_CLEAR of the start.
#
#   berry     purple   elderberries            forest
#   petal     yellow   buttercup petals        plains
#   ochre     red      red ochre earth         savanna, and the highlands
#   woad      blue     balled woad leaves      swamp, and the forest
#   chalk     white    lumps of chalk          highlands
#   charcoal  black    sticks of charcoal      tundra (from the dead woods)
#   henna     orange   dried henna leaves      desert, and the plains
#
# In paint mode (painting.gd) you put one or two pigments in the mix. Pigments mix like paint, not light:
# yellow and blue make green, red and yellow make orange, and white or black make a colour lighter or darker.
# That works by giving each pigment an amount of red, yellow and blue paint (RYB), pooling those, and turning
# the result into a screen colour by the Gossett and Chen colour cube.
#
# Every colour you can mix has a number from 1 to 28 (0 is no paint): 1 to 7 for each pigment alone, then one
# for each pair. Painted ground and mud store that number, so a save stays small.

const KINDS := ["berry", "petal", "ochre", "woad", "chalk", "charcoal", "henna"]
const LABELS := {
	"berry": "Elderberries", "petal": "Buttercup petals", "ochre": "Red ochre", "woad": "Woad",
	"chalk": "Chalk", "charcoal": "Charcoal", "henna": "Henna",
}
const COLOUR_NAMES := {
	"berry": "purple", "petal": "yellow", "ochre": "red", "woad": "blue",
	"chalk": "white", "charcoal": "black", "henna": "orange",
}
# How much red, yellow and blue paint each pigment is.
const RYB := {
	"berry": Vector3(0.62, 0.0, 0.78), "petal": Vector3(0.0, 1.0, 0.0), "ochre": Vector3(0.95, 0.22, 0.0),
	"woad": Vector3(0.0, 0.0, 0.95), "chalk": Vector3(0.0, 0.0, 0.0), "charcoal": Vector3(1.0, 1.0, 1.0),
	"henna": Vector3(0.62, 0.62, 0.0),
}
# Biome ids, as in Main.
const BIOME := {"berry": 0, "henna": 1, "chalk": 2, "charcoal": 3, "woad": 4, "ochre": 5, "petal": 6}
const SECOND_BIOME := {"ochre": 2, "woad": 0, "henna": 6}   # a nearer biome where it also grows
const SECOND_SHARE := 0.4      # in a biome with a second-home pigment, this share of its patches are that pigment
const BIOME_NAMES := ["forest", "desert", "highlands", "tundra", "swamp", "savanna", "plains"]

const SITE_CHANCE := 0.035     # chance a 32-unit region in the right biome holds a patch: about one every 170 units
const START_CLEAR := 300.0     # no patches this close to the start
const REGROW := 600.0          # seconds before a picked-clean patch grows back
const MARK_HEIGHT := 10.0      # every patch has a tall dye stone beside it, stained in its colour, to find it by
const MARK_OFFSET := 2.6       # how far the stone stands from the pile
const FAR_MARK_MIN := 190.0    # closer than this the real stone is drawn; farther, the distant land shows a stand-in

static var palette := PackedColorArray()   # colour number -> screen colour (0 unused)

static func setup() -> void:
	if not palette.is_empty():
		return
	palette.resize(29)
	palette[0] = Color(0, 0, 0, 0)
	for i in KINDS.size():
		palette[i + 1] = ryb_to_rgb(RYB[KINDS[i]])
	for i in KINDS.size():
		for j in range(i + 1, KINDS.size()):
			palette[pair_id(i, j)] = mix_two(KINDS[i], KINDS[j])

# The colour number for one pigment (i) or a pair (i and j, any order).
static func mix_id(mix: Array) -> int:
	if mix.is_empty():
		return 0
	var a := KINDS.find(mix[0])
	if mix.size() == 1 or mix[1] == mix[0]:
		return a + 1
	return pair_id(a, KINDS.find(mix[1]))

static func pair_id(i: int, j: int) -> int:
	var lo := mini(i, j)
	var hi := maxi(i, j)
	var n := KINDS.size()
	var k := 0
	for a in lo:
		k += n - 1 - a
	return 8 + k + (hi - lo - 1)

static func colour(id: int) -> Color:
	setup()
	return palette[clampi(id, 0, palette.size() - 1)]

# The colour cube: its eight corners are white, red, yellow, blue and their mixes; a mix in between is blended
# from the corners around it.
static func ryb_to_rgb(c: Vector3) -> Color:
	var r := c.x
	var y := c.y
	var b := c.z
	var c000 := Vector3(1.0, 1.0, 1.0)      # no paint: white
	var c100 := Vector3(0.9, 0.08, 0.06)    # red
	var c010 := Vector3(1.0, 0.86, 0.0)     # yellow
	var c001 := Vector3(0.12, 0.3, 0.72)    # blue
	var c110 := Vector3(1.0, 0.48, 0.0)     # red + yellow: orange
	var c101 := Vector3(0.42, 0.05, 0.45)   # red + blue: purple
	var c011 := Vector3(0.05, 0.56, 0.2)    # yellow + blue: green
	var c111 := Vector3(0.07, 0.06, 0.06)   # all three: black
	var x00 := c000.lerp(c100, r)
	var x10 := c010.lerp(c110, r)
	var x01 := c001.lerp(c101, r)
	var x11 := c011.lerp(c111, r)
	var y0 := x00.lerp(x10, y)
	var y1 := x01.lerp(x11, y)
	var out := y0.lerp(y1, b)
	return Color(out.x, out.y, out.z)

# Two pigments together. Chalk makes the other a paler tint and charcoal a darker shade; any other two pool
# their paint (yellow and blue both stay strong, so they make a full green rather than a washed-out one).
static func mix_two(a: String, b: String) -> Color:
	if a == "chalk" or b == "chalk":
		var other: String = b if a == "chalk" else a
		if other == "charcoal":
			return Color(0.45, 0.44, 0.43)   # grey
		return ryb_to_rgb(RYB[other] * 0.45)
	if a == "charcoal" or b == "charcoal":
		var other2: String = b if a == "charcoal" else a
		return ryb_to_rgb(RYB[other2]).lerp(Color(0.07, 0.06, 0.06), 0.55)
	var ca: Vector3 = RYB[a]
	var cb: Vector3 = RYB[b]
	return ryb_to_rgb(Vector3(maxf(ca.x, cb.x), maxf(ca.y, cb.y), maxf(ca.z, cb.z)))

static func pickup_colour(kind: String) -> Color:
	return ryb_to_rgb(RYB[kind])

# ---------- Where they lie ----------

# The pigment patch in a 32-unit region, as {pos, kind}, or an empty dictionary. The same answer every time,
# whether or not the region is loaded, so the distant land and the map can show patches you have not reached yet.
static var _sites := {}
static func site(content: Node, key: Vector2i) -> Dictionary:
	if _sites.has(key):
		return _sites[key]
	if _sites.size() > 40000:
		_sites.clear()
	var found := _site(content, key)
	_sites[key] = found
	return found

static func _site(content: Node, key: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 90217))
	if rng.randf() > SITE_CHANCE:
		return {}
	var rect: Rect2 = content.m.stream.region_rect(key)
	var x := rng.randf_range(rect.position.x + 5.0, rect.end.x - 5.0)
	var z := rng.randf_range(rect.position.y + 5.0, rect.end.y - 5.0)
	var start := Vector2(content.m.storage_pos.x, content.m.storage_pos.z)
	if Vector2(x, z).distance_to(start) < START_CLEAR:
		return {}
	var biome: int = content.terrain.biome_at(x, z)
	var kind := ""
	for k in BIOME:
		if int(BIOME[k]) == biome:
			kind = k
	for k in SECOND_BIOME:
		if int(SECOND_BIOME[k]) == biome and rng.randf() < SECOND_SHARE:
			kind = k
	if kind == "" or not content.inland(x, z) or content.terrain.near_pool(x, z, 2.0):
		return {}
	return {"pos": Vector3(x, content.terrain.ground_height(x, z) + 0.3, z), "kind": kind}

# Where a pigment grows, in words: "the savanna or the highlands".
static func where(kind: String) -> String:
	var t := "the " + String(BIOME_NAMES[int(BIOME[kind])])
	if SECOND_BIOME.has(kind):
		t += " or the " + String(BIOME_NAMES[int(SECOND_BIOME[kind])])
	return t

# Lays a region's patch, if it has one, with its dye stone, and marks it on your map. A patch you pick clean
# grows back after REGROW seconds; the stone stays.
static func region(content: Node, job: Dictionary) -> void:
	var key: Vector2i = job["key"]
	var s := site(content, key)
	if s.is_empty():
		return
	var m: Main = content.m
	if not m.stream.region_done.has(key) and not m.stream.region_nodes.has(key):
		return
	var mp := mark_pos(content, s)
	var stone := marker(s["kind"])
	m.stream.region_node(key).add_child(stone)
	stone.global_position = mp
	stone.rotation.y = float(hash(key) % 628) * 0.01
	m.world_map.note_pigment(Vector2(mp.x, mp.z), s["kind"])
	spawn(content, key, s)

# Where a patch's dye stone stands: beside the pile, on the ground.
static func mark_pos(content: Node, s: Dictionary) -> Vector3:
	var p: Vector3 = s["pos"]
	var a := float(hash(Vector2i(roundi(p.x), roundi(p.z))) % 628) * 0.01
	var x := p.x + cos(a) * MARK_OFFSET
	var z := p.z + sin(a) * MARK_OFFSET
	return Vector3(x, content.terrain.ground_height(x, z) - 0.6, z)

# The patches whose stones the distant land should show: [x, ground, z, colour] for every patch between
# near and far from the middle.
static func far_marks(content: Node, cen: Vector2, far: float, near: float) -> Array:
	var out: Array = []
	var rs := Main.REGION_SIZE
	var k0 := Vector2i(floori((cen.x - far) / rs), floori((cen.y - far) / rs))
	var k1 := Vector2i(floori((cen.x + far) / rs), floori((cen.y + far) / rs))
	for kx in range(k0.x, k1.x + 1):
		for kz in range(k0.y, k1.y + 1):
			var s := site(content, Vector2i(kx, kz))
			if s.is_empty():
				continue
			var mp := mark_pos(content, s)
			var d := Vector2(mp.x, mp.z).distance_to(cen)
			if d < near or d > far:
				continue
			out.append([mp.x, mp.y, mp.z, pickup_colour(s["kind"])])
	return out

# A dye stone: a tall, weathered standing stone whose top is soaked in the pigment's colour, with runs of dye down
# its sides, so a patch can be spotted from a long way off. Solid, so you can climb it for a look round.
static func marker(kind: String) -> Node3D:
	var root := Node3D.new()
	var col := pickup_colour(kind)
	BugParts.begin("pig_mark_" + kind)
	var stone := BugParts.shape(14, 10,
		func(t: float) -> Vector3: return Vector3(0, 0, -t),
		func(t: float) -> Vector2:
			var r := lerpf(0.13, 0.075, t) * (sqrt(maxf(0.0, (1.0 - t) / 0.08)) if t > 0.92 else 1.0)
			return Vector2(r * 1.15, r * 0.85),
		func(t: float, a: float) -> float:
			return 1.0 + 0.07 * sin(a * 3.0 + t * 9.0) + 0.05 * sin(a * 7.0 - t * 17.0),
		func(t: float, a: float) -> Color:
			var grey := Color(0.56, 0.54, 0.5) * (0.85 + 0.15 * sin(a * 5.0 + t * 23.0))
			# The stained top, with a ragged lower edge and a few long runs where the dye dripped down.
			var edge := 0.55 + 0.05 * sin(a * 4.0) + 0.04 * sin(a * 9.0 + 1.3)
			var run := maxf(0.0, sin(a * 3.0 + 0.7)) * maxf(0.0, sin(a * 11.0)) * 0.45
			if t > edge - run:
				return col * (0.88 + 0.12 * sin(a * 6.0 + t * 31.0))
			return grey)
	BugParts.end()
	var mi := BugParts.add(root, stone, mat("powder"), Vector3.ZERO, Vector3(PI * 0.5, 0, 0.06))
	mi.scale = Vector3.ONE * MARK_HEIGHT
	mi.visibility_range_end = 320.0
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = MARK_HEIGHT * 0.11
	cyl.height = MARK_HEIGHT
	cs.shape = cyl
	cs.position = Vector3(0, MARK_HEIGHT * 0.5, 0)
	body.add_child(cs)
	root.add_child(body)
	return root

static func spawn(content: Node, key: Vector2i, s: Dictionary) -> void:
	var m: Main = content.m
	if not m.stream.region_done.has(key) and not m.stream.region_nodes.has(key):
		return   # the region is gone; the patch comes back with it
	var p := Pickup.new()
	p.kind = s["kind"]
	p.amount = randi_range(3, 6)
	p.home = s["pos"]
	p.freeze = true
	p.depleted.connect(func(): content.get_tree().create_timer(REGROW).timeout.connect(spawn.bind(content, key, s)))
	m.stream.region_node(key).add_child(p)
	p.global_position = s["pos"]

# ---------- Looks ----------

static var _mats := {}

static func mat(name: String) -> StandardMaterial3D:
	if _mats.has(name):
		return _mats[name]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	match name:
		"gloss":    # berries
			m.roughness = 0.18
			m.metallic_specular = 0.8
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
		"petal":
			m.roughness = 0.55
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.backlight_enabled = true
			m.backlight = Color(0.5, 0.42, 0.05)
		"powder":   # ochre, chalk, charcoal
			m.roughness = 0.97
		_:
			m.roughness = 0.75
	_mats[name] = m
	return m

# A lumpy ball (ochre clods, chalk lumps, woad balls) of colour col, its spots darker or lighter.
static func lump_mesh(v: int, col: Color, rough: float) -> ArrayMesh:
	return BugParts.shape(12, 16,
		func(t: float) -> Vector3: return Vector3(0, 0, lerpf(0.5, -0.5, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * t), 0.0))
			return Vector2(r * 0.55, r * (0.45 + 0.05 * float(v))),
		func(t: float, a: float) -> float:
			return 1.0 + rough * (sin(a * (3.0 + float(v)) + t * 7.0) * 0.6 + sin(a * 7.0 - t * 11.0 + float(v)) * 0.4),
		func(t: float, a: float) -> Color:
			var h := fposmod(sin(t * 77.1 + a * 41.3 + float(v) * 13.0) * 43758.5, 1.0)
			return col * (0.78 if h > 0.85 else (1.12 if h < 0.08 else lerpf(0.92, 1.05, 0.5 + 0.5 * sin(a * 2.0 + t * 3.0)))))

# A curved petal or leaf: a thin bowl of length 1 along -Z.
static func petal_mesh(col: Color, tip: Color, width: float, cup: float) -> ArrayMesh:
	return BugParts.shape(10, 12,
		func(t: float) -> Vector3: return Vector3(0, cup * sin(PI * t) * 0.5, lerpf(0.0, -1.0, t)),
		func(t: float) -> Vector2:
			var r := sin(PI * pow(t, 0.75))
			return Vector2(r * width, r * 0.04),
		BugParts.one,
		func(t: float, _a: float) -> Color: return col.lerp(tip, t * t))

# Builds a pigment patch's pile. s is its size; the ground is at `ground`. Returns its pieces, bottom first.
static func build(root: Node3D, kind: String, s: float, ground: float, rng: RandomNumberGenerator) -> Array:
	var pieces: Array = []
	var col := pickup_colour(kind)
	match kind:
		"berry":
			# A spray of elderberries on thin red stalks, with a few fallen ones round it.
			BugParts.begin("pig_berry")
			var berry := BugParts.ellipsoid(0.5, 0.5, 0.5, Color(0.2, 0.05, 0.22))
			var stalk := BugParts.limb(1.0, [0.0, 0.05, 1.0, 0.03], Color(0.5, 0.12, 0.15))
			var leaf := petal_mesh(Color(0.2, 0.42, 0.12), Color(0.28, 0.5, 0.15), 0.32, 0.2)
			BugParts.end()
			for k in 2:
				var lf := BugParts.add(root, leaf, mat("leaf"), Vector3(0, ground + s * 0.04, 0), Vector3(0.1, rng.randf() * TAU, 0))
				lf.scale = Vector3.ONE * s * 1.6
				pieces.append(lf)
			for p in pile_spots(16, s * 0.8, s * 0.7, rng):
				var b := BugParts.add(root, berry, mat("gloss"), Vector3(p.x, ground + p.y + s * 0.2, p.z))
				b.scale = Vector3.ONE * s * rng.randf_range(0.32, 0.42)
				pieces.append(b)
			for k in 3:
				var st := BugParts.add(root, stalk, mat("leaf"), Vector3(rng.randf_range(-0.3, 0.3) * s, ground + s * 0.9, rng.randf_range(-0.3, 0.3) * s), Vector3(-1.2 + rng.randf() * 0.4, rng.randf() * TAU, 0))
				st.scale = Vector3.ONE * s * 0.7
				pieces.append(st)
		"petal":
			# A drift of glossy yellow buttercup petals.
			BugParts.begin("pig_petal")
			var petal := petal_mesh(Color(1.0, 0.82, 0.12), Color(1.0, 0.9, 0.35), 0.45, 0.35)
			BugParts.end()
			for p in pile_spots(14, s * 0.9, s * 0.45, rng):
				var pt := BugParts.add(root, petal, mat("petal"), Vector3(p.x, ground + p.y + s * 0.05, p.z), Vector3(rng.randf_range(-0.5, 0.2), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
				pt.scale = Vector3.ONE * s * rng.randf_range(0.7, 0.95)
				pieces.append(pt)
		"ochre", "chalk", "woad":
			# Clods of red earth, white chalk lumps, or the dark blue balls woad leaves are crushed and rolled into.
			var base := col
			if kind == "woad":
				base = Color(0.16, 0.22, 0.42)
			var rough := 0.12 if kind != "woad" else 0.06
			BugParts.begin("pig_" + kind)
			var lumps: Array = []
			for v in 3:
				lumps.append(lump_mesh(v, base, rough))
			var dust := BugParts.ellipsoid(0.5, 0.12, 0.5, base * 1.05)
			BugParts.end()
			var heap := BugParts.add(root, dust, mat("powder"), Vector3(0, ground + s * 0.02, 0))
			heap.scale = Vector3(2.2, 1.0, 2.2) * s
			pieces.append(heap)
			for p in pile_spots(9, s * 0.7, s * 0.55, rng):
				var l := BugParts.add(root, lumps[rng.randi() % 3], mat("gloss" if kind == "woad" else "powder"), Vector3(p.x, ground + p.y + s * 0.18, p.z), Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
				l.scale = Vector3.ONE * s * rng.randf_range(0.55, 0.8)
				pieces.append(l)
		"charcoal":
			# Sticks of charcoal, cracked into squares, with black dust under them.
			BugParts.begin("pig_charcoal")
			var stick := BugParts.limb(1.0, [0.0, 0.13, 0.5, 0.15, 1.0, 0.12], Color(0.09, 0.08, 0.08), Color(0.16, 0.15, 0.15), 5, 0, 10, 7, 1.0, 0.5)
			var dust := BugParts.ellipsoid(0.5, 0.1, 0.5, Color(0.06, 0.06, 0.06))
			BugParts.end()
			var heap := BugParts.add(root, dust, mat("powder"), Vector3(0, ground + s * 0.02, 0))
			heap.scale = Vector3(2.0, 1.0, 2.0) * s
			pieces.append(heap)
			for k in 6:
				var a := rng.randf() * TAU
				var stk := BugParts.add(root, stick, mat("powder"), Vector3(cos(a) * s * 0.3, ground + s * (0.15 + 0.12 * float(k / 2)), sin(a) * s * 0.3), Vector3(0.0, rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
				stk.scale = Vector3.ONE * s * rng.randf_range(1.2, 1.6)
				pieces.append(stk)
		"henna":
			# Dried olive henna leaves on a little heap of the orange dye they make.
			BugParts.begin("pig_henna")
			var leaf := petal_mesh(Color(0.42, 0.45, 0.18), Color(0.5, 0.48, 0.2), 0.3, 0.15)
			var heap_m := BugParts.ellipsoid(0.5, 0.3, 0.5, Color(0.86, 0.42, 0.12))
			BugParts.end()
			var heap := BugParts.add(root, heap_m, mat("powder"), Vector3(0, ground + s * 0.05, 0))
			heap.scale = Vector3(1.8, 1.0, 1.8) * s
			pieces.append(heap)
			for p in pile_spots(10, s * 0.8, s * 0.35, rng):
				var lf := BugParts.add(root, leaf, mat("leaf"), Vector3(p.x, ground + p.y + s * 0.2, p.z), Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
				lf.scale = Vector3.ONE * s * rng.randf_range(0.7, 0.9)
				pieces.append(lf)
	return pieces

static func pile_spots(n: int, radius: float, height: float, rng: RandomNumberGenerator) -> Array:
	return ResourceModel.pile_spots(n, radius, height, rng)
