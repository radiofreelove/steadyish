#!/usr/bin/env bash
# Builds API docs for each pure Dart package and fails on any warning, broken
# link or undocumented public name. `dart doc` cannot run at the root of a pub
# workspace, so this runs it once per package.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/build/api}"
status=0

for package in packages/steadyish_core packages/steadyish_engine apps/steadyish_site; do
  name="$(basename "$package")"
  log="$(mktemp)"
  if (cd "$root/$package" && dart doc --validate-links --output "$out/$name" .) >"$log" 2>&1 \
    && ! grep -Eq '^[[:space:]]*(warning|error):|Found [1-9][0-9]* warning' "$log"; then
    echo "$name: API docs clean"
  else
    echo "$name: API docs need work"
    cat "$log"
    status=1
  fi
  rm -f "$log"
done

exit "$status"
