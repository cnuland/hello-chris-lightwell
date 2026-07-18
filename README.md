# hello-chris-lightwell

A hands-on lab for testing **[Red Hat Lightwell Network (RHLN)](https://www.redhat.com/en/lightwell)** — Red Hat and IBM's catalog of remediated, digitally signed open source dependencies — using a self-hosted **JFrog Artifactory OSS** instance as the enterprise-side proxy, exactly as described in the [official RHLN Artifactory configuration guide](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/current/configure-configure_artifactory_to_use_rhln_repository).

You get the same stack two ways, from the same Kubernetes-style YAML:

1. **Local** — orchestrated with `podman kube play` (no cluster needed)
2. **Cluster** — deployed to Kubernetes/OpenShift with **Kustomize**, including a `BuildConfig` so the images build on-cluster

> [!NOTE]
> **Project status:** design/scaffold phase. The manifests and Containerfiles described below are being built — see [PROJECT-OUTLINE.md](PROJECT-OUTLINE.md) for the roadmap.

## Architecture

```mermaid
flowchart LR
    subgraph lab [This lab — Podman or Kubernetes]
        APP["Quarkus hello-world\n(hello-chris-lightwell-maven)"] -->|"Maven resolves via\nsettings.xml mirror"| ART["Artifactory OSS\n(hello-chris-lightwell-artifactory)"]
    end
    ART -->|"lightwell-remote\n(authenticated remote repo)"| RHLN["packages.redhat.com/lightwell\nvalidated + remediated endpoints"]
```

- **`hello-chris-lightwell-artifactory`** — Artifactory OSS installed on a freely available Red Hat family base image (UBI 9 — no subscription required). Hosts the `lightwell-remote` remote repository that proxies and caches RHLN packages.
- **PostgreSQL 16** (`quay.io/sclorg/postgresql-16-c9s`, CentOS Stream 9) — required backing database; Artifactory ≥ 7.10x no longer allows its embedded Derby DB.
- **`hello-chris-lightwell-maven`** — a minimal Quarkus "hello world" app whose Maven build resolves every dependency **through** the Artifactory instance, proving the RHLN chain works end to end.

Prebuilt images:

```bash
podman pull quay.io/cnuland/hello-chris-lightwell-artifactory
podman pull quay.io/cnuland/hello-chris-lightwell-maven
```

## Prerequisites

- Podman 4+ (local path) or a Kubernetes/OpenShift cluster with `kubectl`/`oc` (cluster path)
- An **x86_64** host for the local path — JFrog ships the Artifactory OSS tarball for x86_64 only. On Apple Silicon, use podman ≥ 5.2 with Rosetta, or use the cluster path.
- An active **Red Hat Lightwell Network membership** and an RHLN **service account** (see below)
- ~4 GB RAM free for Artifactory

## Configuring RHLN access

> [!CAUTION]
> **RHLN service-account credentials, certificates, and keys are highly confidential.** They grant access to the private Lightwell Maven repositories, and leaking them **violates the Red Hat Lightwell Network terms of use**. Never commit them to git, bake them into images, or paste them into issues/PRs. In this repo they live only in `.env` (gitignored) and in cluster `Secret` objects.

1. In the Red Hat Hybrid Cloud Console, create a **service account** for Lightwell Network access. Note the username (format `XXXXXXX|service-account-name`) and the generated token.
2. Copy `.env.example` to `.env` and fill in `RHLN_SA_USERNAME` and `RHLN_SA_TOKEN`.
3. **Kubernetes/OpenShift** — create the secret Artifactory uses to pull from RHLN:

   ```bash
   source .env
   oc create secret generic rhln-service-account \
     --namespace hello-chris-lightwell \
     --from-literal=username="$RHLN_SA_USERNAME" \
     --from-literal=token="$RHLN_SA_TOKEN"
   ```

4. In Artifactory, the `lightwell-remote` remote Maven repository is configured with:
   - **URL:** `https://packages.redhat.com/lightwell/java/remediated/` (or your membership tier's endpoint)
   - **User Name:** the service-account username, **Password / Access Token:** the token
   - **List Remote Artifacts** enabled; **Enable Token Authentication** cleared

   Full procedure: [SKILLS.md](SKILLS.md) and the [Red Hat docs](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/current/configure-configure_artifactory_to_use_rhln_repository).

## Part 1 — Run locally with Podman

```bash
podman kube play podman/lightwell-lab.yaml
# Artifactory UI: http://localhost:8082  (first start takes a few minutes)
# Quarkus app:    http://localhost:8080/hello
```

The Podman definition uses the same Kubernetes YAML dialect as the cluster deployment, so what you test locally is what you ship.

## Part 2 — Deploy to Kubernetes/OpenShift with Kustomize

```bash
oc new-project hello-chris-lightwell
oc apply -k k8s/overlays/openshift     # plain Kubernetes: k8s/overlays/kubernetes
# no working dynamic storage? use the ephemeral variant:
#   oc apply -k k8s/overlays/openshift-ephemeral

# bootstrap the Artifactory repos + build token, then wire up RHLN:
cat scripts/bootstrap-artifactory.sh | oc exec -i deploy/artifactory -c artifactory -- bash -s
./scripts/mint-resolver-token.sh artifactory
./scripts/configure-lightwell-remote.sh artifactory   # reads the rhln-service-account Secret
```

The OpenShift overlay includes **BuildConfigs** and ImageStreams so both containers build directly on your cluster from this repo — no local build or registry push required:

```bash
oc start-build hello-chris-lightwell-artifactory --follow
oc start-build hello-chris-lightwell-maven --follow
```

## Testing the Lightwell validated endpoints

Once Artifactory is up and the RHLN credentials are in place:

```bash
# 1. Artifactory itself is healthy
curl -s http://localhost:8082/artifactory/api/system/ping        # "OK"

# 2. The lightwell-remote repo proxies RHLN (fetch a known remediated artifact)
curl -su admin:<password> \
  "http://localhost:8082/artifactory/lightwell-remote/<group>/<artifact>/<version>/"

# 3. End-to-end: the Quarkus app built with dependencies resolved through
#    lightwell-remote — check the cache to see what came from RHLN
curl -s http://localhost:8080/hello
```

In the Artifactory UI, browse **Artifacts → lightwell-remote-cache** to verify packages were served from `packages.redhat.com` and carry Red Hat's signatures.

> [!WARNING]
> **A green build is not proof the remediation shipped.** Maven's transitive
> version mediation can silently replace an RHLN-remediated dependency with a
> higher, unremediated upstream version served through the same virtual repo —
> so your scanner keeps flagging the CVE you "fixed". Read
> [doc/issues.md](doc/issues.md) (Issue #1) for the failure mechanics and the
> required mitigations: `dependencyManagement` pinning / BOM import,
> maven-enforcer convergence rules, and virtual-repo ordering + exclude
> patterns on the Central fallback.

## Repository layout

| Path | Purpose |
|---|---|
| `containers/artifactory/` | Containerfile installing [Artifactory OSS](https://jfrog.com/community/download-artifactory-oss/) on UBI 9 |
| `containers/quarkus-app/` | Quarkus hello-world source + Containerfile (Maven via Artifactory) |
| `podman/` | `podman kube play` YAML (Part 1) |
| `k8s/` | Kustomize base + overlays, incl. BuildConfigs (Part 2) |
| `scripts/` | Helper scripts (Artifactory bootstrap, push to Quay, endpoint tests) |
| `doc/issues.md` | Known issues — **read Issue #1 on transitive-dependency drift** |
| `SKILLS.md` | Step-by-step RHLN + Artifactory procedures |
| `PROJECT-OUTLINE.md` | Build phases and acceptance criteria |

## References

- [Red Hat Lightwell Network documentation](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/)
- [Configure Artifactory for RHLN (Java)](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/current/configure-configure_artifactory_to_use_rhln_repository)
- [Configure Artifactory for RHLN (Python)](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/current/configure-configure_artifactory_to_use_rhln_repository_python)
- [Artifactory OSS downloads](https://jfrog.com/community/download-artifactory-oss/)
- [What is Project Lightwell?](https://www.redhat.com/en/lightwell)

## License

Apache-2.0. Not affiliated with or endorsed by Red Hat, IBM, or JFrog — this is a community testing lab.
