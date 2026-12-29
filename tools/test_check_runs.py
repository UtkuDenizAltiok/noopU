"""Review default is read-only and conservative about missing or failed jobs."""

from pathlib import Path
import runpy
import unittest

tool = runpy.run_path(str(Path(__file__).with_name("check-runs.py")))


class RunChecks(unittest.TestCase):
    def test_empty_steps_alone_are_insufficient(self):
        classify = tool["failure"]
        job = dict(steps=[], conclusion="cancelled", runner_name=None)
        notice = [{"message": "The job was not acquired by Runner of type hosted."}]
        self.assertEqual(classify(job, notice), "no runner")
        self.assertEqual(classify(job, []), "inspect")
        self.assertEqual(classify(dict(job, runner_name="Mac"), notice), "inspect")
        self.assertEqual(classify(dict(job, steps=[dict(conclusion="failure")]), notice), "step failed")
        self.assertEqual(classify(dict(job, steps=[dict(conclusion="cancelled")]), notice), "inspect")

    def test_missing_pending_cancelled_and_failed_jobs_cannot_pass(self):
        status = tool["outcome"]
        run = dict(name="Packages", status="completed", conclusion="success")
        self.assertEqual(status([], []), "missing")
        self.assertEqual(status([run], ["Build"]), "missing")
        self.assertEqual(status([run, dict(run, status="queued", conclusion=None)], []), "running")
        for result in ("cancelled", "failure", "skipped", "timed_out"):
            self.assertEqual(status([run, dict(run, conclusion=result)], []), "attention")
        self.assertEqual(status([run], ["Packages"]), "passed")


if __name__ == "__main__":
    unittest.main()
