class_name Main
extends Node3D

const RIVER_WIDTH := 17          # the river and its banks take this much of the world's edge
const RIVER_CENTER := 9.0        # distance of the river's middle from the world edge
const RIVER_BED_Y := 32.0        # the riverbed, flat
const RIVER_LEVEL := 37.5        # the water line, 5.5 deep. Constant all the way around.
# Biomes. The order matches the arrays below.
const FOREST := 0
const DESERT := 1
const HIGHLANDS := 2
const TUNDRA := 3
const SWAMP := 4
const SAVANNA := 5
const PLAINS := 6
const BIOME_NAMES := ["Forest", "Desert dunes", "Rocky highlands", "Frozen tundra", "Swamp", "Savanna", "Plains"]
const TREE_CHANCE := [1.0, 0.3, 0.3, 0.3, 0.6, 0.35, 0.35]  # how likely a plant site is accepted, per biome (the plant differs by biome)
const ROCK_CHANCE := [0.4, 0.5, 1.0, 0.6, 0.15, 0.3, 0.15]   # same for boulders
const BEETLE_CHANCE := [1.0, 0.2, 0.3, 0.1, 0.0, 1.0, 0.8]       # per biome: forest, desert, highlands, tundra, swamp (none), savanna
const CENTIPEDE_CHANCE := [0.8, 0.2, 0.8, 0.0, 1.0, 0.1, 0.2]
const FIREFLY_CHANCE := [0.5, 0.05, 0.1, 0.15, 1.0, 0.1, 0.4]
const DRAGONFLY_CHANCE := [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]   # per biome: dragonflies live in the forest only
const BIOME_WALK_SPEED := [1.0, 1.0, 1.0, 0.8, 0.85, 1.0, 1.0]   # walking speed in each biome (cold, mud slow you)
const BIOME_SPRINT_COST := [1.0, 1.6, 1.0, 1.0, 1.0, 1.0, 1.0]   # the heat drains sprint energy faster
const BIOME_TINT := [Color(1, 1, 1), Color(1.1, 1.0, 0.82), Color(0.96, 0.96, 1.0), Color(0.9, 0.96, 1.08), Color(0.86, 0.96, 0.86), Color(1.14, 1.02, 0.76), Color(0.97, 1.06, 0.93)]   # haze and sun colour
const ROCK_TINT := [Color(1, 1, 1), Color(1.5, 1.2, 0.8), Color(0.7, 0.72, 0.82), Color(0.9, 1.0, 1.15), Color(0.8, 1.0, 0.8), Color(1.3, 0.95, 0.75), Color(0.92, 1.0, 0.88)]
const BIOME_RESOURCES := [                             # what the resource sites in each biome hold
	["sugar", "pebble", "fiber", "resin"],
	["pebble", "resin", "resin", "pebble"],
	["pebble", "pebble", "pebble", "sugar"],
	["sugar", "sugar", "pebble", "fiber"],
	["fiber"],   # swamp: reeds, no natural sugar or resin
	["sugar", "sugar", "fiber", "pebble"],
	["sugar", "fiber", "fiber", "pebble"],
]
const HALF := 12000   # the world is 2 * HALF units across (multiple of 16): 24000 across. 12000 is about 33 minutes of walking from the start to the river.
const LAND := HALF - 24   # trees, pools, grass... stay inside this, clear of the river
const BIOME_FREQ := 0.002   # lower = bigger biomes. 0.002 means a biome is roughly 500 units across.
const HEIGHT_CHUNKS := 6      # chunks stack up to this layer, so the top of the world is 16 * this high (termite mounds are tall)
const CY_MIN := -5            # and down to this layer, so the ground is about three times as deep (the bottom is 16 * this)
const CAVE_THRESHOLD := 0.5   # higher = fewer, smaller caves
const SURFACE_BASE := 44.0     # roughly how high the ground surface sits
const POCKET_MIN_DEPTH := 22.0   # underground water starts at least this far below the surface
const POOL_CELL := 256         # the world is split into squares this big; each may hold one surface pool
const LAKE_CHANCE := 0.3       # chance that a forest square holds a big lake (the square with the start always does)
const POOL_CHANCE := 0.4       # chance that a square has a pool at all (lower = rarer)
const POCKET_CELL := 64        # squares for underground water pockets
const POCKET_TRIES := 6        # pocket attempts per square
const SOIL_PER_VOLUME := 0.5   # soil gained per unit of ground dug out
const DRINK_RATE := 30.0       # water gained per second while holding F
# Per region (a 32 x 32 square): how much of each thing is placed. Lower = emptier world.
const TREES_PER_REGION := 3.0
const BOULDERS_PER_REGION := 3.0
const GRASS_CLUMPS_PER_REGION := 110
const PEBBLES_PER_REGION := 60
const PICKUPS_PER_REGION := 6.0
const FIREFLIES_PER_REGION := 0.8
const SPIDERS_PER_REGION := 0.3
const BEETLES_PER_REGION := 0.3
const CENTIPEDES_PER_REGION := 0.25
const DRAGONFLIES_PER_REGION := 0.15
const BOSS_CHANCE := 0.25   # chance a region is a boss candidate (spacing then thins them out)
const BOSS_HOMES := {                 # the only biome(s) each boss spawns in
	"spider": [FOREST],               # Broodmother Spider: the forest
	"beetle": [HIGHLANDS],            # Ironback Beetle: the rocky highlands
	"centipede": [SWAMP],             # Elder Centipede: the swamp
	"mantis": [SAVANNA],              # Orchid Empress: the savanna
}
const BOSS_SPACING := 3     # no two bosses within this many regions (about 100 units)
const REGION_BUDGET_MS := 4.5   # time per frame spent building region content (trees, grass, flora): the slowest part to catch up
const ROYAL_WALL := 6.0          # how thick the undiggable walls around a living queen's cell are
const MOUND_CELL := 320         # the world is split into squares this big; each may hold a termite mound
const MOUND_CHANCE := [0.35, 0.4, 0.15, 0.0, 0.0, 0.9, 0.35]   # per biome: forest, desert, highlands, tundra, swamp, savanna, plains
const GREAT_CELL := Vector2i(8, -6)   # the square holding the Great Mound, about 3,300 units from the start
const MOUND_START_CLEAR := 150.0    # no mounds this close to the start, and rarer out to 700
const EVICT_COLS := 22.0         # unload terrain farther than this many columns (16 units each); page edits to disk first
const GRASS_MIN_HEIGHT := 0.8
const GRASS_MAX_HEIGHT := 2.0
const PEBBLE_SOLID_MIN := 0.5   # pebbles at least this big are solid; smaller ones you walk over
const DIG_RADIUS := 2.0
const SMOOTH_RADIUS := 3.0
const BRUSH_MIN := 1.4          # smallest dig size
const BRUSH_MAX := 3.5          # largest dig size for any ant. Each class has its own limit (dig_max in ant.gd).
const BRUSH_STEP := 0.4         # change per mouse wheel notch or [ ] press
const HOLD_DELAY := 0.35       # a click digs once; holding past this repeats the dig
const DIG_INTERVAL := 0.14     # seconds between digs while holding
const REACH := 30.0
const STORAGE_XZ := Vector2(8, 8)
const STORAGE_RADIUS := 3.0
const FIREFLY_RESPAWN_SECONDS := 60.0
const SPRAY_RANGE := 10.0              # how far the acid spray reaches
const SPRAY_DPS := 25.0                # damage per second to what it hits
const QUEEN_MENU_RANGE := 6.0          # how close to your queen to change class
const SOIL_PER_ROCK := 15.0            # soil used to make one rock (Y, soldiers)
const ROCK_SPEED := 32.0
const ROCK_DAMAGE := 40.0
const ROCK_COOLDOWN := 0.55
const ACID_DRAIN := 25.0               # acid used per second of spraying
const ACID_REGEN := 12.0               # acid regained per second when not spraying
# World streaming (the detailed voxel ground only reaches about 224 units; a middle-distance picture and a far picture, both made from the height formula alone, cover everything beyond).
# Terrain is generated and drawn in columns of 16 x 16 units around the ant.
const DATA_RADIUS := 16       # columns of terrain data kept generated around the ant
const MESH_RADIUS := 12       # columns actually drawn (about 224 units; beyond it the middle-distance and far pictures take over)
const COLLISION_COLS := 7.0   # only ground this close is solid; farther ground is just a picture, which is much cheaper
const TERRAIN_FADE_START := 120.0   # the detailed ground starts to thin out here...
const TERRAIN_FADE_END := 180.0    # ...and is gone here, where the distant land takes over
const TREE_FADE_END := 190.0        # trees and rocks fade out by about here (at the default Draw distance)
static var tree_fade_end := TREE_FADE_END   # the actual distance, set from Draw distance (apply_draw_distance)
const GRASS_FADE_START := 70.0
const GRASS_FADE_END := 110.0
const GRASS_COLS := 9.0       # grass and pebbles are drawn only this close (there are far too many to draw all the way out)
# The deep ground is only generated when you are near it. Far columns get just the surface layers,
# which is what you see, so the land ahead of you appears much faster.
const DEEP_COLS := 5.0          # columns around you whose deep ground is generated too
const DEEP_SHALLOW := 24.0      # a far column is generated this far below its lowest ground
const DEEP_NEAR_MOUND := 62.0   # near a termite mound it goes much deeper, because the colony lives there
const ACTIVE_COLS := 4.0      # creatures only move and think this close
const REGION_SIZE := 32.0     # grass, rocks and trees are grouped in squares this big, shown only near the ant
const GEN_BUDGET_MS := 5.0    # time per frame spent generating terrain data
const DAY_LENGTH := 1200.0             # seconds for a full day and night (20 minutes)
const SPIDER_RESPAWN_SECONDS := 120.0
const BEETLE_RESPAWN_SECONDS := 150.0
const CENTIPEDE_RESPAWN_SECONDS := 150.0
const DRAGONFLY_RESPAWN_SECONDS := 420.0
const FISH_RESPAWN_SECONDS := 240.0
const TUNDRA_RESPAWN_SECONDS := 180.0   # woolly bears
const FISH_PER_REGION := 3.4            # in a lake region deep enough to hold fish
const FISH_AGGRESSIVE_SHARE := 0.14     # about one fish in seven is a biter (so a fuller lake is not a deadlier one)
const LAKE_SHELL_TRIES := 6             # shell sites tried per lake region (only deep bed counts)
const LAKE_PLANT_TRIES := 26            # water plants tried per lake region
const LAKE_BED_TRIES := 22              # stones, branches, litter, shells and stonewort tried per lake region
const PICKUP_RESPAWN_SECONDS := 90.0   # how long a spot takes to grow its resource back
const PIECE_ORDER := ["pebble_wall", "fiber_floor", "pillar"]

