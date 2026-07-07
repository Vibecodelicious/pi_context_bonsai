# Pi Context Bonsai

Context Bonsai support for [Pi](https://github.com/badlogic/pi-mono).

For the shared explanation of Context Bonsai, see the main project README: https://github.com/Vibecodelicious/context-bonsai-agents

## Architecture note

Pi Context Bonsai is a standalone Pi extension. It integrates entirely through
Pi's public `ExtensionAPI` and makes no modification to Pi itself — there is no
Pi fork to clone or build. You install a published Pi the normal way, place this
extension in Pi's user-global extension directory, and Pi auto-discovers it.

## Installation

### Prerequisites

- **Node.js 20 or newer.** Confirm with `node --version`. Pi and this extension
  both require Node ≥ 20. If you do not have Node, install it from
  [nodejs.org](https://nodejs.org/) or via your platform's package manager.
- **npm** (ships with Node). Confirm with `npm --version`.
- **A published Pi install.** Pi is the `@mariozechner/pi-coding-agent` npm
  package. If you do not already have it, the install commands below set it up.
- **An LLM provider credential configured for Pi.** Pi resolves credentials
  through its own `AuthStorage`: a credential written by `pi login <provider>`
  (stored in `~/.pi/agent/auth.json`, mode 600), a hand-edited `api_key` entry
  in that file, or a provider environment variable Pi recognises
  (`ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `GEMINI_API_KEY`,
  `OPENROUTER_API_KEY`, and others). This README does not cover provider setup;
  see Pi's own documentation. Context Bonsai adds no credential of its own.

The instructions below use Unix shell syntax (Linux and macOS). On Windows, run
them in WSL or Git Bash, or adapt the path and `ln`/`cp` commands to PowerShell
equivalents.

### Step 1 — Install Pi

If you do not already have Pi installed, install it globally with npm:

```sh
npm install -g @mariozechner/pi-coding-agent
```

Confirm Pi is on your `PATH`:

```sh
pi --version
```

If you already run Pi, skip this step and use your existing install.

### Step 2 — Obtain the extension

The extension source lives in this repository (`pi_context_bonsai`), tracked as
a submodule of the `context-bonsai-agents` coordination repo. Clone it:

```sh
git clone https://github.com/Vibecodelicious/context-bonsai-agents.git
cd context-bonsai-agents
git submodule update --init pi_context_bonsai
```

After this you have the extension at `pi_context_bonsai/` inside your clone.

### Step 3 — Wire the extension into Pi's user-global extension directory

Pi auto-discovers extensions from `~/.pi/agent/extensions/`. An extension is a
directory there containing a `package.json` with a `pi.extensions` manifest.
Placing the extension in this user-global directory makes Pi load it on every
launch, from every working directory and project.

Create the extensions directory and copy the extension into it:

```sh
mkdir -p ~/.pi/agent/extensions
cp -R pi_context_bonsai ~/.pi/agent/extensions/context-bonsai
```

The extension imports Pi's published packages (`@mariozechner/pi-agent-core`,
`@mariozechner/pi-coding-agent`, `typebox`). Install its runtime dependencies in
place so those imports resolve:

```sh
cd ~/.pi/agent/extensions/context-bonsai
npm install --omit=dev
```

Pi loads the extension's TypeScript source directly; no separate build step is
required.

### Step 4 — Post-install verification

Launch Pi from any project directory — the extension is wired user-globally, so
the directory does not matter:

```sh
cd ~/your-project
pi
```

Inside Pi, send the prompt:

```
list the tools available to you
```

The response should include `context-bonsai-prune` and
`context-bonsai-retrieve` among the available tools. Their presence confirms Pi
discovered and loaded the extension.

If those names are missing, Pi did not load the extension. Check that:

- `~/.pi/agent/extensions/context-bonsai/package.json` exists and contains a
  `pi.extensions` field pointing at `./src/index.ts`;
- `~/.pi/agent/extensions/context-bonsai/node_modules/` exists (the
  `npm install --omit=dev` from Step 3 completed);
- you launched the published `pi`, not some other binary.

## Usage

Once loaded, the extension registers two model-facing tools:

- `context-bonsai-prune`
- `context-bonsai-retrieve`

The model decides when to use those tools based on injected guidance and
context-pressure reminders. Pruned ranges are hidden from active model context
and replaced with placeholders. Retrieval restores archived ranges by writing a
tombstone that supersedes the archive metadata.

## Security disclosure

- **What the extension reads.** The active Pi session transcript and Pi's
  session storage for that session, in order to resolve prune patterns, build
  placeholders, and record archive metadata.
- **Where archive state persists on disk.** Inside Pi's session storage for the
  running session, as Pi custom session entries (`context-bonsai:archive` and
  `context-bonsai:archive-clear`), written through Pi's own
  `pi.appendEntry` API. The extension writes to no other location.
- **What is transmitted to the LLM provider.** Placeholder summaries and index
  terms generated for archived ranges are visible in the active transcript and
  therefore reach the model in subsequent turns. Archived original content is
  hidden from the active transcript and is NOT transmitted to the model unless
  an explicit `context-bonsai-retrieve` call restores it.
- **Network egress.** The extension initiates no network calls of its own. All
  model traffic goes through Pi's existing provider configuration.

## Uninstall

1. Remove the extension directory:
   ```sh
   rm -rf ~/.pi/agent/extensions/context-bonsai
   ```
2. Pi will no longer load the extension on next launch.
3. Archive state lives inside Pi's session storage for the sessions where you
   used it (as `context-bonsai:archive` / `context-bonsai:archive-clear` custom
   entries). To remove it, delete the affected session(s) through Pi's normal
   session management. Sessions you never pruned in carry no Context Bonsai
   state.

Removing the extension directory returns Pi to its pre-install state; Pi itself
was never modified.

## Provenance and maintenance

This extension is certified against the published Pi release
`@mariozechner/pi-coding-agent@0.73.1`, verified live on 2026-07-06. The full
binding record — frozen package identity, drift scan, and the live end-to-end
run — is in [`docs/binding-verification-0.73.1.md`](docs/binding-verification-0.73.1.md).

This port is kept current by an AI self-maintenance system that forward-ports Context Bonsai onto new upstream releases. See the process specs in the parent repo: https://github.com/Vibecodelicious/context-bonsai-agents/tree/main/docs/agent-specs

## Related

- Parent planning repo: [`context-bonsai-agents`](https://github.com/Vibecodelicious/context-bonsai-agents).
- Per-agent spec: `docs/agent-specs/pi-context-bonsai-spec.md` (in the parent planning repo).
- A pinned `pi-mono` reference may be kept in the parent repo for testing; it
  carries no Context Bonsai code and is not part of the install path.

## Development

See [DEVELOPMENT.md](DEVELOPMENT.md).

```sh
npm install
npm test          # vitest run (unit + integration)
npm run typecheck # tsc --noEmit
```

End-to-end testing against an installed Pi is documented in
[docs/e2e-testing.md](docs/e2e-testing.md).
