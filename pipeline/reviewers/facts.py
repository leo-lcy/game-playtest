"""Bind review citations to measured action intervals in the evidence bundle."""
import json
import re
from pathlib import Path


class EventIndex(dict):
    def __init__(self):
        super().__init__()
        self.facts = {}


def summarize(game, e):
    a, b = e["before"], e["after"]
    action = e["decision"]["choice"]
    if game == "skirmish":
        if "units" not in b:
            return "End turn: battle ends"
        units = {u["id"]: u for u in b["units"]}
        changes = []
        for u in a["units"]:
            v = units.get(u["id"], {})
            if v.get("hp", 0) != u["hp"]:
                changes.append(f"{u['name']} at {u['xy']} HP {u['hp']} to {v.get('hp', 0)}")
        if action.startswith("attack_"):
            action = a["status"].split(" for ")[-1].split(",")[0].rstrip(".") + " attacks " + action[7:].replace("_", ",")
        if action.startswith("move_"):
            who = int(action.split("_")[1])
            action = next((u["name"] for u in a["units"] if u["id"] == who), "") + " moves to " + ",".join(action.split("_")[2:])
        if action == "end":
            action = "End turn, enemy response"
        return "; ".join([action] + changes)
    if game == "bordercheck":
        desk = a["desk"]
        return " ".join([desk["traveler"].replace("\n", " "), desk["notice"].replace("\n", " "),
                         action, b["feedback"]])
    fields = ("hp", "gems", "phase") if game == "dig" else ("dead", "clear")
    changes = [f"{k} {a.get(k)} to {b.get(k)}" for k in fields if a.get(k) != b.get(k)]
    if game == "mario":
        changes = [k.replace("dead", "Death").replace("clear", "Level clear")
                   for k in fields if b.get(k) and not a.get(k)]
    if game == "dig":
        changes = [v.replace("hp ", "HP ") for v in changes]
    return "; ".join([action.replace("_", " + ")] + changes)


def clock(sec):
    minutes, hundredths = divmod(int(sec * 100 + 0.5), 6000)
    return f"{minutes:02}:{hundredths / 100:05.2f}"


def evidence_index(directory, bundle):
    game = bundle.get("game")
    if game not in {"mario", "bordercheck", "dig", "skirmish"}:
        return "", {}
    rules = (Path(__file__).resolve().parents[2] / "docs/mechanics" / (game + ".md")).read_text()
    notes = [rules, "Event index (action intervals, seconds from each video's start):"]
    refs = EventIndex()
    for i, run in enumerate(bundle["runs"], 1):
        if run.get("duplicate_of"):
            continue
        folder = directory / run["id"]
        windows = json.loads((folder / "evidence/windows.json").read_text())
        log = folder / "events.jsonl"
        if not log.exists():
            log = (directory / run["video"]).with_name("events.jsonl")
        events = [json.loads(line) for line in log.read_text().splitlines() if line.strip()]
        selected = {w["event"]["start_s"] for w in windows}
        for j, event in enumerate(events, 1):
            start, end = event["start_s"], event["end_s"]
            if not 0 <= start < end <= run["duration"] + 0.001:
                raise ValueError("Event outside recording")
            if start not in selected and not event.get("markers") and game != "skirmish":
                continue
            key = f"R{i}E{j}"
            refs[key] = f"{run['id']} {clock(start)}–{clock(end)}"
            refs.facts[key] = summarize(game, event)
            notes.append(f"[{key}] {run['id']} {start:.3f}-{end:.3f} {refs.facts[key]}")
    return "\n".join(notes), refs


def render(report, refs):
    if not refs:
        return report
    pattern = r"\[(R\d+E\d+)\]"
    ids = re.findall(pattern, report)
    if not ids or set(ids) - refs.keys():
        raise ValueError("Review contains missing or invalid event references")
    rows = [line.strip().strip("|").split("|") for line in report.splitlines() if "|" in line]
    rated = [row for row in rows if len(row) == 4 and row[1].strip().strip("*") in ("1","2","3","4","5","N/A")]
    if len(rated) != 6 or any(not re.search(pattern, row[2]+row[3]) and "N/A" not in row[1] for row in rated):
        raise ValueError("Expected six dimensions with evidence for each rating")
    if isinstance(refs, EventIndex):
        lines = []
        for line in report.splitlines():
            cells = line.strip().strip("|").split("|")
            if cells in rated:
                keys = list(dict.fromkeys(re.findall(pattern, cells[2] + cells[3])))
                cells[2] = "<br>".join(
                    f"{refs.facts[k].replace('|', '/')} ({refs[k]})" for k in keys
                ) or "No verified event"
                line = "| " + " | ".join(c.strip() for c in cells) + " |"
            lines.append(line)
        report = "\n".join(lines)
    return re.sub(pattern, lambda m: "(" + refs[m[1]] + ")", report)
