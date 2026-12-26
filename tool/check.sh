#!/usr/bin/env bash
# Runs local verification checks for Steadyish.
# Use --fast for quick offline static checks, or run without arguments for the
# full local CI suite (excluding Mac-only Xcode checks).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

usage() {
  cat <<'EOF'
Usage: ./tool/check.sh [--fast | --help]

Runs local verification checks from the repository root.

Options:
  --fast      Run fast offline checks only:
              dart format, dart analyze, codegen --check, and engine check.
  -h, --help  Show this help message and exit.

Without options, runs the full local CI suite (excluding Mac-only Xcode tests).
EOF
}

mode="full"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --fast)
      mode="fast"
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

run_step() {
  local label="$1"
  shift
  printf '\n==> %s\n' "$label"
  "$@"
}

wiki_out=""
cleanup() {
  if [ -n "${wiki_out:-}" ] && [ -d "$wiki_out" ]; then
    rm -rf "$wiki_out"
  fi
}
trap cleanup EXIT

run_step "Format check (dart format --output=none --set-exit-if-changed .)" \
  dart format --output=none --set-exit-if-changed .

run_step "Static analysis (dart analyze --fatal-infos)" \
  dart analyze --fatal-infos

run_step "Codegen parity (dart run steadyish_engine codegen --check)" \
  dart run steadyish_engine codegen --check

run_step "Repository checks (dart run steadyish_engine check)" \
  dart run steadyish_engine check

if [ "$mode" = "fast" ]; then
  printf '\nAll fast checks passed.\n'
  exit 0
fi

run_step "Tone rule examples (dart run steadyish_engine check-sentence --example)" \
  dart run steadyish_engine check-sentence --example

wiki_out="$(mktemp -d)"
run_step "Wiki export (dart run steadyish_engine wiki-export)" \
  dart run steadyish_engine wiki-export --out "$wiki_out"

run_step "API documentation (./tool/api_docs.sh)" \
  ./tool/api_docs.sh

run_step "Core and engine tests (dart test)" \
  dart test

run_step "Website build (dart run steadyish_site)" \
  dart run steadyish_site

run_step "Website tests (dart test apps/steadyish_site)" \
  dart test apps/steadyish_site

run_step "Flutter twin tests (flutter test apps/steadyish_flutter/test)" \
  flutter test apps/steadyish_flutter/test

printf '\nAll local CI checks passed.\n'
