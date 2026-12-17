class_name DeathScreen
extends CanvasLayer

# What you see after you die while the land at your spawn is made ready (main.gd _on_respawned): the world goes
# soft and dark behind a blur, and the Nkyimkyim sign blinks in the top left corner until it is all built.
# Nkyimkyim, the Adinkra sign of twisting paths: toughness, and coming through hardship changed but whole.
#
#   freeze(image)   shows this still picture (the last frame before you died) instead of the live view, so the
#                   camera seems to stay where you fell and you never see the new spot being built behind the blur
#   finish()        crossfades to the live view at your new spot, clears the blur and frees itself

const BLUR_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D frozen_tex : filter_linear_mipmap;
uniform float frozen = 0.0;   // 1 shows the still picture of where you died, 0 the live view
uniform float amount = 0.0;   // 0 clear, 1 fully blurred and darkened
// (One copy per texture: a shader function cannot take both the screen and an ordinary texture.)
vec3 soft_screen(vec2 uv, vec2 px, float lod) {
	vec3 c = textureLod(screen_tex, uv, lod).rgb * 0.4;
	c += textureLod(screen_tex, uv + vec2(px.x, 0.0), lod).rgb * 0.15;
	c += textureLod(screen_tex, uv - vec2(px.x, 0.0), lod).rgb * 0.15;
	c += textureLod(screen_tex, uv + vec2(0.0, px.y), lod).rgb * 0.15;
	c += textureLod(screen_tex, uv - vec2(0.0, px.y), lod).rgb * 0.15;
	return c;
}
vec3 soft_frozen(vec2 uv, vec2 px, float lod) {
	vec3 c = textureLod(frozen_tex, uv, lod).rgb * 0.4;
	c += textureLod(frozen_tex, uv + vec2(px.x, 0.0), lod).rgb * 0.15;
	c += textureLod(frozen_tex, uv - vec2(px.x, 0.0), lod).rgb * 0.15;
	c += textureLod(frozen_tex, uv + vec2(0.0, px.y), lod).rgb * 0.15;
	c += textureLod(frozen_tex, uv - vec2(0.0, px.y), lod).rgb * 0.15;
	return c;
}
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 6.0 * amount;
	float lod = 4.5 * amount;
	vec3 c = soft_screen(SCREEN_UV, px, lod);
	if (frozen > 0.0) {
		c = mix(c, soft_frozen(SCREEN_UV, px, max(lod - 1.0, 0.0)), frozen);   // (the still is half size: one level less)
	}
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(grey), 0.45 * amount) * (1.0 - 0.45 * amount);
	COLOR = vec4(c, 1.0);
}
"""
const INK := Color(0.95, 0.9, 0.8)
const BLUR_IN := 0.5      # seconds for the blur to come in
const BLUR_OUT := 0.6     # and to clear at the end
const MIN_TIME := 2.5     # it shows at least this long, even when there is nothing to load (long enough to read the tip)

var blur: ColorRect
var sign_ui: Control
var amount := 0.0
var time := 0.0
var closing := false
var wants_close := false
var tip := ""
var frozen := 0.0          # how much of the still picture shows (freeze()); fades out as the screen closes

func _init() -> void:
	layer = 90   # above the HUD
	tip = LoadingScreen.TIPS[randi() % LoadingScreen.TIPS.size()]   # the same tips as the loading screen
	process_mode = Node.PROCESS_MODE_ALWAYS
	blur = ColorRect.new()
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur.mouse_filter = Control.MOUSE_FILTER_STOP
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BLUR_SHADER
	mat.shader = sh
	blur.material = mat
	add_child(blur)
	sign_ui = Control.new()
	sign_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	sign_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign_ui.draw.connect(paint_sign)
	add_child(sign_ui)

## Shows `img` (the last frame before you died) in place of the live view until the screen closes.
func freeze(img: Image) -> void:
	if img == null or img.is_empty():
		return
	img.resize(maxi(1, img.get_width() / 2), maxi(1, img.get_height() / 2), Image.INTERPOLATE_BILINEAR)
	img.generate_mipmaps()
	var mat := blur.material as ShaderMaterial
	mat.set_shader_parameter("frozen_tex", ImageTexture.create_from_image(img))
	frozen = 1.0
	mat.set_shader_parameter("frozen", frozen)

func finish() -> void:
	wants_close = true

func _process(delta: float) -> void:
	time += delta
	if wants_close and time >= MIN_TIME:
		closing = true
	if closing:
		# First the still picture gives way to the live view at your new spot (still blurred), then the blur clears.
		if frozen > 0.0:
			frozen = maxf(0.0, frozen - delta / BLUR_OUT)
			(blur.material as ShaderMaterial).set_shader_parameter("frozen", frozen)
			sign_ui.queue_redraw()
			return
		amount -= delta / BLUR_OUT
		if amount <= 0.0:
			queue_free()
			return
	else:
		amount = minf(1.0, amount + delta / BLUR_IN)
	(blur.material as ShaderMaterial).set_shader_parameter("amount", smoothstep(0.0, 1.0, amount))
	sign_ui.queue_redraw()

# The sign in the top left corner, blinking: it breathes in and out, about once a second.
func paint_sign() -> void:
	var blink := 0.25 + 0.75 * pow(0.5 + 0.5 * sin(time * TAU * 0.9), 1.5)
	var alpha := blink * clampf(amount * 1.5, 0.0, 1.0)
	var s := clampf(sign_ui.size.y * 0.06, 30.0, 64.0)
	nkyimkyim(sign_ui, Vector2(s * 1.6, s * 2.1), s, Color(INK, alpha))
	# In the middle, steady: an ant's head with crossed-out eyes.
	var hs := clampf(sign_ui.size.y * 0.17, 70.0, 170.0)
	dead_ant_head(sign_ui, sign_ui.size * Vector2(0.5, 0.45), hs, clampf(amount * 1.4 - 0.1, 0.0, 1.0))
	# A tip across the bottom while you wait, steady (only the sign blinks), coming and going with the blur.
	var font := ThemeDB.fallback_font
	var size := sign_ui.size
	var fs := clampi(int(size.y * 0.026), 15, 28)
	var tw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2((size.x - tw) * 0.5, size.y * 0.86)
	var ta := clampf(amount * 1.3 - 0.2, 0.0, 1.0)
	sign_ui.draw_string(font, Vector2(size.x * 0.5 - font.get_string_size("TIP", HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 4).x * 0.5, at.y - fs * 1.4), "TIP", HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 4, Color(INK, 0.55 * ta))
	sign_ui.draw_string_outline(font, at, tip, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.5 * ta))
	sign_ui.draw_string(font, at, tip, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, 0.9 * ta))

# An ant's head seen from the front, knocked out: drawn like a real worker ant's, in wine with white line art (the
# map's colours). A head shaped like a rounded box, broadest across the eyes, narrowing to the jaw, with a shallow dip
# in the crown; big oval compound eyes at the sides, each crossed out; the elbowed antennae rising from sockets low
# between the eyes, a long scape out to the elbow and then a beaded, clubbed whip hanging limp; the clypeus over the
# mouth and the ridges between the antennae; and sickle-shaped mandibles crossing at the tips, toothed on the inside.
# `at` is the head's middle, `s` about its height; `alpha` fades it all.
const HEAD_WINE := Color("72243E")
const HEAD_DEEP := Color("4B1528")
const HEAD_LINE := Color(1.0, 0.97, 0.97)

static func dead_ant_head(ci: CanvasItem, at: Vector2, s: float, alpha: float) -> void:
	if alpha <= 0.01:
		return
	var fill := Color(HEAD_WINE, alpha)
	var deep := Color(HEAD_DEEP, alpha)
	var ink := Color(HEAD_LINE, alpha)
	var lw := maxf(1.5, s * 0.022)
	var P := func(x: float, y: float) -> Vector2: return at + Vector2(x, y) * s
	# The antennae, behind everything: an outlined tube for the scape, then the whip of beads.
	for side: float in [-1.0, 1.0]:
		var scape := smooth([P.call(side * 0.12, 0.08), P.call(side * 0.33, -0.33), P.call(side * 0.55, -0.62), P.call(side * 0.72, -0.8)], 6, false)
		tube(ci, scape, s * 0.05, s * 0.035, fill, ink, lw)
		var elbow: Vector2 = scape[scape.size() - 1]
		var beads: Array[Vector2] = []
		for k in 11:
			var t := float(k + 1) / 11.0
			beads.append(elbow + Vector2(side * (0.34 * t + 0.07 * t * t), -0.08 * t + 0.72 * t * t) * s)
		var whip: PackedVector2Array = [elbow]
		whip.append_array(beads)
		tube(ci, whip, s * 0.022, s * 0.022, fill, ink, lw * 0.9)
		disc(ci, elbow, s * 0.042, fill, ink, lw)
		for k in beads.size():
			var r := s * (0.026 if k < 8 else 0.034 + 0.008 * float(k - 8))
			disc(ci, beads[k], r, fill, ink, lw * 0.9)
	# The mandibles, under the jaw (the head covers their hinges), hanging open: two curved blades, each sweeping
	# down and in to a hooked point, with teeth along the inner, biting edge.
	for side: float in [-1.0, 1.0]:
		var blade := smooth([P.call(side * 0.27, 0.28), P.call(side * 0.37, 0.44), P.call(side * 0.33, 0.6), P.call(side * 0.2, 0.72), P.call(side * 0.06, 0.78)], 5, false)
		var tip: Vector2 = P.call(side * 0.06, 0.78)
		var root: Vector2 = P.call(side * 0.13, 0.36)
		var path := smooth([tip, P.call(side * 0.1, 0.66), P.call(side * 0.13, 0.52), root], 4, false)
		for k in range(1, path.size()):   # the biting edge back up to the root, toothed
			var q := path[k]
			if k % 3 == 1 and k < path.size() - 2:
				q += Vector2(-side * s * 0.035, s * 0.012)   # a tooth, pointing in
			blade.append(q)
		shape(ci, blade, deep, ink, lw)
	# The head.
	var right := [Vector2(0.0, -0.4), Vector2(0.17, -0.45), Vector2(0.36, -0.41), Vector2(0.48, -0.28), Vector2(0.53, -0.07),
		Vector2(0.5, 0.13), Vector2(0.42, 0.28), Vector2(0.29, 0.37), Vector2(0.13, 0.41)]
	var ring: Array[Vector2] = []
	for v: Vector2 in right:
		ring.append(P.call(v.x, v.y))
	ring.append(P.call(0.0, 0.42))
	for i in range(right.size() - 1, 0, -1):
		ring.append(P.call(-right[i].x, right[i].y))
	var head := smooth(ring, 5, true)
	shape(ci, head, fill, ink, lw * 1.3)
	# The face is bare: just the eyes, each a crossed-out X.
	for side: float in [-1.0, 1.0]:
		var e: Vector2 = P.call(side * 0.27, -0.06)
		var r := s * 0.085
		ci.draw_line(e - Vector2(r, r), e + Vector2(r, r), ink, lw * 1.8, true)
		ci.draw_line(e - Vector2(-r, r), e + Vector2(-r, r), ink, lw * 1.8, true)

# A smooth curve through the points (Catmull-Rom), `per` steps between each pair; closed joins the end to the start.
static func smooth(pts: Array, per: int, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	var last := n if closed else n - 1
	for i in last:
		var p0: Vector2 = pts[(i - 1 + n) % n] if closed else pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[(i + 1) % n]
		var p3: Vector2 = pts[(i + 2) % n] if closed else pts[mini(i + 2, n - 1)]
		for k in per:
			var t := float(k) / float(per)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	if not closed:
		out.append(pts[n - 1])
	return out

# A filled shape with a line round it.
static func shape(ci: CanvasItem, pts: PackedVector2Array, fill: Color, line: Color, lw: float) -> void:
	ci.draw_colored_polygon(pts, fill)
	var edge := pts.duplicate()
	edge.append(pts[0])
	ci.draw_polyline(edge, line, lw, true)

# A filled tube along a path, `r0` thick at the start to `r1` at the end, with a line down each side.
static func tube(ci: CanvasItem, path: PackedVector2Array, r0: float, r1: float, fill: Color, line: Color, lw: float) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := path.size()
	for i in n:
		var dir := (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		var r := lerpf(r0, r1, float(i) / float(maxi(n - 1, 1)))
		left.append(path[i] + dir.orthogonal() * r)
		right.append(path[i] - dir.orthogonal() * r)
	var poly := left.duplicate()
	for i in range(n - 1, -1, -1):
		poly.append(right[i])
	ci.draw_colored_polygon(poly, fill)
	ci.draw_polyline(left, line, lw, true)
	ci.draw_polyline(right, line, lw, true)

static func disc(ci: CanvasItem, c: Vector2, r: float, fill: Color, line: Color, lw: float) -> void:
	ci.draw_circle(c, r, fill)
	ci.draw_arc(c, r, 0.0, TAU, 24, line, lw, true)

# Nkyimkyim as the stamped sign is drawn: one thick band winding down in a tight serpentine, five runs across joined
# alternately at the left and right ends, and the last run ending in four legs, like a comb. Measured from the sign
# on a 116 x 150 grid. `s` is half its height; `at` its middle. Drawn with a dark rim so it reads over any picture.
const NKYIMKYIM := [   # [x, y, width, height] on the 116 x 150 grid
	[0, 0, 116, 18], [0, 18, 16, 8],        # run 1, joined down on the left
	[0, 26, 116, 16], [100, 42, 16, 8],     # run 2, joined down on the right
	[0, 50, 116, 18], [0, 68, 16, 8],       # run 3, left
	[0, 76, 116, 16], [100, 92, 16, 8],     # run 4, right
	[0, 100, 116, 18],                      # run 5
	[0, 118, 16, 32], [33, 118, 17, 32], [66, 118, 17, 32], [100, 118, 16, 32],   # the four legs
]
static func nkyimkyim(ci: CanvasItem, at: Vector2, s: float, ink: Color) -> void:
	var k := s * 2.0 / 150.0
	var origin := at - Vector2(58.0, 75.0) * k
	var rim := maxf(1.5, s * 0.06)
	for pass_i in 2:
		for r: Array in NKYIMKYIM:
			var rect := Rect2(origin + Vector2(r[0], r[1]) * k, Vector2(r[2], r[3]) * k)
			if pass_i == 0:
				ci.draw_rect(rect.grow(rim), Color(0, 0, 0, ink.a * 0.55))
			else:
				ci.draw_rect(rect, ink)
