extends Node
## The sound of leaves as you push through a bush, from real recordings.
## Put one or more short leaf-rustle recordings in res://audio/ named bush_1.ogg, bush_2.ogg ...
## (up to bush_8, .ogg or .wav). While you move through a bush one of them plays every so often,
## picked at random and a little higher or lower each time so it never sounds like a loop.
## More often and a bit louder the faster you go; standing still in a bush is silent.
## No files, no sound.

const VOLUME_DB := -16.0      # how loud at full speed: raise toward 0 for louder
const CHECK_EVERY := 0.08
const FULL_SPEED := 9.0       # moving this fast through a bush is the full rustle
const VOICES := 3             # how many rustles can overlap

var m: Main
var ant: Ant
var sounds: Array[AudioStream] = []
var players: Array[AudioStreamPlayer] = []
var next_voice := 0
var timer := 0.0
var touching := false
var want := 0.0               # 0..1, how hard you are pushing through
var next_rustle := 0.0
var last_pick := -1

func setup(main: Main, a: Ant) -> void:
	m = main
	ant = a
	for i in range(1, 9):
		for ext in ["ogg", "wav"]:
			var path := "res://audio/bush_%d.%s" % [i, ext]
			if ResourceLoader.exists(path):
				sounds.append(load(path))
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)

func _process(delta: float) -> void:
	if ant == null or sounds.is_empty():
		return
	timer -= delta
	if timer <= 0.0:
		timer = CHECK_EVERY
		# Brushing against a bush counts, not only being deep inside it.
		var now := m.hiding != null and m.hiding.is_inside_bush(ant.global_position, 1.05)
		if now and not touching:
			next_rustle = 0.0   # pushing in: rustle straight away
		touching = now
	var flat := Vector2(ant.velocity.x, ant.velocity.z).length()
	want = clampf(flat / FULL_SPEED, 0.0, 1.0) if touching else 0.0
	if want < 0.1:
		return
	next_rustle -= delta
	if next_rustle <= 0.0:
		play_one()
		next_rustle = randf_range(0.8, 1.2) / (1.2 + 2.3 * want)   # about 2 a second walking, 3 running

func play_one() -> void:
	var pick := randi() % sounds.size()
	if sounds.size() > 1 and pick == last_pick:
		pick = (pick + 1) % sounds.size()   # not the same one twice in a row
	last_pick = pick
	var p := players[next_voice]
	next_voice = (next_voice + 1) % players.size()
	p.stream = sounds[pick]
	p.pitch_scale = randf_range(0.9, 1.1)
	p.volume_db = VOLUME_DB + linear_to_db(lerpf(0.55, 1.0, want)) + randf_range(-2.0, 1.0)
	p.play()
