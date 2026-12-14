import unittest

from pipeline.reviewers.facts import clock, render, summarize


class FactsTests(unittest.TestCase):
    def test_citations(self):
        text = "| Feedback | 4 | [R1E4] | Promising |\n" * 6
        refs = {"R1E4": "run-1 00:01.50–00:01.80"}
        self.assertIn(refs["R1E4"], render(text, refs))
        for bad in (text.replace("E4", "E8"), text.replace("[R1E4]", ""), text.splitlines()[0]):
            with self.assertRaises(ValueError):
                render(bad, refs)
        self.assertEqual(clock(59.999), "01:00.00")

    def test_terminal_state_without_units(self):
        event = dict(before={}, after={"phase": "end"}, decision={"choice": "end"})
        self.assertIn("end", summarize("skirmish", event))

    def test_actor_and_health(self):
        event = dict(before={"status": "Choose a target for Warden.",
                             "units": [dict(id=4, name="Cultist", hp=3, xy=[3, 3])]},
                     after={"units": []}, decision={"choice": "attack_3_3"})
        line = summarize("skirmish", event)
        self.assertIn("Warden", line)
        self.assertIn("HP 3 to 0", line)

    def test_logged_evidence_replaces_generated_description(self):
        from pipeline.reviewers.facts import EventIndex
        refs = EventIndex()
        refs["R1E4"] = "run-1 00:01.50–00:01.80"
        refs.facts["R1E4"] = "Warden attacks"
        result = render("| Feedback | 4 | [R1E4] wrong actor | Clear |\n" * 6, refs)
        self.assertNotIn("wrong actor", result)
        self.assertIn("Warden attacks", result)
        self.assertIn("Clear", result)
