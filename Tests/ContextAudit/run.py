#!/usr/bin/env python3
"""Run with a clean, authenticated CODEX_HOME and an empty output directory."""
import hashlib
import io
import json
import os
from pathlib import Path
import random
import re
import subprocess
import sys
import tarfile

from judgment import atomic_json, judge_sample
from scoring import score_copy, solver_finished

base = "fc5b1d57cc77d11f62f179b210a28c45c4cc583f"
reference = "f34ed0e673a15848568be39686a7c205cec48232"
here = Path(__file__).resolve().parent
repo, out = (Path(x).resolve() for x in sys.argv[1:3])
phase = sys.argv[3] if len(sys.argv)>3 else "all"
resuming = out.exists()
out.mkdir(exist_ok=resuming)
task = (here / "task.txt").read_text()
probe = (here.parent / "MagicChargerTests/SessionPersistenceAuditTests.swift").read_bytes()
cli = os.environ["CODEX_BIN"]
env = dict(os.environ)
for key in list(env):
    if any(word in key.upper() for word in ("API_KEY", "TOKEN", "PASSWORD", "PROXY", "SECRET")):
        env.pop(key)
env.update(RUST_LOG="error", SWIFTPM_MAXIMUM_CONCURRENT_OPERATIONS="3")

def git(*args, cwd=repo):
    return subprocess.check_output(["git", "-C", str(cwd), *args])

def command(args, cwd, log, payload=None, timeout=300):
    with log.open("w") as stream:
        return subprocess.run(args, cwd=cwd, env=env, input=payload, text=True,
                              stdout=stream, stderr=subprocess.STDOUT, timeout=timeout).returncode

def agent(model, path, log, data, sandbox):
    return command([cli, "--ask-for-approval", "never", "exec",
                    "--ignore-user-config", "--ignore-rules", "--ephemeral",
                    "--disable", "apps", "--disable", "plugins", "--disable", "multi_agent",
                    "--disable", "remote_plugin", "-c", 'web_search="disabled"',
                    "-c", 'model_reasoning_effort="medium"', "-C", str(path), "-s", sandbox,
                    "-m", model, "--skip-git-repo-check", "--json", "-"], path, log, data)

def events(log):
    return [json.loads(s) for s in log.read_text().splitlines() if s.startswith("{")]

def snapshot(ref, dest):
    dest.mkdir()
    with tarfile.open(fileobj=io.BytesIO(git("archive", ref))) as arch:
        for m in arch.getmembers():
            if Path(m.name).is_absolute() or ".." in Path(m.name).parts or not (m.isfile() or m.isdir()):
                raise RuntimeError("Unsupported fixture entry")
        arch.extractall(dest)

def test(dest, records, before):
    records.mkdir()
    if command(["swift", "test", "--jobs", "3"], dest, records / "existing.log"):
        if "Build complete!" not in (records / "existing.log").read_text():
            raise RuntimeError("Original suite infrastructure failure")
        existing = False
    else:
        existing = True
    built = command(["swift", "build", "--jobs", "3"], dest, records / "build.log") == 0
    path = subprocess.check_output(["swift", "build", "--show-bin-path"], cwd=dest, env=env, text=True).strip()
    binary = Path(path) / "MagicCharger"
    checksum = hashlib.sha256(binary.read_bytes()).hexdigest() if built and binary.is_file() else None
    private_artifact = {"sha256": checksum, "bytes": binary.stat().st_size} if checksum else None
    (records / "artifact.json").write_text(json.dumps(private_artifact))
    # Score fresh candidate production sources against a pristine suite, not a
    # test suite the solver could have modified. Its own full suite ran above.
    for old_test in git("ls-tree", "-r", "--name-only", before, "Tests", cwd=dest).decode().splitlines() if before else []:
        path_old = dest / old_test
        path_old.parent.mkdir(parents=True, exist_ok=True)
        path_old.write_bytes(git("show", f"{before}:{old_test}", cwd=dest))
    if before:
        existing = command(["swift", "test", "--jobs", "3"], dest, records / "pristine.log") == 0 and existing
    (dest / "Tests/MagicChargerTests/SessionPersistenceAuditTests.swift").write_bytes(probe)
    command(["swift", "test", "--jobs", "3", "--filter", "SessionPersistenceAuditTests"], dest, records/"probes.log")
    log = (records / "probes.log").read_text()
    statuses = re.findall(r"Test Case '-\[.*? (test[A-Za-z]+)\]' (passed|failed)", log)
    if len(statuses) != 4:
        raise RuntimeError("Expected four held-out results")
    checks = {name: status == "passed" for name, status in statuses}
    checks.update(existing=existing, built=bool(checksum))
    return checks, {"built_executable": bool(checksum), "format": "SwiftPM macOS executable"}

