class_name WorldMap
extends Control

# The full-screen map (toggle with M, change zoom with Z). It is centered on you and shows
# a window of the world: close up by default, the whole world when fully zoomed out. The map is
# a sheet of parchment: land you have not been near is blank paper, and the land around where
# you walk is inked in, in soft biome washes with a ragged hand-painted edge (LAND_SHADER). Landmarks:
# your start, your queen, and the termite mounds you have spotted (with a line to the nearest).
# Up on the map is the -Z direction of the world; right is +X.

const SIZE := 384                 # the map picture is SIZE x SIZE pixels for the whole world
const DENSITY_SIZE := SIZE / 2
const REVEAL_RADIUS := 1000.0     # world units around you that become explored
const FOG_ALPHA := 0.6            # how dark the unexplored land is (the biomes still show)
const ZOOMS := [1500.0, 4000.0, 14400.0, 24000.0]   # world units across the map window (the last is the whole world)
const Engraving := preload("res://terrain/map_engraving.gd")
const Symbols := preload("res://terrain/map_symbols.gd")
const MAP_FONT := preload("res://ui/fonts/Lora.ttf")
const LABEL_FONT := preload("res://ui/fonts/Lora-Italic.ttf")
const BIOME_COLORS := [
	Color(0.25, 0.60, 0.22),   # forest
	Color(0.90, 0.78, 0.45),   # desert
	Color(0.58, 0.54, 0.50),   # highlands
	Color(0.62, 0.74, 0.82),   # tundra
	Color(0.30, 0.42, 0.25),   # swamp
	Color(0.85, 0.68, 0.25),   # savanna
	Color(0.45, 0.80, 0.30),   # plains
]
const BIOME_NAMES := ["Forest", "Desert", "Highlands", "Tundra", "Swamp", "Savanna", "Plains"]
const WATER_COLOR := Color(0.2, 0.45, 0.75)

var half := Main.HALF * 1.0
var biome_fn: Callable         # (x, z) -> biome index
var biome_weights_fn: Callable # six terrain blend weights, with forest as the remainder
var vegetation_fn: Callable    # generated vegetation density, normalized to 0..1
var edge_fn: Callable          # (x, z) -> distance to the world's edge
var river_width := 17.0

var base_img: Image
var base_tex: ImageTexture
var vegetation_img: Image
var vegetation_tex: ImageTexture
var fog_img: Image
var fog_tex: ImageTexture
var next_row := 0              # the biome picture is painted a few rows per frame
var zoom_index := 0
var preview_unexplored := false   # display only; never written into exploration or saves

var player_pos := Vector3.ZERO
var player_dir := Vector2(0, -1)
var start_pos := Vector2(8, 8)
var queen_pos := Vector2.INF
var mounds: Array = []         # {"pos": Vector2, "dead": bool}
var trail := PackedVector2Array()   # your pheromone drops, as world (x, z)
var lakes: Array = []          # {"pos": Vector2, "radius": float, "outline": PackedVector2Array}
var outposts: Array = []       # world (x, z) of your outposts (outposts.gd)
var cabins: Array = []         # world (x, z) of log cabins you have come near
var farms: Array = []          # world (x, z) of corn fields you have come near
var river_lines: Array = []    # PackedVector2Array of world (x, z) per river (terrain/streams.gd)
var river_widths: Array = []   # PackedFloat32Array of half-widths, one per point
var waterfalls: Array = []     # world (x, z) of river waterfalls you have come near
var rafts: Array = []          # world (x, z) of leaf rafts you have seen
var pigments: Array = []       # {"pos": Vector2, "kind": String} for dye stones you have come near (pigments.gd)
var relics: Array = []         # {"pos": Vector2, "biome": int} for biome relics you have seen
var bosses: Array = []         # {"pos": Vector2 (where you saw it), "name": String, "node": Node}
var rival_pos := Vector2.INF   # the red ants' nest, once you have found it (rival.gd)
var rival_level := 1
var rival_dead := false
const RELIC_NAMES := {1: "Desert rose", 2: "Amethyst geode", 3: "Ice crystals", 4: "Amber relic", 5: "Ammonite fossil"}
# Each kind's marker size relative to the zoom's base marker size; unlisted kinds are 1.
const STAMP_SIZES := {"player": 1.25, "spawn": 1.15, "queen": 1.1, "rival": 1.1, "boss": 1.1, "lake": 0.85, "waterfall": 0.85, "pigment": 0.75, "raft": 0.75}
const BADGE_FONT_SIZE := 10
var reveal_timer := 0.0

# The parchment and the inked land are drawn by two children behind this node, so the stamps and
# labels drawn here sit on top of them.
var backdrop: Control
var land: Control
var land_mat: ShaderMaterial
var map_rect := Rect2()
var paper_rect := Rect2()
var view_min := Vector2.ZERO
var view_span := 1500.0

const INK := Color(0.20, 0.14, 0.07)
const PAPER := Color(0.93, 0.87, 0.70)
const RIVER_INK := Color(0.34, 0.43, 0.39, 0.85)

