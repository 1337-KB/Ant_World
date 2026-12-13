class_name Ambience
extends Node

# The sound of the world around you, from real recordings, kept soft:
#
#   birds      by day, out on the surface (fewer in the desert and the tundra)
#   crickets   at night
#   frogs      near lakes, pools and the river, loudest at dusk and at night
#   rain       while it rains, heavier in a thunderstorm
#   wind       in a sandstorm, a thunderstorm, falling snow, and softly across open desert
#   thunder    after each lightning bolt (weather.gd), louder and sooner the closer it struck
#
# Each layer fades in and out on its own as the time of day, the weather and the place change. Under
# ground or under a roof everything goes quiet and dull, as if heard through the soil (a low-pass filter
# on the Ambience bus that closes as the open sky above you does).
#
# Put the recordings in res://audio/ with these names (.ogg or .wav, up to 6 of each):
#   amb_birds_1, amb_crickets_1, amb_frogs_1, amb_rain_1, amb_wind_1   long loops, a minute or more
#   thunder_1, thunder_2 ...                                            single claps and rumbles
# With several files for a layer, a different one plays each time the last one ends. A layer with no
# files is silent; the wind falls back on wind.ogg (the speed wind) if there is no amb_wind file.

const LAYERS := {
	# name: [loudest in dB, seconds to fade in or out]
	"birds": [-21.0, 4.0],
	"crickets": [-23.0, 4.0],
	"frogs": [-22.0, 3.0],
	"rain": [-14.0, 2.5],
	"wind": [-17.0, 3.0],
}
const THUNDER_DB := -3.0          # a bolt right by you; further ones are quieter
const THUNDER_FADE := 0.028       # dB lost per world unit of distance
const UNDERGROUND_KEEP := 0.18    # how much of the surface sound still reaches you deep in a tunnel
const MUFFLED_HZ := 500.0         # the low-pass filter's cutoff when fully covered...
const OPEN_HZ := 20000.0          # ...and in the open
const BUS := "Ambience"

var m: Main
var layers := {}                  # name -> {"player", "sounds", "gain"}
var thunder_sounds: Array[AudioStream] = []
var thunder_players: Array[AudioStreamPlayer] = []
var next_thunder := 0
var lowpass: AudioEffectLowPassFilter
var water_near := 0.0             # 0..1: how close the nearest lake, pool or river is
var water_timer := 0.0
var desert_wind := 0.0

func setup(main: Main) -> void:
	m = main
	make_bus()
	for name in LAYERS:
		var sounds := load_sounds("amb_" + name)
		if sounds.is_empty() and name == "wind":
			sounds = load_sounds("wind", false)
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		p.volume_db = -80.0
		add_child(p)
		var layer := {"player": p, "sounds": sounds, "gain": 0.0}
		layers[name] = layer
		p.finished.connect(func(): play_next(layer))
	thunder_sounds = load_sounds("thunder")
	for i in 3:
		var tp := AudioStreamPlayer.new()
		tp.bus = BUS
		add_child(tp)
		thunder_players.append(tp)

func make_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Master")
	lowpass = AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = OPEN_HZ
	AudioServer.add_bus_effect(i, lowpass)

# name_1, name_2 ... up to 6, or just name if numbered is false.
func load_sounds(base: String, numbered: bool = true) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	var names := []
	if numbered:
		for i in range(1, 7):
			names.append("%s_%d" % [base, i])
	else:
		names.append(base)
	for n in names:
		for ext in ["ogg", "wav"]:
			var path := "res://audio/%s.%s" % [n, ext]
			if ResourceLoader.exists(path):
				var s := load(path) as AudioStream
				if s != null:
					out.append(s)
				break
	return out

