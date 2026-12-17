extends CanvasLayer
## The field journal (opened from the Esc menu). A notebook open on two pages, in the same aged paper and ink as the
## goals sheet, with two tabs: Creatures and Plants (A and D switch). Everything you come near gets
## an entry with an ink sketch and field notes. Beat enough of a creature (STUDY_KILLS) and its page
## fills in: health, how hard it hits, what it drops and how to beat it. Pull up enough of a plant
## (STUDY_PULLS) and you learn what it gives and how it grows. Unmet entries are question marks.
## The third tab, Tally, keeps your record: termite mounds conquered (and the health they have earned you), the
## Great Mound, red ant nests taken, night raids beaten, bosses brought down, and how many of every creature you
## have beaten, most first. Every creature counts there, whether or not it has a journal page.

const Art := preload("res://ui/parchment_art.gd")

const SEE_RANGE := 24.0        # a creature this close counts as seen
const KILL_RANGE := 45.0       # a death this close to you counts as one of yours
const STUDY_KILLS := 3
const STUDY_PULLS := 2
const PLANT_SEE := 14.0        # plants are small: you must be this close
const ROWS := 14               # list rows on a page
const PAGE_W := 500
const PAGE_H := 660
const SKETCH := Vector2i(440, 230)

# Every creature in the world, in the order the journal lists them.
const CREATURES := [
	{"id": "firefly", "name": "Firefly", "where": "Meadows and forest edges, after dark.",
		"notes": "Drifts about near its home and darts off when you come close. Its glow is what lanterns are made from.",
		"health": "30", "attack": "Harmless", "drops": "Firefly glow",
		"fight": "It never fights back. Close in slowly, then dash before it can flee."},
	{"id": "beetle", "name": "Ground beetle", "where": "Open ground, by day.",
		"notes": "Ignores you until you come close, then rears up and charges in a straight line. Its shell turns most blows.",
		"health": "120", "attack": "Charge, 16", "drops": "Resin",
		"fight": "When it rears up, step sideways. It crashes past and rests with its shell open. Hit it then, while its armor is down."},
	{"id": "spider", "name": "Wolf spider", "where": "Forest floor and tunnels, at night.",
		"notes": "Chases and bites, or crouches before pouncing at where you stood. A little slower than a sprinting ant.",
		"health": "80", "attack": "Bite, 10; pounce, 12", "drops": "Silk",
		"fight": "Move out of the marked landing spot when it crouches, then strike while it recovers. It runs when badly wounded."},
	{"id": "centipede", "name": "Centipede", "where": "Anywhere on the ground, at night.",
		"notes": "Long, fast and segmented. Its bite poisons, and it pulls away briefly before attacking again. It goes for the queen too.",
		"health": "60", "attack": "Bite, 5 and poison", "drops": "Sugar",
		"fight": "Time a side or back dodge to avoid the bite and poison. Eat sugar to clear poison, or use the pause after its bite to counterattack."},
	{"id": "worm", "name": "Tunnel worm", "where": "Deep rock, far underground.",
		"notes": "Hidden in the rock until your digging breaks into it. Big, soft and slow, but it hits hard.",
		"health": "90", "attack": "Bite, 12", "drops": "Sugar",
		"fight": "It cannot be hurt underground. Strike right after it lunges, while it is stunned, or walk away: it is slower than you and gives up."},
	{"id": "dragonfly", "name": "Dragonfly", "where": "High over open ground, by day.",
		"notes": "Leaves you alone until you hurt it. Then it circles above you, marks you with a red disc and dives.",
		"health": "45", "attack": "Dive, 18", "drops": "Leaf fiber",
		"fight": "Step out of the red disc before it dives. Stand near trees or rocks: if it crashes into one it lies stunned and easy to finish."},
	{"id": "fish", "name": "Lake fish", "where": "Lakes, in loose shoals.",
		"notes": "Drifts with the shoal and darts away when you swim close.",
		"health": "16", "attack": "Harmless", "drops": "Sugar",
		"fight": "Swim after it and corner it against the shore."},
	{"id": "pickerel", "name": "Redfin pickerel", "where": "Lakes. Red, toothed and fast.",
		"notes": "Only attacks while you are swimming in its lake. On a lily pad or the shore you are out of its reach.",
		"health": "40", "attack": "Bite, 7", "drops": "Pearl shell",
		"fight": "Climb onto a lily pad. It circles underneath and waits, so hit it from there each time it comes up."},
	{"id": "termite_worker", "name": "Termite worker", "where": "Around termite mounds.",
		"notes": "Pale and nearly blind. Foragers carry food back to the mound one piece at a time; nurses tend the eggs inside. Weak, and runs from ants, but one that sees you runs to warn the nearest soldier.",
		"health": "25", "attack": "Harmless", "drops": "What it carries, or leaf fiber, and termite scent",
		"fight": "Catch it before it reaches a soldier and nobody hears. Wear its scent (Shift+Z) to pass for a termite for 30 seconds."},
	{"id": "termite_soldier", "name": "Termite soldier", "where": "On guard at termite mounds.",
		"notes": "A big orange head with long jaws. Guards walk fixed rounds from their posts and see only what is ahead of them. One that finds you drums the alarm for 3 seconds before the others come; the royal guard stays by the queen and closes ranks at lockdown.",
		"health": "70", "attack": "Bite, 8", "drops": "Pebbles",
		"fight": "Come from behind: its armoured head takes half damage, its back 1.5 times, and one that has not noticed you 2.5 times. Kill a drummer before it finishes and the alarm never sounds."},
	{"id": "termite_queen", "name": "Termite queen", "where": "The royal cell, deep in a mound.",
		"notes": "Huge, pale and unable to move. She lays every worker and soldier in the colony, and lays soldiers fast while the alarm sounds. Every nursery spoiled slows her; with all of them spoiled she lays nothing.",
		"health": "400", "attack": "None", "drops": "The colony's stores",
		"fight": "Smell (Z) inside the mound and follow the amber mist to her cell. Hurting her sounds the alarm, so spoil the nurseries first.", "study": 1},
	{"id": "red_worker", "name": "Red ant worker", "where": "Around the red ants' nest, and in your stores.",
		"notes": "A rival ant, rust red with a black gaster. Gathers sugar and carries it down to the store chamber under its nest. Bites anything that comes too close, and bands of them come to steal from your boxes.",
		"health": "35", "attack": "Bite, 4", "drops": "What it carries, sometimes sugar",
		"fight": "Catch thieves before they get far: once one is well away from you it is home free with your sugar. They are slower than you."},
	{"id": "red_soldier", "name": "Red ant soldier", "where": "On guard round the red ants' nest. In night raids too.",
		"notes": "A big head and heavy jaws. Chases you near the nest, and every soldier nearby comes when a red ant is hurt.",
		"health": "85", "attack": "Bite, 7", "drops": "Sometimes resin",
		"fight": "Hurting one brings the rest. Pull them away from the nest and fight one or two at a time; they give up once you are far from it."},
	{"id": "red_queen", "name": "Red ant queen", "where": "The royal chamber, deep under the red ants' nest.",
		"notes": "She lays the colony's workers and soldiers from the sugar they bring her. The more sugar the colony gathers, the bigger it grows.",
		"health": "700", "attack": "Bite, 12, at her head", "drops": "The colony's stores",
		"fight": "Go in through the doorway and follow the spiral tunnel down, past the store and the nursery, or dig your own way in from the side. Two soldiers guard her. Stay by her side or tail, away from her jaws. Killing her ends the colony.", "study": 1},
	{"id": "grasshopper", "name": "Grasshopper", "where": "The plains, in the long grass.",
		"notes": "Wanders the grass, harmless. Come close and it turns its back, crouches, then leaps far away on its huge hind legs.",
		"health": "20", "attack": "Harmless", "drops": "Nothing",
		"fight": "The crouch means it is about to leap. Follow it and strike in the pause after each landing."},
	{"id": "pill_bug", "name": "Pill bug", "where": "The forest floor.",
		"notes": "A slate grey woodlouse in seven armour plates. Get close or hit it and it rolls up into a hard ball, then uncurls and plods on.",
		"health": "30", "attack": "Harmless", "drops": "Nothing",
		"fight": "Rolled up, only half of each blow gets through. Hold back until it uncurls, then hit it before it rolls up again."},
	{"id": "woolly_bear", "name": "Woolly bear", "where": "The tundra, out on the snow by day.",
		"notes": "A fat, bristly caterpillar, black at both ends and rust in the middle. It freezes solid in winter and thaws in spring. It never attacks.",
		"health": "45", "attack": "Harmless", "drops": "Fiber (its bristles)",
		"fight": "Hurt, it curls into a bristly ball for six seconds and only half of each blow gets through. Strike again once it uncurls."},
	{"id": "dung_beetle", "name": "Dung beetle", "where": "The savanna, near its dung pile.",
		"notes": "Rolls a ball of dung far from its pile, backwards, buries it and goes back for another. It ignores you. You can climb on the ball.",
		"health": "40", "attack": "Rolling ball, 4 and a shove", "drops": "Fiber",
		"fight": "Never stand in front of the rolling ball. Hit the beetle from the side: it lets go of the ball and runs, then comes back for it."},
	{"id": "mantis", "name": "Praying mantis", "where": "The savanna, swaying among the grass stems.",
		"notes": "An ambusher. It waits still as a stem, then stalks you in slow, rocking steps. Its strike is nearly instant.",
		"health": "55", "attack": "Strike, 14", "drops": "Nothing",
		"fight": "When it rears back with its forelegs open, dodge sideways at once, then hit it while it recovers from the lunge."},
	{"id": "pseudoscorpion", "name": "Pseudoscorpion", "where": "The rocky highlands.",
		"notes": "A tiny scorpion without a tail, all claws. It chases you down and raises its pincers before it snaps them.",
		"health": "35", "attack": "Pinch, 8", "drops": "Nothing",
		"fight": "When it lifts its claws you have almost a second. Step back out of reach, then close in and strike while it recovers."},
	{"id": "antlion", "name": "Antlion", "where": "At the bottom of the sand pits in the desert.",
		"notes": "Buried at the bottom of its funnel, only its jaws showing. Step onto the sloping sand and you slide down toward it.",
		"health": "45", "attack": "Bite, 12", "drops": "Nothing",
		"fight": "Its jaws open before it bites. Back off up the slope until they close, then rush in, strike, and climb out before it is ready again."},
	{"id": "water_strider", "name": "Water strider", "where": "Open water in the swamp.",
		"notes": "Skates on the surface film on long, thin legs, each foot pressing a small dimple into the water. Darts away when you come close.",
		"health": "-", "attack": "Harmless", "drops": "Nothing",
		"fight": "It cannot be caught: it skates off much faster than you can swim. Just watch it.", "study": 0},
	{"id": "butterfly", "name": "Butterfly", "where": "Over the plains by day, away from water and rain.",
		"notes": "Cabbage whites, brimstones, painted ladies and common blues, each fluttering on its own. They settle on the ground now and then, and lift away when you come close.",
		"health": "-", "attack": "Harmless", "drops": "Nothing",
		"fight": "They fly far above your reach. Just watch them.", "study": 0},
]