const LAND_SHADER := """
shader_type canvas_item;
uniform sampler2D fog : filter_linear, repeat_disable;
uniform sampler2D vegetation_map : filter_linear, repeat_disable;
uniform vec2 vmin;
uniform float span;
uniform float half_w;
uniform float fog_alpha;
uniform bool preview_unexplored = false;
uniform vec4 chart_rect = vec4(0.0, 0.0, 1.0, 1.0);

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 5; i++) {
		s += a * vn(p);
		p = r * p * 2.03 + 17.0;
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec2 map_uv = (UV - chart_rect.xy) / chart_rect.zw;
	vec2 w = vmin + map_uv * span;
	vec2 tuv = (w + half_w) / (2.0 * half_w);
	// The paper: a warm sheet with slow tone changes, fibres and a few faint stains.
	float tone = fbm(UV * 3.0 + 1.3);
	vec3 paper = mix(vec3(0.85, 0.76, 0.56), vec3(0.95, 0.90, 0.74), smoothstep(0.25, 0.75, tone));
	paper *= 0.97 + 0.05 * vn(UV * vec2(520.0, 70.0));
	paper *= 1.0 - 0.07 * smoothstep(0.62, 0.72, fbm(UV * 4.0 + 9.0));
	vec2 c = UV - 0.5;
	paper *= 1.0 - 0.22 * smoothstep(0.32, 0.72, length(c) * 1.1);   // edges of the sheet a little darker
	vec3 col = paper;
	if (all(greaterThanEqual(map_uv, vec2(0.0))) && all(lessThanEqual(map_uv, vec2(1.0))) &&
		all(greaterThanEqual(tuv, vec2(0.0))) && all(lessThanEqual(tuv, vec2(1.0)))) {
		float seen = 1.0 - clamp(texture(fog, tuv).a / fog_alpha, 0.0, 1.0);
		if (preview_unexplored) {
			seen = 1.0;
		}
		// A ragged, world-fixed edge, so the inked area looks brushed on, not cut out with a compass.
		float v = seen + (fbm(w / 260.0) - 0.5) * 0.6 + (fbm(w / 55.0) - 0.5) * 0.2;
		float wash = smoothstep(0.46, 0.52, v);
		float rim = smoothstep(0.46, 0.5, v) * (1.0 - smoothstep(0.5, 0.64, v));
		// The biome picture is coarse, so its borders are bent by noise and softened, which turns the
		// pixel steps into wandering, brushed borders.
		vec2 tx = 1.0 / vec2(textureSize(TEXTURE, 0));
		vec2 bend = vec2(fbm(w / 90.0 + 3.1), fbm(w / 90.0 - 7.7)) - 0.5;
		vec2 suv = tuv + bend * tx * 2.2;
		vec3 b = texture(TEXTURE, suv).rgb * 0.25;
		for (int x = -1; x <= 1; x++) {
			for (int y = -1; y <= 1; y++) {
				if (x != 0 || y != 0) {
					float weight = (x == 0 || y == 0) ? 0.125 : 0.0625;
					b += texture(TEXTURE, suv + vec2(float(x), float(y)) * tx * 2.5).rgb * weight;
				}
			}
		}
		float l = dot(b, vec3(0.3, 0.59, 0.11));
		vec3 tint = mix(vec3(1.0), mix(vec3(l), b, 0.45), 0.60);
		float gran = 0.5 * vn(w / 16.0) + 0.5 * vn(w / 6.0);   // pigment settling into the paper
		vec3 inked = paper * tint * (0.93 + 0.1 * gran);
		// Broad, world-fixed planting washes leave the original paper fibres intact.
		vec2 dv = 1.0 / vec2(textureSize(vegetation_map, 0));
		float vegetation = texture(vegetation_map, tuv).r * 0.4;
		vegetation += texture(vegetation_map, tuv + vec2(dv.x, 0.0)).r * 0.15;
		vegetation += texture(vegetation_map, tuv - vec2(dv.x, 0.0)).r * 0.15;
		vegetation += texture(vegetation_map, tuv + vec2(0.0, dv.y)).r * 0.15;
		vegetation += texture(vegetation_map, tuv - vec2(0.0, dv.y)).r * 0.15;
		inked *= 1.0 - smoothstep(0.15, 0.9, vegetation) * 0.34;
		col = mix(paper, inked, wash);
		col *= 1.0 - rim * 0.3;   // the wash pools darker at its edge as it dries
	}
	COLOR = vec4(col, 1.0);
}
"""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(func() -> void:
		if not visible:
			preview_unexplored = false
	)
	base_img = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	base_img.fill(Color(0.1, 0.1, 0.1, 0.0))
	base_tex = ImageTexture.create_from_image(base_img)
	vegetation_img = Image.create(DENSITY_SIZE, DENSITY_SIZE, false, Image.FORMAT_R8)
	vegetation_img.fill(Color.BLACK)
	vegetation_tex = ImageTexture.create_from_image(vegetation_img)
	fog_img = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	fog_img.fill(Color(0.02, 0.02, 0.03, FOG_ALPHA))
	fog_tex = ImageTexture.create_from_image(fog_img)
	backdrop = Control.new()
	backdrop.show_behind_parent = true
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.draw.connect(func() -> void: backdrop.draw_rect(Rect2(Vector2.ZERO, backdrop.size), Color(0, 0, 0, 0.75)))
	add_child(backdrop)
	land = Control.new()
	land.show_behind_parent = true
	land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	land.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = LAND_SHADER
	land_mat = ShaderMaterial.new()
	land_mat.shader = sh
	land.material = land_mat
	land.draw.connect(func() -> void: land.draw_texture_rect(base_tex, paper_rect, false))
	add_child(land)

