#!/usr/bin/env bash
# Configure the Red Hat Lightwell Network remote repository in the lab
# Artifactory and put it FIRST in maven-virtual's resolution order (the
# fencing mitigation from doc/issues.md Issue #1).
#
# RHLN credentials are read from the rhln-service-account Secret (created from
# .env — see README "Configuring RHLN access") and passed to the pod via
# stdin only: never command-line args, never logged, never committed.
#
# Repo settings follow the Red Hat docs (SKILLS.md Skill 2): List Remote
# Artifacts enabled, token authentication disabled.
#
# Usage: ./scripts/configure-lightwell-remote.sh <artifactory-deploy> [namespace] [tier-url]
set -euo pipefail

DEPLOY="${1:?usage: configure-lightwell-remote.sh <artifactory-deploy> [namespace] [tier-url]}"
NS="${2:-$(oc project -q)}"
RHLN_URL="${3:-https://packages.redhat.com/lightwell/java/remediated/}"
ART_USER="${ART_USER:-admin}"
ART_PASS="${ART_PASS:-password}"

RHLN_USER=$(oc get secret -n "$NS" rhln-service-account -o jsonpath='{.data.username}' | base64 -d)
RHLN_TOKEN=$(oc get secret -n "$NS" rhln-service-account -o jsonpath='{.data.token}' | base64 -d)

echo "== configuring lightwell-remote (tier: $RHLN_URL)"
oc exec -i -n "$NS" "deploy/$DEPLOY" -c artifactory -- bash -s <<EOF
set -euo pipefail
curl -fs -u "$ART_USER:$ART_PASS" -X PATCH -H "Content-Type: application/yaml" \
    --data-binary @- http://localhost:8082/artifactory/api/system/configuration <<'YAML'
remoteRepositories:
  lightwell-remote:
    type: maven
    url: $RHLN_URL
    username: "$RHLN_USER"
    password: "$RHLN_TOKEN"
    description: Red Hat Lightwell Network remediated Java repository
    listRemoteFolderItems: true
virtualRepositories:
  maven-virtual:
    type: maven
    repositories:
      - lightwell-remote
      - central-remote
    description: Lab virtual repo - lightwell-remote resolves first
YAML
echo
echo "== upstream auth check (from inside the cluster)"
curl -s -o /dev/null -w "packages.redhat.com direct: %{http_code}\n" \
    -u "$RHLN_USER:$RHLN_TOKEN" "$RHLN_URL"
echo "== proxy check"
curl -s -o /dev/null -w "lightwell-remote via Artifactory: %{http_code}\n" \
    -u "$ART_USER:$ART_PASS" "http://localhost:8082/artifactory/lightwell-remote/"
EOF
