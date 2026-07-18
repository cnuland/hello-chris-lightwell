# PROJECT-OUTLINE.md

Roadmap for the hello-chris-lightwell lab. Goal: a public, reproducible way to
test the [RHLN Artifactory integration](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/current/configure-configure_artifactory_to_use_rhln_repository)
end to end — locally with Podman and on-cluster with Kustomize — culminating in
verified pulls from the Lightwell validated endpoints.

## Target layout

```
hello-chris-lightwell/
├── README.md / CLAUDE.md / AGENTS.md / SKILLS.md / PROJECT-OUTLINE.md
├── .env (gitignored) / .env.example / .gitignore
├── research.md                      # background on Lightwell & the clearinghouse landscape
├── containers/
│   ├── artifactory/
│   │   └── Containerfile            # UBI 9 + Artifactory OSS tarball, non-root
│   └── quarkus-app/
│       ├── Containerfile            # multi-stage: Maven (via Artifactory) → JRE runtime
│       ├── settings.xml             # mirrorOf * → lab Artifactory
│       ├── pom.xml
│       └── src/...                  # Quarkus REST /hello
├── podman/
│   └── lightwell-lab.yaml           # podman kube play — Part 1
├── k8s/
│   ├── base/                        # Deployments, Services, PVC, ConfigMaps
│   └── overlays/
│       ├── openshift/               # + BuildConfigs, ImageStreams, Route
│       └── kubernetes/              # + Ingress, Quay images
└── scripts/
    ├── push-to-quay.sh
    └── test-endpoints.sh            # Skill 5 automated
```

## Phases

### Phase 0 — Scaffold (✅ done)
Docs (README/CLAUDE/AGENTS/SKILLS/outline), `.gitignore`, `.env` handling,
background research, standalone git repo.

### Phase 1 — Artifactory container (✅ done)
- Containerfile on `ubi9/ubi-minimal:9.6`, Artifactory OSS **7.146.28** pinned;
  non-root UID 1030 / group 0, arbitrary-UID safe; `var/` seeded by entrypoint.
- Image published: `quay.io/cnuland/hello-chris-lightwell-artifactory` (amd64
  only — JFrog ships no arm64 tarball).
- **Accepted:** verified on an OpenShift cluster (restricted SCC) —
  `api/system/ping` → OK. Local qemu emulation on Apple Silicon crashes
  Artifactory's Go binaries; x86_64 or Rosetta podman ≥ 5.2 required locally.
- Finding: Artifactory ≥ 7.10x refuses embedded Derby — PostgreSQL is
  mandatory, added as a second container (`quay.io/sclorg/postgresql-16-c9s`).

### Phase 2 — Podman orchestration (✅ done)
- `podman/lightwell-lab.yaml` in Kubernetes YAML dialect: one pod with
  PostgreSQL 16 + Artifactory over localhost, PVC-backed volumes, ports
  8081/8082 published.
- **Accepted:** `podman kube play` creates and tears down the stack cleanly;
  the identical two-container topology boots green on the cluster (x86_64).

### Phase 3 — Quarkus hello-world (✅ done)
- Minimal REST app (`GET /hello`), Quarkus 3.15.2 / Java 21; `settings.xml`
  mirrors ALL repos to the lab `maven-virtual` and authenticates with the
  `artifactory-resolver` token secret (OSS can't enable anonymous access —
  doc/issues.md Issue #2; token minted by `scripts/mint-resolver-token.sh`).
- Multi-stage Containerfile (`ubi9/openjdk-21` → `ubi9/openjdk-21-runtime`),
  maven-compiler-plugin pinned (Maven 3.8 super-POM defaults to 3.1).
- Built ON-CLUSTER via binary docker-strategy BuildConfig; output pushed
  straight to `quay.io/cnuland/hello-chris-lightwell-maven:latest`.
- Second pod added to the Podman YAML; Artifactory repos bootstrapped by
  `scripts/bootstrap-artifactory.sh` (YAML PATCH — repo REST API is Pro-only).
- **Accepted:** deployed app answers `/hello`; quarkus-rest 3.15.2
  jar+pom and 99 io.quarkus artifact groups verified in
  `central-remote-cache` — the full dependency graph flowed through the proxy.

### Phase 4 — Kustomize + BuildConfig (Part 2) (✅ done)
- Deployed and verified on an OpenShift lab cluster; base assumes working
  dynamic storage (PVCs for Artifactory data and PostgreSQL).
- `k8s/base` mirrors the Podman YAML; overlays add platform pieces.
- Docker-strategy BuildConfigs (git source = this repo) + ImageStreams so anyone
  can build on their own cluster; `rhln-service-account` secret consumed by the
  Artifactory config, never committed.
- BuildConfigs output to Quay `DockerImage` targets (the canonical published
  lab images) with the `quay-push` secret; switching output to an
  ImageStreamTag for cluster-internal images is documented in the manifest.
- **Accept:** `oc apply -k k8s/overlays/openshift` (namespace
  `hello-chris-lightwell`) deploys green; both `oc start-build`s succeed.

### Phase 5 — Publish to Quay (✅ done)
- Both images live and pulled anonymously by cluster deployments:
  `hello-chris-lightwell-artifactory:7.146.28` (local build + push) and
  `hello-chris-lightwell-maven:latest` (built on-cluster via BuildConfig,
  pushed by the `quay-push` secret).
- Push both images with the robot account from `.env`:
  `quay.io/cnuland/hello-chris-lightwell-artifactory`,
  `quay.io/cnuland/hello-chris-lightwell-maven`.
- **Accept:** anonymous `podman pull` of both images works.

### Phase 6 — Lightwell endpoint validation (✅ done — see doc/demo-validated-pipeline.md)
- Both RHLN tiers wired and verified (remediated `.rhlw-00001` rebuilds with
  PGP signatures; validated same-GAV rebuilds). Upstream→validated swap of
  jackson-dataformat-properties 2.21.2 proven by SHA-256 flip and confirmed
  in the running app. `scripts/test-endpoints.sh`: 7/7 green on persistent
  storage.
- Configure `lightwell-remote` per SKILLS.md Skill 2 with real RHLN credentials.
- Run `scripts/test-endpoints.sh`: ping, authenticated RHLN fetch, cache
  provenance check, app health.
- **Accept:** RHLN artifacts cached from `packages.redhat.com` with Red Hat
  signatures; Quarkus build consumed at least one Lightwell-remediated artifact.
- Must also demonstrate **transitive-dependency drift** (doc/issues.md Issue
  #1): show an unpinned transitive pulling the upstream version past a
  remediation, then the fix (dependencyManagement pin + enforcer + virtual-repo
  fencing) — proving the lab catches the false-confidence failure mode.

## Open questions

- Which Artifactory OSS version to pin (latest 7.x community tarball at build time).
- Exact RHLN tier endpoint available to our membership (`remediated` vs
  `validated` vs `certified`) — confirm from the membership portal at Phase 6.
- Whether Artifactory repo config should be automated (bootstrap YAML/REST calls
  on first start) vs documented manual UI steps — leaning automated via startup
  script + REST, with the manual path documented in SKILLS.md.
