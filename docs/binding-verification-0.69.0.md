# Binding Verification: Pi 0.69.0

This document records the verified target version of the Pi port: the published
`@mariozechner/pi-coding-agent` version this extension is pinned to and has
been certified against. One such document lands per executed forward-port
cycle, named `binding-verification-<version>.md`; the highest version among
them is the port's machine-readable ported-version evidence, consumed by the
parent repo's `scripts/detect-pending-target.mjs` through the Release detection
slot in `docs/agent-specs/forward-port-spec.md` Part 4.

## Frozen target identity

- Package: `@mariozechner/pi-coding-agent@0.69.0` (npm registry).
- Pin sites in this repository: `package.json` dependencies
  (`@mariozechner/pi-agent-core`, `@mariozechner/pi-coding-agent` at `0.69.0`;
  devDependency `@mariozechner/pi-ai` at `0.69.0`), the mirrored `version`
  field, and `PI_PKG="@mariozechner/pi-coding-agent@0.69.0"` in
  `test/e2e/run-e2e.sh`.

## Verification evidence

- **Implementation and binding-site derivation** against the 0.69.0-era Pi
  source: the pi-port epic (parent repo
  `.agents/plans/epic-pi-port/epic-port-context-bonsai.md` and its five
  stories), with the resulting structural bindings recorded in the parent
  repo's `docs/agent-specs/pi-context-bonsai-bindings.md`.
- **Unit/integration suite** green against the pinned packages: `npm test`
  (97 tests) and `npm run typecheck` at this repository's HEAD as of
  2026-07-05.
- **Protocol A (secret prune oracle), live, automated**: `test/e2e/run-e2e.sh`
  PASS on 2026-07-05 against a fresh npm install of the pinned 0.69.0 —
  exactly one `context-bonsai:archive` entry persisted, turn-4 recall with
  tools forbidden answered `UNAVAILABLE`, zero nonce leaks. Recorded in the
  Test Runs table of [`e2e-testing.md`](e2e-testing.md); scenario binding in
  [`e2e-protocol.md`](e2e-protocol.md).

This version was pinned and verified during the port's initial derivation, not
by a routine forward-port cycle; cycles after this one produce their
`binding-verification-<version>.md` as part of the cycle's replay commit, per
the Part 4 slot table.
