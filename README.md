# Ant Colony Survival

A survival and colony-building game built in Godot 4. You play as a single ant in a huge, wild, insect-scale world. Gather resources, dig a colony underground, raise a queen, fight predators and bosses, and grow your colony until it can take down the Great Mound of the termites.

The long-term goal is a multiplayer game where each colony is a team of real players (10 or more), with no NPC workers. Rival colonies compete for resources and try to destroy each other's queens.

> **Status:** playable single-player prototype. Multiplayer is planned but not started.

## Features

### World
- **Smooth, diggable terrain.** The world is a density field meshed with Surface Nets, so tunnels and chambers are rounded and organic instead of blocky.
- **A large streamed world.** 24,000 units across, bounded by a river. Detailed terrain is generated and meshed in columns around the ant, with medium and far terrain layers out to the horizon. Terrain you dug is kept; untouched terrain is forgotten and regenerated from the seed.
- **Seven biomes.** Forest, desert dunes, rocky highlands, frozen tundra, swamp, savanna and plains. The land is split into big regions with wandering borders, one biome each, so you walk on average about 1,700 units through a biome before the next one begins. The region round the start is always forest. Each has its own plants, rocks, resources, creatures, colour grading and movement effects (snow and mud slow you, desert heat drains sprint energy faster).
- **Woodlands.** Each biome region is its own kind of woodland, and every kind appears somewhere in the world, so two forests far apart look nothing alike. The name shows next to the biome at the top left, for example "Forest: Birch grove". Around the start every biome keeps its original woods.
  - Forest: mixed forest, oak woodland, birch grove (white trunks with black marks), autumn maple wood (red, orange and gold), spruce taiga, and rare ancient groves of giant redwoods.
  - Swamp: willow marsh, cypress bayou (bald cypress with knees and Spanish moss) and mangrove tangle (trees on arching stilt roots).
  - Savanna: acacia plain, baobab stand and marula scrub (with fallen yellow fruit).
  - Desert: cactus flats, Joshua tree desert and palm oasis (date palms).
  - Highlands: pine slopes, golden larch woods and wind-bent ridges (gnarled pines all leaning one way).
  - Tundra: dead woods, snow-laden firs and dwarf birch scrub (knee-high, red and orange).
  - Plains: open grassland, cherry blossom groves and hedgerow meadows (rows of hawthorn with tall poplars).
  Each woodland also has its own feel:
  - The ground: its own floor colour and a carpet in drifts, such as red and gold leaves under the maples, rusty needles in the taiga, deep moss under the redwoods, pale grass in birch woods, pink petals under the cherries and golden needles in the larch woods. The grass blades take the same colour.
  - The light: golden in the maples, bright in the birches, cool and dim in the taiga, and a green, misty shade under the redwoods. Some woods are misty all day.
  - The undergrowth: thick and dark with moss and toadstools under spruce, ferns crowding the redwoods, white daisies and clover in the open birch woods, acorns and leaf litter in the oaks.
  - A landmark of its own, every few hundred units: a ring of standing boulders in the oaks, a fairy ring of mushrooms in the birches, a fallen maple log heaped with red leaves, giant spruce cones lying in the taiga, and in the ancient groves a fallen redwood so big you can walk along it.
  All the new trees use the same camera-facing leaf cards as the existing ones, with new card pictures for blossom, palm fronds and Joshua tree spikes.
