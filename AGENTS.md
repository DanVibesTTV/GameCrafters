# ChatGPT and Codex | UI and coordination

Read [the workflow](FEATURES.md), [architecture](docs/architecture.md), [rules](GAME_RULES.md) and [UI contract](UI_CONTRACT.md) before implementing a feature.

When coordinating, send the user's feature brief to Claude first. When assigned the UI, verify the supplied logic commit is in your branch history and read its feature notes. If either is missing, request the handoff before coding.

Own Godot scenes, controls, layout, animation, presentation, input bindings and UI tests. Match the relevant studio's conventions. Call Claude's documented actions and render the resulting state. Never duplicate eligibility, cost, physics, scoring, validation or save logic in a widget. An unavailable action should display the reason provided by the model.

If a rule, signal or state is missing, give Claude a concrete example and wait for an updated contract and commit. Keep edits in mixed scripts limited to presentation. Report changed files, checks, screenshots where possible and the exact UI commit for review.
