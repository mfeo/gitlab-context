---
description: Fetch a GitLab issue (title, description, comments, related MRs) as Markdown, optionally with a follow-up prompt. Use when the user wants to read a GitLab issue and feed it to the LLM.
argument-hint: "[project_path] <issue_iid> [prompt...]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/fetch-issue.sh*)
---

# Fetch GitLab Issue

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

Anything after the project path and the issue iid is a free-form prompt describing
what to do with the issue. It is echoed back in the `## User Request` section below.

## Issue context

```
!`${CLAUDE_PLUGIN_ROOT}/scripts/fetch-issue.sh $ARGUMENTS`
```

---

Read the issue above.

- If a `## User Request` section is present, treat it as the task and carry it out
  against the issue content.
- Otherwise, summarise the issue and propose next actions.
