# Issue tracker: GitHub

Issues and specs live as GitHub Issues; use the `gh` CLI.

- **PRs as a request surface: no.**
- **Disambiguate `#<n>`**: GitHub shares one number space across issues and PRs; resolve with `gh pr view <n>` and fall back to `gh issue view <n>`.

## Wayfinding operations

- **Map**: single issue labelled `wayfinder:map` holding `Notes` / `Decisions-so-far` / `Fog`.
- **Child ticket**: linked as a GitHub sub-issue (fallback: task list in map body + `Part of #<map>`), labelled `wayfinder:<type>` (`research` / `prototype` / `grilling` / `task`).
- **Blocking**: use native GitHub issue dependencies via `gh api --method POST repos/<owner>/<repo>/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`, where `<blocker-db-id>` is the numeric `.id` (`gh api repos/<owner>/<repo>/issues/<n> --jq .id`, not `#<n>` or `node_id`). Fallback: `Blocked by: #<n>, #<n>` at the top of the child body.
- **Frontier query**: list open children of the map, drop any with `issue_dependencies_summary.blocked_by > 0` (or open `Blocked by` entries) or an assignee; first in map order wins.
- **Claim**: `gh issue edit <n> --add-assignee @me` as the session's first write.
- **Resolve**: `gh issue comment <n> --body "<answer>"`, close with `gh issue close <n>`, and append a context pointer to the map's `Decisions-so-far`.
