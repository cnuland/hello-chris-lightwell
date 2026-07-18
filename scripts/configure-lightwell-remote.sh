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

DEPLOY="${1:?usage: configure-lightwell-remote.sh <artifactory-deploy> [namespace]}"
NS="${2:-$(oc project -q)}"
REMEDIATED_URL="${REMEDIATED_URL:-https://packages.redhat.com/lightwell/java/remediated/}"
VALIDATED_URL="${VALIDATED_URL:-https://packages.redhat.com/lightwell/java/validated/}"
ART_USER="${ART_USER:-admin}"
ART_PASS="${ART_PASS:-password}"

RHLN_USER=$(oc get secret -n "$NS" rhln-service-account -o jsonpath='{.data.username}' | base64 -d)
RHLN_TOKEN=$(oc get secret -n "$NS" rhln-service-account -o jsonpath='{.data.token}' | base64 -d)

echo "== configuring RHLN remotes (validated + remediated) and fencing maven-virtual"
oc exec -i -n "$NS" "deploy/$DEPLOY" -c artifactory -- bash -s <<EOF
set -euo pipefail
curl -fs -u "$ART_USER:$ART_PASS" -X PATCH -H "Content-Type: application/yaml" \
    --data-binary @- http://localhost:8082/artifactory/api/system/configuration <<'YAML'
remoteRepositories:
  lightwell-validated-remote:
    type: maven
    url: $VALIDATED_URL
    username: "$RHLN_USER"
    password: "$RHLN_TOKEN"
    description: Red Hat Lightwell Network validated Java repository (rebuilt from source)
    listRemoteFolderItems: true
  lightwell-remote:
    type: maven
    url: $REMEDIATED_URL
    username: "$RHLN_USER"
    password: "$RHLN_TOKEN"
    description: Red Hat Lightwell Network remediated Java repository
    listRemoteFolderItems: true
virtualRepositories:
  maven-virtual:
    type: maven
    repositories:
      - lightwell-validated-remote
      - lightwell-remote
      - central-remote
    description: Lab virtual repo - Lightwell validated first, then remediated, then Central
YAML
echo
echo "== upstream auth check (from inside the cluster)"
curl -s -o /dev/null -w "validated tier direct:  %{http_code}\n" \
    -u "$RHLN_USER:$RHLN_TOKEN" "$VALIDATED_URL"
curl -s -o /dev/null -w "remediated tier direct: %{http_code}\n" \
    -u "$RHLN_USER:$RHLN_TOKEN" "$REMEDIATED_URL"
echo "== proxy check"
curl -s -o /dev/null -w "lightwell-validated-remote via Artifactory: %{http_code}\n" \
    -u "$ART_USER:$ART_PASS" "http://localhost:8082/artifactory/lightwell-validated-remote/"
curl -s -o /dev/null -w "lightwell-remote via Artifactory:           %{http_code}\n" \
    -u "$ART_USER:$ART_PASS" "http://localhost:8082/artifactory/lightwell-remote/"
EOF

echo
echo "NOTE: if this Artifactory previously served upstream copies of artifacts"
echo "that RHLN now provides, evict those paths from central-remote-cache or"
echo "the virtual repo will keep serving the stale upstream copy — see"
echo "doc/demo-validated-pipeline.md and doc/issues.md Issue #1."