# The bosses: one big, fierce creature each, with its own moves. Each is studied by beating it once.
const BOSSES := [
	{"id": "boss_broodmother", "title": "Broodmother Spider", "name": "Broodmother Spider", "where": "The forest. A giant wolf spider.",
		"notes": "Pounces from afar, throws curtains of web across the ground and spits web. At half health and a quarter she calls up a brood.",
		"health": "560", "attack": "Pounce, web curtains, web spit", "drops": "Silk, 60",
		"fight": "Leave the red ring before she lands, then strike while she is stunned. Jump the web curtains or go through the gap.", "study": 1},
	{"id": "boss_ironback", "title": "Ironback Beetle", "name": "Ironback Beetle", "where": "The rocky highlands.",
		"notes": "A huge armoured beetle. It charges, slams the ground and kicks clods at you out of reach. Below half health it rolls at you.",
		"health": "600", "attack": "Charge, slam, roll, kicked clods", "drops": "Resin, 40",
		"fight": "Make it charge into a rock or tree: it is stunned and its shell cracks, letting more damage through. Leave the slam ring.", "study": 1},
	{"id": "boss_keeper", "title": "Keeper of the Stones", "name": "Keeper of the Stones", "where": "The stone circle in the highlands, guarding its relic.",
		"notes": "An ancient armoured beetle that never leaves its circle of standing stones. The relic stays sealed while it lives.",
		"health": "720", "attack": "Charge, slam, roll, kicked clods", "drops": "Resin, 50, and the relic",
		"fight": "It fights like the Ironback. Make it charge into the standing stones to stun it and crack its shell, then strike.", "study": 1},
	{"id": "boss_elder_centipede", "title": "Elder Centipede", "name": "Elder Centipede", "where": "The swamp.",
		"notes": "A giant centipede. It whips its body round in a ring, bursts up from under you, and spits poison from range.",
		"health": "420", "attack": "Sweep, eruption, poison spit", "drops": "Sugar, 40",
		"fight": "Jump the sweep or leave its ring, and leave the ring where it will surface. Both moves leave it open. Carry sugar for the poison.", "study": 1},
	{"id": "boss_orchid_empress", "title": "Orchid Empress", "name": "Orchid Empress", "where": "The savanna. A giant orchid mantis.",
		"notes": "Chops with her scythe forelegs, sweeps low and leaps onto you. Halfway through she molts into a winged adult that dives.",
		"health": "420", "attack": "Scythe strikes, sweep, pounce, dive", "drops": "Sugar, 60",
		"fight": "Leave the red ring before each blow, or dash through it. Jump her sweep. After her last strike her arms drop: that is your opening.", "study": 1},
	{"id": "boss_sand_scorpion", "title": "Sand Scorpion", "name": "Sand Scorpion", "where": "The desert.",
		"notes": "A fat-tailed scorpion. It pinches up close, stings where cracks glow on the sand, and burrows to burst up under you.",
		"health": "560", "attack": "Pinch, poison sting, eruption", "drops": "Resin, 60",
		"fight": "Leave the glowing cracks: the sting sticks in the sand for a moment, so strike then. Keep moving when sand bubbles toward you.", "study": 1},
]


# Field notes for each wild plant (by its id in Flora.NAMES). Leaf litter and twigs are not listed.
const PLANT_NOTES := {
	0: "White petals round a yellow eye, in loose patches through meadows and clearings.",
	1: "A red cup of papery petals on a thin, hairy stalk. Likes dry, open ground.",
	2: "A tall spike of blue and purple flowers.",
	3: "Small, glossy yellow cups that carpet the open plains.",
	4: "Pink petals drooping back from a spiny orange cone.",
	5: "A torch of orange and yellow tube flowers on a bare stalk.",
	6: "A tall reed with a brown velvet head. Grows in wet ground and swamp water.",
	7: "Squat, ribbed and covered in spines. Solid: you climb over it, not through it.",
	8: "A tall cactus with upturned arms. Solid, like the barrel cactus.",
	28: "A barrel cactus in bloom, crowned with a ring of yellow and orange cup flowers.",
	29: "Orange-yellow cups on slender stems above fine blue-green leaves. Found in desert hollows.",
	9: "A low desert flower that opens bright in the heat.",
	10: "Soft green cushions on damp ground and stones.",
	11: "Tight rosettes with small white flowers, hugging cold rocky ground.",
	12: "A red cap flecked with white. The toadstool of the forest floor.",
	13: "A fat brown cap on a thick, pale stem.",
	14: "A wide, scaly cap held high on a slender stem.",
	15: "A tight clump of small caps growing from one spot.",
	16: "Golden, funnel-shaped caps with ridges underneath.",
	17: "Pale caps that glow softly in the dark.",
	18: "Arching fronds that unroll from tight coils.",
	19: "Three round leaves to each stem, in thick green carpets.",
	20: "A small, rounded leafy bush.",
	21: "A wiry, grey-brown shrub that survives on very little water.",
	22: "A yellow flower head on a hollow stalk.",
	25: "Fallen from the oaks. Planted, it grows into a whole oak tree.",
	26: "Pale, wind-bent clumps of grass on the cold plains.",
	27: "A dense, leafy bush. You can hide inside it, and it takes a few bites to chew through.",
}

