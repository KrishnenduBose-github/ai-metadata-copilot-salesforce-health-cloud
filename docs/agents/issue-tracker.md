# Issue tracker: GitHub

Issues and specs for this repo live as GitHub issues. Use the `gh` CLI for all operations. Infer the repo from `git remote -v`; `gh` selects it automatically from this clone.

## Conventions

- Create an issue with `gh issue create --title "..." --body-file <path>`.
- Read an issue and its comments with `gh issue view <number> --comments`.
- List issues with `gh issue list --state open --json number,title,body,labels,comments` and filter by label or state as needed.
- Comment with `gh issue comment <number> --body "..."`.
- Add or remove labels with `gh issue edit <number> --add-label "..."` or `--remove-label "..."`.
- Close with `gh issue close <number> --comment "..."`.

## Pull requests as a triage surface

**PRs as a request surface: no.** External pull requests are not part of the triage queue.

## When a skill says "publish to the issue tracker"

Create a GitHub issue.

## When a skill says "fetch the relevant ticket"

Run `gh issue view <number> --comments` and inspect its labels.

## Wayfinding operations

Used by `/wayfinder`.

- Create a map issue with the `wayfinder:map` label; keep Notes and Decisions-so-far in its body.
- Link child issues as GitHub sub-issues when available. Otherwise add `Part of #<map>` to each child body and list it in the map.
- Use GitHub issue dependencies for blocking edges when available. Otherwise record `Blocked by: #<n>, #<n>` in the child body.
- Treat an unassigned issue with all blockers closed as available work.
- Claim with `gh issue edit <n> --add-assignee @me`.
- Resolve with a comment, close the issue, and add a link to the decision in the map.
