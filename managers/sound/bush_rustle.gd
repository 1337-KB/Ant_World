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
const VOICES := 3

var m: Main
var ant: Ant
var sounds: Array[AudioStream] = []
var players: Array[AudioStreamPlayer] = []
var next_voice := 0
var timer := 0.0
var touching := false
var want := 0.0               # 0..1, how hard you are pushing through
var distance_left := 0.0
var cooldown := 0.0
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
	cooldown = maxf(0.0, cooldown - delta)
	timer -= delta
	if timer <= 0.0:
		timer = CHECK_EVERY
		# Brushing against a bush counts, not only being deep inside it.
		var now := m.hiding != null and m.hiding.is_inside_bush(ant.global_position, 1.05)
		if now and not touching:
			distance_left = 0.0
		touching = now
	# Use actual travel along the surface, excluding the inward grip force.
	var speed := ant.get_real_velocity().slide(ant.basis.y).length()
	want = clampf(speed / FULL_SPEED, 0.0, 1.0) if touching else 0.0
	if want < 0.1:
		distance_left = 0.0
		return
	distance_left -= speed * delta
	if distance_left <= 0.0 and cooldown <= 0.0:
		play_one()
		distance_left = randf_range(1.85, 2.55)
		cooldown = 0.19

func play_one() -> void:
	var pick := randi() % sounds.size()
	if sounds.size() > 1 and pick == last_pick:
		pick = (pick + 1) % sounds.size()   # not the same one twice in a row
	last_pick = pick
	var p := players[next_voice]
	next_voice = (next_voice + 1) % players.size()
	p.stream = sounds[pick]
	p.pitch_scale = lerpf(0.89, 1.08, want) * randf_range(0.95, 1.05)
	p.volume_db = VOLUME_DB + linear_to_db(lerpf(0.28, 1.0, want)) + randf_range(-1.5, 0.5)
	p.play()
