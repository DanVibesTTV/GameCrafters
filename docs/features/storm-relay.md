# Storm Relay, the pinball teaser

## Brief

A pinball table for itch.io that makes people curious about GameCrafters: Pinball. It is modelled on popular real machines and built only with what the editor offers. [Issue 33](https://github.com/DanVibesTTV/GameCrafters/issues/33) has the history: Codex began it, Claude finished it.

## Where the ideas come from

Medieval Madness and Attack from Mars are among the highest rated machines. Both have a fan layout that two flippers can reach, a big thing in the middle that has to be opened first (a drawbridge, a bank of targets), ramps that build up to multiball, and a long goal behind it all. Storm Relay uses that structure. Its theme, art, names and music are its own.

## Rules

| Shot | Outside multiball | In storm multiball |
| --- | --- | --- |
| Three orange breakers | 10,000, reactor open for 25 s | the same |
| Reactor while open | 50,000 and one tower | 100,000 and one tower |
| Purple ramps | 5,000 and one bolt | 25,000, no bolt |
| Top lanes, all three | 5,000, score multiplier +1, one bolt | 5,000, multiplier +1 |
| Both green contacts | 5,000 and 6 s of ball save | the same |
| Middle top lane within 4 s of the launch | 10,000 skill shot | none |

- Three bolts start the storm: two more balls and 6 s of ball save. It ends when one ball is left.
- Three towers restore the grid: 150,000, and an extra ball the first time in a game.
- Bolts and towers stay for the next ball. The multiplier and an open reactor don't.
- The breakers close 3 s after the reactor caught the ball, so it can't hit them from behind on its way out.
- All scores are multiplied by the multiplier.

No new rule blocks were needed. The table format is still 6.

## Music and sound

"Storm Front" keeps Neon Run's tempo and drums. The rules pick the section, always at the next bar: `standby`, `charge` (two bolts), `core` (reactor open), `storm` (multiball), `restored` (all towers). `blackout` cuts in when the last ball is lost.

## Files

- `teasers/storm_relay/storm_relay.gwgame`: the table. Import it in Pinball Studio to change it. `storm_relay.gwsong` is its song.
- `storm_relay_design.gd`, `_song.gd`, `_sprites.gd`: write both files with `tools/build_teasers.gd -- storm_relay`.
- `app/teaser/teaser_player.gd`: the player around it, shared with the arcade teasers.
- Preset "Web (Storm Relay teaser)", feature tag `teaser_storm_relay`. The build keeps its best score in its own browser database, `gamecrafters-storm-relay`.

## Checks

`tests/test_storm_relay.gd` covers the format, the rules above, the music sections and the player. BALANCE_LINE
