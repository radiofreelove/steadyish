#!/usr/bin/env bash
# Builds API docs for each member of the workspace and fails on any warning,
# broken link or undocumented public name. `dart doc` cannot run at the root of
# a pub workspace, so this runs it once per member, all at the same time.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/build/api}"
logs="$(mktemp -d)"
trap 'rm -rf "${logs:?}"' EXIT
members=(
  packages/steadyish_core
  packages/steadyish_engine
  apps/steadyish_site
  apps/steadyish_flutter
)

for member in "${members[@]}"; do
  name="$(basename "$member")"
  # Pages from an earlier run would count as strays.
  rm -rf "${out:?}/${name:?}"
  (
    cd "$root/$member"
    dart doc --validate-links --output "$out/$name" .
  ) >"$logs/$name" 2>&1 && touch "$logs/$name.ok" &
done
wait

status=0
for member in "${members[@]}"; do
  name="$(basename "$member")"
  if [ -e "$logs/$name.ok" ] &&
    ! grep -Eq '^[[:space:]]*(warning|error):|Found [1-9][0-9]* warning' "$logs/$name"; then
    echo "$name: API docs clean"
  else
    echo "$name: API docs need work"
    cat "$logs/$name"
    status=1
  fi
done

exit "$status"
