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
  - Wine, with a small Sankofa heart seal, for the colony's own places: Spawn Point (Sankofa, go back and fetch it), your queen (Adinkrahene, chief of the symbols) and you (Dwennimmen, ram's horns as antennae pointing the way you face).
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
- **Survival bars.** Health, acid, soil and water. Health regenerates slowly while your colony has a queen; eating sugar heals further. Sprint energy has no bar: like Minecraft, you can tell it has run out when your sprint stops, and it refills while you walk.
- **Classes.** Change class at your queen.
  - **Worker:** fastest, carries the most, normal acid spray.
  - **Soldier:** tougher (160 health), long and powerful acid spray, stronger dash, carries only soil and water, and can turn soil into throwable rocks.
- **Combat.** Acid spray, dash attacks and dodges, thrown rocks (soldiers), and a lock-on camera that follows your target and moves to the next enemy when it dies.
- **Hiding.** Bushes hide you from creatures.
- **Pheromone highways.** Leave a scent trail to find your way home. Like real ants, you move faster along a trail: up to 23% on a fresh one. Every time you walk along or near a stretch with your trail on, that same line gets stronger (no second line is laid beside it), glows brighter and wider, lasts longer and speeds you up more, up to 47% on a full highway. Trails nobody walks fade away. Trails are saved with the game.
- **Spring grass.** In grassy biomes, some tall grass blades are bent right over by a big dew drop at their tip. Step onto the drop and press Space to knock it off: the blade snaps upright and flings you high (about 11 units up) and far (about 40 units) through the air, further if you were sprinting. You can steer a little in flight, and you get a sip of water. A new drop slowly bends the blade back down.
- **Seed gliding.** Tall dandelion seed clocks grow in the forest, highlands, savanna and plains. Walk up to one to pull off a seed (you carry up to 3). In the air, off a spring blade, a jump or a ledge, press Space to open the seed's parachute: you sink slowly and sail forward, steering as you turn. Press Space again to let go. Launching off spring grass and then gliding can carry you more than a hundred units.
- **Finds along the way.** Dew drops to drink, sweet crumbs, and aphids on grass stems that you can milk for honeydew (sugar) every minute and a half, like real ants do.
- **Leaf rafts.** Big leaves float at the edge of calm river water. Press E beside one to climb on and the current carries you, faster in the rapids. W paddles, S back-paddles, A/D and the mouse steer, and Space hops the leaf over trouble. Hitting a rock tears the leaf, and after 3 hits it falls apart and you swim. Hop off a riffle and press Space in the air with a dandelion seed to float the leaf over the rocks ahead. Seed clocks grow along the banks. Press E near a bank to get off; the leaf goes back to where you found it.
- **Rides.** Hitch a ride on a creature you have outplayed. Dodge a beetle's charge and it rests, tired: press E beside it to climb on its back, then steer with the mouse or A/D, hold W to charge (faster than you can sprint) and bowl over anything in the way. Make a dragonfly miss its dive and it hangs low for a moment (or lies dazed after crashing into a trunk): press E to grab on and it takes off, flying where you steer (W faster, S slower, Space to climb, Ctrl to dive). Neither likes it: your grip lasts about 10 seconds on a beetle and 12 on a dragonfly, it bucks near the end and then throws you off. Press E to jump off sooner. Your speed carries on when you come off, so leaping from a fast dragonfly with a dandelion seed makes a long glide. A creature you just rode won't let you back on for 10 seconds.
- **Momentum.** Speed you build up carries on. Land from a spring launch or a glide and you keep running fast; come out of a forward dash still at speed; run downhill to speed up (uphill and up walls bleed it away); and jump while sprinting to hop, each hop adding a little speed. In the air you keep your speed and only steer, so a sprint, a jump and a wall climb flow into each other. Let go of W and you skid to a stop.
- **Speed you can feel.** The faster you go, the wider the camera's view (about 6 degrees more when sprinting, up to 14 when flung or gliding, with a kick on a dash). The view bobs gently with your steps and dips when you land hard. Sprinting and dashing kick up dust behind you in the ground's colour (sand in the desert, snow on the tundra, soil in your tunnels), grass blades flick past the camera when you run through grassy land, thin wind streaks rush by when you fly, and a wind sound rises and brightens with your speed. Turn the bob off with `BOB` at the top of `managers/speed_feel.gd`.
- **Picking things up.** Nothing is picked up by walking over it. When a resource pile or a find is within reach, a label above it says what it is and "[E] pick up". Press E to take as much as you can carry (a soldier, who carries no food, eats sugar on the spot instead).
- **Scent sense.** Press Z to taste the air with your antennae. For 8 seconds the world dims and wisps of scent drift toward you from things within 80 units, coloured by what they are: yellow for food, blue for water, green for resources, gold for a relic, red for danger and violet for your queen. Follow a wisp back to its source.
- **Weather and hawks.** Out in the open, now and then, a rain shower starts: each drop is as big as you and knocks you around, so get under a bush or underground. In daytime, a hawk's shadow may sweep across the ground toward you instead: hide in a bush or a tunnel before it reaches you, or the hawk strikes. Gliding when it arrives is the worst place to be.

