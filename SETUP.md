# APEX development setup

Use this guide with the [root README](README.md#local-development). The commands below are for Windows PowerShell and a disposable local DEV environment.

## 1. Prepare the database and environment

In `psql` or pgAdmin, connect to your **local PostgreSQL instance** as a user allowed to create roles and databases. Create a dedicated login (not a superuser) and make it the owner of the new database. In `psql`:

```sql
CREATE ROLE apex_dev_owner LOGIN;
\password apex_dev_owner
CREATE DATABASE apex_dev OWNER apex_dev_owner;
```

`\password` prompts for the password without putting it in the command text. If using pgAdmin, set the password through its role dialog instead. If these names already exist, confirm they belong to your disposable DEV instance before reusing them, or choose new names. Do not drop or reuse a shared database.

From `backend/`:

```powershell
if (!(Test-Path .env)) { Copy-Item .env.example .env }
if (!(Test-Path uploads)) { New-Item -ItemType Directory uploads }
```

Set `DB_URL`, `DB_USER`, `DB_PASS` and a fresh, strong `JWT_SECRET` in `.env`. Keep the defaults for the backend port (8081), frontend origin (`http://localhost:4200`), upload folder (`./uploads`, relative to `backend/`) and `TEMPLATE_DIR` unless your local setup differs. If you change the backend port, also update the local Angular API and auth URLs. Do not add provider keys or external mail credentials for normal development.

DEV uses Hibernate to initialise its schema with Flyway off. Startup does not create user accounts. To sign in, use a team-approved fictional DEV fixture or seed procedure. Check its intended schema and import order with the team first; do not replay historical migrations, import the sealed Stakeholder UAT dataset as a general DEV seed, or run a legacy seed against existing data.

## 2. Start the backend

From `backend/`, run this whole block. It keeps the existing profiles unchanged and applies the safety settings only to this process.

```powershell
$safeDev = @(
  '--server.address=127.0.0.1'
  '--spring.flyway.enabled=false'
  '--training.schema-patches.enabled=false'
  '--training.generation.resume-on-startup=false'
  '--apex.scheduling.enabled=false'
  '--annual-kpi.review-period-scheduler.enabled=false'
  '--annual-kpi.notification-scheduler.enabled=false'
  '--training.workflow-scheduler.enabled=false'
  '--training.daily-jobs.enabled=false'
  '--evaluation.cycle-scheduler.enabled=false'
  '--training.notifications.email-enabled=false'
  '--spring.mail.host=127.0.0.1'
  '--spring.mail.port=9'
  '--spring.mail.properties[mail.smtp.auth]=false'
  '--spring.mail.properties[mail.smtp.starttls.enable]=false'
  '--spring.mail.properties[mail.smtp.starttls.required]=false'
  '--spring.mail.properties[mail.debug]=false'
  '--appraisal.insight.employee.enabled=false'
  '--appraisal.insight.synthetic-enabled=false'
  '--gemini.coordination.enabled=false'
  '--gemini.base-url=http://127.0.0.1:9'
  '--logging.level.me.paulschwarz.springdotenv=OFF'
  '--logging.level.com.tbm.careerpathlearning.aspect.LoggingAspect=OFF'
) -join ' '
.\mvnw.cmd spring-boot:run '-Dspring-boot.run.profiles=dev' "-Dspring-boot.run.arguments=$safeDev"
```

The API stays on loopback. The master scheduler switch alone does not block startup callbacks, so the command also turns off the individual jobs and generation resume. Training schema patches stay off. The logger overrides keep request arguments and dotenv details out of normal local output.

- **Email:** Port 9 is a refused loopback destination, not an inbox. If you need authorised OTP or notification testing, use a non-relaying loopback capture and override the host/port in this launch block. The Training email redirect does not control direct OTP or appraisal email. External SMTP requires separate approval and verified certificate-chain and hostname validation.
- **AI:** Leave the key blank. The loopback provider URL and the disabled feature switches are intentional; an empty key alone is not the containment control.

When the backend is ready, follow the [frontend startup steps](README.md#local-development). Keep both terminals open while developing. If startup fails, check that PostgreSQL is running locally, the database owner and password match `.env`, and ports 8081 and 4200 are available.

## Build and deployment

For a local Angular UAT bundle, copy `src/environments/environment.uat.example.ts` to `src/environments/environment.uat.ts` inside `frontend/` if the destination does not exist. Then run `npm run build -- --configuration=uat`. This uses same-origin `/api` and `/auth`; it is not a DEV server configuration or a complete deployment release.

For packaged UAT, use the approved restore-only packaging guide (`frontend/tools/deployment/restore-only/README.md`) and the preliminary TBM runbook in the same directory (`TBM-STAKEHOLDER-UAT-DRAFT.md`). These working-copy documents may not yet be in Git; obtain the reviewed copies from the project team if they are absent from your clone. `DeploymentGuide.md` describes the previous server procedure and should not be used to deploy the current candidate.

Internal UAT and TBM have separate environments. The restore-only release uses Hibernate validation, Flyway off, and Training patches off except for the reviewed upgrade step. Do not copy DEV settings, keys, certificates or data into either environment.

## Application Display Name

The formal name is **APEX — Staff Appraisal and Training Automation Platform**.
The browser tab and navigation retain **Staff Appraisal and Training Automation
Platform**. The login introduction uses that wording too; its footer and mobile
label retain **TBM internal platform** and **TBM Staff Platform**.
Set external `APP_NAME=APEX` for the email sender display name during a future
approved deployment. If `server.name` is
explicitly overridden, align that display value too. The email message bundle
uses APEX independently of the environment setting.

Do not change existing DEV, Internal UAT or rehearsal settings just to apply
branding. Keep `spring.application.name`, database names, API routes, Maven
coordinates, Angular project identifiers and JAR filenames unchanged.