# Grass blades stand still (there is no wind in the grass) and lean away as you walk through them. The color varies
# per blade and brightens toward the tip.
const GRASS_SHADER = """
shader_type spatial;
render_mode cull_disabled;

// Grass blades that stand still, each a little different from its neighbours, and lean away from you as you pass
// through them.
global uniform vec3 ant_pos;
global uniform vec3 ant_fwd;
const float BODY_BACK = 0.6;    // how far your body reaches behind and ahead of your middle
const float BODY_FRONT = 0.7;
const float PRESS_NEAR = 0.3;   // blades rooted this close to your body lie nearly flat...
const float PRESS_FAR = 0.9;    // ...easing back up by this far out
const float PRESS_ANGLE = 1.05; // how far over (radians) a fully pressed blade lies
uniform float fade_start = 50.0;
uniform float fade_end = 78.0;
varying float tip;
varying float rnd;
varying vec2 kind;   // x: dry (golden savanna grass), y: dark (swamp)
varying float dist;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	tip = UV.y;
	kind = COLOR.rg;
	vec3 origin = MODEL_MATRIX[3].xyz;
	dist = length(origin - INV_VIEW_MATRIX[3].xyz);
	rnd = hash21(origin.xz * 0.7);
	VERTEX.x *= mix(0.65, 1.35, hash21(origin.xz * 1.9 + 3.0));   // some blades are slimmer than others

	// Blades rooted under or right beside your body are pressed flat, out from under you, so none pokes
	// through you; blades a little further off lean away as you pass. Neither happens when you are well
	// above them (up a tree) or below them (in a tunnel).
	mat3 M = mat3(MODEL_MATRIX);
	vec3 s2 = vec3(dot(M[0], M[0]), dot(M[1], M[1]), dot(M[2], M[2]));
	vec3 w = M * VERTEX;   // this point of the blade, from its root, in world space
	float level = (1.0 - smoothstep(1.5, 4.0, ant_pos.y - origin.y)) * (1.0 - smoothstep(0.8, 2.0, origin.y - ant_pos.y));
	// The nearest point of your body: a short line from your tail to your head.
	vec2 fwd = length(ant_fwd.xz) > 0.01 ? normalize(ant_fwd.xz) : vec2(0.0, -1.0);
	vec2 rel = origin.xz - ant_pos.xz;
	float along = clamp(dot(rel, fwd), -BODY_BACK, BODY_FRONT);
	vec2 off = rel - fwd * along;
	float d_body = length(off);
	vec2 out_dir = d_body > 0.01 ? off / d_body : vec2(-fwd.y, fwd.x) * (rnd > 0.5 ? 1.0 : -1.0);
	float press = (1.0 - smoothstep(PRESS_NEAR, PRESS_FAR, d_body)) * level;
	if (press > 0.0) {
		// Tip the whole blade over about its root, away from your body, curling the top a little further.
		vec3 dir = vec3(out_dir.x, 0.0, out_dir.y);
		vec3 axis = normalize(cross(vec3(0.0, 1.0, 0.0), dir));
		float ang = press * (PRESS_ANGLE + 0.2 * tip);
		w = w * cos(ang) + cross(axis, w) * sin(ang) + axis * dot(axis, w) * (1.0 - cos(ang));
	}
	vec2 away = origin.xz - ant_pos.xz;
	float d = length(away);
	float touch = (1.0 - smoothstep(0.6, 3.2, d)) * level * (1.0 - press);
	if (d > 0.01) {
		w += vec3(away.x, 0.0, away.y) / d * touch * 0.9 * tip * tip;
	}
	w.y -= touch * 0.15 * tip * tip * tip;   // a bent blade is a little lower

	// Back into the blade's own space, because each blade is rotated and stretched.
	VERTEX = (transpose(M) * w) / s2;
}

void fragment() {
	// Blades thin out with a fine dither toward the edge of the grass, so it never pops in.
	if (hash21(FRAGCOORD.xy) > 1.0 - smoothstep(fade_start, fade_end, dist)) {
		discard;
	}
	float rnd2 = hash21(vec2(rnd * 91.7, rnd * 13.3 + 4.0));
	// Green grass: deep at the root, yellow-green at the tip, a few blades more golden.
	vec3 g_root = mix(vec3(0.07, 0.26, 0.06), vec3(0.12, 0.34, 0.08), rnd);
	vec3 g_tip = mix(vec3(0.38, 0.60, 0.14), vec3(0.62, 0.70, 0.20), rnd2);
	vec3 green = mix(g_root, g_tip, smoothstep(0.0, 1.0, tip));
	// Savanna grass: dark at the root, rich gold in the middle, pale straw at the tip. Each blade leans toward
	// reddish tan, sun-bleached straw or a last bit of olive, so a field is never one colour.
	vec3 d_root = vec3(0.26, 0.19, 0.08);
	vec3 d_mid = mix(mix(vec3(0.70, 0.52, 0.18), vec3(0.58, 0.34, 0.14), smoothstep(0.55, 1.0, rnd)), vec3(0.55, 0.55, 0.20), smoothstep(0.88, 1.0, rnd2));
	vec3 d_tip = mix(vec3(0.95, 0.84, 0.52), vec3(0.85, 0.66, 0.34), rnd2);
	vec3 dry = mix(mix(d_root, d_mid, smoothstep(0.0, 0.5, tip)), d_tip, smoothstep(0.5, 1.0, tip));
	vec3 base = mix(green, dry, kind.x);
	base = mix(base, base * vec3(0.5, 0.65, 0.55), kind.y);
	ALBEDO = base;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	BACKLIGHT = base * 0.8 * tip;   // sunlight glows through the blades from behind
}
"""

