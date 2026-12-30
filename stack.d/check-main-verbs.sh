#!/usr/bin/env bash
# stack.d/check-main-verbs.sh: regression checks for the workspace ./stack's clone and discard (stack contract 4,
# JSW-129, JSW-133, JSW-151), in a scratch workspace: the real ./stack, two members (jira-sdlc-web, whose ./stack is a
# fake that records N in its owner file, with the real stack.d/resources.conf, which the root reads: it has none of its
# own; lib, a submodule named libname, its base trunk in its own stack.d/stack.conf), a vendor, a submodule that isn't
# in stack.d/stack.conf's MEMBERS), a
# scratch HOME (the real instance homes are never touched), faked uv/node/yarn. The root's clone, discard and update are
# its stack.d/main.sh (the stack plugin's example's) with its hooks; the host check is the member's (faked here).
#
#   bash stack.d/check-main-verbs.sh [<workspace>]     (default: this checkout)
#
# Exit 0 every check passed; 1 at least one failed, named on stdout.
set -u
WS=$(cd "${1:-$(dirname "$0")/..}" && pwd)
L=$(mktemp -d); trap 'chmod -R u+rwx "$L" 2>/dev/null; rm -rf "$L"' EXIT
export HOME="$L/home"; mkdir -p "$HOME" "$L/bin" "$L/wts"
export GIT_AUTHOR_NAME=check GIT_AUTHOR_EMAIL=check@localhost GIT_COMMITTER_NAME=check GIT_COMMITTER_EMAIL=check@localhost
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always   # local submodule URLs
for t in uv node yarn; do printf '#!/usr/bin/env bash\nexit 0\n' > "$L/bin/$t"; chmod +x "$L/bin/$t"; done
export JSW_UV="$L/bin/uv" JSW_NODE_BIN="$L/bin"
S="$HOME/.local/state/jsw"
PASS=0 FAIL=0
is() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); printf '  ok    %s\n' "$1"; else FAIL=$((FAIL + 1)); printf '  FAIL  %s (want %s, got %s)\n' "$1" "$3" "$2"; fi; }

# jira-sdlc-web: its fake ./stack. bootstrap records N (exclusively; exit 3 when another checkout holds it, or
# FAKE_STEP3: a step's own exit 3; FAKE_ALLRACED: every N found taken by $OTHER), teardown removes the owner file.
git init -q --bare -b development "$L/web.git"; git init -q -b development "$L/websrc"
cat > "$L/websrc/stack" <<'EOF'
#!/usr/bin/env bash
v=${1:-}; n=${3:-}; h="$HOME/.local/state/jsw/i$n"
me=$(readlink -f "$(git -C "$(dirname "$0")" rev-parse --show-superproject-working-tree)")
case $v in
  bootstrap) mkdir -p "$h"
    [ -z "${FAKE_ALLRACED:-}" ] || { echo "$OTHER" > "$h/owner"; exit 3; }
    if ( set -C; echo "$me" > "$h/owner" ) 2>/dev/null || [ "$(cat "$h/owner")" = "$me" ]; then
      [ -z "${FAKE_STEP3:-}" ] || { echo "::step-failed::Make the venv (exit 3)" >&2; exit 3; }; exit 0
    fi
    echo "refused: instance $n is held by $(cat "$h/owner")" >&2; exit 3 ;;
  stop) exit 0 ;;
  autostart) echo "autostart: ${2:-status} for ${STACK_MAIN_CHECKOUT:-}"; exit 1 ;;
  teardown) echo "teardown $n from $me" >&2; rm -f "$h/owner"; exit 0 ;;
  restart) echo "$2" >> "$HOME/restarted"; echo "said ${JSW_KEY_SAID:-0}" >> "$HOME/key-said"; exit 0 ;;
