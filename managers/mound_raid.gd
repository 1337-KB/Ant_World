class_name MoundRaid
extends Node

# Raiding a termite mound. The mound's own rules (guard rounds, the drummed alarm, armour, lockdown) are in
# creatures/termites/mound_defense.gd; this is your side of it:
#
#   The HUD    At a living mound, lines under the controls show how it stands: calm, a soldier drumming the
#              alarm and how long you have to silence it, the alarm (how many soldiers hunt you, how long
#              until lockdown, how long out of sight until it calms down) or lockdown; which way and how deep
#              the queen is; and how many of its nurseries are spoiled. A message marks each turn of a raid.
#   Disguise   Termite scent, which workers leave behind when they die, masks your own: wear it (Shift+Z) and
#              for DISGUISE_TIME termites take you for one of their own. Anything no termite would do gives
#              you away at once: attacking, spraying acid, lighting a fire, throwing, digging, running past a
#              soldier, or walking into a room only the colony's own may enter (the royal cell and its
#              antechamber, a nursery, a sealed room).
#   Sabotage   Spray acid in a nursery for MoundDefense.SABOTAGE_TIME and its eggs spoil: the queen lays more
#              slowly for every nursery spoiled, and not at all once they all are.
#   Trails     While you smell (Z) at a mound, scent.gd draws the way through the tunnels to the queen and to
#              the nearest nursery that is not spoiled yet (trails() and trail()).

const NEAR := 40.0              # this far outside a mound's edge, you are at the mound
const SCAN := 0.5               # seconds between looking for the mound you are at
const DISGUISE_TIME := 30.0
const RUN_NEAR := 8.0           # running this close to a soldier gives you away
const WATCH_RANGE := 15.0       # a soldier this close that is after you and can see you leaves no time to put scent on
const WARN_REACH := 1.8         # a forbidden room this close (in room sizes) is pointed out before you walk in
const TRAIL_START := 1.5        # a trail starts this far along the way from you...
const TRAIL_REACH := 30.0       # ...and shows this much of the way
const QUEEN_SCENT := Color(1.0, 0.6, 0.15)
const BROOD_SCENT := Color(1.0, 0.95, 0.8)
const ROOM_NAMES := {"royal": "the royal cell", "antechamber": "the queen's antechamber", "nursery": "a nursery", "sealed": "a sealed room"}

var m: Main
var col: Dictionary = {}        # the living mound you are at, or {}
var scan_t := 0.0
var progress := {}              # nursery (room index) -> seconds of acid on its eggs, while you stay at this mound
var nursery_here := -1          # a nursery that is not spoiled yet, that you are in or spraying
var last_col: Dictionary = {}
var last_stage: int = MoundDefense.Stage.CALM
var was_drumming := false
var text := ""
var text_t := 0.0

func setup(main: Main) -> void:
	m = main
	m.ant.attack_landed.connect(func(_defeated: bool) -> void: loud("you attacked"))
	m.ant.died.connect(func() -> void: m.ant.disguise = 0.0)

func _process(delta: float) -> void:
	if m == null or m.ant == null:
		return
	scan_t -= delta
	if scan_t <= 0.0:
		scan_t = SCAN
		var found := MoundDefense.colony_near(m.terrain.mound_cells, m.ant.global_position, NEAR)
		if not is_same(found, col):
			progress.clear()
		col = found
	if not col.is_empty() and col.get("dead", false):
		col = {}
	if m.ant.disguise > 0.0:
		m.ant.disguise -= delta
		if m.ant.disguise <= 0.0:
			m.ant.disguise = 0.0
			m.show_message("Your termite scent has worn off. Termites know you for an ant again.")
		else:
			watch_cover()
	nursery_here = -1
	if not col.is_empty():
		MoundDefense.tick(col, MoundDefense.now())
		announce()
		sabotage(delta)
	text_t -= delta
	if text_t <= 0.0:
		text_t = 0.15
		text = make_text()

# ---------- Termite scent ----------

# Shift+Z: rub on termite scent.
func use_scent() -> void:
	var have := int(m.ant.inventory.get("scent", 0))
	if have <= 0:
		m.show_message("You have no termite scent. Termite workers leave some behind when they die.")
	elif m.ant.disguise > 0.0:
		m.show_message("You are already wearing termite scent: %d seconds left." % ceili(m.ant.disguise))
	elif watched():
		m.show_message("A soldier is watching you. Get out of its sight before you put on termite scent.")
	else:
		m.ant.inventory["scent"] = have - 1
		m.ant.disguise = DISGUISE_TIME
		text_t = 0.0
		m.show_message("You rub on termite scent: for %d seconds termites take you for one of their own. Attacking, acid, fire, throwing, digging, running past soldiers, and the royal rooms, nurseries and sealed rooms give you away." % int(DISGUISE_TIME))