# Water: a see-through surface with moving ripples and a brighter shine at glancing angles.

var world := World.new()
var terrain := Terrain.new()   # ground, biomes, caves, lakes: see terrain.gd
var perf := PerfMonitor.new()   # F3 timing panel: see perf_monitor.gd
var hill_grass := HillGrass.new()   # real grass blades on the plains hills: see hill_grass.gd
var content := Content.new()   # trees, flora, pickups, cave contents: see content.gd
var compass := Compass.new()   # the compass strip at the top of the screen: see compass.gd
var progression := Progression.new()   # tiers and goals: see progression.gd
const JournalUI := preload("res://ui/journal.gd")
var journal = JournalUI.new()   # the field journal of creatures and plants (opened from the Esc menu): see ui/journal.gd
var save := SaveGame.new()   # saving and loading: see save_game.gd
var rival := Rival.new()   # the first rival red ant nest you meet: see rival.gd
var dominion := Dominion.new()   # the forest's ruling red wood ants, the Rufa Thatch, and all their nests: see dominion.gd
var ant_colonies := AntColonies.new()   # every biome's rival ant colony, the forest's among them: see ant_colonies.gd
var debug := DebugTools.new()   # test teleports (backslash key) and printouts: see debug_tools.gd
var stream := Streaming.new()   # loading, meshing and forgetting the world: see streaming.gd
var disasters := Disasters.new()   # rockfall and other events: see disasters.gd
var raids := Raids.new()   # night raids on your colony: see raids.gd
var springs: Springs       # spring grass blades that fling the ant: see springs.gd
var travel: Travel         # seed gliding, finds along the way, rain showers: see travel.gd
var weather: Weather       # what the sky does: rain, thunderstorms, sandstorms, snow, mist: see weather.gd
var ambience: Ambience     # birds, crickets, frogs, rain, wind and thunder, from recordings: see ambience.gd
var umbrella: Node         # the leaf umbrella you can craft and hold in the rain: see umbrella.gd
var gathering: Gathering   # [E] to pick up resources and finds: see gathering.gd
var scent: Scent           # [Z] to smell what is nearby: see scent.gd
var mound_raid: MoundRaid  # raiding termite mounds: its HUD, termite scent ([Shift+Z]), spoiling nurseries: see mound_raid.gd
var rafting: Rafting       # leaf rafts on the rivers and the current: see rafting.gd
var outposts: Outposts     # satellite nests out in the world: see outposts.gd
var rides: CreatureRides   # riding a tired beetle or a dazed dragonfly: see creature_rides.gd
var sleeping: Sleeping     # sleeping in a nest chamber to pass the night: see sleeping.gd
var upgrades: Upgrades     # your ant's level and XP: see upgrades.gd
var xp_bar: XpBar          # the XP bar under the compass: see xp_bar.gd
var settling: Settling     # shallow dig holes fill back in after a while: see settling.gd
var speed_feel: SpeedFeel   # makes speed feel fast: wider view, footstep bob, dust, wind: see speed_feel.gd
var mould: Molding         # moulding sculptures out of wet mud (Shift+B): see molding.gd
var paint: Painting        # dyeing the ground, tunnels and sculptures, and stencilled signs (the Alt wheel's paint tab): see painting.gd
var dig := Digging.new()   # digging, filling, smoothing: see digging.gd
var planting: Planting   # seeds and planting (Shift+G): see planting.gd
var cover := GroundCover.new()   # ground you burnt or cleared, and bushes you burnt: see ground_cover.gd
var targeting := Targeting.new()   # lock-on for fights: see targeting.gd
var abilities := Abilities.new()   # acid spray, classes, rocks, fire: see abilities.gd
var building := Building.new()   # placing things, the build ghost, colony storage: see building.gd
var ui := GameHud.new()   # HUD, bars, map updates, messages: see game_hud.gd
var pop := Population.new()   # creature spawns and termite colonies: see population.gd
var atmos := Atmosphere.new()   # sky, day and night, fog, biome tint: see atmosphere.gd
var gfx := Graphics.new()   # picture quality and effects, minus key cycles it: see graphics.gd
var settings: Settings      # your settings and key bindings, kept between worlds: see settings.gd
var settings_menu           # the Esc menu: see ui/settings_menu.gd
var hints: Hints            # first-time hints: see hints.gd
var water := Water.new()   # all the water: see water.gd   # all the water: see water.gd
var material := ShaderMaterial.new()   # the ground: see terrain_look.gd
const FLORA_PATCHES_PER_REGION := 22
const LANDMARK_CHANCE := 0.5   # chance a region has one landmark (log, stump, bottle cap)
var ant: Ant
var storage_pos := Vector3.ZERO
var storage_ui: StorageUI
var storage_open_frame := -1
var world_map: WorldMap
var pheromone: Pheromone
var hiding: Hiding
var sky_life: SkyLife
var butterflies: Butterflies
var swamp_life: SwampLife   # leeches, duckweed, lily pads, bubbles and marsh lights in the swamp: see swamp_life.gd
var tundra_life: TundraLife   # snow fleas (and frost and aurora): see tundra_life.gd
var desert_bloom: DesertBloom   # flowers coming up after a sandstorm: see desert_bloom.gd
var cold: Cold   # the tundra's cold: warmth, freezing, frost on the screen: see cold.gd
var far_terrain: FarTerrain     # the coarse picture out to the horizon
var mid_terrain: FarTerrain     # a finer picture of the middle distance, between the detailed ground and the horizon
var show_help := false   # F1 toggles the full controls list
var queen: Placeable = null   # the colony's queen, once placed

# Scenery (grass, pebbles). Each entry: {"mm": MultiMesh, "pos": Array, "hidden": Array}

# Digging state

# Building state
var crafting: Crafting

# Saves when the window is closed.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and save != null:
		save.save_now(false, true)

func _exit_tree() -> void:
	stream.collect_workers(true)

