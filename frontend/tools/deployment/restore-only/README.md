# Restore-only APEX release

This specialised process packages APEX — Staff Appraisal and Training Automation
Platform for the approved fictional Stakeholder UAT database restore. It is not a
fresh installer, a production migration policy or the ordinary developer build.
Use the root README/SETUP for development.

## Inputs And Prerequisites

Use PowerShell 7, Git, Java 21, Node.js 22/npm, a Chromium installation supported by
Karma (set CHROME_BIN if necessary), and PostgreSQL 18 client tools. The Maven
wrapper and npm dependency caches must be available: commands run offline. Obtain
approval separately before downloading any missing dependencies.

Select a reviewed full 40-character Git commit SHA. All application inputs are
archived from that revision; untracked and uncommitted application files are not
copied. Source must include the permanent deployment fixes and all required tests.
The normal release also requires the five permanent tools below to match that
revision. Compare tooling text with CRLF normalised to LF; the manifest records
those hashes and the committed source archive hash.

Supply both sealed fictional inputs through explicit paths:
- DatasetDumpPath: the approved PostgreSQL dump.
- DatasetArchivePath: the approved companion dataset ZIP.

ReleaseRules.psd1 pins both approved SHA-256 values. Input filenames/locations do
not substitute for hash verification. Inputs are read only and never included in
the release. PostgreSQL is used only to inspect the archive ledger offline; this
process never restores a database or starts APEX.

Run from frontend. Use a fresh RunId; an existing run is never overwritten.

## Prepare Without Building

For Step 10 validation, or to inspect the preparation before a separately approved
build:

```powershell
./tools/deployment/restore-only/Build-RestoreOnlyRelease.ps1 `
  -Revision '<approved-full-commit-sha>' -RunId 'prepare-unique-id' `
  -DatasetDumpPath 'D:/private/stakeholder-baseline.dump' `
  -DatasetArchivePath 'D:/private/stakeholder-dataset-v3.zip' `
  -PrepareOnly
```

PrepareOnly verifies inputs, tools, the V26-V56 ledger, source inventory, test-file
presence, staged configuration, the Maven resource profile and Excel sanitisation.
It does not run npm ci, regressions, frontend/backend builds, application startup or
provider calls. It creates private staging/logs and preparation.json, never a
release directory or JAR. Its state is PREPARED_ONLY_NO_TESTS_OR_ARTIFACT, not a
release pass.

PrepareOnly may review uncommitted tooling against committed application source;
toolingMatchesCommit=false and the mismatching names are recorded explicitly.
Normal release mode refuses this mismatch. Commit the reviewed Step 10 tooling
before selecting the Step 11 build revision.

## Step 11 Release Build

Only after separate clean-build approval, use the same command without
-PrepareOnly and with a new RunId selecting the committed packaging revision.
There are no overlay switches or test-skip switches.

The fixed sequence is:
1. Verify explicit sealed inputs, tool versions, source inventory and tool provenance.
2. Archive only the selected committed application inputs and permanent tools.
3. Stage key-free same-origin Angular settings and restore-only resource safeguards.
4. Sanitise the three Excel example-address templates, preserving all other workbook parts.
5. Run all 18 required backend suites and verify exact non-empty, failure-free reports.
6. Run all 18 reviewed frontend spec files and require a completed, positive, zero-failure/skip result.
7. Build Angular UAT assets, package the backend, inspect the artifact, then publish its JAR and manifest.

Backend job/patch-runner tests run separately from application/auth/AI tests.
The former check normal defaults using mocked contexts; forcibly disabling their
switches would invalidate those tests. Application integration tests use H2 and
explicitly disable scheduling, startup scans, patches, email and AI. Dummy process
settings replace inherited credentials and PostgreSQL opt-ins. Application tests
also pin the test profile, classpath configuration, H2 connection and loopback
mail properties; inherited Spring JSON/location overrides are cleared. Process
environment values are restored afterwards. No real environment files are loaded
into staging.

