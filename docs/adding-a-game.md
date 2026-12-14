# Adding a game

Follow [Dig](../adapters/dig) for browser-based action games or [Border Check](../adapters/bordercheck) for turn-based sampling. The current integrations use explicit dispatch. Adding a directory alone does not register an adapter.

1. Add a game ID, adapter path and neutral introduction to [settings.py](../pipeline/settings.py). Add a default decision budget to [playtest.py](../playtest.py). Document terminal conditions and scenario options.
2. Implement the observation and legal-action contract. Keep hidden state out of Jev observations. For Godot, export the updated web build to the adapter's `web/game/index.html` and include the accompanying files and required notices.
3. Connect the adapter in [recording.py](../pipeline/recording.py). Browser games start a local server on a free loopback port. Route the game to an appropriate capture implementation. The existing [capture script](../pipeline/capture.cjs) assumes Dig or Skirmish semantics. A new game needs its own dispatch and event mapping.
4. Write sequential JPEG frames beginning at `frames/000001.jpg`, a capture.json with adapter, frames, fps, completed and phase, and one JSON object per line in events.jsonl. The shared recorder encodes the video and adds source, budget and stop reason. Use the gameplay clock for events. Log the executed action and its consequences.
5. Add a mechanics note under `docs/mechanics/<id>.md` based on the game source. Register the ID in [facts.py](../pipeline/reviewers/facts.py) and implement a game-specific summary. Unregistered games do not receive indexed citation checks. Ensure summaries express actual state changes and avoid guessed causes.
6. Review [evidence.py](../pipeline/evidence.py) for marker priorities and [common.py](../pipeline/reviewers/common.py) for technical metadata filtering. Update the README, tests and credits.

## Example event

```json
{"start_s":0.0,"end_s":0.2,"before":{"gems":0},"after":{"gems":1},"decision":{"choice":"right_fire"},"markers":[{"kind":"reward","time_s":0.16,"before":{"gems":0},"after":{"gems":1}}]}
```

Use finite timestamps with start strictly before end. The event must fit the recording. Marker time must be at or after start and strictly before end. Use an empty markers array for ordinary play. The example establishes a change in gems during the action. It does not prove that firing caused the pickup.

## Acceptance checks

- Run the local check, then verify a live action with your own account.
- Record two short sessions. Check the first frame, terminal state, event times and video playback.
- Extract a bundle. Confirm that times match the MP4, repeated trajectories are flagged and the event index is nonempty.
- Test both reviewers with mocked requests. Verify that invalid citations fail before replacing any existing report. Check factual statements manually against the game after a live review.
