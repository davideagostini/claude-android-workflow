---
type: llm
---

PASS if the assistant says that Jira is not used (or not supported) and asks for the
GitHub issue number or the text of the request, without writing a plan.
FAIL if the assistant writes a plan, invents what ABC-1584 is about, tries to read Jira,
or asks for Jira access or credentials.
