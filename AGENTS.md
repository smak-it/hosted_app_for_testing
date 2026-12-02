# Testing notes app

This small reference app exercises notes, files, messaging and idempotent actions.
It has no customer authentication. Use synthetic data and keep examples small and
deterministic. Preserve existing note/attachment IDs and HTTP response shapes.
The documented `lose_response_once` action option demonstrates a committed result
whose reply is lost; it is part of this testing app's contract.

## What a hosted app is

A hosted app is an independent application launched by Rukie. It can provide
a web UI or operate as a backend-only service, with HTTP endpoints and optional
PostgreSQL and private blob storage. Rukie is a collaboration app where people and
agents work in rooms and task conversations. A hosted app can
send messages to granted conversations and expose actions that Rukie can invoke.
The app owns its customer identity, authorization, business rules, and any UI.
Read the [Rukie hosted app contract](docs/rukie-hosted-app-contract.md) before
changing the manifest, action handler, storage bindings, or outbound integration.
It includes examples that work with this repository's local checks.
Keep that contract current when changing a Rukie-facing interface or release format.

## Structure and changes

- `frontend/`: browser UI and HTTP client code. Never import backend code or credentials.
- `shared/`: types and pure domain code used on both sides; no database, network or environment access.
- `backend/http/`: parse requests, call services and map errors to HTTP responses.
- `backend/actions/`: concrete actions only, one file per action. Each declares description,
  help, read-only status, validation, request Markdown, execution and result Markdown.
- `backend/action-api/`: shared action definitions, registry and action helpers.
- `backend/services/`: business operations and transaction boundaries. Add a service
  for a real workflow; avoid wrappers that only forward a DAO call.
- `backend/dao/`: explicit SQL and persistence operations. Put SQL on its own lines,
  with readable clauses and named columns. Pass transaction handles from services.
- `backend/integrations/`: blob and Rukie clients.
- `backend/db/migrations/`: ordered SQL migrations. Add the next numbered file; never
  edit applied migrations. Startup applies them under a lock before accepting requests.
- `tests/`: HTTP/action journeys with real PostgreSQL and controlled external boundaries.
- `devtools/`: local fixtures and the release build script. Neither ships in the release.

Keep the existing UI and public contracts when refactoring. Use small concrete
components; no general-purpose repository framework or speculative abstraction.

## UI design

For apps with a UI, use a light neutral canvas, white surfaces, dark readable text
and one primary accent. Define colors, type and spacing centrally; reuse buttons,
fields, menus, attachment rows and notices. Keep page titles around 28–34 px,
section titles 16–20 px and body text 14–16 px, with consistent spacing and alignment.
Give each view a clear purpose and primary action. Keep secondary controls quiet
and occasional or technical controls in menus, disclosures or a separate view.
Use plain user-facing labels. Design empty, loading, error and success states.
Preserve keyboard access and visible focus; check narrow screens, long content and
filenames without page-level horizontal scrolling. Adapt layout to the app's workflow.

## App-facing interfaces

`rukie-app.json` declares public endpoints, health paths, storage and the private
`rukie_api` listener. Bind the declared web and admin listeners to `0.0.0.0` and
the private action listener to loopback. Keep admin routes on the restricted
endpoint. This app serves a built frontend using same-origin API URLs.
`DATABASE_URL`, `BLOB_STORAGE_URL` and `BLOB_STORAGE_TOKEN` are backend bindings;
`RUKIE_PUBLIC_URLS` maps endpoint names to public URLs. Persist durable data in
PostgreSQL and blobs. Use local files only for release assets and temporary work.

Use app-local aliases for fixed destinations and user roles. Describe each one
in `rukie-app.json` under `connections.rooms` or `connections.users`. Set
`human_only: true` on a user role that requires a person. User aliases are
case-sensitive, start with an ASCII letter and contain at most 64 ASCII letters,
digits or underscores.

The report endpoint posts to `$RUKIE_API_URL/messages` with `room_alias: "reports"`.
Use `@{reviewer}` to mention the reviewer in Markdown prose.
The endpoint forwards the request ID, content and optional
`{blob_key, name}` attachments to Rukie. Reuse the request ID after ambiguous
failures and create a fresh ID for a new send after confirmed delivery.

Keep `list`, `describe`, and `validate` side-effect-free. `validate` receives
attachment metadata and returns `{request_markdown, errors}`. The approval card
uses the Markdown, so describe the actual effect and relevant input values.
Mark an action `read_only` only when it has no external effects. Rukie may run
it without approval. On `invoke`, recheck current state and read attachments
through the supplied blob references.
Commit mutations and the complete response receipt together. A retried invocation
returns the saved response for that ID.

Keep the published guidance specific to this app. Give its purpose in `rukie-app.md`.
Put required settings, aliases, their purposes and human-only roles at the start
of `rukie-deploy.md` so they fit in the 5 KiB release preview.
Use `rukie-api.md` to introduce the app's action workflows. Put each action's
input details, examples, and result shape in its `describe` response.
Keep credentials and real tenant identifiers out of these documents.

## Release bundle

Use Bun 1.4.2 and `bun install --frozen-lockfile`, then run `bun run build:release`.
It prints the path to `.release/notes.tar.gz`. The archive contains the compiled
Linux x64 executable, `run.sh`, `rukie-app.json`, and the three guidance files.
The executable carries the built frontend, SQL migrations, and `VERSION`.
`run.sh` starts the foreground process. Keep application data and secrets outside
the bundle. Preserve the same startup and readiness behavior when changing the build.

## Development and validation

Use Docker: `docker compose up -d --build` runs the app and local dependencies.
`docker compose run --rm checks` checks formatting, types, lint, real PostgreSQL
journeys and the executable release build. `docker compose run --rm checks bun run format`
formats source. Checks use a separate disposable database; never point them at app data.

For a new action, add an executable example to the catalog contract test. It must
exercise help, a valid and invalid preview, execution and a readable result. Test
retry behavior for mutations. For schema changes, prove upgrade preserves existing data.
Use a browser for UI changes. Keep fixtures and test controls outside production code.

Keep generated screenshots out of Git; store local captures in ignored `validation/evidence/`.
