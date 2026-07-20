#!/bin/zsh
set -euo pipefail
[[ -f "$HOME/.zshenv" ]] && source "$HOME/.zshenv"
[[ -n "${OPENAI_API_KEY:-}" ]] || { echo "OPENAI_API_KEY is not configured for development." >&2; exit 1; }
exec "${PWD}/DerivedData/Build/Products/Debug/Cadence.app/Contents/MacOS/Cadence"