- **Water.** Large irregular lakes with lily pads, sea plants, shells and fish, plus smaller pools and underground water pockets. You can wade, swim and drink.
- **Long rivers.** Three big rivers, each 25 to 35 units across, leave the river round the world's edge, wind for around 30,000 units through forest, meadow and hills to a wide bend about 1,100 to 1,900 units from the start, and run back out to the edge river further round. That puts six river mouths on the edge river. Both ends meet the edge river, so the water sits at its level the whole way: low, grassy banks where the land is low and a broad green valley where it rises. The water visibly flows, breaking white around rocks, over gravel bars and in the riffles: rough, fast runs every few hundred units. The current pushes you when you swim, you can drink at the bank, and the rivers show on the map (M).
- **The Spawn Point map (M).** The map is drawn like an old tribal map of the colony, named Spawn Point on a wine plaque at the top, inside a wine and gold stamped border. Every place is a carved calabash stamp in the shape of a chewed leaf (a mandible bite on one side), dyed by what it marks, with an Adinkra symbol cut into it:
  - Wine, with a small Sankofa heart seal, for the colony's own places: Spawn Point (Sankofa, go back and fetch it), your queen (Adinkrahene, chief of the symbols), your outposts (Fihankra, the walled compound) and you (Dwennimmen, ram's horns as antennae pointing the way you face).
  - Terracotta for danger: termite mounds (Akoben, the war horn) and bosses (Akofena, the crossed swords). A finished colony turns to cracked grey stone.
  - Ashanti gold for riches: biome relics (Nyansapo, the wisdom knot) and corn fields (Bese saka, the bunch of nuts).
  - Indigo for water: lakes (carved ripples) and waterfalls (carved steps).
  - Leaf green for leaf rafts (Aya, the fern) and a stone slab for cabins (Mframadan, the sturdy house).
  - A Nkyinkyim compass in the corner points north. Zoomed out, biome names are written faintly across their regions. Your pheromone trail stays green.
- **Underground.** Caves, clay pockets and stone veins, glow mushrooms and cave crystals. Tunnel worms can pop up while you dig.
- **Landmarks.** Logs, stumps, giant acorns, a log cabin in the forest, corn fields and more.
- **Plants and mushrooms.** The ground plants are modelled on real species: oxeye daisies, corn poppies with black-blotched petals and nodding buds, meadow buttercups, purple coneflowers, cattails, desert marigolds, moss cushions with spore capsules, purple saxifrage, lady ferns with fiddleheads, white clover, dandelions with seed clocks, frosted tussock grass, fallen leaves, twigs and acorns in their cups. The mushrooms are a fly agaric with warts, skirt and a young button, porcini with a netted stem and pores, a scaly parasol, a tuft of honey fungus, wavy chanterelles and glowing bonnet mushrooms. Each kind is one shared mesh, so a whole meadow stays cheap.
- **Day and night.** A 10-minute cycle with fireflies, dragonflies and other sky life.

### Your ant
- **Climbing.** The ant walks, jumps, sprints and climbs walls and ceilings by aligning itself to whatever surface it stands on.
- **Ant models.** Every ant body is built in code and modelled on carpenter ants: a dark brown worker, a soldier (major) with a huge head and toothed jaws, and the queen with her tall wing-scarred mesosoma, ocelli and swollen gaster. Legs have all five segments and step in a tripod gait using inverse kinematics.
- **Survival arcs.** Health, acid, water and soil are thin arcs hugging the crosshair, like a stamina wheel, so your eyes never leave the action: health on the left (red, with a steel dot for each shell plate you wear), acid on the right (green), and water (blue) and soil (brown) as small arcs underneath. Each one dims to a faint outline when it has nothing to tell you (health and acid while full, water and soil a few seconds after they last changed) and lights up when it does. The crosshair is a small dot in the middle of the arcs. Low health pulses. Health regenerates slowly while your colony has a queen; eating sugar heals further. Sprint energy has no bar: like Minecraft, you can tell it has run out when your sprint stops, and it refills while you walk.
- **Classes.** Change class at your queen.
  - **Worker:** fastest, carries the most, normal acid spray.
  - **Soldier:** tougher (160 health), long and powerful acid spray, stronger dash, carries only soil and water, and can turn soil into throwable rocks.
