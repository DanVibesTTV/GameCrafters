# Architecture

This prototype follows the "Creation framework architecture" section of the design doc. The simulator owns the world, the framework owns the games, and each studio owns its editor and simulation.

```
framework/            shared by every studio, no genre code
  lifecycle/          GameLifecycle (common states and allowed transitions)
  runtime/            GameRuntime (interface), GameSession, GameEvent
  format/             FormatMigrator (versioned documents and upgrade chain)
  package/            GamePackage (.gwgame zip: manifest + definition), AssetChecks (songs, sprites,
                      sounds and names that a definition uses), GameExport + game_page.html (a design as a
                      web game of its own)
  logic/              BlockLibrary, BlockCompiler (graph -> IR), BlockInterpreter (IR VM)
  input/              ArcadeControls (shared control actions)
  audio/              SongFormat, TrackerSynth, LiveTrackerPlayer (editor), SongRenderer +
                      MusicPlayer (games), BuiltinSongs, SongLibrary; SoundFormat, SoundRenderer, SoundClip,
                      SoundPlayer (games), SoundPreview (editors), BuiltinSounds, SoundLibrary
  ui/                 HelpWindow (topics on the left, text and things to try on the right), ExportDialog,
                      Edition (which release this build is: Arcade or Pinball)
  storage/            WebStorage (what the browser build has to know about saving), DesignStore
                      (save, open, drafts, import and export for a game studio; Pinball uses it)
  sprites/            SpriteFormat, SpriteLibrary, BuiltinSprites, SpritePalettes, SpriteSet (draws a game's sprites)
studios/arcade/       the arcade studio (scrolling shooters, Wave Survival, beat 'em ups)
  arcade_format.gd    definition schema, validation, migrations
  game_levels.gd      several levels in one game: reading, changing and checking the list
  level_exits.gd      exits of a level: looks, placing and checking them
  game_items.gd       own items and keys: the list, placing and checking them
  game_story.gd       story texts: conversations, tickers and the places that start them
  game_npcs.gd        NPCs: the list, placing and checking them
  game_switches.gd    story switches: the list, and what placed pieces depend on
  brawler_format.gd   what only beat 'em ups have in their definition
  blocks/             block sets (events, conditions, actions, enemy catalog): ShooterBlocks, BrawlerBlocks
  runtime/            ShooterSim (logic), ArenaSim (its Wave Survival version), SimNpcs (NPCs in all three simulations), ShooterView (presentation), GameArt (built-in art
                      or the game's sprites), GameBackground, SpriteMotion, ShooterSounds, ShooterRuntime,
                      LevelMapView (the map between levels), BagView
                      (the inventory), StoryView (speech bubbles), TickerView, ExitArt;
                      BrawlerSim, BrawlerView, FighterArt, StageArt and ItemArt (beat 'em ups)
  editor/             ArcadeEditor, LevelCanvas, RuleRow, MusicPanel, SoundPanel, SpritePanel,
                      LevelBar, LevelMapDialog and ExitPanel (games with several levels),
                      ItemPanel (own items and the inventory), StoryPanel and
                      StoryDialog (story texts), NpcPanel (NPCs), SwitchPanel (story switches),
                      ArenaWavesPanel and StarterArena (Wave Survival),
                      StageCanvas, StagePanel, FighterPanel and StarterStage (beat 'em ups),
                      WelcomeDialog, GuidedStart
studios/pinball/      Pinball Studio
  pinball_format.gd   definition schema and validation, with format versions of its own
  pinball_parts.gd    every kind of part: its settings, default values and shape
  pinball_cabinet.gd  the machine around the table: shell, plunger, launcher lane and gate
  ramp_path.gd        the shape of a ramp: its path, rails and mouth
  starter_table.gd    "Starlight", the classic benchmark table, and the empty table
  blocks/             pinball block set
  runtime/            PinballSim (physics and logic), PinballView, PinballArt, PinballSounds, PinballRuntime
  editor/             PinballEditor, TableCanvas, PartPanel
studios/tracker/      TrackerStudio
  editor/             TrackerStudio (Songs and Sounds pages), TrackerEditor, PatternGrid,
                      PianoRoll and NoteBar (the same pattern as notes, edited through PatternNotes),
                      SoundEditor, SoundView, SongHelp, SoundHelp, EffectDemo, EffectCurve
studios/pixel/        PixelStudio
  editor/             PixelEditor, PixelCanvas, ReferenceImage (a picture to trace, never saved), PixelHelp, FacingGuide
app/start.tscn        where the pinball build starts: an exported game's player, or else the editor
app/main.tscn         browser app entry point (StudioHost: Game Builders and Shared Tools)
tests/                headless test runner and fixtures
```

## How a game is played

1. A host loads a `.gwgame` package with `GamePackage.read_file`. Today the host is the editor's playtest or a standalone export. Later it will be a café cabinet.
2. `ArcadeFormat.prepare` upgrades the document to the current format and validates the manifest and definition. That includes compiling the rules, so broken rule graphs fail with readable errors before anything runs.
3. The host creates a `ShooterRuntime` and calls `load_game(definition, session)`. The lifecycle moves Unloaded → Loading → Initializing → Ready.
4. `start()` moves it to Running. Every physics tick (60 Hz), the runtime reads the controls and steps `ShooterSim` once. It then forwards the sim's events to `ShooterView` and to the host.
5. When the sim ends, the runtime moves to Finished and reports results (score, outcome, ticks) on the session. `unload()` releases everything.

## Exported games

"Export game" loads the files of the running build again (engine, `.pck`, audio worklets) and zips them with the design and a page made from `game_page.html`. The page puts the design into the engine's file system and starts the build with `-- --game=/game.gwgame`. `app/start.gd` sees that and opens `app/teaser/teaser_player.gd` instead of the editor. So an exported game always runs on exactly the version it was made with, and later releases can't break it.