esac
# What the root's update reads of it, sourced: Dagster's work, and the line about a public secret key.
use_main() { :; }; load_env() { :; }
[ -n "${FAKE_OLDER:-}" ] || key_line() { [ -z "${FAKE_KEY:-}" ] || echo "  secret key: this app's is public"; }
install_xstate() { echo xstate >> "$HOME/xstate"; [ -z "${FAKE_NOXSTATE:-}" ]; }
dagster_busy() { [ -z "${FAKE_BUSY:-}" ] || { echo "busy: $FAKE_BUSY"; return 3; }; echo idle; }
EOF
chmod +x "$L/websrc/stack"; mkdir -p "$L/websrc/frontend/node_modules"; touch "$L/websrc/frontend/node_modules/.keep"
mkdir -p "$L/websrc/stack.d"; cp "$WS/jira-sdlc-web/stack.d/"{resources.conf,station.sh} "$L/websrc/stack.d/"
echo logs/ > "$L/websrc/.gitignore"
printf 'MEMBERS=none\nBASE_BRANCH=development\nPRODUCTION_BRANCH=main\nRELEASE_BUMP=minor\nRELEASE_MEMBERS=none\n' > "$L/websrc/stack.d/stack.conf"
git -C "$L/websrc" add -A; git -C "$L/websrc" commit -qm web; git -C "$L/websrc" remote add origin "$L/web.git"
git -C "$L/websrc" push -q origin development 2>/dev/null
# lib: named libname, at lib; its base trunk (its own stack.d/stack.conf, stack contract 4), which origin has apart from
# development
git init -q --bare -b development "$L/lib.git"; git init -q -b development "$L/libsrc"
git -C "$L/libsrc" commit -q --allow-empty -m lib; git -C "$L/libsrc" remote add origin "$L/lib.git"
git -C "$L/libsrc" push -q origin development 2>/dev/null
git -C "$L/libsrc" switch -q -c trunk; mkdir -p "$L/libsrc/stack.d"
printf 'MEMBERS=none\nBASE_BRANCH=trunk\nPRODUCTION_BRANCH=main\nRELEASE_BUMP=minor\nRELEASE_MEMBERS=none\n' > "$L/libsrc/stack.d/stack.conf"
git -C "$L/libsrc" add stack.d; git -C "$L/libsrc" commit -q -m trunk; git -C "$L/libsrc" push -q origin trunk 2>/dev/null
TRUNK=$(git -C "$L/libsrc" rev-parse HEAD)
# and a release tag on a commit no remote branch holds (as jira-sdlc-plugin's v0.8.1-lab.8): never a playground's work
git -C "$L/libsrc" switch -q -c release; git -C "$L/libsrc" commit -q --allow-empty -m release-only
git -C "$L/libsrc" tag v9.9.9-lab.1; git -C "$L/libsrc" push -q origin v9.9.9-lab.1 2>/dev/null
git -C "$L/libsrc" switch -q trunk; git -C "$L/libsrc" branch -q -D release

# the workspace
git init -q --bare -b development "$L/ws.git"; git init -q -b development "$L/main"; M="$L/main"
git -C "$M" remote add origin "$L/ws.git"
git -C "$M" submodule add -q -b development "$L/web.git" jira-sdlc-web 2>/dev/null
git -C "$M" submodule add -q --name libname "$L/lib.git" lib 2>/dev/null; git -C "$M/lib" checkout -q trunk
# vendor: a vendored library, not a member (stack contract 4): clone never initialises it
git -C "$M" submodule add -q -b development "$L/lib.git" vendor 2>/dev/null
mkdir -p "$M/stack.d"; cp "$WS/stack" "$M/stack"; cp "$WS/stack.d/"{lib.sh,main.sh} "$M/stack.d/"
printf '# Stack: scratch\n' > "$M/stack.d/STACK.md"
printf 'MEMBERS=jira-sdlc-web lib\nBASE_BRANCH=development\nPRODUCTION_BRANCH=main\nRELEASE_BUMP=minor\nRELEASE_MEMBERS=none\n' > "$M/stack.d/stack.conf"
git -C "$M" add -A; git -C "$M" commit -qm ws; git -C "$M" push -q -u origin development 2>/dev/null
git -C "$M/jira-sdlc-web" switch -q development; mkdir -p "$M/jira-sdlc-web/frontend/node_modules"

ws() { (cd "$M" && STACK_WORKTREES_DIR="${XWTS:-$L/wts}" ./stack "$@" 2>"$L/err"); }
last() { printf '%s\n' "$1" | tail -1; }
owners() { grep -lx "$1" "$S"/i*/owner 2>/dev/null | sed 's|.*/i\([0-9]*\)/owner|\1|' | paste -sd' ' -; }
nowners() { ls "$S"/i*/owner 2>/dev/null | wc -l | tr -d ' '; }
wt() { printf '%s' "$L/wts/worktree-playground-$1"; }
listed() { git -C "$M" worktree list | grep -c "playground-$1"; }

