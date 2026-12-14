class_name ResourceModel
extends RefCounted

# What each resource looks like, built in code at an ant's scale. Every resource is a small pile of
# separate pieces, ordered bottom first, so a pile can lose its top pieces one at a time as it is
# taken (see Pickup.update_look). Meshes and materials are built once per kind (and biome) and shared.
#
#   sugar    a heap of pale golden sugar grains: bevelled cubes, some chipped, glinting
#   pebble   rounded, pitted grains of stone in mixed sizes; the rock type follows the biome
#   fiber    torn leaf fragments with veins and ragged edges, curled, plus chewed strands; the leaf
#            colour follows the biome (green, dry tan, olive, withered red-brown, dark, straw)
#   silk     a tangled wad of fine shining threads with dew drops on it
#   resin    translucent amber drips and a pooled blob, light glowing through
#   crystal  six-sided quartz crystals growing from a rock base, glowing faintly in the dark
#   glow     soft, gel-like glowing droplets
#   shell    freshwater mussel valves (dark ringed outside, pearly inside) and small pond snail shells
#   relic    one per far biome, each a natural wonder:
#              desert     a desert rose: rosettes of bladed sandy gypsum crystals
#              highlands  an amethyst geode, split open
#              tundra     an ice crystal cluster
#              swamp      a nugget of ancient amber with an insect trapped inside
#              savanna    a golden pyritised ammonite fossil in stone
#
# Each kind's pile also gets a soft contact shadow on the ground under it, and sinks in slightly.

const SUGAR := Color(0.98, 0.9, 0.66)

# Biome ids (the same numbers as Main's).
const FOREST := 0
const DESERT := 1
const HIGHLANDS := 2
const TUNDRA := 3
const SWAMP := 4
const SAVANNA := 5
const PLAINS := 6

static var _mats := {}
static var _shadow_tex: GradientTexture2D

