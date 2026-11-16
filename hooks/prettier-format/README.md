---
name: 'Prettier Format'
description: 'Automatically formats changed files with Prettier after each agent turn'
tags: ['formatting', 'prettier', 'code-style']
---

This document is also available in [Chinese](./README-zh.md).

# Prettier Format Hook

Formats files changed during an agent turn with Prettier, keeping the working tree style-consistent before the turn ends.

## Overview

The hook is registered for `agentStop`, so it runs once per turn instead of only when the session ends:

1. Collects changed files: tracked modifications against `HEAD` plus untracked, non-ignored files.
2. Runs `prettier --write --ignore-unknown` on that set.
3. Uses the project's existing `.prettierrc` / `.prettierignore`.

It exits quietly when there is nothing to do: no changed files, not a git repository, or Prettier unavailable.

## Features

- **Per-turn formatting**: runs after every agent turn, not only when the session ends.
- **Untracked files included**: new files are formatted too, unlike a plain `git diff HEAD`.
- **No network access**: resolves `node_modules/.bin/prettier` first and never installs packages.
- **Never blocks the agent**: diagnostics go to stderr, stdout always contains `{}`.

## Installation

1. Copy this folder to `.github/hooks/prettier-format/` in your repository.
2. Register the hook in a top-level config file such as `.github/hooks/format.json` (see below).
3. Ensure the script is executable:

   ```bash
   chmod +x .github/hooks/prettier-format/format.sh
   ```

## Configuration

The hook is registered in `.github/hooks/format.json`. `agentStop` fires at the end of every agent turn:

```json
{
  "version": 1,
  "hooks": {
    "agentStop": [
      {
        "type": "command",
        "bash": ".github/hooks/prettier-format/format.sh",
        "timeoutSec": 60
      }
    ]
  }
}
```

Keep hook configuration at the top level of `.github/hooks/`. The Copilot harness reads `.github/hooks/*.json` (direct children only), so a `hooks.json` placed inside a subfolder is not discovered. The deprecated Local harness does scan subfolders, which is why older setups relied on it.

Event choice: `agentStop` for per-turn work, `sessionEnd` for teardown only.

## Requirements

- **Prettier**: installed in the project (`npm install --save-dev prettier`), globally, or reachable via `npx --no-install`.
- **Git**: the script must run inside a git working tree.

## Customization

You can modify `format.sh` to:

- Use a different formatter (e.g. `eslint --fix`).
- Change which file sets are collected.
- Return a decision object instead of `{}` if formatting errors must stop the turn.
