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

### Phase 1 — Artifactory container
- Containerfile on `registry.access.redhat.com/ubi9/ubi` (or ubi-minimal):
  download + install pinned Artifactory OSS tarball from JFrog releases.
- Non-root, arbitrary-UID safe (restricted SCC); `var/` externalized to a volume.
- **Accept:** `podman run` → UI on :8082, `api/system/ping` returns OK.

### Phase 2 — Podman orchestration (Part 1)
- `podman/lightwell-lab.yaml` in Kubernetes YAML dialect: Artifactory pod +
  named volume + published ports (8081/8082).
- **Accept:** `podman kube play` brings the stack up cleanly; `--down` cleans up.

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