- **Combat.** Acid spray, dash attacks and dodges, thrown rocks (soldiers), and a lock-on camera that follows your target and moves to the next enemy when it dies.
- **Hiding.** Bushes hide you from creatures.
- **Pheromone highways.** Leave a scent trail to find your way home. Like real ants, you move faster along a trail: up to 23% on a fresh one. Every time you walk along or near a stretch with your trail on, that same line gets stronger (no second line is laid beside it), lasts longer and speeds you up more, up to 47% on a full highway. The trail is drawn as a low ground mist that drifts along the path toward home (your queen or nearest outpost), so you can tell which way home is just by looking: a fresh trail is a thin, broken thread of mist, a highway a fuller band of fog that flows faster. Trails nobody walks fade away. Trails are saved with the game.
- **Spring grass.** In grassy biomes, some tall grass blades are bent right over by a big dew drop at their tip. Step onto the drop and press Space to knock it off: the blade snaps upright and flings you high (about 11 units up) and far (about 40 units) through the air, further if you were sprinting. You can steer a little in flight, and you get a sip of water. A new drop slowly bends the blade back down.
- **Seed gliding.** Tall dandelion seed clocks grow in the forest, highlands, savanna and plains. Walk up to one to pull off a seed (you carry up to 3). In the air, off a spring blade, a jump or a ledge, press Space to open the seed's parachute: you sink slowly and sail forward, steering as you turn. Press Space again to let go. Launching off spring grass and then gliding can carry you more than a hundred units.
- **Finds along the way.** Dew drops to drink, sweet crumbs, and aphids on grass stems that you can milk for honeydew (sugar) every minute and a half, like real ants do.
- **Leaf rafts.** Big leaves float at the edge of calm river water. Press E beside one to climb on and the current carries you, faster in the rapids. W paddles, S back-paddles, A/D and the mouse steer, and Space hops the leaf over trouble. Hitting a rock tears the leaf, and after 3 hits it falls apart and you swim. Hop off a riffle and press Space in the air with a dandelion seed to float the leaf over the rocks ahead. Seed clocks grow along the banks. Press E near a bank to get off; the leaf goes back to where you found it.
- **Rides.** Hitch a ride on a creature you have outplayed. Dodge a beetle's charge and it rests, tired: press E beside it to climb on its back, then steer with the mouse or A/D, hold W to charge (faster than you can sprint) and bowl over anything in the way. Make a dragonfly miss its dive and it hangs low for a moment (or lies dazed after crashing into a trunk): press E to grab on and it takes off, flying where you steer (W faster, S slower, Space to climb, Ctrl to dive). Neither likes it: your grip lasts about 10 seconds on a beetle and 12 on a dragonfly, it bucks near the end and then throws you off. Press E to jump off sooner. Your speed carries on when you come off, so leaping from a fast dragonfly with a dandelion seed makes a long glide. A creature you just rode won't let you back on for 10 seconds.
- **Momentum.** Speed you build up carries on. Land from a spring launch or a glide and you keep running fast; come out of a forward dash still at speed; run downhill to speed up (uphill and up walls bleed it away); and jump while sprinting to hop, each hop adding a little speed. In the air you keep your speed and only steer, so a sprint, a jump and a wall climb flow into each other. Let go of W and you skid to a stop.
- **Speed you can feel.** The faster you go, the wider the camera's view (about 6 degrees more when sprinting, up to 14 when flung or gliding, with a kick on a dash). The view bobs gently with your steps and dips when you land hard. Sprinting and dashing kick up dust behind you in the ground's colour (sand in the desert, snow on the tundra, soil in your tunnels), grass blades flick past the camera when you run through grassy land, thin wind streaks rush by when you fly, and a wind sound rises and brightens with your speed. Turn the bob off with `BOB` at the top of `managers/speed_feel.gd`.
- **Picking things up.** Nothing is picked up by walking over it. When a resource pile or a find is within reach, a label above it says what it is and "[E] pick up". Press E to take as much as you can carry (a soldier, who carries no food, eats sugar on the spot instead).
- **Scent sense.** Press Z to taste the air with your antennae. For 8 seconds the world dims and streaks of coloured mist rise from things within 80 units and drift toward you, flowing and fraying as they go, coloured by what they are: yellow for food, blue for water, pale teal for resources, gold for a relic, red for danger and violet for your queen. Follow a streak back to its source.
- **Weather and hawks.** Out in the open, now and then, a rain shower starts: each drop is as big as you and knocks you around, so get under a bush or underground. In daytime, a hawk's shadow may sweep across the ground toward you instead: hide in a bush or a tunnel before it reaches you, or the hawk strikes. Gliding when it arrives is the worst place to be.

