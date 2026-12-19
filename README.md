# Ekam

This repository runs the Ekam client, server and PostgreSQL database together with Docker for local development.

| Folder | What it is |
| --- | --- |
| `client/` | Next.js frontend (its own repo, git submodule) |
| `server/` | Express + TypeScript API (its own repo, git submodule) |

## Requirements

- [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- `make`. On Windows: `winget install ezwinports.make`, then open a new terminal.
- Git, with submodules: `git clone --recurse-submodules <repo-url>` (or `git submodule update --init` after cloning).

Node.js is not needed to run the stack, because the apps run inside Docker. You only need it on your machine to run `npm install` for new packages.

## First-time setup

Create the two env files from their examples and fill in the values:

```bash
cp server/.env.example server/.env
cp client/.env.example client/.env
```

PowerShell: `Copy-Item server\.env.example server\.env` (same for `client`).

| File | Variable | Meaning |
| --- | --- | --- |
| `server/.env` | `PORT` | Port of the API on your machine |
| `server/.env` | `DB_PORT` | Port of PostgreSQL on your machine |
| `server/.env` | `DB_USER`, `DB_PASSWORD`, `DB_NAME` | Credentials PostgreSQL is created with |
| `server/.env` | `HOST`, `NODE_ENV` | Server settings. `HOST` is overridden inside Docker |
| `server/.env` | `DB_HOST` | Database host for running the server outside Docker. Overridden inside Docker |
| `server/.env` | `COMPOSE_PROFILES` | Comma-separated list of local containers to start: `local-db` for PostgreSQL, `local-storage` for S3-compatible file storage (for example `local-db,local-storage`). Leave out the ones you do not use |
| `server/.env` | `S3_BUCKET`, `S3_REGION`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | Object storage for uploaded source files. Required. With `local-storage` the local Silo container (a maintained fork of MinIO) uses this key and secret as its root login and a one-shot container creates the bucket. The secret needs at least 8 characters |
| `server/.env` | `S3_ENDPOINT` | Set for the local container (`http://127.0.0.1:9000`) or another S3-compatible server. Leave it out for Amazon S3. Overridden inside Docker |
| `server/.env` | `S3_PUBLIC_ENDPOINT` | The storage address as the browser reaches it (`http://localhost:9000` locally). Files are uploaded straight from the browser to storage, so upload links are signed for this address. Defaults to `S3_ENDPOINT`; leave it out for Amazon S3 |
| `server/.env` | `S3_PORT`, `S3_CONSOLE_PORT` | Optional. Ports of the local storage container on your machine: S3 API (default 9000) and web console for browsing files (9001, log in with the S3 key and secret). If you change `S3_PORT`, change the port in `S3_ENDPOINT` too |
| `server/.env` | `UPLOAD_MAX_FILE_MB` | Optional. Largest accepted source file in megabytes (default 50). Change `MAX_FILE_MB` in `client/src/lib/sources-api.ts` to the same number |
| `server/.env` | `DATABASE_URL` | Hosted database (for example Neon in production). Use it instead of the five `DB_*` values, never together with them. Production requires `sslmode=require` or stronger in the URL |
| `client/.env` | `CLIENT_PORT` | Port of the client on your machine |
| `server/.env` | `BETTER_AUTH_URL`, `CLIENT_URL` | Browser-facing server and frontend origins; use `http://localhost:5000` and `http://localhost:3000` locally |
| `server/.env` | `BETTER_AUTH_SECRET` | Random secret of at least 32 characters; keep stable between restarts |
| `server/.env` | `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Google Web application OAuth credentials; server only |
| `server/.env` | `TRUSTED_PROXIES` | Optional. Addresses (IPs or CIDR ranges, comma-separated) of the reverse proxies in front of the server. Set it in production behind a proxy so the real client IP is used for login rate limits |
| `server/.env` | `AUTH_RATE_LIMIT_WINDOW_SECONDS`, `AUTH_RATE_LIMIT_MAX`, `AUTH_LOGIN_RATE_LIMIT_MAX` | Optional. Login and auth API limits: time window in seconds (default 60), most requests per auth URL in it (60) and most login attempts in it (10) |
| `server/.env` | `MIGRATION_DATABASE_URL` | Optional direct/session-pooled connection for migrations; needed when the runtime URL uses transaction pooling |
| `client/.env` | `NEXT_PUBLIC_AUTH_URL` | Public API origin, locally `http://localhost:5000`; never a Docker service hostname |
| `client/.env` | `STORAGE_ORIGIN` | Address browsers upload files to, locally `http://localhost:9000`. Must match the server's `S3_PUBLIC_ENDPOINT`, or `https://<bucket>.s3.<region>.amazonaws.com` for Amazon S3. The client's Content-Security-Policy blocks uploads to any other address |

If a port is already used on your machine, change it in the `.env` file and run `make restart`. Real `.env` files are ignored by Git. Only the `.env.example` files are committed.

PostgreSQL only reads `DB_USER`, `DB_PASSWORD` and `DB_NAME` when its data volume is first created. To change them later you must reset the database volume (see below).

## Everyday commands

Run these from the repository root.

| Command | What it does |
| --- | --- |
| `make start` | Build, apply pending migrations, then start healthy server and client |
| `make stop` | Stop and remove the containers. Database data is kept |
| `make restart` | Stop, then start. Use after changing a `.env` file or `docker-compose.yml` |
| `make logs` | Follow the logs of all services (Ctrl+C leaves them running) |
| `make ps` | Show container status |
| `make db` | Start only the database |
| `make rebuild` | Force a clean dependency-volume rebuild; database data is kept |
| `make migration name=create-auth-tables` | Create a timestamped SQL file in `server/migrations/` |
| `make migrate` | Apply pending migrations in a temporary server container |
| `make migration-status` | Show applied and pending migrations |
| `make pgvector` | Start the local pgvector database and wait until it is healthy (see "Vector database") |
| `make pgvector-stop` | Stop and remove the pgvector container. Its data is kept |
| `make pgvector-logs` | Follow the pgvector logs (Ctrl+C leaves it running) |

After `make start`:

- Client: `http://localhost:<CLIENT_PORT>` (default 3000)
- Server: `http://localhost:<PORT>` (default 5000)
- PostgreSQL: `localhost:<DB_PORT>`

All ports are bound to `127.0.0.1`, so they are only reachable from your own machine.

## Editing code

Saving a file in `client/` or `server/` updates the running app automatically. The containers watch for changes by polling, because Windows file events do not reach Docker, so a reload can take up to about a second.

## Adding a package

```bash
cd server        # or client
npm install some-package
cd ..
make start
```

The containers refresh their dependency volumes automatically when `package-lock.json` changes. `make rebuild` remains available for a clean dependency-volume reset. Neither operation deletes the database volume.

## Database

SQL migrations belong to `server/migrations/`; the root Makefile forwards commands into Docker. Startup order is local PostgreSQL healthy → one-shot `migrate` service exits successfully → API healthy → client healthy. A failed migration blocks API startup. Hosted databases skip the local PostgreSQL service and use the configured URL.

The migration runner uses one transaction per file, a PostgreSQL advisory lock, and `schema_migrations(filename, checksum, applied_at)`. It runs only pending files and refuses changed or missing applied files. Applied migrations are append-only. Use a direct/session-pooled `MIGRATION_DATABASE_URL` when the runtime connection uses transaction pooling, because the lock is session-scoped.

To change the schema: run `make migration name=describe-your-change`, edit the generated SQL, then `make migrate`. Use `make migration-status` to inspect the result.

Connect with any PostgreSQL client (for example DBeaver) using host `localhost`, port `DB_PORT`, and the `DB_USER`, `DB_PASSWORD` and `DB_NAME` from `server/.env`.

Data lives in the Docker volume `ekam_ekam_pgdata` and survives `make stop`. To wipe it and start with an empty database (this deletes all data):

```bash
docker compose --env-file server/.env --env-file client/.env down
docker volume rm ekam_ekam_pgdata
make start
```

### DBeaver: `invalid value for parameter "TimeZone": "Asia/Calcutta"`

Java reports India's timezone under an old name that recent PostgreSQL images reject. Add this line at the end of `dbeaver.ini` (below `-vmargs`), then fully restart DBeaver:

```
-Duser.timezone=Asia/Kolkata
```

## Vector database

The vector store for embeddings is a separate container, one per provider. The first provider is **pgvector**: PostgreSQL with the pgvector extension (`pgvector/pgvector:pg17`). It is defined in `docker-compose.pgvector.yml` and is not part of `make start`. The server does not use it yet.

Every provider follows the same naming, so a later one (for example Qdrant) adds `docker-compose.qdrant.yml`, `.env.qdrant` and `make qdrant`, `make qdrant-stop`, `make qdrant-logs`, with its own variable prefix and volume.

- Start it with `make pgvector`, stop it with `make pgvector-stop`. Data lives in the Docker volume `ekam_ekam_pgvector_data` and survives a stop.
- Its settings are in `.env.pgvector` at the repository root. Unlike the server and client `.env` files, this file is committed, because it only holds throwaway values for a container that is reachable from your machine only (`127.0.0.1`). Never use these values in production. The server and client `.env` files do not need them.
- Connect with any PostgreSQL client using host `localhost`, port `PGVECTOR_PORT` (default 5434) and the `PGVECTOR_*` values. The pgvector extension is available but not created yet; the migration that needs it will run `CREATE EXTENSION IF NOT EXISTS vector`.
- Containers started from `docker-compose.yml` can reach it at `pgvector:5432`, because both files use the project name `ekam` and share a network.
- `make stop` does not stop it, and may print that the `ekam_default` network is still in use while it runs.
- To wipe its data (this deletes all vectors): `make pgvector-stop`, then `docker volume rm ekam_ekam_pgvector_data`.

## Google login

- Open `http://localhost:3000/login` and choose **Login with Google**. First login creates the Ekam identity automatically; there is no separate registration UI, password login, password recovery or email service.
- Register `http://localhost:5000/api/auth/callback/google` on your Google Web OAuth client. Keep `localhost` consistent rather than mixing it with `127.0.0.1` in browser-facing URLs. Add test users to the Google consent configuration if your app is in testing mode.
- Account settings at `/account` support display-name editing, session listing/revocation, logout and deletion after recent Google login. Deleting an account first removes its stored source files; if storage cannot be reached the deletion stops and can be tried again. Login rate limits are counted in the database (`rate_limits` table), so they survive restarts and are shared by every server instance. The platform uses a left sidebar without a top header. Notebooks are a future feature.
- Authentication is self-hosted inside Express; no Better Auth hosted account is needed. The four auth tables are `users`, `accounts`, `sessions`, and `verifications`. Google tokens are encrypted at rest; browser authentication uses a separate HttpOnly session cookie.
- The client hides protected screens until its session resolves; APIs must independently enforce sessions using `AuthMiddleware.requireSession()`.
- Production requires HTTPS and an explicit same-site browser deployment (for example `app.example.com` and `api.example.com`). This local Compose setup is not a production deployment. Unrelated frontend/API domains need additional cookie/proxy design.

## Workspaces

Signed-in users manage workspaces at `/workspaces`: create, list, rename and delete. A workspace belongs to the user who created it, other users cannot see or change it, and deleting an account deletes its workspaces. The API is under `/api/workspaces` (see `server/README.md`). It needs the `create-workspaces-table` migration, so run `make start` or `make migrate` after pulling.

## Knowledge bases

Open a workspace at `/workspaces/<id>` to see its **Knowledge bases** tab: create, list, edit (name and description) and delete. Each knowledge base has its own page at `/workspaces/<id>/knowledge-bases/<knowledgeBaseId>`. The workspace **Settings** tab holds the rename and delete actions. A knowledge base belongs to one workspace, so only the workspace owner can see or change it, and deleting a workspace (or an account) deletes its knowledge bases. The API is under `/api/workspaces/{workspaceId}/knowledge-bases` (see `server/README.md`). It needs the `create-knowledge-bases-table` migration, and adding files needs `create-upload-link-limits-table`, so run `make start` or `make migrate` after pulling.

## Tests

The server has automatic tests (`cd server && npm test`, Docker must be running; `make start` is not needed). They start their own temporary database and storage, so your data is never touched. On GitHub, every push to the server's `main` and every pull request runs them in GitHub Actions, on GitHub's machines. See "Tests" in `server/README.md`. The client has no tests.

## Notes

- `docker-compose.yml`, the `Dockerfile.dev` files and these commands are for local development only. Production needs its own Dockerfiles and environment configuration.
- Each of `client/` and `server/` owns its own `package.json`, lockfile and `.env`.
