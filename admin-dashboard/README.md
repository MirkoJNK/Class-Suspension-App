# Ready to Go — Admin Dashboard

Web administration frontend for school, LGU and system administrator workflows. The current application uses React's bundled browser runtime and TypeScript. Official publishing and account management still require the team's backend.

## Run locally

Install Node.js (18 or newer; Node 22 recommended), open this folder in a terminal, and run:

```sh
npm ci
npm run dev
```

Open `http://localhost:5173`. The development server compiles the source before starting and enables local role fixtures. These fixtures are not real authentication or official announcements. To use a different port, set `PORT` in your shell.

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

Start with [Backend integration](docs/backend-integration.md). The source is a local frontend: server-side identity and permissions, publication, scheduling, notification delivery, immutable audit events and synchronization still need integration. Do not deploy the fixture sign-in or treat local storage as trusted data.
