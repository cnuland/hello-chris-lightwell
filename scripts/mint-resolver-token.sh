#!/usr/bin/env bash
# Mint an Artifactory access token for Maven resolution and store it as the
# `artifactory-resolver` Secret consumed by the BuildConfig.
#
# Artifactory OSS quirks (see doc/issues.md Issue #2): anonymous access and
# the users/permissions REST APIs are unavailable, but the token API works.
# The lab therefore uses an admin-user token against the throwaway instance.
# For anything real: create a dedicated read-only user in the UI and mint the
# token for that user instead.
#
# Usage: ./scripts/mint-resolver-token.sh <deployment-name> [namespace]
set -euo pipefail

DEPLOY="${1:?usage: mint-resolver-token.sh <deployment-name> [namespace]}"
NS="${2:-$(oc project -q)}"
ART_USER="${ART_USER:-admin}"
ART_PASS="${ART_PASS:-password}"

TOKEN=$(oc exec -n "$NS" "deploy/$DEPLOY" -c artifactory -- \
    curl -sf -m 20 -u "$ART_USER:$ART_PASS" -X POST \
    "http://localhost:8082/artifactory/api/security/token" \
    -d "username=$ART_USER" -d "scope=member-of-groups:*" -d "expires_in=0" \
    | python3 -c 'import sys,json; print(json.load(sys.stdin)["access_token"])')

oc delete secret artifactory-resolver -n "$NS" --ignore-not-found >/dev/null
oc create secret generic artifactory-resolver -n "$NS" \
    --from-literal=username="$ART_USER" \
    --from-literal=token="$TOKEN"
echo "secret/artifactory-resolver refreshed in namespace $NS"
