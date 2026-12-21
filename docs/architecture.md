# Architecture

This prototype follows the "Creation framework architecture" section of the design doc. The simulator owns the world, the framework owns the games, and each studio owns its editor and simulation.

```
framework/            shared by every studio, no genre code
  lifecycle/          GameLifecycle (common states and allowed transitions)
  runtime/            GameRuntime (interface), GameSession, GameEvent
  format/             FormatMigrator (versioned documents and upgrade chain)
  package/            GamePackage (.gwgame zip: manifest + definition)
  logic/              BlockLibrary, BlockCompiler (graph -> IR), BlockInterpreter (IR VM)
  input/              ArcadeControls (shared control actions)
  audio/              SongFormat, TrackerSynth, LiveTrackerPlayer (editor), SongRenderer +
                      MusicPlayer (games), BuiltinSongs, SongLibrary
studios/arcade/       the arcade studio (space shooter for now)
  arcade_format.gd    definition schema, validation, migrations
  blocks/             shooter block set (events, conditions, actions, enemy catalog)
  runtime/            ShooterSim (logic), ShooterView (presentation), ShooterRuntime
  editor/             ArcadeEditor, LevelCanvas, RuleRow, MusicPanel
studios/tracker/      TrackerStudio
  editor/             TrackerEditor, PatternGrid
app/main.tscn         browser app entry point (StudioHost: one tab per studio)
tests/                headless test runner and fixtures
```

## How a game is played

1. A host loads a `.gwgame` package with `GamePackage.read_file`. Today the host is the editor's playtest or a standalone export. Later it will be a café cabinet.
2. `ArcadeFormat.prepare` upgrades the document to the current format and validates the manifest and definition. That includes compiling the rules, so broken rule graphs fail with readable errors before anything runs.
3. The host creates a `ShooterRuntime` and calls `load_game(definition, session)`. The lifecycle moves Unloaded → Loading → Initializing → Ready.
4. `start()` moves it to Running. Every physics tick (60 Hz), the runtime reads the controls and steps `ShooterSim` once. It then forwards the sim's events to `ShooterView` and to the host.
5. When the sim ends, the runtime moves to Finished and reports results (score, outcome, ticks) on the session. `unload()` releases everything.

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
{ "format_version": 8,
  "manifest": { "format": "gamecrafters.game", "game_id", "title", "genre": "arcade.shooter",
                "game_version", "min_runtime_version", "required_features", "player_modes" },
  "definition": { "seed", "field", "player", "enemies", "waves", "blocks", "sections", "rules" } }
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

Songs are shared assets with their own format version (`SongFormat`). A song has instruments, patterns (rows × channels of `[note, instrument, effect, param]` cells) and named sections. Each section plays a list of patterns and then goes on to its `next` section.

- **In TrackerStudio** the `LiveTrackerPlayer` feeds `TrackerSynth.render_stereo()` into an AudioStreamGenerator every frame, so edits are heard at the next row. Web builds need `playback_type = STREAM` and a short pre-roll.
- **In games** nothing is synthesized while playing. When the runtime loads, `SongRenderer` renders each section, together with the sections after it, into one AudioStreamWAV. The loop point sits where the chain comes back to a section it already played. The renders are cached, so a playtest restart is instant.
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

## Teasers

A teaser is a design file plus a scene that sets `app/teaser/teaser_player.gd`'s `design_path`. Each teaser has an export preset with its own feature tag (for Comet Crown, `teaser_comet_crown`), which picks the main scene (`run/main_scene.<tag>`), the page title (`config/name.<tag>`) and turns off canvas stretching so the player can scale by whole numbers. The preset's `include_filter` adds the `.gwgame` to the pack, because the exporter only packs Godot resources by default.

## Not built yet

These come later on the roadmap: pinball and board-game studios, more package assets (sprites, sound effects, thumbnail), the asset browser, multiple block sets per arcade genre (beat 'em ups), and standalone per-genre export templates. Café integration comes later too.
