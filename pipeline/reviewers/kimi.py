"""Review full gameplay videos with Moonshot."""
import getpass
import json
import os
from pathlib import Path

from .facts import evidence_index, render
from .common import RUBRIC, asset, describe, gameplay_intro, gameplay_log
from .moonshot import Kimi


def judge_kimi(directory, model, base_url, intro=None, image=None):
    bundle = json.loads((directory / "bundle.json").read_text())
    facts, refs = evidence_index(directory, bundle)
    context = gameplay_intro((intro or directory / "intro.txt").read_text(encoding="utf-8"))
    sources = []
    for run in bundle["runs"]:
        video = directory / Path(run["video"])
        if not video.is_file() or not video.stat().st_size:
            raise ValueError(f"Missing video at {video}")
        events = directory / run["id"] / "events.jsonl"
        if not events.exists():
            events = video.with_name("events.jsonl")
        sources.append((run, video, gameplay_log(events)))
    key = os.environ.get("MOONSHOT_API_KEY", "").strip() or getpass.getpass("Moonshot API key: ").strip()
    if not key:
        raise ValueError("Moonshot API key required")
    client = Kimi(base_url, key, model)
    available = {item["id"] for item in client.request("/models")["data"]}
    if model not in available:
        visible = ", ".join(sorted(name for name in available if name.startswith("kimi-"))) or "none"
        raise ValueError(f"Model {model} unavailable. Visible models: {visible}")
    content = [{"type": "text", "text": f"Game introduction: {context}\n{facts}"}]
    if image:
        content.append(asset(image, "image/png" if image.suffix.lower() == ".png" else "image/jpeg"))
    for run, video, events in sources:
        run_id = run["id"]
        print(f"Uploading {run_id} ({run['duration']:.2f}s)", flush=True)
        content.extend([
            {"type": "text", "text": describe(run)},
            {"type": "video_url", "video_url": {"url": client.upload(video)}},
            {"type": "text", "text": f"{run_id} action and event log (JSONL):\n" + events},
        ])
    print(f"Reviewing {len(sources)} runs together", flush=True)
    content.append({"type": "text", "text": (
        "Write the review now. Judge the appeal of the observed mechanics in isolation. "
        "Do not evaluate footage, coverage, operator results, timing or completion. "
        "Every scored row MUST have a bracketed ID from the index in its evidence cell. "
        "Example format: | Feedback and feel | 4 | [ID] visible effect | why it matters |. "
        "Use N/A if there is no support. Do not discuss missing features. "
        "Use the actor, action and result from the indexed entry exactly. "
        "Keep under 430 words. No literal timestamps."
    )})
    report = client.review(
        RUBRIC + " Write one integrated cross-run review of all supplied videos and logs. "
        "Each video starts at 00:00. Use event IDs only. Compare recurring "
        "and one-off observations. Repeated trajectories do not add independent coverage.",
        content,
    )
    output = directory / "report-kimi.md"
    output.write_text(render(report, refs).strip() + "\n", encoding="utf-8")
    print(f"Saved {output}")
