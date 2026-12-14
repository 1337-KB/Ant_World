class_name MoundDefense
extends RefCounted

# How a termite mound defends itself, so a raid can be read and outplayed. Its state lives in the colony
# as col["defense"]; the termites read and change it (termite_soldier.gd, termite_worker.gd,
# termite_queen.gd), and managers/mound_raid.gd shows it on the HUD.
#
#   calm      Guards keep their posts (handed out in a fixed order) and walk fixed rounds; the royal guard
#             stands by the queen. A soldier that finds you drums the alarm with its head for DRUM_TIME
#             first: kill it before it finishes and the rest never hear. Workers that see you run to
#             warn the nearest soldier, which then drums.
#   alarm     The RESPONDERS soldiers nearest (by the tunnels) to where the alarm began hunt you, feeling
#             where you are through the mound, and the queen lays a soldier every EMERGENCY_INTERVAL.
#   lockdown  After LOCKDOWN_AFTER of alarm, the royal guard closes ranks in the queen's antechamber,
#             facing the way in.
#   Once no soldier has seen you for CALM_AFTER, the mound settles back to calm.
#
# Soldiers see only what is in front of their heads (and feel you right behind them). Their heads are
# armoured: blows from the front do half damage, from behind 1.5 times, and on a soldier that had not
# noticed you 2.5 times for SURPRISE_TIME after the first blow; killed before it drums, it dies without a sound.
# Nurseries can be spoiled with acid: each one spoiled slows the queen's laying, and with every one gone
# she has no brood left to raise.

enum Stage { CALM, ALARM, LOCKDOWN }

const DRUM_TIME := 3.0
const RESPONDERS := 3
const HUNT_RANGE := 70.0          # hunters feel you through the mound this far away
const LOCKDOWN_AFTER := 60.0
const CALM_AFTER := 30.0
const EMERGENCY_INTERVAL := 8.0
const EMERGENCY_EXTRA := 4        # soldiers she may lay beyond her usual number while the alarm sounds
# terrain.gd's guard posts: 0 inside the door, 1 the great hall, 2 the antechamber, 3 and 4 beside the
# queen, then a few rooms on the way down. Soldiers fill them in this order; 2 to 4 are the royal guard.
const FILL_ORDER := [0, 2, 1, 3, 5, 6, 7, 4]
const ROYAL_POSTS := [2, 3, 4]
const ROUND_REACH := 14.0         # how far from its post a guard's round goes
const FRONT_MULT := 0.5
const BACK_MULT := 1.5
const AMBUSH_MULT := 2.5
const SURPRISE_TIME := 1.0        # a soldier caught unawares takes this long to turn: ambush blows until then
const ARMOUR_REACH := 20.0        # a blow while you are this close is yours to aim (fire and traps hit evenly)
const SABOTAGE_TIME := 2.5        # seconds of acid spray that spoil a nursery's eggs
# Where the royal guard stands at lockdown, as (across, toward the way in) from the antechamber's floor.
const HOLD_SPOTS := [Vector2(0.0, 1.6), Vector2(-1.8, 1.4), Vector2(1.8, 1.4), Vector2(-0.9, -0.2), Vector2(0.9, -0.2), Vector2(0.0, -1.2)]
# Rooms where an outsider wearing termite scent is found out (mound_raid.gd), and why.
const RESTRICTED := {
	"royal": "the royal guard know every termite allowed near the queen",
	"antechamber": "the royal guard know every termite allowed near the queen",
	"nursery": "the nurses never let a stranger near the eggs",
	"sealed": "nobody ever comes into a sealed room",
}

static var time_offset := 0.0     # tests move the clock on with this

static func now() -> float:
	return Time.get_ticks_msec() / 1000.0 + time_offset

static func state(col: Dictionary) -> Dictionary:
	if not col.has("defense"):
		col["defense"] = {"stage": Stage.CALM, "alarm_at": -INF, "last_seen": -INF, "hunters": [], "spoiled": {}}
	return col["defense"]

# A real mound, with tunnels. Night raiders carry a stand-in colony without them and keep simpler ways.
static func is_mound(col: Dictionary) -> bool:
	return col.has("prims")

