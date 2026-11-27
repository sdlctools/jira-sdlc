#!/usr/bin/env bash
# .jst/teardown.sh: stop and remove this issue worktree's instance (written by jst-stack).
# Run it by hand before removing the worktree: it tears down the instance this worktree
# claimed (JST_INSTANCE=<N> to name it).
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${JST_INSTANCE:-}" ]; then
  # This worktree's claim (instance.sh lookup), never the issue key's hash.
  prefix=$(sed -n 's/^NAME_PREFIX=//p' stack.d/resources.conf); here=$(pwd -P)
  JST_INSTANCE=$(for f in "$HOME/.local/state/$prefix"/i*/owner; do
    [ "$(cat "$f" 2>/dev/null)" != "$here" ] || { f=${f%/owner}; echo "${f##*/i}"; }; done)
  case $JST_INSTANCE in
    '') echo "teardown: $here has no instance claimed: nothing to tear down" >&2; exit 2 ;;
    *[!0-9]*) echo "teardown: $here holds several instances (${JST_INSTANCE//$'\n'/ }): JST_INSTANCE=<N> .jst/teardown.sh" >&2; exit 2 ;;
  esac
fi
./stack stop --instance "$JST_INSTANCE"
./stack teardown --instance "$JST_INSTANCE"
# The worktree is about to go: release its claim (instance.sh release), never another's.
owner="$HOME/.local/state/$(sed -n 's/^NAME_PREFIX=//p' stack.d/resources.conf)/i$JST_INSTANCE/owner"
[ "$(cat "$owner" 2>/dev/null)" != "$(pwd -P)" ] || rm -f "$owner"
