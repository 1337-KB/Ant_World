class_name DeathScreen
extends CanvasLayer

# What you see after you die while the land at your spawn is made ready (main.gd _on_respawned): the world goes
# soft and dark behind a blur, and the Nkyimkyim sign blinks in the top left corner until it is all built.
# Nkyimkyim, the Adinkra sign of twisting paths: toughness, and coming through hardship changed but whole.
#
#   finish()   clears the blur and frees itself

const BLUR_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;   // 0 clear, 1 fully blurred and darkened
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 6.0 * amount;
	float lod = 4.5 * amount;
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb * 0.4;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, 0.0), lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV - vec2(px.x, 0.0), lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV + vec2(0.0, px.y), lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV - vec2(0.0, px.y), lod).rgb * 0.15;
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

func finish() -> void:
	wants_close = true

func _process(delta: float) -> void:
	time += delta
	if wants_close and time >= MIN_TIME:
		closing = true
	if closing:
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