func _ready() -> void:
	# Physics runs 30 steps a second (project settings), and things moved by physics are drawn smoothly between the
	# steps (physics interpolation). Only what physics moves is smoothed: the ant (ant.gd) and creatures
	# (creature.gd) switch it on for themselves; everything else, moved every frame or not at all, is left as it is.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# How deep in the earth a point is (creature.gd earth_at): above 0 is inside. Ground that is not loaded
	# yet counts as open air.
	Creature.earth_at = func(p: Vector3) -> float:
		if world.get_chunk(world.world_to_chunk(floori(p.x), floori(p.y), floori(p.z))) == null:
			return -1.0
		return world.sample_density(p)
	# Digs a real hole in the ground (creature.gd dig_at): the Keeper of the Stones tunnelling under you.
	Creature.dig_at = func(p: Vector3, r: float) -> void:
		var dirty := world.dig_sphere(p, r)
		if dirty.is_empty():
			return
		stream.mark_edited(dirty)
		stream.queue_remesh(dirty, p)
		dig.clear_decor_near(p, r + 1.0)
		content.wake_pickups(p, r + 1.0)
		water.mark_water_dirty(p, r + 1.0)
		if settling != null:
			settling.note_dig(p, r)   # it fills back in after a while, like a hole you dig
	settings = Settings.new()
	settings.setup(self)
	get_tree().root.add_child.call_deferred(settings)   # last under the root, so it sees each key first
	stream.setup(self)
	atmos.setup(self)
	gfx.setup(self)
	pop.setup(self)
	ui.setup(self)
	building.setup(self)
	abilities.setup(self)
	targeting.setup(self)
	dig.setup(self)
	add_child(cover)
	cover.setup(self)
	planting = Planting.new()
	add_child(planting)
	planting.setup(self)
	disasters.setup(self)
	raids.setup(self)
	water.setup(self)
	terrain.setup(self)
	content.setup(self)
	hill_grass.setup(self)
	perf.setup(self)
	save.setup(self)
	progression.setup(self)
	add_child(progression)
	journal.setup(self)
	add_child(journal)
	add_child(water)
	add_child(content)
	add_child(save)
	atmos.setup_environment()
	ui.setup_crosshair()
	ui.setup_hud()
	ui.setup_map()
	terrain.setup_noise()
	rival.setup(self)     # where the first red ants' nest stands (needs the terrain's noise)
	dominion.setup(self)  # and where the rest of their nests stand
	ant_colonies.setup(self)   # and the other biomes' colonies, each a different kind of ant
	save.load_file()      # reads your save, if there is one
	save.restore_early()  # destroyed colonies, time of day
	if save.has_save:
		cover.restore_state(save.data.get("cover", {}))   # before any scenery is built over it
		planting.restore_state(save.data.get("planting", {}))
	stream.setup_terrain_material()
	building.setup_ghost()

	stream.generate_terrain()

	create_storage()

	ant = Ant.new()
	add_child(ant)
	FootGround.skip = [ant.get_rid()]   # creatures' feet never stand on you (foot_ground.gd)
	Campfire.player = ant   # campfires show "[E] relight" or "[E] add fiber" when you are beside them
	pheromone = Pheromone.new()
	pheromone.ant = ant
	pheromone.home_at = func(p: Vector3) -> Vector3: return outposts.home_from(p) if outposts != null else ant.spawn_point
	add_child(pheromone)
	springs = Springs.new()
	springs.setup(self)
	add_child(springs)
	travel = Travel.new()
	add_child(travel)
	travel.setup(self)
	weather = Weather.new()
	add_child(weather)
	weather.setup(self)
	ambience = Ambience.new()
	add_child(ambience)
	ambience.setup(self)
	gathering = Gathering.new()
	add_child(gathering)
	gathering.setup(self)
	scent = Scent.new()
	add_child(scent)
	scent.setup(self)
	mound_raid = MoundRaid.new()
	add_child(mound_raid)
	mound_raid.setup(self)
	rafting = Rafting.new()
	add_child(rafting)
	rafting.setup(self)
	outposts = Outposts.new()
	add_child(outposts)
	outposts.setup(self)
	rides = CreatureRides.new()
	add_child(rides)
	rides.setup(self)
	sleeping = Sleeping.new()
	add_child(sleeping)
	sleeping.setup(self)
	upgrades = Upgrades.new()
	add_child(upgrades)
	upgrades.setup(self)
	xp_bar = XpBar.new()
	xp_bar.setup(self)
	add_child(xp_bar)
	settling = Settling.new()
	add_child(settling)
	settling.setup(self)
	speed_feel = SpeedFeel.new()
	add_child(speed_feel)
	speed_feel.setup(self)
	mould = Molding.new()
	add_child(mould)
	mould.setup(self)
	if save.has_save:
		mould.restore_state(save.data.get("sculpt", {}))
	paint = Painting.new()
	add_child(paint)
	paint.setup(self)
	if save.has_save:
		paint.restore_state(save.data.get("signs", {}))
	Woodlands.setup(self)   # each woodland's own ground, grass and light (woodlands.gd)
	hiding = Hiding.new()
	hiding.setup(self, ant)
	add_child(hiding)
	var rustle = preload("res://managers/sound/bush_rustle.gd").new()   # leaves rustling as you push through bushes
	rustle.setup(self, ant)
	add_child(rustle)
	var steps = preload("res://managers/sound/ant_steps.gd").new()   # the feather-light patter of the ant's legs
	steps.setup(self, ant)
	add_child(steps)
	sky_life = SkyLife.new()
	add_child(sky_life)
	butterflies = Butterflies.new()   # over the plains by day (butterflies.gd)
	butterflies.m = self
	add_child(butterflies)
	swamp_life = SwampLife.new()
	add_child(swamp_life)
	swamp_life.setup(self)
	tundra_life = TundraLife.new()
	add_child(tundra_life)
	tundra_life.setup(self)
	desert_bloom = DesertBloom.new()
	add_child(desert_bloom)
	desert_bloom.setup(self)
	cold = Cold.new()
	add_child(cold)
	cold.setup(self)
	# The detailed ground reaches 84 to 276 units. A medium-detail picture (grid of 8)
	# out to 560, and past that a coarse one (grid of 16) to the horizon. Each is drawn lower than the
	# one inside it, so the finer one always wins where they overlap.
	# Keep the backing grid continuous. Its opening follows the ant each
	# frame, independently of the slower, snapped grid rebuilds.
	mid_terrain = make_far_terrain(560.0, 8.0, 0.0, 2.5, 40.0, 48.0, 0.14, false)
	far_terrain = make_far_terrain(900.0, 16.0, 440.0, 4.0, 64.0, 480.0, 0.55, true)
	atmos.setup_headlamp()   # needs the ant's camera, which exists once the ant is in the scene
	gfx.start()              # same: it adds depth of field and floating dust to that camera
	settings_menu = load("res://ui/settings_menu.gd").new()
	add_child(settings_menu)
	settings_menu.setup(settings)
	settings_menu.on_resume = close_settings
	settings_menu.on_save = func(): save.save_now()
	settings_menu.on_journal = func():
		close_settings()
		journal.toggle()
	settings_menu.on_quit = func():
		save.save_now(false, true)
		get_tree().quit()
	hints = Hints.new()
	add_child(hints)
	hints.setup(self)
	settings.apply_all()
	ant.position = storage_pos + Vector3(-6, 15, 0)
	ant.deposit_requested.connect(_on_deposit)
	ant.respawned.connect(_on_respawned)
	ant.water_surface = water.water_surface_at
	ant.movement_ready = player_movement_ready

	debug.setup(self)
	debug.print_nearest_mounds()
	debug.print_nearest_lakes()
	debug.print_nearest_farms()
	if save.has_save:
		save.restore_ant()
		save.restore_map()
	crafting = Crafting.new()
	crafting.outposts = outposts
	crafting.ant = ant
	add_child(crafting)
	umbrella = preload("res://managers/umbrella.gd").new()
	add_child(umbrella)
	umbrella.setup(self)
	crafting.crafted.connect(func(type: String):
		if type == "umbrella":
			umbrella.made())
	crafting.arc.paint = paint   # the wheel's paint tab picks dye colours and takes out the dye (hotbar_arc.gd)
	crafting.arc.game = self
	crafting.took_up.connect(func(t: String):
		if t == "umbrella":
			show_message("Leaf umbrella open. Rain can't hurt you.")
		elif t == "leaf_boat":
			show_message("Your leaf boat. Stand at the water's edge (or swim) and press E to launch it.")
		else:
			show_message("Holding %s. Left click to place it." % Crafting.RECIPES[t]["label"]))
	storage_ui = StorageUI.new()
	storage_ui.ant = ant
	add_child(storage_ui)
	crafting.progression = progression
	save.restore_crafting()
	compass.setup(self)
	add_child(compass)
	abilities.setup_spray()
	abilities.build_class_menu()
	abilities.setup_douse()
	ant.plate_broke.connect(func(): show_message("A shell plate cracked and fell off. %s" % ("%d left." % ant.armor if ant.armor > 0 else "Craft a new one from shells.")))
	ant.died.connect(func():
		if ant.starved:
			ant.starved = false
			show_message("You starved. You woke at %s. Carry sugar and eat it with [T]." % outposts.last_spot)
		else:
			show_message("You were killed. You woke at %s." % outposts.last_spot + ("" if is_instance_valid(queen) else " Place a queen to wake beside her.")))
	ant.dash_hit_creature.connect(func(_c): show_message("Dash hit!"))
	ant.leech_on.connect(func(n: int): show_message("A leech latched on! (%d) It drains your health. Eat sugar [T] to get it off, and keep out of the swamp water: cross it in a leaf boat (craft menu)." % n))
	crafting.crafted.connect(func(t: String):
		if t != "umbrella":   # the umbrella says its own (umbrella.gd made())
			show_message(("You are wearing %d shell plate(s)." % ant.armor) if t == "shell_armor" else ("Crafted %s. It is in your hotbar." % Crafting.RECIPES[t]["label"])))

	await run_loading()   # last, once everything is set up: the game runs behind the screen while the view fills in

