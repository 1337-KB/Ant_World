class_name SpeedFeel
extends Node
## Makes speed feel fast without changing how fast you really go:
## - the camera's view widens as you speed up (sprint, dash, spring grass, gliding, rafting)
## - a gentle footstep bob while you walk and run, and a dip when you land hard
## - dust kicked up behind you when you sprint or dash, coloured by the ground
## - grass blades flicking past the camera when you run through grassy land
## - thin wind streaks rushing past when you fly or race along
## - a wind sound that rises and brightens with speed
## Speed is measured from how far the ant really moved, so every way of travelling counts.

const ENABLED := true
const BOB := true              # false: no footstep bob (if it makes you queasy)
const FOV_KICK := 14.0         # extra degrees of view at full speed (a sprint gets about 6)
const DASH_KICK := 5.0         # extra degrees during a dash
const FOV_RATE := 4.0          # how quickly the view widens and settles
const FAST_FROM := 5.0         # below this speed nothing changes (walking speed is about 6)
const FAST_AT := 22.0          # at this speed every effect is at full strength
const BOB_HEIGHT := 0.035      # how far the camera bobs while walking (more when sprinting)
const BOB_STEP := 1.15         # bob cycles per unit walked
const WIND_VOLUME := 0.15      # wind strength at full speed (the scale the code works in)
const WIND_DB := 0.0         # how loud the recording plays at full strength: higher is louder
const WIND_FADE_IN := 0.9      # seconds for the wind to swell in when you start sprinting
const WIND_FADE_OUT := 1.4     # seconds for it to die away when you stop
const SPRINT_WIND := 0.7       # how strong the wind is on a plain sprint (1 = full speed)
const MIX_RATE := 22050.0

# Dust colour by biome: forest, desert, highlands, tundra, swamp, savanna, plains.
const DUST := [Color(0.42, 0.33, 0.22), Color(0.86, 0.74, 0.52), Color(0.6, 0.58, 0.55), Color(0.93, 0.95, 0.98), Color(0.3, 0.27, 0.18), Color(0.7, 0.45, 0.3), Color(0.55, 0.45, 0.3)]
const SOIL := Color(0.36, 0.26, 0.17)
const GRASSY := [0, 5, 6]       # biomes with grass to brush through (forest, savanna, plains)

var m: Main
var ant: Ant
var cam: Camera3D
var base_fov := 75.0
var speed := 0.0               # smoothed real speed, units per second
var fast := 0.0                # 0 at walking pace, 1 at full speed
var last_pos := Vector3.ZERO
var phase := 0.0
var dip := 0.0                 # the landing dip, easing back to 0
var was_attached := true
var fall_speed := 0.0
var dust: CPUParticles3D
var streaks: CPUParticles3D
var blades: CPUParticles3D
var wind: AudioStreamPlayer

func setup(main: Main) -> void:
	m = main
	ant = m.ant
	cam = ant.camera
	base_fov = cam.fov
	last_pos = ant.global_position
	if not ENABLED:
		return
	dust = make_dust()
	m.add_child(dust)
	streaks = make_streaks()
	cam.add_child(streaks)
	blades = make_blades()
	cam.add_child(blades)
	make_wind()

