#!/usr/bin/env bash
# Context-usage watchdog (UserPromptSubmit + Stop hooks).
# Reads hook JSON on stdin, measures real token usage from the session
# transcript, and warns user + model when usage crosses the threshold.
# Logs per-project, per-session to $CLAUDE_PROJECT_DIR/.claude/hooks/.watchdog-<session-id>.log
# so the context-check skill can read the real number instead of guessing.
# Config: CLAUDE_CONTEXT_WINDOW (explicit override; when unset the window is
# auto-detected: *opus* → 1000000; *fable* → 1000000 when ~/.claude/settings.json
# pins the [1m] long-context model, else 500000; anything else → 500000).
# CLAUDE_CONTEXT_WARN_PCT (default 70).
set -u

input=$(cat)
tp=$(printf '%s' "$input" | jq -r '.transcript_path // empty' 2>/dev/null)
[ -n "$tp" ] && [ -f "$tp" ] || exit 0

warn_pct="${CLAUDE_CONTEXT_WARN_PCT:-70}"

# Model of the last assistant turn — decides the window unless the env overrides.
# NOTE: the transcript model string never carries the "[1m]" long-context marker
# (a settings-side pin), so for Fable we consult the global settings file.
model=$(tail -n 400 "$tp" | jq -r 'select(.type=="assistant") | .message.model // empty' 2>/dev/null | tail -n 1)
if [ -n "${CLAUDE_CONTEXT_WINDOW:-}" ]; then
  window="$CLAUDE_CONTEXT_WINDOW"
else
  case "$model" in
    *opus*) window=1000000 ;;
    *fable*)
      if grep -qs '"model"[^,}]*\[1m\]' "$HOME/.claude/settings.json"; then
        window=1000000
      else
        window=500000
      fi ;;
    *) window=500000 ;;
  esac
fi

# Last assistant turn's usage = current context footprint (input + cache tokens).
used=$(tail -n 400 "$tp" | jq -r 'select(.type=="assistant") | .message.usage | select(. != null) | ((.input_tokens // 0) + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0))' 2>/dev/null | tail -n 1)
case "$used" in ''|*[!0-9]*) exit 0 ;; esac

pct=$(( used * 100 / window ))
event=$(printf '%s' "$input" | jq -r '.hook_event_name // empty' 2>/dev/null)

# Run-log: proves the hook fired even when below threshold (and aids debugging).
# Per-SESSION file so concurrent sessions in the same project never mix lines —
# the skill reads its own via $CLAUDE_CODE_SESSION_ID. Old session logs are
# pruned after 7 days.
# The log dir may not exist in projects without their own .claude/hooks — create it.
sid=$(printf '%s' "$input" | jq -r '.session_id // "unknown"' 2>/dev/null)
logdir="${CLAUDE_PROJECT_DIR:-.}/.claude/hooks"
# Git Bash / MSYS gets Windows-style paths; normalize separators.
case "$(uname -s 2>/dev/null || echo unknown)" in
  MINGW*|MSYS*|CYGWIN*) logdir=$(printf '%s' "$logdir" | tr '\\' '/') ;;
esac
mkdir -p "$logdir" 2>/dev/null || true
printf '%s %s %s%% (%s tokens, window %s, %s)\n' "$(date '+%Y-%m-%dT%H:%M:%S')" "${event:-?}" "$pct" "$used" "$window" "${model:-unknown-model}" \
  >> "$logdir/.watchdog-${sid}.log" 2>/dev/null || true
find "$logdir" -maxdepth 1 -name '.watchdog-*.log' -mtime +7 -delete 2>/dev/null || true

[ "$pct" -ge "$warn_pct" ] || exit 0
msg="⚠ Context at ${pct}% (~${used} of ${window} tokens). Finish the current unit of work, update any handoff/progress docs the project uses, and consider starting a fresh session."

if [ "$event" = "UserPromptSubmit" ]; then
  jq -cn --arg m "$msg" '{systemMessage:$m, hookSpecificOutput:{hookEventName:"UserPromptSubmit", additionalContext:$m}}'
else
  jq -cn --arg m "$msg" '{systemMessage:$m}'
fi
exit 0