### Colony
- **Digging and sculpting.** Dig to fill your soil reserve, fill ground back in with soil, smooth rough walls, and change the brush size.
- **Resources.** Sugar, pebbles, leaf fiber, resin, spider silk, firefly glow, cave crystals, pearl shells and biome relics. Resources sit at fixed spots in the world and grow back over time.
- **Resource models.** Every resource is a small pile built in code: sugar grains, pitted stones, torn veined leaves, a tangle of silk with dew, amber resin, quartz crystals on a rock, glowing gel droplets, and mussel and snail shells. Pebbles and leaves change with the biome (sandstone and dry tan leaves in the desert, red laterite and straw in the savanna, and so on). Piles lose their top pieces as you take from them, sit in a soft contact shadow, and throw off a small puff of bits when you pick from them.
- **Biome relics.** Each far biome has its own relic: a desert rose (desert), an amethyst geode (highlands), an ice crystal cluster (tundra), amber with a trapped insect (swamp) and a golden ammonite fossil (savanna). Each still has a coloured beam of light so you can find it from far away.
- **Colony storage and garden models.** Built the way an ant would build them, tied with twisted plant-fibre rope instead of nails and iron:
  - **Water barrel:** a coopered barrel with curved staves that bulge in the middle, fibre-rope hoops at the heads and quarters, a wooden tap and a footing of pebbles. It is open at the top, and you can see the water level rise and fall with what is stored.
  - **Wooden box:** a slatted crate with corner posts, rope-lashed corners, rope handles and its lid leaning against the back. The heap inside grows with what is stored and takes the colour of what there is most of.
  - **Garden bed:** a log raised bed, its logs notched over each other at the corners like a log cabin, with bark and growth rings on the cut ends, filled with a mound of tilled soil that darkens when watered, with pebbles along the edges.
- **Resource panel.** The panel at the top right shows only the resource you used last (what you carry and what is stored). Press R, or click "All resources" when the mouse is free, to unfold the full list, and again to fold it.
- **Crafting.** A crafting menu lists every recipe and shows what you can afford. Crafted items go into a hotbar.

  | Item | Cost | Use |
  |---|---|---|
  | Queen | 30 sugar, 20 fiber, 10 pebbles | Your colony's heart and respawn point |
  | Wooden box | 20 fiber | Colony storage for resources and soil |
  | Water barrel | 15 fiber, 5 pebbles | Colony water storage |
  | Garden bed | 12 fiber, 4 pebbles | Grows food mushrooms, fiber moss and crystal bloom |
  | Glow lamp / crystal lamp / shell lamp | Glow, crystals or shells | Light for tunnels and chambers |
  | Silk, resin, pit, acid and collapse traps | Various | Colony defence |
  | Shell plate | 6 shells | Wearable armour, up to 3 plates |

- **Building.** A build mode with wall pieces and pillars, a ghost preview, rotation and refunds on removal. Pillars also hold up tunnel ceilings.
- **Farming.** Plant, water and harvest crops in garden beds. Crops only grow while the bed has water.
- **Fire.** Start fires to clear plants and douse them with water. Fire spreads with the wind.
- **Rockfall.** Tunnels can cave in every few minutes, with a warning first. A nearby pillar prevents the collapse.
- **Night raids.** Once you have a queen, enemies may come for her at night (never on her first night). A breach tunnel is dug toward your queen over 30 seconds, with a warning and a compass marker, then the raiders come down it. Termites come from the nearest living mound and local creatures from your queen's biome, or both together from the Stronghold tier. Raids grow with your tier, and at Dominion a Termite Champion leads termite raids. Beat every raider for a reward at the queen. Raiders retreat at dawn. The breach stays, so you can fill it, trap it or seal it.