# Builds the look of one resource pile. s is its size (the collision radius); the ground is at y = -s.
# Returns {"root": Node3D, "pieces": Array of Node3D, bottom first}.
static func build(kind: String, biome: int, s: float, seed_v: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var root := Node3D.new()
	var pieces: Array = []
	var ground := -s * 0.97   # slightly sunk into the ground
	match kind:
		"sugar":
			BugParts.begin("res_sugar")
			var meshes: Array = []
			for v in 3:
				meshes.append(grain_mesh(v))
			BugParts.end()
			for p in pile_spots(18, s * 0.85, s * 0.45, rng):
				var sc := s * rng.randf_range(0.2, 0.3)
				var g := BugParts.add(root, meshes[rng.randi_range(0, 2)], mat("sugar"), Vector3(p.x, ground + p.y + sc * 0.4, p.z), Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
				g.scale = Vector3.ONE * sc
				pieces.append(g)
		"pebble":
			BugParts.begin("res_pebble_%d" % biome)
			var meshes: Array = []
			for v in 3:
				meshes.append(stone_mesh(v, biome))
			BugParts.end()
			for p in pile_spots(7, s * 0.85, s * 0.4, rng):
				var sc := s * rng.randf_range(0.45, 0.7)
				var st := BugParts.add(root, meshes[rng.randi_range(0, 2)], mat("pebble"), Vector3(p.x, ground + p.y + sc * 0.38, p.z), Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
				st.scale = Vector3.ONE * sc
				pieces.append(st)
		"silk":
			BugParts.begin("res_silk")
			var bundles: Array = []
			for v in 3:
				bundles.append(silk_bundle_mesh(v))
			var drop := BugParts.ellipsoid(0.08, 0.07, 0.08, Color.WHITE, 10, 6)
			BugParts.end()
			for k in 6:
				var b := Node3D.new()
				b.position = Vector3(rng.randf_range(-0.4, 0.4) * s, ground + s * (0.3 + 0.12 * float(k)), rng.randf_range(-0.4, 0.4) * s)
				b.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
				b.scale = Vector3.ONE * s * rng.randf_range(0.8, 1.1)
				root.add_child(b)
				BugParts.add(b, bundles[k % 3], mat("silk"))
				if k % 2 == 0:
					BugParts.add(b, drop, mat("dew"), Vector3(rng.randf_range(-0.2, 0.2), 0.2, rng.randf_range(-0.2, 0.2)))
				pieces.append(b)
		"resin":
			BugParts.begin("res_resin")
			var dropm := BugParts.ellipsoid(0.5, 0.4, 0.56, Color.WHITE, 16, 10)
			var pool := BugParts.ellipsoid(1.0, 0.4, 0.8, Color.WHITE, 22, 12)
			var speck := BugParts.ellipsoid(0.12, 0.06, 0.18, Color(0.15, 0.08, 0.04), 8, 6)
			BugParts.end()
			var base := BugParts.add(root, pool, mat("resin"), Vector3(0, ground + s * 0.08, 0))
			base.scale = Vector3(1.0, 0.9, 0.8) * s * 0.7
			BugParts.add(base, speck, mat("speck"), Vector3(0.2, 0.1, -0.1))
			pieces.append(base)
			for p in pile_spots(4, s * 0.55, s * 0.25, rng):
				var sc := s * rng.randf_range(0.45, 0.65)
				var d := BugParts.add(root, dropm, mat("resin"), Vector3(p.x, ground + p.y + sc * 0.3, p.z), Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, 0.0))
				d.scale = Vector3.ONE * sc
				pieces.append(d)
		"crystal":
			BugParts.begin("res_crystal")
			var base := stone_mesh(0, -2)
			var prism := hex_crystal_mesh(Color(0.75, 0.7, 1.0))
			BugParts.end()
			var rock := BugParts.add(root, base, mat("cave_rock"), Vector3(0, ground + s * 0.1, 0))
			rock.scale = Vector3(1.3, 0.6, 1.3) * s
			pieces.append(rock)
			for k in 7:
				var a := rng.randf() * TAU
				var c := BugParts.add(root, prism, mat("crystal"), Vector3(cos(a) * s * 0.35 * rng.randf(), ground + s * 0.25, sin(a) * s * 0.35 * rng.randf()))
				c.rotation = Vector3(PI * 0.5 + rng.randf_range(-0.55, 0.55), rng.randf() * TAU, 0.0)
				c.scale = Vector3.ONE * s * rng.randf_range(0.45, 0.9) * (1.4 if k == 0 else 1.0)
				pieces.append(c)
			var glint := OmniLight3D.new()
			glint.light_color = Color(0.55, 0.5, 1.0)
			glint.light_energy = 0.9
			glint.omni_range = 7.0
			glint.shadow_enabled = false
			glint.distance_fade_enabled = true
			glint.distance_fade_begin = 35.0
			glint.distance_fade_length = 15.0
			glint.position.y = s * 1.5
			root.add_child(glint)
		"glow":
			BugParts.begin("res_glow")
			var blob := BugParts.shape(14, 18,
				func(t: float) -> Vector3: return Vector3(0, 0.0, lerpf(0.5, -0.5, t)),
				func(t: float) -> Vector2:
					var r := sqrt(maxf(sin(PI * t), 0.0))
					return Vector2(r * 0.5, r * 0.36),
				func(t: float, a: float) -> float: return 1.0 + 0.06 * sin(a * 3.0 + t * 5.0),
				func(_t: float, _a: float) -> Color: return Color.WHITE)
			BugParts.end()
			for p in pile_spots(4, s * 0.55, s * 0.25, rng):
				var g := BugParts.add(root, blob, mat("glow"), Vector3(p.x, ground + s * 0.35 + p.y, p.z), Vector3(0, rng.randf() * TAU, 0))
				g.scale = Vector3(1.0, rng.randf_range(0.8, 1.0), 1.0) * s * rng.randf_range(0.9, 1.3)
				pieces.append(g)
		"shell":
			BugParts.begin("res_shell")
			var outer := mussel_mesh(false)
			var inner := mussel_mesh(true)
			var snail := snail_mesh()
			BugParts.end()
			for k in 4:
				var piece := Node3D.new()
				var p := Vector3(rng.randf_range(-0.6, 0.6) * s, ground + s * (0.15 + 0.1 * float(k)), rng.randf_range(-0.6, 0.6) * s)
				piece.position = p
				piece.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
				piece.scale = Vector3.ONE * s * rng.randf_range(0.8, 1.05) * (1.0 if k == 3 else 1.5)
				root.add_child(piece)
				if k == 3:
					BugParts.add(piece, snail, mat("snail"))
				else:
					# A valve lying open side up shows its pearly inside; the other lies dark side up.
					var v := Node3D.new()
					if k != 1:
						v.rotation.x = PI
						v.position.y = 0.17
					piece.add_child(v)
					BugParts.add(v, outer, mat("mussel"))
					BugParts.add(v, inner, mat("nacre"))
				pieces.append(piece)
		"relic":
			pieces = build_relic(root, biome, s, ground, rng)
		"berry", "petal", "ochre", "woad", "chalk", "charcoal", "henna":
			pieces = Pigments.build(root, kind, s, ground, rng)   # dye pigments: see pigments.gd
		"ash":
			# A soft grey heap of wood ash with a few black bits of charcoal in it.
			BugParts.begin("res_ash")
			var heap := Pigments.lump_mesh(1, Color(0.6, 0.58, 0.55), 0.12)
			var heap2 := Pigments.lump_mesh(2, Color(0.5, 0.49, 0.47), 0.1)
			var bit := Pigments.lump_mesh(3, Color(0.07, 0.065, 0.06), 0.3)
			BugParts.end()
			for p in pile_spots(9, s * 0.95, s * 0.5, rng):
				var a := BugParts.add(root, heap if rng.randf() < 0.6 else heap2, Pigments.mat("powder"), Vector3(p.x, ground + p.y + s * 0.12, p.z), Vector3(0, rng.randf() * TAU, 0))
				a.scale = Vector3(s * rng.randf_range(0.8, 1.1), s * rng.randf_range(0.35, 0.5), s * rng.randf_range(0.8, 1.1))
				pieces.append(a)
			for k in 4:
				var b := BugParts.add(root, bit, Pigments.mat("powder"), Vector3(rng.randf_range(-0.5, 0.5) * s, ground + s * 0.35, rng.randf_range(-0.5, 0.5) * s), Vector3(rng.randf(), rng.randf() * TAU, 0))
				b.scale = Vector3.ONE * s * 0.25
				pieces.append(b)
		"scent":
			# Waxy cream beads of termite scent where a worker fell. They smell of its colony, and glow
			# faintly so they can be found in a dark tunnel.
			BugParts.begin("res_scent")
			var bead := BugParts.ellipsoid(0.5, 0.36, 0.5, Color.WHITE, 12, 8)
			BugParts.end()
			for p in pile_spots(6, s * 0.7, s * 0.3, rng):
				var sb := BugParts.add(root, bead, mat("scent"), Vector3(p.x, ground + p.y + s * 0.12, p.z), Vector3(0, rng.randf() * TAU, 0))
				sb.scale = Vector3.ONE * s * rng.randf_range(0.35, 0.55)
				pieces.append(sb)
		_:
			# Leaf fiber.
			BugParts.begin("res_fiber_%d" % biome)
			var leaves: Array = []
			for v in 3:
				leaves.append(leaf_mesh(v, biome))
			var strand := BugParts.limb(1.0, [0.0, 0.03, 1.0, 0.018], leaf_colour(biome) * 0.85)
			BugParts.end()
			for k in 3:
				var st := BugParts.add(root, strand, mat("leaf"), Vector3(rng.randf_range(-0.5, 0.5) * s, ground + s * 0.08, rng.randf_range(-0.5, 0.5) * s), Vector3(0.0, rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
				st.scale = Vector3.ONE * s * 0.8
				pieces.append(st)
			for k in 5:
				var lf := BugParts.add(root, leaves[k % 3], mat("leaf"), Vector3(rng.randf_range(-0.35, 0.35) * s, ground + s * (0.1 + 0.11 * float(k)), rng.randf_range(-0.35, 0.35) * s), Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25)))
				lf.scale = Vector3.ONE * s * rng.randf_range(1.0, 1.3)
				pieces.append(lf)
	root.add_child(contact_shadow(s * (2.6 if kind != "relic" else 3.2)))
	return {"root": root, "pieces": pieces}

# Spots for a heap: spread on the ground for the first pieces, then higher and closer in.
static func pile_spots(n: int, radius: float, height: float, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	for i in n:
		var f := float(i) / float(maxi(n - 1, 1))
		var r := radius * lerpf(1.0, 0.2, f) * sqrt(rng.randf_range(0.3, 1.0))
		var a := rng.randf() * TAU
		out.append(Vector3(cos(a) * r, height * f, sin(a) * r))
	return out

# A soft dark patch projected onto the ground under a pile.
static func contact_shadow(size: float) -> Decal:
	if _shadow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.55))
		g.set_color(1, Color(0, 0, 0, 0.0))
		_shadow_tex = GradientTexture2D.new()
		_shadow_tex.gradient = g
		_shadow_tex.fill = GradientTexture2D.FILL_RADIAL
		_shadow_tex.fill_from = Vector2(0.5, 0.5)
		_shadow_tex.fill_to = Vector2(0.5, 0.0)
		_shadow_tex.width = 64
		_shadow_tex.height = 64
	var d := Decal.new()
	d.texture_albedo = _shadow_tex
	d.size = Vector3(size, size * 0.6, size)
	d.position.y = -size * 0.15
	d.cull_mask = 1
	d.distance_fade_enabled = true
	d.distance_fade_begin = 28.0
	d.distance_fade_length = 10.0
	d.upper_fade = 0.2
	d.lower_fade = 0.4
	return d

# ---------- Materials (shared) ----------

static func mat(name: String) -> Material:
	if _mats.has(name):
		return _mats[name]
	var m: StandardMaterial3D
	match name:
		"sugar":
			m = BugParts.chitin(SUGAR, 0.08, 0.9, 0.0, 12.0)
			m.metallic_specular = 0.9
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_strength = 0.4
			m.backlight_enabled = true
			m.backlight = Color(0.6, 0.5, 0.3)
			m.normal_scale = 0.1
		"pebble":
			m = BugParts.chitin(Color.WHITE, 0.75, 0.0, 0.0, 9.0)
			m.normal_scale = 0.6
		"cave_rock":
			m = BugParts.chitin(Color(0.3, 0.28, 0.3), 0.8, 0.0, 0.0, 9.0)
			m.normal_scale = 0.6
		"silk":
			m = BugParts.chitin(Color(0.96, 0.96, 0.98), 0.25, 0.6)
			m.rim = 0.6
			m.rim_tint = 0.2
			m.backlight_enabled = true
			m.backlight = Color(0.7, 0.7, 0.75)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"dew":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.85, 0.92, 1.0, 0.35)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.0
			m.metallic_specular = 1.0
			m.rim_enabled = true
			m.rim = 1.0
		"resin":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.78, 0.4, 0.05, 0.62)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			m.roughness = 0.04
			m.clearcoat_enabled = true
			m.clearcoat = 1.0
			m.backlight_enabled = true
			m.backlight = Color(1.0, 0.55, 0.1)
			m.emission_enabled = true
			m.emission = Color(0.7, 0.28, 0.03)
			m.emission_energy_multiplier = 0.25
		"speck":
			m = BugParts.chitin(Color(0.15, 0.08, 0.04), 0.5, 0.0)
		"crystal":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.7, 0.62, 1.0, 0.75)
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			m.roughness = 0.03
			m.metallic_specular = 1.0
			m.emission_enabled = true
			m.emission = Color(0.45, 0.35, 1.0)
			m.emission_energy_multiplier = 1.2
			m.rim_enabled = true
			m.rim = 0.6
		"glow":
			m = BugParts.soft(Color(0.85, 1.0, 0.45), 0.15, 0.6, 1.0)
			m.emission_enabled = true
			m.emission = Color(0.6, 0.95, 0.15)
			m.emission_energy_multiplier = 2.0
		"scent":
			m = BugParts.soft(Color(0.95, 0.86, 0.62), 0.3, 0.55, 0.6)
			m.emission_enabled = true
			m.emission = Color(0.55, 0.42, 0.18)
			m.emission_energy_multiplier = 0.35
		"mussel":
			m = BugParts.chitin(Color.WHITE, 0.45, 0.4)
		"nacre":
			# Mother-of-pearl: shifting pinks and blues at glancing angles.
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.94, 0.88, 0.9)
			m.metallic = 0.55
			m.roughness = 0.12
			m.clearcoat_enabled = true
			m.clearcoat = 1.0
			m.rim_enabled = true
			m.rim = 1.0
			m.rim_tint = 0.0
			m.emission_enabled = true
			m.emission = Color(0.35, 0.3, 0.4)
			m.emission_energy_multiplier = 0.25
		"snail":
			m = BugParts.chitin(Color.WHITE, 0.35, 0.5)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"leaf":
			m = BugParts.soft(Color.WHITE, 0.55, 0.25)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.backlight = Color(0.45, 0.5, 0.2)
		_:
			m = BugParts.chitin(Color.WHITE, 0.4, 0.3)
	_mats[name] = m
	return m

