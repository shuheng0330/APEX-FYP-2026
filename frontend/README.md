# APEX frontend

See the [root README](../README.md#local-development) for first-time setup.

- From `frontend/`, `npm ci` installs locked dependencies, `npm start` starts
  Angular locally, and `npm test` starts the Karma test runner.
- Copy the key-free `src/environments/environment.example.ts` and
  `environment.uat.example.ts` to their local filenames without `.example`,
  only if the destination files do not exist.
- The `uat` configuration uses `environment.uat.ts` and writes to
  `dist/frontend`. It uses relative `/api` and `/auth` URLs.
- The release packager supplies its own staged UAT configuration. Do not copy
  personal keys or machine-specific frontend configuration into a release.