echo "== clone"
out=$(ws clone one); rc=$?
is "clone: exit 0, the lowest free N of PLAYGROUND_RANGE (8-15)" "$rc:$(last "$out" | jq -r .playground.instance)" 0:8
is "  …a member named unlike its path, cut from its own base (its own stack.conf's BASE_BRANCH)" "$(git -C "$(wt one)/lib" rev-parse HEAD)" "$TRUNK"
is "  …a submodule not in MEMBERS stays uninitialised" "$([ -e "$(wt one)/vendor/.git" ] && echo initialised || echo no)" no
out=$(FAKE_STEP3=1 ws clone two); rc=$?
is "a bootstrap step's own exit 3: clone exits 1" "$rc" 1
is "  …its line valid JSON, naming its one N" "$(last "$out" | jq -r .playground.instance 2>&1)" 9
is "  …the only N it holds, none other claimed" "$(owners "$(wt two)"):$(nowners)" 9:2
out=$(ws discard two --confirm); rc=$?
is "  …discard --confirm leaves no owner file of it" "$rc:$(owners "$(wt two)"):$(nowners)" 0::1
OTHER="$L/other"; mkdir -p "$OTHER"; export OTHER
before=$(nowners)
out=$(FAKE_ALLRACED=1 ws clone eleven); rc=$?
is "every N taken meanwhile: clone refuses (exit 2), printing no line" "$rc:$out" 2:
is "  …its worktree and branch taken back, no N held" \
  "$([ -e "$(wt eleven)" ] && echo wt):$(git -C "$M" branch --list playground/eleven):$(listed eleven):$(owners "$(wt eleven)")" "::0:"
grep -lx "$OTHER" "$S"/i*/owner | xargs rm -f
is "  …(the other checkout's removed, the homes as they were)" "$(nowners)" "$before"

# Review run 698: a path git still lists (an older worktree, its folder deleted: here a playground converted to an
# issue, its branches renamed, with an unpushed member commit) is never a clone's to remove.
ws clone conv >/dev/null; WC=$(wt conv)
git -C "$WC/jira-sdlc-web" commit -q --allow-empty -m issue-work; SHA=$(git -C "$WC/jira-sdlc-web" rev-parse HEAD)
git -C "$WC/jira-sdlc-web" branch -q -m playground/conv feature/XX-1-conv; git -C "$WC" branch -q -m playground/conv feature/XX-1-conv
ADM="$M/.git/worktrees/worktree-playground-conv"; rm -rf "$WC"
kept() { echo "$(git -C "$M" worktree list | grep -c 'playground-conv .*feature/XX-1-conv'):$(git --git-dir="$ADM/modules/jira-sdlc-web" --work-tree="$ADM/modules/jira-sdlc-web" cat-file -t "$SHA" 2>&1)"; }
out=$(ws clone conv); rc=$?
is "review run 698: the path still listed, clone refuses (exit 2) before making anything, naming it" \
  "$rc:$out:$(grep -c "git still lists a worktree at $WC" "$L/err")" "2::1"
is "  …the older worktree's entry and its member's unpushed commit kept" "$(kept)" 1:commit
is "  …no playground/conv branch made" "$(git -C "$M" branch --list playground/conv)" ""
out=$(ws clone conv --base nope); rc=$?
is "review run 698: one whose fetch would fail, refused the same, the entry and the commit kept" "$rc:$(kept)" 2:1:commit
out=$(ws clone fetchfail --base nope); rc=$?
is "a failed fetch, nothing listed there: exit 1, nothing made" \
  "$rc:$([ -e "$(wt fetchfail)" ] && echo wt):$(git -C "$M" branch --list playground/fetchfail):$(listed fetchfail)" "1:::0"

