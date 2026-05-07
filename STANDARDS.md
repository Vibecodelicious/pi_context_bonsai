# Coding Standards — pi_context_bonsai

## Authority

Pi (`badlogic/pi-mono`) is an open-source TypeScript monorepo with workspace packages under `@mariozechner/pi-*`. Bonsai integration ships as a first-party in-tree extension at `pi-mono/packages/context-bonsai/` via Pi's `ExtensionAPI`. This side repo holds the per-agent spec, standards, and any cross-cutting docs/standards/test scaffolding that doesn't naturally belong inside the pi-mono monorepo.

Unlike cline/codex/kilo/gemini-cli (where bonsai logic lives entirely in their respective `<agent>_context_bonsai/` side repos), pi's bonsai logic lives **in the agent repo's monorepo** as a workspace package. The side repo here is intentionally minimal — it primarily exists for symmetry with the other ports' workspace structure and to host shared docs/standards.

## Language / runtime

- TypeScript, `ES2022` / `NodeNext` module resolution, strict mode on (matches pi-mono's `tsconfig.base.json`).
- ESM only.
- Node built-ins imported via `node:*` prefix.

## Formatting / linting

- Match pi-mono's tooling: Biome for formatting + `tsgo` for typecheck.
- Side-repo standalone tooling: `tsc --noEmit` for typecheck (sufficient until source lands).

## Testing

- Vitest harness (matches pi-mono's test runner).
- `import { describe, it, expect, vi } from 'vitest';`
- Colocate tests as `*.test.ts` next to source.
- Run: `npm test` (or `vitest run`).

## File / directory conventions

The eventual bonsai source code for pi lives **in pi-mono itself** at `packages/context-bonsai/`. If any helper code lands in this side repo (e.g. cross-port shared utilities), it follows the standard side-repo layout used by cline/kilo/gemini-cli:

- `src/guards.ts` — pattern resolution + same-step guards (pure).
- `src/gauge.ts` — gauge severity band logic (pure).
- `src/placeholder.ts` — placeholder rendering.
- `src/archive-store.ts` — archive persistence adapter.

## Out of scope

- Pi-mono's other workspace packages (`packages/agent`, `packages/coding-agent`, `packages/tui`, etc.). Those are pi's framework code, not bonsai-related, and stay in the agent repo.
- The 5-story bonsai-port epic itself. The canonical execution context for those stories is pi-mono (`pi-mono/.agents/plans/epic-port-context-bonsai/`); a copy is also kept in the planning repo at `context-bonsai-agents/.agents/plans/epic-pi-port/` for cross-port comparison.
