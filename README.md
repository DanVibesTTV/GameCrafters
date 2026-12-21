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
- **Arcade studio: space shooter** (`studios/arcade/`)
  - `arcade_format.gd` is the versioned shooter definition, currently at format 3, with migrations from v1 and v2.
  - `blocks/shooter_blocks.gd` holds the enemy catalog and the shooter's events, conditions and actions.
  - `runtime/` holds the fixed-timestep simulation (`ShooterSim`, pure logic), the presentation layer (`ShooterView`, which only reacts to events) and `ShooterRuntime`. The runtime renders into its own 240×320 SubViewport, so it can sit on a cabinet screen later.
  - `editor/` holds the editor. You place the player ship and enemies on a scrolling level map, select several enemies at once (shift-click or a box) and group them into waves, build scoring and game rules from blocks, and playtest right away. Wave blocks include "Wave destroyed", "Wave escapes", "Wave is", "Add to score multiplier" and "Reset score multiplier". The playtest panel shows a live log of events and fired rules. Designs can be saved, opened, exported and imported.

## Running it

You need Godot 4.8 (standard build, not .NET).

- **Editor:** open the project in Godot and press F5.
- **Tests:** run `godot --headless --import --path .` once, then `godot --headless --path . --script res://tests/run_tests.gd`.
- **Browser build:** install the Web export templates, then run `godot --headless --path . --export-release "Web" build/web/index.html`. Serve `build/web/` with any static web server. The build is single-threaded, so it needs no SharedArrayBuffer and works on itch.io as is.

CI runs the tests and uploads the browser build as a workflow artifact on every pull request.

## Editor controls

| Action | Control |
| --- | --- |
| Place the selected tool, select, or drag | Left click |
| Add or remove an enemy from the selection | Shift+click |
| Box select | Drag on empty space with Select / move |
| Select all enemies | Ctrl+A |
| Group the selection into a wave | "Make wave from selection" |
| Erase | Right click, or the Erase tool |
| Scroll the level | Mouse wheel, scrollbar or minimap |
| Delete the selected enemies | Delete |
| Playtest, or stop it | F5 or the Playtest button |
| Restart the playtest with your latest edits | R |
| Save | Ctrl+S |
| In game: move, fire, pause | Arrows/WASD, Space, Esc |

## Design rules this code follows

- GDScript only, because Godot 4's web export has no C# support.
- Editor, runtime and definition stay separate. Runtimes never import editor code, so a game plays without its editor.
- Shared games run only through the block interpreter, never through GDScript.
- Every saved design carries `format_version`. To change the format, bump the version, add a migration and add a fixture test. Never edit a migration that has shipped.

See [docs/architecture.md](docs/architecture.md) for how the pieces fit together.
