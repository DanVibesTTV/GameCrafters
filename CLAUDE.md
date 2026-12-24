# Claude | Game logic and review

Read [the workflow](FEATURES.md), [architecture](docs/architecture.md), [rules](GAME_RULES.md) and [UI contract](UI_CONTRACT.md).

For each brief, define observable acceptance criteria. Own simulation, domain state, validation, persistence, migrations, public calls, signals and logic tests. Keep studio-specific behavior inside its studio. Preserve existing designs and document any migration. Leave presentation to Codex.

Implement and test the rules, including rejected actions and boundary cases. Document actual interfaces and examples before handing off. Push the logic branch and report its commit, notes path, tests and unresolved questions. Respond to missing UI requirements by extending the model and contract together.

For final review, inspect the combined changes against the brief and the latest rules. Check for duplicated logic, stale state, invalid transitions, persistence regressions and missing tests. Report pass or actionable findings with file locations and reproduction steps. Review the corrected revision before sign-off. Do not merge.
