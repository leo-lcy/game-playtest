"""Capture hook for the original synchronous Mario runner."""
import json
from pathlib import Path
import sys

import pygame

from typesafe_mario.policy import HeuristicPolicy, TypeSafePolicy
from session import play

FPS = 60


def view(snapshot):
    return {key: getattr(snapshot, key) for key in ("x", "y", "lives", "time_left", "dead", "clear")}


class Recorder:
    def __init__(self, output):
        self.output = output
        self.frames = 0
        self.completed = 0
        self.phase = "playing"

    def begin(self, snapshot, decision):
        self.before = view(snapshot)
        self.decision = decision
        self.start = self.frames

    def frame(self, frame):
        self.frames += 1
        pygame.image.save(pygame.surfarray.make_surface(frame.swapaxes(0, 1)),
                          str(self.output / "frames" / f"{self.frames:06d}.jpg"))

    def end(self, snapshot, stopped):
        after = view(snapshot)
        markers = []
        if stopped or after["dead"] or after["clear"]:
            self.phase = "clear" if after["clear"] else "dead" if after["dead"] else "end"
            markers.append({"kind": "end", "time_s": (self.frames - 1) / FPS,
                            "before": self.before, "after": after})
        event = {"start_s": self.start / FPS, "end_s": self.frames / FPS,
                 "before": self.before, "after": after, "markers": markers,
                 "decision": {"choice": self.decision.action.value, "latency_ms": self.decision.latency_ms,
                              "probabilities": dict(self.decision.probabilities)}}
        with (self.output / "events.jsonl").open("a") as log:
            log.write(json.dumps(event) + "\n")
        self.completed += 1


def main():
    directory, steps, mode = sys.argv[1:]
    output = Path(directory)
    recorder = Recorder(output)
    play(HeuristicPolicy() if mode == "preview" else TypeSafePolicy(), recorder, int(steps))
    (output / "capture.json").write_text(json.dumps({
        "frames": recorder.frames, "fps": FPS, "completed": recorder.completed,
        "phase": recorder.phase, "adapter": "mario",
        "stop_reason": "decision_limit" if recorder.phase == "playing" and recorder.completed == int(steps) else recorder.phase,
    }))


if __name__ == "__main__":
    main()