Backend gates cover scheduling/patch independence, refresh/logout and route
security, the appraisal contract, diagnostics, evidence/access and saved-insight
compatibility. The exact five job and thirteen application suite names are in
ReleaseRules.psd1.

Frontend gates cover the shared review-period picker, its fifteen page
integrations, sidebar and Training course picker. The exact 18 files are in
ReleaseRules.psd1. Missing files, native command failures, backend missing/empty/
failed/skipped suites, and frontend incomplete/failed/skipped runs stop publication.
No unexpected selected failure is downgraded to a warning.

## Five Pre-existing Frontend Failures

These unchanged generated TestBed specs lack HttpClient providers and failed on
both pre-branding source and the Step 9 wider test selection:
- src/app/pages/login-page/login/login.component.spec.ts
- src/app/pages/login-page/first-time-login/first-time-login.component.spec.ts
- src/app/pages/login-page/forgot-password/forgot-password.component.spec.ts
- src/app/pages/login-page/reset-password/reset-password.component.spec.ts
- src/app/components/mobile-header/mobile-header.component.spec.ts

They are outside the explicitly reviewed focused gate, not expected-failure
exceptions or modified/disabled tests. If included in a run, their failure remains
fatal. The manifest carries this limitation; this is not a full-suite pass.
Fixing their test setup requires a separate scoped change. Private Step 9 branding
fixtures are evidence, not source dependencies of this packaging process.

## Permanent Tools And Historical Material

Only these five files are release-tool inputs and manifest hashes:
- Build-RestoreOnlyRelease.ps1
- ReleaseRules.psd1
- Protect-TemplateExamples.ps1
- Inspect-RestoreOnlyJar.ps1
- README.md

Historical overlays remain unchanged until the clean committed-source build has
passed: background-job-switches.patch, logout-revocation.patch, spa-routing.patch,
appraisal-validator-diagnostics.patch and appraisal-contract.patch.
They are not read, applied or hashed by this recipe. Later local archiving/removal
needs approval; do not edit or delete them now.

The optional prompt preview and status-relay tools are not normal packaging
prerequisites. Private AI captures, approved prompt hashes, database source
registration, DPAPI vaults, account credentials and rehearsal helpers remain outside
the release. They belong to separately approved deployment/integration activities.
Never weaken the prompt guard or enable a live provider to make packaging pass.

## Release Integrity And Deployment Boundary

The staged restore-only Maven profile keeps the existing JAR filename and excludes
V10, V21, V22 and V24 without changing original migrations. Staged YAML enforces
Hibernate validate, Flyway off, Training patches off, an external/empty Gemini key,
loopback provider default and disabled credential-trace/mail-debug logging.
Ordinary developer profiles, Maven coordinates and source settings are unchanged.

The inspector requires appraisal-v2 classes, all four scheduler switches, logging
safeguards, required runtime assets/templates, exact Angular/resource hashes and
the existing privacy/signature checks. Inspection is a targeted static audit,
not exhaustive PII detection, a vulnerability scan or proof of runtime behaviour.
Excel sanitisation retains its original implementation and strict expected counts.

The final manifest records source revision/archive hash, explicit tool hashes,
tool versions, regression results and limitations, approved dataset hashes,
exclusions, sanitisation, inspection and JAR SHA-256. Private paths, credentials,
raw mail, AI payloads, uploads and database contents are not release inputs.
The JAR/manifest are assembled and checked in private-release/, then renamed to
release/ together. Only release/ is distributable; staging, source archive and
logs stay local.
The build makes no reproducible-binary claim until independent builds are compared.

Keep runtime settings external. Future deployment uses APP_NAME=APEX for the sender
display name, without renaming spring.application.name. TBM topology/SMTP/TLS,
backups, privacy approval and production migration policy need their own review.
The sealed dataset ends at Training P005; P006-P012 must be applied separately
through the approved upgrade procedure before current Training workflows.
A new build is a new candidate: do not overwrite the accepted rehearsal JAR,
transfer rehearsal-mutated data, or claim earlier runtime acceptance for a new hash.
