"""Build the review bundle from independent recordings."""
import json
import os
import shutil
import subprocess

from .evidence import select_windows


def evidence_windows(directory, meta):
    import imageio_ffmpeg

    events = [json.loads(line) for line in (directory / "events.jsonl").read_text().splitlines()]
    windows = select_windows(events, meta["fps"], meta["frames"])
    indices = sorted({index for window in windows for index in window["frames"]})
    folder = directory / "evidence"
    folder.mkdir(exist_ok=True)
    selection = "+".join(f"eq(n,{index})" for index in indices)
    subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-y", "-hide_banner", "-loglevel", "error",
                    "-i", str(directory / "playtest.mp4"), "-vf", f"select='{selection}'",
                    "-fps_mode", "vfr", str(folder / "%03d.jpg")], check=True)
    names = {}
    for number, index in enumerate(indices, 1):
        path = folder / f"{number:03d}.jpg"
        if not path.is_file():
            raise ValueError("Missing frame from encoded video")
        names[index] = {"path": str(path.relative_to(directory)), "time_s": index / meta["fps"]}
    for window in windows:
        window["images"] = [names[index] for index in window.pop("frames")]
    (folder / "windows.json").write_text(json.dumps(windows, ensure_ascii=False, indent=2))
    return windows


def extract(game, directories, output):
    if len(set(directories)) < 2 or len(set(directories)) != len(directories):
        raise ValueError("Select at least two distinct runs")
    records = []
    for directory in directories:
        meta = json.loads((directory / "capture.json").read_text())
        if meta["adapter"] != game or meta["source"] != "jev":
            raise ValueError(f"Expected live Jev recordings of the same game at {directory}")
        records.append((directory, meta))
    output.mkdir(parents=True, exist_ok=False)
    runs = []
    seen = {}
    for index, (directory, meta) in enumerate(records, 1):
        windows = evidence_windows(directory, meta)
        target = output / f"run-{index}"
        shutil.copytree(directory / "evidence", target / "evidence")
        shutil.copyfile(directory / "events.jsonl", target / "events.jsonl")
        events = [json.loads(line) for line in (target / "events.jsonl").read_text().splitlines()]
        trajectory = json.dumps([(e["before"], e["decision"]["choice"], e["after"]) for e in events], sort_keys=True)
        previous = seen.setdefault(trajectory, target.name)
        runs.append({"id": target.name, "duration": meta["frames"] / meta["fps"],
                     "phase": meta["phase"], "completed": meta.get("completed", len(events)),
                     "stop_reason": meta.get("stop_reason", meta["phase"]), "day": meta.get("day"),
                     "duplicate_of": previous if previous != target.name else None,
                     "video": os.path.relpath(directory / "playtest.mp4", output)})
    shutil.copyfile(records[0][0] / "intro.txt", output / "intro.txt")
    shutil.copyfile(records[0][0] / "intro.jpg", output / "intro.jpg")
    (output / "bundle.json").write_text(json.dumps({"game": game, "runs": runs}, indent=2))


