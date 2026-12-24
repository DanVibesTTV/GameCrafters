# Shared studios: header and presentation refresh

## Brief

Two header rows that are always there: **Game Builders** (Arcade, Pinball) and **Shared Tools** (TrackerStudio, PixelStudio). Document actions sit to their right, and the work areas keep their size. The same pass covers the theme and legibility, the visual grid, the welcome dialog, the playtest, sprite shading, the TrackerStudio hint and a label for PixelStudio's native-size preview.

Presentation only. Game rules, formats, saves, audio and keys stay as they are. Baseline: `963eea5` on `main`.

## Acceptance criteria

- Both rows, with their headings, are visible in every studio and during a playtest. Exactly one of the four studios is marked, across both rows.
- At 1280 x 720 no work area is smaller than before (sizes under Rules).
- `tests/test_shared_studios.gd` and the rest of the suite pass without weaker assertions.

## Rules

Those marked T are tested in `tests/test_shared_studios.gd`.

1. **Indices (T).** `STUDIOS` keeps its order: 0 Arcade, 1 TrackerStudio, 2 PixelStudio, 3 Pinball; `PINBALL` is 3. Rows are display only: Game Builders shows 0 and 3, Shared Tools shows 1 and 2. Never pass a position in a row to `show_studio`.
2. **Startup (T, except the pinball build).** The app opens on 0, or on 3 with the feature `pinball`. `start_session()` runs once per game studio, when it is first shown.
3. **Locking (T).** With `pinball_locked`, set before the host enters the tree, Pinball stays visible but disabled, with the tooltip "Upcoming feature". A click on it changes nothing. `show_studio(3)` itself does not check the lock, as before.
4. **Switching (T).** The old studio gets `studio_hidden()`, then `stop_audio()`, where it has them, and is then hidden with `PROCESS_MODE_DISABLED`. The new one is set to `INHERIT`, shown, and gets `studio_shown()`, then `start_session()` the first time. Showing the open studio again does nothing. Leaving ends a playtest, stops sound and writes the draft.
5. **Keyboard (T).** Switcher and action buttons use `FOCUS_NONE`. No new shortcuts. F5, Ctrl+S, R, Space, arrows and tool keys reach only the open studio. Starting a playtest releases the focus.
6. **Save.** The host's `_process` keeps calling `WebStorage.set_unsaved` with every studio's `has_unsaved()`. The storage warning still opens on top of the welcome dialog. Nothing about the presentation is saved in a design or marks it as changed.
7. **Work areas (T).** Minimum sizes at 1280 x 720, the smallest layout the project's stretch mode gives:

| Studio | Control | Size |
| --- | --- | --- |
| Arcade | `_canvas` | 536 x 615 |
| TrackerStudio, Songs | `songs._grid` | 686 x 494 |
| PixelStudio | `_canvas` | 744 x 484 |
| Pinball | `_canvas` | 602 x 615 |

## UI contract

### State

`app/studio_host.gd` owns `_current: int` (-1 before the first studio), `_studios: Array[Control]`, `_started: Array[int]` and `pinball_locked: bool`. There is no signal for a switch; `show_studio` updates the header itself.

### Actions

- `show_studio(index: int) -> void` is the only way to switch. It returns nothing and has no rejection reason.
- Document actions keep their existing callbacks, texts, tooltips and order, including "Playtest (F5)" / "Stop playtest". Keep the members `_title_label`, `_playtest_button`, `_save_button` (Arcade), `_undo_button` and `_redo_button` (Pinball): code and tests use them.

### Header

