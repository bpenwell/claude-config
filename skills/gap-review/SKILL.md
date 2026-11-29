---
name: gap-review
description: Recurring product gap review for any repo. Compares what the product does today against competitors, user signals (reviews, analytics, search demand) and its own code, then keeps the GitHub issue backlog current (files deduped feature/improvement issues, closes shipped ones, re-ranks), with the evidence and a dated log in a research folder. Use when asked to find feature gaps, identify improvements, run a competitive/gap analysis, "what should we build next", re-evaluate the backlog against competitors, set up a scheduled gap review, or when invoked as /gap-review.
argument-hint: "[setup | run] [repo path]"
---

# gap-review

A repeatable loop that answers "what would make this product better, and is the backlog still right?"
Each run reads the outside world and the code, and keeps **GitHub issues** current. A research folder holds the
evidence and the reasoning, not the to-do list.

Two modes:
- **`setup`**: first time in a repo. Writes the research folder and its `CONFIG.md`, then does a baseline run.
- **`run`** (default): the recurring review. Needs an existing `CONFIG.md`. If there isn't one, do `setup`.

The research folder defaults to `docs/research/`. Find it with `ls docs/research/CONFIG.md`, or look for
whatever folder a `CONFIG.md` with a `gap-review` header lives in.

## Hard rules (every mode)
- **Writes only to the research folder and the issue tracker.** Never edit code, tests or other docs. Other
  sessions own those files and may have uncommitted work in them.
- **Every claim about another product carries a source** (URL plus the date you saw it). If it's unverified,
  say so. Don't file a gap on hearsay. A third-party summary is "unverified".
- **Ideas, not assets.** Record mechanics, features, flows and pricing models. Never copy a competitor's name
  into the product, or its copy, art, UI, characters or audio.
- **Dedupe before filing.** `gh issue list --state all --search "<keywords>"`. If the gap is already covered,
  add a comment to that issue instead of opening a new one.
- **Don't pad.** Cap new issues per run (`CONFIG.md` → `max_new_issues`, default 5; the baseline run gets 2×).
  A run that finds nothing new says so. Fewer, better-evidenced issues beat a long list.
- **Never** delete issues, close `type:decision` issues (the owner closes those), remove someone else's
  claim, push to the default branch, or merge PRs.
- **Respect `CONFIG.md` → constraints** (budget caps, "no outreach", strategy decisions). A gap that conflicts
  with a recorded decision becomes a question for the owner, not a feature issue.
- Issues may be public: check repo visibility (`gh repo view --json visibility`). On a public repo, issues
  carry no secrets, personal data or private metrics.

## Setup
1. **Infer, don't interrogate.** Read the README, AGENTS.md/CLAUDE.md, any strategy, vision or competitive docs,
   the route/feature list in code, and the existing issue labels (`gh label list`). From those, draft
   `CONFIG.md` from `templates/CONFIG.md`. Ask the user only about what you can't infer and can't safely
   guess (usually the comparison set and the commit policy). In a background or headless run, guess, mark the
   guess `(assumed)` in CONFIG.md, and list it under the log's owner questions.
2. Create the labels the config names if they're missing (`gh label create`). Keep the repo's existing
   scheme. Add only what the procedure needs: a priority set, `type:feature`/`type:improvement`/
   `type:decision`, and a `gap-review` label that every issue this skill opens carries.
3. Write `README.md` (from `templates/README.md`) and an initial `gap-analysis.md` (from
   `templates/gap-analysis.md`). The matrix rows are capability areas. Each row has columns for what the best
   comparable product(s) do, what we do (from code, not docs), the gap, the evidence and the issue number.
4. Do a **baseline run** (below), then commit per the commit policy.

## Run
Time-box it to about 30 minutes and about 10 web searches/fetches. Lanes 2 to 4 are independent. When
subagents are available and the run isn't headless, fan them out in parallel. Give each one the CONFIG.md
excerpt it needs, and have it return sourced findings only (no file writes, no issue edits). You do all the
filing yourself, so dedupe and the cap stay in one place.

1. **Orient (read only).** Read `CONFIG.md`, `README.md`, `gap-analysis.md` and the newest `reviews/*.md`, and
   note its date (D). List the open issues (`gh issue list --state open --limit 200 --json number,title,labels`),
   the issues closed since D (`--state closed --search "closed:>=D"`), the PRs merged since D
   (`gh pr list --state merged --search "merged:>=D"`) and `git log --oneline --since=D` on the default branch
   (`git fetch` first; read `origin/<default>`, not a feature branch).
