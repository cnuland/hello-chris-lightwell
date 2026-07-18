#!/usr/bin/env bash
# Bootstrap a fresh Artifactory OSS instance for the Lightwell lab:
#   - central-remote  (Maven Central fallback)
#   - maven-virtual   (virtual repo the builds resolve through)
#   - anonymous read access (lab convenience; harden for anything real)
#
# NOTE: Artifactory OSS does not allow the /api/repositories create API
# (Pro-only). The YAML PATCH to /api/system/configuration below is the
# OSS-supported path. lightwell-remote is added in Phase 6 with RHLN
# credentials — see SKILLS.md Skill 2.
#
# Usage:
#   ART_URL=http://localhost:8082 ART_USER=admin ART_PASS=password ./bootstrap-artifactory.sh
# In-cluster:
#   cat scripts/bootstrap-artifactory.sh | oc exec -i deploy/<name> -c artifactory -- bash -s
set -euo pipefail

ART_URL="${ART_URL:-http://localhost:8082}"
ART_USER="${ART_USER:-admin}"
ART_PASS="${ART_PASS:-password}"
CFG="$ART_URL/artifactory/api/system/configuration"

echo "== waiting for Artifactory at $ART_URL"
for i in $(seq 1 60); do
    curl -fs -m 5 "$ART_URL/artifactory/api/system/ping" >/dev/null 2>&1 && break
    sleep 5
done
curl -fs -m 5 "$ART_URL/artifactory/api/system/ping" >/dev/null

echo "== applying repository + security configuration"
curl -fs -u "$ART_USER:$ART_PASS" -X PATCH -H "Content-Type: application/yaml" \
    --data-binary @- "$CFG" <<'EOF'
security:
  anonAccessEnabled: true
remoteRepositories:
  central-remote:
    type: maven
    url: https://repo1.maven.org/maven2
    description: Maven Central fallback; lightwell-remote is added with RHLN credentials
virtualRepositories:
  maven-virtual:
    type: maven
    repositories:
      - central-remote
    description: Lab virtual repo - lightwell-remote resolves first once configured
EOF
echo

echo "== verifying"
curl -fs -u "$ART_USER:$ART_PASS" "$ART_URL/artifactory/api/repositories" | grep -o '"key" : "[^"]*"' || true
printf "anonymous resolution: "
curl -s -o /dev/null -w "%{http_code}\n" \
    "$ART_URL/artifactory/maven-virtual/org/apache/commons/commons-lang3/3.14.0/commons-lang3-3.14.0.pom"