# ---------- Shapes ----------

# A sugar grain: a bevelled cube. Variant 2 has a chipped corner.
static func grain_mesh(v: int) -> ArrayMesh:
	var lengths := [1.0, 1.25, 0.9]
	var ln: float = lengths[v]
	return BugParts.shape(10, 24,
		func(t: float) -> Vector3: return Vector3(0, 0, lerpf(ln * 0.5, -ln * 0.5, t)),
		func(t: float) -> Vector2:
			var k := pow(maxf(sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)), 0.0), 0.05)
			return Vector2(0.5 * k, 0.5 * k),
		func(t: float, a: float) -> float:
			if v == 2 and t > 0.7 and cos(a) > 0.3 and sin(a) > 0.3:
				return 0.8   # chipped
			return 1.0,
		func(t: float, a: float) -> Color:
			return Color(1, 1, 1) * lerpf(0.92, 1.06, 0.5 + 0.5 * sin(a * 2.0 + t * 3.0)), 9.0)

# A rounded, pitted stone. biome picks the rock type (-2: dark cave rock).
static func stone_mesh(v: int, biome: int) -> ArrayMesh:
	var base := rock_colour(biome, v)
	var speck := base * 0.55
	var light := base.lerp(Color.WHITE, 0.4)
	return BugParts.shape(14, 18,
		func(t: float) -> Vector3: return Vector3(0, 0, lerpf(0.5, -0.5, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * t), 0.0))
			return Vector2(r * 0.55, r * (0.4 + 0.05 * float(v))),
		func(t: float, a: float) -> float:
			return 1.0 + 0.08 * sin(a * (2.0 + float(v)) + t * 5.0) + 0.05 * sin(a * 5.0 - t * 9.0 + float(v)),
		func(t: float, a: float) -> Color:
			var h := fposmod(sin(t * 91.7 + a * 37.3 + float(v) * 11.0) * 43758.5, 1.0)
			if h > 0.86:
				return speck
			if h < 0.06:
				return light
			return base * lerpf(0.9, 1.08, 0.5 + 0.5 * sin(a * 3.0 + t * 4.0)))