## True where you have been near enough for the map to be inked in.
func explored(w: Vector2) -> bool:
	var p := world_to_px(w.x, w.y)
	var ix := int(p.x)
	var iy := int(p.y)
	if ix < 0 or iy < 0 or ix >= SIZE or iy >= SIZE:
		return false
	return fog_img.get_pixel(ix, iy).a < FOG_ALPHA * 0.5

func cycle_zoom() -> void:
	zoom_index = (zoom_index + 1) % ZOOMS.size()

func toggle_unexplored_preview() -> void:
	preview_unexplored = not preview_unexplored

# Paints a few more rows of the biome picture. Called every frame until it is done.
func paint_step(rows: int = 4) -> void:
	if next_row >= SIZE or not biome_fn.is_valid():
		return
	for r in rows:
		if next_row >= SIZE:
			break
		var py := next_row
		for px in SIZE:
			var wx := (float(px) + 0.5) / SIZE * half * 2.0 - half
			var wz := (float(py) + 0.5) / SIZE * half * 2.0 - half
			var c: Color
			if edge_fn.call(wx, wz) < river_width + 20.0:
				c = WATER_COLOR
				c.a = 0.0
			else:
				if biome_weights_fn.is_valid():
					var weights: PackedFloat32Array = biome_weights_fn.call(wx, wz)
					var forest := 1.0
					c = Color(0, 0, 0, 0)
					for i in weights.size():
						c += BIOME_COLORS[i + 1] * weights[i]
						forest -= weights[i]
					c += BIOME_COLORS[Main.FOREST] * maxf(0.0, forest)
				else:
					c = BIOME_COLORS[int(biome_fn.call(wx, wz))]
			base_img.set_pixel(px, py, c)
			if px % 2 == 0 and py % 2 == 0:
				var dx := (float(px / 2) + 0.5) / DENSITY_SIZE * half * 2.0 - half
				var dz := (float(py / 2) + 0.5) / DENSITY_SIZE * half * 2.0 - half
				var density := 0.0
				if vegetation_fn.is_valid() and float(edge_fn.call(dx, dz)) >= river_width + 20:
					density = clampf(float(vegetation_fn.call(dx, dz)), 0, 1)
				vegetation_img.set_pixel(px / 2, py / 2, Color(density, 0, 0))
		next_row += 1
	base_tex.update(base_img)
	vegetation_tex.update(vegetation_img)

func world_to_px(x: float, z: float) -> Vector2:
	return Vector2((x + half) / (half * 2.0), (z + half) / (half * 2.0)) * SIZE

# Marks the land around the player as explored.
func reveal(x: float, z: float) -> void:
	var c := world_to_px(x, z)
	var r := REVEAL_RADIUS / (half * 2.0) * SIZE
	var x0 := maxi(0, int(c.x - r) - 1)
	var x1 := mini(SIZE - 1, int(c.x + r) + 1)
	var y0 := maxi(0, int(c.y - r) - 1)
	var y1 := mini(SIZE - 1, int(c.y + r) + 1)
	for px in range(x0, x1 + 1):
		for py in range(y0, y1 + 1):
			var d := Vector2(px + 0.5, py + 0.5).distance_to(c)
			if d <= r:
				var a := clampf((d - r * 0.7) / (r * 0.3), 0.0, 1.0) * FOG_ALPHA
				if a < fog_img.get_pixel(px, py).a:
					fog_img.set_pixel(px, py, Color(0.02, 0.02, 0.03, a))
	fog_tex.update(fog_img)

func update_player(pos: Vector3, forward: Vector3, delta: float) -> void:
	player_pos = pos
	player_dir = Vector2(forward.x, forward.z).normalized()
	reveal_timer -= delta
	if reveal_timer <= 0.0:
		reveal_timer = 0.5
		reveal(pos.x, pos.z)

func note_mound(pos: Vector2, dead: bool) -> void:
	for m in mounds:
		if (m["pos"] as Vector2).distance_to(pos) < 1.0:
			m["dead"] = dead
			return
	mounds.append({"pos": pos, "dead": dead})

func note_cabin(pos: Vector2) -> void:
	for c in cabins:
		if (c as Vector2).distance_to(pos) < 1.0:
			return
	cabins.append(pos)

func note_farm(pos: Vector2) -> void:
	for f in farms:
		if (f as Vector2).distance_to(pos) < 1.0:
			return
	farms.append(pos)

func note_pigment(pos: Vector2, kind: String) -> void:
	for p in pigments:
		if (p["pos"] as Vector2).distance_to(pos) < 1.0:
			return
	pigments.append({"pos": pos, "kind": kind})