# Draw distance (settings.gd): how many columns of detailed ground are drawn round you. Everything that sits
# on that ground follows it: the ground's own fade, the trees and rocks, and where the stand-in trees of the
# middle-distance picture take over (they fade in as the real ones fade out, so there is no gap).
func apply_draw_distance(cols: int) -> void:
	stream.mesh_radius = cols
	var ground_r := float(cols) * 16.0
	var old_end := tree_fade_end
	tree_fade_end = ground_r - 6.0
	if material != null:
		material.set_shader_parameter("fade_end", ground_r - 12.0)
		material.set_shader_parameter("fade_start", maxf(52.0, ground_r - 72.0))
	if mid_terrain != null:
		mid_terrain.set_handover(tree_fade_end)
	# Scenery already standing keeps the distance it was made with, so update it.
	if absf(old_end - tree_fade_end) > 0.5:
		for key in stream.region_nodes:
			retune_fade(stream.region_nodes[key], old_end)

func retune_fade(n: Node, old_end: float) -> void:
	for ch in n.get_children():
		var g := ch as GeometryInstance3D
		if g != null and absf(g.visibility_range_end - old_end) < 0.5:
			g.visibility_range_end = tree_fade_end
		if ch.get_child_count() > 0:
			retune_fade(ch, old_end)

# ---------- Opening the game ----------
# Everything slow that is better done before you play than the first time it is needed, behind a loading screen
# (ui/loading_screen.gd) that says what is being made and how far along it is: every tree, log and plant (the trees
# come from their bake on disk after the first launch, content.gd warm_steps), every creature, and the ground
# around you. The game is paused meanwhile, and the screen hands back to the engine between steps so it keeps
# being drawn.
signal loaded
var loading := true
func run_loading() -> void:
	var screen := LoadingScreen.new()
	add_child(screen)   # under this node, not the root: the root is still busy adding this scene when this runs
	get_tree().paused = true
	if settings_menu != null:
		settings_menu.process_mode = Node.PROCESS_MODE_DISABLED   # no pause menu while it loads
	await get_tree().process_frame
	var steps: Array = content.warm_steps()
	steps.append(["Waking the creatures", func() -> void:
		CreatureKinds.warm(self)
		pop.warm_creatures()])
	# Shares of the bar: the making of things, then the ground (the slowest part).
	var making := 0.35
	for i in steps.size():
		screen.set_stage(str(steps[i][0]), making * float(i) / float(steps.size()))
		await get_tree().process_frame
		(steps[i][1] as Callable).call()
	screen.set_stage("Digging out the world", making)
	await get_tree().process_frame
	var start := ant.global_position if save.has_save else Vector3(2, SURFACE_BASE, 8)
	var ground := 0.65   # the bar at the end of the ground right around you; the rest is everything you can see
	await stream.preload_world_staged(start, func(f: float) -> void:
		screen.set_stage("Digging out the world" if f < 0.45 else ("Growing the land" if f < 0.8 else "Shaping the ground"),
			making + (ground - making) * f))
	# Then everything in view: the ground out to the draw distance, its trees and grass, the middle and far
	# pictures, the water. The game runs for this (streaming builds it), with you held still and unhurt behind
	# the screen, which only lifts once nothing is left to build.
	get_tree().paused = false
	await settle_world(func(f: float) -> void: screen.set_stage("Filling in the view", ground + (1.0 - ground) * f))
	end_loading(screen)
	loaded.emit()

# Holds you still and safe and keeps building until everything in view is done (world_left() reaches nothing and
# stays there for a moment), moving the bar from `from` to `to` as the work runs down.
const SETTLE_QUIET_FRAMES := 20
const SETTLE_LIMIT_MS := 120000   # never keeps you waiting longer than this, whatever is still going
func settle_world(report: Callable) -> void:
	loading = true
	# The game itself stops behind the screen (creatures, raids, hunger, cold, the ant: nothing can hurt you while
	# you wait); only the building of the world goes on, run by a helper that keeps going through the pause.
	get_tree().paused = true
	var builder := WorldBuilder.new()
	builder.m = self
	add_child(builder)
	# Behind the screen nothing needs to keep real time, so a slow frame runs one physics step, not several to catch
	# up: the frame's time goes to building instead (end_loading puts it back).
	Engine.max_physics_steps_per_frame = 1
	ant.invuln = 1.0e9
	ant.velocity = Vector3.ZERO
	var peak := 1
	var quiet := 0
	var began := Time.get_ticks_msec()
	while quiet < SETTLE_QUIET_FRAMES and Time.get_ticks_msec() - began < SETTLE_LIMIT_MS:
		await get_tree().process_frame
		var left := world_left()
		peak = maxi(peak, left)
		quiet = quiet + 1 if left == 0 else 0
		report.call(1.0 - float(left) / float(peak))
	builder.queue_free()

# Builds the world while the game is paused behind a loading or death screen (settle_world).
class WorldBuilder extends Node:
	var m: Main
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _process(delta: float) -> void:
		m.build_world(delta)

# Only the parts of a frame that build the world: the ground and scenery, grass, the far pictures, the water.
func build_world(delta: float) -> void:
	var t_main := perf.mark()
	stream.stream_world(delta)
	hill_grass.update(delta)
	stream.process_remesh_queue()
	var here := Vector2(ant.global_position.x, ant.global_position.z)
	mid_terrain.update(here)
	far_terrain.update(here)
	water.refresh_water(delta)
	perf.add("main total", t_main)
	perf.update(delta)

