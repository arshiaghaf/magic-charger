"""Keep potentially destructive probes isolated from completed solver work."""
import json
import subprocess


def solver_finished(log):
    if not log.exists():
        return False
    try:
        events = [json.loads(line) for line in log.read_text().splitlines() if line.startswith("{")]
        return bool(events) and events[-1]["type"] == "turn.completed"
    except (ValueError, TypeError, KeyError):
        return False


def score_copy(out, slot, source, commit, patch, score):
    checkout = out / f"{slot}-score"
    records = out / f"{slot}-log"
    if checkout.exists() or records.exists():
        archive = out / f"interrupted-score-{slot}"
        # A second interruption ends this cohort. Never destroy probe evidence.
        archive.mkdir()
        for partial in (checkout, records):
            if partial.exists():
                partial.rename(archive / partial.name)
    subprocess.run(["git", "clone", "-q", "--no-local", str(source), str(checkout)], check=True)
    subprocess.run(["git", "-C", str(checkout), "remote", "remove", "origin"], check=True)
    subprocess.run(["git", "-C", str(checkout), "checkout", "-q", "--detach", commit], check=True)
    if patch:
        subprocess.run(["git", "-C", str(checkout), "apply", "--binary", "-"], input=patch, check=True)
    return score(checkout, records, commit)
