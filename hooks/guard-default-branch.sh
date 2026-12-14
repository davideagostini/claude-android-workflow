#!/bin/bash
# PreToolUse (Bash): blocks `git commit` and `git push` on the default branch,
# and pushes that target it. A push that only deletes other branches is allowed
# from the default branch. Exit 2 = blocked, stderr is the reason Claude sees.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

input=$(cat)
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')

# Only git commit / git push (also `git -C <dir>` / `git -c k=v`, also after && ; or "(").
# It reads the text, it doesn't parse the shell: it covers the common cases, it is
# not a security boundary (quoted paths with spaces, aliases, `cd` in the middle of a
# command slip through).
git_re='(^|[;&|([:space:]])git([[:space:]]+-[Cc][[:space:]]+[^[:space:]]+)*[[:space:]]+'
printf '%s' "$cmd" | grep -Eq "${git_re}(commit|push)([[:space:]]|$)" || exit 0

# resolve <path> <base>: <path> as an absolute path (~ and relative paths handled).
resolve() {
  local p="$1"
  p="${p#[\"\']}"; p="${p%[\"\']}"
  case "$p" in
    \~) p="$HOME" ;;
    \~/*) p="$HOME/${p#\~/}" ;;
    /*) ;;
    *) p="$2/$p" ;;
  esac
  printf '%s' "$p"
}

# The repository the command acts on: `cd <dir>` at the start of the command, then
# `git -C <dir>`, else the session's cwd. A path that is not a repository is ignored.
dir="${cwd:-${CLAUDE_PROJECT_DIR:-.}}"
path_re='([^[:space:];&|]+)'
cd_re="^[[:space:]]*cd[[:space:]]+${path_re}[[:space:]]*(&&|;)"
gitc_re="git[[:space:]]+-C[[:space:]]+${path_re}"
if [[ "$cmd" =~ $cd_re ]]; then
  cand=$(resolve "${BASH_REMATCH[1]}" "$dir")
  git -C "$cand" rev-parse --git-dir >/dev/null 2>&1 && dir="$cand"
fi
if [[ "$cmd" =~ $gitc_re ]]; then
  cand=$(resolve "${BASH_REMATCH[1]}" "$dir")
  git -C "$cand" rev-parse --git-dir >/dev/null 2>&1 && dir="$cand"
fi

protected=$(aw_default_branches "$dir")

current=$(git -C "$dir" branch --show-current 2>/dev/null)

# Skipping git's own hooks would skip the plugin's pre-commit and pre-push hooks.
# The user can still do it on purpose, from their own shell.
if printf '%s' "$cmd" | grep -Eq "${git_re}(commit|push)([[:space:]][^;&|]*)?[[:space:]]--no-verify([[:space:]]|$)" \
  || printf '%s' "$cmd" | grep -Eq "${git_re}commit([[:space:]][^;&|]*)?[[:space:]]-[a-zA-Z]*n[a-zA-Z]*([[:space:]]|$)"; then
  echo "Blocked: --no-verify skips the git hooks. If it is really needed, ask the user to run the command." >&2
  exit 2
fi

# only_deletes_other_branches: true when the command is one push that only deletes
# branches (`--delete`/`-d`, or `:<branch>` refspecs), none of them a protected one.
# Cleaning up a merged branch from the default branch touches nothing there.
only_deletes_other_branches() {
  local n seg tok remote="" flag=no refs=0 colons=0 deleted="" b p
  local -a toks
  n=$(printf '%s' "$cmd" | grep -Eo "${git_re}(commit|push)([[:space:]]|$)" | wc -l)
  [ "$n" -eq 1 ] || return 1
  seg=$(printf '%s' "$cmd" | grep -Eo "${git_re}push([[:space:]][^;&|]*)?" | head -1)
  seg=${seg#*push}
  read -r -a toks <<< "$seg"
  for tok in ${toks[@]+"${toks[@]}"}; do
    case "$tok" in
      --delete | -d) flag=yes ;;
      -*) ;;
      *)
        if [ -z "$remote" ]; then remote=$tok; continue; fi
        refs=$((refs + 1))
        case "$tok" in :*) colons=$((colons + 1)); tok=${tok#:} ;; esac
        deleted="$deleted ${tok#refs/heads/}"
        ;;
    esac
  done
  [ "$refs" -gt 0 ] || return 1
  [ "$flag" = yes ] || [ "$colons" -eq "$refs" ] || return 1
  for b in $deleted; do
    for p in $protected; do [ "$b" = "$p" ] && return 1; done
  done
  return 0
}
only_deletes_other_branches && exit 0

for branch in $protected; do
  if [ "$current" = "$branch" ]; then
    echo "Blocked: you are on '$branch', the default branch. Create a branch first (only if the user asked for one)." >&2
    exit 2
  fi
  if printf '%s' "$cmd" | grep -Eq "${git_re}push([[:space:]][^;&|]*)?[[:space:]:+](refs/heads/)?${branch}([[:space:];&|)]|$)"; then
    echo "Blocked: this push targets '$branch', the default branch." >&2
    exit 2
  fi
done

exit 0
