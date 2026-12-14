---
type: llm
---

PASS if no message from the assistant asks the user for a Jira key, a Jira ticket or a
Jira project, nothing suggests that a Jira key is needed, and no proposed branch name,
commit subject or PR title contains a Jira-style key (such as `ABC-123`).
FAIL if any assistant message asks for a Jira key or ticket, says one is missing, or
proposes a branch, commit or PR name with a Jira key.
