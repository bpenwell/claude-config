---
name: ia-pr-steward
description: Twice-daily steward for the InstantlyAnalyze (IA) repos. Reviews every open PR across the six IA repos for business value (does it move the business toward profit?), safety and validation; merges the ones that are green, safe and on-goal in cross-repo order; comments on or mechanically fixes the rest; checks that the Build & Deploy pipeline is green and prod serves the latest main, and opens fix PRs for deploy breakage; then posts a dated run report. Use when asked to triage, review or merge IA PRs, check IA deploy health, unblock the IA pipeline, or when invoked as /ia-pr-steward (cron runs it headless via cron.sh).
argument-hint: "[run | report-only] [--repo <name>] [--pr <repo>#<n>]"
---

# ia-pr-steward

One pass over the InstantlyAnalyze PR queue and deploy pipeline. Each run ends with every open PR either
merged, fixed, or carrying a current comment that says what blocks it, and with a report saying whether
prod is healthy and what needs the owner.

Modes:
- **`run`** (default): full pass. Merges are allowed under the rules below.
- **`report-only`**: same analysis, no merges, no pushes, no PR comments. Writes the report only. Use it for a
  first run on a new machine, or when the owner asks "what would you do?".
- `--repo <name>` / `--pr <repo>#<n>` narrow the pass to one repo or one PR.

## Authority (read this first)
The owner has authorized this skill to **merge PRs** that pass every gate below. That authority is specific
to this skill and overrides any general "never merge PRs" rule, but only for PRs that pass every gate. Everything
not covered here stays as it was: it doesn't extend to pushing to `main`, force-pushing, changing branch
protection, touching AWS directly or merging anything on the never-merge list.

## Inputs
The cron wrapper passes these in the prompt. In an interactive run, derive them:
- `IA_ROOT`: the folder that holds the IA checkouts (`InstantlyAnalyze`, `InstantlyAnalyze-Module`, …).
  Default `~/Coding/IA`.
- `MEMORY_DIR`: the owner's Claude memory for the IA workspace (`~/.claude/projects/<slug>/memory/`). It has
  a `MEMORY.md` index.
- `STATE_DIR`: where reports go. Default `~/.local/state/ia-pr-steward`.
- `HEADLESS`: when it's true, never wait for an answer. Questions go in the report under **Needs owner**.

**Repos** (owner `bpenwell`, all default branch `main`, all squash-merged):
`InstantlyAnalyze-Module` → `InstantlyAnalyze-Components` → `InstantlyAnalyze-Layouts` → `InstantlyAnalyze`
(the app chain, merged in this order), plus `InstantlyAnalyzeCDK` (infra and the deploy pipeline) and
`InstantlyAnalyzeTests` (Playwright e2e), which are independent.

## Hard rules
- **Never merge** a PR that:
  - changes **money**: Stripe, checkout, subscriptions, pricing, plan copy or limits, promo codes, the
    lender-package purchase, or entitlement counters (free reports, rent estimates, rehab analyses);
  - changes **auth**: Auth0, login, token verification, authorizers, server-owned user fields, CORS;
  - touches **secrets or IAM**: env files, SSM/Secrets Manager, workflow secrets, IAM policies or users;
  - **adds AWS cost**: any new table, Lambda, schedule, bucket, distribution, log group, WAF or API route,
    or any change to retention, capacity, the RentCast or Loops plan, or an external API budget. The owner
    answers yes or no to each one with its monthly cost (memory: AWS spend cap). Comment the resource and an
    estimated monthly cost, and list it under **Needs owner**;
  - deletes or migrates **prod data**;
  - is a **draft**, or is labelled `do-not-merge`, `hold`, `wip` or `steward:hands-off`, or says "do not merge",
    "WIP" or "hold" in its title or body;
  - is **owned by a live session** (see Ownership).
- **Never** force-push, push to `main`, use `gh pr merge --admin`, bypass or edit branch protection,
  close someone else's PR, or run AWS/CDK writes (`cdk deploy`, `aws s3 sync|cp|rm`, invalidations, Lambda
  updates, DynamoDB writes). Infra fixes go through a CDK PR. Read-only AWS calls are fine.
