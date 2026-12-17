# Ant Colony Survival

A survival and colony-building game built in Godot 4. You play as a single ant in a huge, wild, insect-scale world. Gather resources, dig a colony underground, raise a queen, fight predators and bosses, and grow your colony until it can take down the Great Mound of the termites.

The long-term goal is a multiplayer game where each colony is a team of real players (10 or more), with no NPC workers. Rival colonies compete for resources and try to destroy each other's queens.

> **Status:** playable single-player prototype. Multiplayer is planned but not started.

## Features

### World
- **Smooth, diggable terrain.** The world is a density field meshed with Surface Nets, so tunnels and chambers are rounded and organic instead of blocky.
- **A large streamed world.** 24,000 units across, bounded by a river. Detailed terrain is generated and meshed in columns around the ant, with medium and far terrain layers out to the horizon. Terrain you dug is kept; untouched terrain is forgotten and regenerated from the seed.
- **Seven biomes.** Forest, desert dunes, rocky highlands, frozen tundra, swamp, savanna and plains. The land is split into big regions with wandering borders, one biome each, so you walk on average about 1,700 units through a biome before the next one begins. The region round the start is always forest. Each has its own plants, rocks, resources, creatures, colour grading and movement effects (snow and mud slow you, desert heat drains sprint energy faster).
- Biome borders blend their terrain heights smoothly. Regional woodland variants also differ in ground colours, light and undergrowth; cherry groves and hedgerows can grow in their plains regions while open grassland stays clear. Existing builds near a changed border may need adjustment to the new ground.
- **Weathered boulders.** Rock surfaces have fine mineral variation, softer cracks and biome-specific wear, including moss, lichen, sandstone layers and snow.
- **Wind-shaped sand.** Sand surfaces have gently bending ripples, warm-to-pale colour variation and fine mineral grain. Small details fade when too distant to resolve, keeping dunes smooth rather than noisy. This shared sand material also appears on sandy banks and does not change terrain shapes or saves.
- **Woodlands.** Each biome region is its own kind of woodland, and every kind appears somewhere in the world, so two forests far apart look nothing alike. The name shows next to the biome at the top left, for example "Forest: Birch grove". Around the start every biome keeps its original woods.
  - Forest: mixed forest, oak woodland, birch grove (white trunks with black marks), autumn maple wood (red, orange and gold), spruce taiga, and rare ancient groves of giant redwoods.
  - Swamp: willow marsh, cypress bayou (bald cypress with knees and Spanish moss) and mangrove tangle (trees on arching stilt roots).
  - Savanna: acacia plain, baobab stand and marula scrub (with fallen yellow fruit).
  - Desert: cactus flats, Joshua tree desert and palm oasis (date palms).
    Cactus flats have brighter, more open sand, fewer stone patches and a stronger open-air breeze; Joshua tree desert has darker ground, more dry scrub and larger patches of wind-polished stones in dune hollows. These differences do not reshape saved terrain.
  - Highlands: pine slopes, golden larch woods and wind-bent ridges (gnarled pines all leaning one way).
  - Tundra: dead woods, snow-laden firs and dwarf birch scrub (knee-high, red and orange).
  - Plains: open grassland, cherry blossom groves and hedgerow meadows (rows of hawthorn with tall poplars).
  Each woodland also has its own feel:
  - The ground: its own floor colour and a carpet in drifts, such as red and gold leaves under the maples, rusty needles in the taiga, deep moss under the redwoods, pale grass in birch woods, pink petals under the cherries and golden needles in the larch woods. Grass grows as varied tufts that stand still (there is no wind in the grass) and part around you as you walk through, with simpler geometry farther away, and takes the local colour.
  - The light: golden in the maples, bright in the birches, cool and dim in the taiga, and a green, misty shade under the redwoods. Some woods are misty all day.
  - The undergrowth: thick and dark with moss and toadstools under spruce, ferns crowding the redwoods, white daisies and clover in the open birch woods, acorns and leaf litter in the oaks.
  - A landmark of its own, every few hundred units: a ring of standing boulders in the oaks, a fairy ring of mushrooms in the birches, a fallen maple log heaped with red leaves, giant spruce cones lying in the taiga, and in the ancient groves a fallen redwood so big you can walk along it.
  - The view from afar: the distant trees are stand-ins of its own trees, about as thick on the ground as the real ones, so a birch grove or a maple wood on the horizon looks like the wood you walk into.
  All the new trees use the same camera-facing leaf cards as the existing ones, with new card pictures for blossom, palm fronds and Joshua tree spikes.
- **Water.** Large irregular lakes with lily pads, sea plants, shells and fish, plus smaller pools and underground water pockets. Lakes and pools have overlapping, slow-moving ripples that soften into the distance. You can wade, swim and drink.
- **Flooded swamps.** Standing water covers more of the low ground, joining hollows and channels while leaving raised islands exposed. This raises only the swamp water table, not terrain or other water bodies, and keeps the original mud texture. Existing low-lying swamp builds may become flooded when the area reloads.
- **Swamp content.** Fallen and sunken logs, natural sugar/resin resource sites and termite mounds do not generate in swamps. Cached sugar/resin sites also cannot respawn there. Reload the area to refresh generated scenery; saved terrain edits and player-dropped resources are preserved.
- **Long rivers.** Three big rivers, each 25 to 35 units across, leave the river round the world's edge, wind for around 30,000 units through forest, meadow and hills to a wide bend about 1,100 to 1,900 units from the start, and run back out to the edge river further round. That puts six river mouths on the edge river. Both ends meet the edge river, so the water sits at its level the whole way: low, grassy banks where the land is low and a broad green valley where it rises. The water visibly flows, breaking white around rocks, over gravel bars and in the riffles: rough, fast runs every few hundred units. The current pushes you when you swim, you can drink at the bank, and the rivers show on the map (M).
- **Connected river loops.** Six smaller, winding rivers link different major rivers along inner and outer routes around the map, rather than starting in isolated patches of ground. Each connection runs for several thousand units and meets major-river water at both ends. Their channels are about 16-28 units across, twice their earlier width, with the same routes and depths. They have gentler currents and shallow crossings about every 900 units, without oversized boulders or rafts. They appear on the map, support drinking and wading, and lower the nearby swamp water table consistently with their banks. Restart the game to regenerate the routes and wider banks; carving and drainage can change ground or water beside existing builds, while the original three major-river paths stay unchanged.
- **The colony atlas (M).** The full map is drawn as an old scroll, retaining its original fibrous, mottled parchment shader. Biome colours use the world's actual blend weights and fade into one another without hard outlines. Darker washes show denser generated vegetation, using the same planting rates, swamp growth, stand noise and aridity as scenery. Open grassland stays light. This is a broad planting-density guide, not a live census of individual or felled trees; charting it does not spawn distant scenery.
  - Every place is a single flat symbol in its group's colour, outlined in parchment so it reads on any land. Wine marks the colony's own places: a heart for the Spawn Point (the Sankofa's), a crown for your queen and a fort for each outpost. You are a wine arrow with an ant's antennae and black eyes set into the sides of its head, pointing the way you face, with a soft glow round it.
  - Red marks the red ants' nests (a fort, turning into a wine fort once you take one) and terracotta marks termite mounds (a spire) and bosses (crossed swords, the Akofena's); a defeated colony turns grey and is struck through. Gold marks riches: biome relics (a star) and corn fields (a sprout). Indigo marks water: lakes (lying waves) and waterfalls (falling ones). Leaf rafts are a green leaf, cabins a grey house, and each dye stone a drop in its own pigment's colour; a group of mixed dye stones is ringed with a slice of each colour. When zoomed right out, lakes, waterfalls and dye stones become plain dots.
  - Double ink rules, an engraved compass rose, a Colony Atlas cartouche, serif lettering and a density key complete the scroll. Sparse woodland and mountain engravings appear at wider zooms without covering important markers or labels. Rivers have inked banks and muted water washes. Your pheromone trail stays green.
  - Nearby lakes, dye stones, waterfalls and termite mounds share numbered markers, with smaller icons and fewer labels at wider zoom levels. Living and defeated mounds stay separate; the nearest living mound stays individually marked. Your position, spawn, queen and major landmarks take priority over common sites. Labels avoid markers, each other and the map's headings. Zoom in with Z for more detail; discovered sites, saved exploration and the temporary Shift+M terrain preview are unchanged.
- **Underground.** Caves, clay pockets and stone veins, glow mushrooms and cave crystals. Tunnel worms can pop up while you dig.
- **Landmarks.** Logs, stumps, giant acorns, a log cabin in the forest, corn fields and more. Cabin collision follows its visible wood and stone, including the open door, roof details and furniture; the doorway and space under the table stay passable.
- **Fallen logs.** Naturally spawned logs are forest-only, including fallen-trunk features and sunken lake logs. Fallen trunks have uneven, ridged bark, broken ends with visible growth rings and drying splits, shorter snapped branches, and restrained moss and fungi. Maple leaves are scattered rather than hiding the trunk under a carpet; hollow forest logs keep their openings and all solid log surfaces remain climbable. Scenery refreshes when regions reload; placed builds are not removed.
- **Scenery collision.** Fallen logs and root plates, stumps, bottle caps, giant cones, cactus arms, the scarecrow and nest domes follow their solid surfaces instead of broad invisible blockers. Repeated meshes share cached collision shapes. Nest doorways and open storage containers remain accessible; loose nest bedding, foliage and barrel water are non-blocking, while a crate's resource heap becomes solid at its visible fill level.
- **Plants and mushrooms.** The ground plants are modelled on real species: oxeye daisies, corn poppies with black-blotched petals and nodding buds, meadow buttercups, purple coneflowers, cattails, desert marigolds and desert poppies, moss cushions with spore capsules, purple saxifrage, lady ferns with fiddleheads, white clover, dandelions with seed clocks, frosted tussock grass, fallen leaves, twigs and acorns in their cups. Meadow flowers and mushrooms grow in fuller groupings with quieter spaces between them, while grass varies between cooler, shaded greens and sunny patches. Existing meadow decorations refresh as regions reload; terrain edits and placed builds are unchanged. Desert wildflowers are sparse on dune crests and more common in hollows or near water. The mushrooms are a fly agaric with warts, skirt and a young button, porcini with a netted stem and pores, a scaly parasol, a tuft of honey fungus, wavy chanterelles and glowing bonnet mushrooms. Each kind is one shared mesh, so a whole meadow stays cheap.
- **Day and night.** A 20-minute cycle with fireflies, dragonflies and other sky life. A cratered moon glows softly at night, while dim, cool moonlight casts shadows and fires, lamps and fireflies provide local light; clouds and mist darken with the sky.