### Colony
- **Digging and sculpting.** Dig to fill your soil reserve, fill ground back in with soil, smooth rough walls, and change the brush size.
- **Tunnel shapes.** Press = to change the shape you dig: round (the original), box, star or moon (a crescent). The shape is laid across the way you aim, with its top toward your back, so holding the button and walking forward digs a tunnel with that cross-section. The see-through preview shows the shape. The ground is sampled once per unit, so the points of the star and the horns of the moon come out cleanest at the bigger dig sizes (2.5 and up).
- **Resources.** Sugar, pebbles, leaf fiber, resin, spider silk, firefly glow, cave crystals, pearl shells, biome relics and seven dye pigments. Resources sit at fixed spots in the world and grow back over time.
- **Dye pigments.** Seven pigments in small, rare patches, never within 300 units of the start: elderberries (purple) in the forest, buttercup petals (yellow) on the plains, red ochre (red) in the savanna and the highlands, woad (blue) in the swamp and the forest, chalk (white) in the highlands, charcoal (black) in the tundra and henna (orange) in the desert and on the plains. The three whose home biomes are far away also grow in a nearer one, so every colour can be found within roughly 1,300 units of the start, but collecting the full palette still means visiting four biomes. Every patch has a **dye stone** beside it: a tall standing stone whose top is soaked in that pigment's colour, with runs of dye down its sides. The stones stand well above the grass, show as coloured spikes on the distant land out to the horizon, and once you have come near one it stays on your map (M) as a small stamp in its colour with a drop of dye on it. You can climb a stone to look round for the next. Soldiers cannot carry them. Press Z to smell nearby pigments in their own colour.
- **Resource models.** Every resource is a small pile built in code: sugar grains, pitted stones, torn veined leaves, a tangle of silk with dew, amber resin, quartz crystals on a rock, glowing gel droplets, and mussel and snail shells. Pebbles and leaves change with the biome (sandstone and dry tan leaves in the desert, red laterite and straw in the savanna, and so on). Piles lose their top pieces as you take from them, sit in a soft contact shadow, and throw off a small puff of bits when you pick from them.
- **Biome relics.** Each far biome has its own relic: a desert rose (desert), an amethyst geode (highlands), an ice crystal cluster (tundra), amber with a trapped insect (swamp) and a golden ammonite fossil (savanna). Each still has a coloured beam of light so you can find it from far away.
- **Colony storage, garden and lamp models.** Built the way an ant would build them, tied with twisted plant-fibre rope instead of nails and iron:
  - **Water barrel:** a coopered barrel with curved staves that bulge in the middle, fibre-rope hoops at the heads and quarters, a wooden tap and a footing of pebbles. It is open at the top, and you can see the water level rise and fall with what is stored.
  - **Wooden box:** a slatted crate with corner posts, rope-lashed corners, rope handles and its lid leaning against the back. The heap inside grows with what is stored and takes the colour of what there is most of.
  - **Glow lamp:** a lace lantern: the skeleton of a Chinese lantern husk, its skin rotted away to a net of veins, hung by fibre rope from a bent twig planted in pebbles. A bead of firefly glow sits inside and lights the net from within.
  - **Crystal lamp:** a cluster of violet quartz points growing out of a rough stone cup lashed round with fibre rope, each point glowing brightest at its tip.
  - **Shell lamp:** an open scallop propped on pebbles, ribbed and banded outside, with a glowing pearl in its hollow lighting the pink nacre of both shells. The glow in every lamp breathes slowly, each lamp a little out of step with the next.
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

