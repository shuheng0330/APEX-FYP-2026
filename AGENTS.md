# APEX Agent Guide

APEX combines Staff Appraisal and Performance Analytics with Training Automation.
Use this guide for repository work; use [README.md](README.md) and
[SETUP.md](SETUP.md) for onboarding and guarded local startup.

## Architecture

- Angular 19 standalone components in `frontend/src/app`: feature `pages`,
  shared `components`, HTTP `services`, `models`, guards and interceptors.
  `app.routes.ts` defines navigation. Use existing ng-zorro/CDK, chart and i18n patterns.
- Spring Boot 3.5 in `backend/src/main/java/com/tbm/careerpathlearning`:
  controllers, services, repositories, JPA models, DTOs, MapStruct mappers,
  configuration, schedulers and appraisal-insight services.
- PostgreSQL stores application data; uploaded evidence/SOPs use persistent file
  storage. A packaged backend serves Angular assets and REST APIs.
- Frontend guards control navigation, not API security. Preserve server-side
  permission, active-account and employee/department scope checks.
- Authentication uses JWT access tokens and server-side refresh records. Logout
  revokes the current refresh token; do not weaken rotation or cookie safeguards.

## Setup And Commands

Use Java 21, Node.js 22/npm and PostgreSQL 18 for the verified workflow; Maven is
available through the backend wrapper. These tool versions do not rename Maven
coordinates or change the existing compiler configuration.

- Frontend, from `frontend`: `npm ci`, `npm start`, `npm test`.
  Focus tests with `npm test -- --include="**/name.spec.ts"`.
- Backend, from `backend`: `.\mvnw.cmd test`; keep optional PostgreSQL
  integration-test opt-ins unset unless a disposable test database is approved.
- For startup, use the complete guarded DEV command in SETUP.md, not an
  unguarded profile-only command. DEV normally uses ports 4200/8081.
- Copy the sanitised backend and Angular templates only when local destination
  files do not exist. Never overwrite a teammate's populated configuration.
- An empty database has no login accounts. Obtain approved fictional DEV fixtures;
  do not use the sealed Stakeholder UAT dataset as a general development seed.
- Do not build, start, deploy, migrate or call external services without task approval.

## Development Safeguards

- Preserve unrelated work and Training-owner functionality. Keep edits scoped;
  no legacy-feature removal, technical renaming or broad cleanup without approval.
- Follow existing DTO/mapper boundaries. Use Angular `@if`, `@for`, `@switch`,
  translation keys and RxJS composition rather than nested subscriptions.
- Add focused regression tests with fixes. Preserve permission/scope checks,
  immutable history, versioning, audit records and prior saved insight compatibility.
- Keep AI, external email, startup scans and unrelated jobs disabled by default
  during isolated work. The master scheduling switch does not suppress every
  startup callback; follow the individual switches in SETUP.md.
- Never log passwords, OTPs, tokens, keys, raw provider payloads or private evidence.
  Use fixed reason/category diagnostics. Require approved fictional evidence and
  explicit quota/test-window approval before any live Gemini request.
- Keep actual environments, DPAPI vaults, dumps, uploads, private guides and
  rehearsal outputs out of Git. Use explicit staging allowlists and inspect diffs.
- Do not reset shared databases, reset usage ledgers, rewrite history, or undo
  teammate changes. Preserve approved JARs, sealed fixtures and recovery evidence.

## Database And Release Boundaries

Historical Flyway SQL and Training patches live under `backend/src/main/resources/db`.
Do not edit applied migrations or replay historical reset/seed SQL. New schema
changes require a separately reviewed forward migration or supported Training patch.
Disposable DEV schema initialisation is distinct from restore-only UAT deployment.

See [restore-only tooling](frontend/tools/deployment/restore-only/README.md).
For that release, keep Flyway/automatic Training patches off and Hibernate at
`ddl-auto=validate`; never use `update` to bypass validation. The historical
overlay recipe still needs a separately approved committed-source adjustment.
Do not reapply overlays to source commits already containing those changes.
Keep technical package names, API routes, artifact IDs and migration history stable.

## Workflow Terms

- Return for Revision: a reviewer sends a submission back with a reason.
- Resubmission: submitting a returned record after a meaningful content change.
- Content Change: an editable business-content change; whitespace, formatting,
  ordering, generated IDs and automatic metadata alone do not count.
- Individual KPI Assistance: the immediate Superior prepares a subordinate's plan
  with case-specific HR authorisation; confirmation needs no further KPI approval.
- Assistance Authorisation: permission for one Superior, employee and Review Period;
  consumed when that plan is confirmed.
- Assistance Rejection: a reasoned HR rejection remains recorded; a new request is
  allowed only while the original eligibility rules still hold.

CLAUDE.md and CONTEXT.md remain tracked pending teammate agreement. CLAUDE.md
duplicates the old guide; these workflow terms preserve CONTEXT.md's useful content.
Use the current README/SETUP for operational instructions, not historical rollout notes.