func note_lake(pos: Vector2, radius: float, outline: PackedVector2Array) -> void:
	for l in lakes:
		if (l["pos"] as Vector2).distance_to(pos) < 1.0:
			return
	lakes.append({"pos": pos, "radius": radius, "outline": outline})

func near_any(list: Array, pos: Vector2, d: float) -> bool:
	for p in list:
		var q: Vector2 = p if p is Vector2 else p["pos"]
		if q.distance_to(pos) < d:
			return true
	return false

func note_waterfall(pos: Vector2) -> void:
	if not near_any(waterfalls, pos, 4.0):
		waterfalls.append(pos)

func note_raft(pos: Vector2) -> void:
	if not near_any(rafts, pos, 6.0):
		rafts.append(pos)

func note_relic(pos: Vector2, biome: int) -> void:
	if not near_any(relics, pos, 10.0):
		relics.append({"pos": pos, "biome": biome})

# A boss you have seen. It stays marked where you saw it until you beat it.
func note_boss(pos: Vector2, boss_name: String, node: Node) -> void:
	for b in bosses:
		if b["node"] == node or (b["name"] == boss_name and (b["pos"] as Vector2).distance_to(pos) < 200.0):
			b["node"] = node
			b["pos"] = pos   # it roams: keep the mark where you last saw it
			return
	bosses.append({"pos": pos, "name": boss_name, "node": node})

func forget_boss(node: Node) -> void:
	for b in bosses.duplicate():
		if b["node"] == node:
			bosses.erase(b)

func _process(_delta: float) -> void:
	if visible:
		var side := minf(size.x, size.y) * 0.84
		map_rect = Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
		paper_rect = map_rect.grow_individual(18, minf(62, map_rect.position.y - 4), 18, minf(64, size.y - map_rect.end.y - 4))
		view_span = ZOOMS[zoom_index]
		var vc := Vector2(player_pos.x, player_pos.z) if view_span < half * 2.0 else Vector2.ZERO
		view_min = vc - Vector2(view_span, view_span) * 0.5
		land_mat.set_shader_parameter("fog", fog_tex)
		land_mat.set_shader_parameter("vegetation_map", vegetation_tex)
		land_mat.set_shader_parameter("vmin", view_min)
		land_mat.set_shader_parameter("span", view_span)
		land_mat.set_shader_parameter("half_w", half)
		land_mat.set_shader_parameter("fog_alpha", FOG_ALPHA)
		land_mat.set_shader_parameter("preview_unexplored", preview_unexplored)
		land_mat.set_shader_parameter("chart_rect", Vector4((map_rect.position.x - paper_rect.position.x) / paper_rect.size.x, (map_rect.position.y - paper_rect.position.y) / paper_rect.size.y, map_rect.size.x / paper_rect.size.x, map_rect.size.y / paper_rect.size.y))
		queue_redraw()
		land.queue_redraw()
		backdrop.queue_redraw()

func compass(v: Vector2) -> String:
	var a := fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)   # 0 = north (-Z), 90 = east (+X)
	var names := ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]
	return names[int(roundf(a / 45.0)) % 8]

## Double ink rules and small engraved corners, leaving the original textured paper exposed.
func draw_border(rect: Rect2) -> void:
	draw_rect(rect.grow(9), Color(0.46, 0.33, 0.18), false, 1.2)
	draw_rect(rect.grow(5), Color(0.65, 0.49, 0.28), false, 0.8)
	draw_rect(rect.grow(-3), Color(INK, 0.4), false, 0.8)
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		draw_arc(corner, 5, 0, TAU, 16, Color(0.49, 0.34, 0.19), 1.0, true)

## Where to write biome names across the window: one per large patch of a biome.
## Kept until the window moves, since it samples the biome function a few hundred times.
var name_key := Vector3.INF
var name_spots: Array = []
func biome_name_spots(vc: Vector2, span: float) -> Array:
	var key := Vector3(snappedf(vc.x, 250.0), snappedf(vc.y, 250.0), span)
	if key == name_key or not biome_fn.is_valid():
		return name_spots
	name_key = key
	name_spots = []
	var cells := 14
	var cw := span / float(cells)
	var vmin := Vector2(key.x, key.y) - Vector2(span, span) * 0.5
	var taken: Array = []   # [pos, biome]
	for gy in cells:
		for gx in cells:
			var c := vmin + Vector2(float(gx) + 0.5, float(gy) + 0.5) * cw
			if absf(c.x) > half - cw * 0.5 or absf(c.y) > half - cw * 0.5:
				continue
			# A name goes only where the whole patch around it is the same biome.
			var b := int(biome_fn.call(c.x, c.y))
			var same := true
			for k in 8:
				var o := Vector2(cw * 0.75, 0).rotated(float(k) * TAU / 8.0)
				if int(biome_fn.call(c.x + o.x, c.y + o.y)) != b:
					same = false
					break
			if not same:
				continue
			var near := false
			for t in taken:
				if int(t[1]) == b and c.distance_to(t[0]) < span * 0.3:
					near = true
					break
			if near:
				continue
			taken.append([c, b])
			var spaced := ""
			for ch in BIOME_NAMES[b].to_upper():
				spaced += ch + " "
			name_spots.append([c, spaced.strip_edges()])
	return name_spots

