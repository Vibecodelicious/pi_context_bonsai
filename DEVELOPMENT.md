# Development

This repo contains the Pi Context Bonsai extension. Pi loads it through Pi's public `ExtensionAPI`; there is no Pi fork required for normal installation.

## Source Of Truth

Shared behavior is defined in the main Context Bonsai spec. Update the spec first for behavior changes, then update this extension.

## Implementation Notes

- `src/index.ts` registers the extension and exposes model-facing tools.
- `src/guards.ts` implements pattern resolution and range validation.
- `src/archive.ts` defines archive metadata and clear-entry records.
- `src/placeholder.ts` renders model-visible placeholders.
- `src/gauge.ts` renders context-pressure guidance.
- `docs/e2e-testing.md` documents live Pi validation.

Archive state is written through Pi's session API as custom entries. The extension does not modify Pi itself.

## Commands

```sh
npm install
npm test
npm run typecheck
npm run e2e
```

`npm run e2e` runs the repository's Pi end-to-end script and requires an installed, credentialed Pi environment.

## References

- Main project README: https://github.com/Vibecodelicious/context-bonsai-agents
- Shared spec: https://github.com/Vibecodelicious/context-bonsai-agents/blob/main/docs/context-bonsai-agent-spec.md
- Pi spec: https://github.com/Vibecodelicious/context-bonsai-agents/blob/main/docs/agent-specs/pi-context-bonsai-spec.md