# The living mound whose grounds p is on (within `reach` of its edge), from those already made, or {}.
static func colony_near(mound_cells: Dictionary, p: Vector3, reach: float) -> Dictionary:
	var cell := Vector2i(floori(p.x / Main.MOUND_CELL), floori(p.z / Main.MOUND_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var col: Dictionary = mound_cells.get(cell + Vector2i(dx, dz), {})
			if col.is_empty() or col.get("dead", false) or not is_mound(col):
				continue
			if Vector2(p.x - float(col["x"]), p.z - float(col["z"])).length() < float(col["R"]) + reach:
				return col
	return {}

static func stage(col: Dictionary) -> int:
	return int(state(col)["stage"])

static func alarmed(col: Dictionary) -> bool:
	return stage(col) != Stage.CALM

# Moves the alarm on: into lockdown once it has gone on long enough, and back to calm once you are lost.
static func tick(col: Dictionary, t: float) -> void:
	var d := state(col)
	if int(d["stage"]) == Stage.CALM:
		return
	if t - float(d["last_seen"]) > CALM_AFTER:
		d["stage"] = Stage.CALM
		(d["hunters"] as Array).clear()
	elif int(d["stage"]) == Stage.ALARM and t - float(d["alarm_at"]) > LOCKDOWN_AFTER:
		d["stage"] = Stage.LOCKDOWN

# The alarm has been drummed (or the queen hurt) at `at`: the soldiers nearest to it set off to hunt you.
static func raise_alarm(col: Dictionary, at: Vector3, t: float) -> void:
	var d := state(col)
	d["last_seen"] = t
	if int(d["stage"]) != Stage.CALM:
		return
	d["stage"] = Stage.ALARM
	d["alarm_at"] = t
	var near: Array = []
	for s: TermiteSoldier in soldiers_of(col):
		if not s.royal:
			near.append([MoundNav.walk_dist(col, s.global_position, at), s.get_instance_id()])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	var hunters: Array = []
	for k in mini(RESPONDERS, near.size()):
		hunters.append(near[k][1])
	d["hunters"] = hunters

# A soldier has you in sight: the alarm does not settle while any of them do.
static func saw_ant(col: Dictionary, t: float) -> void:
	state(col)["last_seen"] = t

static func is_hunter(col: Dictionary, s: Node) -> bool:
	return (state(col)["hunters"] as Array).has(s.get_instance_id())

# Puts a soldier on the hunt: one that found you itself, or a new one laid to make up the numbers.
static func enlist(col: Dictionary, s: Node) -> void:
	var hunters: Array = state(col)["hunters"]
	if not hunters.has(s.get_instance_id()):
		hunters.append(s.get_instance_id())

static func hunters_alive(col: Dictionary) -> int:
	var n := 0
	for s: TermiteSoldier in soldiers_of(col):
		if is_hunter(col, s):
			n += 1
	return n

static func soldiers_of(col: Dictionary) -> Array:
	var out: Array = []
	for c in Registry.of("creatures"):
		var s := c as TermiteSoldier
		if s != null and not s.dead and s.health > 0.0 and is_same(s.colony, col):
			out.append(s)
	return out

static func nearest_soldier(col: Dictionary, p: Vector3) -> TermiteSoldier:
	var best: TermiteSoldier = null
	var best_d := INF
	for s: TermiteSoldier in soldiers_of(col):
		var d := s.global_position.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = s
	return best

# The shortest time any soldier of this colony has left on its drumming, or INF when none is drumming.
static func drum_left(col: Dictionary) -> float:
	var best := INF
	for s: TermiteSoldier in soldiers_of(col):
		if s.state == TermiteSoldier.State.DRUM:
			best = minf(best, s.drum_left)
	return best

# ---------- Guard posts and rounds ----------

# The post a new soldier keeps, and how many soldiers already keep it: [post, slot].
static func next_post(col: Dictionary) -> Array:
	var posts: Array = col.get("posts", [])
	var count := {}
	for s: TermiteSoldier in soldiers_of(col):
		count[s.post] = int(count.get(s.post, 0)) + 1
	var best := 0
	var best_n := -1
	for p: int in FILL_ORDER:
		if p >= posts.size():
			continue
		var n := int(count.get(p, 0))
		if best_n < 0 or n < best_n:
			best_n = n
			best = p
	return [best, maxi(best_n, 0)]

static func is_royal_post(col: Dictionary, post: int) -> bool:
	return ROYAL_POSTS.has(post) and (col.get("posts", []) as Array).size() > 4

# A guard's round: its post and up to three tunnel points near it, taken in turn round the post. The
# same post always gets the same round, so you can watch a guard go round once and know its way.
static func round_for(col: Dictionary, home: Vector3, post: int) -> Array:
	var near: Array = []
	for q: Vector3 in MoundNav.nav(col)["pts"]:
		var d := q.distance_to(home)
		if d > 4.0 and d < ROUND_REACH and absf(q.y - home.y) < 4.0:
			near.append(q)
	near.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return atan2(a.z - home.z, a.x - home.x) < atan2(b.z - home.z, b.x - home.x))
	var out: Array = [home]
	var n := mini(3, near.size())
	for k in n:
		out.append(near[(post * 2 + k * near.size() / n) % near.size()])
	return out

# Where a royal guard stands at lockdown: in a line across the antechamber, facing the way in.
# Returns [where, facing].
static func hold_spot(col: Dictionary, s: Node) -> Array:
	var posts: Array = col.get("posts", [])
	var ante: Vector3 = posts[2] if posts.size() > 2 else Vector3(col["queen_pos"])
	var door := door_dir(col, ante)
	var side := door.cross(Vector3.UP).normalized()
	var guards: Array = []
	for g: TermiteSoldier in soldiers_of(col):
		if g.royal:
			guards.append(g)
	guards.sort_custom(func(a: Node, b: Node) -> bool: return a.get_instance_id() < b.get_instance_id())
	var o: Vector2 = HOLD_SPOTS[maxi(0, guards.find(s)) % HOLD_SPOTS.size()]
	return [ante + side * o.x + door * o.y, door]

# The way into the antechamber from the rest of the mound, level, worked out once.
static func door_dir(col: Dictionary, ante: Vector3) -> Vector3:
	var d := state(col)
	if d.has("door"):
		return d["door"]
	var dir := Vector3.ZERO
	for p: Vector3 in MoundNav.route(col, ante, Vector3(col.get("hall", col["center"]))):
		var flat := Vector3(p.x - ante.x, 0.0, p.z - ante.z)
		if flat.length() > 3.0:
			dir = flat.normalized()
			break
	if dir == Vector3.ZERO:
		var c: Vector3 = col["center"]
		dir = Vector3(c.x - ante.x, 0.0, c.z - ante.z).normalized()
	d["door"] = dir
	return dir

# ---------- Armour ----------

# How much of a blow gets through a soldier's armour, from where the ant stands.
static func armour_mult(facing: Vector3, up: Vector3, me: Vector3, from: Vector3, aware: bool) -> float:
	if not aware:
		return AMBUSH_MULT
	var to := from - me
	to -= up * to.dot(up)
	var ahead := facing - up * facing.dot(up)
	if to.length() < 0.05 or ahead.length() < 0.05:
		return 1.0
	var c := ahead.normalized().dot(to.normalized())
	if c > 0.5:
		return FRONT_MULT   # within 60 degrees of straight ahead: the head takes it
	if c < -0.5:
		return BACK_MULT
	return 1.0

# A word over a soldier when a blow lands on its armour, its back or an unaware soldier, rising and fading.
static func popup(s: Node3D, mult: float) -> void:
	var words := ""
	var colour := Color.WHITE
	if mult >= AMBUSH_MULT:
		words = "AMBUSH ×2.5"
		colour = Color(1.0, 0.84, 0.3)
	elif mult >= BACK_MULT:
		words = "SOFT BACK ×1.5"
		colour = Color(1.0, 0.62, 0.3)
	elif mult <= FRONT_MULT:
		words = "ARMOURED ×½"
		colour = Color(0.78, 0.78, 0.8)
	var parent := s.get_parent()
	if words == "" or parent == null or not s.is_inside_tree():
		return
	var l := Label3D.new()
	l.text = words
	l.modulate = colour
	l.font_size = 40
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	parent.add_child(l)   # beside the soldier, so it stays if the blow kills it
	l.global_position = s.global_position + Vector3(0, 2.0, 0)
	var tw := l.create_tween()
	tw.tween_property(l, "position", l.position + Vector3(0, 1.2, 0), 0.9)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.3)
	tw.tween_callback(l.queue_free)

