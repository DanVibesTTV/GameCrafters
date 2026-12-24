# One feature request, two contributors

Give ChatGPT one brief in the coordinating chat. The coordinator handles each browser session and carries the branch and commit between them. These files supply instructions. They do not start background jobs.

1. **Brief.** Start from the current GitHub main branch. Choose a unique slug. Give Claude the brief, baseline commit and relevant constraints. Keep unrelated chat history private.
2. **Logic.** Claude creates `docs/features/<slug>.md` with Brief, Acceptance criteria, Rules, UI contract, Checks and Status. Follow [GAME_RULES.md](GAME_RULES.md) and [UI_CONTRACT.md](UI_CONTRACT.md). Push to a separate branch such as `claude/<slug>`. Record the actual branch and commit in the handoff.
3. **UI.** Verify the remote commit and notes. Start Codex on `codex/<slug>` from that commit. If the browser starts on main, fetch the exact logic revision before editing. Confirm ancestry with `git merge-base --is-ancestor <logic-sha> HEAD`. Follow [AGENTS.md](AGENTS.md). Push the UI and record the combined commit. Incorporate any later logic fixes before retesting.
4. **Review.** Give Claude the original brief, baseline, combined commit and feature notes. Follow [CLAUDE.md](CLAUDE.md). Route rule fixes to Claude and presentation fixes to Codex. Repeat review on changed code.
5. **Delivery.** Report the combined branch, tests, visual checks, review outcome and remaining issues in the coordinating chat. Leave merging to the owner unless explicitly requested.

Track status in each feature's notes as Logic, Ready for UI, UI, Review, Blocked or Reviewed. Include the current owner and next action. Keep final commit IDs in the chat or pull request so the record does not reference its own commit.

## Checks

Use Godot 4.8 from the project root. Import assets before running the suite.

```sh
godot --headless --import --path .
godot --headless --path . --script res://tests/run_tests.gd
```

Verify a nonzero check count, zero failures and successful exit. Exercise affected controls in the web build, including keyboard focus, pointer input, resizing, rejected actions and reset where relevant. Report untested paths honestly.
