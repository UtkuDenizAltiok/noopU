#!/usr/bin/env python3
"""Read-only review of GitHub Actions for one main revision. Never dispatch or rerun jobs."""

from collections import Counter
from datetime import datetime
import argparse
import json
import re
import subprocess
import time

REPO = "UtkuDenizAltiok/noopU"


def api(path):
    for attempt in range(3):
        proc = subprocess.run(
            ["gh", "api", "--method", "GET", "repos/" + REPO + "/" + path],
            capture_output=True,
            text=True,
            timeout=65,
        )
        if proc.returncode == 0:
            return json.loads(proc.stdout)
        if attempt < 2:
            time.sleep((2, 8)[attempt])
    raise SystemExit("Read failed. Check access and the run page. No job was changed.")


def failure(job, annotations):
    """Only classify a missing runner if no step has ever started and GitHub says so."""
    if job.get("conclusion") == "skipped":
        return "skipped"
    if (
        job.get("steps") == []
        and not job.get("runner_name")
        and any("not acquired by Runner" in a.get("message", "") for a in annotations)
    ):
        return "no runner"
    if any(step.get("conclusion") == "failure" for step in job.get("steps", [])):
        return "step failed"
    return "inspect"


def runs_at(sha):
    obj = api("actions/runs?branch=main&head_sha=" + sha + "&per_page=100")
    rows = obj["workflow_runs"]
    if len(rows) != obj["total_count"]:
        raise SystemExit("The result is incomplete. Inspect all pages before proceeding.")
    for r in rows:
        if r["head_sha"] != sha or r["head_branch"] != "main":
            raise SystemExit("Run revision mismatch")
    return sorted(rows, key=lambda r: r["id"])


def history(run):
    for n in range(1, run["run_attempt"] + 1):
        link = f"actions/runs/{run['id']}/attempts/{n}"
        attempt = api(link)
        if attempt["head_sha"] != run["head_sha"] or attempt["run_attempt"] != n:
            raise SystemExit("Unexpected run attempt")
        obj = api(link + "/jobs?per_page=100")
        if len(obj["jobs"]) != obj["total_count"]:
            raise SystemExit("Incomplete job list")
        counts = Counter()
        for job in obj["jobs"]:
            if job.get("conclusion") == "success":
                reason = "passed"
            elif job.get("conclusion") == "skipped":
                reason = "skipped"
            else:
                reason = failure(job, api("check-runs/" + str(job["id"]) + "/annotations"))
                print(" ", n, job["name"], reason, job["html_url"], flush=True)
            counts[reason] += 1
        print(" ", run["name"], n, attempt["conclusion"], dict(counts), flush=True)


def outcome(runs, expected):
    if any(r["status"] == "completed" and r["conclusion"] != "success" for r in runs):
        return "attention"
    if not runs or not set(expected).issubset({r["name"] for r in runs}):
        return "missing"
    if any(r["status"] != "completed" for r in runs):
        return "running"
    return "passed"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision", nargs="?", default="HEAD")
    parser.add_argument(
        "--expect", action="append", default=[], help="Required workflow name. Repeat for each."
    )
    parser.add_argument(
        "--attempts", action="store_true", help="Include earlier attempts for repeated or failed runs"
    )
    parser.add_argument(
        "--wait", type=int, default=0, help="Maximum minutes to observe while working on a requested release"
    )
    opt = parser.parse_args()
    sha = subprocess.check_output(
        ["git", "rev-parse", "--verify", "--end-of-options", opt.revision + "^{commit}"], text=True
    ).strip()
    if not re.fullmatch(r"[0-9a-f]{40}", sha) or not 0 <= opt.wait <= 120:
        parser.error("Expected a local commit and 0–120 minutes")
    until = time.monotonic() + opt.wait * 60
    previous = {}
    while True:
        runs = runs_at(sha)
        state = outcome(runs, opt.expect)
        for r in runs:
            status = r["conclusion"] or r["status"]
            key = (r["id"], r["run_attempt"])
            if previous.get(key) != status:
                print(r["id"], r["name"], key[1], status, flush=True)
                previous[key] = status
        left = until - time.monotonic()
        if state in ("attention", "passed") or left <= 0:
            break
        time.sleep(min(45, left))
    print(sha, state, flush=True)
    for r in runs:
        if r["status"] == "completed":
            delta = datetime.fromisoformat(r["updated_at"]) - datetime.fromisoformat(r["created_at"])
            print(r["html_url"], f"{delta.total_seconds() / 60:.1f} minutes")
            if r["conclusion"] != "success" or (opt.attempts and r["run_attempt"] > 1):
                history(r)
    return 0 if state == "passed" else 2


if __name__ == "__main__":
    raise SystemExit(main())
