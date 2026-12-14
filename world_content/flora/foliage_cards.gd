class_name FoliageCards
extends RefCounted

# Fluffy tree crowns, made the way most stylised games do it. A crown is not a pile of loose plates. It is
# a lot of cards that always turn to face the camera, each painted with a cluster of little leaves and cut
# out around the leaf edges. Because a card is flat and faces you, it reads as a soft puff of leaves.
# The lighting on each card points away from the middle of the crown, so the whole crown shades like one
# round, soft mass: light on top and outside, dark inside and underneath.
#
# The leaf picture is drawn once, in code, when the first tree is made. There is no image file to import.

const SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled;
#include "res://visuals/region_tint.gdshaderinc"
#include "res://visuals/appear.gdshaderinc"

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.25;         // how far the crown moves in the wind
uniform float sway_height = 30.0;  // the height at which it moves the full amount
uniform float fade_near = 0.0;     // distance fade by dither (0 = off; trees use visibility range instead)
uniform float fade_far = 0.0;
uniform float flat_leaf = 0.0;     // 0..1: how far each leaf's own light and dark is pulled toward grey (calms noisy bushes)
uniform float upright = 0.0;       // 1 = turn only around the vertical axis, so hanging strands always hang straight down
uniform float can_turn = 1.0;      // 0 for evergreens: their needles never turn in autumn (region_tint.gdshaderinc)
varying vec2 pxz;
varying float dist;
varying float solid;               // 1 for stems and berries that share the mesh: no leaf cut-out, no billboard

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	// Gentle wind: the whole puff drifts, a little more for the higher ones.
	float gust = sin(TIME * 1.1 + VERTEX.x * 0.31 + VERTEX.z * 0.23) + 0.5 * sin(TIME * 2.3 + VERTEX.z * 0.5);
	VERTEX += vec3(gust, 0.0, gust * 0.6) * sway * clamp(VERTEX.y / sway_height, 0.0, 1.0);
	solid = UV2.y;
	pxz = MODEL_MATRIX[3].xz;
	dist = length(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz);
	// Turn the card to face the camera: push each corner out sideways and up in view space.
	vec2 off = (UV - vec2(0.5)) * UV2.x;
	if (upright > 0.5 && solid < 0.5) {
		// Face the camera sideways only. The card keeps its own up and down however the camera is tilted, so a
		// willow strand never leans over when you walk on a wall or tilt your view.
		vec3 cam = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
		vec3 to_cam = cam - VERTEX;
		to_cam.y = 0.0;
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam + vec3(0.0001, 0.0, 0.0)));
		VERTEX += right * off.x + vec3(0.0, -off.y, 0.0);
	} else {
		VERTEX += (inverse(MODELVIEW_MATRIX) * vec4(off, 0.0, 0.0)).xyz;
	}
}

