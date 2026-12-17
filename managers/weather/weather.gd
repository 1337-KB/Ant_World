class_name Weather
extends Node

# The weather. Out on the surface, every few minutes (travel.gd keeps the clock), the sky turns, and
# what comes depends on the biome you are in:
#
#   Rain          Most places. Drops as big as you fall and hit like rocks (travel.gd, rain_look.gd).
#   Thunderstorm  A heavier rain, now and then, wherever it rains: darker clouds, twice the drops, harder
#                 hits, and lightning. A bolt lights the sky for a moment, thunder follows after a delay
#                 that grows with distance, and where it lands on grass the grass catches fire
#                 (abilities.gd spawn_fire). A bolt that lands right by you hurts badly, so cover counts
#                 for more than ever: a leaf umbrella keeps the drops off but not the lightning, a roof,
#                 a bush or a tunnel keeps off both.
#   Sandstorm     The desert. Sand blows sideways and the air turns tan and thick: you can only see a few
#                 steps. Nothing hurts, but it is easy to get lost (the map and compass still work).
#   Snowfall      The tundra. Flakes drift down, the distance goes white, and walking in it is slower
#                 than the cold alone.
#   Thick mist    The swamp, half the time (rain the other half). A heavy white mist that hangs all day
#                 instead of burning off in the morning.
#
# Under ground or under a roof you see and feel none of it (it follows the open sky, atmosphere.gd), and
# the sounds of it are muffled (ambience.gd). Shift + ' runs through the kinds, for testing.

const SAND_TIME := 55.0       # seconds each kind lasts (rain and storms: travel.gd RAIN_TIME, STORM_TIME)
const SNOW_TIME := 80.0
const BLIZZARD_TIME := 70.0
const BLIZZARD_SLOW := 0.8    # walking into a blizzard, on top of the falling snow's own
const MIST_TIME := 120.0
const EASE_IN := 5.0          # seconds for a sandstorm, snowfall or mist to build...
const EASE_OUT := 8.0         # ...and to pass

const BOLT_GAP_MIN := 9.0     # seconds between lightning bolts, at least...
const BOLT_GAP_MAX := 22.0    # ...and at most (about three in a 45 second storm)
const BOLT_FIRE_CHANCE := 0.2 # most bolts hit wet ground and do not catch: only this share starts a fire
const BOLT_NEAR_SHARE := 0.12 # share of bolts that come down close to you (5 to 10 steps away)
const BOLT_FAR_MIN := 18.0    # the rest land this far away...
const BOLT_FAR_MAX := 75.0    # ...up to this
const BOLT_HURT_R := 4.0      # a bolt this close hurts you, if you are out in the open
const BOLT_DAMAGE := 34.0     # at the very spot; less further out
const BOLT_FIRE_FUEL := 6.0   # how long the fire it starts burns on bare ground (grass feeds it longer)
const SOUND_SPEED := 55.0     # world units a second: thunder from a bolt 55 away arrives a second later
const SNOW_SLOW := 0.75       # walking speed in falling snow, on top of the tundra's own

var m: Main
var kind := ""                # "", "rain", "storm", "sand", "snow", "blizzard" or "mist"
var time_left := 0.0
var dust := 0.0               # 0..1 each, eased: how much of each kind is in the air now
var snow := 0.0
var blizzard := 0.0           # a tundra whiteout: driving snow, the view closed in, and the cold bites (cold.gd)
var mist := 0.0
var storm := 0.0
var flash := 0.0              # 1 the moment a bolt strikes, fading fast
var bolt_timer := 4.0
var bolts: Array = []         # [mesh node, light, age]
var thunders: Array = []      # [seconds until heard, distance]
var forced := -1              # which kind the test key last picked
var strike_at_dist := -1.0    # tests only: put the next bolt this far away, in front of the camera

var sand_fx: GPUParticles3D   # grains streaming past
var sand_puffs: GPUParticles3D  # long ragged sheets of dust rolling by
var snow_fx: GPUParticles3D
var bolt_mat: StandardMaterial3D
var glow_mat: StandardMaterial3D

