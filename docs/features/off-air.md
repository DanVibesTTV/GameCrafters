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

- **Train fuse:** the train in 4-1 has none. Odile, the announcer, gives Kit a shop key, and the way out leads up to 1-1. Dial's shop is the door under the FM sign. The Mutes go after Dial, so Kit has to protect him. Then he swaps the key for the fuse and adds a life. If he is beaten, the fuse is still there, but no life. The train starts when Kit uses the fuse on it or brings it to Odile.
- **Fuel cell:** the lift in 5-1 needs one. Wren gives Kit a dock pass, and the way out leads to 2-1. The cell is in Yard 9. It works on the lift, or Wren takes it.
- **Mum's tape (optional):** a badge in a crate in 4-2 opens Lost Voices in 3-1. The tape adds a life, points and a scene to the ending.

Whoever runs past Odile or Wren finds their key at the start of the level it is for. A player who walks past a door on the way back finds stairs down, in that level and the next one. The variables `under`, `works` and `train` say that Kit has been to 4-1, 5-1 and 4-2; levels use them to skip their opening and send different guards.

## Level codes

A board on the wall where each level starts shows its code: six characters that hold the level, the quests, the tapes and the bag. The title screen takes one under "Enter level code", also from another computer. "Continue" uses the last one, which the browser keeps until the game is won. The code is on the pause screen, too. The code screen offers all letters and digits, although codes leave out those that are easily mixed up; B, S and Z count as 8, 5 and 2. Starting from a code gives four new lives, and the score begins at 0.

- `level_code.gd` turns the player's state into a code and back. It knows this game's items and variables: a new level, quest or item needs a place in it, and that changes all codes. The room for more is small, because six characters only hold so much.
- `code_board.gd` writes the code on the six empty boards that `gear.cjs` draws. The editor shows them empty.
- `ShooterRuntime.level_opening` and `ShooterRuntime.start_with` are what a host needs for this. Games made in the editor do not have codes yet.

## Changing it

The game is made by scripts in `teasers/off_air/source` (Node, no packages): `pixels.cjs` draws, `cast.cjs`, `city.cjs`, `under.cjs` and `gear.cjs` are the art, `audio.cjs` the sounds and the arrangement of Megacity Theme, `build.cjs` the first version's levels and `quests.cjs` everything after it.

```
node teasers/off_air/source/build.cjs /tmp/off-air.json
godot --headless --path . --script res://tools/build_off_air.gd -- /tmp/off-air.json
godot --headless --path . --script res://tools/off_air_walk.gd -- full
```

The last line plays the whole game with a simple fighter. `fast` skips what can be skipped, and `miss` walks past the quest doors first. `codes` starts every level anew from its code. Building overwrites changes made in the editor.
