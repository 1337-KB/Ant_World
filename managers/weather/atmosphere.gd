class_name Atmosphere
extends RefCounted

# Everything about the sky and light: the sun and moon, the day and night cycle, fog and morning
# mist, your headlamp, how buried you are (openness), and the biome you are standing in (which
# tints the haze and changes how fast you walk). main.gd calls setup_environment() and
# setup_headlamp() once, then update_cover(), update_daynight() and update_biome() every frame.

var m: Main

var sky_mat: ProceduralSkyMaterial
var env: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var day_time := 0.08       # 0 = sunrise, 0.25 = noon, 0.5 = sunset, 0.75 = midnight
var day_count := 1
var night_creatures := false   # true while night creatures (fireflies) are out
var current_biome := 0
var biome_tint := Color(1, 1, 1)         # colours the haze and sunlight, blended smoothly between biomes
var biome_tint_target := Color(1, 1, 1)
var biome_timer := 0.0

func setup(main: Main) -> void:
	m = main

const MIN_DARK := 0.015        # how much sky light is left in total darkness (0 = pitch black)
const HEADLAMP_ENERGY := 0.5   # your own glow, so you can see a little when it is dark. 0 removes it.

var openness := 1.0            # 1 = open sky above you, 0 = buried
var openness_target := 1.0
var rain_open := 1.0           # 1 = nothing over you that keeps rain off (ground, a roof, a log), 0 = under cover
var rain_open_target := 1.0
var cover_timer := 0.0
var enclosed_mound := false
var headlamp: OmniLight3D

func setup_headlamp() -> void:
	headlamp = OmniLight3D.new()
	headlamp.light_color = Color(1.0, 0.85, 0.6)
	headlamp.omni_range = 18.0
	headlamp.omni_attenuation = 1.4
	headlamp.shadow_enabled = true
	headlamp.shadow_bias = 0.08          # stops the dark flecks that shadows can leave on nearby walls
	headlamp.shadow_normal_bias = 2.0
	headlamp.light_energy = 0.0
	headlamp.visible = false
	m.ant.camera.add_child(headlamp)
	headlamp.position = Vector3(0, 0.3, -0.6)

# A roof, a log or anything else solid (not just the ground) in that direction. Only the rain uses this
# (rain_open): the ground check alone did not see a cabin roof, so it rained inside. Light still goes by
# the ground only, so standing near a tree does not darken the day.
func solid_above(from: Vector3, dir: Vector3, length: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * length)
	q.collision_mask = 1
	q.exclude = [m.ant.get_rid()]
	return not m.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# Checks how much solid ground is over your head: one ray straight up and four slanted ones.
func update_cover(delta: float) -> void:
	cover_timer -= delta
	if cover_timer <= 0.0:
		cover_timer = 0.15
		var o := m.ant.camera.global_position
		var open := 0
		var dirs := [Vector3.UP, Vector3(1, 1.2, 0), Vector3(-1, 1.2, 0), Vector3(0, 1.2, 1), Vector3(0, 1.2, -1)]
		for d in dirs:
			if m.world.raycast(o, d, 45.0, 1.0) == null:
				open += 1
		openness_target = float(open) / float(dirs.size())
		enclosed_mound = open == 0 and in_closed_chamber(o)
		# For the rain, a roof counts too. Checked from the ant (not the camera, which sits behind and above),
		# straight up and nearly straight up.
		var a := m.ant.global_position + Vector3.UP * 0.5
		var roofed := 0
		for d in [Vector3.UP, Vector3(0.25, 1, 0), Vector3(-0.25, 1, 0), Vector3(0, 1, 0.25), Vector3(0, 1, -0.25)]:
			if solid_above(a, d, 45.0) or m.world.raycast(a, d, 45.0, 1.0) != null:
				roofed += 1
		rain_open_target = 1.0 - float(roofed) / 5.0
	openness = move_toward(openness, openness_target, delta * 2.0)
	rain_open = move_toward(rain_open, rain_open_target, delta * 3.0)

