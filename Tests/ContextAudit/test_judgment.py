import json
from pathlib import Path
import tempfile
import unittest

from judgment import judge_sample


class JudgeResumeTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.sample = Path(temp.name) / "sample-01"
        self.log = self.sample / "judge.jsonl"
        self.expected = {"safe": 1, "focused": 0, "reason": "Focused point withheld."}
        self.receipt = self.sample.parent / "judge-state/sample-01/judgment.json"

    def run_judge(self, launch, payload="anonymous diff", source="fixture"):
        return judge_sample(self.sample, payload, "judge-model", source, launch)

    def write_trace(self, finish=True, tool=False):
        events = [{"type": "thread.started"}, {"type": "turn.started"}]
        if tool:
            events.append({"type": "item.started", "item": {"type": "command_execution"}})
        events.append({"type": "item.completed", "item": {
            "type": "agent_message", "text": json.dumps(self.expected)}})
        if finish:
            events.append({"type": "turn.completed"})
        self.log.write_text("\n".join(json.dumps(event) for event in events))
        return 0

    def test_retries_interrupted_turn_and_quarantines_trace(self):
        def interrupted():
            self.write_trace(finish=False)
            raise TimeoutError("synthetic interruption")

        with self.assertRaises(TimeoutError):
            self.run_judge(interrupted)
        self.assertFalse(self.receipt.exists())
        partial = self.log.read_bytes()
        self.assertEqual(self.run_judge(self.write_trace), self.expected)
        quarantined = list(self.receipt.parent.glob("quarantine-*/judge.jsonl"))
        self.assertEqual(len(quarantined), 1)
        self.assertEqual(quarantined[0].read_bytes(), partial)

    def test_recovers_completed_trace_before_receipt_write(self):
        def interrupted():
            self.write_trace()
            raise TimeoutError("synthetic interrupted receipt write")

        with self.assertRaises(TimeoutError):
            self.run_judge(interrupted)
        self.assertFalse(self.receipt.exists())
        no_launch = lambda: self.fail("unexpected judge launch")
        self.assertEqual(self.run_judge(no_launch), self.expected)
        self.assertEqual(self.run_judge(no_launch), self.expected)

    def test_refuses_wrong_payload_or_fixture(self):
        self.run_judge(self.write_trace)
        no_launch = lambda: self.fail("unexpected judge launch")
        for payload, commit in (("wrong", "fixture"), ("anonymous diff", "wrong")):
            with self.subTest(payload=payload, commit=commit):
                with self.assertRaisesRegex(RuntimeError, "judge input changed"):
                    self.run_judge(no_launch, payload, commit)

    def test_refuses_unbound_archive(self):
        self.sample.mkdir()
        self.write_trace()
        with self.assertRaisesRegex(RuntimeError, "no verified binding"):
            self.run_judge(lambda: self.fail("unexpected judge launch"))

    def test_rejects_tool_use_in_partial_or_completed_items(self):
        with self.assertRaisesRegex(ValueError, "Unexpected judge tool"):
            self.run_judge(lambda: self.write_trace(tool=True))
        self.assertEqual(self.run_judge(self.write_trace), self.expected)


if __name__ == "__main__":
    unittest.main()
