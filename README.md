# GameCrafters

GameCrafters is a business sim about rebuilding your late uncle's arcade and board game café. Every cabinet in the café is playable, and players can build their own games with the built-in Game Editor.

This repository starts with the first roadmap step, **GameCrafters: Arcade**. It is a browser-first arcade editor built on the shared creation framework that pinball, board games and the café simulator will use later.

## What's in the prototype

- **Shared creation framework** (`framework/`)
  - `lifecycle/game_lifecycle.gd` holds the common game lifecycle: Unloaded, Loading, Initializing, Ready, Running, Paused, Finished, Unloading. Illegal transitions are refused.
  - `runtime/` holds the runtime interface (`GameRuntime`), play sessions (`GameSession`) and authoritative simulation events (`GameEvent`).
  - `format/format_migrator.gd` reads versioned designs and upgrades older ones step by step. Designs from a newer version are refused with a clear message.
  - `package/game_package.gd` writes and reads the `.gwgame` package, a zip archive holding `manifest.json` and `definition.json`.
  - `logic/` holds the visual-block pipeline. Each studio's blocks live in a `BlockLibrary`. The `BlockCompiler` validates rule graphs, gives readable errors and compiles them to a small instruction format (IR). The `BlockInterpreter` runs that IR with a step limit, and it can only call actions on the host's allowlist. User GDScript never runs.
  - `input/` holds the shared arcade controls: keyboard (arrows/WASD, Space, Esc) and gamepad.
