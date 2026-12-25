# Midnight Circuit, the second pinball teaser

A larger table than Storm Relay, in the vein of Space Cadet: long games, a chain of jobs and a second level. Daniel built it in Pinball Studio, so there is no authoring script: the `.gwgame` is the source.

## Rules

| Job | Goal | Music section |
| --- | --- | --- |
| 1 Boot | 12 bumper hits | Street |
| 2 Fare Dodge | 10 half-turns of a turnstile | Street |
| 3 Skyrun | either ramp | Pursuit |
| 4 Wiretap | 6 rollovers | Pursuit |
| 5 Breach | the ICE wall, then the vault | Breach |
| 6 Pulse | catch the ball with the magnet | Pulse |
| 7 Broadcast | multiball, three ramp or vault shots in 45 s | Broadcast |

- Winning the finale plays On Air, which leads on to Street by itself. The rooftop plays Rooftop, except in the finale. Signal Lost cuts in when the last ball is lost.
- The vault pays and counts only while all three ICE targets are down.
- Three keys clear the current job, except the finale.
- The score multiplier stops at 10. Rules can't read it, so the variable `Mult` follows it. Change both together.
- The ball weighs 120% and the table has 100% friction, so shots slow down on the way. Players found the ball without them too quick.
- The Night Bus throws at 217 degrees with a kick of 90%. That depends on the friction: on a smooth table 205 degrees and 80% are right, otherwise the ball falls straight back in. Check it again when the friction changes.

## Files

- `teasers/midnight_circuit/midnight_circuit.gwgame`: the table. Import it in Pinball Studio to change it. `midnight_circuit.gwsong` is its song; keep both the same.
- `midnight_circuit.tscn`: the player's texts, and `tilted`, which shows the table in 3D. Players can switch to the flat view with the button in the corner or V.
- Preset "Web (Midnight Circuit teaser)", feature tag `teaser_midnight_circuit`. The build keeps its best score in its own browser database, `gamecrafters-midnight-circuit`. Never rename it once players have scores.

## Checks

`tests/test_midnight_circuit.gd` covers the format, the jobs, the vault, the multiplier, the music and the player.
