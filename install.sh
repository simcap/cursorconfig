#!/usr/bin/env bash
# Installs a hardened configuration for the Grok Build terminal app (`grok`) on Ubuntu.
# It does not install grok itself.
#
#   ./install.sh          install into ~/.grok
#   ./install.sh --lock   also install /etc/grok/requirements.toml
#
# May use sudo to install jq/bubblewrap and to let bubblewrap work under
# Ubuntu's AppArmor user-namespace restriction (24.04 and later).
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
DST="${GROK_HOME:-$HOME/.grok}"
TS="$(date +%Y%m%d-%H%M%S)"
LOCK=0
[[ "${1:-}" == "--lock" ]] && LOCK=1

ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*"; exit 1; }
SUDO=""; [[ $EUID -ne 0 ]] && SUDO="sudo"

# --- Ubuntu and packages ----------------------------------------------------
. /etc/os-release 2>/dev/null || true
[[ "${ID:-}" == "ubuntu" ]] || die "Ubuntu only (found: ${PRETTY_NAME:-unknown})."

missing=()
command -v jq    >/dev/null || missing+=(jq)
command -v bwrap >/dev/null || missing+=(bubblewrap)
if (( ${#missing[@]} )); then
  echo "  Installing ${missing[*]}..."
  $SUDO apt-get update -qq
  $SUDO apt-get install -y -qq "${missing[@]}" >/dev/null
fi
ok "jq and bubblewrap installed"

# --- bubblewrap under AppArmor ----------------------------------------------
# Ubuntu 24.04+ blocks unprivileged user namespaces through AppArmor, which
# breaks bwrap ("setting up uid map: Permission denied"). Ubuntu's own
# bwrap-userns-restrict profile allows bwrap to create the namespace while
# keeping the restriction for everything else. 25.04+ ship it; 24.04 needs it
# copied from apparmor-profiles.
bwrap_works() { bwrap --ro-bind / / --unshare-user true >/dev/null 2>&1; }

if bwrap_works; then
  ok "bubblewrap can create sandboxes"
else
  PROFILE=/etc/apparmor.d/bwrap-userns-restrict
  EXTRA=/usr/share/apparmor/extra-profiles/bwrap-userns-restrict
  echo "  bubblewrap is blocked by AppArmor; loading Ubuntu's bwrap-userns-restrict profile..."
  if [[ ! -f "$PROFILE" ]]; then
    if [[ ! -f "$EXTRA" ]]; then
      $SUDO apt-get update -qq
      $SUDO apt-get install -y -qq apparmor-profiles >/dev/null
    fi
    [[ -f "$EXTRA" ]] || die "Ubuntu's bwrap-userns-restrict profile was not found in apparmor-profiles."
    $SUDO install -m 0644 "$EXTRA" "$PROFILE"
  fi
  $SUDO apparmor_parser -r "$PROFILE"
  bwrap_works || die "bubblewrap still can't create sandboxes. Check: sysctl kernel.apparmor_restrict_unprivileged_userns kernel.unprivileged_userns_clone"
  ok "bubblewrap can create sandboxes (AppArmor profile loaded)"
fi

grep -q landlock /sys/kernel/security/lsm 2>/dev/null || warn "Landlock is not active; sandbox file rules will be weaker."
command -v grok >/dev/null || warn "grok is not installed yet; the config will apply once it is."

# --- Install config ---------------------------------------------------------
put() { # put <relative path under home/.grok> <mode>
  local src="$SRC/home/.grok/$1" dst="$DST/$1" tmp
  tmp="$(mktemp)"
  sed "s#__HOME__#$HOME#g" "$src" > "$tmp"
  mkdir -p "$(dirname "$dst")"
  if [[ -e "$dst" ]] && ! cmp -s "$tmp" "$dst"; then
    cp -p "$dst" "$dst.bak-$TS"
    warn "replaced $dst (previous version: $dst.bak-$TS)"
  fi
  install -m "$2" "$tmp" "$dst"
  rm -f "$tmp"
  ok "$dst"
}

put config.toml                  600
put sandbox.toml                 600
put hooks/guard.json             600
put hooks/scripts/guard-shell.sh 700
put hooks/scripts/guard-read.sh  700

if [[ $LOCK -eq 1 ]]; then
  if [[ -e /etc/grok/requirements.toml ]]; then
    warn "/etc/grok/requirements.toml exists; left unchanged. Make sure it contains:"
    warn "  [ui] disable_bypass_permissions_mode = true"
  else
    $SUDO install -D -o root -g root -m 644 "$SRC/etc/grok/requirements.toml" /etc/grok/requirements.toml
    ok "/etc/grok/requirements.toml"
  fi
fi

# --- Self-test --------------------------------------------------------------
sh_hook="$DST/hooks/scripts/guard-shell.sh"; rd_hook="$DST/hooks/scripts/guard-read.sh"
t() { jq -cn --arg c "$1" '{toolName:"run_terminal_command",toolInput:{command:$c}}' | "$sh_hook" 2>/dev/null; echo $?; }
r() { jq -cn --arg p "$1" '{toolName:"read_file",toolInput:{target_file:$p}}' | "$rd_hook" 2>/dev/null; echo $?; }
[[ "$(t 'git status')" == 0 && "$(t 'sudo ls')" == 2 && "$(r src/main.rs)" == 0 && "$(r "$HOME/.ssh/id_ed25519")" == 2 ]] \
  && ok "hook self-test passed" || die "hook self-test failed"

echo
echo "Next: start grok, run /privacy and choose Opt out."
[[ -n "$(ls "$DST"/*.bak-"$TS" 2>/dev/null)" ]] && \
  echo "Copy any personal settings (e.g. [models]) back from the .bak-$TS files."
exit 0