### Your ant
- **Climbing.** The ant walks, jumps, sprints and climbs walls and ceilings by aligning itself to whatever surface it stands on. Tree collision follows the visible trunk flare and buttress roots, so the ant climbs the bark rather than disappearing inside the base.
- **Ant models.** Every ant is modelled on carpenter ants: a dark brown worker, a soldier (major) with a huge head cut in behind like a heart and heavy toothed jaws, and the queen with her tall wing-scarred mesosoma, ocelli and swollen gaster. Their bodies are sculpted from photographs of museum specimens: an ovoid head with faceted eyes, a keeled clypeus, frontal ridges, ringed antennal sockets and palps; toothed triangular jaws; a thorax with grooves between its plates; a thick waist scale; overlapping gaster plates with pale edges and the acid nozzle at the tip; and golden hairs. Their shells have a softly varied sheen; legs have five segments with defined joints and step in a tripod gait using inverse kinematics.
- **Survival arcs.** Health, acid, water and soil are thin arcs hugging the crosshair, like a stamina wheel, so your eyes never leave the action: health on the left (red, with a steel dot for each shell plate you wear), water on the right (blue), and acid (green, upper left) and soil (brown, upper right) as small arcs above them. Each one dims to a faint outline when it has nothing to tell you (health and acid while full, water and soil a few seconds after they last changed) and lights up when it does. The crosshair is a small dot in the middle of the arcs. Low health pulses. Health regenerates slowly while your colony has a queen; eating sugar heals further. Sprint energy has no bar: like Minecraft, you can tell it has run out when your sprint stops, and it refills while you walk.
- **Classes.** Change class at your queen.
  - **Worker:** fastest, carries the most, normal acid spray.
  - **Soldier:** tougher (160 health), long and powerful acid spray, stronger dash, carries only soil and water, and can turn soil into throwable rocks.
- **Combat.** Acid spray, dash attacks and dodges, thrown rocks and acid bombs, and a lock-on camera that follows your target and moves to the next enemy when it dies. A pale crosshair marker confirms damage; a larger orange-red marker confirms a finishing blow. Red arrows around the crosshair show the direction of enemy attacks that damage you. Turquoise brackets shrink around the crosshair during a side or back dodge's protection window; forward dashes do not provide it. Spider crouches and termite jaws warn of attacks. Before a centipede or spider bites, a yellow warning and draining countdown bar appear near the crosshair; dodge when the warning turns red. A centipede also shows an exclamation mark over its head. Acid recovers while not spraying; running the tank dry delays its recovery, so leave some in reserve. Side and back dodges avoid regular centipede bites and their poison when timed with the hit; the Elder's bite can still poison.
- **Ammo pouch.** Shift+V switches rocks/acid bombs, briefly flashing a small item picture and count in the center like the seed icons, instead of keeping an ammo card on screen. The selected resource arc looks like a raised button with a subtle bevel and shadow: soil for rocks, acid for bombs, even when empty. Only toggling flashes the icon; crafting, throwing and collecting do not trigger or restart it. Y crafts the selected ammo, and V throws it. Rocks still cost 15 soil each. A batch of 2 bombs drains 25 acid (12.5 for one if only one slot is free); workers hold 2 bombs and soldiers 4. Bombs burst on creatures or solid surfaces, or after a 3-second fuse, dealing 40 damage to every creature within 6 units (including any part of large bodies), with no self-damage. Excess bombs return acid up to the tank limit when changing to worker. Bomb counts and ammo selection are saved.
- **Liquid acid bursts.** Bombs splash like a drop hitting a pool: a curved liquid crown rises, curls outward and sheds droplets before falling back, followed by a short rebound jet and delicate spreading ripples. A restrained green glow lights nearby surfaces, with a soft halo even when bloom is disabled. Thin green-white steam rises and curls for a few seconds without obscuring the splash.
- **Close-range lock-on.** Backtick or middle mouse toggles lock-on within 20 units of your ant. Selection prioritizes the nearest group of enemies, using your aim to choose among creatures within 3 units of the nearest enemy's distance. An existing lock releases beyond 28 units. I cycles to another nearby enemy; defeating a target transfers the lock only to an enemy within the acquisition range.
- **Hiding.** Bushes hide you from creatures.
- **Pheromone highways.** Leave a scent trail to find your way home. Like real ants, you move faster along a trail: up to 23% on a fresh one. Every time you walk along or near a stretch with your trail on, that same line gets stronger (no second line is laid beside it), lasts longer and speeds you up more, up to 47% on a full highway. The trail is drawn as a low ground mist that drifts along the path toward home (your queen or nearest outpost), so you can tell which way home is just by looking: a fresh trail is a thin, broken thread of mist, a highway a fuller band of fog that flows faster. Trails nobody walks fade away. Trails are saved with the game.
- **Spring grass.** In grassy biomes, some tall grass blades are bent right over by a big dew drop at their tip. Step onto the drop and press Space to knock it off: the blade snaps upright and flings you high (about 11 units up) and far (about 40 units) through the air, further if you were sprinting. You can steer a little in flight, and you get a sip of water. A new drop slowly bends the blade back down.
- **Seed gliding.** Tall dandelion seed clocks grow in the forest, highlands, savanna and plains. Walk up to one to pull off a seed (you carry up to 3). In the air, off a spring blade, a jump or a ledge, press Space to open the seed's parachute: you sink slowly and sail forward, steering as you turn. Press Space again to let go. Launching off spring grass and then gliding can carry you more than a hundred units.
- **Finds along the way.** Dew drops to drink, sweet crumbs, and aphids on grass stems that you can milk for honeydew (sugar) every minute and a half, like real ants do.
- **Travel encounters.** After roughly 5–8 minutes of active surface travel away from home, you may find a supply cache, a webbed crossing with sugar beyond it, or a tougher wandering predator carrying extra supplies. Unsafe locations are retried; raids, bad weather, swimming, riding and time spent idle or underground do not count. Encounter objects are temporary and disappear when their region unloads or the game is reloaded; the time until the next encounter is saved.
- **Leaf rafts.** Big leaves float at the edge of calm river water. Press E beside one to climb on and the current carries you, faster in the rapids. W paddles, S back-paddles, A/D and the mouse steer, and Space hops the leaf over trouble. Hitting a rock tears the leaf, and after 3 hits it falls apart and you swim. Hop off a riffle and press Space in the air with a dandelion seed to float the leaf over the rocks ahead. Seed clocks grow along the banks. Press E near a bank to get off; the leaf goes back to where you found it.
- **Rides.** Hitch a ride on a creature you have outplayed. Dodge a beetle's charge and it rests, tired: press E beside it to climb on its back, then steer with the mouse or A/D, hold W to charge (faster than you can sprint) and bowl over anything in the way. Make a dragonfly miss its dive and it hangs low for a moment (or lies dazed after crashing into a trunk): press E to grab on and it takes off, flying where you steer (W faster, S slower, Space to climb, Ctrl to dive). Neither likes it: your grip lasts about 10 seconds on a beetle and 12 on a dragonfly, it bucks near the end and then throws you off. Press E to jump off sooner. Your speed carries on when you come off, so leaping from a fast dragonfly with a dandelion seed makes a long glide. A creature you just rode won't let you back on for 10 seconds.
- **Momentum.** Speed you build up carries on. Land from a spring launch or a glide and you keep running fast; a dash eases back into your movement, with a little speed carried out of a forward dash while running; run downhill to speed up (uphill and up walls bleed it away); and jump while sprinting to hop, each hop adding a little speed. In the air you keep your speed and only steer, so a sprint, a jump and a wall climb flow into each other. Let go of W and you skid to a stop.
- **Speed you can feel.** The faster you go, the wider the camera's view (about 6 degrees more when sprinting, up to 14 when flung or gliding, with a kick on a dash). The view bobs gently with your steps and dips when you land hard. Sprinting and dashing kick up dust behind you in the ground's colour (sand in the desert, snow on the tundra, soil in your tunnels), grass blades flick past the camera when you run through grassy land, thin wind streaks rush by when you fly, and a wind sound rises and brightens with your speed. A dash ends in a skid: your feet stop and dig in while your body runs on a little over them and swivels to the side (a dodge swings its gaster out the way it went; a forward or back dash turns the way you are turning, or else the other way from the last), then springs back once and settles. The legs bend to keep the feet planted. Only the body you see moves, so a dash covers the same ground in the same time; tune it with `OVERSHOOT` and `SWIVEL` at the top of `creatures/ant.gd`. A jump starts with a short crouch: the body sinks over its planted feet for a tenth of a second, then the ant springs, its body rising over straight legs that trail below it from the ground they pushed off. The legs then draw up into nearly their standing stance at the top of the jump. It lands as its feet reach the ground and the body sinks over them, deeper the harder it lands, then rises back with a small overshoot. Tune it with `JUMP_WINDUP` (0 jumps at once, with no crouch), `CROUCH_DEPTH` and `LAND_GIVE` at the top of `creatures/ant.gd`. Turn the bob off with `BOB` at the top of `managers/speed_feel.gd`.
- **Picking things up.** Nothing is picked up by walking over it. When a resource pile or a find is within reach, a label above it says what it is and "[E] pick up". Press E to take as much as you can carry (a soldier, who carries no food, eats sugar on the spot instead).
- **Scent sense.** Press Z to taste the air with your antennae. For 8 seconds the world dims and streaks of coloured mist rise from things within 80 units and drift toward you, flowing and fraying as they go, coloured by what they are: yellow for food, blue for water, pale teal for resources, gold for a relic, red for danger and violet for your queen. Follow a streak back to its source. At a living termite mound two more streaks follow the tunnels instead of a straight line: amber to the queen and cream to the nearest nursery that is not spoiled yet.
- **Weather.** Out in the open, now and then, a rain shower starts: each drop is as big as you and knocks you around, so get under a bush or underground.

