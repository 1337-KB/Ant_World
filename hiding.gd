class_name Hiding
extends Node

# Hiding in bushes. Stand inside a bush and stay quiet, and creatures that are not right next to you
# lose sight of you: they cannot start a chase, and the ones already chasing give up and wander off.
# You are given away by sprinting, attacking, digging, spraying acid or getting hurt, and by anything
# that gets within REVEAL_DIST of you, because that close it can smell or feel you.

const REVEAL_DIST := 3.0     # creatures this close still find you
const CHECK_EVERY := 0.15
const INSIDE_FRACTION := 0.8 # how far toward the middle of the bush you must be (fraction of its radius)
const NOISE_TIME := 2.5      # seconds you stay visible after a noisy action
const BUSH_RADIUS := {20: 0.95, 21: 0.8, 27: 1.7}   # horizontal radius of each bush kind, at scale 1 (see flora.gd)
const BUSH_HEIGHT := 1.8     # how high above the ground you can be and still count as inside

var m: Main
var ant: Ant
var timer := 0.0
var noisy_until := 0.0
var last_health := 0.0
var in_bush := false

func setup(main: Main, a: Ant) -> void:
	m = main
	ant = a
	last_health = a.health

func now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _process(delta: float) -> void:
	if ant == null or m == null:
		return
	# Things that give you away are noticed every frame; the bush search runs a few times a second.
	var t := now()
	if ant.health < last_health - 0.01:
		noisy_until = t + NOISE_TIME
	last_health = ant.health
	if ant.sprinting or m.dig.dig_lock == false and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			or Input.is_key_pressed(KEY_G) or Input.is_key_pressed(KEY_H):
		noisy_until = t + NOISE_TIME
	timer -= delta
	if timer > 0.0:
		return
	timer = CHECK_EVERY
	var inside := is_inside_bush(ant.global_position)
	var quiet := t >= noisy_until
	var now_hidden := inside and quiet and ant.global_position.y > -1000.0
	if inside and not in_bush:
		m.show_message("You are in a bush. Stay quiet and creatures farther than %d away lose track of you." % int(REVEAL_DIST))
	elif in_bush and not inside:
		m.show_message("You left the bush.")
	in_bush = inside
	ant.hidden = now_hidden

# Is this point inside any bush? Looks at the single plants first, then the batches of bushes.
# frac: how far toward the middle counts (INSIDE_FRACTION to hide; about 1 just to be touching it).
func is_inside_bush(p: Vector3, frac: float = INSIDE_FRACTION) -> bool:
	for b in Registry.of("bushes"):
		if not is_instance_valid(b):
			continue   # already freed: check before casting, or Godot reports a cast of a freed object
		var root := b as Node3D
		if root == null:
			continue
		if root.get_child_count() > 0:
			var leaf := root.get_child(0) as Node3D
			if leaf != null and not leaf.visible:
				continue   # burned away
		var r := float(root.get_meta("bush_r", 1.5))
		if covers(root.global_position, r, p, frac):
			return true
	var flat := Vector2(p.x, p.z)
	for d in m.stream.decor_sets:
		var species: int = int(d.get("species", -1))
		if not BUSH_RADIUS.has(species):
			continue
		var rect: Rect2 = d["rect"]
		if not rect.grow(4.0).has_point(flat):
			continue
		var mm_obj: Variant = d["mm"]
		if not is_instance_valid(mm_obj):
			continue
		var mm: MultiMesh = mm_obj
		var pos: Array = d["pos"]
		var hid: Array = d["hidden"]
		var base_r: float = float(BUSH_RADIUS[species])
		for i in pos.size():
			if int(hid[i]) != 0:
				continue
			var bp: Vector3 = pos[i]
			if absf(bp.x - p.x) > 3.5 or absf(bp.z - p.z) > 3.5:
				continue
			var sc := mm.get_instance_transform(i).basis.get_scale().x
			if covers(bp, base_r * sc, p, frac):
				return true
	return false

func covers(centre: Vector3, radius: float, p: Vector3, frac: float = INSIDE_FRACTION) -> bool:
	var dx := p.x - centre.x
	var dz := p.z - centre.z
	if dx * dx + dz * dz > radius * frac * radius * frac:
		return false
	var dy := p.y - centre.y
	return dy > -1.0 and dy < BUSH_HEIGHT * maxf(1.0, radius * 0.6)
