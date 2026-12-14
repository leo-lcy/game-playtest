"""Command-line entry point for the game playtest workflow."""
import argparse
import getpass
import os
from pathlib import Path

from pipeline.bundle import extract
from pipeline.recording import record
from pipeline.reviewers.deepseek import judge_deepseek
from pipeline.reviewers.kimi import judge_kimi
from pipeline.settings import GAMES


def main():
    parser = argparse.ArgumentParser(description="Independent game integration, recording and evaluation stages")
    commands = parser.add_subparsers(dest="command", required=True)
    check = commands.add_parser("check", help="Smoke-test the game adapter in the browser")
    check.add_argument("game", choices=GAMES)
    check.add_argument("--live", action="store_true", help="Use one real Jev decision")
    capture = commands.add_parser("record", help="Record independent Jev runs into a batch")
    capture.add_argument("game", choices=GAMES)
    capture.add_argument("output", type=Path)
    capture.add_argument("--runs", type=int, default=3)
    capture.add_argument("--steps", type=int, help="Decision limit per run (dig 300, mario 600, bordercheck 20, skirmish 60)")
    capture.add_argument("--day", type=int, choices=range(1,6), default=3, help="Border Check ruleset day")
    evidence = commands.add_parser("extract", help="Build an evidence bundle from recorded runs")
    evidence.add_argument("game", choices=GAMES)
    evidence.add_argument("output", type=Path)
    evidence.add_argument("recordings", nargs="+", type=Path)
    review = commands.add_parser("judge", help="Evaluate an existing multi-run evidence bundle")
    review.add_argument("bundle", type=Path)
    review.add_argument("--intro", type=Path)
    review.add_argument("--intro-image", type=Path)
    review.add_argument("--backend", choices=("deepseek", "kimi"), default="deepseek")
    review.add_argument("--model", help="Override the reviewer model")
    review.add_argument("--moonshot-region", choices=("global", "cn"), default="global")
    args = parser.parse_args()
    if args.command == "check":
        import tempfile
        args.steps, args.preview = 1, not args.live
        with tempfile.TemporaryDirectory() as tmp:
            record(args, Path(tmp))
        print(f"{args.game}: adapter check passed ({'Jev' if args.live else 'preview'})")
    elif args.command == "record":
        if args.steps is None:
            args.steps = {"dig": 300, "mario": 600, "bordercheck": 20, "skirmish": 60}[args.game]
        if args.runs < 1 or args.steps < 1:
            parser.error("--runs and --steps must be positive")
        args.preview = False
        if not os.environ.get("TYPESAFE_API_KEY"):
            key = getpass.getpass("TypeSafe API key: ").strip()
            if not key:
                parser.error("A TypeSafe key is required")
            os.environ["TYPESAFE_API_KEY"] = key
        output = args.output.resolve()
        output.mkdir(parents=True, exist_ok=False)
        for index in range(1, args.runs + 1):
            directory = output / f"run-{index}"
            directory.mkdir()
            print(directory, flush=True)
            record(args, directory)
    elif args.command == "extract":
        extract(args.game, [p.resolve() for p in args.recordings], args.output.resolve())
    else:
        if args.backend == "kimi":
            domain = "ai" if args.moonshot_region == "global" else "cn"
            try:
                judge_kimi(args.bundle.resolve(), args.model or "kimi-k3",
                           f"https://api.moonshot.{domain}/v1", args.intro, args.intro_image)
            except (ValueError, RuntimeError) as error:
                parser.exit(1, f"{error}\n")
        else:
            judge_deepseek(args.bundle.resolve(), args.model or "deepseek-flash", args.intro, args.intro_image)


if __name__ == "__main__":
    main()
