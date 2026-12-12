#!/usr/bin/env bash
# Scheduled IA PR steward: runs headless Claude Code with the ia-pr-steward skill.
#   cron.sh [run|report-only]          (default: run)
# Crontab (07:00 and 19:00 local):   0 7,19 * * *  $HOME/.claude/skills/ia-pr-steward/cron.sh
# Logs: ~/.local/state/ia-pr-steward/run-YYYY-MM-DD-HHMM.log (latest.log points at the newest).
# Reports: ~/.local/state/ia-pr-steward/reports/. One run at a time (flock); a busy slot is skipped.
#
# Env overrides: IA_ROOT (IA checkouts, default ~/Coding/IA), IA_STEWARD_CWD (where Claude starts, which
# picks the memory project; default the parent of IA_ROOT), IA_STEWARD_MODEL, IA_STEWARD_TIMEOUT (90m),
# CLAUDE (path to the claude binary).
set -uo pipefail

MODE="${1:-run}"
case "$MODE" in run|report-only) ;; *) echo "usage: cron.sh [run|report-only]" >&2; exit 2 ;; esac

# cron starts with a bare PATH; claude and aws live in ~/.local/bin, gh/node/git in /usr/bin.
export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:/usr/local/bin:/usr/bin:/bin:${PATH:-}"
CLAUDE="${CLAUDE:-$(command -v claude || echo "$HOME/.local/bin/claude")}"
IA_ROOT="${IA_ROOT:-$HOME/Coding/IA}"
CWD="${IA_STEWARD_CWD:-$(dirname "$IA_ROOT")}"
TIMEOUT="${IA_STEWARD_TIMEOUT:-90m}"
STATE_DIR="$HOME/.local/state/ia-pr-steward"
# Claude Code keys project memory by the start directory with every non-alphanumeric char turned into '-'.
MEMORY_DIR="$HOME/.claude/projects/$(printf '%s' "$CWD" | sed 's/[^A-Za-z0-9]/-/g')/memory"

mkdir -p "$STATE_DIR/reports"
STAMP="$(date +%F-%H%M)"
LOG="$STATE_DIR/run-$STAMP.log"
exec 9>"$STATE_DIR/steward.lock"
flock -n 9 || { echo "$(date -Is) previous run still active; skipping this slot" >> "$STATE_DIR/skipped.log"; exit 0; }
ln -sfn "$LOG" "$STATE_DIR/latest.log"
find "$STATE_DIR" -maxdepth 1 -name 'run-*.log' -mtime +30 -delete 2>/dev/null

for bin in "$CLAUDE" gh git node; do
  command -v "$bin" >/dev/null 2>&1 || { echo "$(date -Is) missing $bin on PATH=$PATH" >> "$LOG"; exit 1; }
done
[ -d "$IA_ROOT/InstantlyAnalyze" ] || { echo "$(date -Is) no IA checkout at $IA_ROOT" >> "$LOG"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "$(date -Is) gh is not authenticated" >> "$LOG"; exit 1; }

# The skill's hard rules, enforced. Deny rules hold even under bypassPermissions.
DENY=(
  "Bash(git push --force*)" "Bash(git push -f*)" "Bash(git push * --force*)" "Bash(git push * -f*)"
  "Bash(git push *+*)" "Bash(git push * main)" "Bash(git push * *:main)" "Bash(git push * HEAD:main)"
  "Bash(git stash*)" "Bash(git -C * stash*)"
  "Bash(gh pr merge * --admin*)" "Bash(gh pr merge --admin*)" "Bash(gh api *protection*)"
  "Bash(gh repo delete*)" "Bash(gh repo edit*)" "Bash(gh secret*)" "Bash(gh variable*)"
  "Bash(aws s3 sync*)" "Bash(aws s3 cp*)" "Bash(aws s3 rm*)" "Bash(aws s3 mv*)"
  "Bash(aws * create-*)" "Bash(aws * update-*)" "Bash(aws * delete-*)" "Bash(aws * put-*)"
  "Bash(aws * attach-*)" "Bash(aws * detach-*)" "Bash(aws * publish-*)" "Bash(aws * invoke*)"
  "Bash(aws * batch-write*)" "Bash(aws * tag-*)" "Bash(aws * remove-*)"
  "Bash(cdk deploy*)" "Bash(cdk destroy*)" "Bash(npx cdk deploy*)" "Bash(npx cdk destroy*)"
  "Bash(* cdk deploy*)" "Bash(npm run deploy*)" "Skill(deploy-prod)"
)
if [ "$MODE" = report-only ]; then
  DENY+=(
    "Bash(git push*)" "Bash(git -C * push*)" "Bash(gh pr merge*)" "Bash(gh pr comment*)" "Bash(gh pr create*)"
    "Bash(gh pr update-branch*)" "Bash(gh pr close*)" "Bash(gh pr review*)" "Bash(gh issue create*)"
    "Bash(gh issue comment*)" "Bash(gh issue edit*)" "Bash(gh issue close*)" "Bash(gh label create*)"
    "Bash(gh run rerun*)" "Bash(gh workflow run*)" "Bash(gh api * -X *)" "Bash(gh api -X *)"
    "Bash(gh api * --method*)" "Bash(gh api * -f *)" "Bash(gh api * -F *)" "Bash(gh api * --field*)"
    "Bash(gh api * --raw-field*)" "Bash(gh api * --input*)" "SendMessage"
  )
fi

MODEL_ARGS=()
[ -n "${IA_STEWARD_MODEL:-}" ] && MODEL_ARGS=(--model "$IA_STEWARD_MODEL")

PROMPT="/ia-pr-steward $MODE

This is a headless scheduled run (HEADLESS=true): never wait for answers; questions go in the report under Needs owner.
IA_ROOT=$IA_ROOT
MEMORY_DIR=$MEMORY_DIR
STATE_DIR=$STATE_DIR
Now: $(date '+%F %H:%M %Z'). Mode: $MODE.
Follow ~/.claude/skills/ia-pr-steward/SKILL.md exactly, write the report file, and end with the report headline."

cd "$CWD" || { echo "$(date -Is) cannot cd to $CWD" >> "$LOG"; exit 1; }
{
  echo "=== $(date -Is) ia-pr-steward start (mode=$MODE, cwd=$CWD, ia_root=$IA_ROOT, claude=$("$CLAUDE" --version 2>/dev/null))"
} >> "$LOG"
timeout "$TIMEOUT" "$CLAUDE" -p "$PROMPT" \
  -n "ia-pr-steward" \
  --permission-mode bypassPermissions \
  --disallowedTools "${DENY[@]}" \
  "${MODEL_ARGS[@]}" \
  >> "$LOG" 2>&1
STATUS=$?
[ "$STATUS" -eq 124 ] && echo "$(date -Is) TIMED OUT after $TIMEOUT" >> "$LOG"
grep -qiE "hit your (weekly |session |usage )?limit|usage limit" "$LOG" && echo "$(date -Is) NOTE: Claude usage limit reached; run incomplete" >> "$LOG"
echo "=== $(date -Is) ia-pr-steward exit $STATUS" >> "$LOG"
exit "$STATUS"