static func plant_list() -> Array:
	var out: Array = []
	for id in PLANT_NOTES:
		var name := String(Flora.NAMES[id]).capitalize()
		if id == 25:
			name = "Oak acorn"
		if id == 4:
			name = "Coneflower"
		var e := {"id": "f%d" % id, "flora": id, "name": name, "notes": PLANT_NOTES[id], "plant": true, "study": STUDY_PULLS}
		var places: Array = []
		var w: Array = Flora.WEIGHTS[id]
		var order: Array = range(w.size())
		order.sort_custom(func(a: int, b: int) -> bool: return float(w[a]) > float(w[b]))
		for b in order:
			if float(w[b]) >= 1.0 and places.size() < 3:
				places.append(String(WorldMap.BIOME_NAMES[b]).to_lower())
		var where := ""
		for i in places.size():
			where += String(places[i]) + (", " if i < places.size() - 2 else (" and " if i == places.size() - 2 else ""))
		e["where"] = ("Grows in the " + where + ".") if not places.is_empty() else "Rare."
		var cls := Planting.grow_class("oak" if id == 25 else "f%d" % id)
		match cls:
			"spore":
				e["gives"] = "2 spores when pulled up"
				e["grows"] = "About 45 seconds from a spore"
			"bush":
				e["gives"] = "2 seeds when pulled up"
				e["grows"] = "About 2 and a half minutes"
			"oak":
				e["gives"] = "1 acorn when picked up"
				e["grows"] = "About 10 minutes to a full oak"
			_:
				e["gives"] = "2 seeds when pulled up"
				e["grows"] = "About a minute from a seed"
		if id == 7 or id == 8 or id == 28:
			e["grows"] += ". Solid once grown"
		e["use"] = "Press Shift+T to take out your seeds, pick this one, then left click to plant it. Right click pulls up one you planted and gives the seed back."
		if id == 27:
			e["use"] = "Chew through it with E for seeds. Plant a row of them to make a hedge you can hide in."
		if id == 17:
			e["use"] += " Plant them along tunnels for soft light."
		out.append(e)
	out.append({"id": "clock", "name": "Dandelion clock", "where": "Meadows and river banks.", "study": 0, "plant": true,
		"notes": "A tall dandelion gone to seed: a ball of seeds on a long stalk. The seeds grow back slowly.",
		"gives": "Gliding seeds, one at a time", "grows": "A seed every 40 seconds",
		"use": "Walk up to its foot to pull a seed off. In the air, press Space to open it and glide down."})
	out.append({"id": "spring", "name": "Spring blade", "where": "Grassy ground.", "study": 0, "plant": true,
		"notes": "A tall grass blade bent right over by the weight of a dew drop at its tip.",
		"gives": "A sip of dew, and a launch", "grows": "The drop gathers again after each launch",
		"use": "Step onto the drop and press Space. The blade snaps upright and flings you far through the air."})
	return out

var m: Main
var plants: Array = plant_list()
const BOOK_CREATURES := 0
const BOOK_BOSSES := 1
const BOOK_PLANTS := 2
const BOOK_TALLY := 3
const BOOK_NAMES := ["Creatures", "Bosses", "Plants", "Tally"]
var book := 0                  # BOOK_CREATURES, BOOK_BOSSES, BOOK_PLANTS or BOOK_TALLY
var picks := [0, 0, 0, 0]      # the selected entry in each book
var tally := {}                # creature name -> how many you have beaten (every creature, bosses by their titles)
var seen := {}                 # id -> true
var kills := {}                # id -> how many you have beaten (creatures) or pulled up (plants)
var is_open := false
var scan_timer := 0.0

var spread: Control
var list_box: VBoxContainer
var rows: Array = []           # per entry: {"panel": PanelContainer, "name": Label, "tally": Label}
var found_label: Label
var tabs_label: RichTextLabel
var page_label: Label
var stat_titles: Array = []
var right_col: VBoxContainer
var r_name: Label
var r_where: Label
var r_notes: Label
var r_sketch: TextureRect
var r_study: Label
var r_stats: GridContainer
var r_fight: Label
var r_fight_head: Label
var stat_values: Array = []    # Labels for health, attack, drops

var stamp: Control            # the big scent smudge on a studied page (draw_smudge)

var sketch_vp: SubViewport
var sketch_pivot: Node3D
var sketch_cam: Camera3D
var sketch_id := ""
var ink_mat: ShaderMaterial
var ink_flat: ShaderMaterial    # the ink without its outline pass, for flat sheets like a butterfly's wings
var post_mat: ShaderMaterial    # for plants drawn from leaf cards: rendered in colour, then inked in 2D
var sketch_light: DirectionalLight3D

const INK_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform vec3 light_dir = vec3(-0.85, 0.45, 0.35);
varying vec3 wn;
varying vec3 vc;
void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vc = COLOR.rgb;
}
float lines(vec2 p, vec2 dir, float spacing, float width) {
	float d = abs(fract(dot(p, normalize(dir)) / spacing) - 0.5) * spacing;
	return 1.0 - smoothstep(width * 0.5, width * 0.5 + 0.9, d);
}
void fragment() {
	float l = clamp(dot(wn, normalize(light_dir)), -1.0, 1.0) * 0.5 + 0.5;
	float dark = pow(1.0 - l, 0.8);
	float tone = dot(vc, vec3(0.3, 0.59, 0.11));
	dark = clamp(dark * 1.15 + (0.6 - clamp(tone, 0.0, 1.0)) * 0.3, 0.0, 1.0);
	vec2 p = FRAGCOORD.xy;
	float ink = lines(p, vec2(1.0, 1.0), 4.0, 1.0) * smoothstep(0.28, 0.38, dark);
	ink = max(ink, lines(p, vec2(1.0, -1.0), 4.0, 0.9) * smoothstep(0.5, 0.6, dark));
	ink = max(ink, lines(p, vec2(1.0, 0.15), 3.0, 1.0) * smoothstep(0.7, 0.8, dark));
	vec3 wash = mix(vec3(0.92, 0.85, 0.67), vec3(0.55, 0.43, 0.27), dark * 0.7);
	ALBEDO = mix(wash, vec3(0.17, 0.12, 0.06), ink * 0.85);
}
"""

const OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
uniform float width = 1.6;
void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec2 off = (PROJECTION_MATRIX * vec4(n, 0.0)).xy;
	if (length(off) > 0.0001) {
		clip.xy += normalize(off) * width * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}
void fragment() {
	ALBEDO = vec3(0.16, 0.11, 0.05);
}
"""

const POST_SHADER := """
shader_type canvas_item;
float lines(vec2 p, vec2 dir, float spacing, float width) {
	float d = abs(fract(dot(p, normalize(dir)) / spacing) - 0.5) * spacing;
	return 1.0 - smoothstep(width * 0.5, width * 0.5 + 0.9, d);
}
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 t = TEXTURE_PIXEL_SIZE * 1.4;
	float an = max(max(texture(TEXTURE, UV + vec2(t.x, 0.0)).a, texture(TEXTURE, UV - vec2(t.x, 0.0)).a),
		max(texture(TEXTURE, UV + vec2(0.0, t.y)).a, texture(TEXTURE, UV - vec2(0.0, t.y)).a));
	float outline = clamp(an - c.a, 0.0, 1.0);
	float l = dot(c.rgb, vec3(0.3, 0.59, 0.11)) / max(c.a, 0.01);
	float dark = clamp(1.0 - l * 1.7, 0.0, 1.0);
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	float ink = lines(p, vec2(1.0, 1.0), 4.0, 1.0) * smoothstep(0.28, 0.38, dark);
	ink = max(ink, lines(p, vec2(1.0, -1.0), 4.0, 0.9) * smoothstep(0.5, 0.6, dark));
	ink = max(ink, lines(p, vec2(1.0, 0.15), 3.0, 1.0) * smoothstep(0.7, 0.8, dark));
	vec3 wash = mix(vec3(0.92, 0.85, 0.67), vec3(0.55, 0.43, 0.27), dark * 0.7);
	vec3 inkc = vec3(0.17, 0.12, 0.06);
	vec3 col = mix(wash, inkc, ink * 0.85);
	COLOR = vec4(mix(col, inkc, outline), clamp(max(c.a, outline), 0.0, 1.0));
}
"""