# How much is still waiting to be built around you: terrain to generate and draw, scenery squares, grass tiles, the
# middle and far pictures, and lakes still being drawn.
func world_left() -> int:
	# Only what you could see: terrain data and scenery squares inside the drawn ground (the ring of data kept past it
	# is never drawn, and its squares never show).
	var here := Vector2(ant.global_position.x, ant.global_position.z)
	var reach := float(stream.mesh_radius + 1) * Chunk.SIZE
	var cc := stream.col_of(ant.global_position)
	var n: int = stream.deep_wanted.size() + stream.remesh_queue.size() + stream.mesh_inflight.size()
	var cols := float(stream.mesh_radius + 1)
	for c: Vector2i in stream.data_wanted:
		if Vector2(c - cc).length() <= cols:
			n += 1
	for g: Vector3i in stream.gen_inflight:
		if Vector2(Vector2i(g.x, g.y) - cc).length() <= cols:
			n += 1
	for key: Vector2i in stream.region_queue:
		if ((Vector2(key) + Vector2(0.5, 0.5)) * REGION_SIZE).distance_to(here) <= reach:
			n += 1
	n += 0 if content.region_job.is_empty() else 1
	n += hill_grass.wanted.size()
	n += (0 if mid_terrain.job.is_empty() else 1) + (0 if far_terrain.job.is_empty() else 1)
	for p in water.built_water:
		if p.get("rebuilding", false):
			n += 1
	return n

# At most this many physics steps in one frame while you play. A slow frame runs several steps to catch up, which makes
# the next frame slower still: capped at 3, a bad moment slows the game a touch instead of spiralling (8 fps became the
# norm with Godot's usual 8 when each step was expensive). Now 2: at 30 steps a second a frame needs 2 only below
# 15 fps, and the third catch-up step piled on top of an already slow frame was the regular freeze.
const PHYSICS_STEPS_MAX := 2

func end_loading(screen: CanvasLayer) -> void:
	Engine.max_physics_steps_per_frame = PHYSICS_STEPS_MAX
	stream.finish_fades()   # what was built behind the screen is simply there when it lifts
	ant.invuln = 1.0          # a moment's grace once you can move
	if settings_menu != null:
		settings_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	loading = false
	screen.call("finish")
	free_ant()
	# Trees and rocks round the waking spot can still be finishing (their collision, the next region over) for a moment
	# after the screen lifts: look again twice, so a tree that grows in late cannot hold you.
	get_tree().create_timer(1.5, false).timeout.connect(free_ant)
	get_tree().create_timer(4.0, false).timeout.connect(free_ant)

# After a load or a respawn: if the ant woke inside something solid (a tree trunk, a boulder: a waking spot is picked
# before the land there is built, so it can land in one), it is moved to the nearest clear ground, searching outward
# in rings. Checked once the world has had a physics step, so everything just built is solid.
const FREE_RINGS := 24
const FREE_STEP := 1.5
const FREE_MARGIN := 1.2   # room kept round a trunk's or rock's footprint: not wedged against it, under its low boughs
func free_ant() -> void:
	await get_tree().physics_frame
	if not is_instance_valid(ant):
		return
	var p := ant.global_position
	if p.y < terrain.ground_height(p.x, p.z) - 1.0 or clear_at(p):
		return   # (underground, in a nest chamber: its walls are not in the way)
	for ring in range(1, FREE_RINGS + 1):
		var d := float(ring) * FREE_STEP
		var n := 8 + ring * 2
		for k in n:
			var a := TAU * float(k) / float(n) + float(ring) * 0.37
			var x := p.x + cos(a) * d
			var z := p.z + sin(a) * d
			if terrain.near_pool(x, z, 1.0):
				continue
			var q := Vector3(x, terrain.ground_height(x, z) + 0.6, z)
			if clear_at(q):
				ant.global_position = q
				ant.velocity = Vector3.ZERO
				ant.reset_physics_interpolation()
				return

# No solid thing where the ant would stand: nothing in the way of a ball a little bigger than the ant, and not inside a
# tree or rock's footprint (a trunk's collision is a hollow shell, so a ball wholly inside it touches nothing).
func clear_at(p: Vector3) -> bool:
	var key := stream.region_key(p.x, p.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for o in stream.obstacles_by_region.get(key + Vector2i(dx, dz), []):
				var op: Vector3 = o["pos"]
				if Vector2(p.x - op.x, p.z - op.z).length() < float(o["radius"]) + FREE_MARGIN and p.y < op.y + 6.0:
					return false
	var probe := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.55
	probe.shape = ball
	probe.collision_mask = 1
	probe.exclude = [ant.get_rid()]
	# Room for its body and above it (roots, low branches, a leaning trunk), not only where its feet are.
	for h in [0.5, 1.6]:
		probe.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * h)
		if not ant.get_world_3d().direct_space_state.intersect_shape(probe, 1).is_empty():
			return false
	return true

# After you die (or fall out of the world) you wake at your spawn, which can be far from where you were. The world
# blurs and darkens with the Nkyimkyim sign blinking in the corner (ui/death_screen.gd) while the land there is
# made ready, then clears: you never watch it being built.
func _on_respawned() -> void:
	if loading:
		return
	# The last frame drawn is still where you fell: keep it on screen, so the camera seems to stay there and the new
	# spot is never seen being built.
	var last_frame := get_viewport().get_texture().get_image()
	stream.stream_update(ant.global_position, stream.mesh_radius + DATA_RADIUS - MESH_RADIUS, stream.mesh_radius)
	var screen := DeathScreen.new()
	screen.freeze(last_frame)
	add_child(screen)
	if settings_menu != null:
		settings_menu.process_mode = Node.PROCESS_MODE_DISABLED
	var began := Time.get_ticks_msec()
	await settle_world(func(_f: float) -> void: pass)
	while Time.get_ticks_msec() - began < int(DeathScreen.MIN_TIME * 1000.0):
		await get_tree().process_frame   # a moment of blur even when there was nothing to build
	end_loading(screen)

func make_far_terrain(radius: float, step: float, hole: float, sink: float, rebuild: float, tree_skip: float, tree_chance: float, mounds: bool) -> FarTerrain:
	var ft := FarTerrain.new()
	ft.radius = radius
	ft.step = step
	ft.hole = hole
	ft.sink = sink
	ft.rebuild_dist = rebuild
	ft.tree_skip = tree_skip
	ft.tree_chance = tree_chance
	ft.draw_mounds = mounds
	ft.height_fn = terrain.ground_height
	ft.kind_fn = terrain.surface_kind
	ft.edge_fn = terrain.edge_dist
	ft.biome_fn = terrain.biome_at
	ft.glade_fn = terrain.glade_at
	ft.density_fn = terrain.stand_density
	ft.woodland_fn = func(x: float, z: float, b: int) -> String: return Woodlands.name_at(terrain, x, z, b)
	ft.field_fn = func(x: float, z: float) -> float: return Woodlands.field_angle(terrain, x, z)
	ft.lake_fn = terrain.far_lake_level
	ft.mounds_fn = terrain.far_mounds
	ft.marks_fn = func(cen: Vector2, far: float, near: float) -> Array: return Pigments.far_marks(content, cen, far, near)
	ft.marks_min = Pigments.FAR_MARK_MIN if hole < 200.0 else 560.0   # the nearer picture covers out to 560
	ft.river_width = float(RIVER_WIDTH)
	ft.river_level = RIVER_LEVEL
	add_child(ft)
	return ft

# ---------- Per-frame updates ----------