### Colony
- **Digging and sculpting.** Dig to fill your soil reserve, fill ground back in with soil, smooth rough walls, and change the brush size. Hold X to see the leveling circle, aim at a floor or wall, then hold right click and drag to continue along the first flat plane. High spots provide soil for low spots, and extra fill uses carried soil and water. Step away and move placed objects before leveling.
- **Tunnel shapes.** Press = to cycle through round (the original), box, star and moon (a crescent) tunnels, followed by chamber shapes. The tunnel shape is laid across the way you aim, with its top toward your back, so holding the button and walking forward digs a tunnel with that cross-section. Each bite widens along an eased curve; carving time scales with the square of the tool radius: about 0.29 seconds at size 1.4, 0.6 seconds at size 2, and 1.84 seconds at size 3.5. A leaf-style "Carving tunnel..." progress bar follows the job and briefly shows 100% when finished. Jaw-and-body motions repeat smoothly for longer jobs, with terrain updates capped at 30 Hz and dust bursts kept separate. Successive bites wait for the full animation (at least 0.75 seconds), even when clicking repeatedly or shrinking the tool mid-dig, and a connected bite advances at most one unit. The active job keeps its original size and duration. Slow frames coalesce excavation updates rather than replaying a burst of missed work. The see-through preview shows the shape. The ground is sampled once per unit, so the points of the star and the horns of the moon come out cleanest at the bigger dig sizes (2.5 and up). Filling, smoothing and chamber excavation retain their separate behavior.
- **Chambers.** Use = to select a round, rectangular or oval chamber, then aim at a tunnel wall. Use the wheel or brackets to choose a size; a red preview and crosshair indicate blocked placement, with the reason shown beneath. Click once to start carving: small, medium and large chambers take 3, 4.5 and 6 seconds, with repeated smooth digging motions and soil particles. A leaf-style "Carving chamber..." progress bar follows excavation, then shows "Chamber ready!" at 100% with a quiet completion tone. The chamber grows inward from its entrance with eased terrain updates capped at 10 Hz; slow frames coalesce work instead of replaying missed updates. A started excavation finishes after releasing the button, and other digging, filling and smoothing wait until it finishes. Chambers need solid cover overhead and cannot cut protected ground or unfinished terrain. Excavation collects soil incrementally up to your normal capacity and reports completion when the final shape is carved. The tool cuts a flat floor into solid ground but does not fill existing holes; level those separately with soil and water.
- **Resources.** Sugar, pebbles, leaf fiber, resin, spider silk, firefly glow, cave crystals, pearl shells, biome relics and seven dye pigments. Resources sit at fixed spots in the world and grow back over time. Termite workers also leave a bead of termite scent when they die (soldiers carry up to 10), worn with Shift+Z to pass for a termite at a mound.
- Naturally occurring desert resources and landmark stashes contain no food, and tundra resource sites contain no resin. Plains resource piles and small finds are less common; combat and travel encounter rewards are unchanged.
- **Dye pigments.** Seven pigments in small, rare patches, never within 300 units of the start: elderberries (purple) in the forest, buttercup petals (yellow) on the plains, red ochre (red) in the savanna and the highlands, woad (blue) in the swamp and the forest, chalk (white) in the highlands, charcoal (black) in the tundra and henna (orange) in the desert and on the plains. The three whose home biomes are far away also grow in a nearer one, so every colour can be found within roughly 1,300 units of the start, but collecting the full palette still means visiting four biomes. Every patch has a **dye stone** beside it: a tall standing stone whose top is soaked in that pigment's colour, with runs of dye down its sides. The stones stand well above the grass, show as coloured spikes on the distant land out to the horizon, and once you have come near one it stays on your map (M) as a drop of dye in its colour. You can climb a stone to look round for the next. Soldiers cannot carry them. Press Z to smell nearby pigments in their own colour.
- **Resource models.** Every resource is a small pile built in code: sugar grains, pitted stones, torn veined leaves, a tangle of silk with dew, amber resin, quartz crystals on a rock, glowing gel droplets, and mussel and snail shells. Pebbles and leaves change with the biome (sandstone and dry tan leaves in the desert, red laterite and straw in the savanna, and so on). Piles lose their top pieces as you take from them, sit in a soft contact shadow, and throw off a small puff of bits when you pick from them.
- **Biome relics.** Each far biome has its own relic: a desert rose (desert), an amethyst geode (highlands), an ice crystal cluster (tundra), amber with a trapped insect (swamp) and a golden ammonite fossil (savanna). Each still has a coloured beam of light so you can find it from far away.
- **Underground earth.** Soil and clay have soft packed floors, finer crumbly walls, subtle layers and sparse mineral flecks. Deep stone keeps its own colour with gentler surface relief instead of heavy dark cracks. Fine detail fades with distance; surface materials, swamp mud and lamp colours are unchanged.
- **Colony storage, garden and lamp models.** Built the way an ant would build them, tied with twisted plant-fibre rope instead of nails and iron:
  - **Water barrel:** a coopered barrel with curved staves that bulge in the middle, fibre-rope hoops at the heads and quarters, a wooden tap and a footing of pebbles. It is open at the top, and you can see the water level rise and fall with what is stored.
  - **Wooden box:** a slatted crate with corner posts, rope-lashed corners, rope handles and its lid leaning against the back. The heap inside grows with what is stored and takes the colour of what there is most of.
  - **Glow lamp:** a lace lantern: the skeleton of a Chinese lantern husk, its skin rotted away to a net of veins, hung by fibre rope from a bent twig planted in pebbles. A bead of firefly glow sits inside and lights the net from within. It can be attached to floors, walls or ceilings, and falls upright if its support is removed.
  - **Crystal lamp:** a cluster of violet quartz points growing out of a rough stone cup lashed round with fibre rope, each point glowing brightest at its tip. It attaches to floors, walls or ceilings and falls upright if its support is removed.
  - **Shell lamp:** an open scallop propped on pebbles, ribbed and banded outside, with a glowing pearl in its hollow lighting the pink nacre of both shells. It attaches to floors, walls or ceilings and falls upright if its support is removed. The glow in every lamp breathes slowly, each lamp a little out of step with the next.
  - **Garden bed:** a log raised bed, its logs notched over each other at the corners like a log cabin, with bark and growth rings on the cut ends, filled with a mound of tilled soil that darkens when watered, with pebbles along the edges.
- **Resource panel.** The panel at the top right shows only the resource you used last (what you carry and what is stored). Press R, or click "All resources" when the mouse is free, to unfold the full list, and again to fold it.
- **Crafting.** A crafting menu lists every recipe, with a picture of each item, and shows what you can afford. Crafted items go into a hotbar, where each slot shows a picture of the item and how many you have (its name shows when you select it). The pictures are made from the items' own 3D models: each is placed in a small private scene with its own light and camera, drawn once and kept. The menu is a sheet of aged leaf paper lashed to a rope: torn, darkened edges, faint leaf veins, each item on an inked leaf, hand-drawn dashed rules and leaf-shaped "make it" tabs, in the Caveat and Lora fonts. The paper, rope and leaves are drawn from noise when the game starts, so no edge is perfectly straight. Costs you can't yet cover show in red with how many you have.

  | Item | Cost | Use |
  |---|---|---|
  | Queen | 30 sugar, 20 fiber, 10 pebbles | Your colony's heart and respawn point |
  | Outpost nest | 12 fiber, 8 pebbles, 5 sugar | A satellite nest: respawn, rest and a small store, out in the world |
  | Wooden box | 20 fiber | Colony storage for resources and soil |
  | Water barrel | 15 fiber, 5 pebbles | Colony water storage |
  | Garden bed | 12 fiber, 4 pebbles | Grows food mushrooms, fiber moss and crystal bloom |
  | Campfire | 2 resin, 6 leaf fiber | Light at night, keeps creatures away, hot air to glide on |
  | Glow lamp / crystal lamp / shell lamp | Glow, crystals or shells | Light for tunnels and chambers |
  | Silk, resin, pit, acid and collapse traps | Various | Colony defence |
  | Shell plate | 6 shells | Wearable armour, up to 3 plates. Each cuts damage by 12% and cracks off after taking 60 damage. Worn plates turn your thorax and the middle of your legs (like sleeves) to polished steel, shinier with each plate |