func setup(main: Main) -> void:
	m = main
	sand_fx = make_particles(2200, 0.8, Vector3(14.0, 5.0, 14.0), soft_dot(), Color(1, 1, 1), 0.03, 0.05)
	var sq := sand_fx.draw_pass_1 as QuadMesh   # grains are drawn as short streaks along their flight
	sq.size = Vector2(0.035, 0.7)
	var smat := ShaderMaterial.new()
	smat.shader = Shader.new()
	smat.shader.code = SAND_SHADER
	sq.material = smat
	var spm := sand_fx.process_material as ParticleProcessMaterial
	spm.particle_flag_align_y = true
	spm.scale_min = 0.7
	spm.scale_max = 1.4
	spm.direction = Vector3(1.0, -0.08, 0.35)
	spm.spread = 6.0
	spm.initial_velocity_min = 22.0
	spm.initial_velocity_max = 34.0
	# Long ragged sheets of dust blowing past (effects.gd wisps). Each is a big see-through sheet the graphics card draws
	# over the whole screen behind it, so there are few of them, a little more solid each, kept off the camera.
	sand_puffs = make_particles(40, 3.2, Vector3(18.0, 3.0, 18.0), soft_dot(), Color(1, 1, 1), 1.0, 1.4)
	var wq := sand_puffs.draw_pass_1 as QuadMesh
	wq.size = Vector2(10.0, 3.2)
	wq.material = Effects.wisp_material(Color(0.7, 0.54, 0.34, 0.65), 10.0 / 3.2, 0.06, 1.5, Vector2(2.5, 6.0))
	var ppm := sand_puffs.process_material as ParticleProcessMaterial
	ppm.direction = Vector3(1.0, 0.02, 0.35)
	ppm.spread = 8.0
	ppm.initial_velocity_min = 12.0
	ppm.initial_velocity_max = 18.0
	snow_fx = make_particles(3400, 8.0, Vector3(15.0, 8.0, 15.0), soft_dot(), Color(1, 1, 1, 0.9), 0.07, 0.17)
	var npm := snow_fx.process_material as ParticleProcessMaterial
	npm.direction = Vector3(0.15, -1.0, 0.05)
	npm.spread = 20.0
	npm.initial_velocity_min = 1.4
	npm.initial_velocity_max = 2.4
	npm.turbulence_enabled = true      # flakes wander as they fall, instead of dropping in straight lines
	npm.turbulence_noise_strength = 1.2
	npm.turbulence_noise_scale = 4.0
	npm.turbulence_influence_min = 0.05
	npm.turbulence_influence_max = 0.15
	bolt_mat = StandardMaterial3D.new()
	bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bolt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bolt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bolt_mat.vertex_color_use_as_albedo = true
	bolt_mat.albedo_color = Color(2.4, 2.5, 3.0)
	glow_mat = bolt_mat.duplicate()
	glow_mat.albedo_color = Color(0.5, 0.6, 1.0, 0.35)