# A roof alone is insufficient: looking out of a doorway must retain
# the outdoor view. Recheck the surrounding earth on the cover timer.
func in_closed_chamber(origin: Vector3) -> bool:
	if m.mound_raid == null or m.mound_raid.col.is_empty():
		return false
	var colony := m.mound_raid.col
	if origin.distance_to(colony["entrance_out"]) < 16.0 or not MoundNav.inside(colony, origin):
		return false
	for i in 8:
		var angle := TAU * i / 8.0
		if m.world.raycast(origin, Vector3(cos(angle), 0.0, sin(angle)), 24.0, 1.0) == null:
			return false
	return true


# Moves the sun, recolors the sky, and sends fireflies out at dusk.
# Morning mist: thick at dawn, thin by midday, a little at dusk. Swamps and forests get the most.
# With VOLUMETRIC_MIST on, the mist also catches the low sun and shows light shafts between trees.
const VOLUMETRIC_MIST := true
const MIST_BY_BIOME := [0.8, 0.1, 0.7, 0.5, 1.0, 0.35, 0.6]   # forest, desert, highlands, tundra, swamp, savanna, plains
var mist_now := 0.0
var wet := 0.0         # 0 to 1: how far a rain shower's clouds have rolled in (set by rain_look.gd)
var snow_blue := 0.0   # 0 to 1: how much the sky light is tinted blue over snow (tundra)
var dust := 0.0        # 0 to 1 each, set by weather.gd: a sandstorm,
var snow_fall := 0.0   # falling snow,
var blizzard := 0.0    # a blizzard (weather.gd): the view closes right in, a white-out,
var thick_mist := 0.0  # a swamp mist that hangs all day,
var storm := 0.0       # thunderstorm clouds (darker than rain),
var flash := 0.0       # and a lightning flash

const MOON_ENERGY := 0.28   # how bright the moon is. Raise for brighter nights.
var high_view := 0.0       # 0 on the ground, 1 well above it: the haze is pushed back (update_mist)

func update_mist(delta: float, h: float, phase: float) -> void:
	var low_sun := 1.0 - smoothstep(0.0, 0.4, absf(h))
	var morning := lerpf(0.3, 1.0, smoothstep(-0.5, 0.5, cos(phase)))
	var target := low_sun * morning * float(MIST_BY_BIOME[clampi(current_biome, 0, 6)]) * openness
	target = maxf(target, Woodlands.light_here.a * 0.6 * openness)   # some woods are misty all day (woodlands.gd)
	target = maxf(target, thick_mist * openness)   # a swamp mist (weather.gd) hangs all day
	target = maxf(target, gloom * 0.55)   # and the swamp's gloom keeps a low mist all day (apply_gloom)
	mist_now = lerpf(mist_now, target, minf(1.0, delta * 0.5))
	# High up (a hilltop, a treetop, a glide) the haze thins and the view opens out, up to half again as far.
	var above := m.ant.global_position.y - m.terrain.ground_height(m.ant.global_position.x, m.ant.global_position.z)
	m.material.set_shader_parameter("underground_soil", smoothstep(1.0, 3.0, -above))
	high_view = lerpf(high_view, smoothstep(6.0, 45.0, above), minf(1.0, delta * 0.7))
	var full_at: float = m.content.FOG_FULL_AT * (1.0 + 0.5 * high_view)
	if "fog_depth_end" in env:
		env.set("fog_depth_end", lerpf(full_at, full_at * lerpf(0.4, 0.15, thick_mist), mist_now))
		# Keep the combat space clear, then separate successive rows of trees.
		# The far limit still follows terrain streaming and altitude.
		var air := openness * (1.0 - 0.7 * high_view)
		env.set("fog_depth_begin", lerpf(m.content.FOG_CLEAR_UNTIL, 11.0, air))
		env.set("fog_depth_curve", lerpf(1.0, 0.62 + 0.13 * mist_now, air))
	var daylight := smoothstep(-0.12, 0.2, h)
	var pearl := Color("b6d4db").lerp(Color("edc4a1"), 1.0 - morning)
	env.fog_light_color = env.fog_light_color.lerp(pearl * lerpf(0.12, 1.0, daylight), mist_now * 0.5)
	if not volumetric_ok() and "volumetric_fog_enabled" in env:
		env.set("volumetric_fog_enabled", false)
	elif VOLUMETRIC_MIST and "volumetric_fog_enabled" in env:
		env.set("volumetric_fog_enabled", mist_now > 0.05)
		env.set("volumetric_fog_density", 0.012 * mist_now * (1.0 + 2.5 * thick_mist))
		env.set("volumetric_fog_albedo", pearl)
		env.set("volumetric_fog_length", 90.0)
		env.set("volumetric_fog_anisotropy", 0.6)

