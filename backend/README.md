# fit-cp backend

Go service that powers the in-app Coach. The catalog is seeded from the Jeff Nippard XLSX programmes shipped to disk; the agent reads from it via the OpenAI tool-calling loop.

TODO: docs out of date — README still references the older yuhonas-shaped REST endpoints; only `/v1/agent/chat` and `/health` are live now.

Lives entirely under `backend/` so the Flutter app, configs, and tooling at the repo root stay untouched.

## Stack

- Go (stdlib `net/http` with Go 1.22+ method-scoped routing)
- Postgres 16 (docker-compose locally, Neon in production)
- `sqlc` for type-safe query generation
- `golang-migrate` for schema migrations
- `firebase.google.com/go/v4` for ID token verification
- `log/slog` for structured logs
- env-var configuration loaded once at startup

## Prereqs

```bash
brew install golang-migrate sqlc
# Docker Desktop (or compatible) for Postgres
```

Go 1.23+ recommended.

## Local setup

```bash
cd backend
cp .env.example .env       # then edit if needed
make docker-up             # starts Postgres on :5432
make migrate-up            # applies schema
make seed-xlsx             # parses backend/data/programmes/**/*.xlsx into the catalog
AUTH_DISABLED=true make run
curl -s localhost:8080/health
```

## Endpoints

All `v1/*` routes require `Authorization: Bearer <firebase-id-token>`. In local dev, set `AUTH_DISABLED=true` and the middleware injects `uid=dev`.

- `GET /health` — liveness + DB ping. Public.
- `POST /v1/agent/chat` — Coach conversation endpoint (tool-calling loop).

Error shape:
```json
{"error":{"code":"not_found","message":"exercise not found"}}
```

## Make targets

| Target           | What it does                                              |
|------------------|-----------------------------------------------------------|
| `run`            | `go run ./cmd/server`                                     |
| `build`          | builds `bin/server` and `bin/seed_xlsx`                   |
| `test`           | `go test ./... -count=1`                                  |
| `vet`            | `go vet ./...`                                            |
| `lint`           | vet + gofmt drift check                                   |
| `sqlc`           | regenerates `internal/db/` from `queries/*.sql`           |
| `seed-xlsx`      | parses the XLSX corpus into the catalog                   |
| `migrate-up`     | applies all pending migrations                            |
| `migrate-down`   | rolls back the most recent migration                      |
| `migrate-new`    | scaffolds a new migration: `make migrate-new NAME=foo`    |
| `docker-up/down` | starts/stops the docker-compose Postgres                  |

## Integration tests

Integration tests read `TEST_DATABASE_URL` — deliberately separate from the runtime `DATABASE_URL` so a shell pointing at production can't trip the suite into running `TRUNCATE`. If unset, integration tests skip cleanly and only unit tests run.

`make test` defaults `TEST_DATABASE_URL` to the docker-compose connection. As a second layer, the test helper refuses to proceed unless the host is one of `localhost`, `127.0.0.1`, `::1`, `postgres` (docker-compose), or `host.docker.internal`.

```bash
make docker-up
make migrate-up
make test                          # uses the docker-compose default
TEST_DATABASE_URL=... make test    # custom local target
```

## Firebase auth notes

Firebase ID tokens carry the Firebase project ID in the `aud` claim. The verifier rejects tokens signed for any other project. The project ID for fit-cp is `fit-cp-tanmay` — same as the Flutter app's `google-services.json`.

Three ways to satisfy auth locally:
1. `AUTH_DISABLED=true` — bypass, uid is `dev`.
2. `GOOGLE_APPLICATION_CREDENTIALS=/path/to/firebase-service-account.json` — full verification.
3. Set `FIREBASE_PROJECT_ID` only and rely on the SDK's JWK route — works without creds in some setups.

Production (Cloud Run) uses ADC: leave `GOOGLE_APPLICATION_CREDENTIALS` unset; the runtime service account injects it.

## Deploy

See [`deploy/README.md`](deploy/README.md) for the Cloud Run + Neon runbook.