func _process(delta: float) -> void:
	var t_main := perf.mark()
	ant.controls_locked = crafting.is_open or storage_ui.is_open or abilities.class_menu_open or journal.is_open or (settings_menu != null and settings_menu.is_open) or sleeping.asleep
	abilities.rock_cd -= delta
	abilities.bomb_cd = maxf(0.0, abilities.bomb_cd - delta)
	abilities.update_class_menu()
	ant.has_queen = is_instance_valid(queen)
	atmos.update_cover(delta)
	ui.update_flash(delta)
	atmos.update_daynight(delta * sleeping.time_rate())   # the sky runs fast while you sleep
	gfx.update(delta)
	dig.handle_dig(delta)
	dig.update_brush_preview()
	targeting.process(delta)
	abilities.handle_spray(delta)
	abilities.handle_fire(delta)
	stream.stream_world(delta)
	var t_grass := perf.mark()
	hill_grass.update(delta)
	perf.add("grass", t_grass)
	disasters.update(delta)
	raids.update(delta)
	ant_colonies.update(delta)   # every rival ant nest of every colony, the first (rival) among them
	atmos.update_biome(delta)
	pop.process_grey()
	pop.update_boss(delta)
	ui.update_map(delta)
	var t_hud := perf.mark()
	ui.update_hud(delta)
	perf.add("hud", t_hud)
	var t_rq := perf.mark()
	stream.process_remesh_queue()
	perf.add("mesh pickup", t_rq)
	var here2 := Vector2(ant.global_position.x, ant.global_position.z)
	var t_far := perf.mark()
	mid_terrain.update(here2)
	far_terrain.update(here2)
	perf.add("far terrain", t_far)
	water.handle_water(delta)
	water.refresh_water(delta)
	perf.add("main total", t_main)
	perf.update(delta)


var movement_msg_cooldown := 0.0

func _physics_process(delta: float) -> void:
	building.update_ghost()
	movement_msg_cooldown = maxf(0.0, movement_msg_cooldown - delta)

func unbuilt_water_at(pos: Vector3) -> bool:
	for p in terrain.pools_at(pos.x, pos.z):
		if terrain.pool_dist(p, pos.x, pos.z) >= float(p["radius"]) * 1.25:
			continue
		if pos.y >= float(p.get("level_now", p["level0"])) or pos.y < float(p["floor"]) - 1.0:
			continue   # dry banks, bridges and tunnels beneath a pool are not unfinished water
		# A lake only needs its water drawn at this spot, not over the whole lake: a big lake's far shore can be beyond
		# the ground generated around you, and waiting for all of it kept you out of the water for good.
		var ready: bool = p["built"] and (not p.get("lake", false) or water.water_ground_ready(p)
			or (p.get("cells", {}) as Dictionary).has(Vector2i(roundi(pos.x), roundi(pos.z))))
		if not ready:
			return true
	return false

# Test the whole step before moving, including dashes across a loading edge. Never rewind ordinary movement.
func player_movement_ready(from: Vector3, to: Vector3) -> bool:
	stream.movement_wait_reason = ""
	var steps := maxi(1, ceili(from.distance_to(to) / 0.5))
	for i in range(1, steps + 1):
		var point := from.lerp(to, float(i) / float(steps))
		if not stream.ground_ready(point):
			return pause_player_movement("terrain", "The ground ahead is still forming. Wait a moment.")
		if unbuilt_water_at(point) and not unbuilt_water_at(from):
			return pause_player_movement("water", "The water is still forming. Wait a moment.")
	return true

func pause_player_movement(reason: String, message: String) -> bool:
	stream.movement_wait_reason = reason
	if movement_msg_cooldown <= 0.0:
		show_message(message)
		movement_msg_cooldown = 3.0
	return false

# ---------- Input ----------

# Shows a short message on screen (the text lives in game_hud.gd; this is here so any script can call m.show_message).
func show_message(text: String) -> void:
	ui.show_message(settings.relabel(text) if settings != null else text)

