# AGENTS.md — best practices for building this project

Guidance for AI agents and human contributors working on this repo (or building a
similar "vendor package network + local proxy" lab). CLAUDE.md holds the repo rules;
this file explains *how to do the work well*.

## 1. Secret hygiene comes first

- Treat RHLN service-account credentials as radioactive: they unlock a private,
  commercial package network, and leaking them violates Red Hat's terms of use.
- The only places credentials may exist: `.env` (gitignored), runtime cluster
  `Secret` objects, and the operator's password manager. Never in: tracked YAML,
  Containerfiles, image layers, build args that persist in image history, logs,
  README examples, commit messages.
- Before every commit: `git status` + `git diff --cached` and grep the staged set
  for token-shaped strings. If a secret ever lands in history, rotate it — deleting
  the commit is not enough.
- Prefer `stringData`-free workflows: create secrets imperatively from `.env`
  (`oc create secret generic ... --from-literal`) or with Kustomize
  `secretGenerator` pointing at an untracked env file.

## 2. Container build practices

- **Multi-stage builds.** Build stage (Maven + JDK) is discarded; runtime stage is
  minimal (UBI 9 minimal + JRE, or `ubi9/openjdk-21-runtime`). Smaller surface,
  no build creds in the final image.
- **Non-root, arbitrary-UID safe.** OpenShift's restricted SCC assigns a random UID
  in the root group. Rules: `chgrp -R 0` + `chmod -R g=u` on writable dirs at build
  time; never assume a fixed UID; writable paths (Artifactory `var/`) mount as
  volumes; no `USER 0` in the final stage.
- **Pin versions.** Pin the Artifactory OSS tarball version and base image tags
  (avoid `latest`) so the lab is reproducible; document the bump procedure.
- **One process per container.** Artifactory and the Quarkus app are separate
  containers wired by the orchestrator — never a "kitchen sink" image.

## 3. Podman ↔ Kubernetes parity

- `podman kube play` consumes real Kubernetes Pod/Deployment/ConfigMap/Secret YAML.
  Write the manifest once in that dialect; the Kustomize base reuses the same
  resources. Divergence (ports, env, volumes) is the #1 source of "works locally,
  breaks on cluster" bugs in this pattern.
- Anything cluster-only (Route, BuildConfig, ImageStream, PVC storage class)
  belongs in the OpenShift overlay, not the base.
- Test order: `podman kube play` locally → `kustomize build k8s/overlays/...`
  (render must be clean) → apply to the lab cluster.

## 4. On-cluster builds (BuildConfig)

- Provide a Docker-strategy BuildConfig per image with the git repo as source and
  the ImageStream as output, so users without a local container engine or registry
  push access can still deploy.
- Keep Containerfiles buildable by both `podman build` and OpenShift's builder —
  no BuildKit-only syntax.
- If pushing build output to Quay, reference a push secret created from `.env`;
  never inline registry auth.

## 5. Proving the vendor chain (the actual point of the lab)

- The Quarkus app's Maven `settings.xml` must mirror **everything** through the lab
  Artifactory — a build that silently falls back to Maven Central proves nothing.
- Verify provenance, not just success: after a build, inspect
  `lightwell-remote-cache` in Artifactory to confirm artifacts came from
  `packages.redhat.com` and validate their signatures.
- Script the endpoint checks (`scripts/test-endpoints.sh`): system ping, remote
  repo reachability, an authenticated artifact fetch, and the app health endpoint.
  A lab that can't self-verify is a demo, not a test.

## 6. Public-repo documentation standards

- README stays concise: what it is, a diagram, two quickstarts, credential setup
  with the confidentiality caution, endpoint tests. Everything procedural goes to
  SKILLS.md; everything planning-related to PROJECT-OUTLINE.md.
- Every claim about RHLN behavior links to the Red Hat documentation rather than
  restating it as our own — the docs are the source of truth and will drift.
- Assume readers copy-paste: every command block must be runnable as-is with only
  `.env` filled in.