- **Outposts.** Craft an outpost nest (12 fiber, 8 pebbles, 5 sugar) and place it out in the world, at least 120 units from your queen and from other outposts. You can have up to 4, and they only work while your colony has a queen. When you die you wake at whichever is closer to where you fell, the queen or an outpost. Stand beside one to rest: you heal, get your breath back and shake off poison. Press E for its small store. Each is a soil mound thatched with leaves, with a glowing bead by the door and a wine pennant, and shows on the map as a wine fort.
- **Moulding.** Press Shift+B to take out a ball of wet mud and sculpt whatever you have in mind, the way real ants wet soil pellets and press them into place. Mud is made from your soil and water as you use it. Seven tools (keys 1 to 7): **Add** presses pellets of mud where you aim, and holding and dragging lays a continuous bead, so a row of dabs becomes a wall, an arch or a statue; **Carve** cuts mud away, wet or dry, and gives the soil back; **Smooth** rounds off lumps and blends pellets together (right click smooths with any tool); **Pull** draws wet mud out toward you for horns, spikes, noses and handles; **Flatten** shaves mud down to a flat face like a palette knife; **Wet** soaks dried mud so it softens and can be reshaped (it uses a little water); **Dry** bakes mud hard where you touch it. Press Enter to dry everything you have moulded near you. The mouse wheel or [ ] sets the brush size. Mud stays wet, dark and glossy until you dry it, so you can take as long as you like; dried mud pales and hardens over a second or two and can only be carved until you wet it again. Sculptures are solid, so you can climb and stand on them, and they are saved with the game, wet parts included. Mud is held up by whatever it touches (the ground, a building piece, a placed item or other mud): dig away everything under a sculpture and it drops until it lands.
- **Painting.** Hold Alt for the wheel, switch it to its Paint tab (click the tab in the bar at the top, or scroll) and pick a colour to take out your dye pots with it in the mix; take anything from the Resources tab to put them away. Keys 1 to 7 put pigments in the mix (up to two). One pigment gives its own colour; two mix like paint: yellow and blue make green, red and yellow orange, red and blue purple, chalk makes any colour paler, charcoal makes it darker, and chalk with charcoal gives grey, 28 colours in all. A pot of dye costs one of each pigment in the mix and 3 water and gives 40 sprays. **Spray:** hold left click to spray the ground, tunnel walls and sculptures (the mouse wheel or [ ] sets the spray size); right click washes dye off with a little water. The ground holds one colour per unit, so sprayed patches are soft edged, while sculptures take paint four times finer. **Stencils (X):** click to stamp a crisp sign in the mix colour: arrows (up, right, down, left), Adinkra symbols (sankofa, fihankra, akoben, bese saka, aya, nyansapo, adinkrahene, mframadan, akofena) or your own words (press Enter to type them). The mouse wheel picks the stencil and [ ] sets its size; each sign uses 4 sprays and right click wipes it away. Paint and signs are saved with the game.
- **Building.** A build mode with wall pieces and pillars, a ghost preview, rotation and refunds on removal. Pillars also hold up tunnel ceilings.
- **Farming.** Plant, water and harvest crops in garden beds. Crops only grow while the bed has water. Choose underground fungus with comma and plant it in a bed at least 2 units below the surface, using 3 fiber and 2 sugar; it grows into sugar over 120 seconds and pauses if the bed moves above that depth. After three complete harvests, all beds yield 25% more; after three fungus harvests, all beds use 25% less water. These optional milestones appear on the Tab goals sheet and do not block campaign progress. If you cannot carry a whole harvest, the rest stays in the bed. Press E at a growing bed with wood ash on you to dig it in: the crop grows 1.75 times as fast for three minutes (one dressing at a time).
- **Fire.** Tap H to light a fire with resin where you aim; hold J to douse it with water. Swamp floors are too wet for ground fires, including fire lines, spreading flames and lightning; failed wet-ground ignition does not consume resin. Fire spreads across grass with the wind. Flames are drawn by a shader: a white-yellow core, orange tongues that sway, split and tear off as they rise, and dark smoke above them, lit orange near the flames. A fire catches, burns, dies down to a smoulder and leaves ash; bushes and trees burn with the same flames at their own size.
  - **Clearing ground.** Grass, flowers, ferns and bushes burn away for good, and the turf underneath turns to plain soil, so you can clear a patch for building or for your own planting. The black scorch fades back to soil over a few minutes. Burnt trees stay as charred trunks.
  - **Burning lines.** Hold H and sweep your aim along the ground to pour a line of resin (one resin per 4 units, up to 40 units); let go and the whole line catches at once. Creatures will not cross it, so it holds a raid at a breach for a while. A line burnt across grass is also a firebreak: a spreading fire stops where there is nothing left to burn.
  - **Ash.** A fire that burns itself out sometimes leaves a small heap of wood ash. Pick it up with E and use it on a garden bed.
- **Campfires.** Craft a campfire (2 resin, 6 leaf fiber): a ring of pebbles round a tent of twigs. It is lit when placed and burns for 5 minutes; press E beside it to feed it a leaf fiber for 90 seconds more (up to 10 minutes), which also relights it. The stones keep it from spreading. It lights the ground round it, no creature comes within 9 units of it while it burns, and hot air rises above it: glide over it (or over a grass fire) on a dandelion seed and you are carried up.
- **Seeds and planting.** Aim at a wildflower, fern, mushroom, clover, moss, bush or acorn and press E to pull it up and keep its seeds (spores for mushrooms, ferns and moss; an acorn grows an oak). A bush takes three bites. What you pull up stays gone. Press Shift+T to take out your seeds: 1 to 9 or the mouse wheel picks which, left click plants where you aim, right click pulls up something you planted and gives the seed back, and E at a patch of grass pulls it up for grass seed. Sown grass comes up at once and grows anywhere, even where no grass grew before. Everything else starts as a sprout and grows to full size: a flower in about a minute, a bush in a few, an oak in ten. Planted things are saved, are rebuilt with the land around them, and burn like wild ones.
- **Rockfall.** Tunnels can cave in every few minutes, with a warning first. A nearby pillar prevents the collapse.
- **Night raids.** Once you have a queen, enemies may come for her at night (never on her first night). A breach tunnel is dug toward your queen over 30 seconds, with a warning and a compass marker, then the raiders come down it. Termites come from the nearest living mound and local creatures from your queen's biome, or both together from the Stronghold tier. Raids grow with your tier, and at Dominion a Termite Champion leads termite raids. Beat every raider for a reward at the queen. Raiders retreat at dawn. The breach stays, so you can fill it, trap it or seal it.

### Enemies and progression
- **Creatures.** Spiders, beetles, centipedes, worms, aggressive fish and dragonflies, each with its own behaviour and respawn timer. Wolf spiders crouch before pouncing at a marked spot and pause afterwards; centipedes pull away after a poisonous bite before returning. Each is modelled in code on a real animal: a hairy wolf spider, a golden ground beetle, a giant redheaded centipede, a giant earthworm-like tunnel worm, the common eastern firefly, the common green darner dragonfly, lake fish (pumpkinseed, shiner, yellow perch and the toothy redfin pickerel) and flocks of soaring birds far overhead. Legs are placed by inverse kinematics and step at the speed the creature really moves. Meshes are built once per kind and shared, so spawning stays cheap.
- **Centipede models.** Normal centipedes and the Elder use the grasshopper's offline sculpt-and-bake pipeline: a broad red head with paired sutures and four glossy simple eyes on each side, curved dark-tipped venom claws that spread for a bite, beaded antennae with flexible joints, overlapping grooved blue-black back plates over softer sternites, articulated golden legs with toe claws, and long spined rear legs. Body sections reuse baked meshes and follow the existing ground-hugging trail; their outline broadens slightly before tapering at the tail. Walking legs retain their travelling step wave and fold in on death. Creature scale, combat ranges, damage and boss moves are unchanged.
- **Beetle models.** Ground beetles and the Ironback have sculpted metallic green-gold wing cases with ridges and a central seam, a shaped pronotum, dark eyes and hooked jaws, waving antennae, and articulated orange legs with claws. Dung beetles have a separate rounded, dark scarab sculpt with clubbed antennae, a broad shovel-like head and spiny digging forelegs. Ironback rolling and shell damage, riding, dung-ball work and death poses keep their existing behavior.
- **Biome wildlife.** Grasshoppers leap away on the plains, forest pill bugs curl into armor, existing snow flea swarms spring in the tundra, and water striders skate across swamp water. Highland pseudoscorpions defend their territory and rare savanna praying mantises wait to ambush. Desert antlions wait in sand pits that pull nearby ants inward; their bites and the other new predators' strikes use the crosshair countdown and can be dodged. New antlion pits change generated desert terrain, including in existing worlds, and may affect structures built there.
- The biome wildlife has individually shaped bodies and limbs: differential grasshoppers sculpted from photographs, with a full-cheeked head and speckled grey eyes, a saddle-shaped shield striped with bold black strokes, smoky brown wings folded along the back, and jumping legs folded tight, each a herringbone-ridged thigh with a black knee over a spiny yellow shin that kicks out on a hop; overlapping pill bug armour plates that roll into a closed ball, with rippling legs; green praying mantises sculpted from photographs, with leathery wings folded over the back like a leaf, big oval eyes, spined grasping forelegs and a dark eyespot on each foreleg; book scorpions (pseudoscorpions) sculpted from photographs, with a dark eyed carapace, a broad abdomen of split plates banded dark on pale amber, and long glossy red-brown pedipalps whose swollen claws gape open as they threaten; slender water striders whose feet dimple the water; plump, segmented snow fleas; and the antlion's toothed jaws. Grasshoppers and both walking predators use articulated stepping legs, which fold in when they die.
- **Bosses.** Each boss lives in one biome and has its own moves and a boss health bar:
  - Broodmother Spider (forest)
  - Ironback Beetle (rocky highlands)
  - Elder Centipede (swamp)
  - Orchid Empress (savanna): a giant orchid mantis, pink and white with cone-shaped eyes, petal-lobed legs and a curled abdomen, sculpted from photographs. She chops at you with one scythe-like foreleg at a time, each blow marked by a red ring that follows you and then locks just before it lands. She sweeps both blades low across the ground in front of her (jump over them) and pounces from range. Halfway through the fight she molts, leaving her empty skin behind, and the winged adult flashes her wings to blow you back, then glides up and dives on you, even up a tree.
