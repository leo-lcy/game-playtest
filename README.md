# Game Playtest Harness

**Would someone want another round?** This command-line project records an AI agent playing a game and asks two multimodal reviewers to explain what makes a particular interaction satisfying or frustrating for a specific audience.

Jev controls the game. DeepSeek and Kimi can each review the same set of runs independently. Each report pairs a subjective judgment with actions and outcomes from the game log. [Read a sample review](docs/example-review.md) or [jump to installation](#installation).

## Recorded experiments

[Browse the four games, 12 videos and eight reviews](runs/Jev_play_1_20261213_223924/README.md) or [view the 48 ratings](runs/Jev_play_1_20261213_223924/ratings.csv). This repository includes the original gameplay frames, event logs and extracted evidence. The review design evolved during this batch, so the results illustrate the workflow and do not establish which reviewer is more accurate.

## How it works

![Game Playtest Harness pipeline showing Jev interaction, evidence extraction, independent DeepSeek and Kimi reviews, and event verification](docs/figures/architecture.svg)

*Figure 1. Jev interacts with the game through an adapter. DeepSeek reviews selected frames, while Kimi reviews full videos and filtered logs. Both reviewers use the same mechanics notes and event index. The harness checks citations and produces a separate report for each reviewer.*

[Vector PDF](docs/figures/architecture.pdf) · [High-resolution PNG](docs/figures/architecture.png) · [Editable SVG](docs/figures/architecture.svg)

The four commands can run separately. Check an adapter locally, record independent play sessions, extract evidence, then judge the same bundle with either or both reviewers. A new review can reuse existing recordings.

## Supported games

| Game ID | Interaction | Default decisions per run | Sample boundary |
|---|---|---:|---|
| [dig](docs/mechanics/dig.md) | Steer, fire and control descent with recoil | 300 | First shop, death or budget. Each action advances up to 0.2 seconds. |
| [skirmish](docs/mechanics/skirmish.md) | Position a squad and choose targets | 60 | Battle end or budget. Includes opponent responses. |
| [bordercheck](docs/mechanics/bordercheck.md) | Check documents against entry rules | 20 | A fixed number of stamp decisions. Select a day with `--day 1` through `--day 5`. Default is 3. |
| [mario](docs/mechanics/mario.md) | Navigate World 1-1 with movement and jumps | 600 | Death, level end or budget. Eight NES frames per decision. Requires optional installation. |

## Installation

Use Python 3.11–3.13, Node.js 20 or later, npm and Google Chrome. The Godot web builds are included. Run these commands from the project root in a POSIX shell.

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements.txt
npm ci
python -m unittest discover -s tests
python playtest.py check dig
```

These checks need no API keys. The adapter check makes one local decision, encodes a temporary video and removes the temporary directory. Set `CHROME_BIN` to the Chrome executable if discovery fails. To watch a local simulation, run `python adapters/dig/serve.py --preview --open`. Stop it with Ctrl+C. On Windows, use the interpreter in `.venv/Scripts` and pass run directories explicitly.

### Optional Mario integration

In a Python 3.13 environment, install the pinned [TypeSafe Mario dependency](adapters/mario/requirements.txt) with `python -m pip install -r adapters/mario/requirements.txt`. If that environment is separate, set `MARIO_PYTHON` to its interpreter path. Run `python playtest.py check mario`. The harness uses the upstream policy and state parser with a synchronous capture loop. The distribution includes no ROM or upstream Mario source.

## Quick start

Use your own credentials. The CLI prompts privately if a required key is missing. It does not load a .env file. Live requests can incur charges. Check provider access and pricing before recording.

| Stage | Environment variable | Data sent |
|---|---|---|
| Live Jev play | `TYPESAFE_API_KEY` | Adapter observations, recent context and available actions |
| DeepSeek review | `DEEPSEEK_API_KEY` | Introduction, selected images, event details, rules and event index |
| Kimi review | `MOONSHOT_API_KEY` | Complete videos, filtered timelines, introduction, rules and event index |

Try a small two-run pilot. The first two commands require fresh output directories. The last two commands are independent.

```sh
python playtest.py record dig runs/pilot --runs 2 --steps 30
python playtest.py extract dig runs/pilot-evidence runs/pilot/run-1 runs/pilot/run-2
python playtest.py judge runs/pilot-evidence --backend deepseek
python playtest.py judge runs/pilot-evidence --backend kimi
```

For a mainland Moonshot account, append `--moonshot-region cn` to the Kimi command. The default is global. Use `--model` to select a compatible model available to your account. See [running experiments](docs/experiments.md) for a full batch, recovery steps and privacy notes.

## Evaluation method

The review asks which audience might enjoy the observed mechanics and why. A reviewer chooses **Yes**, **No**, **Mixed** or **Insufficient evidence**. Mixed requires competing effects for the same audience. For example, exposing a fragile unit to land a multi-target attack can create both tactical satisfaction and frustration.

| Dimension | Question |
|---|---|
| Feedback and feel | Can the player connect an action to a visible result? |
| Meaningful choices | Which alternatives change the outcome? |
| Challenge and fairness | Can the player anticipate danger and respond? |
| Mastery potential | What technique would be rewarding to refine? |
| Curiosity and variety | Which different decisions arise within the demonstrated situation? |
| Desire to play again | What would someone willingly try next? |

The [review rubric](docs/rubric.md) uses **1** for overwhelming friction, **2** for friction outweighing the benefit, **3** for balanced effects, **4** for a clear net pleasure and **5** for standout enjoyment supported by distinct interactions. **N/A** marks insufficient evidence. The verdict is a judgment for an audience. Scores are never averaged into a single enjoyment measure.

[GameFlow](https://doi.org/10.1145/1077246.1077253) informs the questions about challenge, skill, control and feedback. The [Player Experience Inventory](https://www.sciencedirect.com/science/article/pii/S1071581919301302) motivates separating observable design consequences from possible psychological experiences. The six ratings are specific to this project. The [human study guide](docs/player-study.md) describes a separate way to collect player feedback.

### How evidence is checked

1. Extraction selects ordinary play and marked events. It flags exact repeats of the before-state, chosen action and after-state sequence. Duplicate sequences share coverage even when the recordings are separate files.
2. The reviewer receives game rules and indexed action intervals. The index skips repeated traces and includes selected windows and marked events, plus all Skirmish actions. Rules describe what can happen. Logs describe what occurred.
3. The renderer checks recognized event IDs and six rating rows. It replaces the table's evidence cells with logged actions, outcomes and local time intervals. The reviewer supplies the interpretation. A failed reference check leaves the previous report in place.

| Reviewer | Default model | Media | File in the evidence directory |
|---|---|---|---|
| DeepSeek | `deepseek-flash` | Selected timestamped frames | `report-deepseek.md` |
| Kimi | `kimi-k3` | Separate video uploads, one joint review request | `report-kimi.md` |

## Limitations

The system predicts appeal. Only human participants can report their enjoyment. A correct timestamp can still accompany a mistaken visual interpretation. Check important claims against the video and mechanics notes. An observed hit alone cannot prove damage was unavoidable. Silence, missing content and a failed attempt provide no basis for judging sound design, overall variety or fairness.

Recordings exclude API waits. Turn-based frame holds, frozen timers and sampled controls change perceived timing. Use timestamps to locate actions only. Reviewers receive different media, so a disagreement can reflect both the model and the evidence format.

## Project map

- [playtest.py](playtest.py) dispatches the four stages.
- [adapters](adapters) contains the game integrations. See [adding a game](docs/adding-a-game.md).
- [pipeline](pipeline) handles capture, encoding, selection and bundle assembly.
- [Reviewers](pipeline/reviewers) prepare model inputs and [resolve event citations](pipeline/reviewers/facts.py).
- [Tests](tests) exercise mocked requests and local evidence checks.
