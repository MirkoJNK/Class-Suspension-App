# Ready to Go — Admin Dashboard

Web administration frontend for school, LGU and system administrator workflows. The current application uses React's bundled browser runtime and TypeScript. Official publishing and account management still require the team's backend.

## Run locally

For email and password sign-in, follow [Test the Firebase web workflow locally](#test-the-firebase-web-workflow-locally). The default development command serves the Firebase-connected dashboard on port 5173.

To run the dashboard locally against a real Firestore database, see [Cloud Firestore with a local dashboard](../functions/README.md#cloud-firestore-with-a-local-dashboard).

To open the fixture preview, install Node.js (18 or newer; Node 22 recommended), open this folder in a terminal, and run:

```sh
npm ci
npm run dev:preview
```

Open [the fixture preview](http://localhost:5175/) and choose a role under **Local design review**. To use a different port, set `PORT` in your shell.

For a build without development fixtures, serve the compiled files without the development flag (`RTG_DISABLE_DEV_FIXTURES=1` for the supplied local server). A real authentication service is required to enter the production workspace.

## Source layout

```text
src/
  app.tsx               Application entry and root view
  components/           Shared forms, icons, layout and dialogs
  config/               Storage keys and geographic reference data
  data/                 Local workspace, directory, session and audit persistence
  domain/               Models, notice types, effective dates, status and authority
  features/             Announcements, audit, campuses, accounts, auth, organizations
  state/                Navigation and shared UI state
  utils/                Date/time and display utilities
assets/                 Required artwork
data/                   Geographic reference data
web/                    Required React runtime and license
scripts/                Local server and source checks
test/                   Automated regression tests
docs/                   Backend integration and third-party notices
```

The existing frontend uses browser-global declarations rather than ES modules. `tsconfig.json` lists source files in their original execution order and compiles them to one `dist/app.js`. Do not reorder that list casually. The handover separates existing declarations by responsibility, without changing the runtime or introducing a new framework.

## Checks

```sh
npm run typecheck
npm test
npm run lint
npm run build
```

`npm test` builds first. Optional browser smoke test: install Python Playwright and its Chromium browser (`python -m pip install playwright`, `python -m playwright install chromium`), then run `python test/browser_smoke.py` after building. Set `CHROMIUM_PATH` if using an existing Chromium binary. The smoke test uses isolated simulated storage, not a real backend.

`dist/`, dependencies, editor settings, and generated test outputs are excluded from the repository. Keep the bundled runtime and license in `web/`; they are used directly by `index.html`.

## Backend handover

### Test the Firebase web workflow locally

Use Node 22 and Java 17 or newer. The commands use the isolated Firebase demo project and loopback emulators.

From the repository root:

```powershell
npm ci --prefix functions
npm ci --prefix admin-dashboard
npx --yes firebase-tools@14.12.1 emulators:start --project demo-ready-to-go --only auth,firestore
```

From a second terminal at the repository root:

```powershell
node functions/scripts/seed-emulators.cjs
npm --prefix admin-dashboard run dev
```

Open [the local Firebase dashboard](http://localhost:5173/). Sign in with the demo account printed by the seed script, open **New announcement**, and fill in the title, message, reason, Philippine-time effective range, delivery mode, campus, and education level. **Main Campus** and **College** are available in the demo data. Review and save the notice. Refresh the announcements page and open **Audit log** to check that both records persist.

With the emulators running, run `node --test functions/test/web-backend.test.cjs` from the repository root for the API integration test. Test data disappears when the emulators stop unless you export it.

The Firebase workflow covers administrator sign-in, school campus management, school and LGU announcements, and audit records. The local server dispatches scheduled announcements while it runs. Cloud deployment requires a Blaze project, the Firebase web API key as `RTG_FIREBASE_WEB_API_KEY`, and same-origin routing of `/api/admin/**` to the Singapore `adminApi` function. Enable `window.__RTG_FIREBASE_ADMIN__` before the dashboard bundle in that deployment. Keep direct Firestore access denied.

See [Backend integration](docs/backend-integration.md) for the remaining backend work, including scheduling, notification delivery, and the class-status resolver.