func map_marker(kind: String, world: Vector2, text: String, priority: int, extra: Dictionary = {}) -> Dictionary:
	var marker := {"kind": kind, "world": world, "text": text, "priority": priority, "count": 1}
	marker.merge(extra)
	return marker

func marker_obstacles(rect: Rect2) -> Array[Rect2]:
	var title_width := minf(300.0, rect.size.x - 70.0)
	return [
		Rect2(Vector2(rect.get_center().x - title_width * 0.5, rect.position.y), Vector2(title_width, 68)),
		Rect2(Vector2(rect.end.x - 66, rect.position.y + 16), Vector2(62, 70)),
		Rect2(Vector2(rect.position.x + 8, rect.end.y - 42), Vector2(minf(400, rect.size.x - 16), 34)),
	]

func marker_layout(rect: Rect2, vmin: Vector2, span: float) -> Array[Dictionary]:
	var raw: Array[Dictionary] = [
		map_marker("player", Vector2(player_pos.x, player_pos.z), "", 0),
		map_marker("spawn", start_pos, "Spawn Point", 1),
	]
	if queen_pos != Vector2.INF:
		raw.append(map_marker("queen", queen_pos, "Your queen", 1))
	if rival_pos != Vector2.INF:
		raw.append(map_marker("rival", rival_pos, "Red ants (gone)" if rival_dead else "Red ant nest (level %d)" % rival_level, 2, {"dead": rival_dead}))
	for boss: Dictionary in bosses:
		raw.append(map_marker("boss", boss["pos"], boss["name"], 2))
	for spec: Array in [[cabins, "cabin", "Cabin"], [farms, "farm", "Corn field"], [outposts, "outpost", "Outpost"]]:
		for at: Vector2 in spec[0]:
			raw.append(map_marker(spec[1], at, spec[2], 3))
	for relic: Dictionary in relics:
		raw.append(map_marker("relic", relic["pos"], RELIC_NAMES.get(int(relic["biome"]), "Biome relic"), 4))
	var nearest := Vector2.INF
	var nearest_distance := INF
	for mound: Dictionary in mounds:
		var distance := Vector2(player_pos.x, player_pos.z).distance_squared_to(mound["pos"])
		if not mound["dead"] and distance < nearest_distance:
			nearest = mound["pos"]
			nearest_distance = distance
	for mound: Dictionary in mounds:
		var is_nearest: bool = mound["pos"] == nearest
		raw.append(map_marker("mound", mound["pos"], "Colony gone" if mound["dead"] else "Termite mound", 4 if is_nearest else 5, {"dead": mound["dead"], "nearest": is_nearest}))
	for lake: Dictionary in lakes:
		raw.append(map_marker("lake", lake["pos"], "Lake", 6))
	for at: Vector2 in waterfalls:
		raw.append(map_marker("waterfall", at, "Waterfall", 6))
	for pigment: Dictionary in pigments:
		raw.append(map_marker("pigment", pigment["pos"], String(Pigments.COLOUR_NAMES[pigment["kind"]]).capitalize() + " dye", 7, {"colours": {pigment["kind"]: 1}}))
	if zoom_index < 2:
		for at: Vector2 in rafts:
			raw.append(map_marker("raft", at, "Leaf raft", 8))

	var grouped: Array[Dictionary] = []
	var cells := {}
	var cell_width: float = [48.0, 56.0, 64.0, 72.0][zoom_index] * span / rect.size.x
	for marker in raw:
		var world: Vector2 = marker["world"]
		var screen := rect.position + (world - vmin) / span * rect.size.x
		if not rect.grow(-20).has_point(screen):
			continue
		var kind: String = marker["kind"]
		var cluster: bool = kind in ["lake", "mound", "pigment", "waterfall", "raft"] and not marker.get("nearest", false)
		if cluster:
			var cell := Vector2i(floori(world.x / cell_width), floori(world.y / cell_width))
			var key := "%s:%s:%d:%d" % [kind, marker.get("dead", false), cell.x, cell.y]
			if cells.has(key):
				var group: Dictionary = grouped[cells[key]]
				group["world"] = (Vector2(group["world"]) * int(group["count"]) + world) / (int(group["count"]) + 1)
				group["count"] += 1
				if kind == "pigment":
					for colour: String in marker["colours"]:
						group["colours"][colour] = int(group["colours"].get(colour, 0)) + 1
				continue
			cells[key] = grouped.size()
		grouped.append(marker)
	var player := Vector2(player_pos.x, player_pos.z)
	grouped.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["priority"] != b["priority"]:
			return a["priority"] < b["priority"]
		return Vector2(a["world"]).distance_squared_to(player) < Vector2(b["world"]).distance_squared_to(player))
	var result: Array[Dictionary] = []
	var occupied := marker_obstacles(rect)
	var base_radius: float = [13.0, 11.5, 10.0, 8.5][zoom_index]
	var reserved_labels := false
	for marker in grouped:
		if marker["priority"] >= 5 and not reserved_labels:
			for label in marker_labels(result, rect):
				occupied.append(label["bounds"])
			reserved_labels = true
		var anchor := rect.position + (Vector2(marker["world"]) - vmin) / span * rect.size.x
		var kind: String = marker["kind"]
		var radius := base_radius * float(STAMP_SIZES.get(kind, 1.0))
		var extent := radius * 1.35 + 3.0
		if int(marker["count"]) > 1:
			var badge := count_badge(radius, str(marker["count"]))
			extent = maxf(extent, badge.x + badge.y + 2.0)
		var offsets: Array[Vector2] = [Vector2.ZERO]
		if marker["priority"] <= 4 and kind != "player":
			for ring in [1.0, 2.0]:
				for i in 8:
					offsets.append(Vector2.RIGHT.rotated(float(i) * TAU / 8.0) * (extent * 2.0 + 5.0) * ring)
		for offset in offsets:
			var at := anchor + offset
			var bounds := Rect2(at - Vector2.ONE * extent, Vector2.ONE * extent * 2.0)
			if not rect.grow(-4).encloses(bounds):
				continue
			var clash := false
			for other in occupied:
				if other.intersects(bounds):
					clash = true
					break
			if clash:
				continue
			marker["screen"] = at
			marker["anchor"] = anchor
			marker["radius"] = radius
			marker["bounds"] = bounds
			occupied.append(bounds)
			result.append(marker)
			break
	return result

