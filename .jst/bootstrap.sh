#!/usr/bin/env bash
# .jst/bootstrap.sh: start this issue worktree's instance (written by jst-stack).
# The executor runs it with JST_INSTANCE set; by hand: JST_INSTANCE=<N> .jst/bootstrap.sh
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${JST_INSTANCE:-}" ]; then
  # An executor older than JST_INSTANCE: the plugin's formula (instance.sh number), unclaimed.
  : "${JST_ISSUE_KEY:?neither JST_INSTANCE nor JST_ISSUE_KEY is set}"
  min=$(sed -n 's/^INSTANCE_MIN=//p' stack.d/resources.conf); max=$(sed -n 's/^INSTANCE_MAX=//p' stack.d/resources.conf)
  JST_INSTANCE=$(( $(printf '%s' "$JST_ISSUE_KEY" | cksum | cut -d' ' -f1) % (max - min + 1) + min ))
fi
exec ./stack start --instance "$JST_INSTANCE"
