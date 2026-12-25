# Notes for AI coding agents (Codex and others)

## The design doc: read it, never edit it

`docs/design/design-doc.md` is a read-only copy of the GameCrafters design doc: the goal, the roadmap and every design decision. Read it before starting larger work, so your changes fit the plan.

- Never edit, move, rename or delete `docs/design/design-doc.md`, even to fix a typo. The real doc lives on claude.ai and only Daniel changes it; this copy is regenerated from it and any edit here is overwritten.
- If something you build needs a design change, or you notice the doc is out of date, tell Daniel: write it in your pull request description or open an issue. Do not change the copy.
- Items marked "Proposed" are ideas Daniel has not adopted yet. Don't build them unless Daniel asks.
- A CI check fails on any pull request that changes the copy, so Daniel sees it before merging.

## Working in this repository

- `README.md` describes what is built; `docs/architecture.md` explains how it fits together.
- Engine: Godot 4.8, GDScript only (the web export is the first target).
- Run the tests: `godot --headless --import --path .` once, then `godot --headless --path . --script res://tests/run_tests.gd`.
