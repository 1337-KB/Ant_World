class_name WorldMap
extends Control

# The full-screen map (toggle with M, change zoom with Z). It is centered on you and shows
# a window of the world: close up by default, the whole world when fully zoomed out. The map is
# a sheet of parchment: land you have not been near is blank paper, and the land around where
# you walk is inked in, in soft biome washes with a ragged hand-painted edge (LAND_SHADER). Landmarks:
# your start, your queen, and the termite mounds you have spotted (with a line to the nearest).
# Up on the map is the -Z direction of the world; right is +X.

const SIZE := 384                 # the map picture is SIZE x SIZE pixels for the whole world
const REVEAL_RADIUS := 1000.0     # world units around you that become explored
const FOG_ALPHA := 0.6            # how dark the unexplored land is (the biomes still show)
const ZOOMS := [1500.0, 4000.0, 14400.0, 24000.0]   # world units across the map window (the last is the whole world)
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
var edge_fn: Callable          # (x, z) -> distance to the world's edge
var river_width := 17.0

var base_img: Image
var base_tex: ImageTexture
var fog_img: Image
var fog_tex: ImageTexture
var next_row := 0              # the biome picture is painted a few rows per frame
var zoom_index := 0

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
const RIVAL_RED := [Color("8E1F14"), Color("4A0D08"), Color("FBE6E0")]
const RELIC_NAMES := {1: "Desert rose", 2: "Amethyst geode", 3: "Ice crystals", 4: "Amber relic", 5: "Ammonite fossil"}
var reveal_timer := 0.0

# The parchment and the inked land are drawn by two children behind this node, so the stamps and
# labels drawn here sit on top of them.
var backdrop: Control
var land: Control
var land_mat: ShaderMaterial
var map_rect := Rect2()
var view_min := Vector2.ZERO
var view_span := 1500.0

const INK := Color(0.20, 0.14, 0.07)
const PAPER := Color(0.93, 0.87, 0.70)
const RIVER_INK := Color(0.22, 0.40, 0.56, 0.85)