# ---------- Rooms and nurseries ----------

# The room a point is in (its index in the colony's chambers), or -1. A bigger reach finds a room you are
# about to walk into.
static func room_at(col: Dictionary, p: Vector3, reach: float = 1.15) -> int:
	var chs: Array = col.get("chambers", [])
	for i in chs.size():
		var c: Vector3 = chs[i]["c"]
		var r: Vector3 = chs[i]["r"]
		if Vector3((p.x - c.x) / r.x, (p.y - c.y) / r.y, (p.z - c.z) / r.z).length() < reach:
			return i
	return -1

static func room_role(col: Dictionary, i: int) -> String:
	return String(col["chambers"][i]["role"]) if i >= 0 else ""

# Why an outsider is found out in the room at p, or "" when it is a room anyone may walk through.
static func restricted(col: Dictionary, p: Vector3, reach: float = 1.15) -> String:
	return String(RESTRICTED.get(room_role(col, room_at(col, p, reach)), ""))

static func nurseries(col: Dictionary) -> Array:
	var out: Array = []
	var chs: Array = col.get("chambers", [])
	for i in chs.size():
		if String(chs[i]["role"]) == "nursery":
			out.append(i)
	return out

static func is_spoiled(col: Dictionary, i: int) -> bool:
	return (state(col)["spoiled"] as Dictionary).has(i)

static func spoil(col: Dictionary, i: int) -> void:
	state(col)["spoiled"][i] = true

static func spoiled_list(col: Dictionary) -> Array:
	return (state(col)["spoiled"] as Dictionary).keys()

static func spoiled_count(col: Dictionary) -> int:
	return (state(col)["spoiled"] as Dictionary).size()

static func all_spoiled(col: Dictionary) -> bool:
	var ns := nurseries(col)
	return not ns.is_empty() and spoiled_count(col) >= ns.size()

# Seconds between the queen's eggs: quicker during an alarm, slower for every nursery spoiled, and never
# again once they all are.
static func lay_interval(col: Dictionary, usual: float) -> float:
	if all_spoiled(col):
		return INF
	return (EMERGENCY_INTERVAL if alarmed(col) else usual) * (1.0 + float(spoiled_count(col)))

static func soldier_cap(col: Dictionary, usual: int) -> int:
	return usual + (EMERGENCY_EXTRA if alarmed(col) else 0)
