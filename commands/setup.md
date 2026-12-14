---
description: Set up this Android project for the android-workflow plugin (worktrees, build hook, /ticket)
---

# Set up the project

Prepare the current Android project for the plugin. **Show every change first and write
only after the user confirms.** Answer in the user's language.

The setup is **local by default**: nothing is committed, teammates see no change. The
files the plugin needs are hidden from git through `.git/info/exclude`, which is never
pushed and is shared by every worktree of the repository.

## 1. Check the project

- **Not from a worktree.** Compare `git rev-parse --path-format=absolute --git-dir` with
  `git rev-parse --path-format=absolute --git-common-dir`. If they differ, this session
  is in a worktree (for example one started with `claude -w`): it can't write into the
  main checkout, where the setup's files go. Stop before reading or proposing anything,
  and tell the user to run `/android-workflow:setup` from the main checkout, the parent
  folder of the common git dir (print its path), in a session started there without `-w`.
- It is a git repository with `./gradlew` at the root. Otherwise stop.
- Read what already exists: `.claude/android-workflow.json`, `.worktreeinclude`,
  `.gitignore`, `.git/info/exclude`, `.claude/settings.json`, `.claude/commands/`,
  `.claude/hooks/`, CLAUDE.md. Report what you found.
- **Overlaps**: a project hook that compiles on Stop, a default-branch guard, or a
  project `/ticket` command duplicate what the plugin does. Plugin hooks run **in
  addition to** project hooks, so two build hooks would compile twice.
  - Committed (shared with the team): leave them. Set `"verifyBuildHook": false` in the
    project data so the plugin's build hook steps aside. A second default-branch guard is
    harmless (both block the same thing). The project's `/ticket` keeps its bare name;
    the plugin's is `/android-workflow:ticket`.
  - Local only (not committed): propose removing them, and remove only on a yes.

## 2. Project data → `.claude/android-workflow.json`

This table is the reference for the file's keys: `/android-workflow:ticket`, the hooks
and the README point here. Propose values, read from the build files, and let the user
correct them. Settle `gradleArgs` first: every Gradle command below uses it.

