# Rukie hosted app contract

Rukie hosted app contract revision **1**. This revision covers `bundle-v1`,
runtime bindings, and the action and outbound API contracts below. Increment
the revision when app-facing requirements change and summarize what changed.

This guide covers the interfaces a hosted app implements. You can build and test
them from this repository with Docker Compose and synthetic data. Rukie provides
deployment, named endpoint routing, and the declared storage and connections.
The app owns its business rules and controls what users can do through its API.

## Release files

| File | Purpose |
| --- | --- |
| [`rukie-app.json`](../rukie-app.json) | Declares named HTTP endpoints, their readiness paths, storage, the optional private action listener, and room or user roles. `version: 1` is the manifest schema version. |
| [`run.sh`](../run.sh) | Starts the foreground process. Rukie runs this executable script from the bundle root as an unprivileged user. `exec ./app` passes stop signals directly to the app. |
| [`rukie-app.md`](../rukie-app.md) | Introduces the app. The opening paragraph is the purpose shown in Rukie's app discovery. |
| [`rukie-deploy.md`](../rukie-deploy.md) | Tells whoever deploys the app which settings and aliases it needs, what they do, and which roles require a human. |
| [`rukie-api.md`](../rukie-api.md) | Introduces the app's action workflows and when to use them. The action's `describe` response supplies its arguments, examples, and result shape. |

The Markdown files are optional and published with the release. Put the key facts
in the first 5 KiB of each file so they appear in Rukie's previews. Use example
values for credentials and workspace identifiers.

Run `bun install --frozen-lockfile` and `bun run build:release` with Bun 1.4.2.
The [build script](../devtools/build-release.sh) makes a `bundle-v1` gzip-compressed
tar archive containing a Linux x64 executable, `run.sh`, and `rukie-app.json`
at its root. This app embeds its frontend, SQL migrations, and release version.
Include any additional files the app needs on disk. Keep the archive to regular
files and directories. The unpacked files must fit
while leaving at least 20% of the usable app disk free.

## Runtime and identity

- Bind routed HTTP listeners to `0.0.0.0`. In Notes, `web` uses port 8080 and
  `admin` uses 8082. Report readiness only after initialization and migrations.
  The private `rukie_api` listener binds to `127.0.0.1:8081` and handles `POST /rukie`.
- Rukie manages access per endpoint hostname. Serve administrative routes only
  through the restricted endpoint. On that route, Rukie's proxy supplies the
  verified `X-Rukie-User-Id`. Trust it only through the Rukie proxy. The optional
  `X-Rukie-User-Profile` is unpadded base64url-encoded UTF-8 JSON with `username`
  and optional `display_name` and `email`. Use the stable ID for authorization.
- `RUKIE_PUBLIC_URLS` maps endpoint names to their public URLs. Declaring the
  `main` PostgreSQL database supplies `DATABASE_URL`. Another declared database,
  such as `events`, gets `DATABASE_EVENTS_URL`. Declaring blob storage supplies
  `BLOB_STORAGE_URL` and `BLOB_STORAGE_TOKEN`. Keep these bindings in the backend.
- Store durable data in PostgreSQL and blobs. Treat the bundle as read-only and
  use `/tmp` for scratch files. Rolling deployment can run two releases against
  the same app storage. Keep schema changes compatible with both releases and
  coordinate any jobs that need a single worker. Handle `SIGTERM` and finish
  in-flight work within 15 seconds.

See [startup](../backend/main.ts), [configuration](../backend/config.ts),
[admin routes](../backend/http/admin.ts), and [migrations](../backend/db/migrate.ts).

## Actions Rukie calls

Every operation is a JSON `POST` to the private path declared by `rukie_api`.
The outer request carries an `invocation_id` and a `body`. The `body` contains
the operation, action name when needed, and action-specific input.

| Operation | Input in `body` | Response |
| --- | --- | --- |
| `list` | Optional `cursor` | `actions` with `name`, `description`, and `read_only`, plus an optional `next_cursor`. |
| `describe` | `action` | `name`, `description`, `read_only`, and `markdown` help. |
| `validate` | `action`, action `body`, optional attachment metadata | `request_markdown` and an `errors` array. |
| `invoke` | `action` and action `body` | `result` and optional `response_markdown`. Notes supplies both. |

Keep `list`, `describe`, and `validate` side-effect-free. Mark an action
`read_only` only if it has no writes, notifications, or other external effects.
Rukie can execute a read-only action without asking for approval.

### Walk through `create_note`