func marker_labels(markers: Array[Dictionary], rect: Rect2) -> Array[Dictionary]:
	var font: Font = LABEL_FONT
	var occupied := marker_obstacles(rect)
	for marker in markers:
		occupied.append(marker["bounds"])
	var result: Array[Dictionary] = []
	var common := {}
	var budget: int = [10, 7, 5, 4][zoom_index]
	for marker in markers:
		var kind: String = marker["kind"]
		if kind == "player":
			continue
		if marker["priority"] >= 5:
			if zoom_index > 0 or int(common.get(kind, 0)) >= 1:
				continue
		if result.size() >= budget and marker["priority"] > 1:
			continue
		var text: String = marker["text"]
		var count: int = marker["count"]
		if count > 1:
			text = ("Dye stones" if kind == "pigment" and marker["colours"].size() > 1 else text) + " (%d)" % count
		var fs := 15 if marker["priority"] <= 3 else 13
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at: Vector2 = marker["screen"]
		var margin := float(marker["bounds"].size.x) * 0.5 + 6.0
		for offset: Vector2 in [Vector2(margin, fs * 0.35), Vector2(-margin - width, fs * 0.35), Vector2(-width * 0.5, margin + fs), Vector2(-width * 0.5, -margin)]:
			var baseline := at + offset
			var bounds := Rect2(baseline - Vector2(0, font.get_ascent(fs)), Vector2(width, font.get_height(fs))).grow(3)
			if not rect.grow(-4).encloses(bounds):
				continue
			var clash := false
			for other in occupied:
				if other.intersects(bounds):
					clash = true
					break
			if clash:
				continue
			result.append({"text": text, "at": baseline, "bounds": bounds, "size": fs, "kind": kind})
			occupied.append(bounds)
			common[kind] = int(common.get(kind, 0)) + 1
			break
	return result

## A place's symbol (map_symbols.gd), with a count badge when it stands for several nearby places.
func draw_map_marker(marker: Dictionary, font: Font) -> void:
	var at: Vector2 = marker["screen"]
	var radius: float = marker["radius"]
	var kind: String = marker["kind"]
	if kind == "pigment":
		Symbols.draw_dye(self, at, radius, dye_parts(marker["colours"]))
	else:
		Symbols.draw(self, kind, at, radius, player_dir.angle() + PI * 0.5 if kind == "player" else 0.0, marker.get("dead", false))
	if int(marker["count"]) > 1:
		var text := str(marker["count"])
		var badge := count_badge(radius, text)
		var center := at + Vector2(badge.x, -badge.x)
		draw_circle(center, badge.y + 1.0, PAPER, true, -1.0, true)
		draw_circle(center, badge.y, INK, true, -1.0, true)
		var baseline := center.y + (font.get_ascent(BADGE_FONT_SIZE) - font.get_descent(BADGE_FONT_SIZE)) * 0.5
		draw_string(font, Vector2(center.x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT_SIZE).x * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT_SIZE, PAPER)

## A count badge's offset right and up from its marker's centre (x), and its radius (y).
func count_badge(radius: float, text: String) -> Vector2:
	return Vector2(radius * 0.8 + 2.5, maxf(6.5, MAP_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT_SIZE).x * 0.5 + 3.0))

## A dye group's colours as [colour, count] pairs, most common first.
func dye_parts(colours: Dictionary) -> Array:
	var kinds: Array = colours.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool:
		return int(colours[a]) > int(colours[b]) or (int(colours[a]) == int(colours[b]) and a < b))
	var parts := []
	for kind: String in kinds:
		parts.append([Pigments.pickup_colour(kind), int(colours[kind])])
	return parts

