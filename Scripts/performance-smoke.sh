#!/bin/zsh
set -euo pipefail

if pgrep -x Cadence >/dev/null; then
  print -u2 "Close the running Cadence instance before isolated performance measurement."
  exit 2
fi

xcodebuild -project Cadence.xcodeproj -scheme Cadence -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath DerivedData \
  CODE_SIGNING_ALLOWED=NO build >/dev/null

executable="DerivedData/Build/Products/Release/Cadence.app/Contents/MacOS/Cadence"
"$executable" --ui-testing >/dev/null 2>&1 &
cadence_perf_pid=$!
trap 'kill "$cadence_perf_pid" 2>/dev/null || true; wait "$cadence_perf_pid" 2>/dev/null || true' EXIT

sleep 8
samples=""
for _ in {1..5}; do
  sample="$(ps -p "$cadence_perf_pid" -o rss= -o %cpu= | xargs)"
  [[ -n "$sample" ]] || { print -u2 "Cadence exited during performance measurement."; exit 1; }
  samples+="$sample"$'\n'
  sleep 2
done

metrics="$(print -r -- "$samples" | awk '
  NF == 2 { count += 1; rss += $1; cpu += $2; if ($1 > max_rss) max_rss = $1 }
  END {
    if (count == 0) exit 1
    printf "max_rss_kb=%d average_cpu=%.2f", max_rss, cpu / count
  }
')"
max_rss_kb="${${metrics#max_rss_kb=}%% *}"
average_cpu="${metrics##*average_cpu=}"
print "Cadence idle performance: $metrics"

if (( max_rss_kb >= 102400 )); then
  print -u2 "Idle memory exceeds the PRD 100 MB budget."
  exit 1
fi
if ! awk -v cpu="$average_cpu" 'BEGIN { exit !(cpu < 1.0) }'; then
  print -u2 "Idle CPU exceeds the PRD 1% budget."
  exit 1
fi
