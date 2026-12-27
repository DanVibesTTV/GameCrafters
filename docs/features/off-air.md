# OFF AIR

The first Beat 'em up teaser. An ordinary Arcade design (`teasers/off_air/off-air.gwgame`) with 21 levels in six worlds. The first version (worlds 1, 2, 3 and 6) was made by Codex; the two worlds in between and the quests came afterwards.

This page gives the story away.

## Worlds

| World | Levels | Behind a locked door |
| --- | --- | --- |
| 1 Neon Row | Neon Row, The Night Market, Foreclosure | 1-4 Dial Repairs |
| 2 Breaker Quay | Breaker Quay, Dry Dock, The Tugboat | 2-4 Yard 9 |
| 3 Voice Vaults | Cold Storage, The Copy Room, Glass Choir | 3-4 Lost Voices |
| 4 The Underline | Ghost Platform, The Undertow, Last Stop | |
| 5 The Heatworks | Valve Row, The Crucible, Boiler Zero | |
| 6 The Spire | Mast Garden, The Switchboard, Dawn Auction | |

## Quests

The doors are there from the first visit, and say what they need.

- **Train fuse:** the train in 4-1 has none. The announcer there gives Kit a shop key, and the way out leads up to 1-1. Dial's shop is the door under the FM sign. Its fuse starts the train.
- **Fuel cell:** the lift in 5-1 needs one. Wren gives Kit a dock pass, and the way out leads to 2-1. The cell is in Yard 9.
- **Mum's tape (optional):** a badge in a crate in 4-2 opens Lost Voices in 3-1. The tape adds a life, points and a scene to the ending.

A player who walks past a door on the way back finds stairs down, in that level and the next one. The variables `under`, `works` and `train` say that Kit has been to 4-1, 5-1 and 4-2; levels use them to skip their opening and send different guards.

## Changing it

The game is made by scripts in `teasers/off_air/source` (Node, no packages): `pixels.cjs` draws, `cast.cjs`, `city.cjs`, `under.cjs` and `gear.cjs` are the art, `audio.cjs` the sounds and the arrangement of Megacity Theme, `build.cjs` the first version's levels and `quests.cjs` everything after it.

```
node teasers/off_air/source/build.cjs /tmp/off-air.json
godot --headless --path . --script res://tools/build_off_air.gd -- /tmp/off-air.json
godot --headless --path . --script res://tools/off_air_walk.gd -- full
```

The last line plays the whole game with a simple fighter. `fast` skips what can be skipped, and `miss` walks past the quest doors first. Building overwrites changes made in the editor.
