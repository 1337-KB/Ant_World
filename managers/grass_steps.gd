extends Node
## Faint, soft footfalls of the ant's legs as it walks over grassy ground.
## Uses recordings in res://audio/ named grass_1.ogg ... grass_8.ogg (.ogg or .wav). Short ones
## (single footfalls, under 0.6 s) play whole; longer ones play a short eased slice from a random
## spot. A different one each step, a little higher or lower each time. Quiet on purpose: you should only just
## notice it. No files, no sound. Off in bushes (bush_rustle.gd has those), in water and in the air.

const VOLUME_DB := -26.0      # walking loudness; sprinting is a few dB more. Closer to 0 is louder
const SPRINT_EXTRA_DB := 3.0
const STEP_EVERY := 1.6       # distance walked between footfalls (about 4 a second walking, 6 sprinting)
const SLICE := Vector2(0.28, 0.45)   # how long each brush lasts, seconds (random in this range)
const FADE_IN := 0.09
const FADE_OUT := 0.25
const VOICES := 4

var m: Main
var ant: Ant
var sounds: Array[AudioStream] = []
var players: Array[AudioStreamPlayer] = []
var tweens: Array = []
var next_voice := 0
var walked := 0.0
var last_pos := Vector3.ZERO
var last_pick := -1

func setup(main: Main, a: Ant) -> void:
	m = main
	ant = a
	for i in range(1, 9):
		for ext in ["ogg", "wav"]:
			var path := "res://audio/grass_%d.%s" % [i, ext]
			if ResourceLoader.exists(path):
				sounds.append(load(path))
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.volume_db = -80.0
		add_child(p)
		players.append(p)
		tweens.append(null)
	last_pos = a.global_position

func _process(_delta: float) -> void:
	if ant == null or sounds.is_empty():
		return
	var pos := ant.global_position
	var step := Vector2(pos.x - last_pos.x, pos.z - last_pos.z).length()
	last_pos = pos
	if step > 3.0:
		return   # a teleport or respawn, not walking
	if not on_grass(pos):
		walked = 0.0
		return
	walked += step
	if walked >= STEP_EVERY:
		walked = 0.0
		play_one()

func on_grass(pos: Vector3) -> bool:
	if not ant.attached or ant.swimming or ant.riding != null:
		return false
	if m.terrain.ground_height(pos.x, pos.z) > pos.y + 1.5 or pos.y > m.terrain.ground_height(pos.x, pos.z) + 1.5:
		return false   # in a tunnel, or up on a rock or a plant
	if m.hiding != null and m.hiding.is_inside_bush(pos, 1.05):
		return false   # the bush rustle covers this
	return m.cover.has_grass(pos.x, pos.z)

func play_one() -> void:
	var pick := randi() % sounds.size()
	if sounds.size() > 1 and pick == last_pick:
		pick = (pick + 1) % sounds.size()
	last_pick = pick
	var stream := sounds[pick]
	var short := stream.get_length() < 0.6   # a single footfall: play all of it (it has its own fades)
	var length := stream.get_length() if short else randf_range(SLICE.x, SLICE.y)
	var start := 0.0 if short else randf() * maxf(0.0, stream.get_length() - length)
	var v := next_voice
	next_voice = (next_voice + 1) % players.size()
	var p := players[v]
	if tweens[v] != null and (tweens[v] as Tween).is_valid():
		(tweens[v] as Tween).kill()   # this voice is being reused: drop its old fade
	var loud := VOLUME_DB + (SPRINT_EXTRA_DB if ant.sprinting else 0.0) + randf_range(-2.0, 1.0)
	p.stream = stream
	p.pitch_scale = randf_range(0.85, 1.05)
	if short:
		p.volume_db = loud
		p.play()
		return
	p.volume_db = -60.0
	p.play(start)
	# Ease in, hold, ease out, stop: a soft brush with no click at either end.
	var t := p.create_tween()
	tweens[v] = t
	t.tween_property(p, "volume_db", loud, FADE_IN).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_interval(maxf(0.0, length - FADE_IN - FADE_OUT))
	t.tween_property(p, "volume_db", -60.0, FADE_OUT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t.tween_callback(p.stop)
