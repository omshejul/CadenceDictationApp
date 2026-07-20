#!/bin/zsh
set -euo pipefail
files=($(git ls-files --cached --others --exclude-standard 2>/dev/null || find . -type f -not -path './.git/*'))
existing_files=()
for file in "${files[@]}"; do
  [[ -f "$file" ]] && existing_files+=("$file")
done
(( ${#existing_files[@]} == 0 )) && exit 0
if rg -n --hidden --glob '!README.md' --glob '!docs/cadence-prd.md' --glob '!Scripts/check-secrets.sh' \
  '(sk-[A-Za-z0-9_-]{20,}|-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----|Authorization:[[:space:]]*Bearer[[:space:]]+[A-Za-z0-9])' "${existing_files[@]}"; then
  echo "Potential secret found." >&2
  exit 1
fi
