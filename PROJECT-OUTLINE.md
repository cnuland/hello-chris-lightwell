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
- **Accepted:** verified on the ironman cluster (restricted SCC) —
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

### Phase 3 — Quarkus hello-world
- Minimal REST app (`GET /hello`); `settings.xml` mirrors all repos to the lab
  Artifactory `maven-virtual` (lightwell-remote first).
- Multi-stage Containerfile; runtime on `ubi9/openjdk-21-runtime`.
- Added to the Podman YAML as a second pod/container.
- **Accept:** build succeeds with Central unreachable except via Artifactory;
  `curl :8080/hello` works; deps visible in `lightwell-remote-cache`.

### Phase 4 — Kustomize + BuildConfig (Part 2)
- `k8s/base` mirrors the Podman YAML; overlays add platform pieces.
- Docker-strategy BuildConfigs (git source = this repo) + ImageStreams so anyone
  can build on their own cluster; `rhln-service-account` secret consumed by the
  Artifactory config, never committed.
- **Accept:** `oc apply -k k8s/overlays/openshift` on the ironman lab cluster
  (namespace `hello-chris-lightwell`) deploys green; both `oc start-build`s
  succeed.

### Phase 5 — Publish to Quay
- Push both images with the robot account from `.env`:
  `quay.io/cnuland/hello-chris-lightwell-artifactory`,
  `quay.io/cnuland/hello-chris-lightwell-maven`.
- **Accept:** anonymous `podman pull` of both images works.

### Phase 6 — Lightwell endpoint validation (the payoff)
- Configure `lightwell-remote` per SKILLS.md Skill 2 with real RHLN credentials.
- Run `scripts/test-endpoints.sh`: ping, authenticated RHLN fetch, cache
  provenance check, app health.
- **Accept:** RHLN artifacts cached from `packages.redhat.com` with Red Hat
  signatures; Quarkus build consumed at least one Lightwell-remediated artifact.

## Open questions

- Which Artifactory OSS version to pin (latest 7.x community tarball at build time).
- Exact RHLN tier endpoint available to our membership (`remediated` vs
  `validated` vs `certified`) — confirm from the membership portal at Phase 6.
- Whether Artifactory repo config should be automated (bootstrap YAML/REST calls
  on first start) vs documented manual UI steps — leaning automated via startup
  script + REST, with the manual path documented in SKILLS.md.
