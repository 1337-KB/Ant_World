class_name Sleeping
extends Node

# Sleeping in a nest chamber (nest_chamber.gd) to pass the night.
# - Press E beside a chamber: it becomes your respawn point (you wake there after dying).
# - At dusk or at night you also lie down and sleep. While you sleep the sky runs RATE times faster, so
#   a night passes in under half a minute, and you heal a little. The rest of the world does not pause.
# - You cannot fall asleep with an enemy close by. You wake at dawn, when you press E or a move key,
#   when something hurts you, when an enemy comes close, or when a raid on your colony begins.
# - Hunger still goes down while you sleep, at half the usual rate for the time that passes.

const RATE := 25.0            # how much faster the sky runs while you sleep
const RANGE := 4.0            # how close to a chamber you must be to use it
const DANGER_RANGE := 20.0    # an enemy this close keeps you awake, or wakes you
const HEAL := 1.5             # health per second while asleep
const HUNGER_SHARE := 0.5     # share of normal hunger while asleep, for the time that passes

var m: Main
var asleep := false
var bed: Placeable = null           # the chamber you are sleeping in
var spawn_bed := Vector3.INF        # the chamber you last used, which is where you respawn
var last_health := 0.0
var check_t := 0.0
var keys_clear := false             # every wake key has been let go since you lay down
const WAKE_KEYS := [KEY_E, KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE]
var shade: ColorRect

func setup(main: Main) -> void:
	m = main
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	shade = ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.03, 0.0)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(shade)

# How fast the sky's clock runs this frame.
func time_rate() -> float:
	return RATE if asleep else 1.0

# Evening or night: late enough to go to bed.
func bedtime() -> bool:
	return m.atmos.night_creatures or (m.atmos.day_time > 0.44 and m.atmos.day_time < 0.75)

func is_chamber(n: Node) -> bool:
	var p := n as Placeable
	return p != null and is_instance_valid(p) and p.type == "nest_chamber" and not p.is_queued_for_deletion()

func nearest_chamber() -> Placeable:
	var best: Placeable = null
	var best_d := RANGE
	for node in Registry.of("placeables"):
		if not is_chamber(node):
			continue
		var d := (node as Placeable).global_position.distance_to(m.ant.global_position)
		if d < best_d:
			best_d = d
			best = node
	return best

# The nearest enemy within DANGER_RANGE, or null.
func danger() -> Creature:
	for node in Registry.of("creatures"):
		var c := node as Creature
		if c == null or not is_instance_valid(c) or not c.active or c.health <= 0.0:
			continue
		if not (c is Spider or c is Centipede or c is TermiteSoldier or c is RedAnt or c.is_boss):
			continue
		if c.global_position.distance_to(m.ant.global_position) < DANGER_RANGE:
			return c
	return null

func raid_on() -> bool:
	return (m.raids.state == Raids.State.WARNING or m.raids.state == Raids.State.ACTIVE) and m.raids.near_home()

# E: use the chamber you are next to. Returns true if E was used here. (While you sleep the ant's
# controls are locked, so E and the move keys are watched in _process instead.)
func try_use() -> bool:
	if asleep:
		return true
	var c := nearest_chamber()
	if c == null:
		return false
	spawn_bed = c.global_position
	if not bedtime():
		m.show_message("This nest chamber is now your respawn point. Come back at dusk to sleep through the night.")
		return true
	if danger() != null or raid_on():
		m.show_message("You can't sleep with enemies nearby. (This chamber is still your respawn point.)")
		return true
	sleep_in(c)
	return true

func sleep_in(c: Placeable) -> void:
	if m.travel.gliding:
		m.travel.stop_glide()
	bed = c
	asleep = true
	keys_clear = false
	last_health = m.ant.health
	var size: Vector3 = Crafting.RECIPES["nest_chamber"]["size"]
	var spot := c.global_transform * (NestChamber.SLEEP_SPOT + Vector3(0, -size.y * 0.5, 0))
	m.ant.global_position = spot
	m.ant.velocity = Vector3.ZERO
	m.ant.momentum = 0.0
	# Lie facing the doorway.
	var out := c.global_transform.basis.z
	m.ant.basis = Basis.looking_at(-Vector3(out.x, 0.0, out.z).normalized(), Vector3.UP)
	m.show_message("You curl up in the nest chamber and sleep. [E] or a move key to get up. It is your respawn point now.")

func wake(why: String) -> void:
	if not asleep:
		return
	asleep = false
	bed = null
	m.show_message(why)

func _process(delta: float) -> void:
	var target := 0.55 if asleep else 0.0
	shade.color.a = move_toward(shade.color.a, target, delta * 0.8)
	if not asleep:
		return
	var ant := m.ant
	if not is_chamber(bed) or ant.health <= 0.0:
		wake("You wake up.")
		return
	if ant.health < last_health - 0.01:
		wake("Something hurt you. You wake with a start!")
		return
	# Any wake key gets you up, once the keys you were holding when you lay down have been let go.
	var held := false
	for k in WAKE_KEYS:
		if Settings.held(k):
			held = true
	if not held:
		keys_clear = true
	elif keys_clear:
		wake("You get up.")
		return
	# Rest: heal a little, and grow hungry at half the normal rate for the hours that pass.
	ant.health = minf(ant.max_health, ant.health + HEAL * delta)
	ant.fullness = maxf(1.0, ant.fullness - Ant.FULL_MAX / Main.DAY_LENGTH * (RATE - 1.0) * HUNGER_SHARE * delta)
	last_health = ant.health
	ant.velocity = Vector3.ZERO
	check_t -= delta
	if check_t <= 0.0:
		check_t = 0.5
		if raid_on():
			wake("You wake to the sound of digging. Your colony is being raided!")
			return
		var d := danger()
		if d != null:
			wake("Something is coming. You wake up!")
			return
	if not m.atmos.night_creatures and m.atmos.day_time < 0.4:
		m.upgrades.on_slept_night()
		wake("Morning. You slept through the night.")

# Where to respawn, if your chamber still stands: just inside it. Vector3.INF if not.
func respawn_spot() -> Vector3:
	if spawn_bed == Vector3.INF:
		return Vector3.INF
	for node in Registry.of("placeables"):
		if is_chamber(node) and (node as Placeable).global_position.distance_to(spawn_bed) < 0.5:
			var c := node as Placeable
			var size: Vector3 = Crafting.RECIPES["nest_chamber"]["size"]
			return c.global_transform * (NestChamber.SLEEP_SPOT + Vector3(0, -size.y * 0.5 + 0.3, 0))
	# Saved but its ground is not loaded yet: trust it.
	if m.save != null:
		for t in m.save.pending_things:
			if t.get("kind", "") == "placeable" and t.get("type", "") == "nest_chamber" and (t["xf"] as Transform3D).origin.distance_to(spawn_bed) < 0.5:
				return spawn_bed + Vector3.UP * 0.5
	spawn_bed = Vector3.INF   # it is gone
	return Vector3.INF
