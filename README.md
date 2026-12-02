# Testing notes app

The notes workspace pairs a compact list with the selected note, with a single-view
layout on small screens. Create or edit notes in the detail panel, attach and download
files, and open **Send to Rukie** to share a message. **Testing tools** contains release,
environment and browser-preference checks.

A small hosted app exercising persistent notes, binary attachments, Rukie messages and
private actions. Both backend and frontend use TypeScript; Bun serves the built Vite
frontend and JSON API. Use synthetic data.

## Run and check

```sh
docker compose up -d --build
docker compose run --rm checks
```

Open http://localhost:8080 (`PORT=8083` selects another port). `PUBLIC_APP_URL` sets the
browser-facing address when using a proxy. Data survives `docker compose down`.
For local testing, Compose accepts `RUKIE_APP_ENV=development` to change the
environment label from its default of `production`.
Checks use a separate disposable PostgreSQL database and controlled HTTP boundaries.
Local blob and message fixtures run in `devtools`. Messages appear in its logs.

## Development

[AGENTS.md](AGENTS.md) describes directory ownership, app-facing interfaces and change rules.
The [Rukie hosted app contract](docs/rukie-hosted-app-contract.md) explains the
platform interfaces and shows how to verify them from this checkout.
`frontend` owns the UI, `shared` owns API types, and `backend` contains HTTP adapters,
actions, services, DAOs and external clients. Each private action supplies help, validation
and both request/result Markdown through one definition in `backend/actions`. Shared
definitions and the registry live separately in `backend/action-api`.

Migrations in `backend/db/migrations` run in order before readiness under a transaction
lock. Checksums detect edited applied files. The three original SQL files and their
version ledger are preserved: existing notes, attachments and invocation receipts survive
upgrading from the Go implementation. Their checksums are recorded on first startup.

## Public API

- `GET /api/info`, `/api/config`, `/api/session`: public settings and browser preference.
- `GET/POST /api/notes`, `GET/PUT/DELETE /api/notes/{id}`: notes.
- `GET/POST /api/notes/{id}/attachments`: metadata and multipart `file` uploads.
- `GET/DELETE /api/attachments/{key}`: original bytes and deletion.
- `GET/POST /api/messaging`: configuration and message delivery.
- `GET /health/ready`: initialized database readiness.

Attachments support 32 MiB, including screenshots. Storage credentials stay in the
backend. Metadata deletion commits before best-effort blob deletion; interrupted uploads
or failed cleanup can leave private unreferenced objects until app deletion.
`/notes/<id>` supports direct navigation and refresh. “Remember this browser” sets a
host-only HttpOnly cookie and redirects to the configured URL; it is not authentication.

## Deploy and use

On a development VM with Bun 1.4.2, build the executable release:

```sh
bun install --frozen-lockfile
bun run build:release
```

Publish the printed path to `.release/notes.tar.gz`. The bundle includes the executable
with the frontend, migrations, and `VERSION` embedded, plus the required `run.sh` and
`rukie-app.json` and the app guidance. The manifest declares the `web` endpoint on port 8080,
the `admin` endpoint on port 8082, private loopback port 8081, PostgreSQL and blobs.
[rukie-deploy.md](rukie-deploy.md) describes configuration;
[rukie-api.md](rukie-api.md) describes actions. `VERSION` identifies the release in the UI.

The Admin page shows the version, note and attachment counts, and the Rukie user ID
when the hosted proxy supplies one. Creating a sample note requires that identity.
Local Compose publishes the Notes listener.

**Send to Rukie** delivers note reports and attachments to the `reports` room.
Include `@{reviewer}` in the message to ask for a review. If delivery is
interrupted, retry with the same fields to reuse the request ID.

`create_note` saves the note and its response in one transaction.
`lose_response_once` demonstrates retrying after a committed response was lost.
`list_notes` is read-only.
See [validation/README.md](validation/README.md) for evidence and boundaries.
