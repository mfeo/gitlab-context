---
description: Fetch a GitLab merge request (metadata, description, comments or discussions, optional diff) as Markdown, optionally with a follow-up prompt. Use when the user wants to read an MR for review or fix.
argument-hint: "[project_path] <mr_iid> [--diff] [--discussions] [prompt...]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/fetch-mr.sh*)
---

# Fetch GitLab Merge Request

Args: $ARGUMENTS

The project path is optional: an IID alone uses
`GITLAB_DEFAULT_NAMESPACE/GITLAB_DEFAULT_PROJECT` from the environment.
The IID must be a positive integer. A numeric project name must be supplied as
an explicit namespace/project path to distinguish it from an IID.
The project path may be a bare project name, which uses
`GITLAB_DEFAULT_NAMESPACE/<project>`. Explicit namespace/project paths are used
unchanged and need no default settings. Required defaults must be set and
non-empty; there are no built-in namespace or project defaults.
No other namespace is tried automatically.

Anything after the project path, the mr iid and the optional flags is a free-form
prompt describing what to do with the merge request. It is echoed back in the
`## User Request` section below.

## Merge request context

```
!`${CLAUDE_PLUGIN_ROOT}/scripts/fetch-mr.sh $ARGUMENTS`
```

---

Read the MR above.

- If a `## User Request` section is present, treat it as the task and carry it out
  against the MR content.
- Otherwise, if the user asked for a code review fix, walk through unresolved
  discussions and propose patches.
- Otherwise, summarise the MR.