- **The Rufa Thatch (forest dominion).** The forest is ruled by red wood ants (Formica rufa), whose thatch domes of pine needles stand in its clearings: six outlying nests, the nearest a few minutes from the start, and their capital about 1,000–1,400 units out. Each nest has its own queen in a royal chamber at the bottom of a spiral tunnel. Kill a nest's queen and the nest is yours: it flies your wine pennant, shows on your map as a wine fort, and you can rest at it and wake there when you die (it counts as a whole nest, so it works without a queen of your own). Its store chamber slowly fills with sugar, resin and fiber for you to take (up to 40, 10 and 20). The scent trails in each nest you take lead to another, which goes on your map. The capital's queen cannot be hurt while any of the six daughter nests are still theirs, or while her champion, the Rufa Warden, lives. Take the capital and the forest is conquered: no more red ant thieves or night raids, and your acid tank holds 25% more. Progress shows on the Tab goals sheet. Older saves keep their red ant nest as the first of the six.
- **Termite colonies.** Termite mounds with soldiers, workers and a hidden queen deep below. Mounds are modelled on the cathedral mounds of Macrotermes: a broad, buttressed base of iron-red chewed earth from which a tall, fluted main chimney rises about 25–40 units above the ground, with a few lesser spires fused round it on the shoulders, all ringed with the bulges of each season's building and closed at the top. Their surface is pellets of baked soil, washed paler down the rain runnels and dusty where it faces the sky. Distant silhouettes show the same base and chimney. Entrances and underground rooms stay in place, with enough earth over the entrance hall; the Great Mound remains larger than ordinary colonies. Saved terrain edits are preserved, so edited chunks can retain parts of an older mound shape. Nearby soldiers try to flank while the closest presses forward, and open their jaws before biting; draw them apart or dodge the windup. Killing the queen destroys the colony. The termites are modelled on mound-building termites: pale, blind workers with beaded antennae and the dark gut showing through their skin; soldiers with huge orange-brown heads and long crossing jaws; and an enormous swollen queen whose back plates are pulled apart across her pale abdomen.
- **Raiding a mound.** A raid can be read and outplayed rather than stumbled through:
  - **Guards.** Soldiers take their posts in a fixed order (inside the door, the queen's antechamber, the great hall, beside the queen, then rooms on the way down) and walk fixed rounds from them, pausing at each stop, so watching one round tells you its way. The royal guard stands by the queen. At their mound soldiers see only ahead (about 70° to each side, 14 units, never through walls) and feel you only when you are right behind them.
  - **The alarm.** A soldier that finds you while the mound is calm drums the alarm with its head for 3 seconds first, under a "!" that turns from yellow to red: kill it in time and nobody hears. A worker that sees you runs to warn the nearest soldier, which then drums; catch it on the way. Once the alarm sounds, the 3 soldiers nearest to it hunt you through the tunnels, feeling where you are, and the queen lays a soldier every 8 seconds (up to 4 beyond her usual 8). After 60 seconds of alarm the mound goes into lockdown: the royal guard closes ranks in the antechamber, heads toward the way in. 30 seconds out of every soldier's sight calms the mound again. Hurting the queen sounds the alarm at once.
  - **Armour.** A soldier's head is armoured: hits from the front do half damage, from behind 1.5 times, and on a soldier that has not noticed you 2.5 times for a second after the first blow. Floating words over it show which. A soldier killed before it finishes drumming makes no sound.
  - **Sabotage.** Spray acid in a nursery for 2.5 seconds to spoil its eggs. Each spoiled nursery slows the queen's laying (once every 44 seconds instead of 22 with one spoiled, 66 with two, and so on), and with all of them spoiled she lays nothing.
  - **Termite scent.** Wear it with Shift+Z and for 30 seconds termites take you for one of their own: soldiers and workers ignore you and hunters lose you. It is gone the moment you attack, spray acid, light a fire, throw something, dig, fill or smooth, sprint within 8 units of a soldier, or walk into the royal cell, its antechamber, a nursery or a sealed room (the HUD warns you when one is just ahead). You cannot put it on while a soldier that is after you can see you. Night raiders are not fooled by it.
  - **The HUD.** At a living mound, lines under the controls show its state (calm, a soldier drumming and the time left to stop it, the alarm with the number of hunters and the time to lockdown, or lockdown) with how long until it calms, the queen's direction and depth, how many nurseries are spoiled, the spoiling progress while you are in a nursery, and the scent's time left. A message marks each turn: the drumming, the alarm, lockdown, calm, a silenced drummer, a spoiled nursery.
- **Creature terrain collision.** Walking, attack knockback, separation and stopping check the movement path through voxel terrain, not just its destination, so termites cannot step through a thin mound wall during a slow frame. Ground checks cover the full falling distance; solid voxel floors also stop a fall while their physics collider is being rebuilt.
- **Colony tiers.** Four tiers (Founding, Settlement, Stronghold, Dominion), each with goals that unlock new recipes. Press Tab for the goals sheet: the same leaf paper and rope as the craft menu, with each goal ticked off in an inked box and an inked bar for how far along it is. The campaign ends when you collect three biome relics and destroy the Great Mound and its queen.
- **Saving.** Only what you changed is saved. The game autosaves every minute and when you close the window.

## Controls

Press **F1** in game for the full list.

### Movement and camera
| Input | Action |
|---|---|
| W / S | Walk forward / backward |
| A / D | Steer left / right |
| Mouse | Look around |
| Space | Jump (on a spring grass dew drop: get flung; in the air with a dandelion seed: glide; on a leaf raft: hop, or float down a dip with a seed) |
| Shift | Sprint |
| Ctrl | Dash (A, D or S + Ctrl to dodge) |
| Esc | Release the mouse (click to recapture) |

### Digging
| Input | Action |
|---|---|
| Hold left click | Dig |
| Hold X + left click | Fill with soil |
| Hold right click | Smooth walls |
| Hold X + right click | Level a floor or vertical wall along the first plane |
| Mouse wheel or [ ] | Change dig size |
| = | Cycle tunnel and chamber shapes |

### Combat
| Input | Action |
|---|---|
| Hold G | Acid spray |
| Middle click or \` | Lock on / off |
| I | Switch target |
| Y | Craft selected ammo: soil into a rock, or acid into bombs |
| V | Throw selected ammo |
| Shift+V | Switch rocks / acid bombs |

### Colony and survival
| Input | Action |
|---|---|
| E | Get on or off a leaf raft, a tired beetle or a dazed dragonfly; pick up the marked resource or find; pull up the plant you aim at for its seeds; feed a campfire; otherwise open a box or barrel, tend a garden bed, or change class at your queen |
| , | Choose which seed to plant |
| Hold F | Drink water |
| T | Eat sugar |
| Q | Feed the queen |
| H | Light a fire (tap), or hold and sweep your aim to pour a burning line |
| Hold J | Douse a fire |
| C | Crafting menu |
| 1 to 9 | Hold a hotbar item (or pick a piece in build mode) |
| Hold Alt | The wheel. Point at something and let go to take it. A bar at the top switches tabs (click a tab or scroll): **Resources** holds your hotbar items, with empty hands in the middle; **Paint** holds your dye colours and takes out your dye pots. Taking anything from Resources puts the dye away |
| B | Toggle build mode |
| Shift + T | Planting: 1 to 9 or mouse wheel picks the seeds, left click plants, right click pulls up what you planted, E pulls up grass for seed |
| While painting | 1 to 7 add or remove a pigment in the mix, hold left click to spray, right click to wash off, X to switch to stencils (left click stamps, mouse wheel picks the stencil, Enter types words), mouse wheel or [ ] for size |
| Shift + B | Mould mud: 1 to 7 pick the tool (add, carve, smooth, pull, flatten, wet, dry), hold left click to use it, hold right click to smooth, mouse wheel or [ ] for brush size, Enter to dry everything near you |
| R | Rotate the piece (build mode or holding an item); otherwise show all resources or just the last one used |
| Left / right click | Place / remove (build mode or holding an item) |

### Information
| Input | Action |
|---|---|
| M | World map (Z to zoom) |
| Shift + M (map open) | Temporarily show unexplored terrain and rivers; press again or close the map to restore fog. Exploration progress is unchanged; undiscovered landmarks remain undiscovered. |
| Z | Scent sense: smell what is nearby (when the map is closed) |
| Shift + Z | Wear termite scent: termites take you for one of their own for 30 seconds |
| Tab | Colony goals |
| U | Termite tracker |
| L | Pheromone trail on / off |
| O | Wipe your trail |
| F1 | Controls |
| F5 | Save |
| Shift + F9 | Delete the save and start a new world |
| - | Cycle graphics quality (Medium and High use FXAA edge smoothing) |
| F3 | Performance panel |

### Testing keys
These are for development and will be removed or hidden before release.

| Input | Action |
|---|---|
| \\ (Shift + \\ to go back) | Teleport between test spots; biome variants are grouped after Start, beginning with the deserts |
| N | Skip 3 hours |
| K | Respawn |
| P | Make termite soldiers passive |
| ' | Force a rockfall |
| F7 | Force a raid on your queen |
| ; | Force a worm |
| / | Force a boss |
| . | Force a dragonfly |
| F4 | Graphics probe |

## Getting started

**Requirements**
- [Godot 4.7](https://godotengine.org/download) (standard version, not .NET)
- A GPU that supports the Forward+ renderer. The project uses Jolt Physics and Direct3D 12 on Windows.

**Run it**
1. Clone the repository.
2. Open Godot, click **Import**, and select the project folder.
3. Press **F5** to run the main scene.

`main.tscn` holds a root `Node3D` named `Main` with a `DirectionalLight3D` child and `main.gd` attached. Everything else (terrain, ant, camera, HUD, creatures, scenery) is created by code at startup.

## Project structure

| Folder / file | Purpose |
|---|---|
| `main.gd` | Startup, per-frame update order and input. Hands the work to the modules below |
| `creatures/` | The player ant, the shared creature base, spiders, beetles, centipedes, worms, fireflies, termites and the Orchid Empress boss (`orchid_empress.gd`) |
| `woodlands.gd` | Which kind of woodland grows where in each biome, and each one's ground, light and undergrowth |
| `woodland_landmarks.gd` | The forest woodlands' landmarks: boulder rings, fairy rings, fallen logs and giant cones |
| `more_trees.gd` | The woodland trees: birch, maple, redwood, cypress, mangrove, baobab, marula, Joshua tree, palm, larch, bristlecone, snow fir, dwarf birch, cherry, hawthorn and poplar |
| `world_content/resource_model.gd` | The resource and relic models, biome variants and contact shadows used by `pickup.gd` |
| `world_content/furniture_model.gd` | The water barrel, wooden box and garden bed models, and the wood shader |
| `world_content/lamp_model.gd` | The glow, crystal and shell lamp models and their glowing materials |
| `creatures/models/` | The creature bodies built in code, and the shared toolkit (`bug_parts.gd`): materials, lofted shapes, IK legs, gaits and the mesh cache |
| `creatures/models/sculpt/sculpt.gd` | Distance-field sculpting: shapes blended as distance fields, meshed with Surface Nets, painted and given baked ambient occlusion |
| `creatures/models/sculpt/insect_design.gd` | What every sculpted design shares: painting, ambient occlusion from the whole animal, and small parts built as tubes (beaded segments, claws, spines) |
| `creatures/models/sculpt/sculpt_rig.gd` | What every sculpted creature's rig shares: loading its baked body, its skin and eye materials, and walking legs placed by inverse kinematics |
| `creatures/models/orchid_mantis/` | The orchid mantis: its sculpt (`mantis_design.gd`), the baker that turns a sculpted design into a scene (every sculpted creature), the rig that poses both mantises in play (with the adult's wings and the skin it sheds), and their skin, eye, wing and shed-skin shaders |
| `creatures/models/green_mantis/` | The green praying mantis of the savanna: its sculpt (`green_mantis_design.gd`) and the baked `green_mantis.scn` |
| `creatures/models/ant/` | The ant's sculpted body (`ant_design.gd`: head, jaws, thorax, waist, gaster and where its hairs stand) and one baked scene per caste, which `creatures/ant_model.gd` loads and gives its legs and antennae |
| `creatures/models/grasshopper/` | The grasshopper of the plains: its sculpt (`grasshopper_design.gd`), the baked `grasshopper.scn`, and the rig (`grasshopper_model.gd`) that walks it and kicks its jumping legs |
| `creatures/models/centipede/` | The centipede's sculpt (`centipede_design.gd`) and baked `centipede.scn`; `creatures/models/centipede_model.gd` fits the shared body sections and their IK legs onto the moving chain |
| `creatures/models/beetle/` | The ground beetle and dung scarab sculpt (`beetle_design.gd`) and their two baked scenes; `creatures/models/beetle_model.gd` poses their shared IK rig and animates the antennae |
| `creatures/models/pseudoscorpion/` | The pseudoscorpion of the highlands: its sculpt (`pseudoscorpion_design.gd`), the baked `pseudoscorpion.scn`, and the rig (`pseudoscorpion_model.gd`) that walks its eight legs, raises its pedipalps and opens its claws |
| `managers/` | Game systems: abilities, atmosphere, building, digging, population, progression, raids, save/load, world streaming and the object registry |
| `terrain/` | Chunk storage, terrain generation, Surface Nets meshing, far terrain and the world map (`map_symbols.gd` draws the map's place symbols; `map_icons.gd` keeps the Adinkra symbols the paint stencils use) |
| `terrain/far_trees.gd` | The stand-in trees on the distant ground: one for each kind of real tree, and which of them grow in each kind of woodland and how thickly |
| `terrain/streams.gd` | The three long rivers: their looping paths from and back to the edge river, riffles, low grassy banks and the current |
| `world_content/river_water.gd` | The rivers' flowing water, drawn straight from their paths |
| `world_content/river_life.gd` | River rocks with white water, gravel bars, leaf rafts (`leaf_raft.gd`) and bank seed clocks |
| `managers/rafting.gd` | Riding a leaf raft and the river current |
| `managers/outposts.gd` | Outpost nests: placing rules, respawning at the nearest one, resting, and their model |
| `managers/dominion.gd` | The Rufa Thatch, the forest's red wood ants: placing their seven nests, taking them, the capital's guard and Warden, conquest and its reward; each nest is a `managers/rival.gd` |
| `managers/creature_rides.gd` | Riding a tired beetle or a dazed dragonfly: steering, grip, bucking and ramming |
| `managers/painting.gd` | Painting: mixing dye pots, spraying and washing the ground and sculptures, stencilled signs and saving them |
| `world_content/pigments.gd` | The seven dye pigments: where they grow, their models, and how two pigments mix into a colour |
| `world_content/flame_fx.gd` | The flame and smoke shaders used by every fire |
| `world_content/campfire.gd` | Campfires: the model, fuel, light, keeping creatures away and the updraft |
| `managers/ground_cover.gd` | Ground you burnt or cleared, which stays bare, and bushes and trees you burnt or pulled up |
| `managers/planting.gd` | Pulling plants up for seeds, planting them and growing them |
| `managers/molding.gd` | Moulding mud: the fine sculpture grid, the seven tools, wetting and drying, costs, falling and saving |
| `terrain/sculpt_mesher.gd` | Surface Nets for sculptures, run on worker threads |
| `terrain/tunnel_shapes.gd` | The tunnel shapes you can dig (round, box, star, moon) as 2D distance functions and preview outlines |
| `managers/speed_feel.gd` | Making speed feel fast: wider view, footstep bob, dust, grass flicks, wind streaks and wind sound |
| `world_content/` | Trees and flora placement, pickups, placeables, fire, pheromones and water |
| `ui/` | HUD (the crosshair arcs are `vital_arcs.gd`), compass, crafting menu (item pictures in `item_icons.gd`, paper, rope, leaf, checkbox and bar art in `parchment_art.gd`, also used by the goals sheet, fonts in `ui/fonts/` under the SIL Open Font License) and storage menu |
| Root `.gd` files | Scenery makers (trees, rocks, cacti, grass, cabin, corn field), lake and sky life, effects, graphics settings, disasters, farming, targeting and debug tools |

## How it works

- **Chunks.** The world is stored sparsely as 16x16x16 chunks of density and material samples. Only chunks that exist use memory.
- **Density field.** Each sample stores how solid it is (positive is solid, negative is air). The surface is wherever the value crosses zero.
- **Meshing.** Each chunk is meshed with Surface Nets. Chunks read one sample past their edges, so neighbouring meshes match without cracks.
- **Editing.** Digging subtracts a capsule from the density field (or, for a shaped tunnel, the shape's outline pushed along the way you aim), and only the chunks that changed are re-meshed.
- **Streaming.** Terrain is generated in columns around the ant within a per-frame time budget. Only nearby ground has collision, deep ground is only generated close to you, and creatures only think when they are near (about 64 units). Bosses keep going while you are within 100 units of them and finish any move they are in the middle of, and thrown webs, globs, clods and bursts of dust always play out, so walking away mid-fight never leaves anything frozen in mid-air. Distant edited columns are compressed to disk before their voxel data and untouched baselines leave memory; returning restores their density, materials and paint. Failed writes keep the edits resident. A missing or corrupt saved chunk stops terrain loading and disables saving rather than replacing your tunnels with pristine ground. Scenery regions are built nearest first, favouring the way you are walking; queued regions left more than two columns past the terrain data are dropped and asked for again if you return. Finishing a column's deep ground re-meshes only the layers that touch it (a chunk's mesh reads one layer above and below), not the surface of nine columns. Regions far behind you are freed one per frame instead of several at once.
- **Frame costs.** Finished terrain generation jobs are applied over multiple frames rather than all at once; a single job can still exceed the budget. Obstacle checks avoid copying nearby lists, grassless tiles skip tuft generation, and distant grass has fewer triangles. A region's creatures are made one per step, after the step that chose them, so their spots and the region's dice are unchanged. A termite colony brings its queen first, then the rooms' contents, then one termite per step, and a lake makes its bed a few tries per step before its extras, lily pads and fish (each fish a step of its own), rolling the region's dice in the same order as before; together these took the worst single steps from about 240 ms (a colony) and 50-100 ms (a lake region) to a few tens of milliseconds. Dens of a kind share eight shapes. `Flora.Builder` transforms whole arrays and reads each sphere, box and cylinder from the graphics card once at a standard size, stretching it to each piece (`PrimitiveMesh.get_mesh_arrays()` reads back from the GPU, about 2 ms a call while the game draws), which took a cabin from about 150 ms of parts to a few milliseconds. F3 includes `far terrain` and `main total` timings; `main total` includes the other work timed inside the main update, so those lines overlap.
- **Settling history.** Nearby-scar buckets replace all-pairs connectivity searches, and connected groups are cached until a dig or completed fill changes them. Deep tunnels still protect their connected shallow entrances; old unprotected shallow holes still fill in. Unloaded holes keep their pending settling work until their edited chunks return.
- **Creature proximity.** Separation, fire fear and silk-trap checks use maintained 16-unit spatial buckets instead of scanning whole registry lists. Actor transforms update membership, and creature bounds grow with their size so small creatures still notice large bosses. Candidate lists preserve registration order; the original distance, height and trap-use rules still decide interactions.
- **Creature animation.** Walkers, spiders, flying insects and nest queens keep full-rate poses within 32 units of the camera or player, plus a conservative body-size margin. More distant visible models pose at about 30 Hz through 80 units (plus the margin), then 15 Hz. Models entirely outside the camera frustum skip posing; turning back refreshes them immediately without replaying off-screen time. Bosses, mounts and sessions without a camera stay full-rate. Armour/curl state, spider landing springs, firefly lights, colony timers and death animations are not throttled. Worm tubes share this cadence instead of stacking another frame skip. This changes update frequency, not models, materials or rendering quality.
- **Creature thinking.** Each creature's thinking and movement (`_physics_process`) runs every physics step within 32 units of you (plus its body size), where every kind notices, chases and bites; farther out it runs every second step while on screen and every fourth while out of view, each on its own beat, with the skipped time handed on so speeds and timers are unchanged (`Creature.sim_delta`). Bosses, mounts, dying creatures and anything you hurt in the last 8 seconds stay at full rate. Creatures were about 5 ms of every physics step, and several physics steps run in a slow frame.
- **Species colours.** Sculpted beetles and centipedes take a species' colours in their shaders (`creatures/models/sculpt/species.gdshaderinc`), matching the mesh recolouring within one 8-bit step, so a new species costs nothing and keeps its distance detail levels; recolouring their baked meshes took about 300 ms and dropped those levels. Spiders and dragonflies are still recoloured on their shared meshes, made for every species while the game opens (`CreatureKinds.warm`); dragonfly wings, which carry no colours, are shared and never read back.
- **Player loading edges.** Walking, dashing and swimming check the intended path before moving into unfinished terrain or water. Unsafe steps pause in place with a rate-limited message, rather than moving forward and being teleported back to an older position. Dry banks, bridges and tunnels below pools are not blocked by water loading; starting inside unfinished water still permits leaving it. F3 shows the current movement wait and a fall-recovery counter. Genuine terrain fall-through recovery remains enabled and logs its old/new positions as `[movement] Terrain fall recovery` so loading waits can be distinguished from actual corrections.
- **HUD updates.** Storage is aggregated in one pass at about 5 Hz, with immediate refreshes when carried amounts, capacities or container membership change. Resource labels and folded rows only change when needed. Ordinary hint text runs at about 10 Hz; bars, panel visibility and carried amounts still update each frame, and new messages force a text refresh. Crafting and spending always read live storage, not the HUD snapshot. F3 includes a separate `hud` timing line.
- **Water builds.** A lake or river piece works out its water a slice at a time, and all water builds share about 1.5 ms of each frame (`BUILD_SLICE_MS` in `world_content/water.gd`), so walking up to a big lake no longer hitches. Water fills in over a few frames instead of all at once.
- **Distant trees.** Past the handover (about 190 units) the real trees fade out and stand-ins fade in on the middle and far terrain pictures (`terrain/far_trees.gd`). Each kind of woodland is drawn with stand-ins of the trees that really grow there, in the same shares and about as thick on the ground: white-trunked round crowns over a birch grove, red, orange and gold crowns over a maple wood, lone oaks on open grassland, snowy firs in the tundra and nothing over knee-high scrub. Each stand-in keeps its real tree's size and outline in a few hundred triangles (fewer on the horizon picture) and is coloured to match it from the handover distance in the game's own light, regional autumn tint included. Far hedgerows follow the meadow's field boundaries and wind-bent pines lean the same way as the real ones. When you walk far enough for a picture to move, the samples it already has are copied across (the grid is snapped, and every sample depends only on where it is), so only the new strip along its edge is worked out; the mesh rows and each kind of stand-in are then filled a slice at a time and the new picture is shown whole.
- **Resource piles.** Pile pieces cast no shadow of their own (the soft patch under the pile does that) and are not drawn past 90 units (`PILE_SEE` in `world_content/pickup.gd`). Relics are left alone so their beam stays visible from far off. This cut the objects drawn in a loaded world by about a quarter and shadow casters by almost two thirds.
- **Sculptures.** Moulded mud lives in its own grid, four times finer than the ground (a sample every 0.25 units), cut into 4-unit chunks so it can hold real detail. Each chunk is meshed with Surface Nets on a worker thread and given a collision shape. Each sample stores whether it is wet (or when it was dried, so the shader can fade it pale). When ground is dug away near a sculpture, the game waits for the digging to pause, finds each separate piece of mud with a flood fill, and drops any piece that no longer touches the ground, a building piece or other mud.
- **Sculpted creatures.** The mantises, the ant's body, the grasshopper, the centipede and the pseudoscorpion are not built at startup. Each design (`creatures/models/orchid_mantis/mantis_design.gd` for the orchid mantis, `creatures/models/green_mantis/green_mantis_design.gd` for the green praying mantis, `creatures/models/ant/ant_design.gd` for the ant, `creatures/models/grasshopper/grasshopper_design.gd`, `creatures/models/centipede/centipede_design.gd` and `creatures/models/pseudoscorpion/pseudoscorpion_design.gd`) describes each body part as blended distance fields; `bake.gd` meshes the parts with Surface Nets, paints them, bakes their ambient occlusion and detail levels, and saves the kind's scene (`orchid_mantis.scn`, `green_mantis.scn`, `ant_worker.scn`, `ant_soldier.scn` and `ant_queen.scn`, `grasshopper.scn`, `centipede.scn`, `pseudoscorpion.scn`), which is all the game loads. After changing a design, bake it again with `Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://creatures/models/orchid_mantis/bake.gd -- orchid` (or `-- green`, `-- ant_worker`, `-- ant_soldier`, `-- ant_queen`, `-- grasshopper`, `-- centipede`, `-- pseudoscorpion`; add the part names, as in `-- orchid head,femur`, to rebake only those parts). A full bake takes 20 to 40 seconds. The rigs that pose them in play share `creatures/models/sculpt/sculpt_rig.gd`. The ant's legs and antennae, which move every frame, are still built in code (`creatures/ant_model.gd`). Its vertex colours are stored at half strength (`AntModel.TINT_ROOM`) so parts can be lighter than the body colour; any colour given to the ant's shell materials goes through `AntModel.tint()`.
- **Baked beetles.** `creatures/models/beetle/beetle_design.gd` also uses the shared baker. Run the same command with `-- beetle` or `-- dung_beetle` after changing it; the two scenes remain separate so scarab coloring and anatomy cannot affect ground beetles.
- **Paint.** Each ground chunk can carry a paint layer, one colour number per density sample (0 means none). The surface mesher averages the colours of the painted corners around each vertex into a per-vertex custom channel, and the terrain shader mixes that dye in with a little grain so it looks soaked in rather than flat. Sculpture samples carry the same colour number and become vertex colours. Colour numbers 1 to 7 are the pure pigments and 8 to 28 the pairs; each pigment is a point in red, yellow, blue paint space, two pigments mix by taking the stronger of each, and the result is turned into screen colour, which is why yellow and blue give a real green rather than grey. Signs are Godot decals whose pictures are drawn once into a small viewport and then kept as plain textures.
- **Ground cover.** The wild grass, flowers, bushes and trees come from the seed and are rebuilt the same every visit, so changes to them are kept separately: a list of cleared square units (no wild grass or flowers grow there), squares where you sowed grass, single plants you pulled up, and bushes and trees by where they stand (burnt or gone). Rebuilt scenery checks these lists. Burnt turf is turned to soil in the terrain itself, so it is saved with your other changes to the ground.
- **Flames.** Each fire is a few upright cards that turn to face the camera. A shader runs two layers of noise on each, pushed upward and twisting each other, and shapes them into a tapering flame whose heat sets the colour; the cards add their light to the scene so they glow in the bloom, and fade where they meet the ground. Smoke uses the same trick with slower, wider noise.
- **Climbing.** The ant casts rays to find the surface it should stick to, then rotates its "up" direction toward that surface's normal.
- **Saving.** The world comes from a seed, so the save only stores what changed: dug chunks, placed items, colony storage, destroyed termite colonies, the time of day and your ant. A changed chunk is stored as the change itself (how far each sample moved from the ground the code makes there), not the whole chunk, so when an update reshapes the land your tunnels and fills follow the new ground. Saves from before this stored whole chunks shaped by older ground code, which left sunken or raised squares with cliff edges and plants floating over them. They are repaired once when loaded: each old column is slid up or down to meet today's surface, judged from spots that still have their natural top (grass, meadow, sand, snow, mud) so dug pits are not mistaken for the shift, and items standing there move with it.

  Saves now use a version-two manifest (`user://colony_save.dat`) and compressed, integrity-checked files in `user://terrain_chunks/`. **Back up and restore both together**, with the game closed; the manifest alone no longer contains your terrain. Version-one saves load automatically, with their inline terrain gradually paged out even for places you have not revisited. Chunk versions are immutable so paging a newer edit cannot overwrite the last successful save. Older chunk versions remain on disk; Shift+F9 clears their files when starting a new world. Disk usage and lightweight chunk/scar metadata still grow with excavation history, but distant voxel payloads do not stay in RAM or get recompressed into every save. This is not a fixed total-memory or frame-time guarantee.

## Smoke benchmark

Run with the Godot console executable to check startup, the ant and camera, and a save/load round trip in two separate processes. The test copies the project into a temporary directory and uses a separate temporary user-data directory; it never uses your normal save or settings:

```powershell
powershell -ExecutionPolicy Bypass -File .\tests\run_smoke.ps1 -Godot "C:\path\to\Godot_console.exe"
```

For a faster headless check of save-file writing and loading without launching the game scene, add `-SaveOnly`. It checks sample ant resources and changed terrain data across two processes; it does not test restoration into a live world.

Add `-ExcavationOnly` instead for paging, return visits, save/restart, legacy migration, disk-failure protection and shallow/deep settling checks. Its synthetic flat-terrain stress fixture edits 512 columns (three chunk layers each), asserts at most 24 resident chunks while retaining all edits, and verifies every stress chunk in a fresh process. It also measures connectivity work for 2,000 and 10,000 scars and checks that unchanged history reuses its groups. This checks persistence and history scaling, not rendered gameplay FPS or procedural-generation speed.

On the development machine, the isolated runner's fresh-import step can exit with an access violation before tests start. From an already imported working copy, the excavation test can instead use its own explicit temporary storage (it never reads the normal save):

```powershell
$testDir = Join-Path $env:TEMP ("ant-excavation-test-" + [guid]::NewGuid().ToString("N"))
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/excavation_scaling_test.gd" --quit-after 3000 -- write $testDir
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/excavation_scaling_test.gd" --quit-after 3000 -- read $testDir
```

Add `-EncounterOnly` instead to check encounter intervals, idle pauses, unsafe-placement retries and clock save/restore without launching the game scene.

Add `-LightingOnly` instead to check day/night lighting, weather, underground transitions and graphics quality settings without launching the game scene.
Add `-LampOnly` instead to check lamp placement, support and save restoration.
Add `-DesertFloraOnly` instead to check desert flower species and distribution.
Add `-TermiteCombatOnly` instead to check soldier coordination, bite warnings, raid behavior and mound defence (sight, drumming, armour, silent kills, responders, lockdown, calming, worker warnings, termite scent, nursery spoiling and the queen's laying).
Add `-HunterCombatOnly` instead to check spider pounces, centipede retreats, acid recovery and raid disengagement.

Check ammo crafting, class limits, input switching, blast radius/damage, projectile impacts, HUD separation, old-save defaults and a temporary disk save round trip without accessing normal saves:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/acid_ammo_test.gd" --quit-after 600
```

The full smoke test also checks that bomb counts and ammo selection survive a save/load round trip.

Check terrain completion budgeting, nearest-ahead region order, deep-ground re-meshing that leaves the surface layers' meshes unchanged, lake beds made in parts matching ones made in one go, termite colonies arriving over several steps, and obstacle lookup equivalence without accessing normal saves:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/streaming_budget_test.gd" --quit-after 1200
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/obstacle_lookup_test.gd" --quit-after 1200
```

Check that a moved distant-land picture matches one built from scratch (ground, colours, water and stand-in trees) while working out far fewer heights, and that `Flora.Builder` still makes the meshes of the old vertex-by-vertex version from its cached standard shapes:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/far_terrain_reuse_test.gd" --quit-after 2400
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/flora_builder_test.gd" --quit-after 1200
```

Check that the species shader gives the same colours as the mesh recolouring, and that dressing a sculpted beetle keeps its shared mesh. It renders, so run it with a window:

```powershell
& "C:\path\to\Godot_console.exe" --windowed --resolution 480x480 --path "." --script "res://tests/species_colour_test.gd" --quit-after 3000
```

### Movement benchmark

For a repeatable streaming test, set `$env:ANT_STREAM_SPRINT = "1"` before running the movement benchmark. This moves the ant straight ahead at sprint speed using game time, following ground height above obstacles. Terrain and water readiness checks still apply. The report includes the share of samples with scenery visible 48 units ahead (`ahead_ready`) and counts blocked steps by reason (`wait_reasons`). Entries with a `frame_` prefix record the state after each frame and can overlap the blocked steps. Clear the flag with `Remove-Item Env:ANT_STREAM_SPRINT` to resume ordinary keyboard tests.

For slower machines, **Esc → Picture → Fast preset** saves Low quality, Near draw distance, 50% render resolution and half the usual grass density. It turns off dust and grass shadows. Each option can still be adjusted separately.

Set `$env:ANT_RENDER_PROFILE = "1"` before a movement benchmark to measure individual rendering costs in a paused view. Clear it with `Remove-Item Env:ANT_RENDER_PROFILE` before comparing ordinary walking runs.

Walks the ant through a fresh world with real key presses (W and Shift) and reports how smooth the frames are and how soon the scenery ahead is ready. It loads the world, waits for the start to finish building, stands for 10 seconds, then walks for 40. It uses the same isolated copy and user directory as the smoke test, so it never touches your save; your compiled shader caches are copied so the run measures the game rather than first-time shader compiling. The game window never takes the keyboard focus, so typing in another program cannot steer the ant or open the Esc menu; if the Esc menu opens or Draw distance changes anyway, the result is marked `"interrupted": true` and the runner warns that it is not comparable. Add `-SettingsFile` to run with your own graphics settings:

```powershell
powershell -ExecutionPolicy Bypass -File .\tests\run_smoke.ps1 -Godot "C:\path\to\Godot_console.exe" -MovementOnly -SettingsFile "$env:APPDATA\Godot\app_userdata\First-project\settings.cfg"
```

Results go to `tests/movement-results.json` (or `-OutputPath`), one block for standing and one for walking: frames per second and frame times (average, p50, p95, p99, worst), the frame split into physics (and physics steps per frame), scripts (`_process`) and drawing, GPU time, draw calls and triangles, every F3 timing line (average per frame and worst), the most work waiting in each queue, nodes made and freed per second, how far it walked and how often it waited for terrain, and the scenery: `near_ready` is the share of the 32-unit squares within 64 units that were built and shown, and `scenery_gap_min`/`_avg` is the distance to the nearest unfinished square within the drawn ground (higher is better). Other programs running on the machine change the results a lot (the same code walked at 16 to 35 frames per second on the development machine), so compare runs made one after the other, alternating the versions, on an otherwise idle machine. Three such pairs before and after the walking optimizations (Low quality, near draw distance, 1280x720) averaged 18 against 25 frames per second walking, 63% against 91% of nearby scenery ready, and a worst frame of 290-410 ms against 140-330 ms; the distant ground's rebuild went from 6-10 ms a frame to 0.5-2 ms.

Check forest-only land/lake logs, hollow-log passage clearance and scenery collision against visible meshes without accessing normal saves:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/scenery_collision_test.gd" --quit-after 2400
```

Add `-AntModelOnly` instead to check caste changes, animated legs, mesh sharing, the jaws opening as the ant digs, the red ants' dark gaster, armour appearance and HUD arc placement without launching the game scene.

Check the baked centipede's shared geometry, connected IK legs, travelling gait, bite-claw animation, Elder poses, burrowing and death folding without accessing normal saves:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/centipede_model_test.gd" --quit-after 1200
```

Check beetle mesh sharing, animated legs, Ironback shell poses, and the dung beetle's ball-handling poses:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/beetle_model_test.gd" --quit-after 1200
```

Add `-FarmingOnly` instead to check underground fungus, harvest rewards and save restoration without launching the game scene.

The test opens two 640x360 game windows in sequence. After both phases succeed, the 300-frame cold-start benchmark is written to `tests/benchmark-results.json` (or use `-OutputPath`); it includes loading and shader compilation, so compare results on the same machine and settings. The temporary project imports its own resources and does not use your editor cache. The headless renderer reported mesh errors during this automated test, so the full test uses the normal renderer. The automated test process exited with an access violation after its save phase on the development machine; the full reload phase and benchmark output remain unverified. This does not establish a crash in normal play.

After importing the project, check tributary generation, shallow crossings, confluences and sloping swamp water directly:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/tributary_test.gd"
```

Check spatial lookup equivalence, movement, resized bosses, hazard priority, HUD refreshes and live crafting totals without opening the game or accessing saves:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/proximity_hud_test.gd" --quit-after 1200
```

The test reports candidate visits for 1,000 and 5,000 spread-out creatures and storage passes over 600 simulated HUD frames with 200 containers. These are synthetic CPU-work checks, not rendered gameplay FPS measurements; crowded buckets still cost more than sparse ones.

Check animation cadence, frustum-edge bodies, camera turns, gameplay timers, armour, landing springs, lights and off-screen death cleanup without accessing saves:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/animation_lod_test.gd" --quit-after 1200
```

At 60 simulated physics ticks per second, the two-second fixture requires 120 nearby poses, 60 middle-distance poses, 30 distant poses and no off-screen poses. It also checks variable frame times and immediate returns to a closer tier. These counts verify reduced visual work, not gameplay FPS. It also checks the thinking tiers: every step nearby, about every second step farther off on screen and every fourth out of view, with no movement or timer time lost, full rate for bosses, mounts and creatures you hurt, and full rate again as soon as you come near.

Check that every kind of woodland has distant stand-ins of its own trees, as thick as the real woods, and that far hedgerows follow the field boundaries, without opening the game or accessing saves:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/far_trees_test.gd" --quit-after 1200
```

Check that worker threads working out the ground are handed frozen copies of the pools while the water changes the live ones on the main thread, and still work out the same lake beds and banks:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/pool_threads_test.gd" --quit-after 1200
```

Check the Alt wheel's tabs: scrolling and clicking a tab switch between Resources and Paint without digging or resizing, the wheel opens on the tab in use, a colour takes out the dye, a resource puts it away, and Shift+P is free:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/wheel_tabs_test.gd" --quit-after 1200
```

Check loading-edge pauses without backwards movement, automatic resumption, swept fast steps, water entry, walking/swimming hooks and the retained fall-through safety net without accessing saves:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/movement_safety_test.gd" --quit-after 1200
```

Check the jump on real ground: the crouch over planted feet before the ant springs, coming down onto its feet instead of stopping in mid-air, still taking hold of steep slopes, and the landing crouch (deeper for harder landings, never into the ground, for workers and soldiers) settling back to rest:

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/jump_test.gd" --quit-after 3000
```

Check the Rufa Thatch: seven nests spaced out in the forest (the first where it has always stood), taking nests and the trail to the next, the capital's guard and Warden, conquest and its acid reward, waking, resting and the hoard at a taken nest, the map, and saving (old saves included):

```powershell
& "C:\path\to\Godot_console.exe" --headless --path "." --script "res://tests/dominion_test.gd" --quit-after 3000
```

Check staged tunnel excavation, repeated-click limits, shaped strokes and protected ground without accessing saves. This input test opens a small window because Godot's headless display cannot capture the mouse:

```powershell
& "C:\path\to\Godot_console.exe" --path "." --resolution "640x360" --script "res://tests/tunnel_digging_test.gd" --quit-after 1200
```

## Roadmap

- [x] Queen, respawning and colony health
- [x] Day and night cycle
- [x] Night creatures, termite colonies and bosses
- [x] Chunk streaming for a larger world
- [x] Classes (worker, soldier)
- [x] Traps and colony defence
- [x] Rockfall
- [x] Night raids on your colony
- [ ] More boss move sets
- [ ] More classes (forager, digger, scout)
- [ ] Bird raid disaster
- [ ] Realistic graphics pass (PBR terrain, real models, better lighting)
- [ ] Multiplayer with an authoritative server and player-run servers
- [ ] Colony versus colony raids and the regroup mechanic

## Design notes

The full game design (colony roles, economy, world zones, enemies, disasters and multiplayer rules) is in the game design document. Add a link to it here, or copy it into a `docs/` folder in the repository.

## License

Not yet chosen. Add a license before accepting contributions.

## Author

Frimpong Evans Boateng ([@1337-KB](https://github.com/1337-KB))
