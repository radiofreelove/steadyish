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
pycache_dir=""
cleanup() {
  if [ -n "${wiki_out:-}" ] && [ -d "$wiki_out" ]; then
    rm -rf "$wiki_out"
  fi
  if [ -n "${pycache_dir:-}" ] && [ -d "$pycache_dir" ]; then
    rm -rf "$pycache_dir"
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

if python3 -c 'import playwright' >/dev/null 2>&1; then
  run_step "Website text resize (python3 tool/check_text_resize.py)" \
    python3 tool/check_text_resize.py
else
  printf '\n==> Skipping tool/check_text_resize.py (playwright not installed)\n'
fi

run_step "Flutter twin tests (flutter test apps/steadyish_flutter/test)" \
  flutter test apps/steadyish_flutter/test

check_shell_syntax() {
  local script
  for script in "$@"; do
    bash -n "$script"
  done
}

shell_scripts=(tool/*.sh .githooks/*)

run_step "Shell syntax (bash -n tool/*.sh .githooks/*)" \
  check_shell_syntax "${shell_scripts[@]}"

if command -v shellcheck >/dev/null 2>&1; then
  run_step "Shell lint (shellcheck tool/*.sh .githooks/*)" \
    shellcheck "${shell_scripts[@]}"
else
  printf '\n==> Skipping shellcheck (not installed)\n'
fi

pycache_dir="$(mktemp -d)"
run_step "Python syntax (python3 -m py_compile tool/*.py)" \
  env PYTHONPYCACHEPREFIX="$pycache_dir" python3 -m py_compile tool/*.py
rm -rf "$pycache_dir"

if command -v ruff >/dev/null 2>&1; then
  run_step "Python lint (ruff check --select E,F --ignore E501 tool/*.py)" \
    ruff check --select E,F --ignore E501 tool/*.py
else
  printf '\n==> Skipping ruff (not installed)\n'
fi

printf '\nAll local CI checks passed.\n'
