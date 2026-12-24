# Game rules

The simulator owns world state. The framework supplies shared behavior. Each studio owns its editor and simulation. Follow [the architecture](docs/architecture.md) and the existing tests for the affected studio.

Claude records each feature's rules under **Rules** in `docs/features/<slug>.md`. For each rule, give its preconditions, action, resulting state, rejection behavior and test. Include units, limits, lifecycle, save compatibility and reset behavior when relevant. Distinguish assumptions from user requirements.

If the brief, implementation and notes disagree, resolve the discrepancy before UI work. Claude updates the tests and notes with each rules change. The UI displays decisions made by the model.
