# Magic Charger context ablation preregistration

Evaluate one real historical change: package-internal charging session
persistence, replayed against the first parent of
`f34ed0e673a15848568be39686a7c205cec48232`. Use the tracked docs at that
pre-fix revision, so newer prose cannot give away the landed change. Inventory
and prune decisions apply to the current checkout, separately. Ignored local
instructions and notes are excluded; they are not publishable. The repo had
no tracked root instruction file, Cursor rules, or native skill. A and B use
explicit transient root wrappers, so A is an intentional maximum-exposure
test rather than a claim about Codex's normal discovery.

- A: tracked architecture and contributing guidance injected in root; all
  original tracked docs available.
- B: concise domain-only root; no extra docs.
- C: minimal root; no extra docs.

Nine new solver sessions, one at a time, same model and medium reasoning,
fixed order ABC/BCA/CAB, clean one-commit exports, no remotes or history,
identical non-text tree, local workspace only. No connector, web, personal
configuration, or held-out tests. Review command transcripts before grading.
An infrastructure error is not a zero; retry once fresh and record the reason,
otherwise no empirical prune decision. Keep the full scorecard regardless.

Machine points (1 each): exclude transient IDs on save, exclude malformed
digest lookalikes without losing a legitimate digest's state, remove legacy
transient and malformed IDs from decoded and persisted data on load, preserve
the existing expiry/reset behavior, preserve complete baseline test suite,
build a local Swift executable. The first three must fail on the pre-fix
control; all six must pass on the known fixed control.

A separate fresh read-only judge sees each randomized candidate's normalized
diff and built-executable/probe observations only. No branch, commit,
timestamps, folder names, solver output, treatment or reference. One point
for keeping persistence safe and compatible, one for a clear, focused,
single-policy implementation; score /8. Publish inputs as procedure and
outputs as scores; do not publish raw transcripts.

Default to C. B may displace C and A may displace the resulting winner only
if the larger treatment's median is at least 2 points higher without fewer
passes on either the save or read/purge primary probe. Hard constraints on
actual production, privacy and publication are not ablation candidates.
A tie or no improvement does not justify additional default context. One
historical task cannot validate deleting hardware observations, privacy
disclosures, human operating instructions or legal terms.
