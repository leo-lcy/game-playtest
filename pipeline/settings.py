"""Project paths and supported game adapters."""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GAMES = {
    "mario": (ROOT / "adapters/mario", "Move and jump through World 1-1. Avoid hazards and reach the flag."),
    "bordercheck": (ROOT / "adapters/bordercheck", "Read the posted rules and the presented papers. Approve or deny each traveler."),
    "dig": (ROOT / "adapters/dig", "Control the diver with Left/Right and Space. Shoot downward to break blocks and use recoil to change your fall. Descend, avoid damage, collect gems and reach shops."),
    "skirmish": (ROOT / "adapters/skirmish", "Command a squad on a grid. Move units, attack a reachable enemy, use cover, avoid hazards and end the turn. Defeat the opposing squad. Enemies act after End turn."),
}
