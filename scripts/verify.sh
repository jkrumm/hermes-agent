#!/usr/bin/env bash
# Probes the live gateway: process, API server connected, API /health, the agw inference
# gateway + door token, local patches —
# and `hermes serve` (Desktop backend): answering AND gated (auth_required, ticket mint refused).
# Exit 0 = live and healthy. Exit 1 = a check of what this repo deploys failed. Exit 3 = only a check
# of a dependency this repo does not ship failed (deploy.sh never rolls back for that; `make verify`
# collapses both to make's own failure status). Read-only — safe to run any time (`make verify`).
set -uo pipefail
CHECK="$(cd "$(dirname "$0")" && pwd)/inference-gateway-check.sh"
cd "$(dirname "$0")/.."

STATE="$HOME/.hermes/gateway_state.json"
fail=0
extfail=0
bad() { echo "  ✗ $1"; fail=1; }
bad_ext() { echo "  ✗ $1 [external dependency]"; extfail=1; }
ok() { echo "  ✓ $1"; }

if [[ ! -f "$STATE" ]]; then
  bad "no $STATE — gateway never started"
  exit 1
fi

pid=$(jq -r '.pid // 0' "$STATE")
state=$(jq -r '.gateway_state // ""' "$STATE")
api=$(jq -r '.platforms.api_server.state // ""' "$STATE")

if [[ "$state" == "running" && "$pid" =~ ^[0-9]+$ && "$pid" -gt 0 ]] && kill -0 "$pid" 2>/dev/null; then ok "gateway running (pid alive)"; else bad "gateway_state=$state pid=$pid"; fi
if [[ "$api" == "connected" ]]; then ok "api_server connected"; else bad "api_server=$api"; fi

host=$(timeout 10 "$HOME/.local/bin/secrets-run" read op://hermes/gateway/host 2>/dev/null || true)
if [[ -z "$host" ]]; then
  bad_ext "gateway host did not resolve (secrets-run)"
else
  code=$(curl -s -m 5 -o /dev/null -w '%{http_code}' "http://$host:8642/health" || true)
  if [[ "$code" == "200" ]]; then ok "api /health 200"; else bad "api /health -> ${code:-no response}"; fi
fi

# The agw inference gateway (:7794) — every model call goes through it with the `hermes=` door token.
# Not Hermes' own messaging gateway above.
# A `fail` line is the dependency's outage; a checker that gives no verdict, or exits non-zero without
# naming a failure, is this repo's own script breaking.
gwout=$(/bin/bash "$CHECK")
gwrc=$?
gwok=0
gwfail=0
while IFS= read -r line; do
  case "$line" in
    "ok "*) gwok=1; ok "${line#ok }" ;;
    "fail "*) gwfail=1; bad_ext "${line#fail }" ;;
  esac
done <<<"$gwout"
if ((!gwfail && (gwrc || !gwok))); then bad "inference-gateway-check.sh broke (exit $gwrc, no fail line)"; fi

# /api/status is public by design, so "answers 200" alone would pass an ungated serve.
serve=$(curl -s -m 20 http://127.0.0.1:9119/api/status 2>/dev/null || true)
ticket=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -X POST http://127.0.0.1:9119/api/auth/ws-ticket 2>/dev/null || true)
if [[ -z "$serve" ]]; then bad "hermes serve :9119 not answering"
elif ! jq -e '.auth_required == true' >/dev/null 2>&1 <<<"$serve"; then bad "hermes serve UNGATED (auth_required != true)"
elif [[ "$ticket" != "401" ]]; then bad "hermes serve unauthenticated ws-ticket -> ${ticket:-no response}, not 401"
else ok "hermes serve gated (:9119)"; fi

patches=$(make --no-print-directory patch-check 2>&1)
if grep -q '✗' <<<"$patches"; then bad "local patches"; echo "$patches"; else ok "local patches applied"; fi

cronskills=$(make --no-print-directory cron-skills-check 2>&1)
if grep -q '✗' <<<"$cronskills"; then bad "cron job skills"; echo "$cronskills"; else ok "cron job skills resolve"; fi

# A patch-set or upstream update can start stripping a secret a skill curls with: Argo then answers 401.
if secretenv=$(make --no-print-directory secret-env-check 2>&1); then ok "skill secrets reach terminal commands"
else bad "skill secrets stripped from terminal commands"; echo "$secretenv"; fi

if ((fail)); then exit 1; fi
if ((extfail)); then exit 3; fi
exit 0
