#!/usr/bin/env bash
# context-check setup — idempotent. Installs (or upgrades) the context-usage
# watchdog hook, registers it on UserPromptSubmit + Stop, then verifies.
# Safe to run on every skill invocation; a wired machine is left untouched.
#
# Usage:
#   setup.sh                 # install/verify for this user (~/.claude)
#   setup.sh --project       # install/verify for this project ($CLAUDE_PROJECT_DIR/.claude)
#   setup.sh --prune-legacy  # also delete the pre-per-session shared .watchdog.log
#   setup.sh --status        # verify only, never write
#
# Exit codes: 0 = ready, 1 = blocked (see stderr).
# Portable: macOS (bash 3.2, BSD tools), Linux (bash 4/5, GNU tools), and Windows
# via WSL or Git Bash. Needs jq. Not supported on PowerShell-only Windows.
set -uo pipefail

scope=global
prune_legacy=0
status_only=0

for a in "$@"; do
  case "$a" in
    --project)      scope=project ;;
    --global)       scope=global ;;
    --prune-legacy) prune_legacy=1 ;;
    --status)       status_only=1 ;;
    -h|--help)      sed -n '2,12p' "$0"; exit 0 ;;
    *) printf 'setup.sh: unknown option %s\n' "$a" >&2; exit 1 ;;
  esac
done

say()  { printf '%s\n' "$*"; }
fail() { printf 'context-check setup: %s\n' "$*" >&2; exit 1; }

# --- 0. dependency (the hook parses the transcript with jq) ------------------
command -v jq >/dev/null 2>&1 || fail "jq is required (brew install jq / apt install jq) — hook not installed."

# --- 1. platform ------------------------------------------------------------
# Git Bash / MSYS receives Windows-style paths in CLAUDE_PROJECT_DIR; normalize
# the separators before using them as shell paths.
case "$(uname -s 2>/dev/null || echo unknown)" in
  MINGW*|MSYS*|CYGWIN*) is_win=1 ;;
  *)                    is_win=0 ;;
esac
winpath() { if [ "$is_win" = 1 ]; then printf '%s' "$1" | tr '\\' '/'; else printf '%s' "$1"; fi; }
proj=$(winpath "${CLAUDE_PROJECT_DIR:-$PWD}")

# jq may be a native Windows binary; MSYS argument conversion then rewrites
# --arg values that look like POSIX paths (e.g. "$HOME"/... gains a
# C:/Program Files/Git prefix). Disable conversion for jq calls and feed the
# file via stdin so no path argument needs converting.
jqx() { if [ "$is_win" = 1 ]; then MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq "$@"; else jq "$@"; fi; }

# --- 2. resolve scope --------------------------------------------------------
skill_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || fail "cannot resolve skill directory"
src="$skill_dir/hooks/context-check.sh"
[ -f "$src" ] || fail "bundled hook missing at $src — reinstall the skill folder intact."

if [ "$scope" = project ]; then
  root="$proj/.claude"
  hook_cmd='"$CLAUDE_PROJECT_DIR"/.claude/hooks/context-check.sh'
else
  root="$HOME/.claude"
  hook_cmd='"$HOME"/.claude/hooks/context-check.sh'
fi
dest="$root/hooks/context-check.sh"
settings="$root/settings.json"

# --- 3. hook script ---------------------------------------------------------
hook_state=
if [ ! -f "$dest" ]; then
  if [ "$status_only" = 1 ]; then
    hook_state="MISSING"
  else
    mkdir -p "$(dirname "$dest")" || fail "cannot create $(dirname "$dest")"
    cp "$src" "$dest" && chmod +x "$dest" || fail "cannot write $dest"
    hook_state="installed"
  fi
elif cmp -s "$src" "$dest"; then
  chmod +x "$dest" 2>/dev/null || true
  hook_state="up-to-date"
else
  if [ "$status_only" = 1 ]; then
    hook_state="STALE (differs from bundled version)"
  else
    # Keep a timestamped copy of any local edit.
    bak="$dest.bak-$(date '+%Y%m%dT%H%M%S')"
    cp "$dest" "$bak" || fail "cannot back up existing hook to $bak"
    cp "$src" "$dest" && chmod +x "$dest" || fail "cannot write $dest"
    hook_state="upgraded (previous version kept at $bak)"
  fi
fi