static func rock_colour(biome: int, v: int) -> Color:
	var options: Array
	match biome:
		DESERT:
			options = [Color(0.82, 0.58, 0.36), Color(0.88, 0.7, 0.48), Color(0.74, 0.48, 0.3)]   # sandstone
		HIGHLANDS:
			options = [Color(0.36, 0.38, 0.42), Color(0.45, 0.46, 0.5), Color(0.3, 0.31, 0.35)]   # slate and flint
		TUNDRA:
			options = [Color(0.72, 0.74, 0.76), Color(0.6, 0.62, 0.66), Color(0.8, 0.8, 0.8)]    # pale granite
		SWAMP:
			options = [Color(0.3, 0.32, 0.26), Color(0.36, 0.38, 0.3), Color(0.26, 0.26, 0.22)]  # dark mossy stone
		SAVANNA:
			options = [Color(0.66, 0.36, 0.24), Color(0.72, 0.45, 0.3), Color(0.58, 0.32, 0.22)] # red laterite
		-2:
			options = [Color(0.32, 0.3, 0.32), Color(0.32, 0.3, 0.32), Color(0.32, 0.3, 0.32)]
		_:
			options = [Color(0.7, 0.68, 0.64), Color(0.78, 0.7, 0.6), Color(0.6, 0.6, 0.62)]  # mixed river stone
	return options[v % 3]

