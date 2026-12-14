#!/bin/bash
# Installs the plugin's git hooks (pre-commit, pre-push) in a repository, as copies.
#
#   install-git-hooks.sh <dir>           install or update them
#   install-git-hooks.sh <dir> --check   only report: missing | current <v> | outdated <v> | blocked <why>
#                                        (<v> is the version written in the installed copy),
#                                        plus a note in brackets when a global hooksPath is set
#
# The hooks go in the repository's common git dir, so every worktree shares them, and
# they are never committed. They are copies, not links to the plugin: the installed
# plugin lives in a folder named after its version, which changes on every update.
# It never overwrites a hook it did not install, and it steps aside when the repository
# sets core.hooksPath (husky, lefthook...). A core.hooksPath set outside the repository
# (global or system, for example by a tool that then calls the repository's own hooks)
# does not stop it: it installs and adds a note, since whether these hooks run depends
# on what that path does.
set -u

here="$(cd "$(dirname "$0")" && pwd)"
dir="${1:-.}"
mode="${2:-install}"

version=$(jq -r '.version // "unknown"' "$here/../.claude-plugin/plugin.json" 2>/dev/null)
if ! common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>&1); then
  # Say what git said: "not a repository" is only one of the reasons it can fail.
  echo "blocked git failed in $dir: $(printf '%s' "$common" | head -1)"
  exit 1
fi
hooks="$common/hooks"
marker='# android-workflow-hook'

if path=$(git -C "$dir" config --local --get core.hooksPath 2>/dev/null) ||
   path=$(git -C "$dir" config --worktree --get core.hooksPath 2>/dev/null); then
  echo "blocked core.hooksPath is set ($path): the project manages its hooks with another tool"
  exit 3
fi
note=
if path=$(git -C "$dir" config --get core.hooksPath 2>/dev/null); then
  note=" (core.hooksPath $path is set outside this repository: these hooks run only if what it points to calls the repository's own hooks)"
fi

# The content decides, not the version: a plugin update that doesn't touch the hooks
# leaves them current. The marker line, which carries the version, is left out.
same() { diff -q <(grep -v "^$marker" "$1") <(grep -v "^$marker" "$2") >/dev/null 2>&1; }

state=current
installed=
for name in pre-commit pre-push; do
  target="$hooks/$name"
  if [ ! -e "$target" ]; then
    state=missing
  elif ! grep -q "^$marker" "$target"; then
    echo "blocked $name already exists and was not installed by this plugin"
    exit 3
  else
    installed=$(grep "^$marker" "$target" | head -1 | cut -d' ' -f3)
    [ "$state" = current ] && ! same "$target" "$here/git/$name" && state=outdated
  fi
done
if [ "$state" = current ] && ! cmp -s "$hooks/android-workflow-lib.sh" "$here/lib.sh"; then
  [ -e "$hooks/android-workflow-lib.sh" ] && state=outdated || state=missing
fi
[ "$state" = outdated ] && state="outdated $installed"

if [ "$mode" = --check ]; then
  if [ "$state" = current ]; then echo "current ${installed:-$version}$note"; else echo "$state$note"; fi
  exit 0
fi

mkdir -p "$hooks"
cp "$here/lib.sh" "$hooks/android-workflow-lib.sh"
for name in pre-commit pre-push; do
  sed "s/@VERSION@/$version/" "$here/git/$name" > "$hooks/$name"
  chmod +x "$hooks/$name"
done
echo "installed $version in $hooks$note"