func setup(main: Main) -> void:
	m = main
	layer = 6
	build_ui()
	spread.visible = false

func study_needed(e: Dictionary) -> int:
	return int(e.get("study", STUDY_KILLS))

func entry_of(c: Node) -> String:
	var cr := c as Creature
	if cr != null and cr.is_boss:
		for b in BOSSES:
			if b["title"] == str(cr.boss_name):
				return b["id"]
		return ""
	if c is Grasshopper:
		return "grasshopper"
	if c is PillBug:
		return "pill_bug"
	if c is WoollyBear:
		return "woolly_bear"
	if c is DungBeetle:
		return "dung_beetle"
	if c is BiomeHunter:
		return "mantis" if (c as BiomeHunter).kind == BiomeHunter.Kind.MANTIS else "pseudoscorpion"
	if c is Antlion:
		return "antlion"
	if c is Firefly:
		return "firefly"
	if c is Beetle:
		return "beetle"
	if c is Spider:
		return "spider"
	if c is Centipede:
		return "centipede"
	if c is TunnelWorm:
		return "worm"
	if c is Dragonfly:
		return "dragonfly"
	if c is Fish:
		return "pickerel" if (c as Fish).aggressive else "fish"
	if c is TermiteWorker:
		return "termite_worker"
	if c is TermiteSoldier:
		return "termite_soldier"
	if c is TermiteQueen:
		return "termite_queen"
	if c is RedAnt:
		return "red_soldier" if (c as RedAnt).role == RedAnt.Role.SOLDIER else "red_worker"
	if c is RedQueen:
		return "red_queen"
	return ""

func entry_by_id(id: String) -> Dictionary:
	for e in CREATURES:
		if e["id"] == id:
			return e
	for e in BOSSES:
		if e["id"] == id:
			return e
	for e in plants:
		if e["id"] == id:
			return e
	return {}

func entries() -> Array:
	match book:
		BOOK_TALLY:
			return tally_rows()
		BOOK_BOSSES:
			return BOSSES
		BOOK_PLANTS:
			return plants
	return CREATURES

# ---------- The tally ----------

# What a creature is called in the tally.
static func tally_name(c: Node) -> String:
	var cr := c as Creature
	if cr != null and cr.is_boss and str(cr.boss_name) != "":
		return str(cr.boss_name)
	if c is BiomeHunter:
		return "Praying mantis" if (c as BiomeHunter).kind == BiomeHunter.Kind.MANTIS else "Pseudoscorpion"
	if c is Fish:
		return "Redfin pickerel" if (c as Fish).aggressive else "Lake fish"
	if c is RedAnt or c is RedQueen:
		# The forest's red wood ants keep their old names; the other colonies' ants go under their own (ant_species.gd).
		var rv = c.get("rival")
		var who := "Red ant"
		if rv != null and rv.has_method("short") and rv.short() != "Rufa":
			who = "%s ant" % rv.short()
		if c is RedQueen:
			return who + " queen"
		return who + (" soldier" if (c as RedAnt).role == RedAnt.Role.SOLDIER else " worker")
	var names := {"Firefly": "Firefly", "Beetle": "Ground beetle", "Spider": "Wolf spider", "Centipede": "Centipede",
		"TunnelWorm": "Tunnel worm", "Dragonfly": "Dragonfly", "TermiteWorker": "Termite worker",
		"TermiteSoldier": "Termite soldier", "TermiteQueen": "Termite queen", "RedQueen": "Red ant queen",
		"Grasshopper": "Grasshopper", "PillBug": "Pill bug", "WaterStrider": "Water strider", "Antlion": "Antlion",
		"WoollyBear": "Woolly bear", "DungBeetle": "Dung beetle"}
	var script := c.get_script() as Script
	while script != null:
		var g := str(script.get_global_name())
		if names.has(g):
			return names[g]
		if g == "Crawler" or g == "Creature":
			break
		script = script.get_base_script()
	return str(c.name).capitalize()

# The tally's rows: your conquests, then every creature you have beaten, most first.
func tally_rows() -> Array:
	var out := []
	var pr: Progression = m.progression
	out.append({"id": "t_mounds", "name": "Termite mounds conquered", "count": pr.colonies_destroyed, "conquest": true})
	out.append({"id": "t_great", "name": "The Great Mound", "count": 1 if pr.great_destroyed else 0, "conquest": true,
		"word": "destroyed" if pr.great_destroyed else "standing"})
	if m.ant_colonies != null:
		out.append({"id": "t_nests", "name": "Rival ant nests taken", "count": m.ant_colonies.taken_total(), "conquest": true})
	if m.raids != null:
		out.append({"id": "t_raids", "name": "Night raids beaten", "count": m.raids.raids_won, "conquest": true})
	var kinds := tally.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool:
		return int(tally[a]) > int(tally[b]) or (int(tally[a]) == int(tally[b]) and a < b))
	for k: String in kinds:
		out.append({"id": "k_" + k, "name": k, "count": int(tally[k])})
	return out

func tally_total() -> int:
	var n := 0
	for k in tally:
		n += int(tally[k])
	return n

func _on_any_died(c: Creature) -> void:
	if not is_instance_valid(m.ant) or not is_instance_valid(c):
		return
	if c.is_minion or c.global_position.distance_to(m.ant.global_position) > KILL_RANGE:
		return
	var k := tally_name(c)
	tally[k] = int(tally.get(k, 0)) + 1
	if is_open and book == BOOK_TALLY:
		refresh()

# The right page of the tally: the whole record at a glance.
func show_tally(e: Dictionary) -> void:
	var pr: Progression = m.progression
	r_name.text = "Tally"
	r_where.text = "Your record in this world."
	r_sketch.visible = false
	var lines := PackedStringArray()
	lines.append(pr.conquest_text())
	lines.append("The Great Mound: %s." % ("destroyed" if pr.great_destroyed else "still standing"))
	if m.ant_colonies != null:
		var ac: AntColonies = m.ant_colonies
		lines.append("Rival ant nests taken: %d of %d; colonies conquered: %d of %d." % [ac.taken_total(), ac.nest_total(),
			ac.conquered_count(), ac.list.size()])
	if m.raids != null:
		lines.append("Night raids beaten: %d." % m.raids.raids_won)
	var bosses := 0
	for k in tally:
		if is_boss_name(k):
			bosses += int(tally[k])
	lines.append("Bosses brought down: %d." % bosses)
	lines.append("Creatures beaten: %d, of %d kinds." % [tally_total(), tally.size()])
	r_notes.text = "\n\n".join(lines)
	r_study.visible = true
	if e.get("conquest", false):
		r_study.text = "%s: %s" % [e["name"], e.get("word", str(e["count"]))]
	else:
		r_study.text = "%s: beaten %d" % [e["name"], int(e["count"])]
	r_stats.visible = false
	r_fight_head.visible = false
	r_fight.visible = false

var boss_names := {}            # titles of the bosses you have met, so the tally can tell them apart

func is_boss_name(k: String) -> bool:
	return boss_names.has(k)

# Marks an entry seen, with a note the first time.
func meet(id: String) -> void:
	if seen.has(id):
		return
	seen[id] = true
	var e := entry_by_id(id)
	m.show_message("New journal entry: %s. It is in your journal (Esc menu)." % e["name"])
	if is_open:
		refresh()

