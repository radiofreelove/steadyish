#!/usr/bin/env bash
# Prints scope=none, scope=smoke or scope=full for the iOS workflow.
#
# Reads EVENT, BRANCH, NUMBER (of the pull request) and GITHUB_REPOSITORY, and
# asks GitHub which files changed. When GitHub does not answer, it picks more
# tests and never fewer.
set -euo pipefail

# Everything that can change what the app does or shows.
relevant='^(ios/|assets/fonts/|config/|test_vectors/|packages/steadyish_core/|tool/ios_|\.github/(actions/|workflows/ios-ci-release\.yml))'

changed_files() {
  gh api --paginate "repos/$GITHUB_REPOSITORY/pulls/$NUMBER/files" --jq '.[].filename'
}

open_pull_requests() {
  gh pr list --repo "$GITHUB_REPOSITORY" --head "$BRANCH" --state open --json number --jq length
}

case "$EVENT" in
  push)
    if [ "$BRANCH" = main ]; then
      scope=full
    elif count="$(open_pull_requests)" && [ "$count" -gt 0 ]; then
      scope=none
    else
      scope=smoke
    fi
    ;;
  pull_request)
    if files="$(changed_files)" && [ -n "$files" ] && ! grep -Eq "$relevant" <<<"$files"; then
      scope=none
    else
      scope=full
    fi
    ;;
  *) scope=full ;;
esac
echo "scope=$scope"