- **Outposts.** Craft an outpost nest (12 fiber, 8 pebbles, 5 sugar) and place it out in the world, at least 120 units from your queen and from other outposts. You can have up to 4, and they only work while your colony has a queen. When you die you wake at whichever is closer to where you fell, the queen or an outpost. Stand beside one to rest: you heal, get your breath back and shake off poison. Press E for its small store. Each is a soil mound thatched with leaves, with a glowing bead by the door and a wine pennant, and shows on the map as a wine Fihankra token (the walled compound).
- **Moulding.** Press Shift+B to take out a ball of wet mud and sculpt whatever you have in mind, the way real ants wet soil pellets and press them into place. Mud is made from your soil and water as you use it. Seven tools (keys 1 to 7): **Add** presses pellets of mud where you aim, and holding and dragging lays a continuous bead, so a row of dabs becomes a wall, an arch or a statue; **Carve** cuts mud away, wet or dry, and gives the soil back; **Smooth** rounds off lumps and blends pellets together (right click smooths with any tool); **Pull** draws wet mud out toward you for horns, spikes, noses and handles; **Flatten** shaves mud down to a flat face like a palette knife; **Wet** soaks dried mud so it softens and can be reshaped (it uses a little water); **Dry** bakes mud hard where you touch it. Press Enter to dry everything you have moulded near you. The mouse wheel or [ ] sets the brush size. Mud stays wet, dark and glossy until you dry it, so you can take as long as you like; dried mud pales and hardens over a second or two and can only be carved until you wet it again. Sculptures are solid, so you can climb and stand on them, and they are saved with the game, wet parts included. Mud is held up by whatever it touches (the ground, a building piece, a placed item or other mud): dig away everything under a sculpture and it drops until it lands.
- **Painting.** Press Shift+P to take out your dye pots. Keys 1 to 7 put pigments in the mix (up to two). One pigment gives its own colour; two mix like paint: yellow and blue make green, red and yellow orange, red and blue purple, chalk makes any colour paler, charcoal makes it darker, and chalk with charcoal gives grey, 28 colours in all. A pot of dye costs one of each pigment in the mix and 3 water and gives 40 sprays. **Spray:** hold left click to spray the ground, tunnel walls and sculptures (the mouse wheel or [ ] sets the spray size); right click washes dye off with a little water. The ground holds one colour per unit, so sprayed patches are soft edged, while sculptures take paint four times finer. **Stencils (X):** click to stamp a crisp sign in the mix colour: arrows (up, right, down, left), Adinkra symbols (sankofa, fihankra, akoben, bese saka, aya, nyansapo, adinkrahene, mframadan, akofena) or your own words (press Enter to type them). The mouse wheel picks the stencil and [ ] sets its size; each sign uses 4 sprays and right click wipes it away. Paint and signs are saved with the game.
- **Building.** A build mode with wall pieces and pillars, a ghost preview, rotation and refunds on removal. Pillars also hold up tunnel ceilings.
- **Farming.** Plant, water and harvest crops in garden beds. Crops only grow while the bed has water. Press E at a growing bed with wood ash on you to dig it in: the crop grows 1.75 times as fast for three minutes (one dressing at a time).
- **Fire.** Tap H to light a fire with resin where you aim; hold J to douse it with water. Fire spreads across grass with the wind. Flames are drawn by a shader: a white-yellow core, orange tongues that sway, split and tear off as they rise, and dark smoke above them, lit orange near the flames. A fire catches, burns, dies down to a smoulder and leaves ash; bushes and trees burn with the same flames at their own size.
  - **Clearing ground.** Grass, flowers, ferns and bushes burn away for good, and the turf underneath turns to plain soil, so you can clear a patch for building or for your own planting. The black scorch fades back to soil over a few minutes. Burnt trees stay as charred trunks.
  - **Burning lines.** Hold H and sweep your aim along the ground to pour a line of resin (one resin per 4 units, up to 40 units); let go and the whole line catches at once. Creatures will not cross it, so it holds a raid at a breach for a while. A line burnt across grass is also a firebreak: a spreading fire stops where there is nothing left to burn.
  - **Ash.** A fire that burns itself out sometimes leaves a small heap of wood ash. Pick it up with E and use it on a garden bed.
- **Campfires.** Craft a campfire (2 resin, 6 leaf fiber): a ring of pebbles round a tent of twigs. It is lit when placed and burns for 5 minutes; press E beside it to feed it a leaf fiber for 90 seconds more (up to 10 minutes), which also relights it. The stones keep it from spreading. It lights the ground round it, no creature comes within 9 units of it while it burns, and hot air rises above it: glide over it (or over a grass fire) on a dandelion seed and you are carried up.
- **Seeds and planting.** Aim at a wildflower, fern, mushroom, clover, moss, bush or acorn and press E to pull it up and keep its seeds (spores for mushrooms, ferns and moss; an acorn grows an oak). A bush takes three bites. What you pull up stays gone. Press Shift+T to take out your seeds: 1 to 9 or the mouse wheel picks which, left click plants where you aim, right click pulls up something you planted and gives the seed back, and E at a patch of grass pulls it up for grass seed. Sown grass comes up at once and grows anywhere, even where no grass grew before. Everything else starts as a sprout and grows to full size: a flower in about a minute, a bush in a few, an oak in ten. Planted things are saved, are rebuilt with the land around them, and burn like wild ones.
- **Rockfall.** Tunnels can cave in every few minutes, with a warning first. A nearby pillar prevents the collapse.
- **Night raids.** Once you have a queen, enemies may come for her at night (never on her first night). A breach tunnel is dug toward your queen over 30 seconds, with a warning and a compass marker, then the raiders come down it. Termites come from the nearest living mound and local creatures from your queen's biome, or both together from the Stronghold tier. Raids grow with your tier, and at Dominion a Termite Champion leads termite raids. Beat every raider for a reward at the queen. Raiders retreat at dawn. The breach stays, so you can fill it, trap it or seal it.

