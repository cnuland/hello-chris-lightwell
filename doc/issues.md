# Known Issues & Gotchas

## Issue #1 — Transitive dependency drift silently defeats RHLN remediations

**Status:** open — the lab's Phase 6 validation must test for this explicitly.

### The problem

Consuming a Red Hat Lightwell Network (RHLN) remediated dependency is **not**
sufficient to guarantee the remediated bits actually ship in your application.
Two mechanisms conspire against you:

**1. Maven version mediation ("nearest wins").**
Maven resolves the full transitive graph and, when the same artifact appears
at multiple versions across different paths, picks a single one — decided by
proximity to the root, then declaration order ([how Maven mediates
versions](https://www.redhat.com/en/blog/manage-java-dependencies-maven)). If
you declare the RHLN-remediated `libfoo 2.3.1`, but some other dependency
transitively drags in upstream `libfoo 2.4.0`, mediation can select `2.4.0` —
a *higher* version that upstream may not have patched (or that RHLN has not
certified). Your build succeeds, the remediated artifact is quietly discarded,
and your SCA scanner **still flags the vulnerability** you thought you fixed.

**2. Artifactory virtual-repo aggregation.**
The lab (like the [RHLN Artifactory
guide](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/current/configure-configure_artifactory_to_use_rhln_repository))
front-ends everything with a virtual repository that aggregates
`lightwell-remote` *and* a Maven Central fallback. Whatever Maven asks for,
the virtual repo will happily serve from **either** upstream: ask for the
vulnerable upstream version and Central provides it, remediation
notwithstanding. Worse, if the same GAV exists in both (RHLN rebuilds an
existing version in place), *repository resolution order* decides whether you
get the remediated or the upstream bits.

The combined effect: **remediation applied at the repository layer can be
undone at the dependency-resolution layer.** You remediate, the scanner red-flags
you anyway, and the "fix" looks like it didn't work.

### How to see it happening

```bash
# What did Maven actually choose, and via which path?
mvn -s settings.xml dependency:tree -Dverbose | grep -i libfoo

# What did Artifactory actually serve it from?  (remediated vs central cache)
curl -su admin:<pass> \
  "http://localhost:8082/artifactory/api/storage/lightwell-remote-cache?list&deep=1"
curl -su admin:<pass> \
  "http://localhost:8082/artifactory/api/storage/central-remote-cache?list&deep=1"
```

If the artifact you remediated shows up in `central-remote-cache`, drift
happened.

### Mitigations (apply in this order)

1. **Pin with `dependencyManagement` / import the vendor BOM.** Versions
   declared in `dependencyManagement` override transitive mediation for the
   whole tree — this is the Red Hat-recommended mechanism (parent POM or
   BOM import with `<scope>import</scope>`). Pin every RHLN-remediated GAV
   there, not in the plain `<dependencies>` block.
2. **Break the build on drift with maven-enforcer.** `dependencyConvergence`
   (fail when two versions of one artifact are in the graph) and/or
   `bannedDependencies` (ban the known-vulnerable versions outright) turn
   silent drift into a build error.
3. **Order and fence the virtual repo.** Put `lightwell-remote` *before* the
   Central fallback in the virtual repository's resolution order, and add an
   **exclude pattern** on the Central remote for the group/artifact paths RHLN
   remediates — so the vulnerable upstream copy cannot be served at all.
   **And evict stale caches:** virtual repos serve from any member's existing
   cache before consulting remotes, so upstream copies cached *before* you
   added the RHLN repos will keep shadowing them regardless of order —
   `DELETE` the affected `central-remote-cache` paths after fencing
   (demonstrated in [demo-validated-pipeline.md](demo-validated-pipeline.md)).
4. **Verify provenance, not just build success.** Check Red Hat's signature on
   what landed in the final artifact (the lab's `scripts/test-endpoints.sh`
   automates the cache-side check), and confirm the SCA finding clears against
   the deployed app — not against the POM.

### Why this matters for the lab

The Quarkus app build is our canary: it must not only *resolve through*
Artifactory, but Phase 6 must demonstrate the failure (unpinned transitive
pulling upstream past a remediation) and then the fix (pin + enforcer + repo
fencing) with the scanner result flipping from red to green. A lab that only
proves the happy path would teach people the exact false confidence this
issue describes.

### References

- [Red Hat blog — Managing Java dependencies with Maven](https://www.redhat.com/en/blog/manage-java-dependencies-maven)
- [RHLN — Configure Artifactory (Java)](https://docs.redhat.com/en/documentation/red_hat_lightwell_network/current/configure-configure_artifactory_to_use_rhln_repository)
- [Maven — Dependency mediation](https://maven.apache.org/guides/introduction/introduction-to-dependency-mechanism.html)
- [Maven Enforcer Plugin — dependencyConvergence](https://maven.apache.org/enforcer/enforcer-rules/dependencyConvergence.html)

---

## Issue #2 — Artifactory OSS API gaps the lab has to work around

Discovered while automating the lab (kept here so nobody re-discovers them):

- **Repository creation via `PUT /api/repositories/<key>` is Pro-only.** The
  OSS-supported path is a YAML merge-patch to
  `PATCH /api/system/configuration` — see `scripts/bootstrap-artifactory.sh`.
- **The old XML config-descriptor import rejects repository definitions** in
  7.14x ("old repositories configuration" error): use the YAML patch instead.
- **Anonymous access cannot be enabled via API on OSS** (the `security:
  anonAccessEnabled` patch reports success but does not take effect), and the
  users/permissions REST APIs are Pro-only. The lab therefore resolves with an
  **access token** (`POST /artifactory/api/security/token`, which *does* work
  on OSS) injected through a Secret/BuildConfig — never committed.

## Issue #3 — No arm64 distribution of Artifactory OSS

JFrog ships the OSS tarball for x86_64 only, and its Go helper binaries crash
under qemu user emulation (observed: `jfconfig` SIGSEGV → unrendered
`server.xml` → Tomcat boot failure). Run the lab on an x86_64 host, a cluster,
or Apple Silicon with Rosetta-enabled podman ≥ 5.2.

## Issue #4 — Artifactory ≥ 7.10x requires PostgreSQL

Embedded Derby is refused at startup (`DbTypeNotAllowedException`). The lab
runs a PostgreSQL 16 container beside Artifactory in both orchestrations.
