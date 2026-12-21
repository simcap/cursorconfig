#!/usr/bin/env bash
# Grok Build PreToolUse hook for shell commands.
# Allow: exit 0 with no output. Deny: exit 2, first stderr line is the reason.
# A tripwire for common mistakes and prompt injections, not a security boundary.
set -uo pipefail

cmd="$(jq -r '.toolInput.command // .tool_input.command // empty' 2>/dev/null)" || {
  echo "guard-shell: unreadable hook input" >&2; exit 2; }

deny() { echo "Blocked by guard-shell: $1. Do not work around this; ask the user instead." >&2; exit 2; }
check() { printf '%s' "$cmd" | grep -Eiq -- "$1" && deny "$2"; }

S='(^|[;&|(`[:space:]])'   # start of a command word

check "${S}(sudo|su|doas|pkexec)([[:space:]]|$)"                              "privilege escalation"
check '(curl|wget|fetch)[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da|k)?sh([[:space:]]|$)' "piping a download into a shell"
check '(curl|wget)[^|]*\|[[:space:]]*(python3?|node|perl|ruby)([[:space:]]|$)' "piping a download into an interpreter"
check 'base64[[:space:]]+(-d|--decode)[^|]*\|[[:space:]]*(ba|z)?sh'           "decoding and executing hidden code"
check "${S}rm[[:space:]]+(-[a-zA-Z]*[[:space:]]+)*(/|/\*|~|~/|\\\$HOME|\\\$HOME/)([[:space:]]|$)" "deleting / or the home folder"
check "${S}(mkfs(\.[a-z0-9]+)?|dd[[:space:]]+if=|shred|wipefs)([[:space:]]|$)"  "disk-level destructive command"
check 'chmod[[:space:]]+(-R[[:space:]]+)?(0?777|a\+rwx)'                       "world-writable permissions"
check 'git[[:space:]]+push([^;&|]*)([[:space:]](-f|--force|--force-with-lease|--mirror|--delete)([[:space:]=]|$)|[[:space:]]\+)' "force-push or remote deletion"
check 'git[[:space:]]+(config|remote[[:space:]]+(add|set-url|remove))'        "changing git config or remotes"
check 'git[[:space:]]+filter-(branch|repo)'                                    "rewriting git history"
check '(\.ssh/|\.gnupg/|\.aws/|\.azure/|\.config/gcloud|\.kube/|\.docker/config\.json|\.netrc|\.git-credentials|\.password-store|\.local/share/keyrings|\.mozilla/|\.config/(google-chrome|chromium|BraveSoftware)|\.pypirc|\.npmrc)' "touching credential or browser files"
check '(^|[[:space:]/"'"'"'])\.env(\.(local|dev|development|prod|production|staging|test))?([[:space:]"'"'"';|&]|$)' "touching a .env secrets file"
check '(^|[;&|(`])[[:space:]]*(printenv|env)[[:space:]]*($|[|;&>])'           "dumping environment variables"
check "${S}(crontab|systemctl|service|update-rc\.d)([[:space:]]|$)"           "changing system services or scheduled jobs"
check '>>?[[:space:]]*(~|\$HOME|/home/[^/[:space:]]+)/\.(bashrc|zshrc|profile|bash_profile|zprofile|config/fish)' "editing shell startup files"
check '(~|\$HOME|/home/[^/[:space:]]+)/\.grok/'                                "modifying Grok's own configuration"
check "${S}(npm|pnpm|yarn)[[:space:]]+(publish|adduser|login|token)"          "publishing or registry credentials"
check "${S}(twine[[:space:]]+upload|cargo[[:space:]]+publish|gem[[:space:]]+push)" "publishing a package"
check "${S}(npm|pnpm)[[:space:]]+(i|install|add)[[:space:]]+(-g|--global)"    "global package install"
check "${S}(nc|ncat|netcat|socat)([[:space:]]|$)"                              "raw network sockets"

exit 0
