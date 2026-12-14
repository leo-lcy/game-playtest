import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from pipeline.reviewers.deepseek import judge_deepseek
from pipeline.reviewers.kimi import judge_kimi
from pipeline.reviewers.common import RUBRIC


class ReviewTests(unittest.TestCase):
    def test_shared_rules(self):
        for term in ("English", "API delays", "N/A", "audience", "confidence", "mm:ss"):
            self.assertIn(term, RUBRIC)

    @patch.dict(os.environ, DEEPSEEK_API_KEY="test", MOONSHOT_API_KEY="test")
    @patch("pipeline.reviewers.kimi.Kimi")
    @patch("pipeline.reviewers.deepseek.urlopen")
    def test_both_reviewers_offline(self, opened, client):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "intro.txt").write_text("Demo. The synchronous NES runner advances eight frames per decision.")
            (root / "intro.jpg").write_bytes(b"fixture")
            runs = []
            for name in ("run-1", "run-2"):
                folder = root / name
                (folder / "evidence").mkdir(parents=True)
                event = dict(start_s=0, end_s=1, before={"paused": True}, after={"score": 1},
                             decision=dict(choice="jump", latency_ms=500, probabilities={"jump": 1}))
                window = dict(event=event, kind="reward", marker=None, images=[])
                (folder / "evidence/windows.json").write_text(json.dumps([window]))
                (folder / "events.jsonl").write_text(json.dumps(event))
                (folder / "playtest.mp4").write_bytes(b"fixture")
                runs.append(dict(id=name, duration=2, phase="battle", stop_reason="decision_limit",
                                 video=name + "/playtest.mp4"))
            (root / "bundle.json").write_text(json.dumps(dict(runs=runs)))
            opened.return_value.__enter__.return_value.read.return_value = json.dumps(
                dict(choices=[dict(finish_reason="stop", message=dict(content="Review"))]))
            judge_deepseek(root, "demo")
            messages = json.loads(opened.call_args.args[0].data)["messages"]
            self.assertIn(RUBRIC, messages[0]["content"])
            self.check_payload(messages[1]["content"])
            api = client.return_value
            api.request.return_value = {"data": [{"id": "demo"}]}
            api.review.return_value = "Review"
            judge_kimi(root, "demo", "https://example.invalid")
            api.review.assert_called_once()
            self.assertEqual(api.upload.call_count, 2)
            parts = api.review.call_args.args[1]
            self.assertEqual(sum(part["type"] == "video_url" for part in parts), 2)
            self.assertFalse(list(root.glob("run-*/report-kimi.md")))
            for call in api.review.call_args_list:
                self.assertIn(RUBRIC, call.args[0])
                self.check_payload(call.args[1])
            for path in ("report-deepseek.md", "report-kimi.md"):
                self.assertEqual((root / path).read_text().strip(), "Review")

    def check_payload(self, parts):
        text = str(parts)
        for term in ("decision_limit", "eight frames", "probabilities", "latency_ms", "paused", "duration"):
            self.assertNotIn(term, text)
        for term in ("jump", "score", "run-1", "run-2"):
            self.assertIn(term, text)
