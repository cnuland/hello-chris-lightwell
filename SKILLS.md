# SKILLS.md — RHLN + Artifactory procedures

Step-by-step skills used in this lab. Derived from the
[Red Hat Lightwell Network configuration docs](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/)
— when in doubt, the Red Hat docs win.

---

## Skill 1 — Create an RHLN service account

**Requires:** an active Red Hat Lightwell Network membership.

1. Log in to the Red Hat Hybrid Cloud Console with your Lightwell-entitled org.
2. Create a **service account** scoped for Lightwell Network repository access.
3. Record the **username** — format `XXXXXXX|service-account-name` — and the
   generated **token**. The token is shown once.
4. Store both ONLY in `.env` (`RHLN_SA_USERNAME`, `RHLN_SA_TOKEN`).

> ⚠️ These credentials are confidential under the RHLN terms of use. See the
> caution in [README.md](README.md#configuring-rhln-access).

## Skill 2 — Configure Artifactory to proxy the RHLN Java repository

Per the [Java repository guide](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/current/configure-configure_artifactory_to_use_rhln_repository):

1. In the JFrog Platform console: **Administration → Repositories → Create a
   Repository → Remote**, package type **Maven**.
2. **Repository Key:** `lightwell-remote`.
3. **URL:** your membership tier's endpoint, e.g.
   `https://packages.redhat.com/lightwell/java/remediated/`.
4. **User Name:** the RHLN service-account username (`XXXXXXX|service-account-name`).
5. **Password / Access Token:** the RHLN service-account token.
6. Under **Maven Settings**, check **List Remote Artifacts** (makes content
   browsable).
7. Ensure **Enable Token Authentication** is **cleared**; leave other fields at
   defaults. Save.

**Verify:** browse the `lightwell-remote` repo in Artifactory and confirm
artifacts list and cache from packages.redhat.com.

## Skill 3 — Configure the RHLN Python repository (optional)

Per the [Python repository guide](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/current/configure-configure_artifactory_to_use_rhln_repository_python):
same flow with package type **PyPI** and URL
`https://packages.redhat.com/lightwell/python/validated/`
(content API: `https://packages.redhat.com/api/pulp-content/lightwell/python/validated/`).

## Skill 4 — Route Maven builds through Artifactory

1. Create a **virtual** Maven repo (e.g. `maven-virtual`) with `lightwell-remote`
   first in resolution order (add a Central remote only if you explicitly want
   fallback; for strict Lightwell testing, don't).
2. In the consuming project's `settings.xml`, mirror everything to it:

   ```xml
   <mirrors>
     <mirror>
       <id>lab-artifactory</id>
       <mirrorOf>*</mirrorOf>
       <url>http://artifactory:8082/artifactory/maven-virtual</url>
     </mirror>
   </mirrors>
   ```

3. Build with `mvn -s settings.xml package`. Every dependency now flows through
   Artifactory → RHLN.

## Skill 5 — Test the Lightwell validated endpoints

```bash
# Artifactory alive
curl -s http://localhost:8082/artifactory/api/system/ping   # → OK

# Authenticated fetch through the proxy (populates the cache)
curl -su "$ART_USER:$ART_PASS" \
  "http://localhost:8082/artifactory/lightwell-remote/<group-path>/<artifact>/<version>/<artifact>-<version>.pom"

# Inspect what was cached from RHLN
curl -su "$ART_USER:$ART_PASS" \
  "http://localhost:8082/artifactory/api/storage/lightwell-remote-cache?list&deep=1"
```

Success criteria: artifacts appear in `lightwell-remote-cache`, originate from
`packages.redhat.com`, and are signed by Red Hat.

## Skill 6 — Run the lab locally with Podman

```bash
podman kube play podman/lightwell-lab.yaml        # start
podman kube play --down podman/lightwell-lab.yaml # stop/clean
```

Notes: Artifactory takes several minutes on first boot; data persists in a named
volume; the YAML is the same Kubernetes dialect used by `k8s/base`.

## Skill 7 — Deploy with Kustomize + build on-cluster

```bash
source .env
oc login --token="$OC_TOKEN" --server="$OC_SERVER"
oc new-project hello-chris-lightwell || oc project hello-chris-lightwell

# RHLN credentials secret (Skill 1)
oc create secret generic rhln-service-account \
  --from-literal=username="$RHLN_SA_USERNAME" \
  --from-literal=token="$RHLN_SA_TOKEN"

oc apply -k k8s/overlays/openshift

# Bootstrap the lab repos (OSS has no repo-creation REST API — this uses the
# YAML PATCH workaround, see doc/issues.md Issue #2) and mint the build token
cat scripts/bootstrap-artifactory.sh | oc exec -i deploy/<artifactory-deploy> -c artifactory -- bash -s
./scripts/mint-resolver-token.sh <artifactory-deploy>

oc start-build hello-chris-lightwell-artifactory --follow
oc start-build hello-chris-lightwell-maven --follow
```

## Skill 8 — Publish images to Quay (maintainers)

```bash
source .env
podman login -u "$QUAY_USERNAME" -p "$QUAY_TOKEN" quay.io
podman build -t quay.io/cnuland/hello-chris-lightwell-artifactory containers/artifactory
podman build -t quay.io/cnuland/hello-chris-lightwell-maven containers/quarkus-app
podman push quay.io/cnuland/hello-chris-lightwell-artifactory
podman push quay.io/cnuland/hello-chris-lightwell-maven
```
