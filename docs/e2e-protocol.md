# Pi Context Bonsai E2E Protocol

This is the per-harness e2e document for the Pi port, derived from
`docs/agent-specs/context-bonsai-e2e-spec.md` in the `context-bonsai-agents`
coordination repo (the parent repo this repository is a submodule of). It binds
that spec's per-harness contract slots for Pi and instantiates both required
dimensions — installation e2e and runtime e2e — in one document, as the spec
permits. The e2e spec's seven invariant disciplines (its "Invariant
disciplines" section) apply as written; nothing here relaxes them.

Two companion documents in this repository carry mechanics this protocol
references rather than repeats:

- [`e2e-testing.md`](e2e-testing.md) — the operator manual for
  `test/e2e/run-e2e.sh`, the automated harness that drives Protocol A (the
  secret prune oracle) against a genuinely installed published Pi. Its
  "Protocol A" section is the normative method and pass-criteria text for
  scenario E2E-07 below.
- The repository `README.md` — the operator install path. Installation e2e
  executes its commands verbatim; they are quoted below so divergence is
  detectable, but the README is the source of truth.

## Per-harness contract slots

| Slot | Binding |
|---|---|
| Runtime entry point | `pi` — the published `@mariozechner/pi-coding-agent` npm package, pinned at `0.69.0` (`test/e2e/run-e2e.sh` `PI_PKG`). Non-interactive runs use `pi -p --mode json`; interactive verification uses the plain `pi` TUI. |
| Session/archive storage + inspection | Pi session JSONL. Default root `~/.pi/agent/sessions/`; the automated harness redirects it per run via `--session-dir`. Archive evidence is a `context-bonsai:archive` custom entry (retrieve writes `context-bonsai:archive-clear`); inspect with `grep -c '"context-bonsai:archive"' <session>.jsonl` or `jq 'select(.customType=="context-bonsai:archive")'` over the file. |
| Tool transport | Native Pi extension API (`ExtensionAPI.registerTool`), loaded through Pi's user-global extension auto-discovery from `~/.pi/agent/extensions/`. No fork, no MCP server, no patched runtime. |
| Documented install commands | README Installation steps 1–4, quoted verbatim in the Installation section below. |
| Tool-registration surface | LLM-driven: prompt Pi with "list the tools available to you" and check the reply for `context-bonsai-prune` and `context-bonsai-retrieve`. **Host trap:** `pi list` reports settings-managed packages, not auto-discovered extensions — it reads as empty even when the port is correctly loaded. Never use it as registration evidence. |
| Provider/credential setup | Out of band, via Pi's own credential surface: the harness gates on `AuthStorage.hasAuth(provider)` (`test/e2e/check-credentials.ts`), which honors `pi login` entries in `~/.pi/agent/auth.json`, provider env vars, and the harness-only `BONSAI_E2E_API_KEY` runtime override. The operator selects provider and model via `BONSAI_E2E_PROVIDER` / `BONSAI_E2E_MODEL`. No provider, model, or key appears in operator docs or committed artifacts; run records name the provider only. |
| Fresh-machine model | Provision-from-scratch sprite for installation e2e (no checkpoint; the baseline is the sprite image plus Node ≥ 20 and npm, which Phase 0 verifies). The automated runtime harness instead uses throwaway directories on the operator's machine — pinned Pi npm-installed fresh per run, extension staged into a clean `~/.pi/agent/extensions/context-bonsai`, Pi launched from an unrelated cwd. That excludes stale-install and cwd-dependence blind spots but shares the host toolchain, so it does not substitute for the sprite on the installation dimension. |
| Required scenario coverage | E2E-01 through E2E-07, all supported — see the runtime section's coverage table. Pi-specific addition: same-turn prune+retrieve resolves as a no-op by design (tombstone precedence), covered by the integration suite. |

## Installation e2e

Instantiates `docs/installation-e2e-template.md` (parent repo). Scope: fresh
machine → "Pi reports `context-bonsai-prune` and `context-bonsai-retrieve` as
available".

This installation path is bound but has not yet been executed in a sprite; the
first operator to run it is validating both the README and this binding, and
should expect to record findings.