# The Esc menu. The game keeps running behind it (it is a world other players will share), but your ant
# stands still while it is open.
func open_settings() -> void:
	settings_menu.open()
	ant.controls_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_settings() -> void:
	settings_menu.close()
	ant.controls_locked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if settings_menu != null and settings_menu.is_open:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and settings_menu.waiting_for == "":
			close_settings()
		return   # the Esc menu is open, so other controls are off
	if event is InputEventKey and event.pressed and not event.echo:
		if hints != null:
			hints.key_pressed(event.keycode)
		if abilities.class_menu_open:
			if event.keycode == KEY_E and Engine.get_process_frames() == abilities.class_open_frame:
				return   # this is the same key press that just opened the menu
			if event.keycode == KEY_E or event.keycode == KEY_ESCAPE:
				abilities.close_class_menu()
			elif event.keycode == KEY_1:
				abilities.choose_role(0)
			elif event.keycode == KEY_2:
				abilities.choose_role(1)
			return
		if storage_ui.is_open:
			if event.keycode == KEY_E:
				if Engine.get_process_frames() == storage_open_frame:
					return   # this is the same key press that just opened the box
				dig.dig_lock = true
				storage_ui.close()
			return   # a box is open, so other controls are off
		if journal.is_open:
			journal.key(event.keycode)
			return   # the journal is open, so other controls are off
		if crafting.is_open and event.keycode != KEY_C:
			return   # the craft menu is open, so other controls are off
		if paint.text_layer.visible:
			if event.keycode == KEY_ESCAPE:
				paint._on_words(paint.words)
			return   # typing the words for a sign
		match event.keycode:
			KEY_ESCAPE:
				open_settings()
			KEY_ENTER, KEY_KP_ENTER:
				if mould.on:
					mould.dry_all()   # bake everything you have moulded near you
				elif paint.on:
					paint.ask_words()   # type the words for a sign
			KEY_X:
				if paint.on:
					paint.toggle_tool()   # spray or stencils
			KEY_B:
				dig.dig_lock = true
				if event.shift_pressed:
					mould.toggle()   # take out mud to mould, or put it away
					if mould.on:
						paint.on = false
				else:
					building.build_mode = not building.build_mode
					if building.build_mode:
						crafting.deselect()
						mould.on = false
						paint.on = false
			KEY_C:
				dig.dig_lock = true
				crafting.toggle_menu()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				dig.dig_lock = true
				var n: int = event.keycode - KEY_1
				if mould.on:
					mould.select_tool(n)
				elif paint.on:
					paint.select_pigment(n)
				elif planting.on:
					planting.select(n)
				elif building.build_mode:
					if n < PIECE_ORDER.size():
						building.selected = n
				else:
					crafting.select_slot(n)   # the wheel turns there; crafting.took_up says what you are holding once it settles
			KEY_R:
				if building.build_mode or crafting.held_type() != "":
					building.yaw += PI / 2.0   # turn the piece or item you are placing
				else:
					ui.toggle_resources()   # show every resource, or just the last one you used
			KEY_T:
				if event.shift_pressed:
					dig.dig_lock = true
					planting.toggle()   # take out your seeds, or put them away (planting.gd)
					if planting.on:
						paint.on = false
						mould.on = false
					return
				if not ant.eat_sugar():
					if int(ant.inventory["sugar"]) < Ant.EAT_COST:
						show_message("A meal takes %d sugar. You have %d." % [Ant.EAT_COST, int(ant.inventory["sugar"])])
					else:
						show_message("You are full and at full health.")
			KEY_Q:
				building.feed_queen()
			KEY_MINUS:
				gfx.cycle()
			KEY_EQUAL:
				dig.next_shape()   # tunnel and chamber shapes
			KEY_F4:
				gfx.probe()
			KEY_BRACKETLEFT:
				if mould.on:
					mould.wheel(false)   # the previous mould tool
				elif paint.on:
					paint.change_brush(-Painting.BRUSH_STEP)
				else:
					dig.change_brush(-BRUSH_STEP)
			KEY_BRACKETRIGHT:
				if mould.on:
					mould.wheel(true)    # the next mould tool
				elif paint.on:
					paint.change_brush(Painting.BRUSH_STEP)
				else:
					dig.change_brush(BRUSH_STEP)
			KEY_Y:
				abilities.craft_ammo()
			KEY_QUOTELEFT:
				targeting.toggle()
			KEY_I:
				targeting.cycle()
			KEY_V:
				if event.shift_pressed:
					abilities.toggle_ammo()
				else:
					abilities.throw_ammo()
			KEY_N:
				atmos.day_time = fposmod(atmos.day_time + 0.125, 1.0)
			KEY_M:
				if world_map.visible and event.shift_pressed:
					world_map.toggle_unexplored_preview()
				else:
					world_map.visible = not world_map.visible
			KEY_L:
				if pheromone.toggle():
					show_message("Pheromone trail ON. You are leaving a faint scent mist. Press L to stop.")
				else:
					show_message("Pheromone trail off. Your old trail fades over time.")
			KEY_O:
				pheromone.clear_trail()
				show_message("Your trail was wiped away.")
			KEY_P:
				if not event.shift_pressed:
					TermiteSoldier.passive = not TermiteSoldier.passive
					show_message("Termite soldiers are now passive. They will not attack." if TermiteSoldier.passive else "Termite soldiers are hostile again.")
			KEY_COMMA:
				Farm.cycle(self)
			KEY_Z:
				if world_map.visible:
					world_map.cycle_zoom()
				elif event.shift_pressed:
					mound_raid.use_scent()   # wear termite scent (mound_raid.gd)
				else:
					scent.smell()
			KEY_U:
				if progression.toggle_tracker():
					show_message("Termite tracker on. Its direction shows below the controls.")
				else:
					show_message("Termite tracker off.")
			KEY_TAB:
				progression.toggle()
			KEY_ALT:
				if not event.echo and not building.build_mode and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					crafting.arc.open_ring()   # hold Alt: the wheel, with its resources and paint tabs (hotbar_arc.gd)
			KEY_F5:
				save.save_now()
			KEY_F9:
				if event.shift_pressed:
					show_message("Starting a new world...")
					save.new_world()
			KEY_SEMICOLON:
				debug.force_worm()
			KEY_SLASH:
				debug.force_boss()
			KEY_PERIOD:
				debug.force_dragonfly()
			KEY_APOSTROPHE:
				if event.shift_pressed:
					weather.force_next()   # test: storm, sandstorm, snow, mist, clear (weather.gd)
				else:
					disasters.force()
			KEY_F7:
				raids.force()
			KEY_BACKSPACE:
				# What is the ant touching? (finds solid things you cannot see). Not F6: run from the editor, F5 to F8 are
				# Godot's own run, pause and stop keys.
				debug.probe_under()
			KEY_BACKSLASH:
				debug.teleport(-1 if event.shift_pressed else 1)
			KEY_F1:
				show_help = not show_help
			KEY_F3:
				perf.toggle()
			KEY_F2:
				# Hides one kind of thing at a time, to see what the graphics card spends its time on. (Not F5 to F8: run
				# from the editor, those are Godot's own run, pause and stop keys.)
				perf.cycle_hide()
			KEY_K:
				ant.respawn()
				show_message("Respawned at %s." % outposts.last_spot if is_instance_valid(queen) else "Respawned somewhere random. Place a queen to wake beside her.")

	if event is InputEventMouseButton and event.pressed:
		if crafting.is_open or storage_ui.is_open or abilities.class_menu_open or journal.is_open:
			return   # a menu is open, so clicks belong to it
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.shift_pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not building.build_mode:
				crafting.spin(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)   # Shift + wheel steps through the hotbar
				return
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and mould.on:
				mould.change_brush(Molding.BRUSH_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else -Molding.BRUSH_STEP)   # the wheel sets the brush size; [ ] pick the tool
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and paint.on:
				paint.wheel(event.button_index == MOUSE_BUTTON_WHEEL_UP)
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and planting.on:
				planting.wheel(event.button_index == MOUSE_BUTTON_WHEEL_UP)
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not building.build_mode:
				dig.change_brush(BRUSH_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else -BRUSH_STEP)
			return
		if event.button_index == MOUSE_BUTTON_MIDDLE and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			targeting.toggle()
			return
		# First click after the mouse was let go just recaptures it.
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if event.button_index == MOUSE_BUTTON_LEFT and hints != null:
			hints.dug()
		if planting.on and not building.build_mode and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
			planting.click(event.button_index == MOUSE_BUTTON_LEFT)   # plant, or pull up what you planted
			return
		if building.build_mode:
			dig.dig_lock = true
			if event.button_index == MOUSE_BUTTON_LEFT:
				building.place_piece()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				building.remove_piece()
		elif crafting.held_type() != "" and crafting.held_type() != "umbrella" and crafting.held_type() != "leaf_boat":
			dig.dig_lock = true
			if event.button_index == MOUSE_BUTTON_LEFT:
				building.place_item()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				building.pick_up_item()

# ---------- Depositing ----------


# Pressing E opens the nearest box or barrel.
func _on_deposit() -> void:
	if sleeping.try_use():
		return   # E got you up, or lay you down in a nest chamber (sleeping.gd)
	if rafting.try_use():
		return   # E got you on or off a leaf raft
	if rides.try_use():
		return   # E got you on or off a beetle or dragonfly
	if gathering.try_pick():
		return   # E picked up the resource or find you were next to
	if planting.pull(gathering.plant_target):
		gathering.plant_target = {}
		gathering.plant_t = 0.0
		return   # E pulled up the plant you were aiming at, and you keep its seeds (planting.gd)
	for c in Registry.of("campfires"):
		if not is_instance_valid(c):
			continue
		var cf := c as Campfire
		if cf != null and ant.global_position.distance_to(cf.global_position) < 3.2:
			cf.feed(self)   # leaf fiber keeps it burning (campfire.gd)
			return
	var best: Placeable = null
	var best_d := 4.5
	var all_boxes := Registry.of("containers")
	for c in all_boxes:
		var d := ant.global_position.distance_to((c as Placeable).global_position)
		if d < best_d:
			best_d = d
			best = c
	var bed := Farm.nearest_bed(self)
	if bed != null and ant.global_position.distance_to(bed.global_position) < best_d \
			and (not is_instance_valid(queen) or ant.global_position.distance_to(bed.global_position) < ant.global_position.distance_to(queen.global_position)):
		Farm.tend(self, bed)
		return
	if is_instance_valid(queen) and ant.global_position.distance_to(queen.global_position) < QUEEN_MENU_RANGE \
			and (best == null or ant.global_position.distance_to(queen.global_position) < best_d):
		dig.dig_lock = true
		abilities.open_class_menu()
		return
	if best == null:
		if is_instance_valid(queen):
			show_message("Too far from your queen (%.1f away, need under %.0f)." % [ant.global_position.distance_to(queen.global_position), QUEEN_MENU_RANGE])
		else:
			show_message("No box or barrel nearby, and no queen placed. Press E next to your own queen to change class.")
		return
	dig.dig_lock = true
	storage_open_frame = Engine.get_process_frames()
	storage_ui.open(best)

# The starting spot. There is no marker: your storage is the boxes you build.
func create_storage() -> void:
	storage_pos = Vector3(STORAGE_XZ.x, terrain.ground_height(STORAGE_XZ.x, STORAGE_XZ.y), STORAGE_XZ.y)