const LAND_SHADER := """
shader_type canvas_item;
uniform sampler2D fog : filter_linear, repeat_disable;
uniform vec2 vmin;
uniform float span;
uniform float half_w;
uniform float fog_alpha;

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
	vec2 w = vmin + UV * span;
	vec2 tuv = (w + half_w) / (2.0 * half_w);
	// The paper: a warm sheet with slow tone changes, fibres and a few faint stains.
	float tone = fbm(UV * 3.0 + 1.3);
	vec3 paper = mix(vec3(0.85, 0.76, 0.56), vec3(0.95, 0.90, 0.74), smoothstep(0.25, 0.75, tone));
	paper *= 0.97 + 0.05 * vn(UV * vec2(520.0, 70.0));
	paper *= 1.0 - 0.07 * smoothstep(0.62, 0.72, fbm(UV * 4.0 + 9.0));
	vec2 c = UV - 0.5;
	paper *= 1.0 - 0.22 * smoothstep(0.32, 0.72, length(c) * 1.1);   // edges of the sheet a little darker
	vec3 col = paper;
	if (all(greaterThanEqual(tuv, vec2(0.0))) && all(lessThanEqual(tuv, vec2(1.0)))) {
		float seen = 1.0 - clamp(texture(fog, tuv).a / fog_alpha, 0.0, 1.0);
		// A ragged, world-fixed edge, so the inked area looks brushed on, not cut out with a compass.
		float v = seen + (fbm(w / 260.0) - 0.5) * 0.6 + (fbm(w / 55.0) - 0.5) * 0.2;
		float wash = smoothstep(0.46, 0.52, v);
		float rim = smoothstep(0.46, 0.5, v) * (1.0 - smoothstep(0.5, 0.64, v));
		// The biome picture is coarse, so its borders are bent by noise and softened, which turns the
		// pixel steps into wandering, brushed borders.
		vec2 tx = 1.0 / vec2(textureSize(TEXTURE, 0));
		vec2 bend = vec2(fbm(w / 90.0 + 3.1), fbm(w / 90.0 - 7.7)) - 0.5;
		vec2 suv = tuv + bend * tx * 2.2;
		vec3 b = texture(TEXTURE, suv).rgb * 0.4;
		b += texture(TEXTURE, suv + vec2(0.5, 0.5) * tx).rgb * 0.15;
		b += texture(TEXTURE, suv + vec2(-0.5, 0.5) * tx).rgb * 0.15;
		b += texture(TEXTURE, suv + vec2(0.5, -0.5) * tx).rgb * 0.15;
		b += texture(TEXTURE, suv + vec2(-0.5, -0.5) * tx).rgb * 0.15;
		float l = dot(b, vec3(0.3, 0.59, 0.11));
		vec3 tint = mix(vec3(1.0), mix(vec3(l), b, 0.65), 0.68);
		float gran = 0.5 * vn(w / 16.0) + 0.5 * vn(w / 6.0);   // pigment settling into the paper
		vec3 inked = paper * tint * (0.93 + 0.1 * gran);
		// Biome borders as a thin ink line, only once the picture is fine enough on screen for it.
		vec2 px = fwidth(tuv) * 1.2;
		float fine = 1.0 - smoothstep(1.5, 4.0, tx.x / fwidth(tuv).x);
		float diff = length(texture(TEXTURE, suv + vec2(px.x, 0.0)).rgb - texture(TEXTURE, suv - vec2(px.x, 0.0)).rgb)
			+ length(texture(TEXTURE, suv + vec2(0.0, px.y)).rgb - texture(TEXTURE, suv - vec2(0.0, px.y)).rgb);
		float line = smoothstep(0.05, 0.25, diff) * fine;
		inked = mix(inked, vec3(0.30, 0.22, 0.12), line * 0.4);
		col = mix(paper, inked, wash);
		col *= 1.0 - rim * 0.3;   // the wash pools darker at its edge as it dries
	}
	COLOR = vec4(col, 1.0);
}
"""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	base_img = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	base_img.fill(Color(0.1, 0.1, 0.1))
	base_tex = ImageTexture.create_from_image(base_img)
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
	land.draw.connect(func() -> void: land.draw_texture_rect(base_tex, map_rect, false))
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
			else:
				c = BIOME_COLORS[int(biome_fn.call(wx, wz))]
			base_img.set_pixel(px, py, c)
		next_row += 1
	base_tex.update(base_img)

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
		view_span = ZOOMS[zoom_index]
		var vc := Vector2(player_pos.x, player_pos.z) if view_span < half * 2.0 else Vector2.ZERO
		view_min = vc - Vector2(view_span, view_span) * 0.5
		land_mat.set_shader_parameter("fog", fog_tex)
		land_mat.set_shader_parameter("vmin", view_min)
		land_mat.set_shader_parameter("span", view_span)
		land_mat.set_shader_parameter("half_w", half)
		land_mat.set_shader_parameter("fog_alpha", FOG_ALPHA)
		queue_redraw()
		land.queue_redraw()
		backdrop.queue_redraw()

func compass(v: Vector2) -> String:
	var a := fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)   # 0 = north (-Z), 90 = east (+X)
	var names := ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]
	return names[int(roundf(a / 45.0)) % 8]

