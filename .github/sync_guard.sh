#!/usr/bin/env bash
# Decide whether the fork may merge upstream commit $1 (the S53ZO archive).
# Run inside a clone of the fork with main checked out and the upstream commit fetched.
#
#   sync_guard.sh <upstream_sha> [accept_sha]
#
# Exit 0 = safe to merge, 1 = refuse (reason printed), 2 = nothing new.
# A copy of this file lives in the fork as .github/sync_guard.sh; keep them identical.
set -euo pipefail

UP=${1:?upstream sha required}
ACCEPT=${2:-}
MAX_DELETIONS=${MAX_DELETIONS:-200}

if git merge-base --is-ancestor "$UP" HEAD; then
  echo "Nothing new: upstream $UP is already in main."
  exit 2
fi

if ! BASE=$(git merge-base HEAD "$UP"); then
  echo "REFUSED: main and upstream $UP share no history."
  exit 1
fi

if [ -n "$ACCEPT" ] && [ "$ACCEPT" = "$UP" ]; then
  echo "Accepted by owner without checks: $UP"
  exit 0
fi

# History rewrite upstream: old upstream commits would show up as "ours".
# Our own commits only ever touch .github/ (or nothing, for heartbeat commits).
rewritten=$(git log --no-merges --format= --name-only "$UP..HEAD" | grep -v '^$' | grep -v '^\.github/' | head -n 100 || true)
if [ -n "$rewritten" ]; then
  echo "REFUSED: upstream history was rewritten; these files are only in our copy now:"
  echo "$rewritten"
  exit 1
fi

# Upstream must never touch the folders we own.
ours=$(git diff --no-renames --name-only "$BASE" "$UP" -- .github ve3axc | head -n 100)
if [ -n "$ours" ]; then
  echo "REFUSED: upstream changed files in .github/ or ve3axc/:"
  echo "$ours"
  exit 1
fi

# Mass deletion (renames count as deletions). RECONSTRUCTED_LOGS/ is rebuilt upstream and not loaded.
deleted=$(git diff --no-renames --diff-filter=D --name-only "$BASE" "$UP" | grep '\.log$' | grep -v '^RECONSTRUCTED_LOGS/' || true)
count=$(printf '%s' "$deleted" | grep -c . || true)
if [ "$count" -gt "$MAX_DELETIONS" ]; then
  echo "REFUSED: upstream $UP deletes or renames $count logs (limit $MAX_DELETIONS). First 100:"
  printf '%s\n' "$deleted" | head -n 100
  echo "If this is fine, run the sync by hand with accept_upstream_sha=$UP"
  exit 1
fi

echo "OK: upstream $UP checked ($count logs deleted, limit $MAX_DELETIONS)."
exit 0
