extends Node
## The ant's footsteps: a feather-light patter of tiny leg ticks.
## Ants walk in a tripod gait: three legs touch down together, then the other three. So each
## stride here is a quick ripple of three tiny ticks a few thousandths of a second apart.
## Each of res://audio/step_1.wav ... step_8.wav (.wav or .ogg) is one stride: three clicks about
## 20 ms long, a few thousandths of a second apart, cut from "Animal Footsteps" by IENBA (CC0) and
## pitched up and thinned so they sound the size of an ant. A random one each stride, with a slightly
## different pitch and loudness each time.
## Plays whenever the ant walks on something (ground, bark, rock, tunnels); silent standing still,
## swimming, gliding, riding, and inside bushes (bush_rustle.gd has those). No files, no sound.

const VOLUME_DB := -24.0       # loudest stride. Closer to 0 is louder
const STRIDE := 0.8            # distance walked per stride (about 7 strides a second walking)
const MIN_GAP := 0.07          # never closer than this between strides, however fast you go
const VOICES := 6

var m: Main
var ant: Ant
var sounds: Array[AudioStream] = []
var players: Array[AudioStreamPlayer] = []
var next_voice := 0
var walked := 0.0
var since := 0.0
var last_pos := Vector3.ZERO

func setup(main: Main, a: Ant) -> void:
	m = main
	ant = a
	for i in range(1, 9):
		for ext in ["wav", "ogg"]:
			var path := "res://audio/step_%d.%s" % [i, ext]
			if ResourceLoader.exists(path):
				sounds.append(load(path))
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	last_pos = a.global_position

func _process(delta: float) -> void:
	if ant == null or sounds.is_empty():
		return
	since += delta
	var pos := ant.global_position
	var step := pos.distance_to(last_pos)
	last_pos = pos
	if step > 3.0 or not walking():
		walked = 0.0
		return   # a teleport or respawn, or not walking on anything
	walked += step
	if walked >= STRIDE and since >= MIN_GAP:
		walked = 0.0
		since = 0.0
		stride()

func walking() -> bool:
	if not ant.attached or ant.swimming or ant.riding != null:
		return false
	if m.hiding != null and m.hiding.is_inside_bush(ant.global_position, 1.05):
		return false   # the bush swish covers this
	return true

func stride() -> void:
	var p := players[next_voice]
	next_voice = (next_voice + 1) % players.size()
	p.stream = sounds[randi() % sounds.size()]
	p.pitch_scale = randf_range(0.9, 1.15)
	p.volume_db = VOLUME_DB + linear_to_db(randf_range(0.45, 1.0))
	p.play()
