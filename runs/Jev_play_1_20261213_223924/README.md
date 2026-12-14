# Game playtest results

Four games, three recordings per game and two reports per game. Open a report below or inspect [all 48 ratings](ratings.csv). Scores predict appeal to the audience named in each review. No human study is included.

| Game | DeepSeek | Kimi | Recordings | Distinct traces |
|---|---|---|---|---:|
| bordercheck | [Report](bordercheck-evidence/report-deepseek.md) | [Report](bordercheck-evidence/report-kimi.md) | [run-1](bordercheck/run-1/playtest.mp4) · [run-2](bordercheck/run-2/playtest.mp4) · [run-3](bordercheck/run-3/playtest.mp4) | 1 |
| dig | [Report](dig-evidence/report-deepseek.md) | [Report](dig-evidence/report-kimi.md) | [run-1](dig/run-1/playtest.mp4) · [run-2](dig/run-2/playtest.mp4) · [run-3](dig/run-3/playtest.mp4) | 3 |
| mario | [Report](mario-evidence/report-deepseek.md) | [Report](mario-evidence/report-kimi.md) | [run-1](mario/run-1/playtest.mp4) · [run-2](mario/run-2/playtest.mp4) · [run-3](mario/run-3/playtest.mp4) | 2 |
| skirmish | [Report](skirmish-evidence/report-deepseek.md) | [Report](skirmish-evidence/report-kimi.md) | [run-1](skirmish/run-1/playtest.mp4) · [run-2](skirmish/run-2/playtest.mp4) · [run-3](skirmish/run-3/playtest.mp4) | 2 |

## Reading the archive

This is a snapshot of the December 13, 2026 batch. The reports were generated during rubric development. Prompt wording and payload filtering evolved during the batch. Treat the results as examples, not a controlled benchmark. A trace is an exact sequence of before-state, action and after-state values. Distinct traces may show similar gameplay.

Each game folder contains MP4 files, timing metadata, action logs and introductions. The adjacent evidence folder contains selected images, copied logs, relative video paths and the two original reports. Source frames and local server logs are omitted. Keep the sibling folders together.

To review again, unpack this folder under runs in the matching project and run the desired judge command. Use a copy to preserve the original reports. Logs include gameplay and decision metadata. Review sharing permissions before distributing recordings.