echo "== discard, the folder deleted by hand"
gone() { # gone <name> <member> <git commands in it>: a clone, a commit in the member, its folder deleted
  ws clone "$1" >/dev/null; (cd "$(wt "$1")/$2" && eval "$3") >/dev/null 2>&1; rm -rf "$(wt "$1")"
}
gone three jira-sdlc-web 'git commit -q --allow-empty -m on-the-branch'
N3=$(owners "$(wt three)")
out=$(ws discard three); rc=$?
is "a member's commit counted (exit 3)" "$rc:$(last "$out")" '3:{"would_lose": {"jira-sdlc-web": {"uncommitted": 0, "unpushed": 1}}}'
out=$(ws discard three --confirm); rc=$?
is "  …--confirm finishes from the main checkout" "$rc:$(last "$out")" "0:{\"discarded\": {\"name\": \"three\", \"path\": \"$(wt three)\", \"instance\": $N3}}"
is "  …the orphan torn down by the main checkout's stack, N free" "$(grep -c "teardown $N3 from $M" "$L/err"):$([ -e "$S/i$N3/owner" ] && echo held)" 1:
is "  …its worktree entry and admin dir gone" "$(listed three):$(ls "$M/.git/worktrees" | grep -c three)" 0:0
LIB='{"would_lose": {"lib": {"uncommitted": 0, "unpushed": 1}}}'
gone six lib 'git commit -q --allow-empty -m on-the-branch'
out=$(ws discard six); rc=$?
is "review run 694, 1: a member named unlike its path, its commit counted (exit 3)" "$rc:$(last "$out")" "3:$LIB"
gone seven jira-sdlc-web 'git switch -q --detach && git commit -q --allow-empty -m detached'
out=$(ws discard seven); rc=$?
is "review run 694, 2: a member's commit on a detached HEAD counted (exit 3)" "$rc:$(last "$out")" \
  '3:{"would_lose": {"jira-sdlc-web": {"uncommitted": 0, "unpushed": 1}}}'
gone eight lib 'git switch -q -c side && git commit -q --allow-empty -m side'
out=$(ws discard eight); rc=$?
is "review run 694, 2: a member's commit on another branch counted (exit 3)" "$rc:$(last "$out")" "3:$LIB"
gone twelve lib 'true'
out=$(ws discard twelve); rc=$?
is "review run 696: untouched, a commit held only by a tag isn't counted, discard exits 0" "$rc:$(last "$out" | jq -r 'keys[0]')" 0:discarded
gone fourteen lib 'echo x > stashed.txt && git add stashed.txt && git stash -q'
out=$(ws discard fourteen); rc=$?
is "a member's stash counted (exit 3)" "$rc:$(last "$out" | jq -r '.would_lose.lib.unpushed > 0')" 3:true
ws discard fourteen --confirm >/dev/null
ws clone fifteen >/dev/null
git -C "$(wt fifteen)" switch -q --detach; git -C "$(wt fifteen)" commit -q --allow-empty -m detached-root; rm -rf "$(wt fifteen)"
out=$(ws discard fifteen); rc=$?
is "the root detached: its commit counted (exit 3)" "$rc:$(last "$out")" '3:{"would_lose": {".": {"uncommitted": 0, "unpushed": 1}}}'
out=$(ws discard fifteen --confirm); rc=$?
is "  …--confirm removes its own git entry" "$rc:$(listed fifteen):$(ls "$M/.git/worktrees" | grep -c fifteen)" 0:0:0
ws clone dotdot >/dev/null
git -C "$(wt dotdot)" switch -q --detach; git -C "$(wt dotdot)" commit -q --allow-empty -m detached-root; rm -rf "$(wt dotdot)"
out=$(XWTS="$L/wts/../wts" ws discard dotdot); rc=$?
is "WORKTREES_DIR with ..: the detached root found, its commit counted (exit 3)" "$rc:$(last "$out")" '3:{"would_lose": {".": {"uncommitted": 0, "unpushed": 1}}}'
out=$(XWTS="$L/wts/../wts" ws discard dotdot --confirm); rc=$?
is "  …--confirm removes its own git entry" "$rc:$(listed dotdot)" 0:0
gone ten lib 'true'
git init -q --bare "$M/.git/worktrees/worktree-playground-ten/modules/stray"
out=$(ws discard ten --confirm); rc=$?
is "a git dir matching no submodule's name refuses (exit 2), even with --confirm" \
  "$rc:$(listed ten):$(grep -c 'modules/stray matches no submodule' "$L/err")" 2:1:1

echo "== discard, the folder there"
ws clone sixteen >/dev/null
is "  (the member's git dir has the release tag)" "$(git -C "$(wt sixteen)/lib" tag --list v9.9.9-lab.1)" v9.9.9-lab.1
out=$(ws discard sixteen); rc=$?
is "review run 696: untouched, a commit held only by a tag isn't counted, discard exits 0" "$rc:$(last "$out" | jq -r 'keys[0]')" 0:discarded
ws clone nine >/dev/null
(cd "$(wt nine)/lib" && git switch -q -c side && git commit -q --allow-empty -m side && git switch -q playground/nine)
out=$(ws discard nine); rc=$?
is "a member's other local branch counted (its git dir goes with the worktree)" "$rc:$(last "$out")" "3:$LIB"
ws clone four >/dev/null
chmod 000 "$(wt four)/jira-sdlc-web/.git"
out=$(ws discard four --confirm); rc=$?
chmod 644 "$(wt four)/jira-sdlc-web/.git"
is "a member that can't be read refuses (exit 2), the worktree stays" "$rc:$(listed four)" 2:1

