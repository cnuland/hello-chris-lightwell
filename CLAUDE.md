# CLAUDE.md — hello-chris-lightwell

Lab for testing Red Hat Lightwell Network (RHLN) via a self-hosted Artifactory OSS
proxy, runnable locally (`podman kube play`) and on Kubernetes/OpenShift (Kustomize +
BuildConfig). Public-facing repo — write docs and code accordingly.

## Non-negotiable rules

- **Secrets:** `.env` is gitignored and must stay that way. NEVER commit, print, or
  template RHLN service-account credentials, the Quay robot token, or cluster tokens
  into any tracked file (manifests, docs, scripts, examples). Cluster secrets are
  created imperatively (`oc create secret ...` from `.env`) or via untracked
  `secretGenerator` env files — never checked-in Secret YAML with real values.
- **Base images:** only freely pullable Red Hat family images (UBI 9
  `registry.access.redhat.com/ubi9/*`, Fedora, CentOS Stream). Nothing requiring a
  Red Hat subscription or login.
- **Parity:** the Podman orchestration (`podman/`) uses Kubernetes YAML dialect
  (`podman kube play`) and must stay structurally in sync with `k8s/base/`. A change
  to one side gets mirrored to the other.
- Don't push images to Quay or apply anything to a cluster unless explicitly asked.

## Environments

- **Local:** Podman on macOS (podman machine).
- **Lab cluster:** OpenShift, credentials in `.env` (`OC_SERVER`, `OC_TOKEN`).
  Target namespace: `hello-chris-lightwell` (create if missing). Used to test the
  Kustomize overlay and on-cluster BuildConfig builds.
- **Registry:** `quay.io/cnuland/hello-chris-lightwell-artifactory` and
  `quay.io/cnuland/hello-chris-lightwell-maven`; robot creds in `.env`
  (`QUAY_USERNAME`/`QUAY_TOKEN`), login via
  `podman login -u "$QUAY_USERNAME" -p "$QUAY_TOKEN" quay.io`.

## Layout & conventions

- `containers/artifactory/` — Containerfile installing Artifactory OSS (JFrog
  community tarball) on UBI 9. Must run as non-root and tolerate OpenShift's
  restricted SCC (arbitrary UID: group-writable dirs, no chown at runtime).
- `containers/quarkus-app/` — minimal Quarkus REST hello-world; multi-stage build
  whose Maven stage resolves ONLY through the lab Artifactory (`settings.xml`
  mirror), proving the RHLN chain.
- `podman/lightwell-lab.yaml` — Part 1 orchestration.
- `k8s/base` + `k8s/overlays/{openshift,kubernetes}` — Part 2. OpenShift overlay
  carries BuildConfigs, ImageStreams, Route; kubernetes overlay uses Ingress and
  plain images from Quay.
- `SKILLS.md` holds the RHLN/Artifactory procedures (mirrors Red Hat docs);
  `PROJECT-OUTLINE.md` holds phases and acceptance criteria — update it as phases
  complete.

## Key RHLN facts (from Red Hat docs)

- Remote repo key: `lightwell-remote`; endpoint e.g.
  `https://packages.redhat.com/lightwell/java/remediated/` (Python:
  `.../lightwell/python/validated/`).
- Auth: service-account username format `XXXXXXX|service-account-name` + token.
  "List Remote Artifacts" checked, "Enable Token Authentication" cleared.
- Docs: https://docs.redhat.com/en/documentation/red_hat_lightwell_network/
