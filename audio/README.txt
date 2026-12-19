Sound recordings for the game go in this folder.

wind.ogg (or wind.wav)      A wind loop. Plays only while you sprint.
bush_1.ogg ... bush_8.ogg   Short leaf rustles (0.39 to 0.54 seconds each). One plays every so
                            often while you move through a bush, picked at random.
step_1.wav ... step_8.wav   The ant's footsteps: each one stride (a soft leaf brush).
                            One plays per stride while the ant walks on anything.

Use recordings you are allowed to put in a game (CC0 is simplest: no credit needed).
Loudness: WIND_DB in managers/speed_feel.gd, VOLUME_DB in managers/bush_rustle.gd and
managers/ant_steps.gd.

Credits (all CC0, public domain; credit not required):
  wind.ogg            "wind whoosh loop" by SketchMan3, opengameart.org/content/wind-whoosh-loop
  bush_1..bush_8.ogg  "Bushes Rustling.WAV" by G.Lamont, https://freesound.org/people/G.Lamont/sounds/117884/
                      CC0, high-quality Ogg preview, filtered, trimmed, levelled and faded
  step_1..step_8.wav  Soft, high-filtered excerpts of the CC0 G.Lamont recording above,
                      shaped into three overlapping brushes per stride.
