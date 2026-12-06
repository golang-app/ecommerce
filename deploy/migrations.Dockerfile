# Image that carries the SQL migrations for the Helm chart's `migrate`
# initContainer. Build from the repository root:
#   docker build -f deploy/migrations.Dockerfile -t ecommerce-migrations .
FROM migrate/migrate:v4.17.1
COPY migrations /migrations
