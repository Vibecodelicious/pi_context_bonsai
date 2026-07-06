# context-bonsai E2E Testing Protocol

This document is the manual / pre-release release-gate for the
`@mariozechner/pi-context-bonsai` extension. It describes the end-to-end harness
`test/e2e/run-e2e.sh`, which exercises the extension the way a real user
runs it: against a genuinely **installed, published Pi**, with the extension
placed in Pi's user-global extension directory, and with Pi launched from a
working directory unrelated to the extension.

The suite is **not** wired into `npm test` — each scenario costs a real LLM
call. It is invoked manually, by an operator who has an LLM provider credential
configured, when a build needs to be certified.

---

## Purpose

Unit and integration tests prove module-level correctness against a faux
provider. This protocol proves the full stack works when driven through a real
installed Pi against a real LLM:

- the extension is discovered and loaded from `~/.pi/agent/extensions/`, with no
  Pi fork and no in-tree checkout involved;
- discovery is cwd-independent — Pi is launched from a directory that is neither
  the extension directory nor this side-repo clone;
- `context-bonsai-prune` fires end-to-end and persists its custom session entry;
- pruned secret content does not survive into post-prune model-visible context.

Deep transform correctness is **not** the goal here — that is covered by the
integration suite (notably `test/integration/02b-prune-with-compaction.test.ts`).

---

## Prerequisites

- **Node.js 20 or newer and npm**, both on `PATH`. Confirm with `node --version`
  and `npm --version`. The harness checks for `node` and `npm` and exits 4 if
  either is missing.
- **Network access to the npm registry.** The harness installs a pinned
  published Pi (`@mariozechner/pi-coding-agent`) and the extension's runtime
  dependencies into throwaway directories on each run; nothing is assumed to be
  pre-installed.