- **Arcade studio** (scrolling shooters, Wave Survival, beat 'em ups) (`studios/arcade/`)
  - `arcade_format.gd` is the versioned definition of every arcade game, currently at format 17, with migrations from every older version.
  - `blocks/shooter_blocks.gd` holds the enemy catalog and the shooter's events, conditions and actions.
  - `runtime/` holds the fixed-timestep simulation (`ShooterSim`, pure logic), the presentation layer (`ShooterView`, which only reacts to events) and `ShooterRuntime`. The runtime renders into its own 240×320 SubViewport, so it can sit on a cabinet screen later.
  - `editor/` holds the editor. You place the player ship and enemies on a scrolling level map, select several enemies at once (shift-click or a box) and group them into waves, build scoring and game rules from blocks, and playtest right away. Rules can have several actions, and conditions combine with "+ And", "+ Or" and "Not" (nested), next to the variable blocks; every rule the blocks allow is editable. The arrows on a rule move it up or down the list. Rules with the same event run from top to bottom; the order of rules with different events changes nothing. Wave blocks include "Wave destroyed", "Wave escapes", "Wave is", "Add to score multiplier" and "Reset score multiplier". The playtest panel shows a live log of events and fired rules. Designs can be saved, opened, exported and imported.

- **Shared audio service** (`framework/audio/`)
  - `song_format.gd` is the versioned song asset (format 2): instruments, patterns of cells (each with its own length) and named sections such as intro, loop and boss. Each section plays its patterns in order and then goes on to its "next" section, loops, or stops.
  - `tracker_synth.gd` is the tracker synth and sequencer, built from the optimized synth in `experiments/tracker_bench`. Timing is sample-accurate (no Timer node). Sounds are generated in code: pulse/square (50%, 25%, 12.5%), triangle, saw, sine, noise, and kick, snare and hi-hat drums. Effects: arpeggio (0xy), slide up and down (1xx, 2xx), vibrato (4xy) and volume (Cxx).
  - `live_tracker_player.gd` synthesizes live for the editor. On the web it uses stream playback and a short pre-roll, as the web test showed.
  - `song_renderer.gd` and `music_player.gd` are for games. A game's song is rendered once at load, one looping AudioStreamWAV per section, and rule events switch sections, right away or at the next beat, bar or end of the pattern.
  - `builtin_songs.gd` holds the pre-made soundtracks: "Neon Run" (intro, loop, boss, victory), "Pixel Café" (intro, loop) and three full tracks by DanVibes in `songs/`: "Under Construction" (five minutes, twelve sections), "Megacity Theme" and "Megacity Theme (fast edit)". `song_library.gd` lists them together with the songs saved in TrackerStudio.
- **TrackerStudio** (`studios/tracker/`): a tracker-style editor with 4 channels. Type notes with the computer keyboard, pick instruments, arrange patterns into sections, and hear every edit live. It has undo, per-channel mute, save, open, export and import (`.gwsong` files). **Import MIDI…** puts one track of a `.mid` file (format 0 or 1) into a channel you pick, starting at a pattern you pick: notes snap to the nearest row, chords keep their highest or lowest note, note-offs go where notes end, General MIDI drums (channel 10) go to the song's kick, snare and hi-hat, and velocity can become volume effects. Patterns are added when the track is longer than the song; Ctrl+Z undoes the import. **Length** switches a pattern between 2 and 4 bars, and both can be mixed in one song. A shortened pattern keeps its notes: the second half moves to a new pattern that plays right after it. Saved songs show up in the Arcade editor's Music panel.
- **Music in arcade games**: the Music panel picks one song per game (or per level) and the section it starts with. The song is copied into the `.gwgame` package (`assets/songs/<id>.json`), so exported games bring their music along. The blocks "Play music section" (for example "boss"), "Stop the music" and "Set music speed (%)" control it from rules. "Play music section" switches right away, at the next beat, at the next bar or at the pattern's end (format 12), so the music keeps its rhythm. New designs start with "Neon Run", switch to "boss" after the first wave and play "victory" at the end.

- **Sound effects** (format 11): TrackerStudio has a second page, **Sounds**, for short effects and loops. Start from one of 49 pre-made sounds (shots, lasers, gunfire, hits, punches, explosions, pickups, wind, engines), move the sliders and hear every change. Sounds can be saved, exported as `.gwsound` or `.wav`, and imported. In the Arcade editor, the Sounds panel gives game moments (each weapon, enemy shots, hits, explosions, power-ups and so on) a sound. Loops for the background, the moving ship and each enemy type are optional and off in new designs. The blocks "Play sound", "Set background sound" and "Stop the background sound" cover everything else. Older designs stay silent until sounds are added ("Starter set").
  - `sound_format.gd` is the versioned sound asset (format 2), a handful of numbers. `sound_renderer.gd` turns it into audio, `sound_player.gd` plays a game's sounds over its music, and `builtin_sounds.gd` and `sound_library.gd` hold the pre-made and saved ones.
- **Recordings as sounds** (sound format 2): "Import audio" on the Sounds page opens a WAV, MP3 or OGG file, for example a real punch, a voice or an alert. Trim it on the waveform (up to 10 seconds) and set its volume, pitch, fades and variation. After that it works like any other sound, in the Sounds panel and in "Play sound". Recordings are saved inside the game file, about 18 KB a second, and one game holds up to 5 minutes of them. `sound_clip.gd` opens, trims and plays them.

- **Shared sprites** (`framework/sprites/`): `sprite_format.gd` is the versioned sprite asset (format 2): 1 to 4 frames of up to 64 × 64 pixels, optional states with frames of their own, with a name, tags and a version number that goes up with every save. `sprite_library.gd` holds the player's saved sprites, `sprite_palettes.gd` the 16-color palettes, and `sprite_set.gd` draws a game's sprites.
- **PixelStudio** (`studios/pixel/`): draw sprites pixel by pixel with a pencil, eraser, fill and color picker. Pick any color from the wheel, or switch on a 16-color palette, and the wheel picks the closest palette color. A frame strip holds up to 4 frames with a live preview. It also has mirror drawing, a faint previous frame, undo, save, open, copy, export and import (`.gwsprite` files).
- **Reference images**: "Reference image…" in PixelStudio lays a PNG or JPEG under the drawing, to trace buildings, items or fighters. In **Adjust** it is on top and can be moved and scaled, with or without its proportions. In **Draw** it is locked behind the pixels (or in front with "Stay in front"). It has an opacity slider, stays put across frames and layers, and the color picker can take colors from it. It is never part of the sprite, the save or the exported game.
- **Piano roll**: the tabs **Tracker** and **Piano roll** above a TrackerStudio pattern show the same song in two ways. Both edit the same cells, so nothing is converted and both sound the same. Draw notes with the mouse, drag them to move them, drag their right end for the length, and right click to delete. Select several notes to move, transpose, copy or paste them together. Every channel has its own colour. A strip below the notes holds the effects, with sliders for their numbers.
- **Help windows**: "Help" in TrackerStudio explains how to read a pattern and what each effect does with its numbers. Sliders change the numbers, a curve shows the pitch or volume tick by tick, and "Hear it" plays the result at the open song's tempo. With the cursor on an effect, Help opens at that effect with its values. The Sounds page has its own help, and "?" in PixelStudio shows which way to draw sprites for each kind of game.
- **Stages** (Beat 'em up): PixelStudio also draws the look of a stage segment, 240 pixels high and up to 320 wide, in up to four layers: background, wall, street and foreground. Press New to start from a built-in look or an empty stage. It repeats sideways in the game, and "Repeat sideways" shows how its edges meet. Pick it as the look of a segment in the Arcade editor. The foreground fades where a fighter stands behind it.
- **Decorations** (Beat 'em up): a small sprite can be added under "My sprites" as a decoration and placed anywhere on the stage, behind the fighters, on the street or in front of them, and mirrored. Sprites with several frames are animated. Nobody bumps into decorations.
- **Sprite states** (optional): a sprite can have extra frames for moving forward, back, left and right, and for turning. Games show them by themselves, for the ship and for enemies. A state that is missing shows the idle frames. PixelStudio calls them frame types and offers a set of its own for **fighters** in beat 'em ups: walk, jump, punch, kick, jump kick, special, hold, throw, hurt, knocked down, get up and win. **New** has a fighter with all of them drawn to start from. In Wave Survival an own ship or enemy can also turn to where it aims or goes, in eight directions.
- **Your own sprites in arcade games** (format 9): "My sprites" in the Arcade editor gives a saved sprite a role: an enemy, a block type or the player ship. An own enemy or block has its own name and acts like a built-in type you pick, so rules can say "Enemy is Slime". An enemy's hit size comes from its drawing and can be changed. The sprites are copied into the `.gwgame` package (`assets/sprites/<id>.json`). When you save a sprite again in PixelStudio, the open design picks up the new version.

- **Hitpoints and healing** (format 10): "Enemy hitpoints" sets how many shots each enemy type takes, built-in or your own. The action "Add hitpoints" heals this enemy, others near it, its whole wave, all enemies or all bosses, never above full health. Under the event "Each second an enemy is on screen", the condition "Cooldown (seconds)" sets how often, and "Enemy health at most (%)" can limit it to badly damaged enemies. "+ Healing rule" adds a ready-made example. Damaged enemies show a small health bar when their hitpoints were changed or they have been healed.

- **Bosses** (format 6): the Boss enemy comes down, then sways across the top of the screen until it is destroyed. It survives ramming, shows a health bar and starts phase 2 and phase 3 at two thirds and one third of its health. Blocks: "Boss arrives", "Boss phase begins", "Boss phase is", "A boss is on screen", "Boss fires", "Set boss attack" and "Set boss speed (%)". Any wave can use the new "Strafe" path, and every wave has a "Shot speed %" setting.
- **Scroll direction** (format 13): **New** asks whether the game scrolls up or sideways. A side-scroller has a wide 320 × 240 screen, the ship flies to the right and enemies come from the right. Waves, shots, bosses, terrain, power-ups, music and sounds all work the same in both. The level map runs from left to right, and the built-in ships are turned; your own sprites are shown as drawn, so draw the ship facing right and enemies facing left. Older designs keep scrolling up.
- **Wave Survival** (format 14): the second genre, picked under **New**. One square map that never scrolls, with the ship in the middle and waves of enemies that come from all around it.
  - **Waves** are a list instead of enemies placed on the map: which enemies and how many, where they appear (around the ship, or from the edges), how they move (chase, chase in curves, charge, keep away, wander), the break before the wave, and whether the next one comes after a time even if enemies are left. A closing ring shows each place just before an enemy appears. Enemies find their way around blocks.
  - **Aiming** is a setting: mouse or right stick, where the ship flies, or by itself at the nearest enemy.
  - **Endless** repeats the waves with more enemies each time.
  - Power-ups, blocks, hitpoints, healing, bosses, own sprites, music and sounds work as in the scrolling shooter. Rules get "Wave begins", "Wave number at least" and "Spawn enemies".
- **Beat 'em ups** (format 15): the third genre, picked under **New**. The player walks along a stage from left to right and fights with punches, kicks, jump kicks and a special attack.
  - **The stage** is a row of segments. Each has a look (night street, back alley, harbor, rooftop, arcade hall), a length and its own waves. The screen stops at a segment's end until its waves are beaten. Then the player walks off to the right and comes into the next segment from the left. Segments with the same look in a row join into one longer street that scrolls on. Drag the yellow line at a segment's end to change its length.
  - **The combo** is up to six moves long and set under "Game": jab, hook, knee, kick, leg sweep, uppercut and spin kick. A move that hits leads into the next one. Some moves knock enemies down, and an uppercut throws them into others. The special attack is a spin or a shockwave.
  - **Grabs and throws**: walking into an enemy grabs it. In a hold, the hit button is a knee, and together with left or right it throws the enemy that way, over the head if need be. Whoever it flies into goes down too. Brutes can only be grabbed while they stagger, and bosses never. "Grabs and throws" under "Game" turns this off.
  - **Enemies**: thug, slasher, bottle thrower, brute and boss. Waves say who comes, from which side, and how they fight. At most two attack at the same time.
  - **Crates and barrels** can hold a snack, a full meal, an extra life, double damage or a pipe.
  - Hitpoints, healing, boss phases, own sprites, music and sounds work as in the other genres. Rules get "A move hits an enemy", "Hit streak ends", "Segment begins", "Segment cleared", "Crate or barrel breaks", "Player loses a life" and more.
  - Keys: arrows or WASD walk, Space or J hits, X or K jumps, C or L is the special attack. Gamepad: A, B and X.
- **Levels and the level map** (format 16, every arcade game): **+ Level** beside the tools gives a game a second level, and up to 45. The levels then stand in a bar above the map. After each one, players see the level map, where their ship or fighter moves on to the next level.
  - **Level map…** sets how levels are counted: Level 1, 2, 3, or in worlds of up to nine levels (1-1, 1-2, then 2-1). There, levels also get names and can be moved, copied and deleted, beside a preview of the map.
  - **Each level has its own** map, enemies, waves, blocks or stage, background and song. The player, the game's own sprites, hitpoints and sounds are shared. Score, lives, weapon, shield and variables go along, and a beat 'em up fighter starts each level with full health.
  - **Rules** run in every level, unless "Only in level …" is ticked or they name a wave, section or segment. "Win the game" ends the level, and the last level ends the game. The event "Level begins" happens at the start of each one.
  - A playtest starts at the level you are editing. Without exits, the levels follow each other in one line.
  - **Exits** are shortcuts to other levels. The **Exit** tool (in games with several levels) puts a door, an alley or stairs on the upper edge of a street, a manhole or stairs down on the lower edge, or a gate or wormhole for a ship. Under **Exits** you choose the level it leads to, how it looks, and whether it is open from the start. A crate or barrel in front of a street exit blocks it until it is broken. A locked exit opens with the action "Open exit", for example when a wave is destroyed. Rules also get "Exit taken" and "Exit is".
  - After the last fight, an open exit in sight gives players a choice: in a beat 'em up they walk on to the right or take the exit, and a ship has eight seconds to fly into it. To open an exit when a boss is destroyed, use "Open exit" instead of "Win the game". In a scrolling shooter, exits on the last screen stay in sight until the level ends.
- **Items, keys and an inventory** (all arcade games): "+ Add item" on the left makes an own item with a name, a built-in picture or a PixelStudio sprite, and how many of it players can carry. Pick it in the list and click on the map to place it. Crates and barrels can hold it, and rules can drop, give and take it.
  - An exit under **Exits** can open "With: Key". Opening it uses the item up, unless "Player keeps the item" is ticked, and it stays open for the whole game. Items go along from level to level.
  - An item can also have a use, such as an extra life, or "Rules decide" for own effects with the event "Own item used". Without the inventory it works as soon as it is picked up. With **Inventory** ticked, players keep it and open a bag with I (Y on a gamepad) to use it, while the game waits.
  - After the last fight, an own item in sight keeps the level going like an open exit does, so a key dropped by a boss is not lost.
- **Story texts** (all arcade games): "+ Add text" on the left writes a conversation or a ticker, with a preview beside it. A text has up to 20 lines, each spoken by the player, an enemy type, a PixelStudio sprite or a narrator.
  - **Speech bubbles** stop the game until the player clicks them away, or presses fire. A bubble points at its speaker. If the speaker is not on the screen, it shows their picture instead.
  - A **ticker** scrolls across the top or bottom of the screen while the game goes on.
  - "Place" puts the start of a text on the map: it shows when the player gets that far (in Wave Survival, close to the point), once in a game or every time. The rule action "Show story text" shows it on any event, and "Story text finished" lets rules go on from there.
  - **A branching map:** under **Level map…**, "Grid of 3 x 3" lets you drag the levels to any place, up to nine worlds with nine places each. The place gives the number, from 1-1 at the lower left to 1-9 at the upper right. For each level you choose where winning it leads, or that it ends the game. Players see a shortcut on the map once they have used it. A level they come back to starts afresh.
- **NPCs** (all arcade games): "+ Add NPC" on the left makes a friendly character with a name, a built-in look or a PixelStudio sprite. Pick it in the list and click on the map to place it. It stays, paces, or follows the player.
  - **Clues and quests:** an NPC says a story text when the player comes close. It can want an item ("Bring me the key"), take it when the player comes back with it, thank them and give something for it. Without a wish, it gives its present at the first meeting. The event "NPC gets what it wants" lets rules do the rest, such as "Open exit". In a game with several levels, players can go back to an earlier one: what they carry, which quests are done and which exits are open stays for the whole game.
  - **Protecting them:** with health, enemy shots and attacks can hurt an NPC. With "Enemies go after them", about half of the enemies do. "+ Rule: lost without them" makes losing the NPC lose the game.
  - **Friendly fire** is set by rules: "Set friendly fire" decides whether the player can hurt NPCs (off at the start), and "Set shots at friends" (in beat 'em ups "Set attacks on friends") whether shots and attacks pass through them or stop at them. Both hold until another rule changes them, in the next levels too. More rule blocks: "NPC is met", "NPC is hit", "NPC is lost", "Set NPC movement", "Heal NPC", and conditions about them.
- **Story switches** (all arcade games): yes/no notes that the game remembers, such as "Bridge is down". All are off in a new game. "+ Add switch" on the left makes one, and the rule action "Set story switch" turns it on or off.
  - **Only here when…:** select a placed NPC, item or story text on the map and give it up to four conditions. It is only in the level if all of them are true when the level begins, so nobody vanishes in front of the player. A small switch on the map marks such pieces.
  - **Moves on after this level** lets an NPC leave a level for good, once the player has met them and goes on. It adds the switch and the rule. Place the NPC in a later level too, with "Only here when" that switch is on. "Says here" gives an NPC another text in each place.
  - The tick beside a switch turns it on for playtests only. More rule blocks: "Player moves on from the level", "Story switch is", "NPC was met in this level" and "Level was beaten before".
- **CutSceneStudio** (format 17, beat 'em ups): "+ Add cutscene" on the left opens a page of its own, with a stage, a cast and a timeline.
  - The cast can have the player, enemy types, NPCs, own items and PixelStudio sprites. Drag them to their places in each keyframe. Between two keyframes they walk from one place to the next, or slide, or are there at once. Beside the stage is room where players see nobody, so walking in or out is a keyframe there and one on the stage.
  - Keyframes can be added, dragged to another time, deleted, copied and pasted, also into another cutscene. A place, look direction or pose holds in later keyframes until it is changed there.
  - "+ Fight" lets two teams fight from one keyframe to the next, one against one or a friend against a whole horde. You pick the teams, who wins, and whether the losers stay on the floor or run away. The blows are worked out from that and always end your way. Someone who is not in the fight stays safe behind the one who protects them. A keyframe in the middle is a break, for example for a few words.
  - "+ Next part" lets a scene go on, on another stage or with another cutscene of the game. The parts stand in a row above the timeline, and each has its own stage, cast and keyframes. They fade over or cut at once, and play as one scene: one rule starts it, and holding jump skips all of it.
  - Someone in the cast can be "Behind the walls" instead of on the street: a plane that takes off or birds, seen only where the stage shows the sky.
  - Each keyframe can have boxes with an optional "If": let someone speak, play a sound, turn a story switch on or off, give or take an own item, change the music or a variable. The scene waits until they are done and the player has clicked the texts away.
  - "Play" shows the scene as players see it. In rules, "Play cutscene" starts it and "Cutscene finished" notices its end. It plays once in a game unless you change that, and players can hold the jump button to skip it. What it changes in the game still happens then.
- **Walking back** (beat 'em ups): with "Can walk back" under "Game", or from the moment a rule with "Set walking back" allows it, players can walk back to the left, between fights. From the start of a level they walk out into the level before and enter it at its right end. Beaten levels have no enemies then, unless "Enemies come back, too" is ticked. While walking back is on, a level ends when the player walks off to the right after the last fight. Scrolling shooters cannot scroll back; exits lead to earlier levels there.
- **Terrain blocks** (formats 7 and 8): paint steel, brick and spike blocks on a 16-pixel grid to force the ship through chosen paths. All three stop the ship and shots. Bricks break after three hits (or a bomb), and spikes cost a life on contact. A ship caught between a block and the bottom of the screen is destroyed, even with a shield, and restarts at the nearest open spot. Each wave can be stopped by blocks or fly through them, and can hold its place until the ship passes a chosen distance ("Wait until"). Blocks can be selected, moved and deleted like enemies, and a selection can become a named section. Rules get "Section passed", "Section is", "Section was passed", "Block destroyed" and "Ship has passed distance", and a wave can wait for a section instead of a distance. The editor warns when the blocks leave no way through.
- **Comet Crown** (`teasers/comet_crown/`), the first itch.io teaser. It is an ordinary Arcade design (`comet_crown.gwgame`) with 26 waves, power-ups, a three-phase boss and its own TrackerStudio soundtrack (`comet_crown.gwsong`: intro, stage loop, warning, boss, victory, defeat). It has the starter sound effects, and the boss rumbles. Import the `.gwgame` in the Arcade editor to play or change it. `app/teaser/` is the standalone player around it: title screen, pause, results, best score and play again.

- **Inertia** (optional, every arcade game): under "Game", the ship can keep drifting for a while when the player lets go: off, a little, medium or a lot. Walls and the edge of the screen stop it.
- **Backgrounds** (every arcade game): the standard stars or grid, ground tiles (grass, sand, stone, snow, metal), or layers that move at different speeds (deep space, clouds). A PixelStudio sprite can be the "Background tile", on the ground or far away. A brightness setting keeps shots easy to see. Backgrounds never change how a game plays.
- **Static Hive** (`teasers/static_hive/`), the second itch.io teaser. It shows what the editor gained since Comet Crown: its own sprites for the ship, seven enemy types and four block types, terrain in four named sections, waves that wait for a section or are sent by a rule, enemy hitpoints, and nurse bugs that heal the others, the Hive Queen included. The soundtrack grew out of "driving beats 1" (`driving_beats_1.gwsong`): its three patterns are kept as they are, with two more channels and new intro, bridge, second stage, warning, boss, final phase, win and lose sections. Its sound effects include buzzing wasps and a rumbling queen.
- **Storm Relay** (`teasers/storm_relay/`), the first pinball teaser. An ordinary Pinball Studio table: three breakers guard a reactor, two ramps charge a storm multiball, and three relay towers restore the grid. It has a painted playfield and parts as PixelStudio sprites, its own sounds, and a TrackerStudio song that follows the game (quiet, half charged, core open, multiball, grid restored, game over). The teaser player shows a guide beside the table and has touch controls: left half and right half for the flippers, hold and lift to launch, tap the score to pause. See [docs/features/storm-relay.md](docs/features/storm-relay.md).
- **Midnight Circuit** (`teasers/midnight_circuit/`), the second pinball teaser, built by hand in Pinball Studio. Seven jobs lead to a multiball finale, with a second level, five flippers, turnstiles, a magnet, teleporting holes and keys that skip jobs. It is shown tilted in 3D, and its song has a section for every stage. See [docs/features/midnight-circuit.md](docs/features/midnight-circuit.md).
- **OFF AIR** (`teasers/off_air/`), the first Beat 'em up teaser. 21 levels in six worlds on a level map, with shortcuts, own fighters and stages, a story in speech bubbles, and quests that lead back to doors that were locked in earlier worlds. It has a title screen of its own (`cabinet.gd`). See [docs/features/off-air.md](docs/features/off-air.md).
- **Rule showcase** (`showcase/`), for videos and slides about the editor. A short level plays itself on the left, and the rule that is up next is shown on the right as it looks in the editor. When it fires, the game stands still while When, If and Do light up. Open `showcase/rule_showcase.tscn` and press F6 to play it. Options after `--`: `--quit` closes it at the end, `--stills=<folder>` saves a picture of each step. `--tall` puts the rule above the game in a 1080 × 1920 picture for phone videos (add `--resolution 1080x1920`). To record it as a video, add `--write-movie showcase.avi --fixed-fps 60`; the video has the project's window size.

- **First steps**: new players get a welcome dialog (later under **Help**) with a guided start in seven small steps, and with Comet Crown, Static Hive and OFF AIR as example games. Examples open as the player's own copy. The dialog also links to the GameCrafters Discord.
- **Safe saving**: unsaved changes to an arcade game are kept as a draft and come back after a reload. Importing a design that is already saved opens a copy. In the browser, the "Web" export preset's head include gives the editor its own IndexedDB database, because Godot games on itch.io share one origin and the default database, and each game deletes files it does not know when it saves. The preset also lets only one tab save, and asks before the page closes while something is not stored yet (`framework/storage/web_storage.gd`). Never rename that database or the project's `config/name`: players' saved games would no longer be found.

- **Pinball Studio** (`studios/pinball/`), the first version of GameCrafters: Pinball. Place walls, ramps, posts, flippers, bumpers, slingshots, targets, drop targets, rollovers, holes, lights and pictures on a table, set scoring and goals with rule blocks, and playtest right away. "Final (F6)" plays the table the way its exported game will look, tilted in 3D. It starts with "Starlight", a finished classic table with multiball and an extra ball. Tables can use PixelStudio sprites and TrackerStudio songs and sounds. Flippers and slingshots can be turned to any angle, and holes can throw the ball at random or in a direction your rules set. The outer shell can be picked from presets or drawn, and the plunger can stand anywhere on the table. A second layer can be built over the table: an upper floor with parts and flippers of its own, ramps between the layers, and layer holes that drop the ball back down. One-way walls let balls through in the direction of their arrow only. Lights can be off, lit or blinking, each with an image of its own, and rules can cycle the lights of a group, react to the flipper buttons, run named timers, and change the kick, hold time and direction of parts. "Sky Deck" (New, "Two-layer table") shows all of it. Messages and texts on the table can show the score, variables and timers. Holes can teleport the ball to another hole, spinners turn as long as the ball was fast, magnets catch balls or push them away, rules can recolor parts, and a variable such as a growing jackpot can be added to the score. "Deep Space" (New, "Space table") shows these. "Ball weight" makes the ball feel heavy and calm or light and quick, and "Table friction" makes it slide and roll like on a real table. The player can nudge the table. Too much of it gives warnings and then a tilt. New players get a welcome window with a guided start in seven steps and two example tables, Midnight Circuit and Storm Relay. The sprites and the song of Midnight Circuit are pre-made assets for any game.
- **Export game** (Pinball, browser build only): turns any table into a game of its own. You get a zip with a title screen, best score, touch controls, your name and a guide beside the table, ready to upload to itch.io as an HTML game. The exported table is tilted and shown in 3D, or flat if you prefer. Exported games and teasers have two small buttons that mute the music and the sounds; the choice is remembered. A table in 3D also has a button (or V) that turns it smoothly to the flat view and back. A browser can't run Godot's exporter, so the game is the running build again with the table beside it (`game.gwgame`) and a page that opens the player instead of the editor. Every game keeps its best score in a browser database of its own.

The header has two rows. **Game Builders** opens Arcade or Pinball. **Shared Tools** opens TrackerStudio for music and sounds or PixelStudio for sprites. Both tools work across builders. On the web, Arcade and Pinball have a page and saved games of their own, so each build links to the other.

## Running it

You need Godot 4.8 (standard build, not .NET).

- **Editor:** open the project in Godot and press F5.
- **Tests:** run `godot --headless --import --path .` once, then `godot --headless --path . --script res://tests/run_tests.gd`. Add `-- test_sounds test_tracker` to run only those files.
- **Browser build:** install the Web export templates, then run `godot --headless --path . --export-release "Web" build/web/index.html`. Serve `build/web/` with any static web server. The build is single-threaded, so it needs no SharedArrayBuffer and works on itch.io as is.

- **The editor for itch.io:** zip the *contents* of `build/web/` and upload it with an embed size of 1280 × 720 and the fullscreen button on.
- **GameCrafters: Pinball for itch.io:** opens the Pinball builder and is uploaded like the editor above, on a page of its own: `godot --headless --path . --export-release "Web (Pinball)" build/pinball/index.html`. "Export game" only works in this build, served by a web server.
- **Comet Crown for itch.io:** run `godot --headless --path . --export-release "Web (Comet Crown teaser)" build/comet_crown/index.html`, then zip the *contents* of `build/comet_crown/` (index.html at the top of the zip). On itch.io, create an HTML project, upload the zip and tick "This file will be played in the browser". A viewport of 960 × 720 shows the game at 2× with the side panel; enable the fullscreen button.
- **Static Hive for itch.io:** the same, with the preset `"Web (Static Hive teaser)"` and `build/static_hive/`.
- **Storm Relay for itch.io:** the same, with the preset `"Web (Storm Relay teaser)"` and `build/storm_relay/`. In a viewport of 960 × 720 the table fills the height, with the guide and the promotion beside it.
- **Midnight Circuit for itch.io:** the same, with the preset `"Web (Midnight Circuit teaser)"` and `build/midnight_circuit/`.
- **OFF AIR for itch.io:** the same, with the preset `"Web (OFF AIR teaser)"` and `build/off_air/`.
- **Balance check for beat 'em ups:** `godot --headless --path . --script res://tools/brawler_bot.gd -- 8 human` plays the starter stage, or a `.gwgame` given first, with a simple fighter (modes: `human`, `quick`, `masher`).
- **Balance check:** `godot --headless --path . --script res://tools/balance_bot.gd -- res://teasers/comet_crown/comet_crown.gwgame 8 human` plays a design with a dodging bot (modes: `perfect`, `human` with 200 ms reactions, `god`) and reports wins, hits and boss timing. On both teasers the human bot wins about 3 runs in 8. The bot steers around terrain blocks and shoots its way through bricks.
- **Pinball balance check:** `godot --headless --fixed-fps 60 --path . --script res://tools/pinball_bot.gd -- games=6 seconds=120` lets a bot play the Starlight table and reports scores, game length and what was hit. Add a `.gwgame` path for another table, and `first=11` to start from another random seed, so many games can run in several processes.
- **Rebuild a teaser from its authoring script:** `godot --headless --path . --script res://tools/build_teasers.gd -- static_hive` (or `comet_crown`, `storm_relay`, `rule_showcase`; without a name, all of them). This overwrites the `.gwgame`, so edits made in the editor are lost; after the first version the `.gwgame` is the source of truth.

- **Pinball physics test:** `experiments/pinball_physics/` compares Godot 2D physics with Jolt in 3D on one small table. It is a throwaway project of its own; its README has the results.

CI runs the tests and uploads the browser build, the pinball build (`gamecrafters-pinball-web`) and the Comet Crown (`comet-crown-itch-web`), Static Hive (`static-hive-itch-web`), Storm Relay (`storm-relay-itch-web`) and Midnight Circuit (`midnight-circuit-itch-web`) teasers as workflow artifacts on every pull request.

## Editor controls

| Action | Control |
| --- | --- |
| Place the selected tool, select, or drag | Left click |
| Add or remove an enemy or block from the selection | Shift+click |
| Paint blocks | Drag with a block tool |
| Erase blocks | Drag with the Erase tool, or right click one |
| Box select | Drag on empty space with Select / move |
| Select all enemies and blocks | Ctrl+A |
| Group the selected enemies into a wave | "Make wave from selection" |
| Group the selected blocks into a section | "Make section from selection" |
| Erase | Right click, or the Erase tool |
| Scroll the level | Mouse wheel, scrollbar or minimap |
| Delete the selected enemies and blocks | Delete |
| Move a rule up or down the list | The arrows in its top right corner |
| Playtest, or stop it | F5 or the Playtest button |
| Restart the playtest with your latest edits | R |
| Save | Ctrl+S |
| In game: move, fire, pause | Arrows/WASD, Space, Esc (gamepad: left stick or D-pad, A, Start) |
| In Wave Survival: aim and fire | Mouse, hold the left button (gamepad: right stick) |

## Pinball Studio controls

| Action | Control |
| --- | --- |
| Place the selected part, select, or drag | Left click |
| Add a part to the selection, or box select | Shift+click, or drag on empty space |
| Work on layer 1 (table) or 2 (upper floor) | Keys 1 and 2, or the buttons at the top left |
| Turn the selected flipper, slingshot, target, hole, one-way wall, arrow or image | Drag its round grip (Alt: by single degrees) |
| Finish a wall, a ramp or an upper floor | Enter or right click |
| Change the shell | Tool "Shell, plunger": drag its points, click its line for a new point, right click a point to remove it |
| Move the plunger, or the end of its lane | Tool "Shell, plunger": drag it, or the round grip |
| Move the selected parts by one pixel | Arrows |
| Delete the selected parts | Delete |
| Back to Select / move | Esc |
| Playtest, or stop it | F5 or the Playtest button |
| Playtest as the exported game will look, or stop it | F6 or the Final button |
| Undo, redo, save | Ctrl+Z, Ctrl+Y, Ctrl+S |
| In game: launch | Hold Space (or Down) and let go |
| In game: flippers | Left and right arrows, or A and D |
| In game: nudge the table | Q, E and Up (or W); gamepad: shoulder buttons |
| In game: pause, restart | Esc, R |
| In game, on a touch screen | Hold a finger down and lift it to launch, tap the left or right half to flip, swipe left, right or up to nudge, tap the score to pause |

## TrackerStudio controls

Click the pattern grid first. Each cell shows note, instrument and effect, for example `C-5 00 C20`.

| Action | Control |
| --- | --- |
| Notes in the current octave | Z S X D C V G B H N J M (lower keyboard row) |
| Notes one octave up | Q 2 W 3 E R 5 T 6 Y 7 U I |
| Note off | 1 |
| Instrument or effect digits | 0–9, A–F in the instrument or effect column |
| Clear | Delete or Backspace |
| Move | Arrows, Tab, Page Up/Down, Home/End |
| Octave up or down | Ctrl+Up / Ctrl+Down |
| Play or stop the pattern | Space |
| Mute a channel | Click its header (piano roll: M) |
| Piano roll: draw, move, resize a note | Click, drag the note, drag its right end |
| Piano roll: select several notes | Shift+click, or Shift+drag a rectangle (Ctrl+Shift: all channels), Ctrl+A |
| Piano roll: copy, cut, paste at the blue column | Ctrl+C, Ctrl+X, Ctrl+V |
| Piano roll: go to another channel's note | Ctrl+click |
| Piano roll: delete a note | Right click, or Delete |
| Piano roll: move in time, change the pitch | Left/Right, Up/Down (Shift: an octave) |
| Piano roll: scroll | Wheel, Shift+wheel |
| Undo, redo, save | Ctrl+Z, Ctrl+Y, Ctrl+S |

## PixelStudio controls

| Action | Control |
| --- | --- |
| Draw with the selected tool | Left click or drag |
| Erase | Right click or drag, or the Eraser |
| Pencil, eraser, fill, color picker | B, E, G, I |
| Undo, redo, save | Ctrl+Z, Ctrl+Y, Ctrl+S |

## Design rules this code follows

- GDScript only, because Godot 4's web export has no C# support.
- Editor, runtime and definition stay separate. Runtimes never import editor code, so a game plays without its editor.
- Shared games run only through the block interpreter, never through GDScript.
- Every saved design carries `format_version`. To change the format, bump the version, add a migration and add a fixture test. Never edit a migration that has shipped.

See [docs/architecture.md](docs/architecture.md) for how the pieces fit together.

The goal and roadmap are in the [design doc](docs/design/design-doc.md), a read-only copy of the design doc Daniel keeps on claude.ai. Notes for AI coding agents are in [AGENTS.md](AGENTS.md).
