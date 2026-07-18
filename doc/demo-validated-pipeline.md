# Demo: swapping an upstream dependency for its RHLN *validated* rebuild

Proof that the full lab pipeline works: the same Maven GAV
(`com.fasterxml.jackson.dataformat:jackson-dataformat-properties:2.21.2`)
served first from upstream Maven Central, then transparently replaced by Red
Hat's [validated tier](https://packages.redhat.com/lightwell/java/validated/)
rebuild — with the swap proven by checksum, cache provenance, and the running
application.

The validated tier rebuilds upstream versions **from source with no
modifications and no version suffix** — so which copy your build consumes is
decided entirely by repository resolution order. That is exactly the
[Issue #1](issues.md) surface, exercised deliberately.

## The demo app

`containers/quarkus-app` pins the Jackson set at 2.21.2 (`dependencyManagement`)
and exposes `GET /jackson`, which reports the loaded Jackson versions and
serializes a payload with both `jackson-dataformat-properties` and
`jackson-dataformat-xml` — runtime proof the resolved artifacts work.

## Step 1 — upstream baseline

`maven-virtual` = `[central-remote]` only. Build the app; every artifact
resolves from Maven Central through the proxy.

```
central-remote-cache/...jackson-dataformat-properties-2.21.2.jar
  size    56310
  sha256  815239b2ce8f46db306e37dc658dd1b7a13eb2400cc902aaa5ec0ab98f66abbf   <- upstream
```

## Step 2 — add the validated repo, fenced first

`scripts/configure-lightwell-remote.sh` creates the RHLN remotes and sets:

```
maven-virtual: [lightwell-validated-remote, lightwell-remote, central-remote]
```

**Gotcha (important):** Artifactory virtual repositories serve from any
member's *existing cache* before consulting remotes — a previously cached
upstream copy will shadow your newly added, higher-priority RHLN repo. Evict
the stale copies first:

```bash
curl -u admin:$PASS -X DELETE \
  "$ART/artifactory/central-remote-cache/com/fasterxml/jackson/dataformat/jackson-dataformat-properties/2.21.2"
```

## Step 3 — rebuild: the checksum flips

Same source, same GAV, new resolution order:

```
lightwell-validated-remote-cache/...jackson-dataformat-properties-2.21.2.jar
  size    56310    (byte-count-identical reproducible rebuild)
  sha256  0bd571028e82bb4142d512224f484ccb3f7ff3440db6183ef42900dcaf1da8e6   <- Red Hat validated
central-remote-cache: 404 for that GAV
```

## Step 4 — confirm in the running app

```
$ curl https://<app-route>/jackson
jackson-core version:       2.21.2
dataformat-properties ver:  2.21.2
dataformat-xml version:     2.21.2
--- java-properties output ---
lab=hello-chris-lightwell
...
```

## Pinning lessons hit during the demo (all Issue #1 flavors)

- **Upstream already ships newer versions (2.21.3–2.21.5).** An unpinned or
  range-versioned build would drift right past the validated 2.21.2. Pin in
  `dependencyManagement`.
- **`jackson-annotations` publishes no micro versions** (2.21, not 2.21.2) —
  and if you leave it unpinned, the imported Quarkus BOM silently *downgrades*
  it to its own 2.17.x, which crashes databind 2.21.2 at runtime
  (`ClassNotFoundException` on newer annotation classes). Pin it explicitly.
- **Virtual-repo caches shadow resolution order** (see Step 2). When you
  introduce RHLN repos to an Artifactory that has been serving upstream for a
  while, evict (or zap) the affected cache paths — or the remediation never
  actually reaches your builds, while everything looks green.