func update_daynight(delta: float) -> void:
	day_time += delta / Main.DAY_LENGTH
	if day_time >= 1.0:
		day_time -= 1.0
		day_count += 1
	var phase := day_time * TAU
	var h := sin(phase)                                  # 1 at noon, -1 at midnight
	var day := smoothstep(-0.12, 0.2, h)                 # 0 = full night, 1 = full day
	var warm := (1.0 - smoothstep(0.0, 0.4, absf(h))) * 0.9   # orange glow near sunrise and sunset

	# The two horizons share a blue hour, but morning opens into cool mist
	# while the setting sun lights the lower sky copper and rose.
	var dusk := smoothstep(-0.5, 0.5, -cos(phase))
	var twilight := warm * smoothstep(-0.32, 0.06, h)
	var top := Color("0c1731").lerp(Color("438ac1"), day)
	top = top.lerp(Color("647da8").lerp(Color("584e88"), dusk), warm * 0.76)
	var horizon := Color("22395c").lerp(Color("c2deda"), day)
	horizon = horizon.lerp(Color("ffcf9c").lerp(Color("ff8659"), dusk), twilight)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = horizon
	sky_mat.ground_horizon_color = horizon
	sky_mat.ground_bottom_color = Color(0.02, 0.03, 0.03).lerp(Color(0.3, 0.35, 0.3), day)
	biome_tint = biome_tint.lerp(biome_tint_target, minf(1.0, delta * 0.8))
	env.fog_light_color = horizon.lerp(Color("8cb9bd"), day * (1.0 - warm) * 0.42) * biome_tint
	env.ambient_light_energy = lerpf(0.16, 0.42, day)
	var shade := Color("a1c3d9").lerp(Color("d1a2bd"), dusk)
	env.ambient_light_color = Color("7995c6").lerp(Color("adcbd6"), day).lerp(shade, twilight * 0.82)
	# Over snow the shade is blue, as the white ground bounces the sky's light back. It eases in and out as you cross the biome edge.
	snow_blue = move_toward(snow_blue, 1.0 if current_biome == 3 else 0.0, delta * 0.4)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.55, 0.7, 1.0), 0.5 * snow_blue * day)
	# At night on the snow the sky's glow is dimmer and deep blue, so the moonlit snow stands out against its own
	# shadows, and the snow is no brighter than a moonlit night allows.
	var night_snow := snow_blue * (1.0 - day)
	env.ambient_light_energy *= lerpf(1.0, 0.55, night_snow)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.36, 0.46, 0.78), 0.7 * night_snow)

	# The sun rises in the east (+X), passes a little to the south of overhead and sets in the west (-X), so shadows
	# swing from the west in the morning to the east in the evening. The moon is always opposite the sun.
	var sun_pos := Vector3(cos(phase), h, 0.48 * h).normalized()
	sun.basis = Basis.looking_at(-sun_pos, Vector3.UP)
	sun.light_energy = 1.5 * smoothstep(-0.04, 0.15, h)   # the sun is already strong a little after sunrise
	update_mist(delta, h, phase)
	sun.light_color = Color("ffedcb").lerp(Color("ffb966").lerp(Color("ff8551"), dusk), warm) * biome_tint
	sun.shadow_enabled = h > 0.02 and openness > 0.0
	# The moon is opposite the sun, but rides lower, across the southern sky (about 50 degrees up at midnight), so
	# its light comes in at a slant and things cast shadows you can see, not just a dot under themselves.
	var moon_pos := Vector3(-cos(phase), -sin(phase) * 0.7, 0.6).normalized()
	moon.basis = Basis.looking_at(-moon_pos, Vector3.UP)
	moon.light_energy = MOON_ENERGY * smoothstep(0.0, 0.3, -h)
	moon.shadow_enabled = h < -0.05 and openness > 0.0
	if wet > 0.001:
		apply_wet(day)
	apply_weather(day)
	apply_gloom(delta, day)
	# Sky props use the final weather palette and this frame's celestial directions.
	m.sky_life.moon_dir = moon_pos
	m.sky_life.sun_dir = sun_pos
	m.sky_life.overcast = maxf(maxf(wet, storm), maxf(dust, snow_fall))
	m.sky_life.update(delta, m.ant.camera.global_position, env.fog_light_color, day, twilight, current_biome, openness)
	env.adjustment_saturation = lerpf(0.87, 1.01, day) - 0.09 * wet + 0.045 * twilight
	env.adjustment_contrast = lerpf(1.015, 1.065, day * openness) - 0.025 * wet
	env.glow_intensity = lerpf(1.0, 0.6, day)                 # emissive things (glow mushrooms, fireflies) bloom more at night
	env.glow_hdr_threshold = lerpf(0.7, 1.5, day)

	# Underground it is dark: the sky's light only reaches you in proportion to how open the sky is above you.
	var lit := lerpf(MIN_DARK, 1.0, openness * openness)   # squared, so even a little cover darkens quickly
	env.ambient_light_energy *= lit
	env.fog_light_color *= lerpf(0.15, 1.0, openness)
	sun.light_energy *= openness
	moon.light_energy *= openness
	headlamp.light_energy = HEADLAMP_ENERGY * (1.0 - openness)
	headlamp.visible = openness < 0.97
	if m.ant.self_light != null:
		var edge := Color("90c8ff").lerp(Color("d2e7ff"), day)
		edge = edge.lerp(Color("ffb965"), twilight * (1.0 - wet))
		m.ant.self_light.light_color = Color("ffd19b").lerp(edge, openness)
		m.ant.self_light.light_energy = lerpf(0.15, 0.39, 1.0 - day) + 0.13 * twilight + 0.06 * wet
		m.ant.self_light.light_energy = lerpf(0.14, m.ant.self_light.light_energy, openness)

	# Fireflies come out as the light fades, and go to sleep at dawn.
	var night := day < 0.45
	if night != night_creatures:
		night_creatures = night
		for c in Registry.of("creatures"):
			# They go home to their dens and come back out of them, instead of vanishing (creature.gd).
			if (c as Creature).nocturnal:
				(c as Creature).set_active(night, true)
			elif (c as Creature).diurnal:
				(c as Creature).set_active(not night, true)

