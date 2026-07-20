#!/bin/zsh
set -euo pipefail

if [[ -z "${OPENAI_API_KEY:-}" ]]; then
  print -u2 "OPENAI_API_KEY is required for make test-live."
  exit 2
fi
if ! command -v jq >/dev/null 2>&1; then
  print -u2 "jq is required for the live OpenAI smoke test."
  exit 2
fi

smoke_response="$(mktemp -t cadence-openai-smoke)"
trap 'rm -f "$smoke_response"' EXIT

http_status="$(curl --silent --show-error \
  --output "$smoke_response" \
  --write-out '%{http_code}' \
  --request POST \
  --header "Authorization: Bearer $OPENAI_API_KEY" \
  --header 'Content-Type: application/json' \
  --data-binary '{
    "model": "gpt-5.6-terra",
    "reasoning": {"effort": "none"},
    "store": false,
    "max_output_tokens": 256,
    "instructions": "Remove filler words. Preserve negation, numbers, and email addresses. Return only the cleaned text.",
    "input": "Um, do not send 17 reports to cadence-live-test@example.com."
  }' \
  'https://api.openai.com/v1/responses')"

if [[ "$http_status" != 2* ]]; then
  error_code="$(jq -r '.error.code // "unknown"' "$smoke_response")"
  print -u2 "OpenAI live smoke failed: HTTP $http_status ($error_code)."
  exit 1
fi

output_text="$(jq -r '[.output[]?.content[]? | select(.type == "output_text") | .text] | join("")' "$smoke_response")"
model="$(jq -r '.model // ""' "$smoke_response")"
if [[ "$model" != gpt-5.6-terra* ]]; then
  print -u2 "OpenAI live smoke returned an unexpected model identifier."
  exit 1
fi
if [[ "${output_text:l}" != *not* || "$output_text" != *17* || "$output_text" != *cadence-live-test@example.com* ]]; then
  print -u2 "OpenAI live smoke failed semantic-preservation checks."
  exit 1
fi

print "OpenAI Responses live smoke passed (HTTP $http_status, model gpt-5.6-terra)."
node Scripts/live-realtime-smoke.mjs