static func leaf_colour(biome: int) -> Color:
	match biome:
		DESERT:
			return Color(0.72, 0.62, 0.42)    # dry tan
		HIGHLANDS:
			return Color(0.42, 0.48, 0.24)    # olive
		TUNDRA:
			return Color(0.55, 0.3, 0.2)      # withered red-brown
		SWAMP:
			return Color(0.22, 0.36, 0.16)    # dark green
		SAVANNA:
			return Color(0.8, 0.7, 0.38)      # straw
	return Color(0.32, 0.58, 0.2)             # fresh green

# A torn leaf fragment: a curled sheet with a midrib, side veins and a ragged edge.
static func leaf_mesh(v: int, biome: int) -> ArrayMesh:
	var key := BugParts._key()
	if key != "" and BugParts._cache.has(key):
		return BugParts._cache[key]
	var col := leaf_colour(biome)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 12
	var nv := 8
	var length := 1.1 + 0.15 * float(v)
	for i in nu + 1:
		var u := float(i) / float(nu)
		# Ragged, torn outline: the half-width wobbles along the length.
		var half := 0.42 * sin(PI * clampf(u * 0.9 + 0.1, 0.0, 1.0)) * (0.8 + 0.25 * sin(u * 23.0 + float(v) * 2.0))
		for j in nv + 1:
			var w := lerpf(-1.0, 1.0, float(j) / float(nv))
			var x := w * half
			var y := 0.18 * w * w + 0.1 * sin(u * PI) * float(v % 2)   # curled edges
			var z := lerpf(length * 0.5, -length * 0.5, u)
			var vein := (1.0 - smoothstep(0.0, 0.08, absf(w))) + (1.0 - smoothstep(0.0, 0.05, absf(fposmod(u * 6.0 + absf(w) * 1.5, 1.0) - 0.5))) * 0.5
			st.set_color(col.lerp(col * 1.35, clampf(vein, 0.0, 1.0)))
			st.add_vertex(Vector3(x, y, z))
	for i in nu:
		for j in nv:
			var a := i * (nv + 1) + j
			var b := a + 1
			var c := a + nv + 1
			var d := c + 1
			st.add_index(a); st.add_index(c); st.add_index(b)
			st.add_index(b); st.add_index(c); st.add_index(d)
	st.generate_normals()
	var mesh := st.commit()
	if key != "":
		BugParts._cache[key] = mesh
	return mesh

# A tangle of fine threads looping round a small bundle.
static func silk_bundle_mesh(v: int) -> ArrayMesh:
	var key := BugParts._key()
	if key != "" and BugParts._cache.has(key):
		return BugParts._cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 400 + v
	var r := 0.022
	for strand in 26:
		# Each thread follows a wobbly loop around the bundle.
		var axis := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var ortho := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
		var radius := rng.randf_range(0.25, 0.5)
		var turns := rng.randf_range(0.6, 1.3)
		var prev := Vector3.ZERO
		var n := 18
		for k in n + 1:
			var ang := float(k) / float(n) * TAU * turns
			var p := (ortho.rotated(axis, ang) * radius + axis * sin(ang * 2.0) * 0.08) * Vector3(1.0, 0.6, 1.4)
			if k > 0:
				var dir := (p - prev).normalized()
				var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized() * r
				var up := dir.cross(side).normalized() * r
				for q: Vector3 in [prev - side, p - side, p + side, prev - side, p + side, prev + side, prev - up, p - up, p + up, prev - up, p + up, prev + up]:
					st.add_vertex(q)
			prev = p
	st.generate_normals()
	var mesh := st.commit()
	if key != "":
		BugParts._cache[key] = mesh
	return mesh

static func teardrop_mesh() -> ArrayMesh:
	# A drop: round and heavy at the bottom (+Z end), drawn up to a soft point at the top (-Z end).
	return BugParts.shape(18, 18,
		func(t: float) -> Vector3: return Vector3(0, 0, lerpf(-0.6, 0.4, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * t), 0.0)) * lerpf(0.3, 1.0, smoothstep(0.0, 0.75, t)) * 0.45
			return Vector2(r, r),
		BugParts.one, func(_t: float, _a: float) -> Color: return Color.WHITE)

# A six-sided crystal growing up from its base, with a pointed tip.
static func hex_crystal_mesh(col: Color) -> ArrayMesh:
	return BugParts.shape(10, 6,
		func(t: float) -> Vector3: return Vector3(0, 0, -t * 1.6),
		func(t: float) -> Vector2:
			var r := 0.18 * (1.0 if t < 0.75 else (1.0 - t) / 0.25)
			return Vector2(r, r),
		BugParts.one,
		func(t: float, _a: float) -> Color: return col.lerp(Color.WHITE, t * 0.4))

