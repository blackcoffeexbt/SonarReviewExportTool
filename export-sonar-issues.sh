#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   export SONAR_TOKEN="your_token"
#   export SONAR_HOST="http://localhost:9000"
#   export SONAR_PROJECT="lnbitsbox"
#
#   ./export-sonar-issues.sh reliability medium
#   ./export-sonar-issues.sh security high
#   ./export-sonar-issues.sh maintainability low

SONAR_HOST="${SONAR_HOST:-http://localhost:9000}"
SONAR_PROJECT="${SONAR_PROJECT:-lnbitsbox}"
SONAR_TOKEN="${SONAR_TOKEN:?Set SONAR_TOKEN first}"
SONAR_BRANCH="${SONAR_BRANCH:-}"

ISSUE_TYPE="${1:-}"
ISSUE_LEVEL="${2:-}"

if [ -z "$ISSUE_TYPE" ] || [ -z "$ISSUE_LEVEL" ]; then
  echo "Usage: $0 <security|reliability|maintainability> <blocker|high|medium|med|low|info>"
  exit 1
fi

ISSUE_TYPE="$(echo "$ISSUE_TYPE" | tr '[:upper:]' '[:lower:]')"
ISSUE_LEVEL="$(echo "$ISSUE_LEVEL" | tr '[:upper:]' '[:lower:]')"

case "$ISSUE_TYPE" in
  security)
    SONAR_QUALITY="SECURITY"
    ;;
  reliability)
    SONAR_QUALITY="RELIABILITY"
    ;;
  maintainability)
    SONAR_QUALITY="MAINTAINABILITY"
    ;;
  *)
    echo "Unknown type: $ISSUE_TYPE"
    echo "Use: security, reliability, maintainability"
    exit 1
    ;;
esac

case "$ISSUE_LEVEL" in
  blocker)
    SONAR_IMPACT_SEVERITY="BLOCKER"
    SAFE_LEVEL="blocker"
    ;;
  high)
    SONAR_IMPACT_SEVERITY="HIGH"
    SAFE_LEVEL="high"
    ;;
  medium|med)
    SONAR_IMPACT_SEVERITY="MEDIUM"
    SAFE_LEVEL="medium"
    ;;
  low)
    SONAR_IMPACT_SEVERITY="LOW"
    SAFE_LEVEL="low"
    ;;
  info)
    SONAR_IMPACT_SEVERITY="INFO"
    SAFE_LEVEL="info"
    ;;
  *)
    echo "Unknown level: $ISSUE_LEVEL"
    echo "Use: blocker, high, medium, med, low, info"
    exit 1
    ;;
esac

OUT_JSONL="sonar-${ISSUE_TYPE}-${SAFE_LEVEL}.jsonl"
OUT_JSON="sonar-${ISSUE_TYPE}-${SAFE_LEVEL}.json"
OUT_MD="sonar-${ISSUE_TYPE}-${SAFE_LEVEL}.md"

rm -f "$OUT_JSONL" "$OUT_JSON" "$OUT_MD"

page=1
page_size=500
total=0

echo "Exporting unresolved SonarQube issues"
echo "  Project:  $SONAR_PROJECT"
echo "  Quality:  $SONAR_QUALITY"
echo "  Severity: $SONAR_IMPACT_SEVERITY"
if [ -n "$SONAR_BRANCH" ]; then
  echo "  Branch:   $SONAR_BRANCH"
fi
echo

while true; do
  curl_args=(
    -s
    -u "$SONAR_TOKEN:"
    --get "$SONAR_HOST/api/issues/search"
    --data-urlencode "componentKeys=$SONAR_PROJECT"
    --data-urlencode "resolved=false"
    --data-urlencode "impactSoftwareQualities=$SONAR_QUALITY"
    --data-urlencode "impactSeverities=$SONAR_IMPACT_SEVERITY"
    --data-urlencode "p=$page"
    --data-urlencode "ps=$page_size"
  )

  if [ -n "$SONAR_BRANCH" ]; then
    curl_args+=(--data-urlencode "branch=$SONAR_BRANCH")
  fi

  response="$(curl "${curl_args[@]}")"

  if echo "$response" | jq -e '.errors' >/dev/null 2>&1; then
    echo "SonarQube API error:"
    echo "$response" | jq .
    exit 1
  fi

  count="$(echo "$response" | jq '.issues | length')"
  total="$(echo "$response" | jq '.total // 0')"

  echo "Page $page: $count issues, total reported: $total"

  if [ "$count" -gt 0 ]; then
    echo "$response" | jq -c '.issues[]' >> "$OUT_JSONL"
  fi

  fetched=$(( page * page_size ))

  if [ "$fetched" -ge "$total" ] || [ "$count" -eq 0 ]; then
    break
  fi

  page=$(( page + 1 ))
done

if [ ! -s "$OUT_JSONL" ]; then
  echo
  echo "No matching unresolved issues found."
  exit 0
fi

jq -s '.' "$OUT_JSONL" > "$OUT_JSON"

{
  echo "# SonarQube issues: $ISSUE_TYPE / $SAFE_LEVEL"
  echo
  echo "- Project: \`$SONAR_PROJECT\`"
  echo "- Server: \`$SONAR_HOST\`"
  echo "- Quality: \`$SONAR_QUALITY\`"
  echo "- Impact severity: \`$SONAR_IMPACT_SEVERITY\`"
  echo "- Total: \`$total\`"
  if [ -n "$SONAR_BRANCH" ]; then
    echo "- Branch: \`$SONAR_BRANCH\`"
  fi
  echo

  jq -r --arg quality "$SONAR_QUALITY" '
    def matchingImpact:
      (.impacts[]? | select(.softwareQuality == $quality));

    "## " +
    (
      matchingImpact.severity //
      .severity //
      "UNKNOWN"
    ) +
    " — " + (.message // "No message") + "\n" +

    "- File: `" + (.component | sub("^.*:"; "")) + "`\n" +
    "- Line: " + ((.line // "n/a") | tostring) + "\n" +
    "- Rule: `" + (.rule // "n/a") + "`\n" +
    "- Status: `" + (.status // "n/a") + "`\n" +
    "- Effort: `" + (.effort // "n/a") + "`\n" +
    "- Key: `" + (.key // "n/a") + "`\n" +
    "- Legacy type: `" + (.type // "n/a") + "`\n" +
    "- Legacy severity: `" + (.severity // "n/a") + "`\n" +
    (
      if .impacts then
        "- Impacts: `" +
        ([.impacts[] | (.softwareQuality + ":" + .severity)] | join(", ")) +
        "`\n"
      else
        ""
      end
    )
  ' "$OUT_JSONL"
} > "$OUT_MD"

echo
echo "Wrote:"
echo "  $OUT_JSONL"
echo "  $OUT_JSON"
echo "  $OUT_MD"