func update_biome(delta: float) -> void:
	biome_timer -= delta
	if biome_timer > 0.0:
		return
	biome_timer = 0.25
	var w := m.terrain.biome_weights(m.ant.global_position.x, m.ant.global_position.z)
	var rest := 1.0
	var mix := Color(0, 0, 0)
	for i in w.size():
		mix += (Main.BIOME_TINT[i + 1] as Color) * w[i]
		rest -= w[i]
	biome_tint_target = mix + (Main.BIOME_TINT[0] as Color) * maxf(rest, 0.0)
	# Each woodland has its own light: golden in the maples, cool green shade under the redwoods (woodlands.gd).
	Woodlands.light_here = Woodlands.light_at(m.ant.global_position.x, m.ant.global_position.z)
	biome_tint_target *= Color(Woodlands.light_here.r * 2.0, Woodlands.light_here.g * 2.0, Woodlands.light_here.b * 2.0)
	swamp_target = w[3]
	var b := m.terrain.biome_at(m.ant.global_position.x, m.ant.global_position.z)
	m.ant.terrain_speed = Main.BIOME_WALK_SPEED[b] * (m.weather.walk_factor() if m.weather != null else 1.0) * (m.cold.walk_factor() if m.cold != null else 1.0)
	m.ant.sprint_cost_mult = Main.BIOME_SPRINT_COST[b]
	m.ant.in_swamp = b == Main.SWAMP   # its water is slow and full of leeches (ant.gd)
	var mm := m.terrain.mound_near(m.ant.global_position.x, m.ant.global_position.z)
	if not mm.is_empty() and not mm["dead"]:
		var md := Vector2(m.ant.global_position.x - float(mm["x"]), m.ant.global_position.z - float(mm["z"])).length()
		if md < 70.0 and not mm["alerted"]:
			mm["alerted"] = true
			m.show_message("A termite mound! Soldiers guard it. Find the queen deep below.")
		elif md > 140.0:
			mm["alerted"] = false
	if b != current_biome:
		current_biome = b
		var note := ""
		if b == Main.TUNDRA:
			note = " (the cold slows you)"
		elif b == Main.DESERT:
			note = " (the heat drains your sprint)"
		elif b == Main.SWAMP:
			note = " (the mud slows you)"
		m.show_message("Entered: %s%s" % [Main.BIOME_NAMES[b], note])