func play_next(layer: Dictionary) -> void:
	var sounds: Array = layer["sounds"]
	if sounds.is_empty() or float(layer["gain"]) <= 0.0:
		return
	var p: AudioStreamPlayer = layer["player"]
	var s: AudioStream = sounds[randi() % sounds.size()]
	if sounds.size() == 1:
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		elif s is AudioStreamWAV:
			var w := s as AudioStreamWAV
			if w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
				w.loop_mode = AudioStreamWAV.LOOP_FORWARD
				w.loop_end = int(w.get_length() * w.mix_rate)
	p.stream = s
	p.play(randf() * maxf(0.0, s.get_length() - 5.0) if sounds.size() == 1 else 0.0)   # start a long loop part way in, so it is not the same every time

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	var at := m.ant.global_position
	water_timer -= delta
	if water_timer <= 0.0:
		water_timer = 0.5
		var near := m.terrain.near_pool(at.x, at.z, 2.2) or m.terrain.edge_dist(at.x, at.z) < Main.RIVER_WIDTH + 30.0
		water_near = 1.0 if near else 0.0
		desert_wind = 0.0
		if m.atmos.current_biome == Main.DESERT:
			var woodland := Woodlands.name_at(m.terrain, at.x, at.z, Main.DESERT)
			if woodland == "Cactus flats":
				desert_wind = 0.3
			elif woodland == "Joshua tree desert":
				desert_wind = 0.1
	var h := sin(m.atmos.day_time * TAU)
	var day := smoothstep(-0.12, 0.2, h)
	var rain: float = m.travel.rain_look.wet
	var w: Weather = m.weather
	var busy_air := clampf(maxf(maxf(rain, w.dust), maxf(w.snow * 0.6, w.storm)), 0.0, 1.0)
	var quiet := 1.0 - busy_air   # birds and crickets go quiet in rain, wind and snow
	var b := m.atmos.current_biome
	var sparse := 0.3 if b == Main.DESERT or b == Main.TUNDRA else 1.0
	var want := {
		"birds": day * quiet * sparse,
		"crickets": (1.0 - day) * quiet * (0.15 if b == Main.TUNDRA else 1.0),
		"frogs": water_near * lerpf(0.35, 1.0, 1.0 - day) * (0.0 if b == Main.DESERT else 1.0),
		"rain": rain * lerpf(0.75, 1.0, w.storm),
		"wind": maxf(maxf(maxf(w.dust, w.storm * 0.8), w.snow * 0.4), desert_wind * minf(m.atmos.openness, m.atmos.rain_open)),
	}
	# Under ground or a roof: quieter and duller.
	var open: float = minf(m.atmos.openness, m.atmos.rain_open)
	var reach := lerpf(UNDERGROUND_KEEP, 1.0, open)
	if lowpass != null:
		lowpass.cutoff_hz = lerpf(MUFFLED_HZ, OPEN_HZ, open * open)
	for name in layers:
		var layer: Dictionary = layers[name]
		var target := float(want[name]) * reach
		var fade: float = LAYERS[name][1]
		layer["gain"] = move_toward(float(layer["gain"]), target, delta / fade)
		var p: AudioStreamPlayer = layer["player"]
		var g: float = layer["gain"]
		if g <= 0.001:
			if p.playing:
				p.stop()
			continue
		if not p.playing:
			play_next(layer)
		p.volume_db = float(LAYERS[name][0]) + linear_to_db(g)

# A thunderclap from a bolt `dist` away (weather.gd calls this once the sound has had time to arrive).
func thunder(dist: float) -> void:
	if thunder_sounds.is_empty():
		return
	var p := thunder_players[next_thunder]
	next_thunder = (next_thunder + 1) % thunder_players.size()
	p.stream = thunder_sounds[randi() % thunder_sounds.size()]
	var open: float = minf(m.atmos.openness, m.atmos.rain_open)
	p.volume_db = THUNDER_DB - dist * THUNDER_FADE + linear_to_db(lerpf(0.35, 1.0, open))   # thunder carries even into a tunnel
	p.pitch_scale = randf_range(0.9, 1.05) * lerpf(1.0, 0.85, clampf(dist / 75.0, 0.0, 1.0))   # far away it rumbles lower
	p.play()