- The maker's name and the guide are optional manifest fields (`author`, `guide`). They need no format version of their own. So is `view`: `flat` shows the table as the editor does, anything else tilted in 3D.
- "Final (F6)" in the editor runs the same player on the open design, so it looks and plays like the export. Such a trial stores no best score and no mute choice.
- The best score is kept in the browser database `gamecrafters-game-<game id>`. Don't rename it, or players lose their scores.
- A build can export games if its preset includes `framework/package/game_page.html` and its main scene is `app/start.tscn`. Today that is "Web (Pinball)".

## Music and sound buses

`default_bus_layout.tres` has a bus for `Music` and one for `Sounds`. `MusicPlayer` and `SoundPlayer` play on them, and the player's two `MuteButton`s mute them. The music keeps running silently, so it is in the right place when it comes back.

## Rules: from blocks to IR

A rule is a small graph made of one event, an optional condition tree (`all`, `any`, `not`, plus studio conditions) and a list of actions. `BlockCompiler` checks every block and parameter against the studio's `BlockLibrary`. It then emits plain-array instructions grouped by event:

```
enemy_destroyed:
  ["RULE", 0]
  ["QUERY", "enemy_type_is", {"type": "grunt"}]
  ["JUMP_IF_FALSE", 5]
  ["FIRED", 0]
  ["ACTION", "add_score", {"amount": 100}]
```

`BlockInterpreter` runs these instructions with a step limit. It can only call the conditions and actions the runtime hands it, so a shared game cannot reach anything else. The IR is plain data, so the debugger, replays and later multiplayer sync can all read it. A sandboxed scripting language for advanced creators can compile to the same IR in a late phase.

## Versioned format

```
{ "format_version": 14,
  "manifest": { "format": "gamecrafters.game", "game_id", "title", "genre": "arcade.shooter",
                "game_version", "min_runtime_version", "required_features", "player_modes" },
  "definition": { "seed", "field", "player", "enemies", "waves", "blocks", "sections", "rules",
                  "enemy_types", "block_types", "enemy_hp", "music", "sounds" } }
```

Each enemy can name a wave by id (`"wave": "wave-1"`). A wave is "destroyed" when all of its enemies are gone and none escaped. It "escapes" when its last enemy is gone and at least one escaped. Validation reports enemies and rule blocks that point to a wave that no longer exists.

Since format 4 each wave also has behaviour settings, edited in the waves panel ("..." on a wave):

