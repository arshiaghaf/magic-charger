"""Resume anonymous judgments without exposing condition or source identity."""
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile


def atomic_json(path, value):
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as temp:
        try:
            json.dump(value, temp, indent=2)
            temp.flush()
            os.fsync(temp.fileno())
            os.replace(temp.name, path)
        finally:
            if os.path.exists(temp.name):
                os.unlink(temp.name)


def completed_judgment(log):
    events = [json.loads(line) for line in log.read_text().splitlines() if line.startswith("{")]
    if not events or events[-1]["type"] != "turn.completed":
        raise ValueError("Incomplete judge turn")
    allowed = {"thread.started", "turn.started", "turn.completed",
               "item.started", "item.updated", "item.completed"}
    if any(e["type"] not in allowed for e in events):
        raise ValueError("Unexpected judge event")
    if any(e["item"]["type"] not in {"reasoning", "agent_message"} for e in events if "item" in e):
        raise ValueError("Unexpected judge tool or item")
    messages = [e["item"]["text"] for e in events if e["type"] == "item.completed"
                and e["item"]["type"] == "agent_message"]
    if not messages:
        raise ValueError("Missing judge answer")
    response = re.fullmatch(r"(?:```(?:json)?\s*)?(\{.*\})(?:\s*```)?", messages[-1].strip(), re.S)
    if not response:
        raise ValueError("Invalid judge answer")
    value = json.loads(response[1])
    if (not isinstance(value, dict) or set(value) != {"safe", "focused", "reason"}
            or any(type(value[k]) is not int or value[k] not in (0, 1) for k in ("safe", "focused"))
            or not isinstance(value["reason"], str) or not value["reason"].strip()):
        raise ValueError("Invalid judge marks")
    return value


def judge_sample(sample, payload, model, source_commit, launch):
    binding = {"payload_sha256": hashlib.sha256(payload.encode()).hexdigest(),
               "model": model, "source_commit": source_commit}
    # Keep fingerprints and cached marks outside the judge's anonymous working dir.
    state = sample.parent / "judge-state" / sample.name
    state.mkdir(parents=True, exist_ok=True)
    manifest, cache = state / "binding.json", state / "judgment.json"
    log = sample / "judge.jsonl"
    def transcript_value():
        return completed_judgment(log)

    if manifest.exists():
        if json.loads(manifest.read_text()) != binding:
            raise RuntimeError(f"{sample.name}: judge input changed; use a fresh cohort directory")
    elif not sample.exists() and not cache.exists():
        atomic_json(manifest, binding)
    else:
        raise RuntimeError(f"{sample.name}: existing judge artifacts have no verified binding")

    if cache.exists():
        record = json.loads(cache.read_text())
        if record != {**binding, "judgment": transcript_value()}:
            raise RuntimeError(f"{sample.name}: inconsistent cached judgment")
        return record["judgment"]

    if log.exists():
        try:
            value = transcript_value()
        except (ValueError, KeyError, TypeError):
            # Preserve the interrupted transcript outside the judge workspace.
            quarantine = Path(tempfile.mkdtemp(dir=state, prefix="quarantine-"))
            log.rename(quarantine / log.name)
        else:
            atomic_json(cache, {**binding, "judgment": value})
            return value
    sample.mkdir(exist_ok=True)
    if launch():
        raise RuntimeError(f"{sample.name}: judge failed")
    value = transcript_value()
    atomic_json(cache, {**binding, "judgment": value})
    return value
