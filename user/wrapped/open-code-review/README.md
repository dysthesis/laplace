# Open Code Review

Laplace installs `ocr` and `ocr-quick` in Demiurge's desktop development
packages. The package builds from the upstream release pinned in
[`../npins/sources.json`](../npins/sources.json).

## Routine reviews

Preview the files before sending code to a model. Preview needs no provider
or credentials. For a real review, configure an approved provider and model
with `ocr config provider` and `ocr config model`. These settings are local to
your account, not part of the Nix package. The provider can receive diffs and
other repository content that OCR reads for context.

```sh
ocr-quick --preview --commit HEAD
ocr-quick --commit HEAD --background "What the change must do"
ocr-quick --from main --format json
```

Without `--commit` or `--from`, the command reviews staged, unstaged, and
untracked changes. Prefer a small commit or a focused branch over a broad
workspace or whole-repository scan.

`ocr-quick` runs `ocr review --effort low --concurrency 2 --max-tokens-budget 100000`:

- **One review round per group** instead of the upstream default of two.
  OCR still groups related files and filters findings. The separate
  behaviour analysis is off unless requested.
- **100,000 total input and output tokens as a starting budget.** This is a
  soft limit, not a billing cap. In-flight work and final submissions can
  exceed it. Lower concurrency limits how many subtasks can be in flight
  when the budget runs out; it does not itself reduce token use.
- **Check coverage before treating a quiet run as a pass.** In JSON output,
  check the status and warnings for incomplete work. A budget-limited partial
  review can exit successfully. Compare
  `summary.total_tokens` on similar changes. Override the budget with
  `ocr-quick --max-tokens-budget 50000` if needed.

Use `ocr review --effort medium --commit HEAD` for a deeper pass on a
high-risk change; the plain `ocr` command has no Laplace budget defaults.
The quick profile is an 80/20 starting point, not a measured recall or
savings guarantee. To tune it, compare both profiles on the same small set
of commits with the same model. Count actionable findings and compare
token use and coverage, not just the number of comments.
