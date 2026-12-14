"""Shared review rubric and image encoding."""
import base64
import json

from pathlib import Path

RUBRIC = (Path(__file__).resolve().parents[2] / "docs/rubric.md").read_text(encoding="utf-8")


# Older evidence bundles include capture notes in the gameplay introduction.
CAPTURE_NOTES = (
    "The synchronous NES runner advances eight frames per decision.",
    "This recording samples one fixed ruleset with the countdown frozen and uses editorial holds for readability.",
    "This capture stops at the first shop or death.",
)


def gameplay_intro(text):
    for note in CAPTURE_NOTES:
        text = text.replace(note, "")
    return text.replace("  ", " ").strip()


def describe(run):
    label = f"Run {run['id']}"
    if run.get("duplicate_of"):
        label += f" (same sequence as {run['duplicate_of']}; count once)"
    return label


def gameplay_state(value):
    if isinstance(value, list):
        return [gameplay_state(item) for item in value]
    if isinstance(value, dict):
        return {k: gameplay_state(v) for k, v in value.items()
                if k not in {"latency_ms", "probabilities", "model", "paused", "revision",
                             "source", "budget", "stop_reason", "fps", "decision"}}
    return value


def gameplay_event(event):
    result = {key: gameplay_state(event[key]) for key in ("start_s", "end_s", "before", "after")}
    result["action"] = event["decision"]["choice"]
    return result


def gameplay_log(path):
    lines = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.strip():
            event = json.loads(line)
            item = gameplay_event(event)
            item["markers"] = gameplay_state(event.get("markers", []))
            # Board snapshots repeat the same grid and unit definitions many times.
            if "terrain" in item["before"] and "units" in item["before"]:
                for side in ("before", "after"):
                    board = item[side]
                    if lines or side == "after":
                        board.pop("terrain", None)
                        if "units" in board:
                            board["units"] = [{k: u[k] for k in ("id", "name", "hp", "xy")}
                                              for u in board["units"]]
                item["markers"] = [{k: m[k] for k in ("kind", "time_s")} for m in item["markers"]]
            lines.append(json.dumps(item, ensure_ascii=False, separators=(",", ":")))
    return "\n".join(lines)


def asset(path, mime):
    encoded = base64.b64encode(path.read_bytes()).decode("ascii")
    return {"type": "image_url", "image_url": {"url": f"data:{mime};base64,{encoded}"}}