# A soldier close by that is after you and can see you.
func watched() -> bool:
	for c in Registry.of("creatures"):
		var s := c as TermiteSoldier
		if s == null or s.dead or s.health <= 0.0:
			continue
		if s.state not in [TermiteSoldier.State.CHASE, TermiteSoldier.State.ATTACK, TermiteSoldier.State.WINDUP, TermiteSoldier.State.DRUM]:
			continue
		if s.global_position.distance_to(m.ant.global_position) < WATCH_RANGE and s.can_see_ant():
			return true
	return false

# Something no termite would do (abilities.gd, digging.gd and your attacks call this). At a mound it gives
# you away.
func loud(why: String) -> void:
	if m.ant.disguise > 0.0 and not col.is_empty():
		give_away(why)

func give_away(why: String) -> void:
	m.ant.disguise = 0.0
	text_t = 0.0
	m.show_message("Your termite scent is no use now: %s. Termites know you for an ant again." % why)

# While you wear termite scent at a mound: rooms no outsider may enter, and running past a soldier.
func watch_cover() -> void:
	if col.is_empty():
		return
	var p := m.ant.global_position
	var role := MoundDefense.room_role(col, MoundDefense.room_at(col, p))
	if MoundDefense.RESTRICTED.has(role):
		give_away("you walked into %s, and %s" % [ROOM_NAMES[role], MoundDefense.RESTRICTED[role]])
		return
	if m.ant.sprinting:
		var s := MoundDefense.nearest_soldier(col, p)
		if s != null and s.global_position.distance_to(p) < RUN_NEAR:
			give_away("you ran past a soldier, and termites never run")

# ---------- Spoiling nurseries ----------

# Acid sprayed in a nursery spoils its eggs, a little at a time.
func sabotage(delta: float) -> void:
	var room := MoundDefense.room_at(col, m.ant.global_position)
	if not whole_nursery(room) and m.abilities.spray_on and m.abilities.spray_hit != Vector3.INF:
		room = MoundDefense.room_at(col, m.abilities.spray_hit)
	if not whole_nursery(room):
		return
	nursery_here = room
	if not m.abilities.spray_on:
		return
	progress[room] = float(progress.get(room, 0.0)) + delta
	if float(progress[room]) >= MoundDefense.SABOTAGE_TIME:
		spoil(room)

func whole_nursery(room: int) -> bool:
	return MoundDefense.room_role(col, room) == "nursery" and not MoundDefense.is_spoiled(col, room)

func spoil(room: int) -> void:
	MoundDefense.spoil(col, room)
	progress.erase(room)
	nursery_here = -1
	text_t = 0.0
	var at := MoundLife.floor_of(null, col["chambers"][room])
	var eggs = (col.get("egg_nodes", {}) as Dictionary).get(room)
	if is_instance_valid(eggs):
		at = (eggs as Node3D).global_position
		(eggs as Node).queue_free()
	Effects.death_puff(m, at + Vector3(0, 0.4, 0), 2.0)
	var total := MoundDefense.nurseries(col).size()
	var done := MoundDefense.spoiled_count(col)
	if MoundDefense.all_spoiled(col):
		m.show_message("Every nursery is spoiled (%d of %d). The queen has no brood left to raise: no more termites will come." % [done, total])
	else:
		m.show_message("Nursery spoiled (%d of %d). The queen lays more slowly now: one termite every %d seconds instead of %d." \
				% [done, total, int(TermiteQueen.SPAWN_INTERVAL * (1 + done)), int(TermiteQueen.SPAWN_INTERVAL * done)])

# ---------- What the raid shows ----------

# A message for each turn the raid takes at the mound you are at.
func announce() -> void:
	var stage := MoundDefense.stage(col)
	var drumming := MoundDefense.drum_left(col) < INF
	if is_same(col, last_col):
		if stage != last_stage:
			text_t = 0.0
			match stage:
				MoundDefense.Stage.ALARM:
					var lay := MoundDefense.lay_interval(col, TermiteQueen.SPAWN_INTERVAL)
					var brood := "the queen has no brood left to send" if lay == INF else "the queen lays a soldier every %d seconds" % int(lay)
					m.show_message("The alarm is up! The %d soldiers nearest to it are hunting you through the tunnels, and %s. Stay out of their sight for %d seconds and it dies down." \
							% [MoundDefense.hunters_alive(col), brood, int(MoundDefense.CALM_AFTER)])
				MoundDefense.Stage.LOCKDOWN:
					m.show_message("Lockdown: the royal guard has closed ranks in the queen's antechamber, armoured heads toward the way in. Their backs are soft.")
				MoundDefense.Stage.CALM:
					m.show_message("The mound has calmed down. The soldiers go back to their rounds.")
		elif drumming and not was_drumming:
			text_t = 0.0
			m.show_message("A soldier has found you and is drumming the alarm! Kill it within %d seconds and nobody hears." % int(MoundDefense.DRUM_TIME))
		elif was_drumming and not drumming and stage == MoundDefense.Stage.CALM:
			m.show_message("Silenced before it could raise the alarm. The rest of the mound heard nothing.")
	last_col = col
	last_stage = stage
	was_drumming = drumming

# The lines the HUD shows at a mound and while you wear termite scent (game_hud.gd).
func hud_text() -> String:
	return text

