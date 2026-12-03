# APEX — Staff Appraisal and Training Automation Platform

APEX helps organisations manage staff performance and automate training in one application.

- **Staff Appraisal and Performance Analytics:** Set KPI plans, complete KPI and attitude assessments, review appraisals, and track performance through dashboards and Excel reports.
- **Training Automation:** Turn standard operating procedures (SOPs) into training material and quizzes, manage training sessions, and track learner progress and training records.

**Stack:** Angular 19, Spring Boot 3.5, PostgreSQL and local file storage. Angular talks to the Spring Boot API; the backend also serves the built frontend in a packaged deployment.

## Local development

**You’ll need:** Git, Java 21, Node.js 22 with npm, PostgreSQL 18, and PowerShell for the Windows commands below. The backend includes the Maven Wrapper.

1. **Prepare the database and settings.** Create a new local database named `apex_dev` and a dedicated owner. Copy `backend/.env.example` to `backend/.env` only if the destination does not exist. Set your local database details and a fresh JWT secret. See [database setup and test accounts](SETUP.md#1-prepare-the-database-and-environment).
2. **Start the backend.** In a terminal in `backend/`, run the [guarded DEV startup command](SETUP.md#2-start-the-backend). It starts the API at `http://localhost:8081` with external services and background jobs off.
3. **Start the frontend.** In a second terminal in `frontend/`:

   ```powershell
   if (!(Test-Path src/environments/environment.ts)) {
     Copy-Item src/environments/environment.example.ts src/environments/environment.ts
   }
   npm ci
   npm start
   ```

   Open [localhost:4200](http://localhost:4200). Sign in with an approved fictional DEV account. An empty database has no login accounts.

## Project layout

| Path | Contents |
| --- | --- |
| `frontend/src/` | Angular pages, components, API services and tests |
| `backend/src/main/` | Spring Boot API, business logic, resources and database migrations |
| `backend/src/test/` | Backend tests |
| `backend/docs/` | Feature and API notes |

## Test and build

| From | Command |
| --- | --- |
| `frontend/` | `npm test` for Angular tests; `npm run build -- --configuration=development` for a local build |
| `backend/` | `.\mvnw.cmd test` with the default test setup; leave PostgreSQL integration test opt-ins unset |

## Deployment and security

See [build and deployment references](SETUP.md#build-and-deployment) for packaged UAT. The [senior’s deployment guide](DeploymentGuide.md) is a historical reference.

- Keep `.env`, keys, database dumps and uploads out of Git.
- Use only a disposable local database and fictional data for DEV. Never point DEV or its tests at UAT or TBM.
- Use the guarded startup instructions. Keep external email and AI off unless specifically approved. Keep historical migrations unchanged.

## Continuous Integration

GitHub Actions checks pushes to any branch and pull requests to any branch.
You can also run **CI** manually from the Actions tab. The two jobs run
independently: Angular runs its full suite in Chrome Headless and builds with
key-free settings; Maven compiles Java and runs the 18 approved deployment
regression suites. The backend job uses isolated H2 fixtures and does not run
the opt-in PostgreSQL tests. CI does not need secrets or stakeholder data,
package a release, or deploy APEX. The Angular CI build disables remote font
inlining in the disposable checkout only; script and style optimization stay on.
The workflow applies this setting from a clean checkout without local edits.