**Run mode.** This port installs from a git clone of the coordination repo plus
a published npm Pi. Post-publish runs use the README commands against the live
remotes, unmodified. Pre-publish runs redirect only the git sources through the
template's bundle + `url.insteadOf` + `protocol.file.allow` mechanism, bundling
the parent repo and the `pi_context_bonsai` submodule; the published
`@mariozechner/pi-coding-agent` package comes from the npm registry in both
modes (installing an unpublished Pi is out of scope — the port pins a version
that is already live). For pre-publish, the two bundles are (URL-tail naming
per the template):

```sh
mkdir -p /tmp/bundles
git -C <parent> bundle create /tmp/bundles/context-bonsai-agents.git HEAD <working-branch>
git -C <parent>/pi_context_bonsai bundle create /tmp/bundles/pi_context_bonsai.git --all
```

The README initializes only the `pi_context_bonsai` submodule, so no other
submodule needs bundling.

**Phase 0 — harness setup (operator, out of band).** Provision a Pi credential
in the sprite (env var or a seeded `~/.pi/agent/auth.json`); verify
`node --version` is ≥ 20 and `npm --version` succeeds, matching the README's
Prerequisites. Record the provider in the run record.

**Phase 1 — provision the sprite.** `sprite create <run-name>`; record the
name and the `sprite list` row. `sprite` is the fly.io fresh-machine CLI the
parent template builds on; first-time auth and operating notes are in the
template's "Notes on Sprite Operation" and "Why The Sprite" sections
(`docs/installation-e2e-template.md`, parent repo).

**Phase 2 — execute the README commands verbatim.** From README Installation:

```sh
# Step 1 — Install Pi
npm install -g @mariozechner/pi-coding-agent
pi --version

# Step 2 — Obtain the extension
git clone https://github.com/Vibecodelicious/context-bonsai-agents.git
cd context-bonsai-agents
git submodule update --init pi_context_bonsai

# Step 3 — Wire the extension into Pi's user-global extension directory
mkdir -p ~/.pi/agent/extensions
cp -R pi_context_bonsai ~/.pi/agent/extensions/context-bonsai
cd ~/.pi/agent/extensions/context-bonsai
npm install --omit=dev
```

Record exit code, stderr, and created paths per command. Any divergence from
the README's claimed output is a finding against the README.

**Phase 3 — verify the tools are loaded.** LLM-driven, per the
tool-registration slot: from a directory unrelated to the extension, run

```sh
cd "$(mktemp -d)"
timeout 120 pi -p --mode json \
  --provider "$BONSAI_E2E_PROVIDER" --model "$BONSAI_E2E_MODEL" \
  "list the tools available to you, then stop" \
  | grep -o 'context-bonsai-\(prune\|retrieve\)' | sort -u
```

Both tool names must appear. Pass `--provider`/`--model` explicitly — relying
on a settings default risks a "no model selected" failure being miscoded as
`tools-not-registered`. Do not use `pi list` (host trap, see slot table).
A run whose install commands all exited 0 but whose tools are absent here is a
`FAIL` (`tools-not-registered`).

**Phase 4 — smoke (recommended).** One prune call on a seeded two-message
session, asserting the tool result starts with `Archived ` and one
`context-bonsai:archive` entry lands in the session JSONL. Deep behavior stays
in the runtime section.

**Phase 5 — teardown.** `sprite destroy <run-name>`; provisioned credentials
must not survive it.

Verdict rules and reason codes are the template's, unchanged. Results land in
`docs/install-e2e-results-<DATE>.md` in this repository (`pi_context_bonsai`).

## Runtime e2e

Instantiates `docs/context-bonsai-e2e-template.md` (parent repo). Assumes an
installed port; proves model-visible behavior.

**Evidence sources**, in preference order: the session JSONL (custom entries,
message records); the `--mode json` event stream captured per turn
(`tool_execution_start`/`tool_execution_end` events, assistant text); harness
logs under the run's work directory. The model's own account of what happened
is never evidence (e2e spec discipline 1).

### Scenario coverage

