class_name Cold
extends Node

# The tundra's cold. Out in the open tundra your warmth drains away, faster at night and much faster in a
# blizzard. Run out and you freeze: you slow down and lose health until you warm up again.
# Ways to warm up:
#   - a lit campfire (crafted, campfire.gd): stand within WARM_FIRE_R of it;
#   - underground: dig in, the soil keeps the cold out;
#   - a rock in the sun: by day, standing on a boulder warms you a little;
#   - leaving the tundra.
# The HUD shows it as a frost-blue arc above the crosshair (vital_arcs.gd), and frost creeps in round the
# edges of the screen as you get cold.

const WARMTH_MAX := 100.0
const DRAIN := 100.0 / 210.0    # per second in the open tundra by day: about three and a half minutes from warm to frozen
const NIGHT_MULT := 1.6
const BLIZZARD_MULT := 3.0
const WARM_FIRE := 18.0         # per second by a campfire
const WARM_FIRE_R := 9.0
const WARM_GROUND := 7.0        # per second underground
const WARM_ROCK := 4.0          # per second on a sunlit rock
const WARM_AWAY := 12.0         # per second outside the tundra
const FREEZE_DAMAGE_EVERY := 3.0
const FREEZE_SLOW := 0.7

var m: Main
var warmth := WARMTH_MAX
var freeze_clock := 0.0
var told_cold := false
var told_frozen := false
var frost: ColorRect
var frost_amt := 0.0

const FROST_SHADER := """
shader_type canvas_item;
uniform float amount = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		v += a * noise(p);
		p = p * 2.07 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	uv.x *= 1.6;   // wider than tall, like the screen
	float edge = max(abs(uv.x) / 1.6, abs(uv.y));   // 1 at the screen's edge
	// Feathery fronts of ice growing in from the edges: fine fronds running toward the middle.
	float ang = atan(uv.y, uv.x);
	float fronds = fbm(vec2(ang * 9.0, edge * 5.0)) * 0.6 + fbm(UV * 7.0) * 0.4;
	float reach = 1.0 - amount * 0.5;   // how far in the frost has crept
	float f = smoothstep(reach - 0.12, reach + 0.08, edge + (fronds - 0.5) * 0.35);
	// Fine feather lines inside the frost.
	float feather = smoothstep(0.55, 0.75, fbm(vec2(ang * 40.0, edge * 22.0)));
	vec3 col = mix(vec3(0.8, 0.88, 0.96), vec3(0.97, 0.99, 1.0), feather);
	COLOR = vec4(col, f * (0.45 + 0.35 * feather) * min(amount * 1.6, 1.0));
}
"""

func setup(main: Main) -> void:
	m = main
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	frost = ColorRect.new()
	frost.set_anchors_preset(Control.PRESET_FULL_RECT)
	frost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FROST_SHADER
	mat.shader = sh
	frost.material = mat
	frost.visible = false
	layer.add_child(frost)

func share() -> float:
	return warmth / WARMTH_MAX

func in_cold() -> bool:
	return m.atmos.current_biome == Main.TUNDRA

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	var change := 0.0
	var open: float = m.atmos.openness
	if in_cold() and open > 0.35:
		var mult := 1.0
		if m.atmos.night_creatures:
			mult *= NIGHT_MULT
		if m.weather != null:
			mult *= lerpf(1.0, BLIZZARD_MULT, m.weather.blizzard)
		change -= DRAIN * mult * open
	elif in_cold():
		change += WARM_GROUND   # dug in: the ground keeps the cold out
	else:
		change += WARM_AWAY
	if near_fire():
		change = maxf(change, 0.0) + WARM_FIRE
	elif on_sunlit_rock():
		change += WARM_ROCK
	warmth = clampf(warmth + change * delta, 0.0, WARMTH_MAX)
	# Frozen: you slow down and lose health until you warm up.
	if warmth <= 0.0:
		freeze_clock += delta
		if freeze_clock >= FREEZE_DAMAGE_EVERY:
			freeze_clock -= FREEZE_DAMAGE_EVERY
			m.ant.health -= 1.0
			if m.ant.health <= 0.0:
				m.ant.take_damage(0.0)   # lets the usual death and respawn run
				warmth = WARMTH_MAX
		if not told_frozen:
			told_frozen = true
			m.show_message("You are freezing! You are slowing down and losing health. Get to a fire or dig in.")
	else:
		freeze_clock = 0.0
		if warmth > 30.0:
			told_frozen = false
	if in_cold() and warmth < 60.0 and not told_cold:
		told_cold = true
		m.show_message("It is bitterly cold out here. Warm up by a campfire, on sunlit rocks, or dig in underground.")
	# Frost round the edges of the screen as you get cold.
	var want := clampf((0.45 - share()) / 0.45, 0.0, 1.0)
	frost_amt = move_toward(frost_amt, want, delta * 0.6)
	frost.visible = frost_amt > 0.01
	if frost.visible:
		(frost.material as ShaderMaterial).set_shader_parameter("amount", frost_amt)

# Walking speed when frozen (atmosphere.gd multiplies the biome's own by this).
func walk_factor() -> float:
	return FREEZE_SLOW if warmth <= 0.0 else 1.0

func near_fire() -> bool:
	var p := m.ant.global_position
	for c in Registry.of("campfires"):
		if not is_instance_valid(c):
			continue
		var cf := c as Campfire
		if cf != null and cf.lit() and cf.global_position.distance_to(p) < WARM_FIRE_R:
			return true
	return false

# By day, standing on a boulder: dark stone holds the sun's warmth (content.gd add_rock marks them).
func on_sunlit_rock() -> bool:
	if m.atmos.night_creatures or not m.ant.is_on_floor():
		return false
	for i in m.ant.get_slide_collision_count():
		var col := m.ant.get_slide_collision(i).get_collider()
		if col is Node and (col as Node).has_meta("sun_rock"):
			return true
	return false
