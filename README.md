# Pi Context Bonsai

Context Bonsai support for [Pi](https://github.com/badlogic/pi-mono).

For the shared explanation of Context Bonsai, see the main project README: https://github.com/Vibecodelicious/context-bonsai-agents

## Architecture note

Pi's Context Bonsai integration lives in-tree at `pi-mono/packages/context-bonsai/` as a first-party workspace extension via Pi's `ExtensionAPI`. This side repo is intentionally minimal — it holds standards, the per-agent spec reference, and scaffolding that doesn't fit inside the pi-mono monorepo.

## Installation

### Prerequisites

- Node.js (Pi's version requirement applies; see [pi-mono](https://github.com/badlogic/pi-mono)).
- An LLM provider credential set in the environment (e.g., `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `GEMINI_API_KEY`, `OPENROUTER_API_KEY`).

### Clone the parent repository

```sh
git clone https://github.com/Vibecodelicious/context-bonsai-agents.git
cd context-bonsai-agents
git submodule update --init pi
```

### Install dependencies and build

```sh
cd pi
npm install
npm run build
cd ..
```

`npm run build` is required: pi-mono's workspace packages ship as sources, and Pi loads each package's compiled `dist/` at launch. Without the build step, `pi-test.sh` fails with `ERR_MODULE_NOT_FOUND` for the first workspace dependency it tries to load.

### Wire Context Bonsai into Pi's global extension discovery

Pi auto-discovers extensions from `~/.pi/agent/extensions/`. From the `context-bonsai-agents` root, create a symlink there pointing at the bonsai package:

```sh
mkdir -p ~/.pi/agent/extensions
ln -s "$(pwd)/pi/packages/context-bonsai" ~/.pi/agent/extensions/context-bonsai
```

After this, Pi finds the bonsai extension regardless of which directory you launch Pi from.

### Launch Pi with Context Bonsai

Define a shell function so you can launch the bonsai-integrated Pi from any directory:

```sh
pi_bonsai() {
  /absolute/path/to/context-bonsai-agents/pi/pi-test.sh "$@"
}
```

Replace `/absolute/path/to/` with the real path on your machine. Add the function to `~/.bashrc`, `~/.zshrc`, or your shell's equivalent so it persists across sessions, then `source` that file or open a new terminal. The name `pi_bonsai` is just an example — choose any name that does not collide with an existing `pi`.

Launch Pi from any project directory:

```sh
cd ~/your-project
pi_bonsai
```

### Verify the integration

Inside Pi, send the prompt:

```
list your tools
```

The response should include `context-bonsai-prune` and `context-bonsai-retrieve` among the available tools. If those names are missing, Pi did not load the extension — check that `~/.pi/agent/extensions/context-bonsai` exists and resolves to a directory containing a `package.json` with a `pi.extensions` field.

## Usage

Once loaded, the extension registers two model-facing tools:

- `context-bonsai-prune`
- `context-bonsai-retrieve`

The model decides when to use those tools based on injected guidance and context-pressure reminders. Pruned ranges are hidden from active model context and replaced with placeholders. Retrieval restores archived ranges by clearing the archive metadata on the anchor message.

## Security disclosure

- **What the extension reads.** The active Pi session transcript and Pi's session storage for that session, in order to resolve prune patterns, build placeholders, and record archive metadata.
- **Where archive state persists on disk.** Inside Pi's session storage for the running session, under the location Pi itself uses for session state. The extension does not write to other locations.
- **What is transmitted to the LLM provider.** Placeholder summaries and index terms generated for archived ranges are visible in the active transcript and therefore reach the model in subsequent turns. Archived original content is hidden from the active transcript and is NOT transmitted to the model unless an explicit `context-bonsai-retrieve` call restores it.
- **Network egress.** The extension does not initiate network calls separately from Pi. All model traffic goes through Pi's existing provider configuration.

## Uninstall

1. Remove the symlink:
   ```sh
   rm ~/.pi/agent/extensions/context-bonsai
   ```
2. Optionally remove the shell function from your shell rc file.
3. Pi will no longer load the bonsai extension on next launch. Archive state stored inside Pi's session storage for past sessions remains; to remove it, delete the affected session(s) through Pi's normal session management.

## Related

- Parent planning repo: [`context-bonsai-agents`](https://github.com/Vibecodelicious/context-bonsai-agents).
- Agent repo: [`pi-mono` (Vibecodelicious fork of badlogic/pi-mono)](https://github.com/Vibecodelicious/pi-mono); the `feat/context-bonsai-port` branch carries the bonsai integration.
- Per-agent spec: `docs/agent-specs/pi-context-bonsai-spec.md` (in the parent planning repo).

## Development

```sh
npm install
npm test          # vitest run
npm run typecheck # tsc --noEmit
```
