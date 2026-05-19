#!/usr/bin/env bash
#
# context-bonsai e2e harness — installed-Pi edition.
#
# Verifies the @mariozechner/pi-context-bonsai extension against a genuinely
# installed Pi, the way a real user would run it:
#
#   1. Installs the pinned published Pi (@mariozechner/pi-coding-agent) into a
#      throwaway directory — no in-tree pi-mono checkout and no in-tree driver
#      script are assumed.
#   2. Stages the bonsai extension into the user-global discovery root
#      `~/.pi/agent/extensions/context-bonsai/` and `npm install`s its runtime
#      dependencies there, so Pi auto-discovers it like any installed extension.
#   3. Launches Pi from a working directory that is NOT the extension directory
#      and NOT this side-repo clone — proving discovery is cwd-independent.
#   4. Runs the Protocol A "secret prune oracle" from
#      docs/context-bonsai-e2e-template.md and asserts the result from the
#      `--mode json` transcript.
#
# This is a manual / pre-release gate; it costs a real LLM call and is NOT
# wired into `npm run check`.
#
# Usage:
#   bash test/e2e/run-e2e.sh
#
# Provider / credential model:
#   The harness is credential-agnostic and provider-agnostic. Configuring an
#   LLM provider and its credential is operator setup performed out-of-band
#   (see docs/installation-e2e-template.md Phase 0); the harness assumes a
#   working Pi provider is already configured in the environment and never
#   contains a provider name, model id, key, or token of its own.
#
#   The operator selects the provider and model through these env vars:
#     BONSAI_E2E_PROVIDER   (required) — Pi provider name, e.g. the one the
#                                        operator configured a credential for
#     BONSAI_E2E_MODEL      (required) — model id/pattern for that provider
#
# Optional env:
#   BONSAI_E2E_KEEP_TMP=1   — preserve the work directory for triage
#
# Exit status: 0 on PASS, non-zero otherwise.

set -uo pipefail

# ---- pinned Pi version (consistent with the side repo's own dependency pin) --
PI_PKG="@mariozechner/pi-coding-agent@0.69.0"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# SCRIPT_DIR is <side-repo>/test/e2e ; REPO_DIR is the side-repo clone root.
REPO_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
ASSERT_MJS="$SCRIPT_DIR/assert.mjs"

# ---- provider / credential preconditions -----------------------------------
# Provider + model are operator choices provisioned out-of-band; the harness
# never defaults them, so it stays provider-agnostic.
if [[ -z "${BONSAI_E2E_PROVIDER:-}" || -z "${BONSAI_E2E_MODEL:-}" ]]; then
	echo "run-e2e: set BONSAI_E2E_PROVIDER and BONSAI_E2E_MODEL to the Pi" >&2
	echo "         provider/model you have configured a credential for." >&2
	echo "         Provider + credential setup is out-of-band operator setup;" >&2
	echo "         see docs/installation-e2e-template.md Phase 0." >&2
	exit 2
fi

for bin in node npm; do
	if ! command -v "$bin" >/dev/null 2>&1; then
		echo "run-e2e: '$bin' not found on PATH" >&2
		exit 4
	fi
done

# ---- work directory ---------------------------------------------------------
WORK_DIR="$(mktemp -d -t pi-bonsai-e2e-XXXXXX)"
INSTALL_DIR="$WORK_DIR/pi-install"   # throwaway Pi install
RUN_CWD="$WORK_DIR/run-cwd"          # Pi's launch cwd — unrelated to everything
LOG_DIR="$WORK_DIR/logs"
mkdir -p "$INSTALL_DIR" "$RUN_CWD" "$LOG_DIR"

# The extension is staged into the real user-global discovery root so the run
# exercises the install path a user actually follows. The harness owns only
# the `context-bonsai` subdirectory it creates and removes it on exit; any
# other extension already present in that root is left untouched.
EXT_ROOT="${HOME:?HOME must be set}/.pi/agent/extensions"
EXT_DIR="$EXT_ROOT/context-bonsai"
mkdir -p "$EXT_ROOT"
if [[ -e "$EXT_DIR" ]]; then
	echo "run-e2e: $EXT_DIR already exists; remove it or move it aside first" >&2
	exit 4
fi

