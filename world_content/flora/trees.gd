class_name Trees
extends RefCounted

# The non-oak trees, built the same way as the oak (oak_tree.gd): wood as one merged mesh in plain
# brown, leaves as a second merged mesh that sways in the wind. Two draw calls per tree, and a
# shape that follows the real tree:
#   spruce  - a straight trunk with whorls of drooping branches, narrowing to a spire
#   pine    - a tall bare trunk with a high crown of flat pads of needles (like a Scots pine)
#   willow  - a short fat trunk, arching limbs, and curtains of hanging strands
#   acacia  - a leaning, forked trunk under a wide flat umbrella of leaves
#   dead    - a grey, bare, crooked trunk with snapped branches

# A tapered rod from a to b, in the wood mesh (or the leaf mesh, for needle strands).
static func rod(b: Flora.Builder, a: Vector3, to: Vector3, r0: float, r1: float, color: Color, seg: int = 6) -> void:
	OakTree.limb(b, a, to, r0, r1, color, seg)

# A flattened lump of leaves or needles.
static func lump(lb: Flora.Builder, p: Vector3, size: Vector3, color: Color, rng: RandomNumberGenerator, seg: int = 6) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = seg
	sm.rings = maxi(3, seg / 2)
	var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(size)
	lb.add(sm, Transform3D(basis, p), color)

static func shade(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)

# ---------- Sharing: build a few of each tree once, reuse them everywhere ----------
# Building a tree takes hundreds of little meshes and shapes. Doing that for every tree as you walk
# would stall the game, so each kind is built a few times (the variants) and every tree placed in
# the world reuses one of them, turned to a random direction. Costs: a few hitches at first, then none.

const VARIANTS := {"oak": 6, "spruce": 6, "pine": 3, "willow": 4, "acacia": 4, "dead": 4,
	"birch": 5, "maple": 6, "redwood": 3, "cypress": 4, "mangrove": 4, "baobab": 3, "marula": 4, "joshua": 5, "palm": 4,
	"larch": 4, "bristlecone": 4, "snow_fir": 4, "dwarf_birch": 5, "cherry": 4, "hawthorn": 4, "poplar": 3}   # the second line: more_trees.gd
static var cache := {}

static func make_variant(kind: String, rng: RandomNumberGenerator, leaf: Color) -> Dictionary:
	var v: Dictionary
	match kind:
		"oak": v = OakTree.make(rng)
		"spruce": v = spruce(rng)
		"pine": v = pine(rng, leaf)
		"willow": v = willow(rng)
		"acacia": v = acacia(rng)
		"dead": v = dead(rng)
		_: v = MoreTrees.make(kind, rng)   # the woodland trees: birch, maple, redwood... (more_trees.gd)
	if not v.get("no_collide", false):   # (knee-high scrub stays knee-high)
		merge_shapes(v)
		grow(v)
	# Needles need more of their cards to stay a dense cone; hanging willow strands look blocky grown, so a
	# willow keeps its full set at any distance (its lite set only casts the shadow).
	var lm = v.get("leaf_mat")
	var conifer: bool = lm != null and lm == FoliageCards.conifer_material()
	v["lite"] = lite_cards(v.get("leaves"), rng, 0.5 if conifer else LITE_SHARE, 1.15 if conifer else LITE_GROW)
	v["lite_far"] = not (lm != null and lm == FoliageCards.willow_material())
	if v.get("wood") is ArrayMesh:
		v["wood"] = with_lods(v["wood"])
	return v

# ---------- Simpler wood far off ----------
# An oak's wood is about 14,000 triangles, and it is drawn again for every shadow slice. Far off, most of those
# triangles are smaller than a pixel. So the wood gets ready-made simpler versions (levels of detail), and Godot
# draws a simpler one the smaller the tree is on screen, for the picture and for the shadows. They are made once,
# with the variant, and kept in the bake.
const WOOD_LOD_MIN := 1500     # a tree with fewer wood triangles than this is left as it is

static func with_lods(mesh: ArrayMesh) -> ArrayMesh:
	var tris := 0
	for si in mesh.get_surface_count():
		tris += mesh.surface_get_array_index_len(si) / 3 if mesh.surface_get_array_index_len(si) > 0 else mesh.surface_get_array_len(si) / 3
	if tris < WOOD_LOD_MIN:
		return mesh
	var im := ImporterMesh.new()
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		if arr[Mesh.ARRAY_INDEX] == null:
			var st := SurfaceTool.new()
			st.create_from(mesh, si)
			st.index()
			arr = st.commit_to_arrays()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mesh.surface_get_material(si))
	im.generate_lods(60.0, 25.0, [])
	var out := im.get_mesh()
	return out if out != null else mesh

# ---------- Lighter leaves ----------
# Leaf cards are most of what the graphics card does in a wood: every card is a see-through square, and a crown is
# many cards deep. So each tree also gets a lite set of its cards: about a third of them, picked mostly from the
# outside of the crown (the inside ones are hidden anyway), each a little bigger. The lite set does two jobs:
#  - it casts the tree's shadow, near and far (the full set casts none): a third of the cards drawn into the shadow
#    map, and the shade on the ground is still dappled, as it is under real leaves;
#  - it is what you see past LEAF_LOD, where a tree is small enough on screen that the difference does not show.
const LEAF_LOD := 70.0        # the full set gives way to the lite set this far from the camera (on High)
static var leaf_lod := LEAF_LOD   # set by the graphics level (graphics.gd): nearer on the lower levels
static var shade_end := 0.0       # how far leaves cast shadows (0: as far as the trees are drawn), set by graphics.gd
const LEAF_LOD_MARGIN := 10.0 # over this much, crossfading
const LITE_SHARE := 0.34      # of the cards kept
const LITE_GROW := 1.3        # how much bigger each kept card is