- Replace `_tabs` with `_studio_buttons: Array[Button]`, **indexed by studio index**, not by row. The tests already use it when it exists, so they need no edits.
- Put all four in one `ButtonGroup`, with `toggle_mode`, and connect `pressed` to `show_studio.bind(index)`. In `show_studio`, mark with `button_pressed = true`. `set_pressed_no_signal` does **not** release the others in the group; a prototype ended with four marked studios. Two `TabBar`s are a poor fit, because each keeps a current tab of its own.
- `ACTION_MODE_BUTTON_PRESS` keeps today's switch on mouse down.
- **Height:** switcher plus studio action bar is 74 px today (31 + 43). Two rows placed above the existing action bar cost every canvas 31 px and fail the test, so the actions have to share the rows' height. TrackerStudio's Songs / Sounds tabs (31 px) stay in the studio.
- **Width:** the actions need up to 622 px (Pinball). The title takes what is left and is clipped. Arcade's `_title_label` does not set `clip_text` yet.
- **If the action bars move into the host:** show only the open studio's bar, and in TrackerStudio only the open page's (`show_page`). Hidden bars must not be clickable. An editor without a host, as in the tests, still needs its own bar.
- **Guided start:** `GuidedStart._draw_marker` cuts the outline to `marker`, which covers only the Arcade editor. If Playtest and Save move into the host's header, the marker has to reach over them and draw above the header, with `MOUSE_FILTER_IGNORE` (T).

### Presentation, by area

| Area | May change | Must stay |
| --- | --- | --- |
| Theme, legibility | Colors, contrast, fonts, spacing, focus and disabled looks | Sizes from rule 7. Problem text stays distinct for errors, notes and OK, by its words as well as its color. `PatternGrid`'s `CHAR_W`, `ROW_H` and `HEADER_H` also decide where a click lands |
| Visual grid | Lines in `LevelCanvas`, `TableCanvas` and `PixelCanvas` | Snapping (`SNAP` 4, `GRID` 4), hit testing, distance labels every 80. Lines follow the canvas's own transform and are not in playtests. "Show grid" in PixelStudio still works |
| Welcome | Layout and looks of `WelcomeDialog` | Signals `guide_picked`, `example_picked(example)`, `new_picked`; it hides before it emits; both examples, Discord with its blocked-tab text, save note, version. Opens by itself only without a draft or saved design, and from Help |
| Playtest | Framing, info, log looks | `_runtime` decides the state. Nearest filter and aspect ratio; Wave Survival grows in whole steps. `pointer_on` reads `_playtest_screen`, so its rect must stay the shown rect. Overlays ignore the mouse. Wave Survival hides the right panel |
| Sprite shading | Shades of the built-in art in `PixelSprites` | Outline, size and full opacity (T); sideways is the same picture turned (T); `COLORS` stays the base, since effects use it; `tint` still multiplies. `draw` and `make_image` match. Players' sprites, `StarterSprite` and saved files are untouched |
| Tracker hint | Place and contrast of "Click the pattern to type notes." in `PatternGrid` | Shown only while the grid has no focus. It takes no clicks and does not move rows |
| Native preview label | A visible label at `_preview_small`, for example "Native size 16 x 16" | One sprite pixel is one UI pixel. The numbers are `frames[0].get_size()`, updated in `_refresh_frames`, so also after resize, undo and open |

Assumption: "sprite shading" means Arcade's built-in sprites, not a new PixelStudio tool. A tool would change what gets saved and needs its own rules.

### Examples

- **Works:** in Arcade during a playtest, click PixelStudio. The playtest ends, a pending draft is written, `_current` is 2 and only PixelStudio is marked.
- **Rejected:** with `pinball_locked`, click Pinball in TrackerStudio. TrackerStudio stays open and marked, no session starts, and the tooltip says "Upcoming feature".

## Checks

```sh
godot --headless --import --path .
godot --headless --path . --script res://tests/run_tests.gd -- test_shared_studios
godot --headless --path . --script res://tests/run_tests.gd
```

Look at by eye, because no test covers it: the web build with and without the feature `pinball`; the outline of the guide on Playtest and Save; long titles; Songs and Sounds; an up, a sideways and a Wave Survival playtest with mouse aim; wide and tall windows; the welcome dialog at 1280 x 720.

## Status

**Reviewed.** Claude verified studio switching, saves, controls, sprite silhouettes and work area sizes. ChatGPT verified browser navigation and the guided Playtest outline. The owner decides when to merge.