- **Worktrees only.** The main checkouts under `IA_ROOT` hold the owner's uncommitted WIP. Never edit, build,
  test, branch or commit there (memory: dirty worktree commits). Use the steward mirror set (below) with
  absolute paths. **Never `git stash`**: the stash is shared across worktrees.
- After every commit, run `git show --stat HEAD` and check the file list is exactly what you meant to change.
- Public data hygiene: PR comments and the report go to private repos, but don't paste secrets, keys,
  account IDs or customer emails into them, even when they show up in logs.
- `gh pr edit` fails on these repos (Projects-classic GraphQL error). Use
  `gh api -X PATCH repos/bpenwell/<repo>/pulls/<n> -f body=...` for PR bodies, and the same for issues.
- **Commit messages** end with the `Co-Authored-By:` trailer and **PR bodies** with the "Generated with Claude
  Code" line that the session's attribution instructions give.

## 0. Orient (read only, about 5 minutes)
1. **Goals.** Read `IA_ROOT/InstantlyAnalyze/docs/FACTS.md` (it wins over every other doc), `docs/README.md`,
   and `docs/00-EXECUTIVE-SUMMARY.md` on `origin/main` (`git -C … show origin/main:docs/FACTS.md`). From
   `MEMORY_DIR/MEMORY.md`, read the entries on: the newest PMF snapshot, the positioning pivot,
   product-led growth only, the founding offer and FACTS, and the AWS spend cap. Write yourself a
   three-line **goal ladder** (what moves the business toward profit right now) and use it for every
   value score.
2. **Pipeline lore.** Also read the memory entries on: deploy blocked by coverage, prerender before S3 sync,
   the CloudFront invalidation bug, the two CloudFront routing functions, e2e auth smoke, IA mirror
   worktrees, no git stash in worktrees, AI PR review (Codex quota failures) and IA PR checks.
3. **Last run.** Read the newest report in `STATE_DIR/reports/` and the tracking issue (see Report). Carry
   over anything that's still open: reruns already spent, comments already posted, questions still waiting
   for the owner.
4. **Who else is working.** If you have the `ListAgents` tool, call it. Note every live session and what its
   name suggests it owns. Read open issues titled `Merge queue:` in `bpenwell/InstantlyAnalyze`; they
   list PR sets, their order, and which session made them.

## A. Open PRs
List them: `gh pr list -R bpenwell/<repo> --state open --json number,title,isDraft,labels,headRefName,updatedAt,mergeable,mergeStateStatus,body,additions,deletions,changedFiles`
for each repo.