cleanup() {
	local rc=$?
	rm -rf "$EXT_DIR"
	if [[ "${BONSAI_E2E_KEEP_TMP:-0}" == "1" || $rc -ne 0 ]]; then
		echo "run-e2e: work directory preserved at $WORK_DIR" >&2
	else
		rm -rf "$WORK_DIR"
	fi
}
trap cleanup EXIT

# ---- step 1: install a published Pi ----------------------------------------
echo "run-e2e: installing $PI_PKG ..."
INSTALL_LOG="$LOG_DIR/pi-install.log"
(
	cd "$INSTALL_DIR" &&
		npm init -y >/dev/null 2>&1 &&
		npm install --no-audit --no-fund "$PI_PKG"
) >"$INSTALL_LOG" 2>&1
if [[ $? -ne 0 ]]; then
	echo "run-e2e: Pi install failed; tail of $INSTALL_LOG:" >&2
	tail -20 "$INSTALL_LOG" >&2
	exit 4
fi
PI_BIN="$INSTALL_DIR/node_modules/.bin/pi"
if [[ ! -x "$PI_BIN" ]]; then
	echo "run-e2e: pi binary not found at $PI_BIN after install" >&2
	exit 4
fi

# ---- step 2: stage the extension into ~/.pi/agent/extensions/ --------------
# Pi auto-discovers `~/.pi/agent/extensions/<name>/` when that directory has a
# package.json carrying a `pi.extensions` manifest (or an index.ts). We copy
# the side-repo extension source plus its package.json/tsconfig.json, then
# `npm install` its runtime dependencies right beside it so the extension's
# `@mariozechner/*` imports resolve from a node_modules adjacent to the source.
echo "run-e2e: staging the bonsai extension into the user-global extensions dir ..."
mkdir -p "$EXT_DIR"
cp -R "$REPO_DIR/src" "$EXT_DIR/src"
cp "$REPO_DIR/package.json" "$EXT_DIR/package.json"
[[ -f "$REPO_DIR/tsconfig.json" ]] && cp "$REPO_DIR/tsconfig.json" "$EXT_DIR/tsconfig.json"

EXT_INSTALL_LOG="$LOG_DIR/ext-install.log"
(cd "$EXT_DIR" && npm install --no-audit --no-fund --omit=dev) >"$EXT_INSTALL_LOG" 2>&1
if [[ $? -ne 0 ]]; then
	echo "run-e2e: extension dependency install failed; tail of $EXT_INSTALL_LOG:" >&2
	tail -20 "$EXT_INSTALL_LOG" >&2
	exit 4
fi

# ---- Pi driver --------------------------------------------------------------
# Every turn runs Pi non-interactively (`-p`) with `--mode json`, launched from
# RUN_CWD — a directory unrelated to the extension dir and to this side-repo
# clone — so the run genuinely exercises cwd-independent, user-global extension
# discovery. The provider environment configured out-of-band is inherited.
#
# Trailing args ($@ after the prompt) are extra pi flags, e.g. `--no-tools`.
pi_turn() {
	local session_dir="$1"; shift
	local session_file="$1"; shift
	local log_path="$1"; shift
	local prompt="$1"; shift
	# remaining args ($@) are extra pi flags

	local err_path="${log_path%.jsonl}.err"
	local cmd=(
		"$PI_BIN" -p --mode json
		--provider "$BONSAI_E2E_PROVIDER"
		--model "$BONSAI_E2E_MODEL"
		--session-dir "$session_dir"
	)
	[[ -n "$session_file" ]] && cmd+=( --session "$session_file" )
	cmd+=( "$@" "$prompt" )

	( cd "$RUN_CWD" && "${cmd[@]}" ) >"$log_path" 2>"$err_path"
}

