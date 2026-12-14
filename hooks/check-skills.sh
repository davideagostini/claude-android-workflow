#!/bin/bash
# SessionStart hook: warns when the Android skills listed under "skills" in the project
# data are not installed, so nobody writes code without the skill the project relies on.
#
# - A skill counts as installed when <dir>/<id>/SKILL.md exists in the user's skills
#   folder (${CLAUDE_CONFIG_DIR:-~/.claude}/skills) or in the project's .claude/skills,
#   in this checkout or in the main one (a worktree reads the main checkout's data).
# - Missing ones: a message to the user (systemMessage) and to Claude (additionalContext),
#   with the `android skills add <id>` command for each.
# - Silent (no output, exit 0) without project data, without "skills", with every skill
#   present, outside a git repository, or without jq. No network.
set -u
. "$(dirname "$0")/lib.sh"

command -v jq >/dev/null 2>&1 || exit 0

input=$(cat)
dir=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)
dir="${dir:-${CLAUDE_PROJECT_DIR:-.}}"
root=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || exit 0
config=$(aw_config "$root") || exit 0
main=$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
main=$(dirname "$main")
user_skills="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills"

# Plain strings, not arrays: an empty array trips `set -u` in bash before 4.4.
list=""
cmds=""
while IFS= read -r id; do
  # Skill IDs are folder names: anything else is a typo in the project data, not a skill.
  case "$id" in
    "" | *[!A-Za-z0-9._-]* | .*) continue ;;
  esac
  for base in "$user_skills" "$root/.claude/skills" "$main/.claude/skills"; do
    [ -f "$base/$id/SKILL.md" ] && continue 2
  done
  list="${list:+$list, }$id"
  cmds="${cmds:+$cmds
}android skills add $id"
done < <(jq -r '.skills // [] | if type == "array" then .[] else empty end | strings' "$config" 2>/dev/null)

[ -z "$list" ] && exit 0

jq -n --arg list "$list" --arg cmds "$cmds" '{
  systemMessage: ("android-workflow: this project uses Android skills that are not installed: \($list). Install them, then restart the session:\n\($cmds)"),
  hookSpecificOutput: {
    hookEventName: "SessionStart",
    additionalContext: ("android-workflow: the project data lists Android skills that are not installed here: \($list). Before writing code that one of them would guide, tell the user they are missing and how to install them (then restart the session):\n\($cmds)")
  }
}'
