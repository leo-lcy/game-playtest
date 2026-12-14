"""Review timestamped evidence images with DeepSeek."""
import getpass
import json
import os
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from .facts import evidence_index, render
from .common import RUBRIC, asset, describe, gameplay_intro, gameplay_event, gameplay_state


def judge_deepseek(directory, model, intro=None, image=None):
    bundle = json.loads((directory / "bundle.json").read_text())
    key = os.environ.get("DEEPSEEK_API_KEY", "").strip() or getpass.getpass("DeepSeek API key: ").strip()
    if not key:
        raise ValueError("DeepSeek API key required")
    auth = {"Authorization": f"Bearer {key}"}
    try:
        with urlopen(Request("https://api.deepseek.com/models", headers=auth), timeout=15) as response:
            response.read()
    except HTTPError as error:
        if error.code == 401:
            raise ValueError("DeepSeek rejected the key (401). Retry judge with the existing bundle.") from None
        raise RuntimeError(f"DeepSeek authorization failed (HTTP {error.code})") from None
    facts, refs = evidence_index(directory, bundle)
    context = gameplay_intro((intro or directory / "intro.txt").read_text(encoding="utf-8"))
    image_path = image or directory / "intro.jpg"
    mime = "image/png" if image_path.suffix.lower() == ".png" else "image/jpeg"
    content = [{"type":"text","text":f"Game introduction: {context}\n{facts}"}, asset(image_path, mime)]
    for run in bundle["runs"]:
        run_dir = directory / run["id"]
        windows = json.loads((run_dir / "evidence/windows.json").read_text())
        content.append({"type":"text","text":describe(run)})
        for window in windows:
            event = window["event"]
            details = gameplay_event(event)
            details.update(kind=window["kind"], marker=gameplay_state(window["marker"]))
            content.append({"type":"text","text":"Evidence window: " + json.dumps(details, ensure_ascii=False)})
            for item in window["images"]:
                minutes, seconds = divmod(item["time_s"], 60)
                content.append({"type":"text","text":f"{run['id']} at {int(minutes):02d}:{seconds:05.2f}"})
                content.append(asset(run_dir / item["path"], "image/jpeg"))
    content.append({"type": "text", "text": (
        "Write the review now. Judge the appeal of the observed mechanics in isolation. "
        "Do not evaluate footage, coverage, operator results, timing or completion. "
        "Every scored row MUST have a bracketed ID from the index in its evidence cell. "
        "Example format: | Feedback and feel | 4 | [ID] visible effect | why it matters |. "
        "Use N/A if there is no support. Do not discuss missing features. "
        "Use the actor, action and result from the indexed entry exactly. "
        "Keep under 430 words. No literal timestamps."
    )})
    body = json.dumps({"model":model, "messages":[{"role":"system","content":RUBRIC + " Compare runs, cite event IDs, and distinguish recurring findings from one-off observations. Identical runs do not add independent gameplay coverage."},
                      {"role":"user","content":content}], "max_tokens":4096, "thinking":{"type":"disabled"}}).encode()
    if len(body) >= 48 * 1024 * 1024:
        raise ValueError("Request too large. Reduce image size or clip length.")
    request = Request("https://api.deepseek.com/chat/completions", data=body,
                      headers={"Content-Type":"application/json","Authorization":f"Bearer {key}"})
    try:
        with urlopen(request, timeout=120) as response:
            result = json.load(response)
    except HTTPError as error:
        raise RuntimeError(f"DeepSeek review failed (HTTP {error.code})") from None
    choice = result["choices"][0]
    report = choice["message"].get("content")
    if choice.get("finish_reason") != "stop" or not report or not report.strip():
        raise ValueError("Incomplete DeepSeek review")
    (directory / "report-deepseek.md").write_text(render(report, refs).strip()+"\n",encoding="utf-8")


