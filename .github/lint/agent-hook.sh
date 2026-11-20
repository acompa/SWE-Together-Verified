#!/bin/sh
# Runs this repo's prek lint hooks for coding agents. Each harness's hook config
# calls it (Claude Code, Codex, Pi, oh-my-pi, Antigravity); see
# .github/actions/ci/README.md in Not-Diamond/ai-infrastructure.
#   agent-hook.sh start [antigravity]   session start: install the prek commit hook
#   agent-hook.sh files PATH...         lint these files; on failure print to stderr, exit 2
#   agent-hook.sh edit FORMAT           lint the files in a harness's post-edit JSON on stdin;
#                                       FORMAT is claude, codex or antigravity
#   agent-hook.sh pending               Antigravity, before each model call: report queued failures
# Edit this file only in Not-Diamond/ai-infrastructure (.github/lint/agent-hook.sh).
# Each repo holds an exact copy at the same path; the ci action's lint-config
# check fails when the copy differs.

prek() { uvx prek@0.5.4 "$@"; }
# Without jq the harness's JSON can't be read; say so rather than pass silently.
case $1 in
  edit | pending)
    command -v jq >/dev/null || { echo "agent-hook.sh needs jq; install it (brew install jq)." >&2; exit 2; }
    ;;
esac

mode=$1
shift
root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
pending="$(git -C "$root" rev-parse --absolute-git-dir)/agent-hook-pending"

case $mode in
  start)
    (cd "$root" && prek install) >/dev/null 2>&1
    if [ "${1:-}" = antigravity ]; then
      : >"$pending" # findings queued in an earlier session are stale
      echo '{}'
    fi
    exit 0
    ;;
  pending)
    if [ -s "$pending" ]; then
      jq -Rs '{injectSteps: [{systemMessage: {systemMessage: ("The lint hook reported problems with your last edits. Fix them; do not suppress lint findings:\n" + .)}}]}' "$pending"
      : >"$pending"
    else
      echo '{}'
    fi
    exit 0
    ;;
esac

format=""
# The script and the harness disagree about the input, so linting would silently
# stop; tell the agent instead.
fail() {
  msg="agent-hook.sh: $1"
  if [ "$format" = antigravity ]; then
    printf '%s\n' "$msg" >>"$pending"
    echo '{}'
    exit 0
  fi
  echo "$msg" >&2
  exit 2
}
missing() { fail "no $1 in $format hook input; the harness's format may have changed."; }
if [ "$mode" = edit ]; then
  format=$1
  in=$(cat)
  base=$(printf '%s' "$in" | jq -r '.cwd // empty' 2>/dev/null)
  case $format in
    claude)
      paths=$(printf '%s' "$in" | jq -er '.tool_input.file_path | strings' 2>/dev/null) ||
        missing .tool_input.file_path
      ;;
    codex)
      patch=$(printf '%s' "$in" | jq -er '(.tool_input.command // .tool_input.input) | strings' 2>/dev/null) ||
        missing .tool_input.command
      # apply_patch names files on "*** Add File:", "*** Update File:" and "*** Move to:" lines;
      # a patch that only deletes files names none.
      paths=$(printf '%s\n' "$patch" | sed -nE 's/^\*\*\* (Add File|Update File|Move to): //p')
      ;;
    antigravity)
      paths=$(printf '%s' "$in" | jq -er '.toolCall.args.TargetFile | strings' 2>/dev/null) ||
        missing .toolCall.args.TargetFile
      ;;
    *) echo "agent-hook.sh: unknown format $format" >&2; exit 1 ;;
  esac
  # One path per line; relative paths are relative to the harness's cwd.
  set --
  while IFS= read -r p; do
    [ -n "$p" ] && set -- "$@" "$p"
  done <<EOF
$paths
EOF
  if [ -n "$base" ]; then cd "$base" || exit 0; fi
fi

# Absolute paths, so they survive the cd to the repo root.
named=$*
n=$#
while [ "$n" -gt 0 ]; do
  p=$1
  shift
  [ -f "$p" ] && set -- "$@" "$(cd "$(dirname "$p")" && pwd -P)/$(basename "$p")"
  n=$((n - 1))
done
# Added, updated and moved files exist, and deletion-only edits name none,
# so named-but-missing files mean the paths were resolved wrongly.
[ -n "$named" ] && [ $# -eq 0 ] && fail "none of the edited files exist from $PWD: $named"
cd "$root" || exit 0

[ $# -gt 0 ] || { [ "$format" = antigravity ] && echo '{}'; exit 0; }
command -v uvx >/dev/null || fail "needs uv to run prek; install it (brew install uv)."
if out=$(prek run --files "$@" 2>&1); then
  [ "$format" = antigravity ] && echo '{}'
  exit 0
fi
# Antigravity's PostToolUse can't answer the agent, so queue the failures for `pending`.
if [ "$format" = antigravity ]; then
  printf '%s\n' "$out" >>"$pending"
  echo '{}'
  exit 0
fi
printf '%s\nFix these lint findings; do not suppress them.\n' "$out" >&2
exit 2