static func lite_cards(mesh: Mesh, rng: RandomNumberGenerator, share: float, grow_k: float) -> ArrayMesh:
	if mesh == null or mesh.get_surface_count() != 1:
		return null
	var a := mesh.surface_get_arrays(0)
	var uv2 = a[Mesh.ARRAY_TEX_UV2]
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if not uv2 is PackedVector2Array or (uv2 as PackedVector2Array).size() != vs.size():
		return null   # not cards (lumps of leaves): they keep casting their own shadow
	var u2: PackedVector2Array = uv2
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	# Find the cards: four corners on one spot, picture corners (0,0) (1,0) (1,1) (0,1) (Flora.Builder.add_card).
	# Solid bits in among them (stems, berries: UV2.y = 1) are left out.
	var starts := PackedInt32Array()
	var i0 := 0
	while i0 + 3 < vs.size():
		if u2[i0].y < 0.5 and uv[i0] == Vector2(0, 0) and uv[i0 + 1] == Vector2(1, 0) and vs[i0] == vs[i0 + 3]:
			starts.append(i0)
			i0 += 4
		else:
			i0 += 1
	var cards := starts.size()
	if cards < 6:
		return null
	var mid := Vector3.ZERO
	for st in starts:
		mid += vs[st]
	mid /= float(cards)
	var reach := 0.01
	for st in starts:
		reach = maxf(reach, (vs[st] - mid).length())
	# Rank: outer cards first, with some chance so the crown does not turn into a shell. (Own dice from the card
	# count, so the tree's own dice are left as they were.)
	var dice := RandomNumberGenerator.new()
	dice.seed = rng.seed ^ cards
	var ranked: Array = []
	for i in cards:
		ranked.append([(vs[starts[i]] - mid).length() / reach + dice.randf() * 0.7, starts[i]])
	ranked.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	var keep := maxi(4, int(float(cards) * share))
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var oc := PackedColorArray()
	var ou := PackedVector2Array()
	var ou2 := PackedVector2Array()
	var oi := PackedInt32Array()
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var grow_by := 0.0
	for k in keep:
		var c: int = ranked[k][1]
		var base := ov.size()
		for j in 4:
			var src := c + j
			ov.append(vs[src])
			on.append(ns[src])
			oc.append(cs[src])
			ou.append(uv[src])
			var z := u2[src]
			z.x *= grow_k
			ou2.append(z)
			grow_by = maxf(grow_by, z.x)
		lo = lo.min(vs[c])
		hi = hi.max(vs[c])
		oi.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = ov
	arrays[Mesh.ARRAY_NORMAL] = on
	arrays[Mesh.ARRAY_COLOR] = oc
	arrays[Mesh.ARRAY_TEX_UV] = ou
	arrays[Mesh.ARRAY_TEX_UV2] = ou2
	arrays[Mesh.ARRAY_INDEX] = oi
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.custom_aabb = AABB(lo, hi - lo).grow(grow_by)
	return out

# ---------- Taller trees ----------
# Every tree is made taller once it is built: the bare trunk below the crown is stretched (GROW_TRUNK) and the crown
# above it grows a little all round (GROW_CROWN), so trees tower over you without the leaves filling much more of the
# screen. Same triangles, same number of collision shapes: it costs nothing to draw or to collide with.
# The far stand-ins (far_trees.gd) grow the same way, so the hand-over between them still matches.
const GROW_TRUNK := 1.45
const GROW_CROWN := 1.12

# How the height is stretched: the trunk is stretched GROW_TRUNK times and the crown GROW_CROWN times, easing from
# one to the next (no kink, so a straight piece of bark and its collision bend alike). The first unit or so above the
# ground is left as it is, so the roots keep the slope you climb them by.
# frame: x where the crown starts, y the height its widening blends over, z and w where the stretch eases in.

# The height under y that a smoothstep from a to b covers (its integral).
static func ease_sum(a: float, b: float, y: float) -> float:
	if y <= a:
		return 0.0
	var w := b - a
	if y >= b:
		return w * 0.5 + (y - b)
	var t := (y - a) / w
	return w * (t * t * t - t * t * t * t * 0.5)

static func grow_y(y: float, f: Vector4) -> float:
	return y + (GROW_TRUNK - 1.0) * ease_sum(f.z, f.w, y) + (GROW_CROWN - GROW_TRUNK) * ease_sum(f.x, f.x + f.y, y)

# How much the height is stretched right at y (to turn normals and bark to match).
static func grow_slope(y: float, f: Vector4) -> float:
	return 1.0 + (GROW_TRUNK - 1.0) * smoothstep(f.z, f.w, y) + (GROW_CROWN - GROW_TRUNK) * smoothstep(f.x, f.x + f.y, y)

static func grow_wide(y: float, f: Vector4) -> float:
	return lerpf(1.0, GROW_CROWN, smoothstep(f.x, f.x + f.y, y))

static func grow_point(p: Vector3, f: Vector4) -> Vector3:
	var w := grow_wide(p.y, f)
	return Vector3(p.x * w, grow_y(p.y, f), p.z * w)

# Where the crown starts and its blend band, from what the tree was built with (pack: low, high). A tree with no
# trunk below its crown (low at the ground: the dead trees, the snowy firs) stretches its lower part instead.
static func grow_frame(low: float, high: float) -> Vector4:
	if low < high * 0.2:
		low = high * 0.55
	var band := maxf(1.0, (high - low) * 0.3)
	var ease_end := minf(4.0, low * 0.6)
	return Vector4(low, band, ease_end * 0.3, ease_end)

