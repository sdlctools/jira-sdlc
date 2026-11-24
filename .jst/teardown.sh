#!/usr/bin/env bash
# .jst/teardown.sh: stop and remove this issue worktree's instance (written by jst-stack).
# Run it by hand before removing the worktree: JST_INSTANCE=<N> .jst/teardown.sh (or with
# JST_ISSUE_KEY set, as the executor's bootstrap does).
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${JST_INSTANCE:-}" ]; then
  : "${JST_ISSUE_KEY:?neither JST_INSTANCE nor JST_ISSUE_KEY is set}"
  min=$(sed -n 's/^INSTANCE_MIN=//p' stack.d/resources.conf); max=$(sed -n 's/^INSTANCE_MAX=//p' stack.d/resources.conf)
  JST_INSTANCE=$(( $(printf '%s' "$JST_ISSUE_KEY" | cksum | cut -d' ' -f1) % (max - min + 1) + min ))
fi
./stack stop --instance "$JST_INSTANCE"
exec ./stack teardown --instance "$JST_INSTANCE"
