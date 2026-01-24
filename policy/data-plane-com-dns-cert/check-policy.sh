#!/bin/bash
set -o pipefail

echo "=== Running OPA Policy Check ==="

# At this point, we know:
# 1. Plan has changes (filtered by repos.yaml)
# 2. Plan contains DNS/cert resources (filtered by repos.yaml)
# 3. SHOWFILE exists (created by repos.yaml before calling this script)

echo "🔍 Plan contains DNS/certificate resources, running policy checks..."

# Create metadata file
METADATA_FILE="$(pwd)/atlantis-metadata.json"
echo "{\"workspace\": \"$WORKSPACE\", \"project_path\": \"$PROJECT_NAME\"}" > "$METADATA_FILE"

# Run conftest and capture output
# We use --no-fail so conftest doesn't exit with error code on policy violations
# This allows us to control the output and exit behavior
# echo "DEBUG: Running conftest on $SHOWFILE with metadata $METADATA_FILE"
CONFTEST_OUT=$(conftest test "$SHOWFILE" --policy /home/atlantis/data/policy/data-plane-com-dns-cert/ --namespace terraform --data "$METADATA_FILE" --no-fail 2>&1)
# echo "DEBUG: Conftest completed"
echo ""

# Logic: Only print the word "fail" if there is at least 1 actual failure
# Note: Match both singular (1 failure) and plural (2 failures) forms
if echo "$CONFTEST_OUT" | grep -iE "[1-9][0-9]* (failures?|errors?|exceptions?)"; then
  echo "❌ --- POLICY STATUS: FAIL ---"
  echo ""
  # ONLY echo conftest output when there are actual failures
  # This output contains "fail" which is OK because we want to fail
  echo "$CONFTEST_OUT"
  echo ""
  echo "❌ Plan cannot be applied due to policy violations."
  echo "ℹ️  Authorized owners can override this by commenting: atlantis approve_policies"
  # Exit 0 so Atlantis allows the manual override workflow
  exit 0
else
  echo "✅ --- POLICY STATUS: SUCCESS ---"
  # DO NOT echo $CONFTEST_OUT here! It contains "0 failures" which has "fail" in it
  # This would cause Atlantis to detect "fail" and mark the check as failed
  echo "✅ All policy requirements met successfully."
  exit 0
fi