func _process(delta: float) -> void:
	if not ENABLED or delta <= 0.0:
		return
	# Real speed from how far the ant moved. A jump of more than 30 units in one frame is a teleport.
	var p := ant.global_position
	var moved := p.distance_to(last_pos)
	last_pos = p
	var now := 0.0 if moved > 30.0 else moved / delta
	speed = lerpf(speed, now, minf(1.0, 8.0 * delta))
	fast = clampf((speed - FAST_FROM) / (FAST_AT - FAST_FROM), 0.0, 1.0)
	var dashing := ant.dash_time > 0.0
	var grounded := ant.attached and not ant.swimming and ant.riding == null
	var open: float = m.atmos.openness
	var biome: int = m.atmos.current_biome

	# Footstep bob, tied to distance walked so it keeps time with the legs. A hard landing dips the view.
	var bob_amp := 0.0
	if BOB and grounded and not dashing and now > 0.5:
		phase += moved * BOB_STEP * TAU
		bob_amp = BOB_HEIGHT * (1.6 if ant.sprinting else 1.0)
	if not ant.attached and not ant.swimming:
		fall_speed = maxf(0.0, -ant.air_vel.y)   # how fast it falls before anything stops it
	if ant.attached and not was_attached:
		if fall_speed > 8.7:   # a plain jump comes down at about 7: only a drop of about 2 units or more dips the view
			dip = -clampf(fall_speed * 0.012, 0.0, 0.22)
			if grounded:
				dust_burst(p, biome, open)
		fall_speed = 0.0
	was_attached = ant.attached
	dip = lerpf(dip, 0.0, minf(1.0, 7.0 * delta))
	update_view(delta, dashing, bob_amp)

	# Dust behind your feet when you sprint or dash on the ground.
	var dusty := grounded and (ant.sprinting or dashing) and now > 3.0
	dust.emitting = dusty
	if dusty:
		dust.global_position = p + ant.global_transform.basis.z * 0.3 + ant.global_transform.basis.y * 0.1   # just behind your feet
		dust.color = dust_colour(biome, open)

	# Grass blades flicking past when you run through grassy land in the open.
	var grassy := grounded and GRASSY.has(biome) and open > 0.6 and fast > 0.2
	blades.emitting = grassy
	blades.initial_velocity_min = 8.0 + speed * 0.9
	blades.initial_velocity_max = 12.0 + speed * 1.2

	# Wind streaks rushing past when you are really moving: flung, gliding, dashing, rafting fast.
	var streaky := fast > 0.5 and open > 0.3
	streaks.emitting = streaky
	streaks.initial_velocity_min = 18.0 + speed * 1.2
	streaks.initial_velocity_max = 24.0 + speed * 1.6
	var sc := streaks.color
	sc.a = clampf((fast - 0.5) * 1.1, 0.0, 0.45)
	streaks.color = sc

	update_wind(delta, open, grounded)

func update_view(delta: float, dashing: bool, bob_amp: float) -> void:
	# The view widens with speed (eased, so it never snaps).
	var kick := DASH_KICK if dashing else 0.0
	var lag := 0.0
	var compression := 0.0
	if dashing and ant.dash_side != 0.0:
		# Frame the push from slightly behind, then catch the ant as it brakes.
		# Project onto camera right so a locked-on view can orbit independently.
		var progress := ant.dash_phase()
		var rush := smoothstep(0.06, 0.29, progress) * (1.0 - ant.dash_eased())
		lag = -0.24 * ant.dash_vec.dot(cam.global_basis.x) * rush
		compression = -0.065 * sin(progress * PI) * sin(progress * TAU)
		kick = 9.0 * rush
	var want_fov := base_fov + FOV_KICK * fast + kick
	cam.fov = lerpf(cam.fov, want_fov, minf(1.0, FOV_RATE * delta))

	cam.v_offset = lerpf(cam.v_offset, absf(sin(phase)) * bob_amp * 2.0 - bob_amp + dip + compression, minf(1.0, 14.0 * delta))
	cam.h_offset = lerpf(cam.h_offset, sin(phase * 0.5) * bob_amp * 0.6 + lag, minf(1.0, 14.0 * delta))

func dust_colour(biome: int, open: float) -> Color:
	var c: Color = DUST[clampi(biome, 0, 6)]
	if open < 0.4:
		c = SOIL   # underground, it is your own tunnel soil
	return c

func dust_burst(at: Vector3, biome: int, open: float) -> void:
	var b := make_dust()
	b.one_shot = true
	b.amount = 14
	b.explosiveness = 0.9
	b.spread = 90.0
	b.direction = Vector3.UP
	b.initial_velocity_min = 1.5
	b.initial_velocity_max = 3.5
	b.color = dust_colour(biome, open)
	m.add_child(b)
	b.global_position = at + Vector3(0, 0.1, 0)
	b.emitting = true
	get_tree().create_timer(1.5).timeout.connect(b.queue_free)

# ---- The particle makers ----

static func soft_dot() -> Texture2D:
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

func make_dust() -> CPUParticles3D:
	var d := CPUParticles3D.new()
	d.amount = 24
	d.lifetime = 1.1
	d.local_coords = false
	d.emitting = false
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	d.emission_sphere_radius = 0.25
	d.direction = Vector3(0, 1, 0)
	d.spread = 60.0
	d.initial_velocity_min = 0.6
	d.initial_velocity_max = 1.6
	d.gravity = Vector3(0, -1.2, 0)
	d.damping_min = 1.5
	d.damping_max = 2.5
	d.scale_amount_min = 0.6
	d.scale_amount_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.6))
	d.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 0.5))
	d.color_ramp = fade
	# Ragged, lit wisps of dust (effects.gd), the same as digging dust, not round soft dots.
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	q.material = Effects.wisp_material(Color(1, 1, 1, 1), 1.0, 0.05, 0.3, Vector2(0.15, 0.9))
	d.mesh = q
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return d