static func grow(v: Dictionary) -> void:
	var f := grow_frame(float(v.get("crown_low", 0.0)), float(v.get("crown_high", 10.0)))
	v["wood"] = grow_mesh(v["wood"], f)
	if v.get("leaves") != null:
		v["leaves"] = grow_mesh(v["leaves"], f)
	if v.has("extra"):
		v["extra"] = (v["extra"] as Array).map(func(e: Array) -> Array: return [grow_mesh(e[0], f), e[1]])
	# The swaying crown's material knows where the crown is (pack): move that too.
	var lm = v.get("leaf_mat")
	if lm is ShaderMaterial and (lm as ShaderMaterial).shader == PlantSway.get_shader():
		var lo := float(v.get("crown_low", 0.0))
		var hi := float(v.get("crown_high", 10.0))
		var glo := grow_point(Vector3(0, lo, 0), f).y
		var ghi := grow_point(Vector3(0, hi, 0), f).y
		lm.set_shader_parameter("base_y", glo)
		lm.set_shader_parameter("mesh_height", maxf(1.0, ghi - glo))
	# Collision: the melted triangles move point by point; a hull's points likewise; anything else moves as a whole.
	var merged: Array = []
	for pair: Array in v["merged"]:
		var sh: Shape3D = pair[0]
		var xf: Transform3D = pair[1]
		if sh is ConcavePolygonShape3D:
			var faces := (sh as ConcavePolygonShape3D).get_faces()
			for i in faces.size():
				faces[i] = grow_point(xf * faces[i], f)
			var one := ConcavePolygonShape3D.new()
			one.backface_collision = true
			one.set_faces(faces)
			merged.append([one, Transform3D.IDENTITY])
		elif sh is ConvexPolygonShape3D:
			var pts := (sh as ConvexPolygonShape3D).points
			for i in pts.size():
				pts[i] = grow_point(xf * pts[i], f)
			var hull := ConvexPolygonShape3D.new()
			hull.points = pts
			merged.append([hull, Transform3D.IDENTITY])
		else:
			merged.append([sh, Transform3D(xf.basis, grow_point(xf.origin, f))])
	v["merged"] = merged
	if v.get("trunk_shape") is ConvexPolygonShape3D:
		var at: Vector3 = v["trunk_pos"]
		var pts := (v["trunk_shape"] as ConvexPolygonShape3D).points
		for i in pts.size():
			pts[i] = grow_point(pts[i] + at, f) - at
		var ts := ConvexPolygonShape3D.new()
		ts.points = pts
		v["trunk_shape"] = ts

# A copy of a tree mesh, grown (grow_point). Wood keeps its bark running along each piece (UV holds the direction
# the piece runs, which the stretch turns more upright); leaf cards keep their spot and grow with the crown.
static func grow_mesh(mesh: Mesh, f: Vector4) -> ArrayMesh:
	if mesh == null:
		return null
	var out := ArrayMesh.new()
	var grow_by := 0.0
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for si in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns = a[Mesh.ARRAY_NORMAL]
		var uv = a[Mesh.ARRAY_TEX_UV]
		var uv2 = a[Mesh.ARRAY_TEX_UV2]
		var cards: bool = uv2 is PackedVector2Array and (uv2 as PackedVector2Array).size() == vs.size()
		var axes: bool = not cards and uv is PackedVector2Array and (uv as PackedVector2Array).size() == vs.size()
		for i in vs.size():
			var p := vs[i]
			var q := grow_point(p, f)
			vs[i] = q
			lo = lo.min(q)
			hi = hi.max(q)
			if cards:
				var c2: Vector2 = uv2[i]
				c2.x *= grow_wide(p.y, f)
				uv2[i] = c2
				grow_by = maxf(grow_by, c2.x)
			else:   # stretched up: tilt the wood's normals and bark to match
				var k := grow_slope(p.y, f) / grow_wide(p.y, f)
				if ns is PackedVector3Array:
					var n: Vector3 = ns[i]
					ns[i] = Vector3(n.x, n.y / k, n.z).normalized()
				if axes:
					var d2: Vector2 = uv[i]
					var d := Vector3(d2.x, sqrt(maxf(0.0, 1.0 - d2.length_squared())), d2.y)
					d = Vector3(d.x, d.y * k, d.z).normalized()
					uv[i] = Vector2(d.x, d.z)
		a[Mesh.ARRAY_VERTEX] = vs
		if ns != null:
			a[Mesh.ARRAY_NORMAL] = ns
		if uv != null:
			a[Mesh.ARRAY_TEX_UV] = uv
		if uv2 != null:
			a[Mesh.ARRAY_TEX_UV2] = uv2
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	if grow_by > 0.0 and lo.x != INF:
		out.custom_aabb = AABB(lo, hi - lo).grow(grow_by)   # (cards are pushed out by the shader: see Flora.Builder.build)
	return out

# Builds the shared variants of these kinds now, so no tree ever causes a hitch when it first appears in play.
# Called while the game is opening. Each kind has its own dice, so a kind looks the same however many others were
# built (or loaded from the bake) before it.
static func warm(kinds: Array, leaf := Color.WHITE) -> bool:
	var built := false
	for kind in kinds:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([777, str(kind), leaf.to_html()])
		var key: String = str(kind) + leaf.to_html()
		var list: Array = cache.get(key, [])
		while list.size() < int(VARIANTS.get(kind, 4)):
			var v := make_variant(str(kind), rng, leaf)
			if not v.has("merged"):
				merge_shapes(v)
			list.append(v)
			built = true
		cache[key] = list
	return built