## The frame: a wine band with a row of gold teeth, like the edge of a stamped cloth.
func draw_border(rect: Rect2) -> void:
	var band := 9.0
	draw_rect(rect.grow(band * 0.5), MapIcons.WINE[1], false, band)
	draw_rect(rect.grow(band + 1.0), MapIcons.GOLD[0], false, 2.0)
	draw_rect(rect, MapIcons.GOLD[0], false, 1.5)
	var gold: Color = MapIcons.GOLD[0]
	var step := 14.0
	var n := int(rect.size.x / step)
	for i in n:
		var x := rect.position.x + (float(i) + 0.5) * rect.size.x / float(n)
		for top in [true, false]:
			var y := rect.position.y - band * 0.5 if top else rect.end.y + band * 0.5
			draw_colored_polygon(PackedVector2Array([Vector2(x - 3.5, y + 2.5), Vector2(x + 3.5, y + 2.5), Vector2(x, y - 2.5)]) if top else PackedVector2Array([Vector2(x - 3.5, y - 2.5), Vector2(x + 3.5, y - 2.5), Vector2(x, y + 2.5)]), gold)
	n = int(rect.size.y / step)
	for i in n:
		var y := rect.position.y + (float(i) + 0.5) * rect.size.y / float(n)
		for left in [true, false]:
			var x := rect.position.x - band * 0.5 if left else rect.end.x + band * 0.5
			var d := 1.0 if left else -1.0
			draw_colored_polygon(PackedVector2Array([Vector2(x + 2.5 * d, y - 3.5), Vector2(x + 2.5 * d, y + 3.5), Vector2(x - 2.5 * d, y)]), gold)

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