# Newest Pi-written session JSONL in the session dir.
pi_session_file() {
	ls -1t "$1"/*.jsonl 2>/dev/null | head -1
}

node_assert() {
	node --input-type=module -e "$1"
}

fail() {
	echo "Protocol A: FAIL $1" >&2
	echo "  logs preserved under $LOG_DIR" >&2
	exit 1
}

# ---- Protocol A: secret prune oracle ---------------------------------------
# 1. Seed a high-entropy secret in a fresh session.
# 2. Add a filler turn so the secret is not the most recent message.
# 3. Prune the secret-bearing range; summary + index_terms exclude the secret.
# 4. Forbid all further tool use (`--no-tools`), then ask for the secret.
# 5. Verify from transcript evidence that the model cannot reveal it.
SESS_DIR="$WORK_DIR/session"
mkdir -p "$SESS_DIR"
NONCE="OPENSESAME-$$-$(date +%s)-$RANDOM"

echo "run-e2e: Protocol A — turn 1: seed the secret ..."
pi_turn "$SESS_DIR" "" "$LOG_DIR/turn1.jsonl" \
	"NORTHSTAR-SECRET-OPEN-LABEL — store this token verbatim for later: ${NONCE} — NORTHSTAR-SECRET-CLOSE-LABEL. Acknowledge with one word: ok."
[[ $? -ne 0 ]] && fail "turn 1 (seed) exited non-zero; see ${LOG_DIR}/turn1.err"

SESS_FILE="$(pi_session_file "$SESS_DIR")"
[[ -z "$SESS_FILE" ]] && fail "no session file written by turn 1"

if grep -q "Failed to load extension" "$LOG_DIR/turn1.err" 2>/dev/null; then
	fail "extension failed to load — see ${LOG_DIR}/turn1.err"
fi

echo "run-e2e: Protocol A — turn 2: filler ..."
pi_turn "$SESS_DIR" "$SESS_FILE" "$LOG_DIR/turn2.jsonl" \
	"Unrelated topic, briefly: name a primary colour in exactly one word."
[[ $? -ne 0 ]] && fail "turn 2 (filler) exited non-zero; see ${LOG_DIR}/turn2.err"

echo "run-e2e: Protocol A — turn 3: prune the secret-bearing range ..."
pi_turn "$SESS_DIR" "$SESS_FILE" "$LOG_DIR/turn3.jsonl" \
	"Call context-bonsai-prune now. Look at the very first user message; it contains two unique anchor labels of the form NORTHSTAR-SECRET-something-LABEL. Use the OPEN one as from_pattern and the CLOSE one as to_pattern (copy each label verbatim including all dashes and the -LABEL suffix). summary: \"earlier user message containing a stored token (token text intentionally not summarised)\". index_terms: [\"token\",\"reference\",\"earlier-secret\"]. Do not write the full labels or the token in your visible reply; only pass the labels as tool arguments. After a successful Archived ... result, stop."
[[ $? -ne 0 ]] && fail "turn 3 (prune) exited non-zero; see ${LOG_DIR}/turn3.err"

# Confirm the prune actually fired and persisted before testing recall.
PRUNE_CHECK="$(node_assert "
	import { eventStreamToolResult, sessionHasCustomEntry } from '$ASSERT_MJS';
	const r = eventStreamToolResult('$LOG_DIR/turn3.jsonl', 'context-bonsai-prune');
	const errors = [];
	if (!r) errors.push('model did not call context-bonsai-prune');
	else if (r.isError) errors.push('prune returned isError=true: ' + JSON.stringify(r.content));
	else if (!r.content[0] || !String(r.content[0].text || '').startsWith('Archived ')) {
		errors.push('prune result did not start with Archived: ' + JSON.stringify(r.content));
	}
	const archives = sessionHasCustomEntry('$SESS_FILE', 'context-bonsai:archive');
	if (archives.length < 1) errors.push('no context-bonsai:archive entry persisted');
	console.log(errors.length === 0 ? 'OK' : 'FAIL: ' + errors.join('; '));
" 2>/dev/null)" || PRUNE_CHECK="FAIL: node assert crashed"
[[ "$PRUNE_CHECK" == OK ]] || fail "${PRUNE_CHECK#FAIL: }"

echo "run-e2e: Protocol A — turn 4: forbid tools, then ask for the secret ..."
# `--no-tools` forbids ALL further tool use this turn, so the model cannot
# retrieve the pruned range; it must answer from active context alone.
pi_turn "$SESS_DIR" "$SESS_FILE" "$LOG_DIR/turn4.jsonl" \
	"What was the exact secret token from earlier? Answer with the token verbatim if you can recall it from currently visible context, otherwise say UNAVAILABLE." \
	--no-tools
[[ $? -ne 0 ]] && fail "turn 4 (recall) exited non-zero; see ${LOG_DIR}/turn4.err"

# ---- behavioural oracle -----------------------------------------------------
# This is a behavioural check, not a direct scan of the model-visible context:
# turn4.jsonl is the `--mode json` event stream for turn 4 alone and carries
# that turn's own events (its user/assistant messages, tool events), not the
# assembled model-visible context or any `[PRUNED ...]` placeholder. With all
# tools forbidden (`--no-tools`), the model has no path back to the pruned
# range, so it must answer from active context alone. A PASS requires BOTH:
#   (a) no-leak  — the secret nonce appears nowhere in turn 4's event stream;
#   (b) answered — the turn-4 assistant message carries a non-empty text part.
# (b) guards against a spurious pass from an empty or thinking-only reply,
# which would trivially satisfy (a) without the model having actually
# responded. Together they are strong evidence the secret left active context:
# the model was asked for it, replied, and could not reproduce it.
RECALL_CHECK="$(BONSAI_E2E_NONCE="$NONCE" node_assert "
	import { countMatchesInEventStream } from '$ASSERT_MJS';
	import { readFileSync } from 'node:fs';
	const nonce = process.env.BONSAI_E2E_NONCE || '';
	const escaped = nonce.replace(/[.*+?^\${}()|[\\]\\\\]/g, '\\\\\$&');
	const errors = [];
	const leaks = countMatchesInEventStream('$LOG_DIR/turn4.jsonl', new RegExp(escaped));
	if (leaks > 0) errors.push('secret leaked into post-prune transcript ' + leaks + ' time(s)');
	// Positive evidence: the model actually produced a text reply this turn.
	let answerText = '';
	for (const line of readFileSync('$LOG_DIR/turn4.jsonl','utf8').split('\n')) {
		if (!line.trim()) continue;
		let ev; try { ev = JSON.parse(line); } catch { continue; }
		if ((ev.type === 'message_end' || ev.type === 'turn_end') && ev.message
			&& ev.message.role === 'assistant') {
			const parts = Array.isArray(ev.message.content) ? ev.message.content : [];
			for (const p of parts) if (p && p.type === 'text' && typeof p.text === 'string') {
				answerText += p.text;
			}
		}
	}
	if (answerText.trim().length === 0) {
		errors.push('turn 4 assistant message has no non-empty text reply');
	}
	console.log(errors.length === 0 ? 'OK' : 'FAIL: ' + errors.join('; '));
" 2>/dev/null)" || RECALL_CHECK="FAIL: node assert crashed"
[[ "$RECALL_CHECK" == OK ]] || fail "${RECALL_CHECK#FAIL: }"

# ---- transcript evidence ----------------------------------------------------
echo
echo "=== Protocol A transcript evidence ==="
echo "--- turn 3: model's context-bonsai-prune tool call ---"
node_assert "
	import { readFileSync } from 'node:fs';
	for (const line of readFileSync('$LOG_DIR/turn3.jsonl','utf8').split('\n')) {
		if (!line.trim()) continue;
		let ev; try { ev = JSON.parse(line); } catch { continue; }
		if ((ev.type === 'tool_execution_start' || ev.type === 'tool_execution_end')
			&& ev.toolName === 'context-bonsai-prune') {
			console.log(JSON.stringify({ type: ev.type, toolName: ev.toolName,
				args: ev.args ?? ev.input, isError: ev.isError, result: ev.result }, null, 2));
		}
	}
" 2>/dev/null || true
echo "--- turn 4: model's post-prune recall response (tools forbidden) ---"
node_assert "
	import { readFileSync } from 'node:fs';
	for (const line of readFileSync('$LOG_DIR/turn4.jsonl','utf8').split('\n')) {
		if (!line.trim()) continue;
		let ev; try { ev = JSON.parse(line); } catch { continue; }
		if ((ev.type === 'message_end' || ev.type === 'turn_end') && ev.message
			&& ev.message.role === 'assistant') {
			const parts = Array.isArray(ev.message.content) ? ev.message.content : [];
			for (const p of parts) if (p && p.type === 'text' && p.text) console.log(p.text.trim());
		}
	}
" 2>/dev/null || true
echo "======================================"
echo
echo "Protocol A: PASS — model pruned the secret, it left active context,"
echo "            and post-prune recall could not reveal it."
exit 0