### Enemies and progression
- **Creatures.** Spiders, beetles, centipedes, worms, aggressive fish and dragonflies, each with its own behaviour and respawn timer. Each is modelled in code on a real animal: a hairy wolf spider, a golden ground beetle, a giant redheaded centipede, a giant earthworm-like tunnel worm, the common eastern firefly, the common green darner dragonfly, lake fish (pumpkinseed, shiner, yellow perch and the toothy redfin pickerel) and soaring hawks overhead. Legs are placed by inverse kinematics and step at the speed the creature really moves. Meshes are built once per kind and shared, so spawning stays cheap.
- **Bosses.** Each boss lives in one biome and has its own moves and a boss health bar:
  - Broodmother Spider (forest)
  - Ironback Beetle (rocky highlands)
  - Elder Centipede (swamp)
- **Termite colonies.** Termite mounds with soldiers, workers and a hidden queen deep below. Killing the queen destroys the colony. The termites are modelled on mound-building termites: pale, blind workers with beaded antennae and the dark gut showing through their skin; soldiers with huge orange-brown heads and long crossing jaws; and an enormous swollen queen whose back plates are pulled apart across her pale abdomen.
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
| Mouse wheel or [ ] | Change dig size |
| = | Change tunnel shape (round, box, star, moon) |

