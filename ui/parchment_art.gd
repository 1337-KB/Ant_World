extends RefCounted
## Hand-made looking art for the craft menu: aged leaf paper with torn edges, twisted rope,
## leaf frames for the item pictures and wobbly ink rules. All drawn once from noise, so
## every edge is a little uneven, and kept in a cache.

const INK := Color(0.18, 0.14, 0.06)
const INK_SOFT := Color(0.30, 0.25, 0.12)
const INK_OK := Color(0.18, 0.30, 0.09)
const INK_BAD := Color(0.60, 0.16, 0.08)
const OLIVE := Color(0.29, 0.36, 0.14)

static var _cache := {}

static func _noise(seed_: int, freq: float, octaves: int = 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n

# Aged paper, drawn at half size and scaled up. Torn, darkened edges and faint leaf veins.
static func paper(w: int, h: int) -> ImageTexture:
	var key := "paper%dx%d" % [w, h]
	if _cache.has(key):
		return _cache[key]
	var iw := w / 2
	var ih := h / 2
	var img := Image.create(iw, ih, false, Image.FORMAT_RGBA8)
	var tone := _noise(11, 0.012)
	var fibre := _noise(23, 0.09, 2)
	var tear := _noise(37, 0.05, 3)
	var light := Color(0.94, 0.88, 0.70)
	var dark := Color(0.84, 0.75, 0.53)
	var burn := Color(0.50, 0.37, 0.18)
	for y in ih:
		for x in iw:
			# How far in from the nearest edge, and how ragged the edge is just there.
			var d := minf(minf(x, iw - 1 - x), minf(y, ih - 1 - y))
			var edge := 3.0 + 5.0 * (tear.get_noise_2d(x * 1.0, y * 1.0) * 0.5 + 0.5)
			if d < edge - 1.0:
				continue   # torn away
			var c := light.lerp(dark, clampf(tone.get_noise_2d(x, y) * 0.7 + 0.45, 0.0, 1.0))
			c = c.darkened(maxf(0.0, fibre.get_noise_2d(x * 0.25, y * 3.0)) * 0.10)
			var age := clampf(1.0 - (d - edge) / 16.0, 0.0, 1.0)
			c = c.lerp(burn, age * age * 0.75)
			c.a = clampf(d - edge + 1.0, 0.0, 1.0)
			img.set_pixel(x, y, c)
	_veins(img, iw, ih)
	img.resize(w, h, Image.INTERPOLATE_BILINEAR)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

# A faint midrib across the sheet with side veins, like the leaf the paper was pressed from.
static func _veins(img: Image, iw: int, ih: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var a := Vector2(iw * 0.08, ih * 0.92)
	var b := Vector2(iw * 0.95, ih * 0.12)
	var mid := (a + b) * 0.5 + Vector2(-iw * 0.06, -ih * 0.05)
	var pts: Array[Vector2] = []
	for i in 60:
		var t := i / 59.0
		pts.append(a.lerp(mid, t).lerp(mid.lerp(b, t), t))
	_stroke(img, pts, 0.07)
	for i in range(6, 56, 7):
		var p := pts[i]
		var side := 1.0 if (i / 7) % 2 == 0 else -1.0
		var dir := (b - a).normalized().rotated(side * deg_to_rad(rng.randf_range(38, 52)))
		var branch: Array[Vector2] = []
		var length := rng.randf_range(0.18, 0.32) * iw
		for j in 20:
			branch.append(p + dir.rotated(side * j * 0.012) * length * (j / 19.0))
		_stroke(img, branch, 0.045)

static func _stroke(img: Image, pts: Array[Vector2], strength: float) -> void:
	for i in pts.size() - 1:
		var steps := int(pts[i].distance_to(pts[i + 1])) + 1
		for s in steps:
			var p := pts[i].lerp(pts[i + 1], float(s) / steps)
			var x := int(p.x)
			var y := int(p.y)
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				img.set_pixel(x, y, Color(c.darkened(strength), c.a))

# One pixel of twisted three-strand rope. along: pixels down the rope; across: -1..1.
static func _rope_px(along: float, across: float, hair: float) -> Color:
	var base := Color(0.78, 0.54, 0.22)
	var round_ := sqrt(maxf(0.0, 1.0 - across * across))
	var twist := fposmod(along * 0.55 + across * 5.0, 9.0) / 9.0
	var strand := pow(sin(twist * PI), 0.7)      # each strand bulges between grooves
	var lit := clampf(round_ * (0.75 - across * 0.35), 0.0, 1.0)   # light from the upper left
	var c := base.darkened(0.65 * (1.0 - lit))
	c = c.lightened(0.30 * strand * lit)
	c = c.darkened(0.55 * (1.0 - strand))
	return c.darkened(hair * 0.22)

# Rope running down, frayed at both ends; tiles if the ends are left on.
static func rope(w: int, h: int) -> ImageTexture:
	var key := "rope%dx%d" % [w, h]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var hair := _noise(51, 0.35, 2)
	for y in h:
		for x in w:
			var across := (x + 0.5) / w * 2.0 - 1.0
			if absf(across) > 0.9:
				continue
			img.set_pixel(x, y, _rope_px(y, across, hair.get_noise_2d(x * 3.0, y * 0.5) * 0.5 + 0.5))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

# A short lashing of rope across the paper's edge: two turns with a shadow under them.
static func tie(w: int, h: int, seed_: int) -> ImageTexture:
	var key := "tie%dx%d_%d" % [w, h, seed_]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var hair := _noise(60 + seed_, 0.35, 2)
	var turn_h := (h - 4) / 2.0
	for y in h:
		for x in w:
			for turn in 2:
				var cy := 1.0 + turn_h * (turn + 0.5) + (x - w * 0.5) * 0.06 * (1 if turn == 0 else -1)
				var across := (y - cy) / (turn_h * 0.5)
				var end := minf(x, w - 1 - x) / (turn_h * 0.5)   # round the cut ends
				var cap := absf(across) < 0.95 and (end >= 1.0 or across * across + (1.0 - end) * (1.0 - end) < 0.9)
				if cap:
					img.set_pixel(x, y, Color(_rope_px(x + turn * 3.0, across, hair.get_noise_2d(x * 0.5, y * 3.0) * 0.5 + 0.5), 1.0))
				elif absf(across) < 1.25 and img.get_pixel(x, y).a == 0.0 and y > cy:
					img.set_pixel(x, y, Color(0, 0, 0, 0.3))   # shadow on the paper
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

# A leaf outline drawn in ink with a pale green wash and veins. Each seed tilts it a little.
static func leaf(size: int, seed_: int) -> ImageTexture:
	var key := "leaf%d_%d" % [size, seed_]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var wob := _noise(seed_ * 7 + 3, 0.08, 2)
	var tilt := deg_to_rad(45.0 + (seed_ % 5 - 2) * 4.0)
	var wash := Color(0.55, 0.64, 0.30, 0.28)
	var line := 3.2 / size * 2.0
	for y in size:
		for x in size:
			var p := (Vector2(x + 0.5, y + 0.5) / size * 2.0 - Vector2.ONE).rotated(-tilt)
			var u := p.x / 0.96
			var v := p.y
			if absf(u) >= 1.0:
				continue
			var half := 0.56 * pow(1.0 - u * u, 0.75) * (1.0 + wob.get_noise_2d(x, y) * 0.08)
			if absf(v) > half:
				continue
			var c := wash
			if absf(v) > half - line:
				c = Color(OLIVE, 0.95)                     # outline
			elif absf(v - u * 0.04) < line * 0.35:
				c = Color(OLIVE, 0.55)                     # midrib
			elif fposmod(u * 4.5 - absf(v) * 2.4, 1.0) < 0.05:
				c = Color(OLIVE, 0.30)                     # side veins
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

# A hand-drawn dashed ink line to sit between recipes.
static func rule(w: int, seed_: int) -> ImageTexture:
	var key := "rule%d_%d" % [w, seed_]
	if _cache.has(key):
		return _cache[key]
	var h := 6
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var x := rng.randi_range(0, 6)
	var y := 2.5
	while x < w:
		var dash := rng.randi_range(7, 16)
		for i in dash:
			if x + i >= w:
				break
			y = clampf(y + rng.randf_range(-0.25, 0.25), 1.5, 3.5)
			for t in 2:
				img.set_pixel(x + i, int(y) + t, Color(INK_SOFT, 0.55 if t == 0 else 0.3))
		x += dash + rng.randi_range(4, 9)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

static func font(path: String, weight: int = 400) -> Font:
	var key := "font%s%d" % [path, weight]
	if _cache.has(key):
		return _cache[key]
	var f := FontVariation.new()
	f.base_font = load(path)
	var ts := TextServerManager.get_primary_interface()
	f.variation_opentype = {ts.name_to_tag("wght"): weight}
	_cache[key] = f
	return f

# ---------- A sheet on a rope, for any panel ----------

const CAVEAT := "res://ui/fonts/Caveat.ttf"
const LORA := "res://ui/fonts/Lora.ttf"
const LORA_ITALIC := "res://ui/fonts/Lora-Italic.ttf"

# Builds a sheet of paper with a rope down its left side, lashed on. Put content in
# parts["sheet"] and call fit_sheet() with the height you need.
static func sheet_parts(width: int, rim: int = 22) -> Dictionary:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rope_back := TextureRect.new()
	rope_back.texture = rope(24, 256)
	rope_back.stretch_mode = TextureRect.STRETCH_TILE
	rope_back.position = Vector2(rim - 16, 10)
	rope_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(rope_back)
	var sheet := PanelContainer.new()
	sheet.position = Vector2(rim, 0)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(sheet)
	var ties: Array[TextureRect] = []
	for i in 4:
		var t := TextureRect.new()
		t.texture = tie(64, 26, i)
		t.size = Vector2(64, 26)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(t)
		ties.append(t)
	return {"holder": holder, "sheet": sheet, "rope": rope_back, "ties": ties, "w": width, "rim": rim, "h": 0}

static func fit_sheet(parts: Dictionary, height: int) -> void:
	var h := int(ceil(height / 10.0)) * 10   # round up so small changes reuse the same paper
	if int(parts["h"]) == h:
		return
	parts["h"] = h
	var w: int = parts["w"]
	var style := StyleBoxTexture.new()
	style.texture = paper(w, h)
	style.content_margin_left = 40
	style.content_margin_right = 30
	style.content_margin_top = 22
	style.content_margin_bottom = 26
	var sheet: PanelContainer = parts["sheet"]
	sheet.add_theme_stylebox_override("panel", style)
	sheet.custom_minimum_size = Vector2(w, h)
	sheet.size = Vector2(w, h)
	var rope_back: TextureRect = parts["rope"]
	rope_back.size = Vector2(24, h - 20)
	var ties: Array[TextureRect] = parts["ties"]
	var n := clampi(int(h / 140.0) + 1, 2, 4)
	for i in ties.size():
		ties[i].visible = i < n
		ties[i].position = Vector2(int(parts["rim"]) - 26, 30 + (h - 100) * i / float(n - 1))
	(parts["holder"] as Control).size = Vector2(w + int(parts["rim"]), h)

static func ink_label(text: String, path: String, weight: int, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font(path, weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

# A box drawn in ink, a little crooked, with a tick in it once done.
static func checkbox(done: bool, seed_: int) -> ImageTexture:
	var key := "check%s_%d" % [done, seed_]
	if _cache.has(key):
		return _cache[key]
	var s := 30
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 13 + 1
	var c: Array[Vector2] = []
	for p in [Vector2(5, 7), Vector2(23, 6), Vector2(24, 25), Vector2(6, 24)]:
		c.append(p + Vector2(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2)))
	for i in 4:
		_line(img, c[i], c[(i + 1) % 4] + Vector2(rng.randf_range(-0.8, 0.8), 0), INK_SOFT, 1.1)
	if done:
		_line(img, Vector2(8, 15), Vector2(13, 21), INK_OK, 1.9)
		_line(img, Vector2(13, 21), Vector2(27, 2), INK_OK, 1.6)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

static func _line(img: Image, a: Vector2, b: Vector2, col: Color, radius: float) -> void:
	var steps := int(a.distance_to(b) * 2.0) + 1
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		for y in range(int(p.y - radius - 1), int(p.y + radius + 2)):
			for x in range(int(p.x - radius - 1), int(p.x + radius + 2)):
				if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
					continue
				var cover := clampf(radius + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(p), 0.0, 1.0)
				if cover > img.get_pixel(x, y).a:
					img.set_pixel(x, y, Color(col, cover))

# A thin hand-inked progress bar: an outlined leaf-ended strip, filled with green wash.
static func progress_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(170, 11)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(INK_SOFT, 0.08)
	back.border_color = Color(INK_SOFT, 0.8)
	back.set_border_width_all(2)
	back.corner_radius_top_left = 6
	back.corner_radius_bottom_right = 6
	back.corner_radius_top_right = 1
	back.corner_radius_bottom_left = 1
	var fill := back.duplicate() as StyleBoxFlat
	fill.bg_color = Color(0.36, 0.48, 0.17, 0.9)
	fill.border_color = Color(OLIVE, 0.9)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

# A dashed ink rule that stretches across its container.
static func rule_rect(seed_: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = rule(420, seed_)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.custom_minimum_size = Vector2(0, 6)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
