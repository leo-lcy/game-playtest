"""Select short, timestamped evidence windows from a game-independent event log."""
import math

MAX_WINDOWS = 7
IMPORTANCE = {"end": 5, "damage": 4, "shop": 4, "reward": 3, "turn_change": 2,
              "fire_input_started": 1}


def select_windows(events, fps, total):
    if fps <= 0 or total < 1 or not events:
        raise ValueError("Evidence requires a nonempty timed recording and event log")

    def frame(time):
        return min(total - 1, max(0, round(time * fps)))

    candidates = []
    for index, event in enumerate(events):
        start, end = event["start_s"], event["end_s"]
        if not (math.isfinite(start) and math.isfinite(end) and 0 <= start < end <= total / fps + 0.001):
            raise ValueError("Invalid event time interval")
        for marker in event.get("markers", []):
            time = marker["time_s"]
            if not start <= time < end:
                raise ValueError("Marker lies outside its action interval")
            candidates.append((index, marker))
    candidates.sort(key=lambda pair: -IMPORTANCE.get(pair[1]["kind"], 2))
    ordinary = [i for i, e in enumerate(events) if not e.get("markers")]
    baseline = ordinary or list(range(len(events)))
    picks = [(baseline[0], None), (baseline[len(baseline) // 2], None), (baseline[-1], None)]
    selected_types = set()
    used = set()
    for unique in (True, False):
        for index, marker in candidates:
            kind = marker["kind"]
            if index in used or (unique and kind in selected_types):
                continue
            if len(picks) >= MAX_WINDOWS:
                break
            picks.append((index, marker))
            used.add(index)
            selected_types.add(kind)
    windows = []
    seen = set()
    for index, marker in sorted(picks, key=lambda pair: pair[0]):
        event = events[index]
        start = frame(event["start_s"])
        end = max(start, min(total - 1, math.ceil(event["end_s"] * fps - 1e-6) - 1))
        anchor = frame(marker["time_s"]) if marker else (start + end) // 2
        indices = sorted({max(0, start - 1), (start + anchor) // 2, anchor,
                          min(total - 1, max(end, anchor + 2))})
        key = (index, marker["kind"] if marker else None)
        if key in seen:
            continue
        seen.add(key)
        windows.append({"kind": marker["kind"] if marker else "context", "frames": indices,
                        "event": event, "marker": marker})
    return windows
