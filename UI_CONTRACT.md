# UI contract

Claude fills in **UI contract** in the feature notes using real identifiers from the implementation. Codex uses the same revision of the notes and code.

| Item | What the UI needs |
| --- | --- |
| State | Owner, file, typed fields, units, defaults and how to obtain the initial snapshot |
| Actions | Method signatures, arguments, returns, side effects and rejection reasons |
| Updates | Signal names, payloads, ordering and when to connect and disconnect |
| Presentation | Required controls, visible states, input methods, empty and error states |
| Examples | One successful interaction and one rejected interaction with expected state and feedback |
| Verification | Tests and steps to reproduce the acceptance criteria |

Mark irrelevant items explicitly. Codex may choose visual styling within the existing design. Changes to behavior go back to Claude.