# One valve of a freshwater mussel: a shallow oval cup. outer = dark with growth rings; inner = nacre.
static func mussel_mesh(inner: bool) -> ArrayMesh:
	if inner:
		# The pearly lining: a thin oval on the open side of the valve.
		return BugParts.shape(16, 20,
			func(t: float) -> Vector3: return Vector3(0, -0.02, lerpf(0.5, -0.5, t)),
			func(t: float) -> Vector2:
				var r := sqrt(maxf(sin(PI * t), 0.0)) * lerpf(1.0, 0.8, t)
				return Vector2(0.33 * r, 0.012 * r),
			BugParts.one,
			func(t: float, _a: float) -> Color: return Color(1.0, 0.95, 0.97).lerp(Color(0.85, 0.9, 1.0), t))
	return BugParts.shape(20, 24,
		func(t: float) -> Vector3: return Vector3(0, 0, lerpf(0.55, -0.55, t)),
		func(t: float) -> Vector2:
			var r := sqrt(maxf(sin(PI * t), 0.0)) * lerpf(1.0, 0.8, t)
			return Vector2(0.36 * r, 0.16 * r),
		func(_t: float, a: float) -> float: return 1.0 if sin(a) > 0.0 else 0.12,   # flat underside: a cup
		func(t: float, a: float) -> Color:
			var ring := pow(absf(sin(t * 28.0)), 12.0)
			return Color(0.32, 0.3, 0.16).lerp(Color(0.16, 0.14, 0.08), ring) * (1.0 if sin(a) > 0.0 else 0.6), 2.0)

# A small pond snail: a tall spiral shell built from whorls of shrinking size, with its opening.
static func snail_mesh() -> ArrayMesh:
	var key := BugParts._key()
	if key != "" and BugParts._cache.has(key):
		return BugParts._cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 70
	var around := 14
	for i in rings + 1:
		var t := float(i) / float(rings)
		var ang := t * TAU * 3.2
		var whorl := 0.24 * pow(0.3, t)   # each whorl smaller
		var c := Vector3(cos(ang) * whorl * 0.6, t * 0.6, sin(ang) * whorl * 0.6)
		var tangent := Vector3(-sin(ang), 0.2, cos(ang)).normalized()
		var n1 := Vector3(cos(ang), 0, sin(ang))
		var n2 := tangent.cross(n1).normalized()
		for j in around:
			var a := TAU * float(j) / float(around)
			var p := c + (n1 * cos(a) + n2 * sin(a)) * whorl
			var band := pow(absf(sin(t * 45.0 + a * 0.3)), 24.0)
			st.set_color(Color(0.78, 0.66, 0.5).lerp(Color(0.45, 0.3, 0.18), band).lerp(Color(0.6, 0.45, 0.32), smoothstep(0.75, 1.0, t)))
			st.add_vertex(p)
	for i in rings:
		for j in around:
			var a := i * around + j
			var b := i * around + (j + 1) % around
			var c := (i + 1) * around + j
			var d := (i + 1) * around + (j + 1) % around
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_normals()
	var mesh := st.commit()
	if key != "":
		BugParts._cache[key] = mesh
	return mesh

# ---------- Relics ----------

