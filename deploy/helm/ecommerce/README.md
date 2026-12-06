# ecommerce Helm chart

Deploys the Go e-commerce storefront and admin on Kubernetes.

## What it installs

| Component | Default | Notes |
|---|---|---|
| Web Deployment + Service | on | probes: `/healthyz` (liveness), `/readyz` (readiness) |
| Migrations | on | `migrate` initContainer on the web pod (safe with several replicas: golang-migrate holds a Postgres advisory lock) |
| Postgres (StatefulSet, official `postgres` image) | on | quick-start only; use an external database in production |
| Uploads PVC | on | disk image store; switch to S3 with `storage.backend=s3` |
| Ingress | off | `ingress.enabled=true` |
| MailHog | off | `mailhog.enabled=true`; inbox on port 8025 |
| Seeds Job | off | `seeds.enabled=true`; demo catalogue + demo accounts |

## Quick start

```bash
helm install shop oci://ghcr.io/golang-app/charts/ecommerce \
  --set config.baseURL=http://localhost:8080 \
  --set seeds.enabled=true \
  --set mailhog.enabled=true

kubectl port-forward svc/shop-ecommerce 8080:80
```

Open http://localhost:8080. Demo admin: `admin@example.com` / `Admin123!` (change it).

## Production checklist

- `config.baseURL` set to the public URL (required while `config.env=prod`).
- External Postgres: `bundledPostgres.enabled=false`, `postgres.host`, `postgres.sslMode`, and the password via `secrets.postgresPassword` or `existingSecret`.
- Ingress with TLS (`ingress.*`); `COOKIE_SECURE` is then enabled automatically.
- Real payments: `payment.gateway=stripe`, `secrets.stripeSecretKey`, `secrets.stripeWebhookSecret`, `payment.stripePublishableKey`.
- Real email: `smtp.host`, `smtp.username`, `secrets.smtpPassword`.
- More than one replica needs `storage.backend=s3` (or a ReadWriteMany volume).
- Prefer `existingSecret` over passing secrets through `--set`.

## Secrets

The chart creates one Secret unless `existingSecret` is set. Keys: `SESSION_SECRET`, `POSTGRES_PASSWORD`, `SMTP_PASSWORD`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `STORAGE_S3_ACCESS_KEY`, `STORAGE_S3_SECRET_KEY`. `SESSION_SECRET` and (for the bundled database) `POSTGRES_PASSWORD` are generated on first install and kept on upgrade. When you bring your own Secret it must contain `SESSION_SECRET` and `POSTGRES_PASSWORD`.

## Images

| Image | Tag |
|---|---|
| `bartlomiejklimczak/ecommerce` | chart `appVersion` |
| `bartlomiejklimczak/ecommerce-migrations` | chart `appVersion` |
| `bartlomiejklimczak/ecommerce-cli` (seeds only) | chart `appVersion` |

Override with `image.tag`, `migrations.image.tag`, `seeds.image.tag`.

## Limitations

- The seeds Job connects without TLS (`sslmode=disable`).
- Observability (OTel collector, Jaeger, Loki, Prometheus, Grafana) is not bundled; point `otel.endpoint` at your own collector.
- Uninstalling and reinstalling while keeping the bundled Postgres PVC (e.g. `helm uninstall` leaves PVCs) regenerates the chart Secret, so the new generated password will not match the retained database. Delete the PVC (`kubectl delete pvc -l app.kubernetes.io/instance=<release>`) or set `secrets.postgresPassword` explicitly before reinstalling.

## Values

See [`values.yaml`](values.yaml); every key is commented there. Invalid combinations fail at `helm install` / `helm template` time with a message naming the offending value.

## Development

```bash
deploy/helm/test.sh          # render tests (+ kubeconform when installed)
helm lint deploy/helm/ecommerce --set config.baseURL=http://localhost:8080
```