2. **Reconcile issues with the code.** For each open feature/improvement issue that recent merges might have
   touched, grep `origin/<default>` to confirm.
   - Fully shipped but still open: comment the evidence (sha and file), then close it.
   - Partly shipped: comment on what's left. Don't close.
   - Stale claim (an in-progress label or assignee, with no branch commits for 3+ days): comment asking whether
     it's still active.
3. **Inspect the product itself.** Use these sources:
   - **Code:** what the latest merges added, the follow-ups their PR bodies list, and TODOs they introduced.
   - **Live product:** if CONFIG lists a URL and a browser tool (Playwright MCP) is available, walk the key
     flows from CONFIG as a first-time user. Look for dead ends, broken states, confusing copy and missing
     next steps. Record each one as a URL plus what you saw. Don't sign up, pay or submit forms with real
     data unless CONFIG says a test account is allowed.
   - Update the "Ours" column wherever it's now wrong.
4. **Read the signals.** Use only the sources CONFIG enables:
   - **Competitors:** changelogs, release notes, pricing pages and docs for the comparison set. Rotate through
     one or two a run, not all of them every time.
   - **User voice:** store reviews, community threads, support inbox or feedback issues. Pull out recurring
     asks and complaints.
   - **Product analytics** (PostHog, GA, Mixpanel, …) via MCP when available. Look at funnel drop-offs,
     features nobody reaches and retention by feature. Quote the numbers with their date range.
   - **Search demand** (Search Console MCP). Find queries with impressions but no page that satisfies them,
     and pages ranking just off page 1. Demand we rank for but don't serve is a gap.
   - If a source is blocked or a tool is missing, log it and move on.
5. **Score, file and re-rank.**
   - Classify each candidate gap: **parity** (a comparable product has it), **pull** (users or data show demand),
     **funnel** (people drop off or never reach value), **quality** (broken or confusing), or **strategic**
     (CONFIG's stated direction).
   - Score it impact × confidence ÷ effort, each rated 1 to 3. Confidence is about the evidence (3 = first-hand
     data or a verified source, 1 = a hunch). The score sets the priority (CONFIG maps scores to labels).
     File the top candidates, up to the cap. Mention the rest in the log as "considered, not filed" with
     a one-line reason.
   - New issue: use `gh issue create` with the type, priority, area and `gap-review` labels, plus `parity`
     when that applies. Use the body format below, or the repo's own issue template if it has one.
   - Re-rank when the evidence changed (`gh issue edit N --add-label P0 --remove-label P1`) and comment why.
   - Owner questions (strategy conflicts, pricing, anything irreversible) get a `type:decision` issue or the
     `question` label. Never guess on these.
6. **Log.** Write `reviews/YYYY-MM-DD.md` from `templates/review.md`: the sources checked (with whether each
   was reachable), what changed in the product since D, the issues opened/closed/commented/re-ranked (with
   numbers), the gaps considered but not filed, and the owner questions. Update `gap-analysis.md` rows and its
   "Last evaluated" line.
7. **Commit** per CONFIG → `commit_policy`:
   - `local`: `git add <folder> && git commit -m "research: gap review YYYY-MM-DD" -- <folder>`. The pathspec
     is mandatory. Before committing, check that `git diff --cached --name-only` shows nothing outside the
     folder. Never push.
   - `pr`: work in a worktree branched from `origin/<default>` (`research/gap-review-YYYY-MM-DD`). Commit
     only the folder, push, and run `gh pr create`. Never merge.
   - `none`: leave the files uncommitted and say so.
8. **Report.** End with a short summary: the issue numbers opened, closed and re-ranked, the top three gaps
   by score, and the owner questions.

## Issue body
```
## Why            the user/problem; gap kind (parity/pull/funnel/quality/strategic); evidence with sources + dates
## Scope / Accept testable acceptance bullets
## Touch points   files/routes likely involved (from grepping, not guessed)
## Score          impact × confidence ÷ effort = N (one line on each)
## Notes          related issues, open questions
Found by gap review YYYY-MM-DD
```
Bugs found along the way get **Repro / Expected / Actual / Evidence** instead, labelled as bugs, not features.

## Scheduling
`cron.sh` (next to this file) runs headless `claude -p` against a repo, with a narrow tool allowlist:
```bash
~/.claude/skills/gap-review/cron.sh /path/to/repo            # by hand
crontab -e   # 43 7 * * *  $HOME/.claude/skills/gap-review/cron.sh /path/to/repo
```
Headless runs can't answer permission prompts, so MCP tools (analytics, Search Console, browser) need to be
named in `CONFIG.md` → `headless_tools`, which cron.sh passes to `--allowedTools`. Ask the user before
installing a crontab entry. A scheduled job that files issues is an outward-facing action.
