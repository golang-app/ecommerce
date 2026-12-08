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
| Create-admin Job | off | `admin.create=true`; creates your own admin once, after the first install |

## Quick start

```bash
helm install shop oci://ghcr.io/golang-app/charts/ecommerce \
  --set config.baseURL=http://localhost:8080 \
  --set seeds.enabled=true \
  --set mailhog.enabled=true

kubectl port-forward svc/shop-ecommerce 8080:80
```

Open http://localhost:8080. Demo admin: `admin@example.com` / `Admin123!` (change it).

## Create an admin user

The app has no admin until one is created. Skip the demo seeds and create your own:

```bash
helm install shop oci://ghcr.io/golang-app/charts/ecommerce \
  --set config.baseURL=https://shop.example.com \
  --set admin.create=true \
  --set admin.email=you@example.com \
  --set secrets.adminPassword='a-strong-passphrase'
```

A post-install Job runs `create-admin` with that password and the admin must change it on first login. The Job runs **only on install**: re-running it would reset the password on every `helm upgrade`. With `existingSecret`, put the password in its `ADMIN_PASSWORD` key instead of setting `secrets.adminPassword`. Remove the password from the Secret after first login if you don't want it to stay there.

To create another admin, or reset one, on an existing release, run the CLI image once with the release's configuration. Create the password Secret first, then the Job (use the release name instead of `shop`, and a chart/app version that includes `create-admin`):

```bash
kubectl create secret generic admin-password --from-literal=ADMIN_PASSWORD='a-strong-passphrase'
kubectl apply -f - <<'EOF'
apiVersion: batch/v1
kind: Job
metadata:
  name: create-admin
spec:
  backoffLimit: 0
  ttlSecondsAfterFinished: 300
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: create-admin
          image: bartlomiejklimczak/ecommerce-cli:<version>
          args: ["create-admin", "--email=you@example.com"]
          envFrom:
            - configMapRef:
                name: shop-ecommerce
            - secretRef:
                name: shop-ecommerce
          env:
            - name: ADMIN_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: admin-password
                  key: ADMIN_PASSWORD
EOF
kubectl delete secret admin-password   # once the Job has completed
```

## Production checklist

- `config.baseURL` set to the public URL (required while `config.env=prod`).
- External Postgres: `bundledPostgres.enabled=false`, `postgres.host`, `postgres.sslMode`, and the password via `secrets.postgresPassword` or `existingSecret`.
- Ingress with TLS (`ingress.*`); `COOKIE_SECURE` is then enabled automatically.
- Real payments: `payment.gateway=stripe`, `secrets.stripeSecretKey`, `secrets.stripeWebhookSecret`, `payment.stripePublishableKey`.
- Real email: `smtp.host`, `smtp.username`, `secrets.smtpPassword`.
- More than one replica needs `storage.backend=s3` (or a ReadWriteMany volume).
- Prefer `existingSecret` over passing secrets through `--set`.

## Secrets

The chart creates one Secret unless `existingSecret` is set. Keys: `SESSION_SECRET`, `POSTGRES_PASSWORD`, `SMTP_PASSWORD`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `STORAGE_S3_ACCESS_KEY`, `STORAGE_S3_SECRET_KEY`, and `ADMIN_PASSWORD` (only for `admin.create`). `SESSION_SECRET` and (for the bundled database) `POSTGRES_PASSWORD` are generated on first install and kept on upgrade. When you bring your own Secret it must contain `SESSION_SECRET` and `POSTGRES_PASSWORD`.

## Images

| Image | Tag |
|---|---|
| `bartlomiejklimczak/ecommerce` | chart `appVersion` |
| `bartlomiejklimczak/ecommerce-migrations` | chart `appVersion` |
| `bartlomiejklimczak/ecommerce-cli` (seeds and create-admin Jobs) | chart `appVersion` |

Override with `image.tag`, `migrations.image.tag`, `seeds.image.tag` (the CLI image used by both Jobs).

## Limitations

- The seeds and create-admin Jobs connect without TLS (`sslmode=disable`).
- Observability (OTel collector, Jaeger, Loki, Prometheus, Grafana) is not bundled; point `otel.endpoint` at your own collector.
- Uninstalling and reinstalling while keeping the bundled Postgres PVC (e.g. `helm uninstall` leaves PVCs) regenerates the chart Secret, so the new generated password will not match the retained database. Delete the PVC (`kubectl delete pvc -l app.kubernetes.io/instance=<release>`) or set `secrets.postgresPassword` explicitly before reinstalling.

## Values

See [`values.yaml`](values.yaml); every key is commented there. Invalid combinations fail at `helm install` / `helm template` time with a message naming the offending value.

## Development

```bash
deploy/helm/test.sh          # render tests (+ kubeconform when installed)
helm lint deploy/helm/ecommerce --set config.baseURL=http://localhost:8080
```
