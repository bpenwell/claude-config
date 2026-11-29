---
gap-review: 1
folder: docs/research            # where this file lives
default_branch: main
commit_policy: pr                # local | pr | none
max_new_issues: 5                # per run; the baseline run gets 2x
headless_tools: ""               # extra --allowedTools for cron.sh, space-separated (e.g. MCP tool names)
---
# Gap review config

<!-- Fill every section. Mark anything guessed "(assumed)" so the owner can correct it. -->

## Product
One paragraph: what it is, for whom, and the job it does. Link the source of truth for volatile facts (pricing, tiers) if the repo has one.

## What "better" means right now
The current goal the review should rank against (e.g. parity with X, activation, retention, first paid user, SEO). Gaps that serve it score higher on impact.

## Constraints and decisions
Recorded decisions and hard limits a gap must not contradict (budget caps, channels the owner won't use, deliberately dropped features). A conflicting gap becomes an owner question.

## Comparison set
| Product | Why it's comparable | Sources to check (changelog / pricing / docs / store) |
|---|---|---|

## Signal sources
| Source | How to read it | Enabled |
|---|---|---|
| Code + merged PRs | git / gh | yes |
| Live product | URL + key flows below (browser MCP) | |
| Product analytics | tool + project, the events that define the funnel | |
| Search demand | Search Console property | |
| User voice | reviews / community / support links | |

## Key flows (live walkthrough)
1. …

## Labels
- Priority: P0 / P1 / P2 (score ≥ 6 → P0, 3–5 → P1, < 3 → P2) — adjust to the repo's scheme
- Type: type:feature, type:improvement, type:decision
- Area: the repo's existing area labels
- Always: gap-review

## Source tags (optional)
Short tags for recurring sources, used in gap-analysis.md and issue bodies.