# ---------- The bake: the built trees kept on disk between launches ----------
# Building every variant of every kind takes seconds (hundreds of little meshes and shapes each). The finished
# variants are saved once to the user folder and loaded on every later launch, in a fraction of a second. The file
# remembers which version of the tree code made it; when the code changes the bake is thrown away and made again.
# (In an exported game the scripts' text is not available, so BAKE_VERSION alone decides: raise it when the trees
# change in a release.)
const BAKE_PATH := "user://tree_bake.res"
const BAKE_VERSION := 3
const BAKE_SOURCES := ["res://world_content/flora/trees.gd", "res://world_content/flora/oak_tree.gd",
	"res://world_content/flora/more_trees.gd", "res://world_content/flora/flora.gd"]

static func bake_key() -> int:
	var parts: Array = [BAKE_VERSION]
	for path: String in BAKE_SOURCES:
		var sc := load(path) as Script
		parts.append(sc.source_code.hash() if sc != null else 0)
	return hash(parts)

# The leaf materials are shared by every tree and made in code, so the bake names them instead of saving copies.
static func shared_materials() -> Dictionary:
	var out := {"cards": FoliageCards.material(), "conifer": FoliageCards.conifer_material(),
		"willow": FoliageCards.willow_material()}
	for k in ["spike", "frond", "blossom"]:
		out["card:" + k] = MoreTrees.card_material(k)
	for k in MoreTrees.mats:
		out["card:" + str(k)] = MoreTrees.mats[k]
	return out