| Key | How to find it |
|---|---|
| `gradleArgs` | Optional list of strings, one per argument, added after the tasks on every Gradle call the plugin makes (Stop hook, `/android-workflow:ticket` Verify, the checks of this setup). Example: `["-Dorg.gradle.java.home=/Applications/Android Studio.app/Contents/jbr/Contents/Home"]`. Look for what the project's CLAUDE.md says to always pass to Gradle; omit otherwise. The file is local, so a path that only exists on this machine is fine. |
| `compileTask` | `:app:compile<Variant>Kotlin` for the reference variant. With product flavors, ask which flavor is the reference (the project's CLAUDE.md may say). |
| `testTasks` | A list: one unit test task per module that has `src/test`, for the reference variant. The name depends on the module: `:app:test<Variant>UnitTest` for a module with flavors, `:feature:x:testDebugUnitTest` for a library without flavors. Check each one with `./gradlew <task> <gradleArgs> --dry-run`. |
| `checkTasks` | Optional list, run by `/android-workflow:ticket` at Verify (never by the Stop hook). Look in the build files for ktlint (`ktlintCheck`), detekt (`detekt`), spotless (`spotlessCheck`) and propose the tasks found. Android lint (`:app:lint<Variant>`) only if the user wants it: say that it is slow. |
| `runTarget` | `app@<variant>` for `android run`; omit if there is no app module |
| `defaultBranch` | Only if `origin/HEAD` is missing and the user doesn't want to set it (step 4). Omit otherwise. |
| `skills` | Optional list of Android skill IDs the project relies on (the names `android skills add` takes). A session that starts without one of them warns the user (SessionStart hook). Read the dependencies in the version catalog and build files, compare them with what `android skills list --long` offers, and propose a short list; the user chooses. Omit if the user wants none. |
| `verifyBuildHook` | `false` only if the project already has its own committed build hook (step 1); omit otherwise |

Verify `compileTask` exists: `./gradlew <compileTask> <gradleArgs> --dry-run`. Here and
below, `<gradleArgs>` means each item of the list as one quoted argument, or nothing.

An existing file with `testTask` (a single string, the old format): propose replacing it
with `testTasks`. An existing file with a `jira` key: the plugin no longer uses Jira (the
ticket is the GitHub issue); propose removing the key.

## 3. Files a worktree needs → `.worktreeinclude`

A worktree holds only tracked files. List the ignored files that the build needs:

```bash
git status --ignored --porcelain | grep '^!!' \
  | grep -v -E '/build/|\.gradle/|\.idea/|\.kotlin/|\.DS_Store|/\.cxx/'
```

Typical: `local.properties`, `keystore.properties`, `google-services.json`, local AARs,
assets kept out of git. Propose a `.worktreeinclude` (gitignore syntax). The project data
file does not need to be in it: the plugin reads it from the main checkout. Never read
the content of secret files
(properties, keystores, `.env`): their names are enough.

## 4. Default branch and hiding from git

The default-branch guard reads `origin/HEAD`. Check it:
`git symbolic-ref refs/remotes/origin/HEAD`. If it is missing, the guard protects both
`main` and `master`, which is wrong for a project whose default is, say, `develop`.
Propose `git remote set-head origin --auto`: it asks the remote once (network) and
changes only the local git config. If the user says no, set `defaultBranch` in the
project data.



Append to `.git/info/exclude` (create it if missing), only the lines not already ignored:

```
/.claude/worktrees/
/.worktreeinclude
/.claude/android-workflow.json
```

If the project already tracks `.worktreeinclude` or ignores `.claude/worktrees/` in
`.gitignore`, leave those as they are and skip the matching lines.

`.worktreeinclude` is read from the main checkout's working tree, so it works even when
it is untracked: the copy is local and nothing is committed.

## 5. Git hooks and GitHub protection

The guard hook reads the text of Claude's commands, so `!` commands, aliases or
`sh -c` slip through. The git hooks block at the git level, whoever runs the command.

- `bash "${CLAUDE_PLUGIN_ROOT}/hooks/install-git-hooks.sh" . --check` reports one of:
  - `missing` → propose installing `pre-commit` and `pre-push`. They block commits on the
    default branch and pushes that update it. They go in the common git dir, so every
    worktree shares them, and they are never committed. They block the user's own
    commits on the default branch too; `--no-verify` skips them on purpose.
  - `outdated <version>` → propose updating them.
  - `current <version>` → nothing to do.
  - `blocked ...` → say why (another hook already there, or `core.hooksPath` set by
    husky or lefthook in this repository) and install nothing. Never overwrite a hook.
  - Any state followed by a note `(core.hooksPath ... is set outside this repository ...)`:
    a global or system `core.hooksPath` (another tool on this machine) decides which hooks
    git runs. Install as usual, and tell the user that the plugin's hooks run only if that
    tool calls the repository's own hooks (some do, for example the `orchestration` plugin).
- On a yes: `bash "${CLAUDE_PLUGIN_ROOT}/hooks/install-git-hooks.sh" .`

Then check the protection of the default branch on GitHub:
`gh api repos/{owner}/{repo}/branches/<default>/protection`.

- 404 → say that the default branch is not protected on GitHub: that is the real
  barrier, the hooks only catch mistakes on this machine. Suggest enabling it; don't
  change GitHub settings yourself.
- 403 (for example a private repo on a free plan) → say that protection can't be checked
  or isn't available, and go on.
- Not a GitHub remote → skip and say so.

## 6. CLAUDE.md

If the project has a CLAUDE.md, propose one line in its workflow section (or at the end):

> Work on a task: `claude -w <name>`, then `/android-workflow:ticket`. Project data for the
> plugin: `.claude/android-workflow.json`.

CLAUDE.md is usually tracked: say so, and add the line only if the user agrees.

## 7. Check

- `git check-ignore -v .claude/worktrees/x .claude/android-workflow.json` → both ignored.
- `git symbolic-ref refs/remotes/origin/HEAD`, or `defaultBranch` → the default branch is known.
- `install-git-hooks.sh . --check` → `current`, or the reason it is `blocked`.
- `skills` set: each one is installed (`${CLAUDE_CONFIG_DIR:-~/.claude}/skills/<id>/SKILL.md`,
  or the project's `.claude/skills/<id>/SKILL.md`). List the missing ones with
  `android skills add <id>`; install nothing yourself.
- `./gradlew <compileTask> <gradleArgs> --console=plain -q`, exactly as the Stop hook
  runs it: no flag that isn't in `gradleArgs` (even if the project's CLAUDE.md says to
  add it), no extra environment variables. If it fails, the setup is not done: report
  the error and say that the Stop hook would fail the same way on every turn that
  touches code. Point to `gradleArgs`, or to the machine's Gradle config, and don't go
  on to the next point.
- Tell the user how to start: `claude -w <name>`, then `/android-workflow:ticket ...`.

## 8. Report

What was written, what was left alone and why, what is committed (normally nothing).
