# Architecture — the developer sandbox, both ways

The same Kubernetes-dialect YAML drives both deployments: `podman kube play`
consumes `podman/lightwell-lab.yaml` locally, and `k8s/base` mirrors those
definitions for Kustomize. What differs is only the platform plumbing
(host ports vs Services/Routes, named volumes vs PVCs, local builds vs
BuildConfigs).

## Local deployment (Podman)

```mermaid
flowchart TB
    subgraph host [Developer machine — podman kube play podman/lightwell-lab.yaml]
        subgraph pod1 [Pod: lightwell-artifactory]
            PG[(PostgreSQL 16\nquay.io/sclorg/postgresql-16-c9s)]
            ART[Artifactory OSS 7.146.28\nUBI 9 · non-root]
            ART -- "jdbc://localhost:5432" --> PG
        end
        subgraph pod2 [Pod: lightwell-app]
            APP[Quarkus hello-lightwell\n/hello · /jackson]
        end
        V1[/volume: artifactory-var/] --- ART
        V2[/volume: artifactory-pgdata/] --- PG
        B8082([host :8082 UI + API]) --- ART
        B8080([host :8080]) --- APP
    end

    DEV[podman build\ncontainers/quarkus-app] -- "Maven via settings.xml mirror\nhost.containers.internal:8082" --> ART
    ART -- "lightwell-validated-remote\nlightwell-remote (authenticated)" --> RHLN[packages.redhat.com/lightwell\nvalidated + remediated tiers]
    ART -- "central-remote (fallback)" --> MC[Maven Central]
```

- The app image is built *through* the local Artifactory; at runtime the app
  has no Artifactory dependency.
- x86_64 hosts run this natively; Apple Silicon needs Rosetta-capable
  podman ≥ 5.2 (the Artifactory tarball is amd64-only).

## OpenShift deployment (Kustomize, `k8s/overlays/openshift`)

```mermaid
flowchart TB
    subgraph ns [Namespace: hello-chris-lightwell]
        subgraph dep1 [Deployment: artifactory — strategy Recreate]
            PG[(PostgreSQL 16)]
            ART[Artifactory OSS]
            ART -- localhost:5432 --> PG
        end
        subgraph dep2 [Deployment: lightwell-app]
            APP[Quarkus app]
        end
        SVC1{{Service artifactory\n8082 / 8081}} --- ART
        SVC2{{Service lightwell-app\n8080}} --- APP
        RT1([Route artifactory\nedge TLS]) --- SVC1
        RT2([Route lightwell-app\nedge TLS]) --- SVC2
        PVC1[/PVC artifactory-var 10Gi/] --- ART
        PVC2[/PVC artifactory-pgdata 5Gi/] --- PG
        SEC1[[Secret artifactory-db]] -.-> PG
        SEC1 -.-> ART
        SEC2[[Secret rhln-service-account\ncreated from .env — never committed]] -.-> ART
        SEC3[[Secret artifactory-resolver\nminted access token]] -.-> BC2
        SEC4[[Secret quay-push]] -.-> BC1 & BC2
        BC1[BuildConfig\nhello-chris-lightwell-artifactory]
        BC2[BuildConfig\nhello-chris-lightwell-maven]
    end

    GH[github.com/cnuland/\nhello-chris-lightwell] -- git source --> BC1 & BC2
    BC2 -- "Maven via Service DNS\nhttp://artifactory:8082" --> SVC1
    BC1 & BC2 -- push --> QUAY[quay.io/cnuland/\n…-artifactory · …-maven]
    QUAY -- image pull --> dep1 & dep2
    ART -- "lightwell-validated-remote\nlightwell-remote (authenticated)" --> RHLN[packages.redhat.com/lightwell\nvalidated + remediated tiers]
    ART -- central-remote fallback --> MC[Maven Central]
    USER((Developer / browser)) --> RT1 & RT2
```

- **Resolution order** in `maven-virtual`: `lightwell-validated-remote` →
  `lightwell-remote` → `central-remote` (the fencing that makes provenance
  meaningful — see [issues.md](issues.md) Issue #1).
- BuildConfigs build from the public git repo on-cluster and push to Quay, so
  consumers need no local container engine; plain Kubernetes users deploy the
  Quay images via `k8s/overlays/kubernetes` (Ingress instead of Routes).
- Setup automation: `scripts/bootstrap-artifactory.sh` (repos),
  `scripts/mint-resolver-token.sh` (build token),
  `scripts/configure-lightwell-remote.sh` (RHLN tiers + fencing),
  `scripts/test-endpoints.sh` (verification).