# A grain of blown sand as a streak lying along its flight, turned round that line to face the camera
# (like the rain streaks in rain_look.gd).
const SAND_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
void vertex() {
	vec3 along = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(along, to_cam));
	vec3 wp = MODEL_MATRIX[3].xyz + side * VERTEX.x * length(MODEL_MATRIX[0].xyz) + along * VERTEX.y * length(MODEL_MATRIX[1].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	float a = smoothstep(0.0, 0.4, UV.y) * (1.0 - smoothstep(0.6, 1.0, UV.y));
	a *= 1.0 - abs(UV.x * 2.0 - 1.0);
	float d = -VERTEX.z;
	a *= smoothstep(0.5, 2.5, d) * (1.0 - smoothstep(12.0, 22.0, d));
	ALBEDO = vec3(0.72, 0.57, 0.38);
	ALPHA = a * 0.75 * COLOR.a;   // (fewer grains than before, each a little stronger)
}
"""

# A round soft spot, the picture each grain, puff and flake is drawn with.
func soft_dot() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t

func make_particles(amount: int, life: float, box: Vector3, tex: Texture2D, col: Color, s_min: float, s_max: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.top_level = true
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(-box * 2.0, box * 4.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.gravity = Vector3.ZERO
	pm.scale_min = 1.0
	pm.scale_max = s_max / s_min
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(s_min, s_min)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = tex
	mat.albedo_color = col
	mat.disable_receive_shadows = true
	q.material = mat
	p.draw_pass_1 = q
	m.add_child(p)
	return p

# ---------- Starting and ending ----------

# Called by travel.gd when the time comes for weather: picks a kind for the biome you are in.
# Each biome has its own climate: how likely a turn of the weather is (travel.gd asks every couple of
# minutes you spend outside), and what kind it brings. The forest and the swamp are wet; the plains
# get the odd shower and summer thunderstorms; the savanna is dry with rare storms; the desert hardly
# ever rains but has sandstorms; the tundra gets snow; the highlands get rain, mist and the odd flurry.
# Over 10 minutes (half a day) that is about four showers in the forest and one or two on the plains.
const CLIMATE := {
	# biome: [chance a turn brings weather, {kind: weight}]
	Main.FOREST: [0.7, {"rain": 0.65, "storm": 0.35}],                 # forest
	Main.DESERT: [0.25, {"sand": 0.9, "storm": 0.1}],                  # desert dunes
	Main.HIGHLANDS: [0.35, {"rain": 0.55, "mist": 0.25, "snow": 0.2}],    # rocky highlands
	Main.TUNDRA: [0.45, {"snow": 0.65, "blizzard": 0.35}],             # frozen tundra
	Main.SWAMP: [0.7, {"mist": 0.5, "rain": 0.3, "storm": 0.2}],      # swamp
	Main.SAVANNA: [0.2, {"storm": 0.65, "rain": 0.35}],                 # savanna
	Main.PLAINS: [0.3, {"rain": 0.6, "storm": 0.4}],                   # plains
}

# Rolls for a change in the weather where you are. Returns true if some weather started.
func start_event() -> bool:
	var at := m.ant.global_position
	var b := m.terrain.biome_at(at.x, at.z)
	var cl: Array = CLIMATE.get(b, [0.4, {"rain": 0.7, "storm": 0.3}])
	if randf() > float(cl[0]):
		return false   # a clear spell
	var kinds: Dictionary = cl[1]
	var total := 0.0
	for k in kinds:
		total += float(kinds[k])
	var roll := randf() * total
	for k in kinds:
		roll -= float(kinds[k])
		if roll <= 0.0:
			start(String(k))
			return true
	start(String(kinds.keys()[0]))
	return true

func start(k: String) -> void:
	kind = k
	match k:
		"rain", "storm":
			m.travel.start_rain(k == "storm")
			time_left = m.travel.rain_time
			bolt_timer = randf_range(4.0, 7.0)
		"sand":
			time_left = SAND_TIME
			m.show_message("A sandstorm! The air is full of sand and you can barely see. Keep your bearings with the compass.")
		"snow":
			time_left = SNOW_TIME
			m.show_message("Snow is falling. It is slow going until it stops.")
		"blizzard":
			time_left = BLIZZARD_TIME
			m.show_message("A blizzard is coming! You will barely see and the cold will bite hard. Dig in or get to a fire.")
		"mist":
			time_left = MIST_TIME
			m.show_message("A thick mist settles in. Keep your bearings with the compass.")

# True while some weather is on, so no other starts on top of it.
func busy() -> bool:
	return kind != ""

# Shift + ': storm, sandstorm, snow, mist, then clear, then round again. Works anywhere, for testing.
func force_next() -> void:
	var order := ["storm", "sand", "snow", "blizzard", "mist", ""]
	forced = (forced + 1) % order.size()
	stop()
	if order[forced] == "":
		m.show_message("Weather test: clear skies.")
	else:
		start(order[forced])

func stop() -> void:
	kind = ""
	time_left = 0.0
	m.travel.rain_time = 0.0

# ---------- Each frame ----------

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	if kind != "":
		if kind == "rain" or kind == "storm":
			if m.travel.rain_time <= 0.0:
				kind = ""
		else:
			time_left -= delta
			if time_left <= 0.0:
				kind = ""
	dust = ease_to(dust, kind == "sand", delta)
	snow = ease_to(snow, kind == "snow", delta)
	blizzard = ease_to(blizzard, kind == "blizzard", delta)
	mist = ease_to(mist, kind == "mist", delta)
	storm = ease_to(storm, kind == "storm", delta)
	flash = move_toward(flash, 0.0, delta * 5.0)
	var open: float = minf(m.atmos.openness, m.atmos.rain_open)
	var cam := m.ant.camera.global_position
	show_fx(sand_fx, dust * open, cam)
	show_fx(sand_puffs, dust * open, cam)
	show_fx(snow_fx, maxf(snow, blizzard) * open, cam + Vector3(0, 6.0, 0))
	# In a blizzard the snow drives sideways and fast instead of drifting down.
	var npm := snow_fx.process_material as ParticleProcessMaterial
	npm.direction = Vector3(0.15, -1.0, 0.05).lerp(Vector3(1.8, -0.45, 0.5), blizzard)
	snow_fx.speed_scale = lerpf(1.0, 3.2, blizzard)
	m.atmos.dust = dust
	m.atmos.snow_fall = maxf(snow, blizzard)
	m.atmos.blizzard = blizzard
	m.atmos.thick_mist = mist
	m.atmos.storm = storm
	m.atmos.flash = flash
	Fire.raining = kind == "rain" or kind == "storm"   # rain damps fires down (fire.gd)
	if kind == "storm" and storm > 0.6:
		bolt_timer -= delta
		if bolt_timer <= 0.0:
			bolt_timer = randf_range(BOLT_GAP_MIN, BOLT_GAP_MAX)
			strike()
	update_bolts(delta)
	for i in range(thunders.size() - 1, -1, -1):
		thunders[i][0] -= delta
		if thunders[i][0] <= 0.0:
			if m.ambience != null:
				m.ambience.thunder(float(thunders[i][1]))
			thunders.remove_at(i)

func ease_to(v: float, on: bool, delta: float) -> float:
	return move_toward(v, 1.0 if on else 0.0, delta / (EASE_IN if on else EASE_OUT))

func show_fx(p: GPUParticles3D, amount: float, at: Vector3) -> void:
	p.emitting = amount > 0.01
	p.amount_ratio = clampf(amount, 0.0, 1.0)
	p.global_position = at

# Walking speed in the weather (atmosphere.gd multiplies the biome's own by this).
func walk_factor() -> float:
	return lerpf(1.0, SNOW_SLOW, maxf(snow, blizzard) * m.atmos.openness) * lerpf(1.0, BLIZZARD_SLOW, blizzard * m.atmos.openness)

# ---------- Lightning ----------

func strike() -> void:
	var c := m.ant.global_position
	var near := randf() < BOLT_NEAR_SHARE
	var a := randf() * TAU
	var r := randf_range(5.0, 10.0) if near else randf_range(BOLT_FAR_MIN, BOLT_FAR_MAX)
	if strike_at_dist > 0.0:
		var fwd := -m.ant.camera.global_transform.basis.z
		a = atan2(fwd.z, fwd.x)
		r = strike_at_dist
		strike_at_dist = -1.0
	var top := Vector3(c.x + cos(a) * r, c.y + 60.0, c.z + sin(a) * r)
	var hit = m.travel.rain_look.land_from(top, 160.0)   # the ground, or a roof or log in the way
	if hit == null:
		return
	hit = m.travel.rain_look.surface_or(hit)
	var at: Vector3 = hit
	var dist := at.distance_to(c)
	draw_bolt(at)
	flash = maxf(flash, lerpf(1.0, 0.45, clampf(dist / BOLT_FAR_MAX, 0.0, 1.0)))
	thunders.append([dist / SOUND_SPEED, dist])
	if randf() < BOLT_FIRE_CHANCE:
		m.abilities.spawn_fire(at + Vector3(0, 0.15, 0), BOLT_FIRE_FUEL)   # does nothing on water
	if dist < BOLT_HURT_R and exposed():
		m.ant.take_damage(BOLT_DAMAGE * (1.0 - 0.6 * dist / BOLT_HURT_R))
		m.ant.knock_up(6.0)
		m.show_message("Lightning struck right by you! Get under cover.")
	for cr in Registry.of("creatures"):
		if is_instance_valid(cr) and (cr as Node3D).global_position.distance_to(at) < BOLT_HURT_R:
			(cr as Creature).take_damage(BOLT_DAMAGE)

# Out where lightning can reach you. Unlike the drops, an umbrella does not help: it is a leaf on a stalk.
func exposed() -> bool:
	return not m.ant.hidden and m.atmos.openness > 0.55 and m.atmos.rain_open > 0.55

# A jagged bolt from the clouds down to `at`, with a couple of forks, and a flash of light where it lands.
func draw_bolt(at: Vector3) -> void:
	var cam := m.ant.camera.global_position
	var sky := at + Vector3(randf_range(-12.0, 12.0), randf_range(70.0, 90.0), randf_range(-12.0, 12.0))
	var main_line := jagged(sky, at, 22, 3.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ribbon(st, main_line, 0.32, cam, Color(1, 1, 1))
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	ribbon(glow, main_line, 2.2, cam, Color(1, 1, 1))
	for f in randi_range(1, 3):   # forks: off the upper half of the bolt, short and thinner
		var from: Vector3 = main_line[randi_range(3, main_line.size() / 2)]
		var to := from + Vector3(randf_range(-14.0, 14.0), randf_range(-22.0, -10.0), randf_range(-14.0, 14.0))
		var fork := jagged(from, to, 8, 2.0)
		ribbon(st, fork, 0.16, cam, Color(0.8, 0.85, 1.0))
		ribbon(glow, fork, 1.0, cam, Color(0.8, 0.85, 1.0))
	var node := Node3D.new()
	var core := MeshInstance3D.new()
	core.mesh = st.commit()
	core.material_override = bolt_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo := MeshInstance3D.new()
	halo.mesh = glow.commit()
	halo.material_override = glow_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(halo)
	node.add_child(core)
	m.add_child(node)
	var light := OmniLight3D.new()
	light.light_color = Color(0.8, 0.85, 1.0)
	light.light_energy = 14.0
	light.omni_range = 40.0
	light.shadow_enabled = false
	m.add_child(light)
	light.global_position = at + Vector3(0, 4.0, 0)
	bolts.append([node, light, 0.0])

# Points from a to b, knocked sideways at random so the line zigzags.
func jagged(a: Vector3, b: Vector3, steps: int, wander: float) -> Array:
	var pts := [a]
	var side := Vector3.ZERO
	for i in range(1, steps):
		var t := float(i) / steps
		side = (side + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * wander) * 0.65
		pts.append(a.lerp(b, t) + side + Vector3(0, randf_range(-1.0, 1.0), 0))
	pts.append(b)
	return pts

# A flat strip along the points, turned to face the camera.
func ribbon(st: SurfaceTool, pts: Array, width: float, cam: Vector3, col: Color) -> void:
	for i in pts.size() - 1:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var along := (p1 - p0).normalized()
		var side := along.cross((cam - p0).normalized()).normalized() * width * 0.5
		var w1 := side * (0.6 if i == pts.size() - 2 else 1.0)
		for v in [p0 - side, p0 + side, p1 + w1, p0 - side, p1 + w1, p1 - w1]:
			st.set_color(col)
			st.add_vertex(v)

# A bolt is there for about a third of a second and flickers: on, a blink off, on again, gone.
func update_bolts(delta: float) -> void:
	for i in range(bolts.size() - 1, -1, -1):
		var b: Array = bolts[i]
		b[2] = float(b[2]) + delta
		var age: float = b[2]
		var on := age < 0.07 or (age > 0.11 and age < 0.26)
		(b[0] as Node3D).visible = on
		(b[1] as OmniLight3D).light_energy = 14.0 * (1.0 - clampf(age / 0.35, 0.0, 1.0)) * (1.0 if on else 0.3)
		if age > 0.35:
			(b[0] as Node3D).queue_free()
			(b[1] as Node3D).queue_free()
			bolts.remove_at(i)
