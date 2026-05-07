# Pi Context Bonsai

> Warning: This Context Bonsai implementation has not yet been tested with its target agent harness. The bonsai port for Pi is planned via a 5-story epic (approved 2026-04-23) but not yet implemented.

Context Bonsai side package for [Pi](https://github.com/badlogic/pi-mono).

For the shared explanation of Context Bonsai, see the main project README: https://github.com/Vibecodelicious/context-bonsai-agents

## Architecture note

Unlike the other ports (cline, codex, kilo, gemini-cli), Pi's bonsai integration lives **in-tree** at `pi-mono/packages/context-bonsai/` as a first-party workspace extension via Pi's `ExtensionAPI`. This side repo is intentionally minimal — it holds standards, the per-agent spec reference, and any shared scaffolding that doesn't fit inside the pi-mono monorepo.

## Scope

- `src/`, `test/` — placeholder directories for any side-repo code (currently empty).
- `docs/` — port-specific notes that don't belong in pi-mono itself (currently empty).
- `STANDARDS.md` — coding standards authoritative for this side repo.

## Related

- Parent planning repo: [`context-bonsai-agents`](https://github.com/Vibecodelicious/context-bonsai-agents).
- Agent repo: [`pi-mono` (Vibecodelicious fork of badlogic/pi-mono)](https://github.com/Vibecodelicious/pi-mono); the `feat/context-bonsai-port` branch carries the approved port plans.
- Per-agent spec: `docs/agent-specs/pi-context-bonsai-spec.md` (in the parent planning repo).
- Cross-agent spec: `docs/context-bonsai-agent-spec.md` (in the parent planning repo).
- Story plans: `.agents/plans/epic-pi-port/` (in the parent planning repo); canonical copies live in `pi-mono/.agents/plans/epic-port-context-bonsai/`.

## Development

```sh
npm install
npm test          # vitest run (zero tests until source lands)
npm run typecheck # tsc --noEmit
```

When bonsai code lands, it lands in `pi-mono/packages/context-bonsai/`, not here.