# Loads the bake into the cache. Returns how many kinds came from it.
static func load_bake() -> int:
	if not ResourceLoader.exists(BAKE_PATH):
		return 0
	var res := ResourceLoader.load(BAKE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	if res == null or not res.has_meta("bake") or int(res.get_meta("key", 0)) != bake_key():
		return 0
	var named := shared_materials()
	var loaded := 0
	var bake: Dictionary = res.get_meta("bake")
	for key: String in bake:
		var list: Array = []
		for d: Dictionary in bake[key]:
			var v := d.duplicate()
			if v.get("leaf_mat") is String:
				v["leaf_mat"] = named.get(v["leaf_mat"])
			if v.has("extra"):
				v["extra"] = (v["extra"] as Array).map(func(e: Array) -> Array: return [e[0], named.get(e[1]) if e[1] is String else e[1]])
			list.append(v)
		cache[key] = list
		loaded += 1
	return loaded

# Saves every built variant, its leaf materials by name.
static func save_bake() -> void:
	var names := {}
	var named := shared_materials()
	for n: String in named:
		names[named[n]] = n
	var out := {}
	for key: String in cache:
		var list: Array = []
		for v: Dictionary in cache[key]:
			var d := v.duplicate()
			if d.get("leaf_mat") != null:
				d["leaf_mat"] = names.get(d["leaf_mat"], d["leaf_mat"])
			if d.has("extra"):
				d["extra"] = (d["extra"] as Array).map(func(e: Array) -> Array: return [e[0], names.get(e[1], e[1])])
			list.append(d)
		out[key] = list
	var res := Resource.new()
	res.set_meta("key", bake_key())
	res.set_meta("bake", out)
	var err := ResourceSaver.save(res, BAKE_PATH, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_warning("Could not save the tree bake (%d)" % err)

# age: 1 a full-grown tree; less for a young one (the whole tree, its collision and its footprint scaled down).
static func place(c: Content, x: float, z: float, rng: RandomNumberGenerator, kind: String, leaf: Color = Color.WHITE, age := 1.0) -> Node3D:
	var key := kind + leaf.to_html()
	var list: Array = cache.get(key, [])
	var v: Dictionary
	if list.size() < int(VARIANTS.get(kind, 4)):
		v = make_variant(kind, rng, leaf)
		list.append(v)
		cache[key] = list
	else:
		v = list[rng.randi() % list.size()]
	var body := c.new_plant_body(x, z, true, 5.0)
	if not v.get("no_spin", false):
		body.rotation.y = rng.randf() * TAU   # (wind-bent trees all lean the same way, so they keep their turn)
	if age != 1.0:
		body.scale = Vector3.ONE * age
	var wood := MeshInstance3D.new()
	wood.mesh = v["wood"]
	wood.material_override = OakTree.bark_material()
	c.fade_far(wood)
	body.add_child(wood)
	if v["leaves"] != null:
		var leaves := MeshInstance3D.new()
		leaves.mesh = v["leaves"]
		leaves.material_override = v["leaf_mat"]
		leaves.set_meta("leafy", true)   # fire hides it when the tree burns (plant_burn.gd)
		c.fade_far(leaves)
		body.add_child(leaves)
		if v.get("lite") != null:   # lighter leaves: see lite_cards
			var lod := minf(leaf_lod, Main.tree_fade_end * 0.5)
			var lite_far: bool = v.get("lite_far", true)
			leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lite_far:
				leaves.visibility_range_end = lod
				leaves.visibility_range_end_margin = LEAF_LOD_MARGIN
			var shade := MeshInstance3D.new()   # the shadow, near and far
			shade.mesh = v["lite"]
			shade.material_override = v["leaf_mat"]
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			shade.set_meta("leafy", true)
			c.fade_far(shade)
			if shade_end > 0.0:
				shade.visibility_range_end = minf(shade_end, Main.tree_fade_end)
				shade.visibility_range_end_margin = 8.0
			body.add_child(shade)
			if lite_far:
				var far := MeshInstance3D.new()   # what you see past the hand-over
				far.mesh = v["lite"]
				far.material_override = v["leaf_mat"]
				far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				far.set_meta("leafy", true)
				c.fade_far(far)
				far.visibility_range_begin = lod
				far.visibility_range_begin_margin = LEAF_LOD_MARGIN
				body.add_child(far)
	for ex: Array in v.get("extra", []):   # a second set of cards, such as Spanish moss
		var mi := MeshInstance3D.new()
		mi.mesh = ex[0]
		mi.material_override = ex[1]
		mi.set_meta("leafy", true)
		c.fade_far(mi)
		body.add_child(mi)
	if v.get("no_collide", false):
		return body   # knee-high scrub: you walk through it
	if not v.has("merged"):
		merge_shapes(v)
	for pair: Array in v["merged"]:
		var cs := CollisionShape3D.new()
		cs.shape = pair[0]
		cs.transform = pair[1]
		body.add_child(cs)
	if v["shapes"].is_empty():
		var tcs := CollisionShape3D.new()
		tcs.shape = v["trunk_shape"]
		tcs.position = v["trunk_pos"]
		body.add_child(tcs)
	# A tree's obstacle also says where on its trunk a vine can be tied (swamp_vines.gd): a little below its crown.
	var f := grow_frame(float(v.get("crown_low", 0.0)), float(v.get("crown_high", 10.0)))
	var crown := grow_y(float(v.get("crown_low", 0.0)) if float(v.get("crown_low", 0.0)) > 0.5 else f.x, f)
	c.add_obstacle({"pos": Vector3(x, c.terrain.ground_height(x, z), z), "radius": float(v.get("obstacle_r", float(v["trunk_r"]) * 1.4)) * age,
		"tree": true, "trunk_r": float(v["trunk_r"]) * age, "anchor": clampf(crown * 0.8 * age, 4.0, 14.0)})
	return body

# A tree's wood is solid in up to two hundred pieces (a cylinder or a hull for each limb thick enough to stand on).
# Giving every tree that many collision shapes made each one cost 10 to 20 ms to put into the world, a stutter
# every time a wood came into view. So each variant's pieces are melted once into a single shape of triangles
# (the cylinders as 8-sided tubes), and every tree of that variant shares it.
# Shapes that cannot be turned into triangles here are kept as they are.
const TUBE_SIDES := 8

static func merge_shapes(v: Dictionary) -> void:
	var faces := PackedVector3Array()
	var kept: Array = []
	for pair: Array in v["shapes"]:
		var sh: Shape3D = pair[0]
		var xf: Transform3D = pair[1]
		if sh is ConcavePolygonShape3D:
			for p in (sh as ConcavePolygonShape3D).get_faces():
				faces.append(xf * p)
		elif sh is CylinderShape3D:
			tube_faces(faces, xf, (sh as CylinderShape3D).radius, (sh as CylinderShape3D).height)
		else:
			kept.append(pair)
	var merged: Array = kept.duplicate()
	if not faces.is_empty():
		var one := ConcavePolygonShape3D.new()
		one.backface_collision = true
		one.set_faces(faces)
		merged.append([one, Transform3D.IDENTITY])
	v["merged"] = merged

# A closed tube along local y, centred on the origin, as triangles.
static func tube_faces(faces: PackedVector3Array, xf: Transform3D, r: float, h: float) -> void:
	var lo := -h * 0.5
	var hi := h * 0.5
	for i in TUBE_SIDES:
		var a0 := TAU * float(i) / TUBE_SIDES
		var a1 := TAU * float(i + 1) / TUBE_SIDES
		var p0 := Vector3(cos(a0) * r, lo, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, lo, sin(a1) * r)
		var q0 := Vector3(p0.x, hi, p0.z)
		var q1 := Vector3(p1.x, hi, p1.z)
		faces.append_array([xf * p0, xf * q0, xf * p1, xf * p1, xf * q0, xf * q1])
		faces.append_array([xf * Vector3(0, lo, 0), xf * p0, xf * p1, xf * Vector3(0, hi, 0), xf * q1, xf * q0])

# Turn the finished wood and leaves into shareable resources.
static func pack(wb: Flora.Builder, lb: Flora.Builder, low: float, high: float, amp: float, trunk_r: float, trunk_h: float, shapes: Array, radial: bool = false) -> Dictionary:
	OakTree.end_shapes()
	var v := {"wood": wb.build(), "leaves": null, "leaf_mat": null, "shapes": shapes, "trunk_r": trunk_r,
		"crown_low": low, "crown_high": high}   # (grow: where the crown is)
	if lb.has_cards:
		v["leaves"] = lb.build()
		match lb.card_kind:   # camera-facing cards (foliage_cards.gd)
			"needle": v["leaf_mat"] = FoliageCards.conifer_material()
			"willow": v["leaf_mat"] = FoliageCards.willow_material()
			"leaf": v["leaf_mat"] = FoliageCards.material()
			_: v["leaf_mat"] = MoreTrees.card_material(lb.card_kind)   # spikes, fronds, blossom (more_trees.gd)
	elif lb.verts.size() > 0:
		var lm := ShaderMaterial.new()
		lm.shader = PlantSway.get_shader()
		lm.set_shader_parameter("use_vertex_color", true)
		lm.set_shader_parameter("base_y", low)
		lm.set_shader_parameter("mesh_height", maxf(1.0, high - low))
		lm.set_shader_parameter("amp", amp)
		lm.set_shader_parameter("push_amt", 0.0)
		lm.set_shader_parameter("roughness_v", 0.9)
		lm.set_shader_parameter("radial_normals", radial)
		v["leaves"] = lb.build()
		v["leaf_mat"] = lm
	var tm := CylinderMesh.new()
	tm.bottom_radius = trunk_r * 1.25
	tm.top_radius = trunk_r * 0.6
	tm.height = trunk_h
	tm.radial_segments = 10
	tm.rings = 1
	v["trunk_shape"] = tm.create_convex_shape(true, true)
	v["trunk_pos"] = Vector3(0, trunk_h * 0.5, 0)
	return v

# ---------- Spruce ----------

# Needle cards along one drooping spruce branch: puffs of needles that face the camera, smaller and lighter
# toward the tip. Each is lit as if it were part of one cone around the trunk (light outside and on top).
static func needle_cards(lb: Flora.Builder, start: Vector3, tip: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	var along := tip - start
	var L := along.length()
	for i in 6:
		var t := clampf((float(i) + rng.randf_range(0.0, 0.8)) / 6.0 + 0.1, 0.1, 1.0)
		var p := start + along * t + Vector3(rng.randf_range(-0.3, 0.3), -0.3 - 0.7 * t, rng.randf_range(-0.3, 0.3))
		var card := clampf(L * 0.5, 2.6, 4.4) * lerpf(1.0, 0.75, t) * rng.randf_range(0.9, 1.15)
		var out := Vector3(p.x, 0.0, p.z)
		out = out.normalized() if out.length() > 0.01 else Vector3.RIGHT
		var c := shade(col, lerpf(0.7, 1.25, t) * rng.randf_range(0.92, 1.08))
		lb.add_card(p, card, c, (out + Vector3.UP * 0.5).normalized())

static func spruce(rng: RandomNumberGenerator) -> Dictionary:
	var H := rng.randf_range(30.0, 44.0)
	var r := rng.randf_range(0.9, 1.4)
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	lb.card_kind = "needle"
	var bark := Color(0.26, 0.17, 0.11)
	OakTree.start_shapes(shapes, wb, 0.3)
	rod(wb, Vector3.ZERO, Vector3(0, H, 0), r * 1.2, r * 0.12, bark, 8)
	OakTree.end_shapes()
	var base := Color(0.07, 0.22, 0.12).lerp(Color(0.11, 0.3, 0.16), rng.randf())
	var widest := rng.randf_range(7.0, 9.0)
	var y0 := H * 0.16
	var y := y0
	while y < H * 0.97:
		var t := (y - y0) / (H * 0.97 - y0)
		var reach := lerpf(widest, 0.9, pow(t, 0.85))
		var n := 6 if t < 0.6 else 5
		var spin := rng.randf() * TAU
		for i in n:
			var a := spin + TAU * float(i) / float(n) + rng.randf_range(-0.2, 0.2)
			var L := reach * rng.randf_range(0.82, 1.05)
			var dir := Vector3(cos(a), lerpf(-0.42, -0.1, t), sin(a)).normalized()
			var start := Vector3(0, y, 0)
			var tip := start + dir * L
			rod(wb, start, start.lerp(tip, 0.82), 0.16 * (1.0 - t * 0.6), 0.04, bark, 4)
			# A skirt of needles drooping along the branch, darker near the trunk and lighter at the tips.
			var g := rng.randf_range(0.85, 1.12)
			for k in 2:   # dark needle cards close to the branch, so no gaps show (no solid lumps)
				var cp := start.lerp(tip, 0.25 + 0.2 * float(k)) + Vector3(0, -0.4, 0)
				var co := Vector3(cp.x, 0.0, cp.z)
				co = co.normalized() if co.length() > 0.01 else Vector3.RIGHT
				lb.add_card(cp, 2.6, shade(base, 0.55 * g), (co + Vector3.UP * 0.4).normalized())
			needle_cards(lb, start, tip, shade(base, g), rng)
		y += lerpf(3.0, 2.0, t)
	# The leader: a slim spire of needles at the top.
	for k in 4:   # the leader: a slim spire of needle cards at the top
		var sy := H * (0.93 + 0.022 * float(k))
		lb.add_card(Vector3(rng.randf_range(-0.2, 0.2), sy, rng.randf_range(-0.2, 0.2)), 2.6 - 0.45 * float(k), shade(base, 1.1), Vector3.UP)
	return pack(wb, lb, y0, H, 0.4, r, H * 0.8, shapes)

# ---------- Pine ----------

static func pine(rng: RandomNumberGenerator, leaf: Color) -> Dictionary:
	var H := rng.randf_range(24.0, 34.0)
	var r := rng.randf_range(1.2, 1.7)
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	lb.card_kind = "needle"
	var low_bark := Color(0.24, 0.16, 0.1)
	var high_bark := Color(0.46, 0.27, 0.14)   # the upper trunk of a pine is orange-red
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * H * 0.025
	var crown_y := H * 0.64
	rod(wb, Vector3.ZERO, Vector3(0, crown_y, 0) + lean * 0.6, r * 1.25, r * 0.8, low_bark, 10)
	rod(wb, Vector3(0, crown_y, 0) + lean * 0.6, Vector3(0, H * 0.98, 0) + lean, r * 0.8, r * 0.15, high_bark, 8)
	var branches := rng.randi_range(5, 7)
	var spin := rng.randf() * TAU
	for i in branches:
		var a := spin + TAU * float(i) / float(branches) + rng.randf_range(-0.3, 0.3)
		var t := float(i) / float(branches - 1)
		var from := Vector3(0, crown_y + t * (H * 0.3), 0) + lean * (0.6 + t * 0.4)
		var L := lerpf(8.0, 4.0, t) * rng.randf_range(0.85, 1.15)
		var dir := Vector3(cos(a), rng.randf_range(0.15, 0.5), sin(a)).normalized()
		var tip := from + dir * L
		rod(wb, from, tip, r * 0.32, r * 0.1, high_bark, 5)
		# A flat pad of needles at the end of each branch: a handful of needle cards, and a few partway along.
		var g := rng.randf_range(0.85, 1.12)
		var pad := lerpf(4.8, 3.0, t) * rng.randf_range(0.85, 1.15)
		for k in 5:
			var cp := tip + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.0, 0.9), rng.randf_range(-1.0, 1.0)) * pad * 0.45
			var out := Vector3(cp.x, 0.0, cp.z)
			out = out.normalized() if out.length() > 0.01 else Vector3.RIGHT
			lb.add_card(cp, pad * rng.randf_range(0.8, 1.1), shade(leaf, g * rng.randf_range(0.85, 1.15)), (out + Vector3.UP * 0.6).normalized())
		for k in 2:
			var mp := from.lerp(tip, rng.randf_range(0.45, 0.8)) + Vector3(0, 0.9, 0)
			var out2 := Vector3(mp.x, 0.0, mp.z)
			out2 = out2.normalized() if out2.length() > 0.01 else Vector3.RIGHT
			lb.add_card(mp, pad * 0.6, shade(leaf, g * 0.8), (out2 + Vector3.UP * 0.6).normalized())
	for k in 3:
		var tp := Vector3(0, H, 0) + lean + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.4, 0.4), rng.randf_range(-0.6, 0.6))
		lb.add_card(tp, 3.2, shade(leaf, 1.1), Vector3.UP)
	return pack(wb, lb, crown_y, H, 0.4, r, H * 0.7, shapes)

