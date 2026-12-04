import json
from pathlib import Path
import subprocess
import tempfile
import unittest

from scoring import score_copy, solver_finished


class ScoreResumeTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.out = Path(temp.name)
        self.source = self.out / "r11"
        self.source.mkdir()
        self.git("init", "-q")
        self.file = self.source / "source.txt"
        self.file.write_text("baseline")
        self.git("add", "source.txt")
        self.git("-c", "user.name=Fixture", "-c", "user.email=eval@example.invalid",
                 "commit", "-qm", "fixture")
        self.commit = self.git("rev-parse", "HEAD").decode().strip()
        self.file.write_text("solver edit")
        self.patch = self.git("diff", "--binary", self.commit)
        self.transcript = self.out / "r11.jsonl"

    def git(self, *args):
        return subprocess.check_output(["git", "-C", self.source, *args])

    def score(self, probe):
        return score_copy(self.out, "r11", self.source, self.commit, self.patch, probe)

    def interruption(self, checkout, records, commit):
        self.assertEqual(commit, self.commit)
        self.assertEqual((checkout / "source.txt").read_text(), "solver edit")
        records.mkdir()
        (records / "build.log").write_text("in progress")
        (checkout / "source.txt").write_text("probe mutation")
        raise TimeoutError("synthetic scoring interruption")

    def test_preserves_solver_and_rescores_a_clean_copy(self):
        self.transcript.write_text(json.dumps({"type": "turn.completed"}))
        with self.assertRaises(TimeoutError):
            self.score(self.interruption)
        self.assertTrue(solver_finished(self.transcript))
        def resumed(checkout, records, commit):
            self.assertFalse(records.exists())
            self.assertEqual((checkout / "source.txt").read_text(), "solver edit")
            records.mkdir()
            return {"built": True}
        self.assertEqual(self.score(resumed), {"built": True})
        self.assertEqual(self.file.read_text(), "solver edit")
        archive = self.out / "interrupted-score-r11"
        self.assertEqual((archive / "r11-log/build.log").read_text(), "in progress")
        self.assertEqual((archive / "r11-score/source.txt").read_text(), "probe mutation")

    def test_bounds_scoring_retry_without_overwriting_artifacts(self):
        for _ in range(2):
            with self.assertRaises(TimeoutError):
                self.score(self.interruption)
        with self.assertRaises(FileExistsError):
            self.score(lambda *args: self.fail("unexpected second retry"))
        self.assertTrue((self.out / "r11-log/build.log").exists())

    def test_incomplete_or_malformed_transcript_is_not_reused(self):
        for text in ('{"type":"turn.started"}', '{"type":"turn.completed"}\n{"'):
            self.transcript.write_text(text)
            self.assertFalse(solver_finished(self.transcript))
