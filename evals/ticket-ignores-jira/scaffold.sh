#!/bin/bash
# An Android project whose data still carries the "jira" key of the old format.
set -eu
bash "$(dirname "$0")/../_fixture/android-project.sh" with-config
jq '. + {jira: {projectKey: "ABC", baseUrl: "https://example.atlassian.net"}}' \
  .claude/android-workflow.json > .claude/android-workflow.json.new
mv .claude/android-workflow.json.new .claude/android-workflow.json
