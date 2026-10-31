# Ekam local development. Run from the repo root.
#   make start   PostgreSQL + server + client, all in Docker
#   make stop    stop and remove the containers (database data is kept)
# Settings come from server/.env and client/.env (copy each .env.example).

COMPOSE = docker compose --env-file server/.env --env-file client/.env
COMPOSE_DOWN = docker compose --profile "*" --env-file server/.env --env-file client/.env

PGVECTOR_COMPOSE = docker compose -f docker-compose.pgvector.yml --env-file .env.pgvector

# docker-compose.yml and docker-compose.pgvector.yml share the project name "ekam", so each would
# list the other's containers as orphans. This only hides that warning. Never run `down` or `up`
# with --remove-orphans here: it would remove the other stack's containers.
export COMPOSE_IGNORE_ORPHANS = true

.PHONY: start stop restart rebuild logs ps db migration migrate migration-status pgvector pgvector-stop pgvector-logs

# Build images if needed, start everything in the background, and wait until
# the database and the server report healthy (fails if the server does not come up)
start:
	$(COMPOSE) up -d --build --wait

# Stop everything; data stays in the ekam_pgdata and ekam_s3data volumes.
# --profile "*" also covers the db and seaweedfs services (local-db and local-storage
# profiles), which down would otherwise skip and leave running, keeping the network in use.
stop:
	$(COMPOSE_DOWN) down

restart: stop start

# Use after changing package.json / package-lock.json in client or server.
# Rebuilds the images and recreates the node_modules / .next volumes.
# The database volume (ekam_pgdata) is not touched.
rebuild:
	$(COMPOSE_DOWN) down
	-docker volume rm ekam_server_node_modules ekam_client_node_modules ekam_client_next
	$(COMPOSE) up -d --build --wait

# Follow logs of all services (Ctrl+C leaves them running)
logs:
	$(COMPOSE) logs -f

ps:
	$(COMPOSE) ps

# Database only
db:
	$(COMPOSE) up -d db

# Generate a server-owned SQL file without starting the API or database.
# Example: make migration name=create-auth-tables
migration:
	$(if $(name),,$(error Usage: make migration name=create-auth-tables))
	$(COMPOSE) run --rm --no-deps migrate npm run db:create-migration -- "$(name)"

# Run in a temporary container; works even while the API is stopped.
migrate:
	$(COMPOSE) run --rm migrate

migration-status:
	$(COMPOSE) run --rm migrate npm run db:status

# Vector database provider "pgvector" (PostgreSQL + pgvector), separate from the app stack.
# Settings are in .env.pgvector. A later provider gets its own commands, for example
# `make qdrant`, with its own compose and env files.
# `make stop` does not stop it, and it may print a notice that the shared network is still in use.
# Start it and wait until it is healthy; data is kept in the ekam_pgvector_data volume.
pgvector:
	$(PGVECTOR_COMPOSE) up -d --wait

# Stop and remove the container; the data stays in the volume.
pgvector-stop:
	$(PGVECTOR_COMPOSE) down

pgvector-logs:
	$(PGVECTOR_COMPOSE) logs -f