echo "== update (stack.d/main.sh, with this ./stack's hooks)"
git -C "$L/websrc" pull -q origin development 2>/dev/null
printf '{}\n' > "$L/websrc/package.json"; mkdir -p "$L/websrc/frontend"; printf '{}\n' > "$L/websrc/frontend/package.json"
git -C "$L/websrc" add -A; git -C "$L/websrc" commit -qm deps; git -C "$L/websrc" push -q origin development 2>/dev/null
out=$(ws update); rc=$?
is "update: the member's new commit pulled, exit 0" "$rc:$(last "$out" | jq -r '.updated.repos | keys | join(",")')" 0:jira-sdlc-web
is "  …its install hook ran (yarn, the frontend's package.json)" "$(grep -c 'jira-sdlc-web: .*yarn install' "$L/err")" 1
is "  …nothing restarted (no service runs)" "$(last "$out" | jq -c .updated.restarted)" '[]'
REC="$M/jira-sdlc-web/logs/stack/last-update"
is "  …how it ended kept: ok" "$(sed -n 's/^ok=//p;s/^by=//p' "$REC" | paste -sd' ')" "1 hand"
# The app's secret key, while it is public (backlog 1105): the member's own line, after the update, on stderr.
is "  …a secret key of its own: nothing said of it" "$(grep -c 'secret key' "$L/err")" 0
out=$(FAKE_KEY=1 ws update); rc=$?
is "  …a public one: said once, exit 0, the JSON line still the last of stdout" \
  "$rc:$(grep -c "secret key: this app's is public" "$L/err"):$(last "$out" | jq -c .updated.restarted):$(grep -c 'secret key' <<<"$out")" "0:1:[]:0"
is "  …the last thing said" "$(tail -1 "$L/err")" "  secret key: this app's is public"
out=$(FAKE_KEY=1 FAKE_OLDER=1 ws update); rc=$?
is "  …a member whose stack doesn't know that line: nothing said, exit 0" "$rc:$(grep -ciE 'secret key|key_line' "$L/err")" 0:0
# XState (backend/xstate), installed by the member's own stack, and only when its lockfile changed.
is "XState: untouched by an update that doesn't change it" "$([ -e "$HOME/xstate" ] && echo installed)" ""
xlock() { mkdir -p "$L/websrc/backend/xstate"; echo "$1" > "$L/websrc/backend/xstate/yarn.lock"; git -C "$L/websrc" add -A; git -C "$L/websrc" commit -qm "xstate $1"; git -C "$L/websrc" push -q origin development 2>/dev/null; }
xlock one; out=$(ws update); rc=$?
is "  …a new lockfile: installed by the member's stack" "$rc:$(grep -c xstate "$HOME/xstate"):$(sed -n 's/^ok=//p' "$REC")" 0:1:1
xlock two; out=$(FAKE_NOXSTATE=1 ws update); rc=$?
is "  …its install failed: exit 1, and the record says so" "$rc:$(sed -n 's/^ok=//p;s/^reason=//p' "$REC" | paste -sd' ')" \
  "1:0 Install jira-sdlc-web failed: jira-sdlc-web: XState's install failed"
echo dirty >> "$M/jira-sdlc-web/stack"; out=$(ws update); rc=$?
is "update with a local change: the member skipped (exit 0), and the record says it isn't current" \
  "$rc:$(sed -n 's/^ok=//p;s/^reason=//p' "$REC" | paste -sd' ')" "0:0 not updated: jira-sdlc-web: uncommitted changes"
git -C "$M/jira-sdlc-web" checkout -q stack
out=$(ws autostart status); rc=$?
is "autostart: the member's, told the workspace's main checkout" "$rc:$out" "1:autostart: status for $M/jira-sdlc-web"