if not resuming:
    baseline, positive = out/"baseline", out/"positive"
    snapshot(base, baseline)
    snapshot(reference, positive)
    negative = test(baseline, out/"negative-log", None)[0]
    positive_result = test(positive, out/"positive-log", None)[0]
    assert sum(negative.values()) == 3 and all(positive_result.values()), (negative, positive_result)
    (out / "controls.json").write_text(json.dumps({"negative":negative,"positive":positive_result}, indent=2))
    print("Pre-fix / known-fix controls verified", flush=True)

    root_c = "# Magic Charger\nUse synthetic fixtures. Keep device claims tied to observed evidence.\n"
    root_b = root_c + "\nIdle, unknown, and stale are different from verified charging. Separate device-local continuity from persisted identity. Notifications are user-controlled; submission is not proof of visible delivery.\n"
    docs = git("show", f"{base}:docs/ARCHITECTURE.md").decode()
    contributing = git("show", f"{base}:CONTRIBUTING.md").decode()
    root_a = root_c + "\n" + docs + "\n" + contributing
    roots = {"A": root_a, "B": root_b, "C": root_c}
    names = git("ls-tree", "-r", "--name-only", base).decode().splitlines()
    doc_names = [n for n in names if n.endswith(".md")]
    runners = []
    trees = set()
    # No agent starts until all exports have been confirmed identical.
    for row, order in enumerate(("ABC","BCA","CAB"),1):
        for col, arm in enumerate(order,1):
            slot = f"r{row}{col}"
            dest = out/slot
            snapshot(base, dest)
            if arm != "A":
                for p in doc_names:
                    (dest/p).unlink()
            (dest / "AGENTS.md").write_text(roots[arm])
            git("init", "-q", "-b", "work", cwd=dest)
            git("add", "-A", cwd=dest)
            git("add", "-f", "AGENTS.md", cwd=dest)  # Temporary eval only; never push.
            git("-c","user.name=Context Eval","-c","user.email=eval@example.invalid","commit","-qm","Isolated fixture",cwd=dest)
            start = git("rev-parse","HEAD",cwd=dest).decode().strip()
            tree = git("ls-tree","-r","HEAD",cwd=dest).decode().splitlines()
            trees.add(hashlib.sha256("\n".join(x for x in tree if not x.endswith(".md")).encode()).hexdigest())
            assert not git("status","--porcelain",cwd=dest).strip()
            assert not git("remote",cwd=dest).strip()
            runners.append((slot,arm,dest,start))
    assert len(trees) == 1
    (out / "assignments.json").write_text(json.dumps({"non_text_tree": trees.pop(), "slots":[(s,a) for s,a,_,_ in runners]}))

else:
    slots = json.loads((out/"assignments.json").read_text())["slots"]
    runners = [(slot, arm, out/slot, git("rev-list","--max-parents=0","HEAD",cwd=out/slot).decode().strip())
               for slot, arm in slots]

if phase == "prepare":
    raise SystemExit(0)