# Planting calls this whenever you pull a plant up: "f<id>", "oak" or "shrub".
func plant_pulled(kind: String) -> void:
	var id := kind
	if kind == "oak":
		id = "f25"
	elif kind == "shrub":
		id = "f27"
	var e := entry_by_id(id)
	if e.is_empty():
		return
	seen[id] = true
	var before := int(kills.get(id, 0))
	kills[id] = before + 1
	if before < study_needed(e) and before + 1 >= study_needed(e):
		m.show_message("Journal: you know the %s now. See your journal (Esc menu)." % String(e["name"]).to_lower())
	if is_open:
		refresh()

# ---------- Watching the world ----------

func _process(delta: float) -> void:
	if is_open:
		fit()
		if sketch_pivot != null:
			sketch_pivot.rotate_y(delta * 0.35)
	if m == null or not is_instance_valid(m.ant):
		return
	scan_timer -= delta
	if scan_timer > 0.0:
		return
	scan_timer = 0.5
	var at: Vector3 = m.ant.global_position
	for c in Registry.of("creatures"):
		if not is_instance_valid(c):
			continue
		if not c.has_meta("tally"):
			c.set_meta("tally", true)
			(c as Creature).died.connect(_on_any_died)
			if (c as Creature).is_boss:
				boss_names[tally_name(c)] = true
		var id := entry_of(c)
		if id == "":
			continue
		if not c.has_meta("journal"):
			c.set_meta("journal", true)
			(c as Creature).died.connect(_on_died.bind(id))
		if not seen.has(id) and (c as Node3D).global_position.distance_to(at) < SEE_RANGE:
			meet(id)
	# Two that are not creatures you can fight: the water striders and the butterflies.
	if not seen.has("water_strider"):
		for s in Registry.of("striders"):
			if is_instance_valid(s) and (s as Node3D).visible and (s as Node3D).global_position.distance_to(at) < SEE_RANGE:
				meet("water_strider")
				break
	if not seen.has("butterfly") and m.butterflies != null:
		for f: Dictionary in m.butterflies.flies:
			if f["out"] and (f["pos"] as Vector3).distance_to(at) < SEE_RANGE:
				meet("butterfly")
				break
	scan_plants(at)

func scan_plants(at: Vector3) -> void:
	var a2 := Vector2(at.x, at.z)
	if m.stream != null:
		for d in m.stream.decor_sets:
			if not d.has("species") or not (d["rect"] as Rect2).grow(PLANT_SEE).has_point(a2):
				continue
			var id := "f%d" % int(d["species"])
			if seen.has(id) or not PLANT_NOTES.has(int(d["species"])):
				continue
			var pos: Array = d["pos"]
			var hidden: Array = d["hidden"]
			for i in pos.size():
				if int(hidden[i]) == 0 and (pos[i] as Vector3).distance_to(at) < PLANT_SEE:
					meet(id)
					break
	for kind in [["bushes", "f27"], ["seed_clocks", "clock"], ["springs", "spring"]]:
		if seen.has(kind[1]):
			continue
		for n in Registry.of(kind[0]):
			if is_instance_valid(n) and (kind[0] != "bushes" or (n as Node).has_meta("seed_kind")) and (n as Node3D).global_position.distance_to(at) < PLANT_SEE:
				meet(kind[1])
				break

func _on_died(c: Creature, id: String) -> void:
	if not is_instance_valid(m.ant) or not is_instance_valid(c):
		return
	if c.is_minion or c.global_position.distance_to(m.ant.global_position) > KILL_RANGE:
		return
	seen[id] = true
	var e := entry_by_id(id)
	var before := int(kills.get(id, 0))
	kills[id] = before + 1
	if before < study_needed(e) and before + 1 >= study_needed(e):
		m.show_message("Journal: you know the %s's ways now. See your journal (Esc menu)." % String(e["name"]).to_lower())
	if is_open:
		refresh()

# ---------- Opening and turning pages ----------

func toggle() -> void:
	is_open = not is_open
	spread.visible = is_open
	sketch_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_open else SubViewport.UPDATE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_open else Input.MOUSE_MODE_CAPTURED
	if is_open:
		refresh()

func step(dir: int) -> void:
	picks[book] = wrapi(int(picks[book]) + dir, 0, entries().size())
	refresh()

func switch_book(to: int) -> void:
	book = to
	sketch_id = ""
	refresh()

# Keys while the journal is open. Returns true when it used the key.
func key(keycode: int) -> bool:
	match keycode:
		KEY_ESCAPE:
			toggle()
		KEY_UP, KEY_W:
			step(-1)
		KEY_DOWN, KEY_S:
			step(1)
		KEY_LEFT, KEY_A:
			switch_book(maxi(0, book - 1))
		KEY_RIGHT, KEY_D:
			switch_book(mini(BOOK_TALLY, book + 1))
	return true

func save_data() -> Dictionary:
	return {"seen": seen.keys(), "kills": kills.duplicate(), "tally": tally.duplicate(), "bosses": boss_names.keys()}

func load_data(d: Dictionary) -> void:
	seen.clear()
	for id in d.get("seen", []):
		seen[String(id)] = true
	kills.clear()
	var k: Dictionary = d.get("kills", {})
	for id in k:
		kills[String(id)] = int(k[id])
	tally.clear()
	boss_names.clear()
	for b in d.get("bosses", []):
		boss_names[String(b)] = true
	if d.has("tally"):
		var t: Dictionary = d["tally"]
		for name in t:
			tally[String(name)] = int(t[name])
	else:
		# An older save: start the tally from the journal's own counts of the creatures it has pages for.
		for e in CREATURES:
			if int(kills.get(e["id"], 0)) > 0:
				tally[String(e["name"])] = int(kills[e["id"]])

# ---------- Building the notebook ----------