# Swamp gloom: under the swamp's thick canopy the light is dim and green, the haze is a murky grey-green, the
# distance closes in and a mist hangs all day. Eases in and out as you cross the swamp's edge; not in tunnels.
var swamp_target := 0.0
var gloom := 0.0
const SWAMP_FOG_END := 75.0   # how far you can see in the swamp before everything is fog
const SWAMP_MIST := 0.035     # how thick the mist hanging in the swamp air is
func apply_gloom(delta: float, day: float) -> void:
	gloom = move_toward(gloom, swamp_target * openness, delta * 0.25)
	if gloom < 0.001:
		return
	sun.light_energy *= lerpf(1.0, 0.5, gloom)
	sun.light_color = sun.light_color.lerp(Color(0.82, 0.9, 0.72), gloom * 0.6)
	env.ambient_light_energy *= lerpf(1.0, 0.78, gloom)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.5, 0.58, 0.46), gloom * 0.7)
	env.fog_light_color = env.fog_light_color.lerp(Color(0.36, 0.42, 0.34) * lerpf(0.2, 1.0, day), gloom * 0.75)
	sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.48, 0.54, 0.46) * lerpf(0.2, 1.0, day), gloom * 0.6)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	# A thick, murky fog of its own: hazy a few steps away and solid by SWAMP_FOG_END, with a heavy grey-green
	# mist hanging in the air between the trunks.
	if "fog_depth_end" in env:
		env.set("fog_depth_begin", lerpf(float(env.get("fog_depth_begin")), 4.0, gloom))
		env.set("fog_depth_end", lerpf(float(env.get("fog_depth_end")), SWAMP_FOG_END, gloom))
		env.set("fog_depth_curve", lerpf(float(env.get("fog_depth_curve")), 0.6, gloom))
	if volumetric_ok() and "volumetric_fog_enabled" in env:
		env.set("volumetric_fog_enabled", true)
		env.set("volumetric_fog_density", maxf(float(env.get("volumetric_fog_density")), SWAMP_MIST * gloom))
		env.set("volumetric_fog_albedo", Color(0.9, 0.88, 0.8).lerp(Color(0.62, 0.68, 0.58), gloom))

