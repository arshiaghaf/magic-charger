# Magic Charger context audit

The [inventory](inventory.tsv) covers 11 tracked Markdown files (29,879
bytes) and two structured issue templates. No native skill, Cursor rule, or
tracked AGENTS.md existed. The deliberately ignored local guide and private
notes were not exposed to the models, added to Git or modified. Core code
and behavioral checks supersede mechanical descriptions. User support,
operator steps, recorded physical evidence and attribution stay.

## Behavioral enforcement

- The CI file-list guard rejects accidentally tracked private local guidance,
  even if force-added. A disposable synthetic index confirmed it rejects
  both a case-variant root title and a nested note, while accepting the
  real PR’s clean tracked files. It is not a general secret scanner.
- Four deterministic XCTAssert cases validate save, legacy load cleanup,
  legitimate HMAC-derived identities, and expired/malformed storage recovery.
  Tests use a disposable UserDefaults suite and no real hardware.
- On the pre-fix snapshot, all three targeted persistence probes fail. The
  known landed fix passes all four. Both controls built successfully.
- Current branch: 83 XCTest cases executed, 81 passed and two pre-existing
  opt-in performance checks skipped. No app launch, signing or release actions.

## Blinded result

[Protocol](PROTOCOL.md) · [Scorecard](scorecard.tsv) · [Exposure](exposure.tsv)

| Treatment | Frozen scores (/8) | Frozen median | Fixture-adjusted median |
| --- | --- | ---: | ---: |
| A | 6, 6, 6 | 6 | 7 |
| B | 6, 6, 6 | 6 | 7 |
| C | 6, 6, 6 | 6 | 7 |

The pre-registered decision is **C**. The audited architecture guide is
993 bytes versus 4,019 on the current main snapshot. The report and
evaluation fixture are research artifacts, not injected guidance.

The fixture-adjusted column is a sensitivity check, not a replacement
scorecard. The historical expiry test mislabels the string keys “expired”
and “fresh” as persistent identities; even the actual fix changed those
two fixture keys to valid digest-shaped keys. The sensitivity rerun applies
only the historical test-fixture adjustment and retains every original
blinded judge decision. Judge reasoning therefore may still reflect the
frozen machine evidence. Nine samples and a single task do not establish
general equivalence.

The audited main differs from the historical trial corpus in three Markdown
files: SUPPORT adds help, RELEASE is a later operator runbook, and
ARCHITECTURE adds the support preflight and stricter session-persistence
behavior. The ablation tests the historical guidance, not those later
paragraphs. Any current mechanically mirrored sentence trimmed here is
independently grounded in the implementation or tests listed in the inventory.

All trials started in disposable one-commit Git exports, with identical
non-text file digests. A made all historical docs available and intentionally
injected architecture/contributor text. B and C used only their root
wrappers. GPT‑6.2 Sol solved at medium effort; GPT‑6.1 Terra scored shuffled
anonymous diffs, Swift executable presence and probe results. We inspected
recorded commands for lookups outside the workspace, credentials, other
trials or historical solutions; none were observed. The original interrupted
cohort was excluded in full; all observations are from the independently
preregistered replacement cohort. Shell transcripts
are evidence of observed access, not syscall proof.

A non-root Markdown file lacking a visible retrieval in the exposure table
did not contribute content through a tool. A glob/listing is not a read;
matching lines from a search are counted separately from explicit root
opens. Agent output, repository IDs, build paths and branch names were not
included in the blinded judge input.

To rerun, set a compatible local Xcode via DEVELOPER_DIR (XCTest is required)
and supply CODEX_BIN and a bare, authenticated CODEX_HOME. Invoke
`python3 Tests/ContextAudit/run.py REPOSITORY EMPTY_OUTPUT_PATH`. Repoint to
the same output directory to resume after a transport interruption. Do not
commit locally generated working trees, raw transcripts or binaries.

All nine passed all four held-out probes and built an executable. The
only frozen failures were the legacy suite fixture and the resulting
judge compatibility criterion; all nine passed the corrected suite.
No standalone document content was observed outside the injected root
wrappers in the replacement cohort. The repository's ignored guidance
and human operational material remain intact.
