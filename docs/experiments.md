# Running experiments

Start with the [installation checks](../README.md#installation). The commands below use a POSIX shell. Stay in the project root. Supply credentials through a secret manager or the hidden prompts. An interactive prompt only supplies that process. For unattended runs, export the three environment variables in advance.

## One batch across games

The following block uses the default three runs per game and each adapter's default decision budget. It calls both paid reviewers. Set the region to match your Moonshot account. Include Mario only after installing its optional dependencies.

```sh
batch="runs/$(date +%Y%m%d_%H%M%S)"
region=global
(
  set -e
  for game in dig skirmish bordercheck mario
  do
    python playtest.py record "$game" "$batch/$game"
    python playtest.py extract "$game" "$batch/$game-evidence" \
      "$batch/$game/run-1" "$batch/$game/run-2" "$batch/$game/run-3"
    python playtest.py judge "$batch/$game-evidence" --backend deepseek
    python playtest.py judge "$batch/$game-evidence" --backend kimi --moonshot-region "$region"
  done
)
```

This loop stops at the first failure. To check live connectivity separately, use `python playtest.py check dig --live`. For different scenarios, select a Border Check day with `--day` or adjust the decision limit with `--steps` on the record command. Compare like scenarios and document any changes.

## Files to keep together

```text
runs/<batch>/
  dig/
    run-1/
      playtest.mp4
      capture.json
      events.jsonl
      intro.txt
      intro.jpg
      frames/
      evidence/
    run-2/
    run-3/
  dig-evidence/
    bundle.json
    intro.txt
    intro.jpg
    run-1/
      events.jsonl
      evidence/
        windows.json
        001.jpg
    run-2/
    run-3/
    report-deepseek.md
    report-kimi.md
```

Extraction requires at least two distinct live run directories for one game. It writes selected frames to each run and copies them into the bundle. Bundle IDs follow input order. Keep the game and evidence directories as siblings so relative video paths resolve. For a portable review archive, retain the bundle and each referenced MP4. Keep capture metadata, event logs and introductions for re-extraction. Raw frames and server logs are unnecessary for review.

## Repeat a review

Set `batch` to the existing directory. This command uses the same underlying evidence and replaces only the Kimi report on success.

```sh
python playtest.py judge "$batch/dig-evidence" --backend kimi --moonshot-region cn
```

The default DeepSeek backend accepts an optional `--intro` text file and `--intro-image` PNG or JPEG. Kimi also accepts both overrides. Use a neutral introduction. Save previous reports separately before comparing prompt versions. For reproducibility, record the model ID, date, prompt version, scenario and run order. A later model response can differ on identical inputs.

## Recovery

| Symptom | What to do |
|---|---|
| Output path already exists | Choose a fresh record or extract destination. Keep completed runs. |
| Recording interrupted | Check for a readable MP4, capture.json with source jev and a complete events.jsonl. Record replacement runs in a fresh directory with `--runs 1`. Pass the complete directories explicitly to extract. |
| Browser unavailable | Install Chrome or set CHROME_BIN. Run the local check again. |
| HTTP 401 | Check the selected provider, key and Moonshot region. An exported variable takes precedence over a prompt. |
| HTTP 429 | Check quota, balance and rate limits. Retry the affected judge after the underlying issue is resolved. |
| Kimi video missing | Restore the relative path in bundle.json by moving the game and evidence folders together. |
| Context or payload too large | Use a smaller matched set of at least two runs in a fresh bundle. Disclose the change if comparing results. |
| Missing citations or rating rows | Inspect the error and rerun the affected judge. An existing report may be from a previous invocation. |

## Privacy

Only review trusted bundles and media you have permission to upload. Kimi uploads each video separately and the harness does not delete remote files. Review inputs filter technical fields, while local raw logs retain model metadata and can contain in-game text. Inspect recordings, introductions and logs before sharing. Exclude credentials, local environments, caches and personal paths from distributions.