func page(x: int, seed_: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Art.paper(PAGE_W, PAGE_H)
	t.position = Vector2(x, 0)
	t.size = Vector2(PAGE_W, PAGE_H)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if seed_ == 1:
		t.flip_h = true   # the two pages tear differently
	spread.add_child(t)
	return t

func margin(at: Rect2) -> MarginContainer:
	var mc := MarginContainer.new()
	mc.position = at.position
	mc.size = at.size
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spread.add_child(mc)
	return mc

func build_ui() -> void:
	spread = Control.new()
	spread.size = Vector2(PAGE_W * 2, PAGE_H)
	spread.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(spread)
	var shade := ColorRect.new()   # the world behind the book is dimmed
	shade.color = Color(0, 0, 0, 0.6)
	shade.position = Vector2(-4000, -4000)
	shade.size = Vector2(9000, 9000)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spread.add_child(shade)
	var cover := Panel.new()   # the leather boards the pages are bound into
	var leather := StyleBoxFlat.new()
	leather.bg_color = Color(0.22, 0.12, 0.07)
	leather.border_color = Color(0.13, 0.07, 0.04)
	leather.set_border_width_all(3)
	leather.set_corner_radius_all(12)
	leather.shadow_color = Color(0, 0, 0, 0.5)
	leather.shadow_size = 18
	cover.add_theme_stylebox_override("panel", leather)
	cover.position = Vector2(-18, -16)
	cover.size = Vector2(PAGE_W * 2 + 30, PAGE_H + 32)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spread.add_child(cover)
	page(0, 0)
	page(PAGE_W - 6, 1)
	var spine := Control.new()   # the fold, with its stitches
	spine.position = Vector2(PAGE_W - 22, 0)
	spine.size = Vector2(36, PAGE_H)
	spine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spine.draw.connect(func() -> void:
		for i in 18:
			var a := 1.0 - absf(float(i) - 9.0) / 9.0
			spine.draw_line(Vector2(i * 2, 14), Vector2(i * 2, PAGE_H - 14), Color(0.25, 0.17, 0.06, 0.05 * a * a), 2.0)
		var n := 9
		for i in n:
			var y := 50.0 + (PAGE_H - 100.0) * float(i) / float(n - 1)
			spine.draw_line(Vector2(17, y - 9), Vector2(17, y + 9), Color(0.35, 0.22, 0.10, 0.75), 2.0)
	)
	spread.add_child(spine)

	# Left page: the list of creatures.
	var left := margin(Rect2(52, 34, PAGE_W - 104, PAGE_H - 70))
	var lcol := VBoxContainer.new()
	lcol.add_theme_constant_override("separation", 2)
	lcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(lcol)
	lcol.add_child(Art.ink_label("Field Journal", Art.CAVEAT, 700, 46, Art.INK))
	tabs_label = RichTextLabel.new()
	tabs_label.bbcode_enabled = true
	tabs_label.fit_content = true
	tabs_label.scroll_active = false
	tabs_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	tabs_label.custom_minimum_size = Vector2(300, 0)
	tabs_label.add_theme_font_override("normal_font", Art.font(Art.CAVEAT, 600))
	tabs_label.add_theme_font_override("bold_font", Art.font(Art.CAVEAT, 800))
	tabs_label.add_theme_font_size_override("normal_font_size", 24)
	tabs_label.add_theme_font_size_override("bold_font_size", 26)
	tabs_label.add_theme_color_override("default_color", Art.INK)
	tabs_label.meta_underlined = false
	tabs_label.meta_clicked.connect(func(meta: Variant) -> void: switch_book(int(str(meta))))
	lcol.add_child(tabs_label)
	var sub := HBoxContainer.new()
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lcol.add_child(sub)
	found_label = Art.ink_label("", Art.CAVEAT, 500, 22, Art.INK_SOFT)
	found_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.add_child(found_label)
	page_label = Art.ink_label("", Art.CAVEAT, 500, 20, Art.INK_SOFT)
	sub.add_child(page_label)
	lcol.add_child(Art.rule_rect(51))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	lcol.add_child(gap)
	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 1)
	list_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lcol.add_child(list_box)
	for i in ROWS:
		var p := PanelContainer.new()
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				var at := int(picks[book]) / ROWS * ROWS + i
				if at < entries().size():
					picks[book] = at
					refresh()
		)
		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(h)
		var num := Art.ink_label("", Art.CAVEAT, 600, 21, Art.INK_SOFT)
		num.custom_minimum_size = Vector2(34, 0)
		h.add_child(num)
		var nm := Art.ink_label("", Art.LORA, 500, 16, Art.INK)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		var tally := Art.ink_label("", Art.CAVEAT, 700, 21, Art.INK_OK)
		h.add_child(tally)
		var mark := Control.new()   # a small scent smudge once it is studied
		mark.custom_minimum_size = Vector2(34, 22)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.draw.connect(draw_smudge.bind(mark, false))
		h.add_child(mark)
		list_box.add_child(p)
		rows.append({"panel": p, "num": num, "name": nm, "tally": tally, "mark": mark})
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lcol.add_child(fill)
	lcol.add_child(Art.rule_rect(52))
	lcol.add_child(Art.ink_label("[Esc] close    [W] [S] turn pages    [A] [D] creatures, bosses, plants or tally", Art.LORA_ITALIC, 400, 13, Art.INK_SOFT))

	# Right page: the open entry.
	var right := margin(Rect2(PAGE_W + 36, 34, PAGE_W - 92, PAGE_H - 70))
	right_col = VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 4)
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(right_col)
	r_name = Art.ink_label("", Art.CAVEAT, 700, 42, Art.INK)
	right_col.add_child(r_name)
	r_where = Art.ink_label("", Art.LORA_ITALIC, 400, 15, Art.INK_SOFT)
	r_where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r_where.custom_minimum_size = Vector2(PAGE_W - 100, 0)
	right_col.add_child(r_where)
	r_sketch = TextureRect.new()
	r_sketch.custom_minimum_size = Vector2(SKETCH)
	r_sketch.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	r_sketch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_child(r_sketch)
	r_notes = Art.ink_label("", Art.LORA, 400, 15, Art.INK)
	r_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r_notes.custom_minimum_size = Vector2(PAGE_W - 100, 0)
	right_col.add_child(r_notes)
	right_col.add_child(Art.rule_rect(53))
	r_study = Art.ink_label("", Art.CAVEAT, 600, 22, Art.INK_SOFT)
	right_col.add_child(r_study)
	r_stats = GridContainer.new()
	r_stats.columns = 2
	r_stats.add_theme_constant_override("h_separation", 18)
	r_stats.add_theme_constant_override("v_separation", 2)
	right_col.add_child(r_stats)
	for t in ["Health", "Attack", "Drops"]:
		var tl := Art.ink_label(t, Art.CAVEAT, 700, 21, Art.INK_SOFT)
		r_stats.add_child(tl)
		stat_titles.append(tl)
		var v := Art.ink_label("", Art.LORA, 500, 15, Art.INK)
		r_stats.add_child(v)
		stat_values.append(v)
	r_fight_head = Art.ink_label("How to beat it", Art.CAVEAT, 700, 21, Art.INK_SOFT)
	right_col.add_child(r_fight_head)
	r_fight = Art.ink_label("", Art.LORA, 400, 15, Art.INK)
	r_fight.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r_fight.custom_minimum_size = Vector2(PAGE_W - 100, 0)
	right_col.add_child(r_fight)

	# The colony's scent mark, pressed onto the corner of every page it has studied.
	stamp = Control.new()
	stamp.size = Vector2(150, 118)
	stamp.position = Vector2(PAGE_W * 2 - 196, 30)
	stamp.pivot_offset = stamp.size * 0.5
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.draw.connect(draw_smudge.bind(stamp, true))
	spread.add_child(stamp)

	# The sketch is drawn live in its own little world, in ink.
	sketch_vp = SubViewport.new()
	sketch_vp.size = SKETCH
	sketch_vp.transparent_bg = true
	sketch_vp.own_world_3d = true
	sketch_vp.msaa_3d = Viewport.MSAA_4X
	sketch_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sketch_vp)
	sketch_cam = Camera3D.new()
	sketch_cam.fov = 30.0
	sketch_vp.add_child(sketch_cam)
	var s := Shader.new()
	s.code = INK_SHADER
	ink_mat = ShaderMaterial.new()
	ink_mat.shader = s
	var o := Shader.new()
	o.code = OUTLINE_SHADER
	var om := ShaderMaterial.new()
	om.shader = o
	ink_mat.next_pass = om
	ink_flat = ShaderMaterial.new()
	ink_flat.shader = s
	r_sketch.texture = sketch_vp.get_texture()
	var ps := Shader.new()
	ps.code = POST_SHADER
	post_mat = ShaderMaterial.new()
	post_mat.shader = ps
	sketch_light = DirectionalLight3D.new()
	sketch_light.rotation = Vector3(-0.7, -0.9, 0.0)
	sketch_light.light_energy = 1.3
	sketch_vp.add_child(sketch_light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.5)
	sketch_vp.add_child(env)

func fit() -> void:
	var view := spread.get_viewport_rect().size
	var k := minf(1.0, minf((view.x - 40.0) / (PAGE_W * 2.0), (view.y - 40.0) / PAGE_H))
	spread.scale = Vector2(k, k)
	spread.position = ((view - Vector2(PAGE_W * 2, PAGE_H) * k) * 0.5).floor()

# ---------- Filling in the pages ----------