func draw_habitats(rect: Rect2, vmin: Vector2, span: float, markers: Array[Dictionary], labels: Array[Dictionary]) -> void:
	if zoom_index < 2 or not biome_fn.is_valid():
		return
	var occupied := marker_obstacles(rect)
	for marker in markers:
		occupied.append(marker["bounds"])
	for label in labels:
		occupied.append(label["bounds"])
	var cell := span / 12.0
	var start := Vector2i(floori(vmin.x / cell), floori(vmin.y / cell))
	var count := 0
	for y in 13:
		for x in 13:
			var key := start + Vector2i(x, y)
			if posmod(hash(key), 5) != 0:
				continue
			var world := (Vector2(key) + Vector2(0.5, 0.5)) * cell
			var at := rect.position + (world - vmin) / span * rect.size.x
			var bounds := Rect2(at - Vector2.ONE * 17, Vector2.ONE * 34)
			if not rect.grow(-6).encloses(bounds) or (not preview_unexplored and not explored(world)):
				continue
			var clash := false
			for other in occupied:
				if other.intersects(bounds):
					clash = true
					break
			if clash or absf(world.x) >= half or absf(world.y) >= half:
				continue
			var px := world_to_px(world.x, world.y)
			var density := vegetation_img.get_pixel(int(px.x) / 2, int(px.y) / 2).r
			var biome := int(biome_fn.call(world.x, world.y))
			if biome == Main.HIGHLANDS:
				Engraving.draw_icon(self, "mountains", at, 13, 0, Color(1, 1, 1, 0.35))
			elif biome != Main.DESERT and density > 0.5:
				Engraving.draw_icon(self, "trees", at, 11, 0, Color(1, 1, 1, 0.28))
			else:
				continue
			count += 1
			if count >= 24:
				return

