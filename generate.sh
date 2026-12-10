#!/bin/bash

set -euo pipefail

UNCOVER="${UNCOVER:-uncover}"
failed=0
kept=0

mkdir -p data

for file in ./queries/*; do
  [ -f "$file" ] || continue
  basefile=$(basename "$file")
  target_file="data/$basefile"
  query_content=$(< "$file")

  # A failed query (API error, quota, invalid syntax) must not wipe the existing data file.
  # stdin closed: uncover reads extra queries from a non-terminal stdin and would hang on an open one.
  if ! raw=$("$UNCOVER" -silent -md "$query_content" -l 10000 </dev/null); then
    echo "::warning::query $basefile failed, keeping $target_file" >&2
    failed=$((failed + 1))
    continue
  fi
  results=$(printf '%s\n' "$raw" | sed '/^$/d' | sort -u)

  # uncover can exit 0 on an API error: an empty answer never replaces existing results.
  if [ -z "$results" ] && grep -q . "$target_file" 2>/dev/null; then
    echo "::warning::query $basefile returned nothing, keeping $target_file" >&2
    kept=$((kept + 1))
    continue
  fi

  if [ ! -f "$target_file" ] || ! cmp -s <(printf '%s\n' "$results") "$target_file"; then
    printf '%s\n' "$results" > "$target_file"
  fi
done

# merged all IPs into a single file
sort -u data/* | sed '/^$/d' > ips.txt

echo "$failed query(ies) failed, $kept empty answer(s) ignored" >&2
