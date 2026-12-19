extends Node
## Each short tripod step layers three soft contacts with a trace of leaf texture.
## The audio is baked into the WAVs. Only timing, gain and pitch change at runtime.
## Plays whenever the ant walks on something (ground, bark, rock, tunnels); silent standing still,
## swimming, gliding, riding, and inside bushes (bush_rustle.gd has those). No files, no sound.

const VOLUME_DB := -24.0       # loudest stride. Closer to 0 is louder
const STRIDE := 0.8            # distance walked per stride (about 7 strides a second walking)
const MIN_GAP := 0.085         # never closer than this between strides, however fast you go
const VOICES := 3

var m: Main
var ant: Ant
var sounds: Array[AudioStream] = []
var players: Array[AudioStreamPlayer] = []
var next_voice := 0
var walked := 0.0
var since := 0.0
var last_pick := -1
var accent := false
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

func _physics_process(delta: float) -> void:
	if ant == null or sounds.is_empty():
		return
	since += delta
	var pos := ant.global_position
	var step := pos.distance_to(last_pos)
	last_pos = pos
	if step > 3.0 or step < 0.001 or not walking():
		walked = 0.0
		return   # a teleport or respawn, or not walking on anything
	walked = minf(walked + step, STRIDE * 1.5)
	if walked >= STRIDE and since >= MIN_GAP:
		walked -= STRIDE
		since = 0.0
		stride(step / delta)

func walking() -> bool:
	if not ant.attached or ant.detach_timer > 0.0 or ant.dash_time > 0.0 or ant.swimming or ant.riding != null:
		return false
	if m.hiding != null and m.hiding.is_inside_bush(ant.global_position, 1.05):
		return false   # the bush swish covers this
	return true

func stride(speed: float) -> void:
	var p := players[next_voice]
	next_voice = (next_voice + 1) % players.size()
	var pick := randi_range(0, sounds.size() - 1)
	if pick == last_pick and sounds.size() > 1:
		pick = (pick + randi_range(1, sounds.size() - 1)) % sounds.size()
	last_pick = pick
	p.stream = sounds[pick]
	var effort := clampf(speed / (Ant.SPEED * Ant.SPRINT_MULT), 0.0, 1.0)
	accent = not accent
	p.pitch_scale = lerpf(0.9, 1.08, effort) * randf_range(0.96, 1.04)
	p.volume_db = VOLUME_DB + lerpf(-6.0, 1.0, effort) + randf_range(-0.8, 0.8)
	if not accent:
		p.volume_db -= 1.4
	p.play()