# ---------- Willow ----------

static func willow(rng: RandomNumberGenerator) -> Dictionary:
	# A weeping willow: a leaning, curved trunk, a few limbs arching up and out and then over, and a crown made
	# of thick bundles of drooping leaves that hang nearly to the ground, silvery blue-green.
	var H := rng.randf_range(16.0, 22.0)
	var r := rng.randf_range(1.5, 2.1)
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var bark := Color(0.2, 0.17, 0.14)
	# The trunk leans and bends, then splits.
	var lean_a := rng.randf() * TAU
	var lean := Vector3(cos(lean_a), 0, sin(lean_a)) * H * rng.randf_range(0.08, 0.16)
	var t1 := Vector3(0, H * 0.2, 0) + lean * 0.35
	var fork := Vector3(0, H * 0.4, 0) + lean
	rod(wb, Vector3.ZERO, t1, r * 1.5, r * 1.1, bark, 10)
	rod(wb, t1, fork, r * 1.1, r * 0.85, bark, 10)
	lb.card_kind = "willow"
	var dark := Color(0.34, 0.46, 0.14)
	var light := Color(0.6, 0.74, 0.24)
	var limbs := rng.randi_range(3, 4)
	var spin := rng.randf() * TAU
	for i in limbs:
		var a := spin + TAU * float(i) / float(limbs) + rng.randf_range(-0.35, 0.35)
		var d := Vector3(cos(a), 0, sin(a))
		# The limb climbs, curves out, then arches over and starts to fall.
		var p1 := fork + d * H * 0.22 + Vector3(0, H * 0.3, 0)
		var p2 := fork + d * H * 0.5 + Vector3(0, H * 0.4, 0)
		var p3 := fork + d * H * 0.74 + Vector3(0, H * 0.26, 0)
		rod(wb, fork, p1, r * 0.62, r * 0.46, bark, 7)
		rod(wb, p1, p2, r * 0.46, r * 0.32, bark, 6)
		rod(wb, p2, p3, r * 0.32, r * 0.16, bark, 5)
		# Bundles of leaves hang all along the arch, from the first rise to the drooping tip.
		var path: Array = [fork.lerp(p1, 0.7), p1, p1.lerp(p2, 0.5), p2, p2.lerp(p3, 0.5), p3]
		for q in path.size():
			var base: Vector3 = path[q]
			var count := 2 if q >= 2 else 1
			for k in count:
				if rng.randf() < 0.3:
					continue   # leave gaps, so you can see between the curtains
				var p := base + Vector3(rng.randf_range(-2.4, 2.4), rng.randf_range(-0.3, 0.5), rng.randf_range(-2.4, 2.4))
				# Hang to near the ground, a little shorter near the trunk.
				var reach := (p.y - 1.2) * rng.randf_range(0.45, 1.0) * (0.75 if q < 2 else 1.0)   # ragged lengths
				if reach < 2.5:
					continue
				var w := rng.randf_range(0.9, 1.6)
				var out := d * rng.randf_range(0.1, 0.7) + Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))
				# A strand is a stack of tall cards hanging down to near the ground.
				var cs := rng.randf_range(3.4, 4.4)
				var mix := rng.randf()
				var yy := p.y
				var xz := Vector3(p.x, 0, p.z)
				while yy > p.y - reach:
					yy -= cs * 0.7
					xz += out * 0.1
					var f := clampf((p.y - yy) / reach, 0.0, 1.0)
					var col := dark.lerp(light, f * 0.5 + mix * 0.5)
					var cp := Vector3(xz.x, yy, xz.z) + Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
					var nrm := (Vector3(cp.x - fork.x, 0, cp.z - fork.z).normalized() + Vector3.UP * 0.3).normalized()
					lb.add_card(cp, cs, col, nrm)
		# Leaves along the top of the arch, so the crown is not bare up there.
		for tc in [p2, p1]:
			for k in 5:
				var cp: Vector3 = tc + Vector3(rng.randf_range(-1.3, 1.3), rng.randf_range(0.1, 1.0), rng.randf_range(-1.3, 1.3))
				lb.add_card(cp, rng.randf_range(3.0, 4.0), dark.lerp(light, rng.randf_range(0.3, 0.8)), ((cp - tc).normalized() + Vector3.UP * 0.5).normalized())
	return pack(wb, lb, fork.y * 0.5, H * 1.05, 0.55, r, fork.y, shapes)