func refresh() -> void:
	var list := entries()
	var found := 0
	for e in list:
		if seen.has(e["id"]):
			found += 1
	if book == BOOK_TALLY:
		found_label.text = "%d beaten in all, %d mounds conquered" % [tally_total(), m.progression.colonies_destroyed]
	else:
		found_label.text = "%d of %d %s found" % [found, list.size(), String(BOOK_NAMES[book]).to_lower()]
	var tabs := PackedStringArray()
	for i in BOOK_NAMES.size():
		var t: String = BOOK_NAMES[i]
		tabs.append("[b][u]%s[/u][/b]" % t if book == i else "[url=%d]%s[/url]" % [i, t])
	tabs_label.text = "  |  ".join(tabs)
	var sel := int(picks[book])
	var first := sel / ROWS * ROWS
	var pages := int(ceil(list.size() / float(ROWS)))
	page_label.text = "page %d of %d" % [first / ROWS + 1, pages] if pages > 1 else ""
	for i in ROWS:
		var r: Dictionary = rows[i]
		var at := first + i
		(r["panel"] as PanelContainer).visible = at < list.size()
		if at >= list.size():
			continue
		var e: Dictionary = list[at]
		if book == BOOK_TALLY:
			(r["num"] as Label).text = "%d." % (at + 1)
			(r["name"] as Label).text = e["name"]
			(r["name"] as Label).add_theme_color_override("font_color", Art.INK)
			(r["tally"] as Label).text = e.get("word", str(e["count"]))
			(r["mark"] as Control).visible = false
			var ts := StyleBoxFlat.new()
			ts.bg_color = Color(0.45, 0.33, 0.12, 0.16) if at == sel else Color(0, 0, 0, 0)
			ts.content_margin_left = 6
			ts.content_margin_right = 6
			(r["panel"] as PanelContainer).add_theme_stylebox_override("panel", ts)
			continue
		var known := seen.has(e["id"])
		var k := int(kills.get(e["id"], 0))
		(r["num"] as Label).text = "%d." % (at + 1)
		(r["name"] as Label).text = e["name"] if known else "? ? ?"
		(r["name"] as Label).add_theme_color_override("font_color", Art.INK if known else Color(Art.INK_SOFT, 0.45))
		var need := study_needed(e)
		var marked := known and need > 0 and k >= need
		(r["tally"] as Label).text = "" if not known or need == 0 or marked else "|".repeat(k)
		var mark: Control = r["mark"]
		mark.visible = marked
		if marked:
			mark.set_meta("seed", hash(e["id"]))
			mark.set_meta("alarm", String(e["id"]).begins_with("boss_"))
			mark.queue_redraw()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.45, 0.33, 0.12, 0.16) if at == sel else Color(0, 0, 0, 0)
		st.corner_radius_top_left = 3
		st.corner_radius_bottom_right = 3
		st.content_margin_left = 6
		st.content_margin_right = 6
		st.content_margin_top = 1
		st.content_margin_bottom = 1
		(r["panel"] as PanelContainer).add_theme_stylebox_override("panel", st)
	if book == BOOK_TALLY:
		show_tally(list[mini(sel, list.size() - 1)])
	else:
		show_entry(list[sel])
	fit()

func show_entry(e: Dictionary) -> void:
	var id: String = e["id"]
	var known := seen.has(id)
	var k := int(kills.get(id, 0))
	var need := study_needed(e)
	var studied := k >= need
	var plant := bool(e.get("plant", false))
	r_name.text = e["name"] if known else "Not yet seen"
	var hint := "Explore to find this creature. Its page fills in once you have been near one."
	if plant:
		hint = "Explore to find this plant. Its page fills in once you have been close to one."
	elif id.begins_with("boss_"):
		hint = "A boss you have not met yet. Its page fills in once you have come near it."
	r_where.text = e["where"] if known else hint
	r_notes.text = e["notes"] if known else ""
	r_sketch.visible = known
	if known and sketch_id != id:
		build_sketch(e)
	var rest := known and studied
	r_study.visible = known and need > 0
	stamp.visible = known and need > 0 and studied
	if stamp.visible:
		stamp.set_meta("seed", hash(id))
		stamp.set_meta("alarm", id.begins_with("boss_"))
		stamp.rotation = deg_to_rad(float(hash(id) % 31) - 15.0)
		stamp.queue_redraw()
	if known and not studied:
		r_study.text = ("Pulled up %d of %d. Pull up more to learn about it." if plant else "Beaten %d of %d. Beat more to learn its ways.") % [k, need]
	elif known:
		r_study.text = ("Scent-marked by the colony (pulled up %d)" if plant else "Scent-marked by the colony (beaten %d)") % k
	r_stats.visible = rest
	r_fight_head.visible = rest
	r_fight.visible = rest
	(stat_titles[0] as Label).visible = not plant
	(stat_values[0] as Label).visible = not plant
	(stat_titles[1] as Label).text = "Gives" if plant else "Attack"
	(stat_titles[2] as Label).text = "Grows" if plant else "Drops"
	r_fight_head.text = "How to use it" if plant else "How to beat it"
	if rest and plant:
		(stat_values[1] as Label).text = e["gives"]
		(stat_values[2] as Label).text = e["grows"]
		r_fight.text = e["use"]
	elif rest:
		(stat_values[0] as Label).text = e["health"]
		(stat_values[1] as Label).text = e["attack"]
		(stat_values[2] as Label).text = e["drops"]
		r_fight.text = e["fight"]

# Builds the creature's own model in the sketch world and dresses every part in ink.
func build_sketch(e: Dictionary) -> void:
	var id: String = e["id"]
	sketch_id = id
	var colour := false   # plants of leaf cards are drawn in colour and inked afterwards
	if sketch_pivot != null:
		sketch_pivot.queue_free()
	sketch_pivot = Node3D.new()
	sketch_vp.add_child(sketch_pivot)
	var body := Node3D.new()
	sketch_pivot.add_child(body)
	match id:
		"firefly":
			body.add_child(FireflyModel.new())
		"beetle":
			body.add_child(BeetleModel.new())
		"spider":
			body.add_child(SpiderModel.new())
		"dragonfly":
			body.add_child(DragonflyModel.new())
		"fish", "pickerel":
			var f := FishModel.new()
			f.kind = FishModel.PICKEREL if id == "pickerel" else FishModel.PERCH
			body.add_child(f)
		"termite_worker", "termite_soldier", "termite_queen":
			var t := TermiteModel.new()
			t.caste = {"termite_worker": TermiteModel.WORKER, "termite_soldier": TermiteModel.SOLDIER, "termite_queen": TermiteModel.QUEEN}[id]
			body.add_child(t)
		"red_worker", "red_soldier", "red_queen":
			var am := AntModel.new()
			am.caste = {"red_worker": AntModel.WORKER, "red_soldier": AntModel.SOLDIER, "red_queen": AntModel.QUEEN}[id]
			body.add_child(am)
		"centipede":
			build_centipede(body)
		"worm":
			var wk := WormModel.new()
			var wh := Node3D.new()
			wh.position = Vector3(0, 0.6, -0.2)
			body.add_child(wh)
			wk.build_head(wh)
			for i in TunnelWorm.SEGMENTS:
				var node := Node3D.new()
				node.position = Vector3(0, 0.55, 0.7 + float(i) * TunnelWorm.SEG_SPACING)
				body.add_child(node)
				wk.build_segment(node, i, TunnelWorm.SEGMENTS)
			BugParts.end()
		"grasshopper", "pill_bug", "woolly_bear", "dung_beetle", "mantis", "pseudoscorpion", "boss_sand_scorpion", "boss_orchid_empress":
			var maker: Crawler
			match id:
				"grasshopper": maker = Grasshopper.new()
				"pill_bug": maker = PillBug.new()
				"woolly_bear": maker = WoollyBear.new()
				"dung_beetle": maker = DungBeetle.new()
				"boss_sand_scorpion": maker = Scorpion.new()
				"boss_orchid_empress": maker = (load("res://creatures/orchid_empress.gd") as GDScript).new()
				_:
					var bh := BiomeHunter.new()
					bh.kind = BiomeHunter.Kind.MANTIS if id == "mantis" else BiomeHunter.Kind.PSEUDOSCORPION
					maker = bh
			borrow_body(maker, body)
		"antlion":
			var al := Antlion.new()
			var holder := Node3D.new()
			al.build_body(holder)
			body.add_child(holder)
			al.free()
		"water_strider":
			var ws := Node3D.new()
			WaterStrider.build_body(ws, false)
			body.add_child(ws)
		"butterfly":
			var bf := Butterflies.new()
			var arrays := bf.build_mesh().surface_get_arrays(0)
			bf.free()
			# Turned over and tilted to face the camera, wings spread, with every normal facing the camera so the ink
			# shades it lit.
			# The two sides of the body are mirrored, so their triangles wind opposite ways: each is added both ways
			# round, so none is culled.
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var n := verts.size()
			for t in range(0, n, 3):
				for k in [0, 2, 1]:
					verts.append(verts[t + k])
					cols.append(cols[t + k])
			var normals := PackedVector3Array()
			normals.resize(verts.size())
			normals.fill(Vector3.DOWN)
			arrays = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_COLOR] = cols
			arrays[Mesh.ARRAY_NORMAL] = normals
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var wi := MeshInstance3D.new()
			wi.mesh = mesh
			wi.rotation = Vector3(deg_to_rad(55.0), 0.0, PI)
			wi.set_meta("flat", true)   # no outline pass: on a flat sheet it would cover the whole wing (ink_all)
			body.add_child(wi)
		"boss_broodmother":
			body.add_child(SpiderModel.new())
		"boss_ironback", "boss_keeper":
			body.add_child(BeetleModel.new())
		"boss_elder_centipede":
			build_centipede(body)
		"clock":
			var c := SeedClock.new()
			body.add_child(c)
			Registry.remove(c, "seed_clocks")
		"spring":
			var sg := SpringGrass.new()
			body.add_child(sg)
			Registry.remove(sg, "springs")
			colour = true   # the blade is bent over in its own shader, so it keeps its own materials
		_:
			if e.has("flora"):
				var fid := int(e["flora"])
				var mi := MeshInstance3D.new()
				mi.mesh = Flora.get_mesh(fid)
				body.add_child(mi)
				if fid in [20, 21, 27]:
					colour = true
					mi.material_override = Flora.make_material(fid, 1000.0, 2000.0)
	if not colour:
		ink_all(body)
	r_sketch.material = post_mat if colour else null
	sketch_light.visible = colour
	# Frame it: centre the model and pull the camera back until it fits.
	var box := AABB()
	var first := true
	for n in all_meshes(body):
		var gi := n as VisualInstance3D
		var b := gi.global_transform * gi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	body.position = -box.get_center()
	# Back the camera off until the whole thing fits, looking down at it a little.
	var tilt := deg_to_rad(20.0)
	var half_v := tan(deg_to_rad(sketch_cam.fov * 0.5))
	var half_h := half_v * float(SKETCH.x) / float(SKETCH.y)
	var wide := maxf(box.size.x, box.size.z)
	var tall := box.size.y * cos(tilt) + wide * sin(tilt)
	var dist := maxf(tall * 0.5 / half_v, wide * 0.5 / half_h) * 1.02 + wide * 0.3
	sketch_cam.position = Vector3(0, sin(tilt), cos(tilt)) * maxf(dist, 0.3)
	sketch_cam.look_at(Vector3.ZERO)
	sketch_pivot.rotation.y = 0.6