# --- 4. settings.json registration (leaves other hooks intact) --------------
reg_state=
if [ -f "$settings" ]; then
  jqx -e . < "$settings" >/dev/null 2>&1 || fail "$settings is not valid JSON — fix it first; refusing to overwrite."
fi

registered_for() { # 0 if event $1 already has our command pinned to shell "bash"
  [ -f "$settings" ] || return 1
  jqx -e --arg c "$hook_cmd" --arg ev "$1" \
    '[(.hooks[$ev] // [])[]?.hooks[]? | select(.command == $c) | .shell] | any(. == "bash")' \
    < "$settings" >/dev/null 2>&1
}

missing=
for ev in UserPromptSubmit Stop; do
  registered_for "$ev" || missing="${missing:+$missing }$ev"
done

if [ -z "$missing" ]; then
  reg_state="already registered (UserPromptSubmit + Stop)"
elif [ "$status_only" = 1 ]; then
  reg_state="NOT registered for: $missing"
else
  mkdir -p "$root" || fail "cannot create $root"
  [ -f "$settings" ] || printf '{}\n' > "$settings"
  cp "$settings" "$settings.bak-$(date '+%Y%m%dT%H%M%S')" || fail "cannot back up $settings"
  tmp="$settings.tmp.$$"
  jqx --arg c "$hook_cmd" '
    def ensure(ev):
      .hooks[ev] = ((.hooks[ev] // []) as $cur
        | if [$cur[]?.hooks[]?.command] | any(. == $c)
          then ($cur | map(.hooks = ((.hooks // [])
                 | map(if .command == $c then .shell = "bash" else . end))))
          else $cur + [{hooks:[{type:"command", command:$c, shell:"bash", timeout:10,
                                statusMessage:"Checking context usage"}]}] end);
    ensure("UserPromptSubmit") | ensure("Stop")
  ' < "$settings" > "$tmp" || { rm -f "$tmp"; fail "jq failed editing $settings"; }
  jqx -e . < "$tmp" >/dev/null 2>&1 || { rm -f "$tmp"; fail "refusing to write malformed $settings"; }
  mv "$tmp" "$settings" || fail "cannot replace $settings"
  reg_state="registered for: $missing"
fi

# --- 5. legacy shared log (pre-per-session versions used one file) ----------
legacy_note=
for d in "$root/hooks" "$proj/.claude/hooks"; do
  [ -f "$d/.watchdog.log" ] || continue
  if [ "$prune_legacy" = 1 ] && [ "$status_only" != 1 ]; then
    rm -f "$d/.watchdog.log" && legacy_note="removed legacy shared log $d/.watchdog.log"
  else
    legacy_note="legacy shared log present: $d/.watchdog.log ($(du -h "$d/.watchdog.log" | cut -f1)) — unused now; re-run with --prune-legacy to delete"
  fi
done

# --- 6. report --------------------------------------------------------------
say "context-check ($scope scope)"
[ "$is_win" = 1 ] && say "  platform: Windows/Git Bash — the hook is registered with shell:\"bash\"." 
say "  hook:     $dest — $hook_state"
say "  settings: $settings — $reg_state"
[ -n "$legacy_note" ] && say "  note:     $legacy_note"

# The hook logs under the project's .claude/hooks; when CLAUDE_PROJECT_DIR is
# unset (some harnesses don't export it) $proj falls back to $PWD, which can be
# anywhere — so also look next to the installed hook ($root/hooks).
sid="${CLAUDE_CODE_SESSION_ID:-}"
logline=
if [ -n "$sid" ]; then
  for logdir in "$proj/.claude/hooks" "$root/hooks"; do
    [ -f "$logdir/.watchdog-$sid.log" ] || continue
    logline="$logdir/.watchdog-$sid.log — $(tail -n 1 "$logdir/.watchdog-$sid.log")"
    break
  done
fi
if [ -n "$logline" ]; then
  say "  log:      $logline"
else
  newest=$(ls -t "$proj/.claude/hooks"/.watchdog-*.log "$root/hooks"/.watchdog-*.log 2>/dev/null | head -n 1)
  if [ -n "$newest" ]; then
    say "  log:      no line for this session yet; newest is $(basename "$newest")"
  else
    say "  log:      none yet — the hook writes its first line on the next prompt or turn end."
  fi
fi

case "$hook_state$reg_state" in
  *MISSING*|*NOT\ registered*|*STALE*) exit 1 ;;
esac
exit 0