func make_text() -> String:
	var lines := PackedStringArray()
	if m.ant.disguise > 0.0:
		var line := "TERMITE SCENT %ds: termites take you for one of their own" % ceili(m.ant.disguise)
		if not col.is_empty():
			var ahead := MoundDefense.room_role(col, MoundDefense.room_at(col, m.ant.global_position, WARN_REACH))
			if MoundDefense.RESTRICTED.has(ahead):
				line += "   CAREFUL: %s is just ahead, and walking in gives you away" % ROOM_NAMES[ahead]
		lines.append(line)
	if col.is_empty():
		return "\n".join(lines)
	var t := MoundDefense.now()
	var d := MoundDefense.state(col)
	var calm_in := maxi(0, ceili(MoundDefense.CALM_AFTER - (t - float(d["last_seen"]))))
	var drum := MoundDefense.drum_left(col)
	match MoundDefense.stage(col):
		MoundDefense.Stage.ALARM:
			var lock_in := maxi(0, ceili(MoundDefense.LOCKDOWN_AFTER - (t - float(d["alarm_at"]))))
			lines.append("MOUND ALARM: %d soldiers hunting you   lockdown in %ds   calms after %ds out of sight" % [MoundDefense.hunters_alive(col), lock_in, calm_in])
		MoundDefense.Stage.LOCKDOWN:
			lines.append("LOCKDOWN: the royal guard holds the antechamber   calms after %ds out of sight" % calm_in)
		_:
			if drum < INF:
				lines.append("A SOLDIER IS DRUMMING THE ALARM: kill it within %.1fs and nobody hears" % drum)
			else:
				lines.append("Termite mound: calm")
	var here := m.ant.global_position
	var q: Vector3 = col["queen_pos"]
	var flat := Vector2(q.x - here.x, q.z - here.z)
	var depth := here.y - q.y
	var where := "%d units %s" % [roundi(flat.length()), m.progression.compass(flat)] if flat.length() > 3.0 else "right here"
	var level := "%d down" % roundi(depth) if depth > 2.0 else ("%d up" % roundi(-depth) if depth < -2.0 else "on your level")
	var ward := " (warded)" if col.get("great", false) and TermiteQueen.ward_up else ""
	lines.append("Queen%s: %s, %s   Nurseries spoiled: %d of %d" % [ward, where, level, MoundDefense.spoiled_count(col), MoundDefense.nurseries(col).size()])
	if nursery_here >= 0:
		lines.append("NURSERY: [Hold G] spray acid on the eggs to spoil them   %d%%" % roundi(100.0 * float(progress.get(nursery_here, 0.0)) / MoundDefense.SABOTAGE_TIME))
	return "\n".join(lines)

# ---------- Scent trails (scent.gd) ----------

# Where the trails lead while you smell at a mound: [place, colour] for the queen, and for the nearest
# nursery that is not spoiled yet.
func trails() -> Array:
	if col.is_empty():
		return []
	var out: Array = [[Vector3(col["queen_pos"]), QUEEN_SCENT]]
	var best := -1
	var best_d := INF
	for i: int in MoundDefense.nurseries(col):
		if MoundDefense.is_spoiled(col, i):
			continue
		var dist := (col["chambers"][i]["c"] as Vector3).distance_to(m.ant.global_position)
		if dist < best_d:
			best_d = dist
			best = i
	if best >= 0:
		out.append([Vector3(col["chambers"][best]["c"]), BROOD_SCENT])
	return out

# The way from you to `to` through the tunnels (in by the door when you are outside), from TRAIL_START to
# TRAIL_REACH along it, far end first.
func trail(to: Vector3) -> PackedVector3Array:
	if col.is_empty():
		return PackedVector3Array()
	var here := m.ant.global_position + Vector3(0, 0.6, 0)
	var way: Array
	if MoundNav.inside(col, here):
		way = MoundNav.route(col, here, to)
		if way.size() >= 2 and here.distance_to(way[1]) < (way[0] as Vector3).distance_to(way[1]):
			way.pop_front()   # the nearest tunnel point is behind you: go straight on
	else:
		way = [Vector3(col["entrance_out"])] + MoundNav.route(col, col["entrance_in"], to)
	return cut_way(here, way, TRAIL_START, TRAIL_REACH)

# The part of the way from `from` through `way` between `start` and `reach` along it, far end first.
static func cut_way(from: Vector3, way: Array, start: float, reach: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var walked := 0.0
	var prev := from
	for p: Vector3 in way:
		var seg := prev.distance_to(p)
		if seg > 0.001:
			var s0 := clampf(start - walked, 0.0, seg)
			var s1 := clampf(reach - walked, 0.0, seg)
			if s1 > s0:
				var a := prev.lerp(p, s0 / seg)
				if out.is_empty() or out[out.size() - 1].distance_to(a) > 0.01:
					out.append(a)
				out.append(prev.lerp(p, s1 / seg))
			walked += seg
		prev = p
		if walked >= reach:
			break
	out.reverse()
	return out