func build_centipede(body: Node3D) -> void:
	var kit := CentipedeModel.new()
	var head := Node3D.new()
	head.position = Vector3(0, 0.55, -0.4)
	body.add_child(head)
	kit.build_head(head)
	for i in Centipede.SEGMENTS:
		var node := Node3D.new()
		node.position = Vector3(0, 0.55, 0.25 + i * Centipede.SEG_SPACING)
		body.add_child(node)
		kit.build_segment(node, i, Centipede.SEGMENTS)
	BugParts.end()
	for t in 3:
		kit.animate(0.05, 0.0)   # sets the legs down in their resting pose

# Builds a crawler's body the way it builds its own (build_model), without ever putting the creature in the world,
# and keeps only the body. The dung beetle's ball comes along, set beside it.
func borrow_body(maker: Crawler, body: Node3D) -> void:
	maker.build_model()
	var br: Node3D = maker.get("body_root")
	maker.remove_child(br)
	body.add_child(br)
	if maker is DungBeetle:
		var db := maker as DungBeetle
		db.ball.get_parent().remove_child(db.ball)
		db.ball.top_level = false
		db.ball.position = Vector3(0, DungBeetle.BALL_R, 2.6)
		body.add_child(db.ball)
	maker.free()

# ---------- The colony's scent marks ----------
# Once the colony has learned a creature or plant, its page carries a pheromone smudge: a stain soaked into the paper,
# darker at its dried edge, with a few splashes and a trail of tiny ant footprints walking through it. Each page's
# smudge has its own shape (seeded by the entry). Bosses carry the alarm scent, a darker red-brown.
const SCENT := Color(0.66, 0.42, 0.12)
const ALARM_SCENT := Color(0.58, 0.18, 0.08)

func draw_smudge(c: Control, big: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(c.get_meta("seed", 1))
	var col: Color = ALARM_SCENT if bool(c.get_meta("alarm", false)) else SCENT
	var centre := c.size * 0.5
	var r := minf(c.size.x, c.size.y) * (0.36 if big else 0.4)
	# The stain: a few soft overlapping blobs, like scent soaked in and spread.
	var main := PackedVector2Array()
	for b in (4 if big else 3):
		var off := Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.22, 0.22)) * r if b > 0 else Vector2.ZERO
		var rb := r * (1.0 if b == 0 else rng.randf_range(0.45, 0.75))
		var pts := blob(centre + off, rb, rng, 36 if big else 20)
		c.draw_colored_polygon(pts, Color(col, 0.22 if b == 0 else 0.15))
		if b == 0:
			main = pts
	# The tide mark: as it dried, the scent gathered at the edge.
	var ring := main.duplicate()
	ring.append(main[0])
	c.draw_polyline(ring, Color(col.darkened(0.25), 0.5), 1.6 if big else 1.0, true)
	# Splashes round about.
	for i in (9 if big else 3):
		var a := rng.randf() * TAU
		var d := r * rng.randf_range(1.05, 1.45)
		var sr := rng.randf_range(1.2, 3.6) * (1.0 if big else 0.6)
		c.draw_circle(centre + Vector2(cos(a), sin(a)) * d, sr, Color(col, rng.randf_range(0.2, 0.4)), true, -1.0, true)
	if not big:
		return
	# A trail of tiny footprints, in pairs, walking right through the stain.
	var a0 := rng.randf() * TAU
	var dir := Vector2(cos(a0), sin(a0))
	var side := Vector2(-dir.y, dir.x)
	var wave := rng.randf_range(0.6, 1.2)
	var steps := 14
	for i in steps:
		var t := float(i) / float(steps - 1) * 2.0 - 1.0
		var p := centre + dir * t * r * 1.25 + side * sin(t * PI * wave) * r * 0.25
		var foot := side * (2.4 if i % 2 == 0 else -2.4)
		c.draw_circle(p + foot, 1.3, Color(col.darkened(0.45), 0.55), true, -1.0, true)
		c.draw_circle(p + foot + dir * 2.6, 1.0, Color(col.darkened(0.45), 0.45), true, -1.0, true)

# An uneven round outline: a circle whose radius wanders with a few slow waves.
static func blob(at: Vector2, r: float, rng: RandomNumberGenerator, n: int) -> PackedVector2Array:
	var waves := []
	for k in 3:
		waves.append(Vector3(float(k + 2), rng.randf() * TAU, rng.randf_range(0.05, 0.14)))
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		var k := 1.0
		for w: Vector3 in waves:
			k += sin(a * w.x + w.y) * w.z
		pts.append(at + Vector2(cos(a) * 1.15, sin(a)) * r * k)
	return pts

func all_meshes(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is GeometryInstance3D:
			out.append(c)
		out.append_array(all_meshes(c))
	return out

func ink_all(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).material_override = ink_flat if c.has_meta("flat") else ink_mat
			(c as GeometryInstance3D).transparency = 0.0
		elif c is Light3D or c is GPUParticles3D or c is CPUParticles3D:
			(c as Node3D).visible = false
		ink_all(c)
