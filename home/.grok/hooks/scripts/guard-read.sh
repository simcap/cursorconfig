#!/usr/bin/env bash
# Grok Build PreToolUse hook for file reads. Blocks secrets and credential files.
# Allow: exit 0 with no output. Deny: exit 2, first stderr line is the reason.
set -uo pipefail

path="$(jq -r '.toolInput.target_file // .toolInput.path // .toolInput.file_path // .tool_input.file_path // empty' 2>/dev/null)" || {
  echo "guard-read: unreadable hook input" >&2; exit 2; }

secret_re='(^|/)(\.ssh|\.gnupg|\.aws|\.azure|\.kube|\.password-store)/|/\.config/gcloud/|/\.local/share/keyrings/|(^|/)(\.netrc|\.git-credentials|\.pypirc|\.npmrc)$|/\.docker/config\.json$|(^|/)\.env(\.(local|dev|development|prod|production|staging|test))?$|\.(pem|key|p12|pfx|jks|keystore|kdbx|tfstate|tfvars)$|(^|/)id_(rsa|dsa|ecdsa|ed25519)(\.pub)?$|(^|/)(credentials|secrets?|service-account)[^/]*\.(json|ya?ml|toml)$'

if printf '%s' "$path" | grep -Eiq -- "$secret_re"; then
  echo "Blocked by guard-read: $path is a secret or credential file." >&2
  exit 2
fi
exit 0