### Enemies and progression
- **Creatures.** Spiders, beetles, centipedes, worms, aggressive fish and dragonflies, each with its own behaviour and respawn timer. Each is modelled in code on a real animal: a hairy wolf spider, a golden ground beetle, a giant redheaded centipede, a giant earthworm-like tunnel worm, the common eastern firefly, the common green darner dragonfly, lake fish (pumpkinseed, shiner, yellow perch and the toothy redfin pickerel) and soaring hawks overhead. Legs are placed by inverse kinematics and step at the speed the creature really moves. Meshes are built once per kind and shared, so spawning stays cheap.
- **Bosses.** Each boss lives in one biome and has its own moves and a boss health bar:
  - Broodmother Spider (forest)
  - Ironback Beetle (rocky highlands)
  - Elder Centipede (swamp)
- **Termite colonies.** Termite mounds with soldiers, workers and a hidden queen deep below. Killing the queen destroys the colony. The termites are modelled on mound-building termites: pale, blind workers with beaded antennae and the dark gut showing through their skin; soldiers with huge orange-brown heads and long crossing jaws; and an enormous swollen queen whose back plates are pulled apart across her pale abdomen.
- **Colony tiers.** Four tiers (Founding, Settlement, Stronghold, Dominion), each with goals that unlock new recipes. The campaign ends when you collect three biome relics and destroy the Great Mound and its queen.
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
| E | Get on or off a leaf raft, a tired beetle or a dazed dragonfly; pick up the marked resource or find; otherwise open a box or barrel, tend a garden bed, or change class at your queen |
| , | Choose which seed to plant |
| Hold F | Drink water |
| T | Eat sugar |
| Q | Feed the queen |
| H | Light a fire |
| Hold J | Douse a fire |
| C | Crafting menu |
| 1 to 9 | Hold a hotbar item (or pick a piece in build mode) |
| B | Toggle build mode |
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
| `creatures/models/` | The creature bodies built in code, and the shared toolkit (`bug_parts.gd`): materials, lofted shapes, IK legs, gaits and the mesh cache |
| `managers/` | Game systems: abilities, atmosphere, building, digging, population, progression, raids, save/load, world streaming and the object registry |
| `terrain/` | Chunk storage, terrain generation, Surface Nets meshing, far terrain and the world map (`map_icons.gd` draws the Adinkra map tokens) |
| `terrain/streams.gd` | The three long rivers: their looping paths from and back to the edge river, riffles, low grassy banks and the current |
| `world_content/river_water.gd` | The rivers' flowing water, drawn straight from their paths |
| `world_content/river_life.gd` | River rocks with white water, gravel bars, leaf rafts (`leaf_raft.gd`) and bank seed clocks |
| `managers/rafting.gd` | Riding a leaf raft and the river current |
| `managers/creature_rides.gd` | Riding a tired beetle or a dazed dragonfly: steering, grip, bucking and ramming |
| `managers/speed_feel.gd` | Making speed feel fast: wider view, footstep bob, dust, grass flicks, wind streaks and wind sound |
| `world_content/` | Trees and flora placement, pickups, placeables, fire, pheromones and water |
| `ui/` | HUD, compass, crafting menu and storage menu |
| Root `.gd` files | Scenery makers (trees, rocks, cacti, grass, cabin, corn field), lake and sky life, effects, graphics settings, disasters, farming, targeting and debug tools |

## How it works

- **Chunks.** The world is stored sparsely as 16x16x16 chunks of density and material samples. Only chunks that exist use memory.
- **Density field.** Each sample stores how solid it is (positive is solid, negative is air). The surface is wherever the value crosses zero.
- **Meshing.** Each chunk is meshed with Surface Nets. Chunks read one sample past their edges, so neighbouring meshes match without cracks.
- **Editing.** Digging subtracts a capsule from the density field, and only the chunks that changed are re-meshed.
- **Streaming.** Terrain is generated in columns around the ant within a per-frame time budget. Only nearby ground has collision, deep ground is only generated close to you, and creatures only think when they are near.
- **Climbing.** The ant casts rays to find the surface it should stick to, then rotates its "up" direction toward that surface's normal.
- **Saving.** The world comes from a seed, so the save only stores what changed: dug chunks, placed items, colony storage, destroyed termite colonies, the time of day and your ant.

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
