"""Run an adapter and encode its captured gameplay."""
import getpass
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

from .settings import GAMES, ROOT


def record(args, directory):
    project, introduction = GAMES[args.game]
    (directory / "intro.txt").write_text(introduction + "\n", encoding="utf-8")
    env = os.environ.copy()
    if not args.preview and not env.get("TYPESAFE_API_KEY"):
        env["TYPESAFE_API_KEY"] = getpass.getpass("TypeSafe API key: ").strip()
        if not env["TYPESAFE_API_KEY"]:
            raise ValueError("A TypeSafe key is required")
    (directory / "frames").mkdir()
    if args.game == "mario":
        python = os.environ.get("MARIO_PYTHON", sys.executable)
        subprocess.run([python, str(project / "record.py"), str(directory), str(args.steps),
                        "preview" if args.preview else "jev"], env=env, check=True)
    else:
        record_browser(args, directory, project, env)
    shutil.copyfile(directory / "frames/000001.jpg", directory / "intro.jpg")
    capture = json.loads((directory / "capture.json").read_text())
    capture["budget"] = args.steps
    if "stop_reason" not in capture:
        phase = capture["phase"]
        capture["stop_reason"] = "decision_limit" if phase in ("descent", "battle") else phase
    import imageio_ffmpeg
    subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-hide_banner", "-loglevel", "error", "-framerate", str(capture["fps"]),
                    "-i", str(directory / "frames/%06d.jpg"), "-vf", "scale=640:360:force_original_aspect_ratio=decrease,pad=640:360:(ow-iw)/2:(oh-ih)/2",
                    "-c:v", "libx264", "-pix_fmt", "yuv420p", str(directory / "playtest.mp4")], check=True)
    capture["source"] = "preview" if args.preview else "jev"
    (directory / "capture.json").write_text(json.dumps(capture, indent=2))


def record_browser(args, directory, project, env):
    cmd = [sys.executable, "-B", "serve.py"]
    if args.preview:
        cmd.append("--preview")
    with (directory / "server.log").open("w+", encoding="utf-8") as log:
        server = subprocess.Popen(cmd, cwd=project, env=env, stdout=log, stderr=log)
        try:
            for _ in range(100):
                match = re.search(r"http://127\.0\.0\.1:\d+", Path(log.name).read_text())
                if match or server.poll() is not None:
                    break
                time.sleep(0.1)
            if not match:
                raise RuntimeError(f"Local server failed. See {log.name}")
            border = args.game == "bordercheck"
            script = "capture_border.cjs" if border else "capture.cjs"
            game_arg = str(getattr(args, "day", 3)) if border else args.game
            subprocess.run(["node", str(ROOT / "pipeline" / script), match[0], str(directory), str(args.steps), game_arg], check=True)
        finally:
            if server.poll() is None:
                server.terminate()
            server.wait()