void fragment() {
	appear_dither(FRAGCOORD.xy);
	if (fade_far > 0.0 && hash21(FRAGCOORD.xy) > 1.0 - smoothstep(fade_near, fade_far, dist)) {
		discard;
	}
	vec3 leaf = vec3(1.0);
	if (solid < 0.5) {
		vec4 t = texture(leaf_tex, UV);
		if (t.a < 0.5) {
			discard;
		}
		leaf = mix(t.rgb, vec3(0.78), flat_leaf);
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;   // undo the automatic back-face flip: both sides shade the same
		}
	}
	ALBEDO = solid < 0.5 ? rt_leaf(COLOR.rgb * leaf, pxz, pxz, can_turn) : COLOR.rgb * leaf;   // regional colour on the leaves
	ROUGHNESS = 0.92;
	BACKLIGHT = ALBEDO * 0.35;   // sunlight shines through leaves
}
"""

static var tex: ImageTexture
static var mat: ShaderMaterial

# Many little pointed leaves painted over each other, each a slightly different grey. The grey multiplies
# the card's colour, so leaves differ in brightness and the cluster has depth. Outside the leaves it is clear.
static func leaf_texture() -> ImageTexture:
	if tex != null:
		return tex
	var size := 128
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in 46:
		# Leaves sit inside a round puff, a little more of them toward the middle.
		var ang := rng.randf() * TAU
		var rad := sqrt(rng.randf()) * 0.4 * float(size)
		var cx := float(size) * 0.5 + cos(ang) * rad
		var cy := float(size) * 0.5 + sin(ang) * rad
		var rot := rng.randf() * TAU
		var half_len := rng.randf_range(9.0, 14.0)
		var half_w := half_len * rng.randf_range(0.38, 0.55)
		# Leaves toward the top of the card are lighter; the odd one is much darker.
		var top := 1.0 - (cy / float(size))
		var shade := clampf(0.62 + 0.4 * top + rng.randf_range(-0.12, 0.12), 0.35, 1.0)
		var c := Color(shade, shade, shade, 1.0)
		var ca := cos(rot)
		var sa := sin(rot)
		var reach := int(half_len) + 2
		for py in range(int(cy) - reach, int(cy) + reach + 1):
			for px in range(int(cx) - reach, int(cx) + reach + 1):
				if px < 0 or py < 0 or px >= size or py >= size:
					continue
				var dx := float(px) - cx
				var dy := float(py) - cy
				var u := (dx * ca + dy * sa) / half_len     # along the leaf, -1 to 1
				var v := (-dx * sa + dy * ca) / half_w      # across the leaf
				if absf(u) > 1.0:
					continue
				var width := 1.0 - u * u                    # a pointed lens: narrow at both ends
				if absf(v) <= width:
					# A darker midrib down the middle.
					var mid := 1.0 if absf(v) > 0.12 * width else 0.8
					img.set_pixel(px, py, Color(c.r * mid, c.g * mid, c.b * mid, 1.0))
	img.generate_mipmaps()
	tex = ImageTexture.create_from_image(img)
	return tex

# The same idea for conifers: a puff of fine needles, drawn as lots of thin spikes fanning out from a dense
# middle. Cards with this picture sit along drooping spruce branches and at the ends of pine branches.
static var needle_tex: ImageTexture
static var conifer_mat: ShaderMaterial

static func needle_texture() -> ImageTexture:
	if needle_tex != null:
		return needle_tex
	var size := 128
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var mid := Vector2(size * 0.5, size * 0.5)
	# A dense middle, so the puff is never see-through.
	for py in size:
		for px in size:
			var d := Vector2(px, py).distance_to(mid)
			if d < 15.0:
				var b := 0.5 + 0.1 * rng.randf()
				img.set_pixel(px, py, Color(b, b, b, 1.0))
	# Needles fanning outward, longer ones reaching nearly to the edge.
	for i in 130:
		var ang := rng.randf() * TAU
		var start := mid + Vector2(cos(ang), sin(ang)) * rng.randf_range(0.0, 12.0)
		var length := rng.randf_range(18.0, 50.0)
		var dir := Vector2(cos(ang + rng.randf_range(-0.25, 0.25)), sin(ang + rng.randf_range(-0.25, 0.25)))
		var shade := clampf(rng.randf_range(0.6, 1.0) * (0.75 + 0.35 * (1.0 - start.y / float(size))), 0.4, 1.0)
		var s := 0.0
		while s < length:
			var p := start + dir * s
			var w := 2.2 * (1.0 - s / length * 0.75)
			for oy in range(-2, 3):
				for ox in range(-2, 3):
					if float(ox * ox + oy * oy) <= w * w:
						var qx := int(p.x) + ox
						var qy := int(p.y) + oy
						if qx >= 0 and qy >= 0 and qx < size and qy < size:
							img.set_pixel(qx, qy, Color(shade, shade, shade, 1.0))
			s += 0.7
	img.generate_mipmaps()
	needle_tex = ImageTexture.create_from_image(img)
	return needle_tex

# Willow: a card is a short run of long, thin, hanging strands, each a fine stem with narrow leaves slanting
# down along it. Cards stack down the crown so the strands read as one long weeping curtain.
static var willow_tex: ImageTexture
static var willow_mat: ShaderMaterial

static func willow_texture() -> ImageTexture:
	if willow_tex != null:
		return willow_tex
	# 256 pixels with soft edges: the old 128 pixel picture was blown up so far that single pixels showed
	# as big stepped stripes.
	var size := 256
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 313
	for i in 16:
		var x := rng.randf_range(12.0, float(size) - 12.0)
		var y0 := rng.randf_range(0.0, 28.0)
		var y1 := float(size) - rng.randf_range(0.0, 52.0)
		var sway := rng.randf_range(-0.05, 0.05)
		var shade := rng.randf_range(0.7, 1.0)
		var y := y0
		var step_i := 0
		while y < y1:
			var sx := x + sway * (y - y0) + 1.5 * sin(y * 0.05 + x)   # a slight wander, so strands are not ruler straight
			plot(img, sx, y, 1.1, shade * 0.6)
			# A pair of narrow leaves every few pixels, slanting down and out.
			if step_i % 8 == 0:
				for side: float in [-1.0, 1.0]:
					var ll := rng.randf_range(12.0, 20.0)
					var t := 0.0
					while t < ll:
						var lw := 2.4 * sin(PI * t / ll) + 0.5
						var s2: float = shade * (0.85 + 0.15 * (y / float(size)))
						plot(img, sx + side * t * 0.5, y + t * 0.85, lw, s2)
						t += 0.5
			y += 1.0
			step_i += 1
	img.generate_mipmaps()
	willow_tex = ImageTexture.create_from_image(img)
	return willow_tex

# Paints a soft round dot: full colour in the middle, fading out at the edge. Keeps whichever is more solid.
static func plot(img: Image, px: float, py: float, radius: float, v: float) -> void:
	var r := int(ceil(radius)) + 1
	for oy in range(-r, r + 1):
		for ox in range(-r, r + 1):
			var qx := int(px) + ox
			var qy := int(py) + oy
			if qx < 0 or qy < 0 or qx >= img.get_width() or qy >= img.get_height():
				continue
			var d := Vector2(float(qx) + 0.5 - px, float(qy) + 0.5 - py).length()
			var a := clampf(radius + 0.5 - d, 0.0, 1.0)
			if a <= 0.0:
				continue
			var old := img.get_pixel(qx, qy)
			if a >= old.a:
				img.set_pixel(qx, qy, Color(v, v, v, a))

static func willow_material() -> ShaderMaterial:
	if willow_mat == null:
		willow_mat = ShaderMaterial.new()
		willow_mat.shader = material().shader
		willow_mat.set_shader_parameter("leaf_tex", willow_texture())
		willow_mat.set_shader_parameter("sway", 0.5)
		willow_mat.set_shader_parameter("upright", 1.0)
	return willow_mat

static func conifer_material() -> ShaderMaterial:
	if conifer_mat == null:
		conifer_mat = ShaderMaterial.new()
		conifer_mat.shader = material().shader
		conifer_mat.set_shader_parameter("leaf_tex", needle_texture())
		conifer_mat.set_shader_parameter("sway", 0.3)
		conifer_mat.set_shader_parameter("can_turn", 0.0)
	return conifer_mat

# The material for bushes: the same cards, a smaller sway, and a fade with distance like the grass has.
static func bush_material(fade_near: float, fade_far: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = material().shader
	m.set_shader_parameter("leaf_tex", leaf_texture())
	m.set_shader_parameter("sway", 0.1)
	m.set_shader_parameter("sway_height", 2.2)
	m.set_shader_parameter("flat_leaf", 0.5)
	m.set_shader_parameter("fade_near", fade_near)
	m.set_shader_parameter("fade_far", fade_far)
	return m

static func material() -> ShaderMaterial:
	if mat == null:
		var shader := Shader.new()
		shader.code = SHADER_CODE
		mat = ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("leaf_tex", leaf_texture())
	return mat