# Points round the edge of the view (in front of the camera), so nothing crosses the middle of the screen.
static func edge_points(n: int, sd: int) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var pts := PackedVector3Array()
	while pts.size() < n:
		var a := rng.randf() * TAU
		var r := rng.randf_range(1.4, 2.8)
		var v := Vector3(cos(a) * r * 1.4, sin(a) * r, -rng.randf_range(5.0, 9.0))
		pts.append(v)
	return pts

func make_streaks() -> CPUParticles3D:
	var s := CPUParticles3D.new()
	s.amount = 40
	s.lifetime = 0.35
	s.local_coords = true
	s.emitting = false
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	s.emission_points = edge_points(64, 11)
	s.direction = Vector3(0, 0, 1)
	s.spread = 4.0
	s.gravity = Vector3.ZERO
	s.particle_flag_align_y = true
	s.color = Color(1, 1, 1, 0.0)
	var b := BoxMesh.new()
	b.size = Vector3(0.012, 0.9, 0.012)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = false
	b.material = mat
	s.mesh = b
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s

func make_blades() -> CPUParticles3D:
	var s := CPUParticles3D.new()
	s.amount = 18
	s.lifetime = 0.45
	s.local_coords = true
	s.emitting = false
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var pts := PackedVector3Array()
	for i in 48:   # low on both sides of the view, where grass would brush past
		var side := -1.0 if i % 2 == 0 else 1.0
		pts.append(Vector3(side * rng.randf_range(1.0, 2.2), rng.randf_range(-1.3, -0.4), -rng.randf_range(3.0, 6.0)))
	s.emission_points = pts
	s.direction = Vector3(0, 0.15, 1)
	s.spread = 8.0
	s.gravity = Vector3.ZERO
	s.particle_flag_align_y = true
	var cols := Gradient.new()
	cols.set_color(0, Color(0.36, 0.5, 0.18))
	cols.set_color(1, Color(0.6, 0.64, 0.3))
	s.color_initial_ramp = cols
	s.angle_min = -20.0
	s.angle_max = 20.0
	var b := BoxMesh.new()
	b.size = Vector3(0.07, 1.0, 0.012)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	b.material = mat
	s.mesh = b
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s

# ---- Wind ----
# A real recording: put a wind loop at res://audio/wind.ogg (or .wav). It plays only while you
# sprint, fading in and out, a little louder and higher the faster you go. No file, no wind.

const WIND_FILES := ["res://audio/wind.ogg", "res://audio/wind.wav"]
var wind_level := 0.0

func make_wind() -> void:
	for path in WIND_FILES:
		if ResourceLoader.exists(path):
			var stream: AudioStream = load(path)
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			elif stream is AudioStreamWAV:
				(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
				(stream as AudioStreamWAV).loop_end = int((stream as AudioStreamWAV).get_length() * (stream as AudioStreamWAV).mix_rate)
			wind = AudioStreamPlayer.new()
			wind.stream = stream
			wind.volume_db = -80.0
			add_child(wind)
			return

func update_wind(delta: float, open: float, grounded: bool) -> void:
	if wind == null:
		return
	var air := 1.0 if not grounded else 0.75
	# A plain sprint (about 10) is slow on the speed scale, so it counts as at least SPRINT_WIND.
	var s := maxf(fast, SPRINT_WIND)
	var target := WIND_VOLUME * pow(s, 1.4) * air * lerpf(0.25, 1.0, open) if ant.sprinting else 0.0
	# Ease in over WIND_FADE_IN seconds and out over WIND_FADE_OUT, so it never starts or stops abruptly.
	var rate := WIND_VOLUME / (WIND_FADE_IN if target > wind_level else WIND_FADE_OUT)
	wind_level = move_toward(wind_level, target, delta * rate)
	if wind_level <= 0.001:
		if wind.playing:
			wind.stop()
		return
	if not wind.playing:
		wind.play(randf() * maxf(0.0, wind.stream.get_length() - 1.0))   # a new place in the loop each time
	var x := wind_level / WIND_VOLUME
	wind.volume_db = linear_to_db(x * x * (3.0 - 2.0 * x)) + WIND_DB   # an S-curve: soft at both ends
	wind.pitch_scale = lerpf(0.92, 1.12, s)