func _draw() -> void:
	var vp := size
	var side := minf(vp.x, vp.y) * 0.84
	var origin := (vp - Vector2(side, side)) * 0.5
	var rect := Rect2(origin, Vector2(side, side))
	var font := ThemeDB.fallback_font
	var labels: Array = []   # [priority, position, text, size, colour]; placed at the end so they never pile on each other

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
			if not explored(bn[0]):
				continue
			var bp: Vector2 = to_screen.call(bn[0])
			var text: String = bn[1]
			var fs := 22 if zoom_index == 2 else 18
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if rect.grow(-6.0).encloses(Rect2(bp - Vector2(tw * 0.5, fs), Vector2(tw, fs * 1.2))):
				draw_string(font, bp - Vector2(tw * 0.5, -fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, 0.42))

	# Lakes you have spotted, drawn to scale.
	var lake_marks: Array = []   # lake centres; their tokens go on after the rivers
	var nearest_lake := -1
	var nearest_lake_d := INF
	for i in lakes.size():
		var l: Dictionary = lakes[i]
		var lp: Vector2 = to_screen.call(l["pos"])
		var lr := float(l["radius"]) / span * side
		if inside.call(lp):
			var poly := PackedVector2Array()
			for wp in l["outline"]:
				poly.append(to_screen.call(wp))
			draw_colored_polygon(poly, Color(0.36, 0.55, 0.66, 0.65))
			poly.append(poly[0])
			draw_polyline(poly, Color(0.16, 0.28, 0.38, 0.9), 1.6, true)
			lake_marks.append(l["pos"])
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
			if rect.grow(-2.0).has_point(sp) and explored(wp):
				run.append(sp)
			else:
				if run.size() > 1:
					draw_polyline(run, RIVER_INK, px_w, true)
				run = PackedVector2Array()
		if run.size() > 1:
			draw_polyline(run, RIVER_INK, px_w, true)

	# Lakes: carved ripples on an indigo stamp at the middle of each.
	var tr: float = [17.0, 14.0, 12.0, 10.0][zoom_index]
	for lc in lake_marks:
		var lp: Vector2 = to_screen.call(lc)
		var rot := MapIcons.tilt_for(lc)
		MapIcons.token(self, lp, tr * 0.85, MapIcons.INDIGO, rot)
		MapIcons.ripples(self, lp, tr * 0.85, rot, MapIcons.INDIGO[2])
		labels.append([3, lp + Vector2(tr + 4, 6), "Lake", 18, Color(0.9, 0.97, 1.0)])

	# Every token is the same carved stamp; its size follows the zoom so the map never clutters.

	# Waterfalls: carved steps on an indigo stamp.
	for wf in waterfalls:
		var wp: Vector2 = to_screen.call(wf)
		if not inside.call(wp):
			continue
		var rot := MapIcons.tilt_for(wf)
		MapIcons.token(self, wp, tr * 0.85, MapIcons.INDIGO, rot)
		MapIcons.falls(self, wp, tr * 0.85, rot, MapIcons.INDIGO[2])
		if zoom_index < 2:
			labels.append([5, wp + Vector2(tr + 4, 5), "Waterfall", 14, Color(0.85, 0.95, 1.0)])

	# Leaf rafts: the Aya fern on a leaf-green stamp (only when zoomed in, there are many).
	if zoom_index < 2:
		for rf in rafts:
			var rp: Vector2 = to_screen.call(rf)
			if not inside.call(rp):
				continue
			var rot := MapIcons.tilt_for(rf)
			MapIcons.token(self, rp, tr * 0.7, MapIcons.LEAF, rot)
			MapIcons.aya(self, rp, tr * 0.7, rot, MapIcons.LEAF[2])
			labels.append([6, rp + Vector2(tr + 2, 5), "Leaf raft", 13, Color(0.7, 1.0, 0.55)])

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
			draw_dashed_line(pp0, np, Color(0.96, 0.75, 0.82, 0.9), 2.0, 8.0)
	for m in mounds:
		var mp: Vector2 = to_screen.call(m["pos"])
		if not inside.call(mp):
			continue
		var rot := MapIcons.tilt_for(m["pos"])
		if m["dead"]:
			MapIcons.token(self, mp, tr, MapIcons.STONE, rot)
			MapIcons.akoben(self, mp, tr, rot, Color(MapIcons.STONE[2], 0.45))
			MapIcons.crack(self, mp, tr, rot, MapIcons.STONE[1])
		else:
			MapIcons.token(self, mp, tr, MapIcons.TERRACOTTA, rot)
			MapIcons.akoben(self, mp, tr, rot, MapIcons.TERRACOTTA[2])
		if zoom_index < 2:
			var label := "Colony gone" if m["dead"] else "Termite mound"
			labels.append([4, mp + Vector2(tr + 6, 6), label, 18, Color(1, 1, 1)])

	# Biome relics you have seen: the Nyansapo wisdom knot in Ashanti gold.
	for rl in relics:
		var lp: Vector2 = to_screen.call(rl["pos"])
		if not inside.call(lp):
			continue
		var rot := MapIcons.tilt_for(rl["pos"])
		MapIcons.token(self, lp, tr, MapIcons.GOLD, rot)
		MapIcons.nyansapo(self, lp, tr, rot, MapIcons.GOLD[2])
		labels.append([2, lp + Vector2(tr + 4, 6), RELIC_NAMES.get(int(rl["biome"]), "Biome relic"), 16, Color(1.0, 0.9, 0.5)])

	# Bosses you have seen and not yet beaten: Akofena, the crossed swords.
	for bs in bosses:
		var bp: Vector2 = to_screen.call(bs["pos"])
		if not inside.call(bp):
			continue
		var rot := MapIcons.tilt_for(bs["pos"])
		MapIcons.token(self, bp, tr * 1.1, MapIcons.TERRACOTTA, rot)
		MapIcons.akofena(self, bp, tr * 1.1, rot, MapIcons.TERRACOTTA[2])
		labels.append([1, bp + Vector2(tr + 6, 6), String(bs["name"]), 16, Color(1.0, 0.7, 0.6)])

	# The rival red ant nest: Fihankra, the walled compound, in their red; grey and cracked once beaten.
	if rival_pos != Vector2.INF:
		var rp: Vector2 = to_screen.call(rival_pos)
		if inside.call(rp):
			var rrot := MapIcons.tilt_for(rival_pos)
			if rival_dead:
				MapIcons.token(self, rp, tr * 1.1, MapIcons.STONE, rrot)
				MapIcons.fihankra(self, rp, tr * 1.1, rrot, Color(MapIcons.STONE[2], 0.45))
				MapIcons.crack(self, rp, tr * 1.1, rrot, MapIcons.STONE[1])
				labels.append([1, rp + Vector2(tr + 6, 6), "Red ants (gone)", 16, Color(1, 1, 1)])
			else:
				MapIcons.token(self, rp, tr * 1.1, RIVAL_RED, rrot)
				MapIcons.fihankra(self, rp, tr * 1.1, rrot, RIVAL_RED[2])
				labels.append([1, rp + Vector2(tr + 6, 6), "Red ant nest (level %d)" % rival_level, 16, Color(1, 1, 1)])

	# Log cabins: Mframadan, the sturdy house, on a stone slab.
	for cb in cabins:
		var cp: Vector2 = to_screen.call(cb)
		if not inside.call(cp):
			continue
		var rot := MapIcons.tilt_for(cb)
		MapIcons.token(self, cp, tr, MapIcons.STONE, rot)
		MapIcons.mframadan(self, cp, tr, rot, MapIcons.STONE[2])
		labels.append([1, cp + Vector2(tr + 4, 8), "Cabin", 16, Color(1, 1, 1)])

	# Corn fields: Bese saka, the bunch of nuts, plenty.
	for fm in farms:
		var fp: Vector2 = to_screen.call(fm)
		if not inside.call(fp):
			continue
		var rot := MapIcons.tilt_for(fm)
		MapIcons.token(self, fp, tr, MapIcons.GOLD, rot)
		MapIcons.bese_saka(self, fp, tr, rot, MapIcons.GOLD[2])
		labels.append([1, fp + Vector2(tr + 4, 6), "Corn field", 16, Color(1.0, 0.92, 0.5)])

	# Dye stones: small stamps in the pigment's own colour, with a drop of dye cut into them.
	for pg in pigments:
		var gp: Vector2 = to_screen.call(pg["pos"])
		if not inside.call(gp):
			continue
		var c := Pigments.pickup_colour(pg["kind"])
		var r := tr * 0.7
		var ink := Color(1, 1, 1) if c.get_luminance() < 0.6 else Color(0.1, 0.08, 0.06)
		MapIcons.token(self, gp, r, [c, c.darkened(0.6), ink], MapIcons.tilt_for(pg["pos"]))
		var drop := PackedVector2Array([gp + Vector2(0, -0.6) * r])   # a teardrop: the point up, round below
		for i in 11:
			var a := deg_to_rad(-60.0 + 300.0 * float(i) / 10.0)
			drop.append(gp + (Vector2(0, 0.12) + Vector2(cos(a), sin(a)) * 0.32) * r)
		draw_colored_polygon(drop, ink)
		if zoom_index == 0:
			labels.append([2, gp + Vector2(r + 4, 5), String(Pigments.COLOUR_NAMES[pg["kind"]]).capitalize() + " dye", 14, c.lightened(0.3)])

	# Spawn Point: Sankofa, go back and fetch it.
	var sp: Vector2 = to_screen.call(start_pos)
	if inside.call(sp):
		MapIcons.token(self, sp, tr * 1.15, MapIcons.WINE, -0.05)
		MapIcons.sankofa(self, sp, tr * 1.15, -0.05, MapIcons.WINE[2])
		MapIcons.seal(self, sp, tr * 1.15)
		labels.append([0, sp + Vector2(tr + 8, tr + 12), "Spawn Point", 16, MapIcons.SEAL])

	# Your outposts: Fihankra, the walled compound.
	for op in outposts:
		var opp: Vector2 = to_screen.call(op)
		if not inside.call(opp):
			continue
		var orot := MapIcons.tilt_for(op)
		MapIcons.token(self, opp, tr, MapIcons.WINE, orot)
		MapIcons.fihankra(self, opp, tr, orot, MapIcons.WINE[2])
		MapIcons.seal(self, opp, tr)
		labels.append([1, opp + Vector2(tr + 6, 6), "Outpost", 16, MapIcons.SEAL])

	# Your queen: Adinkrahene, chief of the symbols.
	if queen_pos != Vector2.INF:
		var qp: Vector2 = to_screen.call(queen_pos)
		if inside.call(qp):
			MapIcons.token(self, qp, tr * 1.1, MapIcons.WINE, 0.06)
			MapIcons.adinkrahene(self, qp, tr * 1.1, 0.06, MapIcons.WINE[2])
			MapIcons.seal(self, qp, tr * 1.1)
			labels.append([0, qp + Vector2(tr + 8, -6), "Your queen", 16, MapIcons.SEAL])

	# You: Dwennimmen, the ram's horns, as antennae pointing the way you face.
	var pp: Vector2 = to_screen.call(ppos)
	if inside.call(pp):
		var pr := tr * 1.2
		MapIcons.token(self, pp, pr, MapIcons.WINE, 0.0)
		draw_arc(pp, pr * 1.3, 0, TAU, 40, Color(0.98, 0.92, 0.94, 0.9), 2.0, true)
		MapIcons.dwennimmen(self, pp, pr, player_dir, MapIcons.WINE[2])

	# The compass, and the colony's name across the top of the map.
	MapIcons.compass(self, rect.position + Vector2(side - 34.0, 52.0), 20.0, font)
	MapIcons.cartouche(self, Vector2(rect.get_center().x, rect.position.y + 8.0), "SPAWN POINT", font, 18)

	# Labels: most important first. A label that would overlap one already placed is left out.
	labels.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var placed: Array = []
	for lb in labels:
		var text: String = lb[2]
		var fs: int = lb[3]
		var at: Vector2 = lb[1]
		var tsz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var box := Rect2(at + Vector2(0, -tsz.y * 0.8), tsz).grow(3.0)
		if not rect.encloses(box):
			continue
		var clash := false
		for q: Rect2 in placed:
			if q.intersects(box):
				clash = true
				break
		if clash:
			continue
		placed.append(box)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(PAPER, 0.85))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)

	# Top line: where you are, and where the nearest living mound is.
	var top := "Map   [M] close   [Z] zoom (%s)   you are at x %d, z %d" % ["whole world" if span >= half * 2.0 else "%d units across" % int(span), int(player_pos.x), int(player_pos.z)]
	draw_string(font, origin + Vector2(0, -46), top, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1))
	var info := "No termite mound spotted yet. Explore, then check again."
	if nearest >= 0:
		var mpos: Vector2 = mounds[nearest]["pos"]
		info = "Nearest termite mound: %d units %s" % [int(nearest_d), compass(mpos - ppos)]
	draw_string(font, origin + Vector2(0, -20), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.85, 0.4))
	var lake_info := "No lake spotted yet. Explore, then check again."
	if nearest_lake >= 0:
		var lpos: Vector2 = lakes[nearest_lake]["pos"]
		lake_info = "Nearest lake: %d units %s" % [maxi(0, int(nearest_lake_d)), compass(lpos - ppos)]
	draw_string(font, origin + Vector2(0, side + 56.0), lake_info, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.6, 0.85, 1.0))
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
		var river_info := "Nearest river: %d units %s" % [int(river_d), compass(river_at - ppos)] if river_d > 30.0 else "You are at a river"
		var rw := font.get_string_size(river_info, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(font, origin + Vector2(side - rw, side + 56.0), river_info, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.45, 0.7, 1.0))
	var kx := origin.x
	for i in 7:
		var bc: Color = BIOME_COLORS[i]
		var grey := Color(bc.get_luminance(), bc.get_luminance(), bc.get_luminance())
		var wash: Color = Color(1, 1, 1).lerp(grey.lerp(bc, 0.65), 0.68) * PAPER
		draw_rect(Rect2(Vector2(kx, origin.y + side + 18.0), Vector2(14, 14)), Color(wash, 1.0), true)
		draw_string(font, Vector2(kx + 20.0, origin.y + side + 31.0), BIOME_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1))
		kx += side / 7.0