| Setting | Values |
|---|---|
| `path` | `default` (the enemy type's own), `straight`, `zigzag`, `dive`, `swoop_left`, `swoop_right`, `loop`, `hover` |
| `fire` | `default`, `none`, `aimed`, `down`, `spread3`, `spread5`, `ring8`, `ring16`, `spiral` |
| `speed` | 25–300 (% of the type's speed) |
| `gap` | 0–10 seconds between enemies entering one by one (0 = as placed) |
| `on_cue` | the wave stays off screen until a rule runs "Send wave" on it; it keeps its formation |

The ship has a starting `weapon` (`single`, `double`, `spread`, `rapid`). Power-ups (`double`, `spread`, `rapid`, `shield`, `life`, `bomb`) are dropped by rules and fall down the screen. A hit removes a shield first; otherwise it costs a life and returns the ship to its starting weapon.

Shooter blocks added in format 4: event "Power-up collected"; conditions "Power-up is", "Random chance (%)" (seeded, so replays match) and "Ship weapon is"; actions "Drop power-up", "Give power-up", "Set ship weapon", "Fire bullets", "Clear enemy shots", "Send wave" and "Set scroll speed". Conditions declare which event value they need (`needs`), so the editor only offers them under events that provide it.

`ArcadeFormat.migrations()` maps each version to the function that upgrades it to the next one. `tests/fixtures/shooter_v1.json` is a design in the old format, and a test checks that it still loads and scores the same after the upgrade.

## Music

Songs are shared assets with their own format version (`SongFormat`). A song has instruments, patterns (rows × channels of `[note, instrument, effect, param]` cells) and named sections. Patterns can differ in length (song format 2): a pattern is as long as its list of rows, and 16 rows are one bar. Each section plays a list of patterns and then goes on to its `next` section.

- **In TrackerStudio** the `LiveTrackerPlayer` feeds `TrackerSynth.render_stereo()` into an AudioStreamGenerator every frame, so edits are heard at the next row. Web builds need `playback_type = STREAM` and a short pre-roll.
- **Tracker and piano roll** are two views of one pattern. `PianoRoll` keeps no song, cursor or notes of its own: it uses `PatternGrid`'s cursor and reads and writes the cells through `PatternNotes`, which treats a channel as notes with a start and an end. Note lengths are the tracker's note offs. Never store piano roll data in the song; anything it needs must be visible in the cells. `tests/test_piano_roll.gd` makes one tune in both views and compares the cells and the rendered bytes.
- **In games** nothing is synthesized while playing. When the runtime loads, `SongRenderer` renders each section, together with the sections after it, into one AudioStreamWAV. Only the sections the game can start (its start section and those named in rules) are rendered on their own. The loop point sits where the chain comes back to a section it already played. The renders are cached, so a playtest restart is instant.
- **Switching on the beat (arcade format 12).** "Play music section" has a `switch`: `now`, `beat`, `bar` or `pattern`. `SongRenderer.next_boundary` finds the next such point in the song. `MusicPlayer` then joins what is left of the old section up to that point and the new section into one stream, and plays that from the current position. The new section therefore starts exactly on the beat, whatever the frame rate is. On the web the position comes from the clock, because browsers report it late.
- **Rules** never touch audio. Music blocks make the sim emit a `music` event, and the runtime passes it to its `MusicPlayer`. The sim stays pure logic and deterministic.

A game names its song in `definition.music` (`{"song": id, "start_section": name}`, arcade format 5) and carries the song in the package under `assets/songs/<id>.json`. `ArcadeFormat.prepare` checks that the song exists and is valid, that the start section exists, and that every music block names a section the song has. Hosts pass the package assets to the runtime with `runtime.assets` before `load_game`.

## Bosses (format 6)

A boss is an enemy type with `"boss": true` in `ShooterBlocks.ENEMY_TYPES`. Its default path, `strafe`, brings it down to the top fifth of the screen and sways it from side to side, so it never escapes and the level cannot finish until it is destroyed. Damage goes through `ShooterSim._damage()`, which sends "Boss phase begins" (`boss_phase`, with `phase` 2 or 3) as health crosses `BOSS_PHASES`, in order, even when one hit crosses both. "Boss fires", "Set boss attack" and "Set boss speed" act on every boss on screen. `ShooterView` draws one health bar per boss.

Waves also got `shot_speed` (percent of `ENEMY_BULLET_SPEED`). The v5 to v6 migration gives older waves 100.

## Terrain blocks (format 7)

`definition.blocks` lists the blocks: `{"type": "steel" | "brick" | "spikes", "x", "at"}`, where `x` and `at` are the left and lower edge on a 16-pixel grid. `ShooterBlocks.BLOCK_TYPES` says how many hits break a type and whether it hurts. `ShooterSim.blocks` keeps the standing blocks in a dictionary keyed by grid cell, so every check only looks at the few cells near a body. Blocks scroll exactly with `distance`.

- **Ship:** each tick, blocks that scrolled into the ship push it down, then it moves sideways and up or down and stops at the first block. If the push would take it past the bottom of the screen, it is crushed: it loses a life even with a shield, and restarts at the nearest free square, preferably one with open space above.
- **Shots:** blocks stop them all. Shots fired from inside a block (by an enemy flying through) leave it first.
- **Enemies:** the wave setting `terrain` is `blocked` (default) or `pass`. Bosses always pass. Once the scroll has stopped at the level end, blocks no longer stop enemies, so an enemy behind a wall cannot keep the level from ending.
- **Waiting waves:** with `wait_at` above 0, a wave's enemies hold their place on the map, without shooting, until the ship passes that distance. A `gap` then lets them go one by one. `on_cue` waves ignore `wait_at`; to send one at a distance, use "Ship has passed distance" under "Every second".
- **Sections (format 8):** `definition.sections` lists `{"id", "name"}`, and a block names its section with `"section": id`. The ship has passed a section when all of it is above the section's highest block, whether or not bricks are still standing. The sim then sends "Section passed" (`section_passed`, with `section`) once. "Section is" reads that value, and "Section was passed" stays true for rules under any event. A wave's `wait_section` replaces its `wait_at`.
- **Hints:** `ArcadeFormat.blocked_at` flood-fills the level row by row and reports where steel and spikes close the whole path. The design still plays, so it is a hint and not an error.

The migrations to v7 and v8 add empty block and section lists and the default wave settings, so older designs play exactly as before.

## Scroll direction (format 13)

`definition.field.scroll` is `"up"` or `"right"` (a side-scroller). Both are stored and simulated the same way: `x` runs across the flight path (0 to 240), `at` runs along it, and the ship flies towards y = 0 of a 240 × 320 field. `ShooterSim` and the rules do not know the direction, so a design plays exactly the same in both, and replays match.

`ScrollFrame` does the turning, by 90 degrees clockwise. `ShooterRuntime` uses it for the size of the screen (320 × 240) and to turn the controls into field directions, and `ShooterView` for everything it draws. `LevelCanvas` lays its map out in the same direction. Labels that name a side ("Swoop left") have a second name in `ShooterBlocks.SIDEWAYS_LABELS`.

`GameArt` turns the built-in ships, but shows the game's own sprites as they were drawn. That is why own enemy types have a `width` next to `height`: the simulation needs the size along the flight path to bring big enemies in from fully off screen. Types without a `width` use their `height`.

## Wave Survival (format 14)

A second genre, `"genre": "arcade.survival"` in the manifest and `"scroll": "none"` in `definition.field`. The two must match. It shares the format, the migrations and most of the runtime with the scrolling shooter, so a new feature for one usually works in the other. `ArcadeFormat.is_arena(definition)` tells them apart.

What a definition has instead of placed enemies, sections and a level length:

| Key | Meaning |
|---|---|
| `field` | 288 × 288, `scroll` is `none`. Blocks use the same grid, with `at` measured from the lower edge |
| `waves[].groups` | `[{"type", "count"}]`, which come in one after the other, `gap` seconds between enemies |
| `waves[].spawn` | `around` (96 to 150 pixels from the ship), `edges`, `top`, `bottom`, `left`, `right` |
| `waves[].delay` | break in seconds after the wave before it is cleared |
| `waves[].next_after` | the next wave comes after this many seconds even if enemies are left; 0 = only when all are gone |
| `waves[].path` | `default`, `chase`, `weave`, `charge`, `keep_away`, `wander`. `ShooterBlocks.ARENA_MOVES` maps each type's scrolling movement to one of these |
| `arena` | `endless`, and `growth`: percent more enemies each time the waves repeat |
| `player.aim` | `free` (mouse or right stick), `move` (where it flies), `auto` (aims and fires at the nearest enemy) |

`ArenaSim` extends `ShooterSim` and replaces what scrolling did: how enemies come in and move, how the ship flies and aims, and when the game is won. Damage, bosses, rules, blocks and power-ups are inherited.

- **Finding a way:** a breadth-first count of steps from the ship to every grid square, renewed when the ship enters another square or a block breaks. An enemy that sees the ship flies straight at it, others go to the neighbouring square with fewer steps. No body counts as wider than 14 pixels against blocks, so every enemy fits through a gap of one block.
- **Appearing:** only on squares from which there is a way to the ship, so no enemy can be stuck behind a wall and every wave can end. At most 120 enemies are on the map; the rest of a wave waits.
- **Controls:** the runtime adds `aim_x` and `aim_y` to the controls. Only the host knows where the screen is shown, so it gives the runtime a `pointer_provider` for the mouse (`ArcadeControls.pointer_on`).
- **Rules:** `ShooterBlocks.library_for(definition)` leaves out the blocks about scrolling and adds the arena's own.
- **Screen:** `ScrollFrame` adds a 16-pixel strip above the map for score, wave and lives. The screen is 288 × 304.

The migration to v14 changes nothing in older designs.

## Beat 'em ups (format 15)

The third arcade genre: `"genre": "arcade.brawler"` in the manifest and `"scroll": "walk"` in `definition.field`. `ScrollFrame.is_walking(definition)` tells it apart. `ArcadeFormat` still loads, upgrades and checks every game and hands the parts that only beat 'em ups have to `BrawlerFormat`.

- **Definition:** `segments` (id, name, look, length) in a row, `waves` that belong to a segment or are `on_cue`, `props` (crates and barrels, `holds` an item or `""`), and a `player` with health, combo and special. `x` runs along the stage, and `y` is where the feet are on the floor. `BrawlerFormat` also changes, moves and removes segments, so what stands in them moves along.
- **Simulation:** `BrawlerSim` extends `ShooterSim`, like `ArenaSim`. It keeps score, lives, waves, healing, boss phases and the rule interpreter, and replaces movement, attacks and collisions. `distance` is the left edge of the screen. Segments in a row with the same look (`BrawlerFormat.joins_next`) are one part of the stage. Between two parts `passage` runs from `"out"` over `"dark"` to `"in"`: the player walks off the screen by itself and comes in from the left, and `props` holds only the crates and barrels of the current part. Height above the floor is a separate `z`. A hit needs the same line (11 pixels of depth) and the move's reach. After a hit everything stands still for a few ticks. A grabbed enemy (`held`) is in the state `"held"` and moved by the player until `_let_go` or a throw; everything that ends the hold goes through `_set_player`. `player.grab` turns grabs off, and a missing one counts as on.
- **Blocks:** `BrawlerBlocks` has the moves, enemy types, items and looks. Its library takes the shared blocks from the shooter's library and adds its own. Always use `ShooterBlocks.library_for(definition)`. Rules name a segment with the parameter type `segment`.
- **Pictures:** `FighterArt` draws jointed figures from a look (colors, sizes) and a pose (joint angles), `StageArt` the walls and floors, `ItemArt` items and props. Each picture is drawn once and kept. `GameArt.draw_fighter` draws them or an own sprite, which stands on its lower edge, faces right and leans in place of poses. `BrawlerView` sorts everyone by depth and picks poses from the simulation's state.
- **Editor:** `StageCanvas` (a `LevelCanvas` with segments) and `StagePanel` (an `ArenaWavesPanel` with segments) take the place of the level map and the wave lists. `FighterPanel` edits the combo.
- **Testing:** `tools/brawler_pilot.gd` is a simple player for tests, balance checks and pictures.

The migration to v15 changes nothing in older designs.

## Levels and the level map (format 16)

A game with one level is stored as before. A game with more has two more keys in its definition, and `GameLevels` is the only code that reads or changes them:

- `levels`: `[{"id", "name", "next": [ids], "data": {...}}]` in the order they are played. `next` is the way on after a win: one level, or none where the game ends. The first level of the list starts the game.
- `map`: `{"numbering": "worlds" or "plain", "per_world": 1 to 9, "layout": "line" or "grid"}`. In a line (also when `layout` is missing), `GameLevels` keeps `next` in the order of the list. In a grid, each level has a free `next` and a `place` (page × 9 + spot, counted from the lower left corner), which also gives its number.

**One level is always open.** Its parts (`GameLevels.LEVEL_KEYS`, the player's start and its own rules) are in the definition itself, as in a game with one level, and it has no `data`. The others keep the same parts in `data`. So the editor's panels work on the open level and know nothing about the rest. `open_level` swaps two levels, and `saved` is the document with the first level open, which is what gets saved and exported. Anything that has to look at every level uses `GameLevels.all` (each level as a definition with one level, sharing its parts), `parts` or `in_each`.

**Rules** belong to the whole game, unless they are marked `level_only` or name a wave, section or segment. The game's rules run before the level's own.

**Playing:** `ShooterRuntime` loads one level at a time as a definition of its own. A simulation that is not the last one ends with the event `level_over` in place of a win. The runtime then shows `LevelMapView`, makes a new simulation for the next level and passes on what `carry_over()` returned. "Game starts" happens once, "Level begins" (`level_start`) in every level, also in games with one. A restart begins at the level the runtime started with (`start_level`, the open one in a playtest).

**Exits** are an optional part of each level: `exits: [{"id", "name", "look", "to", "open", "x"}]`, with `at` (the distance along the level) in games with a ship. In a beat 'em up, the look says whether it is on the upper or lower edge of the floor. `LevelExits` places and checks them, and `GameLevels.check_exits` checks where they lead. The sims answer `can_leave` (open, and in a beat 'em up no crate in front) and `_at_exit`; an exit that is taken ends the level as a win with `exit_to` set, and the runtime goes there instead of to `next`. When a level is beaten and an open exit is in sight, `_finish` waits before the win: for `FINISH_TICKS`, or until the fighter walks out to the right. Without exits a level ends exactly as before. The runtime remembers finished levels and used ways, so that `LevelMapView` shows only shortcuts the player knows; the editor's preview shows all.

**Own items** are also optional. The game has `items: [{"id", "name", "look", "sprite", "use", "max", "start"}]` and `inventory`, and each level has `placed_items: [{"id", "item", "x", "at" or "y"}]`. `use` is `""` (only carried), `rules` (the event `item_used` does it all), or a built-in power-up of the genre. `GameItems` is the only code that changes them, and a crate's `holds` can be the id of an own item. An exit with `needs` opens for a player who has that item, and `keeps` says that it is not used up.

- `ShooterSim.items` (id -> count) goes along in `carry_over()`. `ShooterRuntime` keeps, for each level, which placed items were taken and which exits an item opened, so both last for the whole game. A new game clears them.
- Everything that is picked up goes through `_can_take` and `_collect`, in all three simulations. An item the player has enough of stays where it is.
- `BagView` is run by the runtime like the level map: the simulation does not step while it is open, so rules and recorded runs do not know about it. Only `use_item` changes the game.
- Rule parameters of type `item` list the own items. Their blocks are called "own item", because "item" is already a built-in one in beat 'em ups.

**Story texts** are optional, too: `story: [{"id", "name", "show", "speed", "lines": [{"who", "name", "text"}]}]` for the whole game, and `story_spots: [{"id", "story", "x", "at" or "y", "again"}]` in each level. `show` is `bubbles`, `top` or `bottom`. `who` is `""` (narrator), `player`, an enemy type or a sprite id.

- The simulation only sends the event `story`, from the action `show_story` or from a spot the player reached. `ShooterRuntime` shows the text: it does not step the simulation while `StoryView` is open, and steps `TickerView` along with it. Afterwards it calls `story_ended`, which starts rules. So the simulation stays the same for recorded runs.
- The end of a level or game waits until the last bubble is gone. `ShooterRuntime` remembers which spots were used, for the whole game.
- `ShooterView.speaker_rect` says where a speaker is on the screen. Hosts set `pointer_provider`, so a click works as well as the fire button.

**NPCs** are optional as well: `npcs: [{"id", "name", "look", "sprite", "radius", "move", "talk", "wants", "count", "thanks", "reward", "health", "hunted"}]` for the whole game, and `placed_npcs: [{"id", "npc", "x", "at" or "y"}]` in each level. `talk` and `thanks` are ids of story texts, `wants` is an own item, `reward` an own item or a power-up of the genre. `GameNpcs` is the only code that changes the lists.

- `SimNpcs` (`sim.npcs`) holds what all genres share: meeting, talking, wishes, health, friendly fire. The simulations answer what differs: `sees_npc`, `is_beside`, `can_talk` (not during a fight in a beat 'em up), `npc_follows` and `npc_paces`. It uses no random numbers, and a game without NPCs runs exactly as before, so recorded runs still match.
- `friendly_fire` and `stops_shots` begin as false. They are only changed by the actions `set_friendly_fire` and `set_friend_shots`, and go along in `carry_over()` with the NPCs that follow the player.
- `target_of(e)` is the NPC an enemy goes after: every second enemy takes one with `hunted`, spread over all of them. In Wave Survival each target has its own step map, so enemies find their way around blocks to it.
- `ShooterRuntime` keeps, for each level, who was met, helped or lost. An exit that a rule opened goes into the same memory as one opened with an item. So a quest from one level can be finished in another, and what it opened stays open until a new game.
- The end of a level waits for an NPC in sight who was not met yet or can get what it wants (`is_anyone_waiting`), as it does for an open exit.

**Story switches** are optional as well: `switches: [{"id", "name"}]` for the whole game, and `when: [{"switch", "on"}]` on entries of `placed_npcs`, `placed_items` and `story_spots`. `GameSwitches` is the only code that changes them. A placed NPC can also have `talk`, which replaces the usual text in that place.

- `GameSwitches.is_here` is asked once, in the setup of a simulation. A switch that changes later shows its effect when a level begins the next time.
- `ShooterRuntime` keeps the switches that are on and the beaten levels until a new game. Hosts that start in the middle pass `start_with.switches`.
- The event `moved_on` comes once, just before a level is won or left through an exit. It does not come when the player loses or walks back.

**Walking back** is an optional setting of beat 'em ups, for the whole game: `walk_back: {"start", "enemies"}`. The action `set_walk_back` changes it during a game, and it goes along in `carry_over()`.

- `BrawlerSim` ends with the outcome `back` when the player walks out at the start of the stage. The runtime then opens the level that they came from the normal way, with `from_end` set, so they enter at the right end. Exits do not count as a way back.
- In a beaten level without enemies, all segments count as cleared from the start, so "Segment begins" and "Segment cleared" do not run.
- A playtest that starts in a later level counts the levels on the way to it as beaten, so walking back can be tried there.

The migration to v16 changes nothing in older designs.

## Cutscenes (format 17)

`cutscenes` is an optional list of a beat 'em up, for the whole game: `[{"id", "name", "look", "picture", "once", "cast": [{"id", "who", "name", "layer"}], "keys": [{"at", "places", "boxes", "fight"}]}]`, with `layer` and `fight` optional. `GameCutscenes` has the format, its checks and every change the editor makes. The migration to v17 changes nothing in older designs.

- **Keyframes** are complete: `places` has `{"x", "y", "face", "pose", "go"}` for everyone in the cast, so any moment follows from the two keyframes around it (`GameCutscenes.state`). `at` counts ticks and stands on tenths of a second. `x` can be up to 48 pixels beside the screen. `GameCutscenes.set_place` carries a change on to later keyframes that still had the same value.
- **Boxes** are rules with the event `keyframe` and a block library of their own (`GameCutscenes.library`), compiled and run by the same `BlockCompiler` and `BlockInterpreter`. Each box asks its conditions when its turn comes, and its actions run one after the other.
- **Fights** (`CutsceneFight`) go on from a keyframe with `fight` (`{"teams", "winner", "losers"}`) to the next one. The outcome is ordinary data: `GameCutscenes.set_fight` writes the losers' places into the next keyframe, and `set_place` keeps them up to date until the maker changes them. What happens in between is a pure function of the two keyframes. `CutsceneFight.plan` splits the teams into groups, each with one fighter in the middle, and lists what everyone does when, with a random generator seeded by the teams. `state` looks one moment up, so the studio can show any time without playing up to it.
- **Parts:** the optional `next` (`{"scene", "how"}`) names the cutscene that follows. Each can follow only one other and there are no circles, so scenes are simple chains (`GameCutscenes.parts`). `CutsceneView` goes through the chain by itself; the runtime and the rules only know the first part, which is the one that counts for `once` and for "Cutscene finished".
- **Behind the walls:** a cast entry with `"layer": "sky"` is drawn between the two halves of `StageArt.draw` (`SKY`, `STREET`).
- **Playing:** the action `play_cutscene` sends an event. `ShooterRuntime` puts it into the same queue as conversations and does not step the sim until `CutsceneView` is done; then the sim gets `cutscene_ended`. The view gets the sim's own queries and actions, so a box changes the game like a rule does. Skipping runs the remaining boxes without texts and sounds.
- **Editing:** `CutsceneStudio` takes the place of the map. Its stage and preview are the same `CutsceneView`, with `play()` for the preview, which has switches and items of its own.

## Inertia and backgrounds (format 14)

Both are optional settings of every arcade game. A definition without them plays and looks as before, so they needed no migration.

- `definition.player.inertia` is a key of `ShooterBlocks.INERTIA`. With "none", `ShooterSim._player_motion` moves the ship exactly as it always did. Otherwise the ship has a `player_velocity` that follows the controls.
- `definition.background` is described in `GameBackground`. It draws the built-in tiles, the parallax layers or the game's own sprite for both `ShooterView` and the level map. The simulation never reads it.

## Sprites (format 9)

A sprite (`SpriteFormat`) is only a picture. Its role is set in the game that uses it:

- `definition.enemy_types` lists `{"id", "name", "sprite", "base", "radius", "height"}`. The type behaves like the built-in type `base`, with its own name, look and hit size (`radius`). `height` is the height of its art, so tall enemies start fully above the screen.
- `definition.block_types` lists `{"id", "name", "sprite", "base"}`. Blocks are always one 16-pixel square; other sprite sizes are scaled.
- `definition.player.sprite` changes the ship's look. Its hit area stays the same.

`ShooterBlocks.enemy_catalog(definition)` and `block_catalog(definition)` merge these with the built-in types. The sim, the validation, the level map and the rule editor all read the catalogs, so an own type works wherever a built-in one does, including "Enemy is" and "Spawn enemy". The sim never reads the pictures, so it stays pure logic.

`GameArt` decides what everything looks like, for both the level map and `ShooterView`. If a sprite is missing or broken it falls back to the built-in art of `base`; `ArcadeFormat.prepare` reports the problem.

`SpriteFormat` 3 has `use` (`"ship"` or `"fighter"`), which decides the states PixelStudio offers. In a beat 'em up, `FighterStates` picks a fighter's state from its `FighterArt` pose and the frame from how much of the move is over, so the second frame of an attack shows when it hits. `SpriteFormat` 2 added optional states (`SpriteFormat.STATES`): `states.left` holds frames like `frames`, which is the idle state. `SpriteMotion` picks the state in `ShooterView` from how a ship or enemy moved since the last tick, so the sim knows nothing about it. "Forward" is where the picture faces: up for the ship (right in a side-scroller), towards the ship for enemies of a scrolling game, and up for enemies on a Wave Survival map. With `player.turns` or an enemy type's `turns` (Wave Survival only), `SpriteSet` turns the picture to the nearest of eight directions, and the states follow that direction.

A sprite with `use: "stage"` is a stage for beat 'em ups: 240 pixels high, 80 to 320 wide, one picture per layer (`sky`, `wall`, the idle picture as the street, `front`). Its frames are deflated before base64, and unpacking stops at the size the picture needs. A segment shows it through the optional `picture` (a sprite id), and falls back to its built-in `look`. `StagePicture` holds the textures, `StageArt.draw` draws them, and `StageArt.draw_front` draws the foreground in strips of 4 pixels that fade near fighters. `AssetChecks` refuses a stage as an enemy or player, and a small sprite as a stage. PixelStudio keeps the packed text and undo data of unchanged layers, because both are made after every stroke.

Decorations are small sprites on the stage: `decor_sprites` lists the ids a game offers, `decor` the placed ones (`sprite`, `x`, `y` of the lower edge, `place`, `flip`). Both are optional. The simulation does not know them; `BrawlerView` draws those of the place `between` sorted by depth with the fighters. When segments are moved, resized or removed, `BrawlerFormat` treats them like crates.

Frames are stored as raw RGBA pixels in base64 rather than PNG. A shared file therefore never reaches an image decoder, and its exact size is checked before use. Sprite ids are limited to letters, digits, "-" and "_", because they become file names.

**Moderation:** there is no upload yet, so there is no filter in the code either. Sprite names, tags and own type names are plain text in the package, where the planned word filter can read them on upload. The planned report-and-hide flow works on whole packages, which include their sprites.

## Hitpoints and healing (format 10)

`definition.enemy_hp` maps enemy type ids to hitpoints (1 to 999). Types that are not listed keep their normal number. `ShooterBlocks.enemy_catalog` applies it.

The sim counts the seconds each enemy has been on screen and sends "Each second an enemy is on screen" (`enemy_second`) for each one, but only if a rule listens. "Cooldown (seconds)" is true when that count is a multiple of the cooldown, so every enemy runs on its own clock and no extra state is saved. Under "Every second" the same condition counts game time.

Events about a living enemy carry its `enemy_id`. "Add hitpoints" uses it for "This enemy" and "Others near it" (64 pixels). Healing stops at the hitpoints the enemy started with, and a boss stays in the phase it has reached. `ArcadeFormat.hints` points out a heal target that the rule's event cannot provide.

## Sound effects (format 11)

A sound (`SoundFormat`) is a wave, a loop switch and 17 numbers: pitch slide, jump, wobble, swell, noise, brightness and fades. `SoundRenderer` turns it into an AudioStreamWAV, once, when a game loads. A loop repeats without a seam: wobble and swell fit a whole number of times, the pitch is nudged so the wave ends where it began, and the filter runs through the loop once before the pass that is kept.

`definition.sounds` holds sound ids; the sounds themselves are in the package under `assets/sounds/<id>.json`:

| Key | Plays |
|---|---|
| `moments` | `ShooterBlocks.SOUND_MOMENTS` id -> a sound that plays once |
| `background` | a loop, all the time |
| `ship` | a loop, while the player steers |
| `enemies` | enemy type id -> a loop, while one of that type is on screen |

The sim stays silent and deterministic: it only sends events (`enemy_fired` and `block_hit` are new, and `explosion` names the enemy). `ShooterSounds` maps them to moments and switches the loops, and the sound blocks send `sound` events. `SoundPlayer` limits a sound to 3 voices of 12 and skips one that starts again within 3 ticks. `ArcadeFormat.prepare` refuses a loop where a one-shot belongs, because it would never end.

`SoundPanel.sync_assets` copies the sounds a design names into its assets and drops the rest, after every edit.

### Recordings (sound format 2)

A sound with a `recording` plays audio from a file. It is otherwise an ordinary sound: same ids, same place in the package, same `SoundRenderer.render` and `SoundPlayer.play`, so the game formats did not change.

| Key | Holds |
|---|---|
| `recording` | the audio as Base64: mono, 44.1 kHz, packed as QOA (about 18 KB a second) |
| `start`, `end` | the seconds of it that play |
| `shift` | semitones higher or lower, which also changes its length |

`volume`, `attack`, `fade`, `vary` and `loop` mean the same as in a made sound. The other numbers are kept and do nothing.

`SoundClip.import_file` opens WAV, MP3 and OGG Vorbis by their content, not their name, with the engine's own decoders, so it works the same in the browser. It leaves out the silence at both ends. Files over 60 seconds are cut off there. A recording up to 10 seconds is kept whole, so its trim can be changed later; from a longer one, saving keeps only the chosen part (`SoundClip.fit`).

`SoundClip.render` lets the engine do the work on whole recordings (`mix_audio`, `AudioStreamWAV.load_from_buffer`), because a loop over every sample in GDScript is slow in a browser. The pitch is the stream's `mix_rate`.

The engine trusts the sizes inside QOA data, and games come from other people. `SoundClip` therefore checks every frame header before it hands a recording to the engine. `AssetChecks.check_sounds` refuses games with more than 5 minutes of recordings.

## Teasers

The player picks the runtime by the design's genre, so a pinball table works the same way (`Storm Relay`). Pinball gets its own layout and sharp scaling there. A teaser is a design file plus a scene that sets `app/teaser/teaser_player.gd`'s `design_path`. Each teaser has an export preset with its own feature tag (for Comet Crown, `teaser_comet_crown`), which picks the main scene (`run/main_scene.<tag>`), the page title (`config/name.<tag>`) and turns off canvas stretching so the player can scale by whole numbers. The preset's `include_filter` adds the `.gwgame` to the pack, because the exporter only packs Godot resources by default.

The rule showcase (`showcase/`) hosts the same `ShooterRuntime`, but steps it itself, so it can hold the game still when a rule fires. It shows the rule with the editor's own `RuleRow`.

## Not built yet

These come later on the roadmap: pinball and board-game studios, more package assets (a thumbnail), the asset browser, and standalone per-genre export templates. Café integration comes later too.

## Pinball (genre `pinball.table`, format 9)

Pinball has its own studio and its own format versions. It shares the lifecycle, rules, packages, sprites, songs and sounds with the arcade games. The rule rows and the sound panel come from the arcade editor.

A table is 320 × 560 pixels, with a 40-pixel score display above it. `definition.parts` is a flat list. Every part has an `id`, a `type`, a `name` and the settings that `PinballParts` lists for its type. Walls, ramps and floors have `points`, everything else has `x` and `y`. `definition.groups` names sets of parts that light up together, such as top lanes or drop targets.

- **Physics:** `PinballSim` uses Godot's 2D physics at 240 ticks per second, with ray-cast continuous collision on the balls. These are the settings the test in `experiments/pinball_physics` recommended. Every table has a physics space of its own. While a table runs, the runtime raises the project's physics rate, and puts it back after the last one.
- **Repeatability:** a table does not play out identically on different builds, so scores can't be checked by replaying the inputs.
- **Gate:** the launcher lane ends in a one-way gate on a collision layer of its own. A ball only collides with it once it has passed it, so balls can leave the lane but never fall back in.
- **Shell and plunger (format 2):** `table.shell` is a line through points, open at the bottom, with rounded corners. `table.plunger` says where a ball waits and where its lane ends. `PinballCabinet` works out the rest: a shell close beside the lane is its outer wall, and a plunger anywhere else gets a lane with walls of its own. The upgrade from format 1 adds the shell and plunger that every table had.
- **Ramps (format 2):** every ramp has a collision layer of its own, for its rails and the balls on it, so those pass over the table and over other ramps. That is why a table can have at most 12. A ball changes to the ramp's layer when it crosses the mouth, and back when it drops off the end. If something is in the way there, it stays in the air until it has room. The first 60 pixels climb: they pull the ball back, so a slow ball rolls out again, and they stand on the table as an obstacle.
- **Directions (format 3):** flippers and slingshots have an `angle` added to their normal position. A hole's `aim` is `one_way`, `random` (up to `spread` degrees to either side) or `variable`: then it throws to `angle` plus the rule variable times `turn`, so a rule that adds 1 turns it one step. `PinballParts.TYPES` says with `when` which settings only matter together with others.
- **Layers (format 4):** parts have a `layer`, `lower` or `upper`, and ramps have `from` and `to`. A part of type `floor` is a piece of the upper layer. The upper layer has two collision layers of its own, for its parts and its balls, so the two layers never touch. Only the shell stands on both. A ball on the upper layer that is no longer over a floor drops to the table, through an open side or a `layer_hole`, and lands as soon as it has room.
- **One-way walls (format 4):** a `one_way` part is a wall that a ball has a collision exception with while it is behind it. The exception ends when the ball is all the way through, so a ball that touches the front never gets in.
- **Lamps (format 4):** `start` is `off`, `lit` or `blinking`, and rules set the same three states. Only `lit` counts for a complete group, and a lit drop target is down. A hit lights a target or rollover after the rules for that hit have run, unless they set the lamp themselves. So a rule can ask whether a light was blinking when it was hit. `sprite_lit` and `sprite_blinking` are optional images beside `sprite`, and `sprite_angle` turns them.
- **Variables of parts (format 4):** `kick.<name>`, `hold.<name>` and `direction.<name>` are ordinary rule variables that start with the part's own setting (`PinballParts.LIVE`). After every event they are kept within what the setting allows. The editor renames them in the rules when a part gets another name, and the format reports a name that no part has.
- **Timers (format 4):** `start_timer` starts a named timer, or starts it again. When it runs out, the event `timer_done` carries its name. Timers count simulation ticks, so a pause stops them.
- **Nudge and tilt (format 5):** a nudge gives every rolling ball a push and adds 1 to the sway, which calms down over time. Three quick nudges are too many: that is a warning, or a tilt when `nudge.warnings` are used up. While tilted, the flippers, kicks, part events, scoring and ball save are off. The next ball ends it.
- **Values in texts (format 6):** `show_message` and the part `text` can hold names in braces, such as `{score}`, `{time.Jackpot}` or a variable. `PinballText` fills them in when they are drawn, so they keep counting. Only `{part}`, `{timer}` and `{added}` (the points the rule added so far) are filled in when the rule runs.
- **Teleporting holes (format 7):** a hole's `exit` is the id of the hole its balls come out of, or `self`. The ball is held in the first hole and thrown by the second, on that one's layer. If the exit is taken, the ball waits. `set_exit` changes it while playing.
- **Spinners (format 7):** a `spinner` has no collision. A ball that crosses its line sets its speed, which runs down by itself. Every half turn is an event, up to 40 a second.
- **Magnets (format 7):** a `magnet` changes the speed of balls within `reach`, and slows them, so they come to rest in the middle. There it holds one for `hold` seconds and then leaves it alone until it is out of reach. A `pull` below 0 pushes balls away. `set_magnet` switches it, and the variable `pull.<name>` changes its strength.
- **Changing colors (format 7):** `set_color` recolors a part until the game ends, and `color_is` asks for it. A sprite is tinted with the color. Ramps and floors can't change.
- **Points from a variable (format 7):** `add_score_var` adds a variable times a number, and the score multiplier applies.
- **Ball weight (format 8):** `ball_weight` is a percentage. The same push gives a heavy ball less speed, by the square root of the weight, so 200% leaves flippers, bumpers and slingshots at 71% of the speed and bounces that much less. The slope still pulls every ball the same, as in real life. The plunger, holes, magnets and nudges don't change either, because tables aim with them.
- **Table friction (format 9):** `table.friction` is a percentage of a real table's, 0 for a smooth one. Godot sees the table from above, so nothing there presses a ball down: `PinballSim._rub` works out the friction from the normal force (weight times the cosine of the slope). Every ball has a `roll`, the velocity at which it would roll the way it spins. A hit changes only the speed, so the ball slides, and friction makes speed and roll meet: a ball without spin keeps 5/7 of its speed, one that spins the other way keeps less. A rolling ball only has a small rolling resistance. The ball's weight cancels out of all of it. The plunger, holes and magnets let go of a ball that already rolls, and ramps guide it without sliding.
- **Slingshots in a row:** after 4 slingshot kicks with nothing else touched, every further kick is 15% weaker. Otherwise two slingshots can play a ball back and forth forever, above all with friction.
- **Drawing:** `PinballView` only reads the sim and its events. The editor draws parts with the same `PinballArt`, so a table looks the same while it is built.
- **Tilted view:** with `PinballRuntime.tilted_view` the runtime shows the table through `PinballStage`, a 3D scene that only reads the same flat sim. Exported games use it, and teasers whose scene sets `tilted` (`Midnight Circuit`); the editor's playtest and Storm Relay stay flat. Everything that lies flat (floor, lamps, texts, pictures, shadows) is still drawn by a `PinballView` and put on the floor as a picture, one per layer. What stands is built from simple solids (`SolidMesh`), and sprites on standing parts become a stack of slices. The score display is a picture too, on a backbox behind the table. It hangs just high enough that no ramp, upper floor or ball there covers it (`_clear_height`), and `PinballRuntime.display_bottom()` says where it ends for touch controls. The camera leans by the table's slope: `MAX_TILT` at 100% and above, half of it at 50%. Shaders do the shading without engine lights, to stay fast in browsers. Heights are for show only: a ramp's comes from how far along it the ball is. **2D and 3D:** `PinballRuntime.set_depth` turns a tilted view between 3D (1) and flat (0). The camera moves over the table, everything gets lower and the backbox lies down, until every place is where the flat `PinballView` draws it. Over the last part (`FADE`) that view fades in, and at 0 the 3D one stops working. The picture's shape changes on the way, so the host lays it out again each frame. The player's `DepthButton` (V) does this and stores the choice. A new part type that stands up needs a mesh in `PinballStage._mesh_of`, and its shadow in `PinballArt.draw_under`.
- **Touch:** `PinballTouch` turns fingers into controls, for the editor's flat playtest and for `teaser_player.gd` (teasers, exported games, the final playtest). The host decides which touches belong to the table.
- **Stuck balls:** a ball that has hardly moved for three seconds gets a push.
- **Starlight** is the benchmark table, **Sky Deck** the one with two layers, and **Deep Space** the one with wormholes, a spinner, a magnet and changing colors. All are made only of parts and rules that the editor offers. `tools/pinball_bot.gd` plays Starlight, or the others with the argument `decks` or `space`, and reports scores, game length and which parts were hit.
- **Opening files:** each studio refuses the other's designs with a message, by the genre in the manifest.

**Two editions, one app.** GameCrafters: Arcade and GameCrafters: Pinball have a page each on itch.io. `Edition` tells them apart by the feature tag `pinball`. The Pinball edition (preset "Web (Pinball)") opens the Pinball builder, its Arcade button opens the arcade page, and PixelStudio leaves out what tables don't use (frame types, fighters, stages). Its version number is `config/version.pinball` in `project.godot`; raise it with every upload.

**Example tables and pre-made assets.** The welcome window and "Open" offer Midnight Circuit and Storm Relay as copies. `BuiltinSprites` reads the sprites of Midnight Circuit from the table itself, and `BuiltinSongs` lists its song, so both editors can use them in any game. Presets that offer them need `teasers/midnight_circuit/*` in their `include_filter`.

In web builds without the feature tag `pinball`, the Pinball button opens the page of GameCrafters: Pinball in a new tab (`pinball_elsewhere` in `app/studio_host.gd`). Running the project from Godot has it open.

The preset "Web (Pinball)" saves into a browser database of its own, `gamecrafters-pinball`. Like the arcade editor's, it must never be renamed once players have saved tables in it.
