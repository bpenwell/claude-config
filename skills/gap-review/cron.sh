#!/usr/bin/env bash
# Scheduled gap review: runs headless Claude Code with the gap-review skill against one repo.
#   cron.sh /path/to/repo [research-folder]      (folder defaults to docs/research)
# Logs: ~/.local/state/gap-review/<repo>-YYYY-MM-DD.log. One run per repo at a time (flock).
set -uo pipefail
REPO="$(cd "${1:?usage: cron.sh /path/to/repo [research-folder]}" && pwd)" || exit 1
FOLDER="${2:-docs/research}"
CONFIG="$REPO/$FOLDER/CONFIG.md"
CLAUDE="${CLAUDE:-$HOME/.local/bin/claude}"
command -v "$CLAUDE" >/dev/null 2>&1 || CLAUDE="$(command -v claude)"
NAME="$(basename "$REPO")"
LOGDIR="$HOME/.local/state/gap-review"
mkdir -p "$LOGDIR"
LOG="$LOGDIR/$NAME-$(date +%F).log"
exec 9>"$LOGDIR/$NAME.lock"
flock -n 9 || { echo "$(date -Is) already running" >> "$LOG"; exit 0; }
[ -f "$CONFIG" ] || { echo "$(date -Is) no $CONFIG; run /gap-review setup first" >> "$LOG"; exit 1; }

# Front-matter fields (simple "key: value  # comment" lines).
field() { sed -n '/^---$/,/^---$/p' "$CONFIG" | grep -m1 "^$1:" | sed -E "s/^$1:[[:space:]]*//; s/[[:space:]]+#.*$//; s/^\"(.*)\"$/\1/"; }
POLICY="$(field commit_policy)"; POLICY="${POLICY:-local}"
BRANCH="$(field default_branch)"; BRANCH="${BRANCH:-main}"
read -r -a EXTRA <<< "$(field headless_tools)"

TOOLS=(Read Grep Glob Edit Write WebSearch WebFetch
  "Bash(git log:*)" "Bash(git status:*)" "Bash(git diff:*)" "Bash(git show:*)" "Bash(git fetch:*)"
  "Bash(git grep:*)" "Bash(ls:*)" "Bash(date:*)"
  "Bash(gh issue list:*)" "Bash(gh issue view:*)" "Bash(gh issue create:*)" "Bash(gh issue comment:*)"
  "Bash(gh issue edit:*)" "Bash(gh issue close:*)" "Bash(gh label list:*)" "Bash(gh label create:*)"
  "Bash(gh pr list:*)" "Bash(gh pr view:*)" "Bash(gh repo view:*)")
case "$POLICY" in
  local) TOOLS+=("Bash(git add $FOLDER:*)" "Bash(git commit:*)") ;;
  pr)    TOOLS+=("Bash(git worktree add:*)" "Bash(git -C:*)" "Bash(git add:*)" "Bash(git commit:*)"
              "Bash(git push -u origin research/*)" "Bash(gh pr create:*)") ;;
esac
TOOLS+=("${EXTRA[@]}")

cd "$REPO" || exit 1
echo "=== $(date -Is) gap review start ($REPO, policy=$POLICY)" >> "$LOG"
PROMPT="Use the gap-review skill (~/.claude/skills/gap-review/SKILL.md) in run mode for this repo. Research folder: $FOLDER. Default branch: $BRANCH. Today is $(date +%F). This is a headless scheduled run: never wait for answers; put owner questions in issues and the log. Edit nothing outside $FOLDER. Commit policy: $POLICY. End with the run summary."
timeout 45m "$CLAUDE" -p "$PROMPT" --permission-mode acceptEdits --allowedTools "${TOOLS[@]}" >> "$LOG" 2>&1
echo "=== $(date -Is) gap review exit $?" >> "$LOG"