# ---------- Acacia ----------

# A flat acacia canopy: cards spread over a disc in a dark underlayer and a brighter top layer.
static func umbrella(lb: Flora.Builder, centre: Vector3, w: float, rng: RandomNumberGenerator) -> void:
	var n := int(clampf(w * 3.0, 8.0, 30.0))
	for k in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * w * 0.55
		var top := rng.randf() < 0.6
		var y := (0.9 + rng.randf_range(0.0, 0.5)) if top else rng.randf_range(-0.1, 0.3)
		var cp := centre + Vector3(cos(a) * d, y - d * 0.05, sin(a) * d)
		var col := Color(0.38, 0.52, 0.14) if top else Color(0.2, 0.31, 0.09)
		col = col.lerp(Color(0.5, 0.62, 0.2), rng.randf() * 0.3) if top else col
		var nrm := (Vector3(cos(a) * d, 0, sin(a) * d) * 0.15 + Vector3.UP).normalized()
		lb.add_card(cp, rng.randf_range(2.2, 3.2), col, nrm)


static func acacia(rng: RandomNumberGenerator) -> Dictionary:
	var H := rng.randf_range(18.0, 27.0)
	var r := rng.randf_range(1.0, 1.5)
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var bark := Color(0.32, 0.23, 0.15)
	# A trunk that leans and bends, then forks into three or four limbs.
	var facing := rng.randf() * TAU
	var lean := Vector3(cos(facing), 0, sin(facing)) * H * rng.randf_range(0.06, 0.16)
	var k1 := Vector3(0, H * 0.4, 0) + lean * 0.4
	var fork := Vector3(0, H * 0.68, 0) + lean
	rod(wb, Vector3.ZERO, k1, r * 1.25, r * 0.95, bark, 8)
	rod(wb, k1, fork, r * 0.95, r * 0.7, bark, 8)
	var limbs := rng.randi_range(3, 4)
	var spin := rng.randf() * TAU
	var top := fork.y
	for i in limbs:
		var a := spin + TAU * float(i) / float(limbs) + rng.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		var mid := fork + d * H * 0.14 + Vector3(0, H * 0.14, 0)
		var tip := mid + d * H * 0.2 + Vector3(0, H * 0.12, 0)
		rod(wb, fork, mid, r * 0.6, r * 0.42, bark, 6)
		rod(wb, mid, tip, r * 0.42, r * 0.2, bark, 5)
		top = maxf(top, tip.y)
		# The umbrella: flat layers of leaves, dark underneath and bright on top.
		var w := H * rng.randf_range(0.26, 0.34)
		umbrella(lb, tip, w, rng)
		umbrella(lb, mid + Vector3(0, 0.3, 0), w * 0.5, rng)
	umbrella(lb, Vector3(0, top + 0.4, 0) + lean, H * 0.3, rng)
	return pack(wb, lb, H * 0.55, top + 2.0, 0.4, r, fork.y, shapes)