# A member from before stack.d/station.sh: its running services are still seen (the busy check, the restarts), its
# migrate still runs (no backup: that member has none), and no record is left.
W="$M/jira-sdlc-web"; setsid sleep 300 & SVC=$!   # it leads its group, as every service ./stack starts does
upstream() { git -C "$L/websrc" add -A; git -C "$L/websrc" commit -qm "$1"; git -C "$L/websrc" push -q origin development 2>/dev/null; }
echo venv/ >> "$L/websrc/.gitignore"; mkdir -p "$L/websrc/backend/server"; touch "$L/websrc/backend/server/manage.py"
git -C "$L/websrc" rm -q stack.d/station.sh; upstream "no station.sh"; ws update >/dev/null
rm -f "$REC"; mkdir -p "$W/venv/bin" "$W/logs/stack"
printf '#!/usr/bin/env bash\necho "$*" >> "$HOME/migrated"; echo "  Applying core.0001_x... OK"\n' > "$W/venv/bin/python"; chmod +x "$W/venv/bin/python"
printf '#!/usr/bin/env bash\necho postgres-id\n' > "$L/bin/docker"; chmod +x "$L/bin/docker"
for s in api dagster frontend; do echo $SVC > "$W/logs/stack/$s.pid"; done
echo x > "$L/websrc/backend/requirements.txt"; upstream "new packages"
pin=$(git -C "$W" rev-parse HEAD)
out=$(PATH="$L/bin:$PATH" FAKE_BUSY="run 7" ws update); rc=$?
is "a member with no station.sh: update refused while its Dagster works (exit 3), nothing pulled" \
  "$rc:$(last "$out" | grep -c 'run 7'):$(git -C "$W" rev-parse HEAD)" "3:1:$pin"
out=$(PATH="$L/bin:$PATH" ws update); rc=$?
is "  …idle: pulled, what it needs restarted" "$rc:$(last "$out" | jq -c .updated.restarted):$(paste -sd' ' "$HOME/restarted" 2>/dev/null)" '0:["api","dagster"]:api dagster'
is "  …told that the update says a public key itself" "$(sort -u "$HOME/key-said" 2>/dev/null)" "said 1"
is "  …migrated, as before" "$(cat "$HOME/migrated" 2>/dev/null):$(grep -c 'Applying core.0001_x' "$L/err")" "manage.py migrate --noinput:1"
is "  …no record left" "$([ -e "$REC" ] && echo record)" ""
kill $SVC; wait $SVC 2>/dev/null

out=$(cd "$(wt nine)" && ./stack update 2>&1); rc=$?
is "update from a worktree refuses (exit 2): the main checkout is the common dir's parent" \
  "$rc:$(grep -c 'is for the main checkout' <<<"$out")" 2:1

echo "== a bad resources.conf (the member's: the root has none, stack contract 4) is refused before anything"
cp "$M/jira-sdlc-web/stack.d/resources.conf" "$L/conf.good"
sed -i 's/^ISSUE_RANGE=.*/ISSUE_RANGE=60-127/' "$M/jira-sdlc-web/stack.d/resources.conf"
before=$(git -C "$M" worktree list | wc -l)
for v in "clone bad" "discard nine" "update" "land"; do
  # shellcheck disable=SC2086
  out=$(ws $v); rc=$?
  is "$v: exit 2, the misaligned range named" "$rc:$(grep -c 'ISSUE_RANGE (60-127)' "$L/err")" 2:1
done
is "  …nothing made or removed" "$(git -C "$M" worktree list | wc -l):$(git -C "$M" branch --list playground/bad)" "$before:"
cp "$L/conf.good" "$M/jira-sdlc-web/stack.d/resources.conf"

echo "== the PID files (item 978): the root reads the member's, by the same code"
EX="$WS/jira-sdlc-plugin/plugins/stack/skills/_shared/examples/vite-spa/stack.d"
block() { sed -n "/^# --- which processes are a service's/,/^# --- end of the block/p" "$1"; }
is "the block isn't empty, and is the member's own" "$([ -n "$(block "$WS/stack.d/lib.sh")" ] && [ "$(block "$WS/stack.d/lib.sh")" = "$(block "$WS/jira-sdlc-web/stack.d/lib.sh")" ] && echo same)" same
for f in lib.sh main.sh; do is "stack.d/$f is the stack plugin's, unchanged" "$(cmp -s "$WS/stack.d/$f" "$EX/$f" && echo same)" same; done
is "the member's main.sh too" "$(cmp -s "$WS/jira-sdlc-web/stack.d/main.sh" "$EX/main.sh" && echo same)" same

printf '\n%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
