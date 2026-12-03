# Restore-only release tooling

These tools support APEX — Staff Appraisal and Training Automation Platform,
and preserve its verified fictional Stakeholder UAT release process.
They are not a fresh-database installer, a production migration policy or approval
to deploy, change a database, enable services or call Gemini.

## Retained tools

| Category | Files | Purpose |
| --- | --- | --- |
| Release packaging | Build-RestoreOnlyRelease.ps1, ReleaseRules.psd1 | Archive tracked build inputs, apply reviewed staged safeguards, build and record a release manifest. |
| Resource protection | Protect-TemplateExamples.ps1 | Replace example email addresses in staged Excel templates and verify other workbook parts are unchanged. |
| Artifact inspection | Inspect-RestoreOnlyJar.ps1 | Check required resources, Angular asset hashes, migration exclusions, template contents and targeted privacy signatures. |
| Historical overlays | background-job-switches.patch, logout-revocation.patch, spa-routing.patch, appraisal-validator-diagnostics.patch, appraisal-contract.patch | Reproduce the accepted source changes over the historical base revision only. |
| Verification | AppraisalContractPreview.java, appraisal-prompt-preview.test.mjs | Verify native typed serialization and exact prompt bytes against a privately supplied approved capture and packaged runtime output. |
| Diagnostic verification | gemini-status-relay.mjs, gemini-status-relay.test.mjs | Verify one-request, exact-prompt and status-only diagnostics with loopback stubs. |

Temporary database, password, vault, service activation and scenario orchestration
helpers are deliberately not part of this versioned toolset. Existing copies and
their evidence remain local. The verification tools do not require those helpers
as code dependencies; they do require the private capture inputs described below.

## Packaging prerequisites

- PowerShell 7, Git, Node.js 22/npm, Java 21 and PostgreSQL 18 client tools.
- The Maven wrapper dependency cache; packaging currently uses Maven offline.
  npm may contact its registry for uncached dependencies.
- The separately authorised sealed fictional dataset files at
  `frontend/docs/stakeholder-uat/20261116-candidate/stakeholder-baseline.dump`
  and `stakeholder-dataset-v3.zip`. Neither file belongs in Git.
- Run commands from `frontend`. Use a new RunId for every build.

The recipe verifies the dataset hashes and reads the archive ledger offline. It
does not restore PostgreSQL, start APEX or make provider calls. Build outputs,
private staging trees and logs stay under the ignored `frontend/outputs/`.

## Historical release recipe

The following recipe records the accepted overlay-based process. Do not execute
it merely to create this Git baseline:

```powershell
./tools/deployment/restore-only/Build-RestoreOnlyRelease.ps1 `
  -Revision c34cbcfa1b2f0c2a001b0717189b9dc1d9921e3b `
  -RunId '<new-run-id>' -WithBackgroundJobSwitches `
  -WithLogoutRevocation -WithSpaRouting -WithAppraisalValidatorFix -WithAppraisalContract
```

The permanent Java fixes and regression tests are now in application commit
`46dd1337a5d3a8c042ea739f1e6819457322541c`. Do not apply these overlays to that
commit or a descendant containing the fixes.

**A separate packaging adjustment and clean committed-source verification are
still required.** The current regression gates depend on the overlay switches,
and the dataset location is fixed. Simply selecting the new revision and omitting
the switches is not an approved replacement recipe. Preserve the five overlays
until the adjusted build has passed; do not edit historical Flyway migrations.

For the restore-only artifact, V10, V21, V22 and V24 are excluded in staged copies.
Original SQL and workbooks remain unchanged. Keep Flyway and automatic Training
patches disabled and Hibernate at `ddl-auto=validate`. Applying reviewed Training
patches is a separate supported upgrade operation, not part of packaging.

Artifact inspection is a targeted static audit, not exhaustive PII detection,
dependency vulnerability scanning or proof of runtime behaviour. Packaging
manifest limitations describe the build stage, not later rehearsal outcomes.

## Local verification

The relay tests use loopback stubs, dummy keys and no Gemini requests:

```powershell
node --test ./tools/deployment/restore-only/gemini-status-relay.test.mjs
```

The prompt regression requires an explicitly selected, existing private native
preview directory from the approved January 2019 fictional scenario:

```powershell
$env:APEX_PROMPT_PREVIEW = '<absolute private native preview directory>'
node --test ./tools/deployment/restore-only/appraisal-prompt-preview.test.mjs
Remove-Item Env:APEX_PROMPT_PREVIEW
```

It requires the verified JAR's extracted classes and libraries, runtime-oracle
capture and prompt, plus the original privately approved prompt in the expected
sibling directory. The current check also expects Java 21 at
`C:/Program Files/Java/jdk-21/bin/java.exe` and the accepted scenario's prompt
hash. A clean checkout alone does not supply these private prerequisites.
Do not fabricate a replacement capture or commit these inputs.

The Java reader binds directly to the runtime Evidence type, preserving numeric
scale and date formatting. It requires byte-for-byte equality with the runtime
oracle before publishing a preview. Semantic evidence comparison is an additional
approval check, never a substitute for the exact-byte guard.

No verification command above enables AI. The relay CLI has a separate explicit
live-activation gate; do not activate it without a new approved test window,
reviewed evidence, quota checks and a one-request reservation. Keep credentials,
provider bodies, raw prompts, runtime journals, dumps and test outputs out of Git.

## Deployment boundary

Promote the same verified JAR only after destination compatibility and deployment
approval. Keep database, HTTPS, storage, mail, scheduling and AI settings external.
For future approved deployment, set external `APP_NAME=APEX` for the email sender
display name; align any explicit `server.name` override too. This is display text,
not a change to `spring.application.name`, addresses or service identifiers.
The local rehearsal does not establish TBM's server topology or production policy.
Future production deployment needs a separately approved migration strategy,
backup and recovery procedures, service configuration and real-data safeguards.