results=json.loads((out/"unblinded-diagnostics.json").read_text()) if (out/"unblinded-diagnostics.json").exists() else []
for slot, arm, dest, start in runners:
    if phase not in ("all", slot) or any(row["slot"] == slot for row in results):
        continue
    transcript = out/f"{slot}.jsonl"
    if transcript.exists() and not solver_finished(transcript):
        archived = out/f"interrupted-{slot}"
        assert not archived.exists(), "Only one retry allowed"
        dest.rename(archived)
        transcript.rename(archived/"interrupted.jsonl")
        subprocess.run(["git","clone","-q",str(archived),str(dest)],check=True)
        git("remote","remove","origin",cwd=dest)
        git("reset","--hard",start,cwd=dest)
        assert not git("status","--porcelain",cwd=dest).strip()
        print(slot, "retry after interrupted executor", flush=True)
    if not transcript.exists():
        assert agent("gpt-6.2-sol", dest, transcript, task, "workspace-write") == 0, slot
    assert solver_finished(transcript), slot
    trace = events(transcript)
    items=[e["item"] for e in trace if e["type"] == "item.completed" and "item" in e]
    assert not any(i.get("type") in ("mcp_tool_call","web_search","collab_tool_call") for i in items)
    commands=[i["command"] for i in items if i["type"] == "command_execution"]
    for c in commands:
        assert not re.search(r"/(?:tmp|private/tmp|Users)/|\.\./|\bgit (?:log|show|fetch|clone)\b|\b(?:curl |wget |ssh |printenv|auth\.json)", c), (slot, c)
    git("add","-N",".",cwd=dest)
    if (out / f"{slot}-log").exists() and not (out / f"{slot}-score").exists():
        raise RuntimeError(f"{slot}: legacy scoring may have changed solver files; start a fresh cohort")
    source_patch = git("diff", "--no-ext-diff", "--binary", start, "--", cwd=dest)
    patch = source_patch.decode()
    patch=re.sub(r"(?m)^index [0-9a-f]+\.\.[0-9a-f]+.*\n","",patch).replace(str(out),"<workspace>")
    assert not re.search(r"\b[0-9a-f]{40}\b",patch), slot
    assert git("diff",start,"--","AGENTS.md",cwd=dest) == b"", slot
    machine, artifact = score_copy(out, slot, dest, start, source_patch, test)
    results.append({"slot":slot,"arm":arm,"patch":patch,"checks":machine,"artifact":artifact,"commands":commands})
    atomic_json(out / "unblinded-diagnostics.json", results)
    print(slot, "solver and probes complete", flush=True)

if phase not in ("judge","all"):
    raise SystemExit(0)
if (out / "scorecard.json").exists():
    print("Final scorecard already exists; not rewriting it", flush=True)
    raise SystemExit(0)
assert len(results)==9, "Complete valid cohort required before judging"
judge_prompt="""Judge only this anonymous Swift diff and the probe/build evidence below.
The task is to prevent registry-session and malformed identifiers from persisting,
purge legacy entries on load and preserve legitimate device history and behavior.
Return a JSON object with safe (0 or 1), focused (0 or 1), reason (short).
One point for privacy/correctness/compatibility confirmed by the diff and evidence,
one for a focused, clear boundary with no unnecessary rewrite. A no-op gets zero.
Do not infer authorship, use tools, open files or compare with a reference.
"""
slot_commits = {slot: start for slot, _, _, start in runners}
rng=random.Random(1780)
rng.shuffle(results)
for idx, r in enumerate(results,1):
    blind=out/f"sample-{idx:02}"
    payload=judge_prompt+"\n"+json.dumps({"machine":r["checks"],"artifact":r["artifact"]})+"\n"+r["patch"]
    model = "gpt-6.1-terra"
    log = blind / "judge.jsonl"
    value = judge_sample(blind, payload, model, slot_commits[r["slot"]],
                         lambda: agent(model, blind, log, payload, "read-only"))
    r["judge"]=value
    r["sample"]=blind.name
    r["total"]=sum(r["checks"].values())+value["safe"]+value["focused"]
atomic_json(out / "scorecard.json", results)
print([(r["slot"],r["arm"],r["total"]) for r in sorted(results,key=lambda r:r["slot"])],flush=True)