Send `"body": { "operation": "list" }` to discover `create_note` and its
`read_only: false` flag. Send `"body": { "operation": "describe", "action": "create_note" }`
for the `text` argument and supported attachments. Both requests use the same
outer envelope with an invocation ID. Before approval or execution, Rukie sends
a `validate` request like this one. The attachments at this stage describe the files.

```json
{
  "invocation_id": "019b0000-0000-7000-8000-000000000042",
  "body": {
    "operation": "validate",
    "action": "create_note",
    "body": { "text": "Review ready" },
    "attachments": [{ "name": "review.txt", "size_bytes": 24, "content_type": "text/plain" }]
  }
}
```

The handler returns a reviewer-facing preview and an empty `errors` array.
Describe the actual effect, relevant values, and any recipients or outgoing
content. The reviewer sees this Markdown in the approval card.

```json
{
  "request_markdown": "Create a note with 1 attachment(s).\n\n    \"Review ready\"",
  "errors": []
}
```

An invalid request, such as a blank note, returns readable errors. Rukie stops
before approval or execution. Previewing leaves the app's data unchanged and
attachment bytes are transferred only for execution.

```json
{ "request_markdown": "", "errors": ["text must be a non-empty string."] }
```

When execution is allowed, Rukie copies attachments to the app's blob storage.
The request carries the blob references in the **outer** `attachments` array.
Rukie assigns an execution ID separately from its discovery and preview calls.
The execution ID and blob key below are illustrative.

```json
{
  "invocation_id": "019b0000-0000-7000-8000-000000000045",
  "body": {
    "operation": "invoke",
    "action": "create_note",
    "body": { "text": "Review ready" }
  },
  "attachments": [{ "name": "review.txt", "blob_key": "019b0000-0000-7000-8000-000000000043" }]
}
```

Check current app state, permissions, and file contents as needed when invoking.
The app may have changed since validation. Rukie shows `response_markdown` to
the human and makes the structured `result` available to the agent.

```json
{
  "result": { "id": 12, "body": "Review ready", "updated_at": "2026-01-20T14:30:00Z" },
  "response_markdown": "Created a note with 1 attachment(s).\n\n    \"Review ready\""
}
```

For writes, save the mutation and the complete response receipt in the same transaction.
If the reply is lost after commit, a retry with the same `invocation_id` returns
the saved response and leaves one note in storage.

Follow the [private handler](../backend/http/private.ts),
[`create_note` implementation](../backend/actions/create-note.ts),
[receipt handling](../backend/services/invocation.ts), and
[action contract test](../tests/notes.test.ts).

## Messages and tasks the app sends to Rukie

Use `RUKIE_API_URL` from the backend to send messages and create tasks. This is
the outbound API. The manifest's `rukie_api` listener handles calls in the other
direction. Declare logical room and user roles in `connections.rooms` and
`connections.users`, then let the person deploying bind them to workspace rooms
and people. A room grant permits sending and task creation in that room. The app
decides which of its own users can exercise that authority.

Notes posts to `$RUKIE_API_URL/messages` using the `reports` and `reviewer` aliases.
It can include `attachments` with `name` and `blob_key` from app-owned blob storage.

```json
{
  "request_id": "019b0000-0000-7000-8000-000000000044",
  "room_alias": "reports",
  "content": "@{reviewer} Please review the latest note."
}
```

`POST $RUKIE_API_URL/tasks` accepts `request_id`, `room_alias`, and an
`observer_alias` bound to a human. An app can also supply `title`, `description`,
and `assignee_alias`. Plan and completion review default to enabled. Messages
can address a concrete `conversation_id`. Tasks can use a `room_id` and
`observer` or `assignee` usernames. The observer must be human, and the assignee
can be a human or an agent. Supply one form per role or destination. Reuse a
request ID after a timeout or ambiguous reply. Generate a fresh ID for a new
message or task.

The [outbound Notes client](../backend/integrations/rukie.ts) demonstrates
message delivery. The [local receiver](../devtools/services.ts) lets you exercise
that client without a Rukie workspace.

## Verify from a clean checkout

```sh
docker compose run --rm checks
```

This command runs the action and HTTP tests against disposable PostgreSQL and
local service fixtures. Follow the action test to see discovery, help, a valid and
invalid preview, execution, and a retry after a deliberately lost reply. The same
command builds the archive and starts the extracted executable in an empty
directory to verify its embedded frontend. Use `docker compose up -d --build`
for interactive development and open `http://localhost:8080`.
