#!/usr/bin/env bash
# Applies or checks GitHub branch protection ruleset 30287277 against
# config/branch_protection.json using the maintainer's gh authentication.
#
# Usage:
#   ./tool/branch_protection.sh --check [--config PATH]
#   ./tool/branch_protection.sh --apply [--config PATH]
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
config="$root/config/branch_protection.json"
mode=""

usage() {
  echo "Usage: $0 (--check | --apply) [--config PATH]" >&2
  exit 2
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --check|--apply)
      if [ -n "$mode" ]; then
        usage
      fi
      mode="$1"
      shift
      ;;
    --config)
      if [ "$#" -lt 2 ]; then
        usage
      fi
      config="$2"
      shift 2
      ;;
    *)
      usage
      ;;
  esac
done

if [ -z "$mode" ]; then
  usage
fi

for cmd in gh jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Missing required tool: $cmd" >&2
    exit 1
  fi
done

if [ ! -f "$config" ]; then
  echo "Policy file not found: $config" >&2
  exit 1
fi

repository="$(jq -er '.repository' "$config")"
ruleset_id="$(jq -er '.ruleset_id' "$config")"
endpoint="repos/${repository}/rulesets/${ruleset_id}"

# Keep only the managed fields and sort arrays so server-generated metadata
# and ordering differences do not look like policy drift.
normalize_filter='
{
  name: .name,
  target: .target,
  enforcement: .enforcement,
  conditions: {
    ref_name: {
      include: ((.conditions.ref_name.include // []) | sort),
      exclude: ((.conditions.ref_name.exclude // []) | sort)
    }
  },
  bypass_actors: (
    [(.bypass_actors // [])[] | {actor_id, actor_type, bypass_mode}]
    | sort_by(.actor_type, .actor_id, .bypass_mode)
  ),
  rules: (
    [(.rules // [])[] |
      if .type == "required_status_checks" then
        {
          type: .type,
          parameters: {
            strict_required_status_checks_policy: (.parameters.strict_required_status_checks_policy // false),
            do_not_enforce_on_create: (.parameters.do_not_enforce_on_create // false),
            required_status_checks: (
              [(.parameters.required_status_checks // [])[] | {context, integration_id}]
              | sort_by(.context, .integration_id)
            )
          }
        }
      elif .type == "pull_request" then
        {
          type: .type,
          parameters: {
            required_approving_review_count: (.parameters.required_approving_review_count // 0),
            dismiss_stale_reviews_on_push: (.parameters.dismiss_stale_reviews_on_push // false),
            require_code_owner_review: (.parameters.require_code_owner_review // false),
            require_last_push_approval: (.parameters.require_last_push_approval // false),
            required_review_thread_resolution: (.parameters.required_review_thread_resolution // false)
          }
        }
      elif (.parameters // null) != null then
        {type: .type, parameters: .parameters}
      else
        {type: .type}
      end
    ]
    | sort_by(.type)
  )
}
'

if [ "$mode" = "--apply" ]; then
  jq '.ruleset' "$config" | gh api \
    --method PUT \
    -H "Accept: application/vnd.github+json" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    "$endpoint" \
    --input - >/dev/null
  echo "Applied branch protection policy to $endpoint."
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

jq -S ".ruleset | $normalize_filter" "$config" >"$tmp/expected.json"
gh api \
  -H "Accept: application/vnd.github+json" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  "$endpoint" | jq -S "$normalize_filter" >"$tmp/live.json"

if diff -u "$tmp/expected.json" "$tmp/live.json" >"$tmp/diff.txt"; then
  echo "Branch protection matches $config."
  exit 0
fi

echo "Branch protection drift detected for $endpoint:" >&2
cat "$tmp/diff.txt" >&2
exit 1