static func build_relic(root: Node3D, biome: int, s: float, ground: float, rng: RandomNumberGenerator) -> Array:
	var pieces: Array = []
	var beam_col := Color(1.0, 0.85, 0.4)
	var holder := Node3D.new()
	holder.position.y = ground
	holder.scale = Vector3.ONE * s
	root.add_child(holder)
	match biome:
		DESERT:
			# Desert rose: rosettes of thin bladed gypsum crystals, sandy pink, sparkling.
			beam_col = Color(1.0, 0.72, 0.55)
			BugParts.begin("relic_rose")
			var blade := BugParts.ellipsoid(0.42, 0.035, 0.4, Color.WHITE, 18, 8)
			BugParts.end()
			var m := relic_mat("rose", Color(0.92, 0.7, 0.55), 0.35, 0.0, Color(0.7, 0.4, 0.3), 0.3)
			for r in 3:
				# Each rosette: rings of round blades standing on edge, the outer ones leaning outward.
				var rose := Node3D.new()
				rose.position = Vector3([0.0, 0.75, -0.6][r], 0.0, [0.0, 0.35, 0.5][r])
				rose.scale = Vector3.ONE * [1.15, 0.75, 0.65][r]
				holder.add_child(rose)
				for ring in 3:
					var n: int = [4, 7, 10][ring]
					var rad: float = [0.08, 0.28, 0.46][ring]
					var size: float = [0.7, 0.9, 1.0][ring]
					var lean: float = [0.15, 0.5, 0.85][ring]
					for k in n:
						var phi := (float(k) + 0.5 * float(ring)) / float(n) * TAU + rng.randf_range(-0.2, 0.2)
						var b := BugParts.add(rose, blade, m, Vector3(sin(phi) * rad, 0.38 * size - 0.04 * float(ring), cos(phi) * rad), Vector3(PI * 0.5 + lean + rng.randf_range(-0.12, 0.12), phi, rng.randf_range(-0.2, 0.2)))
						b.scale = Vector3.ONE * size * rng.randf_range(0.85, 1.1)
				pieces.append(rose)
		HIGHLANDS:
			# An amethyst geode, split open: a rough brown shell, a white agate rim, violet crystals inside.
			beam_col = Color(0.75, 0.5, 1.0)
			BugParts.begin("relic_geode")
			var shell := stone_mesh(1, HIGHLANDS)
			var rim := BugParts.ellipsoid(1.0, 0.06, 1.0, Color.WHITE, 28, 6)
			var hollow := BugParts.ellipsoid(0.82, 0.05, 0.82, Color.WHITE, 28, 6)
			var point := hex_crystal_mesh(Color(0.6, 0.35, 0.9))
			BugParts.end()
			var rock := BugParts.add(holder, shell, relic_mat("geode_rock", Color(0.55, 0.45, 0.38), 0.85, 0.0, Color.BLACK, 0.0), Vector3(0, 0.45, 0))
			rock.scale = Vector3(2.0, 1.2, 2.0)
			BugParts.add(holder, rim, relic_mat("agate", Color(0.92, 0.9, 0.88), 0.3, 0.0, Color.BLACK, 0.0), Vector3(0, 0.9, 0))
			BugParts.add(holder, hollow, relic_mat("geode_in", Color(0.35, 0.18, 0.5), 0.4, 0.0, Color(0.3, 0.1, 0.5), 0.6), Vector3(0, 0.93, 0))
			pieces.append(rock)
			for k in 22:
				var a := rng.randf() * TAU
				var d := sqrt(rng.randf()) * 0.75
				var c := BugParts.add(holder, point, mat("crystal"), Vector3(cos(a) * d, 0.92, sin(a) * d), Vector3(PI * 0.5 - rng.randf_range(0.0, 0.9) * d, rng.randf() * TAU, 0))
				c.scale = Vector3.ONE * rng.randf_range(0.25, 0.45)
		TUNDRA:
			# Ice crystals: tall, clear, six-sided columns and small frost plates on a snow mound.
			beam_col = Color(0.6, 0.9, 1.0)
			BugParts.begin("relic_ice")
			var col := hex_crystal_mesh(Color(0.8, 0.95, 1.0))
			var plate := BugParts.shape(2, 6, func(t: float) -> Vector3: return Vector3(0, 0, lerpf(0.02, -0.02, t)), func(_t: float) -> Vector2: return Vector2(0.5, 0.5), BugParts.one, func(_t: float, _a: float) -> Color: return Color.WHITE)
			var snow := BugParts.ellipsoid(0.9, 0.25, 0.9, Color.WHITE, 24, 10)
			BugParts.end()
			BugParts.add(holder, snow, relic_mat("snow", Color(0.95, 0.97, 1.0), 0.7, 0.0, Color.BLACK, 0.0), Vector3(0, 0.1, 0))
			var ice := relic_mat("ice", Color(0.75, 0.92, 1.0, 0.65), 0.02, 0.0, Color(0.4, 0.8, 1.0), 0.8)
			ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			for k in 7:
				var a := float(k) / 7.0 * TAU + rng.randf() * 0.4
				var c := BugParts.add(holder, col, ice, Vector3(cos(a) * 0.25 * float(k > 0), 0.25, sin(a) * 0.25 * float(k > 0)), Vector3(PI * 0.5 - (0.0 if k == 0 else 0.7), -PI * 0.5 - a, 0))
				c.scale = Vector3.ONE * (1.35 if k == 0 else rng.randf_range(0.75, 1.05))
				pieces.append(c)
			for k in 4:
				var p := BugParts.add(holder, plate, ice, Vector3(rng.randf_range(-0.6, 0.6), 0.45, rng.randf_range(-0.6, 0.6)), Vector3(rng.randf_range(-1.0, 1.0), rng.randf() * TAU, rng.randf_range(-1.0, 1.0)))
				p.scale = Vector3.ONE * 0.6
		SWAMP:
			# A nugget of ancient amber, polished by water, with a prehistoric insect trapped inside.
			beam_col = Color(1.0, 0.65, 0.2)
			BugParts.begin("relic_amber")
			var nugget := BugParts.shape(20, 24, func(t: float) -> Vector3: return Vector3(0, 0, lerpf(0.75, -0.75, t)),
				func(t: float) -> Vector2:
					var r := sqrt(maxf(sin(PI * t), 0.0))
					return Vector2(r * 0.8, r * 0.48),
				func(t: float, a: float) -> float: return 1.0 + 0.1 * sin(a * 3.0 + t * 4.0) + 0.06 * sin(a * 5.0 - t * 7.0),
				func(_t: float, _a: float) -> Color: return Color.WHITE)
			var body := BugParts.ellipsoid(0.07, 0.06, 0.22, Color(0.1, 0.06, 0.03), 10, 8)
			var wing := BugParts.ellipsoid(0.22, 0.01, 0.07, Color(0.3, 0.2, 0.1), 10, 6)
			var leg := BugParts.limb(0.22, [0.0, 0.012, 1.0, 0.006], Color(0.1, 0.06, 0.03))
			BugParts.end()
			var amber := relic_mat("amber", Color(0.95, 0.6, 0.12, 0.42), 0.03, 0.0, Color(0.9, 0.4, 0.05), 0.15)
			amber.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			amber.backlight_enabled = true
			amber.backlight = Color(1.0, 0.6, 0.1)
			var dark := relic_mat("fossil_bug", Color.WHITE, 0.5, 0.0, Color.BLACK, 0.0)
			var bug_root := Node3D.new()
			bug_root.scale = Vector3.ONE * 1.5
			var gem := Node3D.new()
			gem.position.y = 0.45
			gem.rotation = Vector3(0.2, rng.randf() * TAU, 0.1)
			holder.add_child(gem)
			# The insect inside first, then the amber around it.
			gem.add_child(bug_root)
			BugParts.add(bug_root, body, dark, Vector3(0, 0, 0))
			for side in [-1.0, 1.0]:
				BugParts.add(bug_root, wing, dark, Vector3(side * 0.2, 0.04, 0.05), Vector3(0, side * 0.4, 0))
				for k in 3:
					var lg := BugParts.add(bug_root, leg, dark)
					BugParts.place(lg, Vector3(side * 0.04, -0.03, -0.08 + 0.08 * float(k)), Vector3(side * 0.22, -0.12, -0.12 + 0.12 * float(k)))
			BugParts.add(gem, nugget, amber)
			pieces.append(gem)
		_:
			# Savanna (and any other): a golden pyritised ammonite, coiled in a slab of stone.
			beam_col = Color(1.0, 0.8, 0.35)
			BugParts.begin("relic_ammonite")
			var slab := stone_mesh(2, SAVANNA)
			var coil := ammonite_mesh()
			BugParts.end()
			var rock := BugParts.add(holder, slab, relic_mat("slab", Color(0.85, 0.75, 0.62), 0.8, 0.0, Color.BLACK, 0.0), Vector3(0, 0.25, 0))
			rock.scale = Vector3(1.8, 0.7, 1.5)
			var gold := relic_mat("pyrite", Color(0.95, 0.78, 0.4), 0.25, 0.85, Color(0.6, 0.4, 0.1), 0.35)
			var am := BugParts.add(holder, coil, gold, Vector3(0, 0.6, 0), Vector3(PI * 0.5 - 0.4, -PI * 0.75 + rng.randf_range(-0.3, 0.3), 0.0))
			am.scale = Vector3.ONE * 0.6
			pieces.append(rock)
			pieces.append(am)
	# A tall faint beam of light and a glow, so a relic can be seen from far away.
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(beam_col.r, beam_col.g, beam_col.b, 0.18)
	beam_mat.emission_enabled = true
	beam_mat.emission = beam_col
	beam_mat.emission_energy_multiplier = 1.4
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.2
	bm.bottom_radius = 0.12
	bm.height = 90.0
	bm.radial_segments = 8
	bm.rings = 1
	beam.mesh = bm
	beam.material_override = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position.y = 45.0 + s * 2.5
	root.add_child(beam)
	var light := OmniLight3D.new()
	light.light_color = beam_col
	light.light_energy = 1.6
	light.omni_range = 14.0
	light.shadow_enabled = false
	light.position.y = s * 2.0
	root.add_child(light)
	return pieces