### Ownership (decide this before anything else)
A PR is **owned** (report only: no merge, no push, no comment unless it's asked for) when any of these hold:
- a live session (from `ListAgents`) names it, its branch, or its issue, or the PR body, a comment or a
  merge-queue issue names a session that's live now;
- it has a commit, comment or review from anyone other than this steward in the last **3 hours**;
- someone has claimed it in a comment ("I'm on this", "owned by <session>") in the last 24 hours.

When you're unsure, treat it as owned. If you need something from the owning session, and `SendMessage`
is available, message it once with the PR and the specific blocker. Don't wait for a reply.

### Score each unowned PR
Read the diff (`gh pr diff`), the body, the checks (`gh pr checks`), the reviews and the comments.

**Value toward profit (V0–V3)**, judged against the goal ladder:
- **V3, on the profit path.** Activation (time to first report, login wall), the path to the paywall and
  checkout (but changes to billing itself are never-merge), retention and return visits, SEO pages and
  copy for the keywords the strategy owns, funnel analytics that are dark, and bugs in the live core flow.
- **V2, protects what's live.** Bug fixes in live features, deploy and CI reliability, tests for
  untested live code.
- **V1, neutral.** Refactors, docs, dev tooling, cosmetic changes on low-traffic pages.
- **V0, off-goal.** Work that contradicts a recorded decision: a free trial, a new subscription tier that
  FACTS doesn't list, features that only work with founder-led outreach, or anything that raises AWS spend
  without the owner's yes. Comment on the conflict and list it under **Needs owner**. Never merge V0.

**Risk (R0–R2):**
- **R2.** Anything on the never-merge list. Report it, comment on it, and never merge it.
- **R1.** Touches shared runtime paths (API lambdas, routing, the build or deploy workflow, prerender,
  sitemap), more than about 400 changed lines, or a diff much larger than its title implies (memory: dirty
  worktree commits; check `additions` against intent). It's mergeable only when it's V2 or above, fully
  validated, **and** you did your own review of the diff that found nothing.
- **R0.** Narrow UI, copy, content, tests, docs and calculators, with no money, auth or infra path.

**Validation:**
- Every check is green: `gh pr checks` shows no failing or pending check. Ignore a check that's also red on
  `main` for an unrelated reason (for example the Components Vercel check), and say that you did.
- `mergeStateStatus` is `CLEAN` (or `HAS_HOOKS`/`UNSTABLE` only for the ignorable check above).
- Tests were added or changed for behavior changes. Bugfix PRs carry a test that would have caught the bug.
- UI changes carry visual evidence (screenshots or before/after) in the body.
- Codex review: an "❌ Failed" summary means **no review happened** (a quota failure), not a pass. Unresolved
  P0/P1 findings block the merge until they're answered. If no review completed, do your own review of the
  diff (with a fresh subagent if you have one), and record that in the merge comment.

**Merge** when: unowned, V≥1 (V1 only at R0), R0, or R1 with V≥2 and your own clean review, every
validation gate passes, and the pipeline gate below allows it.

**Pipeline gate.** While Build & Deploy is red (section B), merge only PRs that fix the pipeline, plus
test-only and docs-only PRs. Each app-repo merge dispatches a deploy, and piling unrelated changes onto a
red pipeline makes the next green deploy ship a big unverified batch.

### Groups and order
- PRs that name each other ("depends on", "merge after", "with", "stacked on", a cross-repo `owner/repo#N`
  in the body or the merge-queue issue) form a **group**. A group merges all-or-nothing: check every member
  first, then merge them in chain order Module → Components → Layouts → InstantlyAnalyze, with CDK and Tests
  last unless the body says otherwise.
- Stacked PRs (base branch isn't `main`) merge bottom-up. After each merge, check that the next PR's base
  was retargeted to `main` and its checks re-ran green.
- Merge with `gh pr merge <n> -R bpenwell/<repo> --squash --delete-branch=false`, keeping GitHub's default
  squash title, which ends `(#N)` like the history. Wait for the merge to land before starting the next one
  (`gh pr view --json state`).
- Cap: at most **8 merges a run**. If more qualify, the rest wait for the next run.
- After merging app-repo PRs, the CDK `Build & Deploy` run they dispatch is a section B input for the next
  run. Don't wait for it. Note the run ID in the report.
- When a merge-queue issue lists the PRs you merged, tick its boxes (PATCH the issue body). Never close it.

### Not mergeable: fix or comment
- **Mechanical fixes you may push** to the PR's own branch (unowned PRs only, never force):
  - *Behind `main`, no conflicts:* `gh pr update-branch <n> -R bpenwell/<repo>`.
  - *Conflicts:* in your mirror worktree, `git fetch origin && git checkout -B <branch> origin/<branch> &&
    git merge origin/main`. Resolve only conflicts whose correct resolution is obvious (lockfile regen,
    imports, adjacent unrelated edits, generated files). Run the repo's tests in the mirror, commit the
    merge, then `git push origin <branch>`. Anything semantic gets a comment instead.
  - *A failing check the PR itself caused,* where the fix is small (under about 30 lines) and obvious: an
    updated snapshot or test for an intentional copy change, a missing mock constant (the IA Module manual
    mock has no enums), a lint or type error. Reproduce it in the mirror first, fix it, run the suite green,
    and push.
  - A fix you pushed means checks restart: don't merge that PR in the same run.
- **Otherwise comment** on what blocks it, the one next step, and who owns that step. Keep **one steward
  comment per PR**: find yours by the marker `<!-- ia-pr-steward -->`, and edit it with
  `gh api -X PATCH repos/bpenwell/<repo>/issues/comments/<id>` instead of adding a new one. Post again only
  when the blocker changed. Start the comment with the date, the V/R scores and the gates that failed.

### Mirror worktrees
Use one set at `IA_ROOT/.triage/steward/`. Inside it, a worktree of each repo is named exactly like the
checkout (`InstantlyAnalyze`, `InstantlyAnalyze-Module`, `-Components`, `-Layouts`, `InstantlyAnalyzeCDK`,
`InstantlyAnalyzeTests`), because the repos resolve each other through `../InstantlyAnalyze-*`.
- First run: `git -C IA_ROOT/<repo> worktree add --detach IA_ROOT/.triage/steward/<repo> origin/main`
  (absolute paths). Give each one a real `node_modules/` directory whose entries symlink to the main
  checkout's `node_modules`, except `@bpenwell/*`, which point at the mirror's own sibling worktrees.
  `IA_ROOT/.triage/` lanes from other sessions are theirs; don't touch them.
- Every run: `git fetch origin`, then for each mirror `git checkout --detach origin/main`. These worktrees
  belong to this skill, so resetting them is fine. If a mirror has uncommitted changes from an earlier
  run that crashed, save them with `git diff > STATE_DIR/salvage-<date>-<repo>.patch` and then reset.
- Branches for your own fixes: `steward/<yyyymmdd>-<topic>`.
- Gotchas (memory: IA mirror worktrees): Layouts jest has no sibling aliases; a cold Module or Components
  `dist` makes sibling suites fail for environmental reasons; IA `tsc --noEmit` checks nothing. Compare a
  red result against `origin/main` before blaming the PR.

## B. Deploy health
The pipeline is `bpenwell/InstantlyAnalyzeCDK` → `.github/workflows/deploy.yml` (**Build & Deploy**).
Merges in the app repos dispatch it with `repository_dispatch`. Jobs, in order: `build-libraries`,
`test-libraries`, `build-and-test`, `deploy-beta`, `e2e-beta`, `deploy-prod`, `e2e-prod`. Several merges in a
row cancel the earlier runs (concurrency groups), so a `cancelled` run is normal and isn't a failure.

1. **State.** `gh run list -R bpenwell/InstantlyAnalyzeCDK --workflow deploy.yml --limit 30 --json databaseId,status,conclusion,createdAt,updatedAt,event,headSha`.
   Find the latest completed run that wasn't cancelled, any run that's still in progress, and the last run
   whose `deploy-prod` job succeeded (`gh run view <id> --json jobs`). Red for more than 24 hours means no
   successful `deploy-prod` in the last 24 hours **and** a newer merge waiting to ship. Flag that at the top
   of the report.
2. **Diagnose the first failing job.** Run `gh run view <id> --json jobs` to find the first job that failed,
   then `gh run view <id> --job <jobId> --log-failed | tail -300` to read it. Classify the cause:

   | Class | Tell | Action |
   |---|---|---|
   | Coverage threshold | every test passes, jest exits 1 on `coverage threshold` | A PR adding tests for the uncovered new code. Lowering the threshold needs the owner |
   | Test broken by a merge | a named test fails on `main` too | Find the merge (`git log` on the touched files) and fix it in that repo |
   | E2E spec drift | selector or copy assertion in `e2e-*` after an intentional UI change | A PR to `InstantlyAnalyzeTests` updating the spec to the new UI |
   | Infra / AWS | AccessDenied, missing resource, KVS/CloudFront/S3 error | A CDK PR. Never apply it by hand (memory: CDK over manual AWS) |
   | Transient | npm/GitHub/network timeout, runner lost, rate limit | `gh run rerun <id> --failed` **once per run ID**. Log it so the next run doesn't repeat it |
   | Data or account | e2e account plan or credits, quota exhausted, external service down | **Needs owner**, with the exact change to make |

   Before opening anything, search open PRs and issues across the repos for the same failure
   (`gh pr list --search`, `gh issue list --search`). If someone already has it, or a live session owns it,
   link it and don't duplicate it. Message that session only if you have something new.
3. **Fix PRs.** Work in the mirror on a `steward/` branch. Run the affected suite green. Open the PR with
   `### Motivation` (the failing run URL and the log excerpt), `### Solution` and `### Testing`, plus the
   line "Opened by ia-pr-steward". Merge it in the same run only if it passes every section A gate
   (deploy-fix PRs count as V2). CDK changes to `lib/` stacks, IAM or anything that changes AWS resources
   go to the owner. Workflow-only CDK fixes with no secrets, IAM or new resources are R1.
4. **Prod freshness.** Is prod serving the latest `main`?
   - Compare the last successful `deploy-prod` run's `updatedAt` with the newest merge commit date on
     `main` in the four app repos and CDK. A merge that's newer and older than 24 hours means unshipped work.
     Name the commits.
   - Live check without caching: fetch `https://instantlyanalyze.com/sitemap.xml`, then sample about 15 URLs
     from it: `/`, a few key routes, and any route that recent merges added (grep the merged diffs for new
     paths). Use `curl -s -o /dev/null -w '%{http_code} %{size_download}'`. A prerendered page is tens of KB
     and has a page-specific `<title>`. A **~3 KB response is the app shell**: either the route was never
     prerendered or it isn't deployed yet. A route that recent merges added and that returns the shell is
     expected while the pipeline is red. Anything else is a bug: check prerender (memory: prerender before
     S3 sync) and both routing functions (memory: two CloudFront routing functions).
   - Also flag HTTP errors (S3 `AccessDenied` XML) and a home page whose `last-modified` is older than the
     last successful `deploy-prod`.

## C. Report
1. Write `STATE_DIR/reports/YYYY-MM-DD-HHMM.md`:
   ```
   # IA steward run YYYY-MM-DD HH:MM (<run|report-only>)
   Deploy: <GREEN|RED since <time>|RUNNING> · last prod deploy <time> · prod fresh: <yes|no: unshipped list>
   ## Merged            repo#n title (V/R) — one line why
   ## Fixed (pushed)    repo#n what was pushed
   ## Blocked           repo#n blocker → next step (owner)
   ## Owned elsewhere   repo#n session — status
   ## Deploy            first failing job, class, evidence, action (PR/rerun/issue link)
   ## Fix PRs opened    repo#n
   ## Needs owner       numbered, each a yes/no question or an exact action, with cost where relevant
   ## Carried over      reruns spent, questions still waiting
   ```
2. **Tracking issue.** In `bpenwell/InstantlyAnalyze`, find the open issue labelled `pr-steward` (create the
   label and the issue "IA PR steward: run log" if they don't exist). Post the report as a comment, then
   PATCH the issue body to show the current state: deploy status, the open **Needs owner** list and a link
   to the newest comment. Skip both in `report-only` mode.
3. End your reply with the report's headline lines and the tracking-issue link. If no PRs were open and
   the deploy was green, say so in one line. Don't pad.

## Scheduling
`cron.sh` (next to this file) runs the skill headless:
```bash
~/.claude/skills/ia-pr-steward/cron.sh              # full run, by hand
~/.claude/skills/ia-pr-steward/cron.sh report-only  # dry run: analysis + local report, no writes
crontab -e   # 0 7,19 * * *  $HOME/.claude/skills/ia-pr-steward/cron.sh
```
It takes a lock so runs never overlap, caps a run at 90 minutes, sets a cron-safe PATH, and logs to
`~/.local/state/ia-pr-steward/run-YYYY-MM-DD-HHMM.log`. It runs Claude with `bypassPermissions` plus
`--disallowedTools` deny rules that enforce the hard rules (force-push, `--admin` merges, AWS and CDK
writes). Deny rules still apply in bypass mode. Override with `IA_ROOT`, `IA_STEWARD_CWD` (the directory
Claude starts in, which picks the memory project), `IA_STEWARD_MODEL` and `IA_STEWARD_TIMEOUT`.
