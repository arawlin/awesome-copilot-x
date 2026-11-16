#!/usr/bin/env bash
#
# Formats files changed in the current turn.
# Hook contract: diagnostics go to stderr, stdout must stay valid JSON.

# Do not abort on the first failure: a formatting problem must never break a turn.
set -uo pipefail

log() { printf '%s\n' "$*" >&2; }

# Emit an empty decision object so the agent always continues.
finish() { printf '{}\n'; exit 0; }

# Drain the event payload from stdin; unread input can surface as EPIPE upstream.
if [ ! -t 0 ]; then
  cat > /dev/null
fi

if ! git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
  log "Not a git repository. Skipping formatting."
  finish
fi

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || REPO_ROOT=""
if [ -z "$REPO_ROOT" ]; then
  log "Unable to resolve repository root. Skipping formatting."
  finish
fi
cd "$REPO_ROOT" || finish

# Prefer the project-local binary, then a global one, and only then npx.
# `npx --no-install` prevents a network fetch that would blow the hook timeout.
if [ -x "./node_modules/.bin/prettier" ]; then
  PRETTIER=("./node_modules/.bin/prettier")
elif command -v prettier > /dev/null 2>&1; then
  PRETTIER=("prettier")
elif command -v npx > /dev/null 2>&1; then
  PRETTIER=("npx" "--no-install" "prettier")
else
  log "Prettier not found. Skipping formatting."
  finish
fi

FILES=()

# Tracked changes (staged + unstaged) against HEAD.
if git rev-parse --verify HEAD > /dev/null 2>&1; then
  while IFS= read -r -d '' file; do
    FILES+=("$file")
  done < <(git diff --name-only --diff-filter=ACM -z HEAD)
else
  # Repository without commits yet: treat every tracked file as changed.
  while IFS= read -r -d '' file; do
    FILES+=("$file")
  done < <(git ls-files -z)
fi

# Untracked files are invisible to `git diff HEAD`; without this they never get formatted.
while IFS= read -r -d '' file; do
  FILES+=("$file")
done < <(git ls-files --others --exclude-standard -z)

if [ ${#FILES[@]} -eq 0 ]; then
  log "No changed files. Skipping formatting."
  finish
fi

log "Running Prettier on ${#FILES[@]} changed file(s)..."
if ! "${PRETTIER[@]}" --write --ignore-unknown -- "${FILES[@]}" >&2; then
  log "Prettier reported errors; files may be partially formatted."
fi

log "Formatting complete."
finish