### Combat
| Input | Action |
|---|---|
| Hold G | Acid spray |
| Middle click or \` | Lock on / off |
| I | Switch target |
| Y | Turn soil into a rock (soldier) |
| V | Throw a rock (soldier) |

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
| B | Toggle build mode |
| Shift + T | Planting: 1 to 9 or mouse wheel picks the seeds, left click plants, right click pulls up what you planted, E pulls up grass for seed |
| Shift + P | Paint: 1 to 7 add or remove a pigment in the mix, hold left click to spray, right click to wash off, X to switch to stencils (left click stamps, mouse wheel picks the stencil, Enter types words), mouse wheel or [ ] for size |
| Shift + B | Mould mud: 1 to 7 pick the tool (add, carve, smooth, pull, flatten, wet, dry), hold left click to use it, hold right click to smooth, mouse wheel or [ ] for brush size, Enter to dry everything near you |
| R | Rotate the piece (build mode or holding an item); otherwise show all resources or just the last one used |
| Left / right click | Place / remove (build mode or holding an item) |

### Information
| Input | Action |
|---|---|
| M | World map (Z to zoom) |
| Z | Scent sense: smell what is nearby (when the map is closed) |
| Tab | Colony goals |
| U | Termite tracker |
| L | Pheromone trail on / off |
| O | Wipe your trail |
| F1 | Controls |
| F5 | Save |
| Shift + F9 | Delete the save and start a new world |
| - | Cycle graphics quality |
| F3 | Performance panel |

### Testing keys
These are for development and will be removed or hidden before release.

| Input | Action |
|---|---|
| \\ (Shift + \\ to go back) | Teleport between test spots |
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
| `creatures/` | The player ant, the shared creature base, spiders, beetles, centipedes, worms, fireflies and termites |
| `woodlands.gd` | Which kind of woodland grows where in each biome, and each one's ground, light and undergrowth |
| `woodland_landmarks.gd` | The forest woodlands' landmarks: boulder rings, fairy rings, fallen logs and giant cones |
| `more_trees.gd` | The woodland trees: birch, maple, redwood, cypress, mangrove, baobab, marula, Joshua tree, palm, larch, bristlecone, snow fir, dwarf birch, cherry, hawthorn and poplar |
| `world_content/resource_model.gd` | The resource and relic models, biome variants and contact shadows used by `pickup.gd` |
| `world_content/furniture_model.gd` | The water barrel, wooden box and garden bed models, and the wood shader |
| `world_content/lamp_model.gd` | The glow, crystal and shell lamp models and their glowing materials |
| `creatures/models/` | The creature bodies built in code, and the shared toolkit (`bug_parts.gd`): materials, lofted shapes, IK legs, gaits and the mesh cache |
| `managers/` | Game systems: abilities, atmosphere, building, digging, population, progression, raids, save/load, world streaming and the object registry |
| `terrain/` | Chunk storage, terrain generation, Surface Nets meshing, far terrain and the world map (`map_icons.gd` draws the Adinkra map tokens) |
| `terrain/streams.gd` | The three long rivers: their looping paths from and back to the edge river, riffles, low grassy banks and the current |
| `world_content/river_water.gd` | The rivers' flowing water, drawn straight from their paths |
| `world_content/river_life.gd` | River rocks with white water, gravel bars, leaf rafts (`leaf_raft.gd`) and bank seed clocks |
| `managers/rafting.gd` | Riding a leaf raft and the river current |
| `managers/outposts.gd` | Outpost nests: placing rules, respawning at the nearest one, resting, and their model |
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
- **Streaming.** Terrain is generated in columns around the ant within a per-frame time budget. Only nearby ground has collision, deep ground is only generated close to you, and creatures only think when they are near.
- **Water builds.** A lake or river piece works out its water a slice at a time, and all water builds share about 1.5 ms of each frame (`BUILD_SLICE_MS` in `world_content/water.gd`), so walking up to a big lake no longer hitches. Water fills in over a few frames instead of all at once.
- **Resource piles.** Pile pieces cast no shadow of their own (the soft patch under the pile does that) and are not drawn past 90 units (`PILE_SEE` in `world_content/pickup.gd`). Relics are left alone so their beam stays visible from far off. This cut the objects drawn in a loaded world by about a quarter and shadow casters by almost two thirds.
- **Sculptures.** Moulded mud lives in its own grid, four times finer than the ground (a sample every 0.25 units), cut into 4-unit chunks so it can hold real detail. Each chunk is meshed with Surface Nets on a worker thread and given a collision shape. Each sample stores whether it is wet (or when it was dried, so the shader can fade it pale). When ground is dug away near a sculpture, the game waits for the digging to pause, finds each separate piece of mud with a flood fill, and drops any piece that no longer touches the ground, a building piece or other mud.
- **Paint.** Each ground chunk can carry a paint layer, one colour number per density sample (0 means none). The surface mesher averages the colours of the painted corners around each vertex into a per-vertex custom channel, and the terrain shader mixes that dye in with a little grain so it looks soaked in rather than flat. Sculpture samples carry the same colour number and become vertex colours. Colour numbers 1 to 7 are the pure pigments and 8 to 28 the pairs; each pigment is a point in red, yellow, blue paint space, two pigments mix by taking the stronger of each, and the result is turned into screen colour, which is why yellow and blue give a real green rather than grey. Signs are Godot decals whose pictures are drawn once into a small viewport and then kept as plain textures.
- **Ground cover.** The wild grass, flowers, bushes and trees come from the seed and are rebuilt the same every visit, so changes to them are kept separately: a list of cleared square units (no wild grass or flowers grow there), squares where you sowed grass, single plants you pulled up, and bushes and trees by where they stand (burnt or gone). Rebuilt scenery checks these lists. Burnt turf is turned to soil in the terrain itself, so it is saved with your other changes to the ground.
- **Flames.** Each fire is a few upright cards that turn to face the camera. A shader runs two layers of noise on each, pushed upward and twisting each other, and shapes them into a tapering flame whose heat sets the colour; the cards add their light to the scene so they glow in the bloom, and fade where they meet the ground. Smoke uses the same trick with slower, wider noise.
- **Climbing.** The ant casts rays to find the surface it should stick to, then rotates its "up" direction toward that surface's normal.
- **Saving.** The world comes from a seed, so the save only stores what changed: dug chunks, placed items, colony storage, destroyed termite colonies, the time of day and your ant. A changed chunk is stored as the change itself (how far each sample moved from the ground the code makes there), not the whole chunk, so when an update reshapes the land your tunnels and fills follow the new ground. Saves from before this stored whole chunks shaped by older ground code, which left sunken or raised squares with cliff edges and plants floating over them. They are repaired once when loaded: each old column is slid up or down to meet today's surface, judged from spots that still have their natural top (grass, meadow, sand, snow, mud) so dug pits are not mistaken for the shift, and items standing there move with it.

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