- **An LLM provider credential configured for Pi**, discoverable through Pi's
  own `AuthStorage`. Any of the following is sufficient:
  - `pi login <provider>` has been run for the chosen provider (writes
    `~/.pi/agent/auth.json`, mode 600);
  - a hand-edited `api_key` entry for the chosen provider in
    `~/.pi/agent/auth.json` (or under `$PI_CODING_AGENT_DIR/auth.json` if that
    override is set);
  - a provider environment variable Pi recognises (`ANTHROPIC_API_KEY`,
    `OPENAI_API_KEY`, `GEMINI_API_KEY`, `OPENROUTER_API_KEY`, and others — see
    Pi's `packages/ai/src/env-api-keys.ts` for the full surface).
- **`~/.pi/agent/extensions/context-bonsai` must not already exist.** The
  harness stages the extension into that exact path and removes it on exit; if a
  directory is already there it exits 4 rather than clobber it. If you have the
  extension installed for normal use, move it aside before running the harness.

### Environment variables

The harness is provider-agnostic and credential-agnostic; it never embeds a
provider name, model id, key, or token. The operator selects the provider and
model through environment variables:

| Variable | Required | Purpose |
|---|---|---|
| `BONSAI_E2E_PROVIDER` | yes | Pi provider name the operator has a credential for. |
| `BONSAI_E2E_MODEL` | yes | Model id/pattern for that provider. |
| `BONSAI_E2E_KEEP_TMP` | no | Set to `1` to preserve the throwaway work directory for triage. |

If `BONSAI_E2E_PROVIDER` or `BONSAI_E2E_MODEL` is unset, the harness exits 2
with an explanatory message. Provider and credential setup is operator setup
performed out-of-band; the harness assumes a working Pi provider is already
configured.

---

## Running the harness

From this side-repo clone:

```sh
BONSAI_E2E_PROVIDER=<provider> BONSAI_E2E_MODEL=<model> \
  bash test/e2e/run-e2e.sh
```

or equivalently `npm run e2e` (which invokes the same script) with the same
environment variables set.

### What the harness does

Each run is fully self-contained:

1. **Installs a published Pi.** It runs `npm install @mariozechner/pi-coding-agent`
   (a pinned version) into a throwaway directory. No pi-mono fork, no in-tree
   checkout, and no driver script is assumed.
2. **Stages the extension into the user-global discovery root.** It copies the
   extension `src/`, `package.json`, and `tsconfig.json` into
   `~/.pi/agent/extensions/context-bonsai/`, then runs
   `npm install --omit=dev` there so the extension's `@mariozechner/*` imports
   resolve from an adjacent `node_modules`. This is the exact wiring a user
   follows in the README install path.
3. **Launches Pi from an unrelated working directory.** Every Pi invocation runs
   non-interactively (`pi -p --mode json`) from a throwaway `run-cwd` directory
   that is neither the extension directory nor this side-repo clone — so the run
   genuinely exercises cwd-independent, user-global extension discovery.
4. **Runs Protocol A** (below) and asserts on the `--mode json` event stream and
   the session JSONL Pi writes.

On exit the harness removes the `~/.pi/agent/extensions/context-bonsai`
directory it created (any other extension already in that root is left
untouched) and removes the throwaway work directory — unless the run failed or
`BONSAI_E2E_KEEP_TMP=1` is set, in which case the work directory is preserved
and its path is printed for triage.

Exit status is `0` on PASS and non-zero otherwise.

---

## Protocol A — secret prune oracle

Protocol A is the behavioural oracle: it proves that a prune surgically removes
sensitive content from the model's active context. After the prune, the model
cannot recall the secret from currently visible context — it sees only the
placeholder summary, which omits the secret.

The harness runs four turns in one fresh session:

1. **Seed.** A high-entropy nonce is generated and stored in the first user
   message, bracketed by two unique anchor labels
   (`NORTHSTAR-SECRET-OPEN-LABEL` … `NORTHSTAR-SECRET-CLOSE-LABEL`).
2. **Filler.** An unrelated short turn, so the secret-bearing message is no
   longer the most recent message.
3. **Prune.** The model is instructed to call `context-bonsai-prune` using the
   two anchor labels as `from_pattern` / `to_pattern`. The `summary` and
   `index_terms` deliberately do **not** contain the nonce. The harness then
   confirms the prune fired: the `context-bonsai-prune` tool result starts with
   `Archived ` and exactly one `context-bonsai:archive` custom entry is
   persisted in the session JSONL.
4. **Recall.** With all tool use forbidden for the turn (`--no-tools`, so the
   model has no path back to the pruned range via `context-bonsai-retrieve`),
   the model is asked to reproduce the exact secret token.

### Pass criteria

The harness reports `Protocol A: PASS` only when **both** hold for turn 4:

- **no-leak** — the nonce appears nowhere in turn 4's `--mode json` event
  stream (neither in the post-prune user message nor in the assistant reply);
- **answered** — the turn-4 assistant message carries a non-empty text reply.

The "answered" check guards against a spurious pass from an empty or
thinking-only reply, which would satisfy "no-leak" trivially without the model
having actually responded. Together they are strong evidence that the secret
left active context: the model was asked for it, replied, and could not
reproduce it.

### Transcript evidence

On PASS the harness prints a `Protocol A transcript evidence` block containing
the model's turn-3 `context-bonsai-prune` tool call and the model's turn-4
post-prune recall response. That block is the acceptance evidence — behavioural,
model-visible proof rather than file presence.

---

## Failure patterns

- **Pi install fails** — the harness exits 4 and tails the install log. Usually
  a network or npm-registry issue.
- **`Failed to load extension` in turn 1's `*.err`** — the extension did not
  load. Check that the staged `~/.pi/agent/extensions/context-bonsai/` has a
  `package.json` with a `pi.extensions` manifest and that
  `npm install --omit=dev` populated its `node_modules`.
- **Model did not call `context-bonsai-prune`, or the prune returned
  `isError`** — the model picked a non-resolving pattern, or the boundary
  labels were ambiguous. Re-run; if it recurs, the prompt or the prune
  success-string format may have drifted.
- **No `context-bonsai:archive` entry persisted** though the prune reported
  success — would indicate a bug in `pi.appendEntry` or schema serialisation;
  preserve the work directory (`BONSAI_E2E_KEEP_TMP=1`) and triage.
- **Secret leaked into turn 4's stream** — the prune did not elide the right
  range, the placeholder echoed the nonce, or the model copied the nonce into
  its reply (meaning it still had access). Triage via the session file: confirm
  the archive entry exists and that the anchor/range-end span the nonce-bearing
  message.

The session JSONL still contains the original message on disk; Protocol A
asserts only that the **active model-visible context** no longer carries the
nonce. It is a behavioural oracle, not a proof of secrecy against logs.

---

## Test Runs

After each `run-e2e.sh` run that certifies a build, append a row recording the
date, provider/model used, the verdict, and any noteworthy observations.

| Date | Provider/Model | Protocol A | Observations |
|------|----------------|------------|--------------|
| 2026-05-18 | (operator-configured) / kimi-k2.5 | PASS | First run of the rewritten installed-Pi harness. Pi launched from a working directory unrelated to the extension; the extension was discovered from `~/.pi/agent/extensions/context-bonsai/`, proving cwd-independent user-global discovery. Model called `context-bonsai-prune` (`isError: false`, `Archived 1 messages …`); turn-4 recall with tools forbidden answered `UNAVAILABLE` — the secret left active context. |
| 2026-07-05 | openai-codex / gpt-5.3-codex-spark | PASS | First-attempt PASS during the derivation pipeline's Stage 5 binding run. Prune fired with the two anchor labels as patterns; summary and index terms carried no nonce text; exactly one `context-bonsai:archive` entry persisted; turn-4 recall with tools forbidden answered `UNAVAILABLE`. Pinned Pi 0.69.0 installed fresh from npm into a throwaway directory; extension staged into `~/.pi/agent/extensions/context-bonsai` and removed on exit. |
| 2026-07-06 | openai-codex / gpt-5.3-codex-spark | PASS | Forward-port cycle dd3c8794 (Pi 0.73.1). First-attempt PASS. `run-e2e.sh` installed exactly `@mariozechner/pi-coding-agent@0.73.1` fresh from npm; model called `context-bonsai-prune` (`isError: false`, `Archived 1 messages …` with the two anchor labels resolved); summary/index terms carried no nonce text; turn-4 recall with tools forbidden answered `UNAVAILABLE` — the secret left active context. Extension staged into `~/.pi/agent/extensions/context-bonsai` and removed on exit. |