# ---------- Dead tree ----------

static func dead_grow(wb: Flora.Builder, rng: RandomNumberGenerator, start: Vector3, dir: Vector3, length: float, radius: float, depth: int, color: Color) -> void:
	# Two crooked segments, then a snapped stub or a fork.
	var d1 := dir
	var p1 := start + d1 * length * 0.55
	rod(wb, start, p1, radius, radius * 0.75, color, 5)
	var d2 := d1.rotated(Vector3.UP.cross(d1).normalized() if absf(d1.y) < 0.95 else Vector3.RIGHT, rng.randf_range(-0.7, 0.7)).normalized()
	d2 = d2.rotated(Vector3.UP, rng.randf_range(-0.5, 0.5)).normalized()
	var p2 := p1 + d2 * length * 0.5
	rod(wb, p1, p2, radius * 0.75, radius * 0.4, color, 5)
	if depth >= 2:
		return
	for k in 2:
		var cd := d2.rotated(Vector3.UP, rng.randf_range(-1.1, 1.1)).rotated(d2.cross(Vector3.UP).normalized() if absf(d2.y) < 0.95 else Vector3.RIGHT, rng.randf_range(0.2, 0.7)).normalized()
		if rng.randf() < 0.85:
			dead_grow(wb, rng, p2, cd, length * rng.randf_range(0.5, 0.75), radius * 0.45, depth + 1, color)

static func dead(rng: RandomNumberGenerator) -> Dictionary:
	var H := rng.randf_range(16.0, 25.0)
	var r := rng.randf_range(1.2, 1.8)
	var wb := Flora.Builder.new()
	var lb := Flora.Builder.new()
	var shapes: Array = []
	OakTree.start_shapes(shapes, wb, 0.3)
	var wood := Color(0.42, 0.38, 0.34)
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * 1.2
	rod(wb, Vector3.ZERO, Vector3(0, H * 0.5, 0) + lean * 0.5, r * 1.3, r * 0.8, wood, 9)
	rod(wb, Vector3(0, H * 0.5, 0) + lean * 0.5, Vector3(0, H, 0) + lean, r * 0.8, r * 0.28, wood, 8)   # the top is snapped off
	var branches := rng.randi_range(4, 6)
	for i in branches:
		var t := rng.randf_range(0.35, 0.95)
		var a := rng.randf() * TAU
		var from := Vector3(0, H * t, 0) + lean * t
		var dir := Vector3(cos(a), rng.randf_range(0.2, 0.9), sin(a)).normalized()
		dead_grow(wb, rng, from, dir, rng.randf_range(5.0, 8.5) * lerpf(1.0, 0.6, t), r * 0.34, 0, wood)
	return pack(wb, lb, 0.0, H, 0.0, r, H * 0.7, shapes)