| ID | Scenario | Pi support | How driven |
|---|---|---|---|
| E2E-01 | Contiguous prune success | Supported | Seed a uniquely bounded range, prompt a prune with explicit `from_pattern`/`to_pattern`; assert `Archived ` result, one `context-bonsai:archive` entry, and next-turn placeholder in the outgoing context. Protocol A's turns 1–3 (automated in `run-e2e.sh`) assert the `Archived ` result and the persisted archive entry. The placeholder half is **not** automated: the `--mode json` stream carries a turn's own events, never the assembled model-visible context, so no `[PRUNED ...]` text can appear there. Drive it manually — in a follow-up turn ask the model to quote what now stands where the pruned range was; the model reproducing the placeholder text (which it can only know from its visible context) is the evidence. |
| E2E-02 | Boundary ambiguity rejection | Supported | Seed the same marker text in two messages, invoke prune with a bare pattern matching both; expect a deterministic plain-text error and zero archive entries. Drive with an explicit literal `from_pattern` — plain natural-language prune requests let the model auto-refine to a unique boundary and never exercise the rejection path (finding from the Claude Code port's calibration runs, which applies to any LLM-driven ambiguity scenario). |
| E2E-03 | Retrieve by anchor success | Supported | Protocol B roundtrip: prune, read the anchor id from the archive entry (deterministic — pull it from the session JSONL, don't make the model guess), retrieve by that id; assert a `context-bonsai:archive-clear` tombstone and the range visible again next turn. |
| E2E-04 | Gauge cadence and severity | Supported | Drive ≥ 5 turns (default cadence) in one session; assert gauge text appears appended to the last user message in the outgoing context (the port's in-band channel) with the four locked bands. The gauge must stay silent when `getContextUsage()` is unavailable or null — after Pi compaction, until new assistant usage arrives — so a silent gauge in that state is PASS, not FAIL. |
| E2E-05 | Compatibility error path | Supported | Run against a build with a required host primitive stubbed out (`sessionManager.getBranch`/`getEntries`, `pi.appendEntry`, or the `context` transform); invoke prune; expect an explicit compatibility error and no mutation. Requires a harness-side stub; unit/integration coverage carries this today and a live drive is only meaningful with a deliberately broken build. |
| E2E-06 | Persistence across resume | Supported | Prune, kill the Pi process, relaunch with `--session <file>`; assert the placeholder still renders and the archive entry survived. Pi persists custom entries in the session JSONL, so this is a genuine reload path. |
| E2E-07 | Secret prune oracle | Supported — **automated** | `test/e2e/run-e2e.sh`, four turns (seed nonce / filler / prune by anchor labels without quoting the secret / recall with `--no-tools`). Normative method, pass criteria (no-leak ∧ answered), and failure patterns: [`e2e-testing.md`](e2e-testing.md) "Protocol A". |

E2E-07 is the load-bearing scenario and the one the automated harness certifies
per build; the same run also certifies E2E-01's prune-success/atomicity half
(its placeholder half is a manual drive, per the table). The remaining
scenarios are bound above for manual or future-automated drives; none is
unsupported, so no omission justification is needed.

Per e2e spec discipline 7, every host or model command in a manual or
sub-agent-driven run must run under an explicit `timeout` (the Phase 3 command
above shows the shape). `run-e2e.sh` does not currently wrap its `pi`
invocations in one — a known harness gap; a hung provider call stalls the run
rather than failing it. Operators driving the harness from automation should
wrap the whole script invocation in a `timeout` until the gap is closed.

### Protocol A run record

Runs of the automated harness append to the Test Runs table in
[`e2e-testing.md`](e2e-testing.md). Most recent certified run: 2026-07-05,
provider `openai-codex`, Protocol A PASS — prune fired with clean summary and
index terms (nonce absent), exactly one archive entry persisted, turn-4 recall
with tools forbidden answered `UNAVAILABLE`. Work-directory evidence: turn
logs, session JSONL, and the printed transcript-evidence block.

## Parity claim

Pi may claim Context Bonsai parity only per the e2e spec's parity-claim gate:
the most recent installation e2e is PASS with unmodified README commands, and
every supported runtime scenario above passes. As of 2026-07-05 the runtime
dimension has automated certified evidence for E2E-07 and for E2E-01's
prune-success half, with integration-test coverage elsewhere; the installation
dimension has not yet had a sprite run — the port does not claim parity yet.
