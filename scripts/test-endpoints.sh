#!/usr/bin/env bash
# End-to-end verification of the Lightwell lab (SKILLS.md Skill 5, automated).
# Runs against the cluster deployment via `oc exec` + Routes.
#
#   ./scripts/test-endpoints.sh [artifactory-deploy] [namespace]
#
# Env: ART_USER (default admin), ART_PASS (default: $ARTIFACTORY_ADMIN_PASSWORD
# or "password"), TEST_GA / TEST_VERSION to override the probe artifact.
set -uo pipefail

DEPLOY="${1:-artifactory}"
NS="${2:-$(oc project -q)}"
ART_USER="${ART_USER:-admin}"
ART_PASS="${ART_PASS:-${ARTIFACTORY_ADMIN_PASSWORD:-password}}"
TEST_GA="${TEST_GA:-commons-io/commons-io}"
TEST_VERSION="${TEST_VERSION:-2.11.0.rhlw-00001}"

PASS=0; FAIL=0
check() { # <name> <expected> <actual>
    if [ "$2" = "$3" ]; then echo "  ok   $1"; PASS=$((PASS+1));
    else echo "  FAIL $1 (expected $2, got $3)"; FAIL=$((FAIL+1)); fi
}
art() { # <path> -> http code
    oc exec -n "$NS" "deploy/$DEPLOY" -c artifactory -- \
        curl -s -m 60 -o /dev/null -w '%{http_code}' -u "$ART_USER:$ART_PASS" \
        "http://localhost:8082$1" 2>/dev/null
}

echo "== Artifactory health"
check "system ping" "200" "$(art /artifactory/api/system/ping)"

echo "== Lightwell validated/remediated endpoint through the proxy"
A="${TEST_GA}/${TEST_VERSION}/$(basename "$TEST_GA")-${TEST_VERSION}"
check "remediated pom via lightwell-remote" "200" "$(art "/artifactory/lightwell-remote/${A}.pom")"
check "remediated jar via lightwell-remote" "200" "$(art "/artifactory/lightwell-remote/${A}.jar")"
check "Red Hat signature (.asc)"            "200" "$(art "/artifactory/lightwell-remote/${A}.jar.asc")"
check "cached in lightwell-remote-cache"    "200" "$(art "/artifactory/api/storage/lightwell-remote-cache/${TEST_GA}/${TEST_VERSION}")"

echo "== demo application"
APP_HOST=$(oc get route -n "$NS" lightwell-app -o jsonpath='{.spec.host}' 2>/dev/null)
if [ -n "$APP_HOST" ]; then
    check "app /hello"   "200" "$(curl -sk -m 10 -o /dev/null -w '%{http_code}' "https://$APP_HOST/hello")"
    check "app /jackson" "200" "$(curl -sk -m 10 -o /dev/null -w '%{http_code}' "https://$APP_HOST/jackson")"
else
    echo "  skip: no lightwell-app route"
fi

echo
echo "passed: $PASS, failed: $FAIL"
[ "$FAIL" -eq 0 ]