# Rain clouds: the sun dims and its shadows soften, the sky and haze go grey, and the distance closes in.
func apply_wet(day: float) -> void:
	var grey_top := Color(0.36, 0.4, 0.45) * lerpf(0.15, 1.0, day)
	var grey_low := Color(0.55, 0.58, 0.6) * lerpf(0.15, 1.0, day)
	sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(grey_top, wet * 0.85)
	sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(grey_low, wet * 0.85)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	env.fog_light_color = env.fog_light_color.lerp(grey_low * biome_tint, wet * 0.8)
	sun.light_energy *= lerpf(1.0, 0.3, wet)
	sun.light_color = sun.light_color.lerp(Color(0.8, 0.85, 0.9), wet * 0.6)
	moon.light_energy *= lerpf(1.0, 0.4, wet)
	env.ambient_light_energy *= lerpf(1.0, lerpf(0.72, 1.25, day), wet)
	var cloud_color := Color(0.48, 0.52, 0.62).lerp(Color(0.7, 0.74, 0.78), day)
	env.ambient_light_color = env.ambient_light_color.lerp(cloud_color, wet * 0.6)
	if "fog_depth_end" in env:
		env.set("fog_depth_end", float(env.get("fog_depth_end")) * lerpf(1.0, 0.5, wet))

# The weather's own looks on top of the rain's (weather.gd sets the amounts): thunderstorm clouds are
# darker still; a sandstorm turns everything tan and closes the view in to a few steps; falling snow
# whitens the distance; a lightning bolt lights up the whole sky for a blink.
var normal_far := 0.0   # the camera's own draw distance, put back when a storm clears (apply_weather)

func apply_weather(day: float) -> void:
	if storm > 0.001:
		sun.light_energy *= lerpf(1.0, 0.45, storm)
		env.ambient_light_energy *= lerpf(1.0, 0.72, storm)
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(Color(0.16, 0.18, 0.22) * lerpf(0.2, 1.0, day), storm * 0.7)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.3, 0.32, 0.36) * lerpf(0.2, 1.0, day), storm * 0.6)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		env.fog_light_color = env.fog_light_color.lerp(Color(0.3, 0.32, 0.36) * lerpf(0.2, 1.0, day), storm * 0.6)
	if dust > 0.001:
		var sand := Color(0.78, 0.6, 0.4) * lerpf(0.18, 1.0, day)
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(sand * 0.85, dust * 0.9)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(sand, dust * 0.95)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		env.fog_light_color = env.fog_light_color.lerp(sand, dust * 0.95)
		sun.light_energy *= lerpf(1.0, 0.4, dust)
		sun.light_color = sun.light_color.lerp(Color(1.0, 0.75, 0.5), dust * 0.6)
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.9, 0.75, 0.55), dust * 0.5)
		if "fog_depth_end" in env:
			env.set("fog_depth_begin", lerpf(float(env.get("fog_depth_begin")), 2.0, dust * openness))
			env.set("fog_depth_end", float(env.get("fog_depth_end")) * lerpf(1.0, 0.09, dust * openness))
	elif "fog_depth_begin" in env:
		env.set("fog_depth_begin", float(env.get("fog_depth_begin")) * lerpf(1.0, 0.3, snow_fall * openness))
	if snow_fall > 0.001:
		var white := Color(0.85, 0.88, 0.92) * lerpf(0.2, 1.0, day)
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(white * 0.8, snow_fall * 0.7)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(white, snow_fall * 0.8)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		env.fog_light_color = env.fog_light_color.lerp(white, snow_fall * 0.85)
		sun.light_energy *= lerpf(1.0, 0.6, snow_fall)
		if blizzard > 0.001 and "fog_depth_end" in env:
			# A white-out: you can see only a few steps.
			env.set("fog_depth_begin", lerpf(float(env.get("fog_depth_begin")), 1.0, blizzard * openness))
			env.set("fog_depth_end", float(env.get("fog_depth_end")) * lerpf(1.0, 0.06, blizzard * openness))
			sun.light_energy *= lerpf(1.0, 0.5, blizzard)
		if "fog_depth_end" in env:
			env.set("fog_depth_end", float(env.get("fog_depth_end")) * lerpf(1.0, 0.35, snow_fall * openness))
	limit_view()
	if flash > 0.001:
		var f := flash * openness
		env.ambient_light_energy += 2.2 * f
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.8, 0.85, 1.0), f)
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(Color(0.75, 0.8, 0.95), f * 0.8)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.85, 0.88, 1.0), f * 0.8)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color