static func relic_mat(name: String, col: Color, rough: float, metal: float, glow: Color, glow_energy: float) -> StandardMaterial3D:
	if _mats.has(name):
		return _mats[name]
	var m := BugParts.chitin(col, rough, 0.5 if rough < 0.4 else 0.0, metal, 8.0)
	m.vertex_color_use_as_albedo = name in ["slab", "fossil_bug", "pyrite"]
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow_energy > 0.0:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = glow_energy
	_mats[name] = m
	return m

# A planispiral ammonite: a tube coiling outward in a flat spiral, with ribs across it.
static func ammonite_mesh() -> ArrayMesh:
	var key := BugParts._key()
	if key != "" and BugParts._cache.has(key):
		return BugParts._cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 140
	var around := 12
	for i in rings + 1:
		var t := float(i) / float(rings)
		var ang := t * TAU * 3.5
		var radius := 0.06 * exp(ang * 0.135)
		var tube := radius * 0.42
		var c := Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
		var tangent := Vector3(-sin(ang), 0.0, cos(ang))
		var n1 := Vector3(cos(ang), 0.0, sin(ang))
		var n2 := Vector3.UP
		var rib := pow(absf(sin(ang * 9.0)), 6.0)
		for j in around:
			var a := TAU * float(j) / float(around)
			var r := tube * (1.0 + 0.08 * rib)
			st.set_color(Color.WHITE * lerpf(1.0, 0.7, rib))
			st.add_vertex(c + (n1 * cos(a) + n2 * sin(a) * 0.8) * r)
	for i in rings:
		for j in around:
			var a := i * around + j
			var b := i * around + (j + 1) % around
			var c := (i + 1) * around + j
			var d := (i + 1) * around + (j + 1) % around
			st.add_index(a); st.add_index(c); st.add_index(b)
			st.add_index(b); st.add_index(c); st.add_index(d)
	st.generate_normals()
	var mesh := st.commit()
	if key != "":
		BugParts._cache[key] = mesh
	return mesh