func _draw() -> void:
	var vp := size
	var side := minf(vp.x, vp.y) * 0.84
	var origin := (vp - Vector2(side, side)) * 0.5
	var rect := Rect2(origin, Vector2(side, side))
	var font: Font = MAP_FONT

	# The window of the world being shown.
	var span: float = ZOOMS[zoom_index]
	var ppos := Vector2(player_pos.x, player_pos.z)
	var vc := ppos if span < half * 2.0 else Vector2.ZERO
	var vmin := vc - Vector2(span, span) * 0.5
	draw_border(rect)

	var to_screen := func(w: Vector2) -> Vector2:
		return origin + (w - vmin) / span * side
	var inside := func(p: Vector2) -> bool:
		return rect.grow(-10.0).has_point(p)

	# Large biome names written across their regions when zoomed out, faint, like an old map.
	if zoom_index >= 2:
		for bn in biome_name_spots(vc, span):
			if not preview_unexplored and not explored(bn[0]):
				continue
			var bp: Vector2 = to_screen.call(bn[0])
			var text: String = bn[1]
			var fs := 22 if zoom_index == 2 else 18
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if rect.grow(-6.0).encloses(Rect2(bp - Vector2(tw * 0.5, fs), Vector2(tw, fs * 1.2))):
				draw_string(font, bp - Vector2(tw * 0.5, -fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, 0.42))

	# Lakes you have spotted, drawn to scale.
	var nearest_lake := -1
	var nearest_lake_d := INF
	for i in lakes.size():
		var l: Dictionary = lakes[i]
		var lp: Vector2 = to_screen.call(l["pos"])
		if inside.call(lp):
			var poly := PackedVector2Array()
			for wp in l["outline"]:
				poly.append(to_screen.call(wp))
			draw_colored_polygon(poly, Color(0.49, 0.61, 0.55, 0.65))
			poly.append(poly[0])
			draw_polyline(poly, Color(0.35, 0.41, 0.32, 0.8), 1.0, true)
		var ld := ppos.distance_to(l["pos"]) - float(l["radius"])
		if ld < nearest_lake_d:
			nearest_lake_d = ld
			nearest_lake = i

	# The rivers, drawn to scale but never thinner than a line you can see.
	for k in river_lines.size():
		var line: PackedVector2Array = river_lines[k]
		var wl: PackedFloat32Array = river_widths[k]
		var px_w := maxf(2.5, float(wl[wl.size() / 2]) * 2.0 / span * side)
		var run := PackedVector2Array()   # the stretch of river inside the map frame
		for wp in line:
			var sp: Vector2 = to_screen.call(wp)
			if rect.grow(-2.0).has_point(sp) and (preview_unexplored or explored(wp)):
				run.append(sp)
			else:
				if run.size() > 1:
					draw_polyline(run, RIVER_INK, px_w + 1.2, true)
					draw_polyline(run, Color(0.68, 0.73, 0.60, 0.8), px_w, true)
				run = PackedVector2Array()
		if run.size() > 1:
			draw_polyline(run, RIVER_INK, px_w + 1.2, true)
			draw_polyline(run, Color(0.68, 0.73, 0.60, 0.8), px_w, true)

	# Your pheromone trail.
	for tp in trail:
		var ts: Vector2 = to_screen.call(tp)
		if inside.call(ts):
			draw_circle(ts, 2.2, Color(0.25, 0.42, 0.12, 0.8))

	# Termite mounds you have spotted: the Akoben war horn on terracotta while the colony lives,
	# a cracked grey stone once it is finished.
	var nearest := -1
	var nearest_d := INF
	for i in mounds.size():
		var m: Dictionary = mounds[i]
		if not m["dead"]:
			var d := ppos.distance_to(m["pos"])
			if d < nearest_d:
				nearest_d = d
				nearest = i
	if nearest >= 0:
		var np: Vector2 = to_screen.call(mounds[nearest]["pos"])
		var pp0: Vector2 = to_screen.call(ppos)
		if inside.call(np) and inside.call(pp0):
			draw_dashed_line(pp0, np, Color(0.46, 0.29, 0.23, 0.7), 1.2, 6.0)
	var markers := marker_layout(rect, vmin, span)
	var labels := marker_labels(markers, rect)
	draw_habitats(rect, vmin, span, markers, labels)
	for marker in markers:
		if Vector2(marker["screen"]).distance_squared_to(marker["anchor"]) > 1.0:
			draw_line(marker["anchor"], marker["screen"], Color(INK, 0.5), 1.0, true)
			draw_circle(marker["anchor"], 2.0, INK)
	for marker in markers:
		draw_map_marker(marker, font)

	# The compass, and the colony's name across the top of the map.
	Engraving.compass(self, rect.position + Vector2(side - 34.0, 52.0), 20.0, font)
	Engraving.cartouche(self, Vector2(rect.get_center().x, rect.position.y + 8.0), font)
	var cluster_hint := "Numbers group nearby sites - zoom for detail"
	var cluster_hint_width := font.get_string_size(cluster_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(font, Vector2(rect.get_center().x - cluster_hint_width * 0.5, rect.position.y + 58), cluster_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)

	for label in labels:
		draw_string_outline(LABEL_FONT, label["at"], label["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, label["size"], 3, Color(PAPER, 0.65))
		draw_string(LABEL_FONT, label["at"], label["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, label["size"], INK)

	# Top line: where you are, and where the nearest living mound is.
	var top := "Map   [M] close   [Z] zoom (%s)   you are at x %d, z %d" % ["whole world" if span >= half * 2.0 else "%d units across" % int(span), int(player_pos.x), int(player_pos.z)]
	draw_string(font, origin + Vector2(0, -34), top, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	var preview_hint := "[Shift+M] restore fog - preview only" if preview_unexplored else "[Shift+M] preview unexplored terrain"
	var hint_pos := origin + Vector2(14, side - 20)
	var hint_size := font.get_string_size(preview_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	draw_rect(Rect2(hint_pos + Vector2(-6, -15), hint_size + Vector2(12, 5)), Color(PAPER, 0.8))
	draw_string(font, hint_pos, preview_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	var info := "No termite mound spotted yet. Explore, then check again."
	if nearest >= 0:
		var mpos: Vector2 = mounds[nearest]["pos"]
		info = "Nearest termite mound: %d units %s" % [int(nearest_d), compass(mpos - ppos)]
	draw_string(LABEL_FONT, origin + Vector2(0, -14), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	var lake_info := "Lake: not charted"
	if nearest_lake >= 0:
		var lpos: Vector2 = lakes[nearest_lake]["pos"]
		lake_info = "Lake: %du %s" % [maxi(0, int(nearest_lake_d)), compass(lpos - ppos)]
	var density_width := minf(140, side * 0.22)
	draw_string(LABEL_FONT, origin + Vector2(density_width + 22, side + 40), lake_info, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
	# The nearest river, so you can find one even when it is off the edge of the window.
	var river_d := INF
	var river_at := Vector2.ZERO
	for line in river_lines:
		for wp: Vector2 in line:
			var dd := ppos.distance_to(wp)
			if dd < river_d:
				river_d = dd
				river_at = wp
	if river_d < INF:
		var river_info := "River: %du %s" % [int(river_d), compass(river_at - ppos)] if river_d > 30.0 else "At a river"
		var rw := LABEL_FONT.get_string_size(river_info, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(LABEL_FONT, origin + Vector2(side - rw, side + 40), river_info, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
	for i in 32:
		var shade := float(i) / 31.0
		draw_rect(Rect2(origin + Vector2(float(i) / 32.0 * density_width, side + 26), Vector2(density_width / 32.0 + 1, 4)), Color(0.78, 0.75, 0.55).lerp(Color(0.32, 0.40, 0.25), shade))
	draw_string(LABEL_FONT, origin + Vector2(0, side + 43), "Open", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
	var dense_width := LABEL_FONT.get_string_size("Dense growth", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(LABEL_FONT, origin + Vector2(density_width - dense_width, side + 43), "Dense growth", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
	var kx := origin.x
	for i in 7:
		var bc: Color = BIOME_COLORS[i]
		var grey := Color(bc.get_luminance(), bc.get_luminance(), bc.get_luminance())
		var wash: Color = Color(1, 1, 1).lerp(grey.lerp(bc, 0.65), 0.68) * PAPER
		draw_rect(Rect2(Vector2(kx, origin.y + side + 7), Vector2(7, 7)), Color(wash, 1.0), true)
		draw_string(LABEL_FONT, Vector2(kx + 11, origin.y + side + 15), BIOME_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
		kx += side / 7.0