# In a thick sandstorm or a white-out you can see only a few steps, but the whole world past the fog would still be
# drawn, unseen, on top of the storm's own cost. So as it thickens the camera stops drawing anything past where the
# fog turns solid (the sky there is the storm's colour by then, so there is no edge to see).
# The light-catching mist (volumetric fog) is among the costliest things the graphics card draws, more so with the
# swamp's fireflies all lighting it: on Low it is left out (the ordinary fog still hangs there), and the F2 test can
# switch it off to measure it (perf_monitor.gd).
var volumetric_blocked := false
func volumetric_ok() -> bool:
	return VOLUMETRIC_MIST and m.gfx != null and m.gfx.quality >= 1 and not volumetric_blocked

func limit_view() -> void:
	if not is_instance_valid(m.ant) or not is_instance_valid(m.ant.camera):
		return
	var cam := m.ant.camera
	if normal_far <= 0.0:
		normal_far = cam.far
	var far := normal_far
	if enclosed_mound and openness == 0.0:
		far = minf(far, 48.0)
	var thick := maxf(dust, blizzard) * openness
	if thick > 0.5 and "fog_depth_end" in env:
		var see := float(env.get("fog_depth_end")) * 1.1 + 10.0
		far = minf(far, see / clampf((thick - 0.5) * 2.0, 0.02, 1.0))
	# The swamp's own fog is solid by SWAMP_FOG_END, so nothing past it needs drawing. (Its fog is set after this runs
	# each frame (apply_gloom), so its own distance is used, not the fog's current one.)
	if gloom > 0.5:
		far = minf(far, (SWAMP_FOG_END * 1.1 + 10.0) / clampf((gloom - 0.5) * 2.0, 0.02, 1.0))
	cam.far = far

func setup_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.28
	sky_mat.sun_angle_max = 14.0
	sky_mat.sun_curve = 0.09
	sky_mat.sky_top_color = Color(0.30, 0.50, 0.85)
	sky_mat.sky_horizon_color = Color(0.65, 0.78, 0.92)
	sky_mat.ground_horizon_color = Color(0.65, 0.78, 0.92)
	sky_mat.ground_bottom_color = Color(0.3, 0.35, 0.3)

	var sky := Sky.new()
	sky.sky_material = sky_mat

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.82, 0.78)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.8, 0.9)
	env.fog_density = m.content.FOG_DENSITY
	# Newer Godot versions can fade the world out by distance, so its far edge melts into the haze
	# instead of ending in a visible line. Older versions just keep the plain fog above.
	if "fog_depth_end" in env:
		env.set("fog_mode", 1)
		env.set("fog_depth_begin", m.content.FOG_CLEAR_UNTIL)
		env.set("fog_depth_end", m.content.FOG_FULL_AT)
		env.set("fog_depth_curve", 1.0)
		env.fog_density = 1.0

	# Ambient occlusion darkens creases and tunnels (Forward+ renderer only).
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 2.5

	# A soft glow on bright things, and a little extra color.
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.92
	env.adjustment_contrast = 1.05

	var we := WorldEnvironment.new()
	we.environment = env
	m.add_child(we)

	# A warm sun with shadows that reach far enough to cover the field.
	sun = m.get_node("DirectionalLight3D")
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0

	# A cool moon that shines opposite the sun.
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.64, 0.73, 0.95)   # cold and blue, as moonlight looks
	moon.light_energy = 0.0
	moon.shadow_enabled = false
	moon.directional_shadow_max_distance = 120.0
	moon.shadow_bias = 0.08
	moon.shadow_normal_bias = 2.0
	m.add_child(moon)
