#!/usr/bin/env bash
# Render-based tests for the ecommerce chart. Requires only `helm`.
# kubeconform validation runs additionally when it is installed.
set -uo pipefail

CHART="$(cd "$(dirname "${BASH_SOURCE[0]}")/ecommerce" && pwd)"
BASE=(--set config.baseURL=http://localhost:8080)
FAILS=0

pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; FAILS=$((FAILS + 1)); }

# assert_has <name> <ERE> <helm args...>
assert_has() {
  local name=$1 re=$2; shift 2
  local out
  if ! out=$(helm template rel "$CHART" "$@" 2>&1); then fail "$name (render failed: $out)"; return; fi
  if grep -Eq -- "$re" <<<"$out"; then pass "$name"; else fail "$name (missing: $re)"; fi
}

# assert_lacks <name> <ERE> <helm args...>
assert_lacks() {
  local name=$1 re=$2; shift 2
  local out
  if ! out=$(helm template rel "$CHART" "$@" 2>&1); then fail "$name (render failed: $out)"; return; fi
  if grep -Eq -- "$re" <<<"$out"; then fail "$name (unexpected: $re)"; else pass "$name"; fi
}

# assert_fails <name> <ERE matching the error> <helm args...>
assert_fails() {
  local name=$1 re=$2; shift 2
  local out
  if out=$(helm template rel "$CHART" "$@" 2>&1); then fail "$name (render unexpectedly succeeded)"; return; fi
  if grep -Eq -- "$re" <<<"$out"; then pass "$name"; else fail "$name (error did not match $re: $out)"; fi
}

# --- Task 1: web app core -------------------------------------------------
assert_has   "default renders a Deployment"          '^kind: Deployment' "${BASE[@]}"
assert_has   "liveness probe uses /healthyz"         'path: /healthyz' "${BASE[@]}"
assert_has   "readiness probe uses /readyz"          'path: /readyz' "${BASE[@]}"
assert_has   "image tag defaults to appVersion"      'image: "bartlomiejklimczak/ecommerce:0\.1\.1"' "${BASE[@]}"
assert_has   "image tag override"                    'image: "bartlomiejklimczak/ecommerce:9\.9\.9"' "${BASE[@]}" --set image.tag=9.9.9
assert_has   "ENV defaults to prod"                  'ENV: "prod"' "${BASE[@]}"
assert_has   "BASE_URL rendered"                     'BASE_URL: "http://localhost:8080"' "${BASE[@]}"
assert_has   "COOKIE_SECURE false without TLS"       'COOKIE_SECURE: "false"' "${BASE[@]}"
assert_has   "pprof disabled by default"             'PPROF_ENABLED: "false"' "${BASE[@]}"
assert_has   "session secret generated"              'SESSION_SECRET: ' "${BASE[@]}"
assert_lacks "no empty FX_RATES key"                 'FX_RATES' "${BASE[@]}"
assert_has   "FX_RATES rendered when set"            'FX_RATES: "EUR:0.92"' "${BASE[@]}" --set config.fxRates=EUR:0.92
assert_has   "free shipping threshold is an integer" 'FREE_SHIPPING_THRESHOLD: "1000000"' "${BASE[@]}" --set config.freeShippingThreshold=1000000
# The empty-host case is rejected by the postgres.host guard; this checks the rendered host when external DB is set.
assert_lacks "no empty POSTGRES_HOST with external DB" 'POSTGRES_HOST: ""' "${BASE[@]}" --set bundledPostgres.enabled=false --set postgres.host=db.example.com
assert_has   "external DB host is rendered"          'POSTGRES_HOST: "db.example.com"' "${BASE[@]}" --set bundledPostgres.enabled=false --set postgres.host=db.example.com
assert_lacks "existingSecret suppresses Secret"      '^kind: Secret' "${BASE[@]}" --set existingSecret=mine
assert_has   "existingSecret is referenced"          'name: mine' "${BASE[@]}" --set existingSecret=mine
assert_has   "migrate initContainer present"         'name: migrate' "${BASE[@]}"
assert_has   "migrations image defaults to appVersion" 'ecommerce-migrations:0\.1\.1' "${BASE[@]}"
assert_has   "Service renders"                       '^kind: Service' "${BASE[@]}"
assert_has   "ServiceAccount renders"                '^kind: ServiceAccount' "${BASE[@]}"

# --- Task 2: ingress and uploads -----------------------------------------
TLS=(--set ingress.enabled=true --set 'ingress.tls[0].secretName=shop-tls' --set 'ingress.tls[0].hosts[0]=shop.example.com')
assert_lacks "no Ingress by default"            '^kind: Ingress' "${BASE[@]}"
assert_has   "Ingress when enabled"             '^kind: Ingress' "${BASE[@]}" --set ingress.enabled=true
assert_has   "Ingress host rendered"            'host: "shop.example.com"' "${BASE[@]}" --set ingress.enabled=true
assert_has   "Ingress TLS secret"               'secretName: shop-tls' "${BASE[@]}" "${TLS[@]}"
assert_has   "COOKIE_SECURE true with TLS"      'COOKIE_SECURE: "true"' "${BASE[@]}" "${TLS[@]}"
assert_has   "explicit cookieSecure=false wins" 'COOKIE_SECURE: "false"' "${BASE[@]}" "${TLS[@]}" --set config.cookieSecure=false
assert_has   "uploads PVC by default"           '^kind: PersistentVolumeClaim' "${BASE[@]}"
assert_has   "seed-images initContainer"        'name: seed-images' "${BASE[@]}"
assert_has   "Recreate strategy with RWO PVC"   'type: Recreate' "${BASE[@]}"
assert_lacks "no PVC when persistence off"      '^kind: PersistentVolumeClaim' "${BASE[@]}" --set storage.persistence.enabled=false
assert_lacks "no seed-images when persistence off" 'seed-images' "${BASE[@]}" --set storage.persistence.enabled=false
assert_lacks "no PVC with s3 backend"           '^kind: PersistentVolumeClaim' "${BASE[@]}" --set storage.backend=s3 --set storage.s3.bucket=b
assert_lacks "no PVC with existingClaim"        '^kind: PersistentVolumeClaim' "${BASE[@]}" --set storage.persistence.existingClaim=mine
assert_has   "existingClaim is mounted"         'claimName: mine' "${BASE[@]}" --set storage.persistence.existingClaim=mine
assert_has   "S3 env rendered"                  'STORAGE_S3_BUCKET: "b"' "${BASE[@]}" --set storage.backend=s3 --set storage.s3.bucket=b

# --- Task 3: bundled Postgres ---------------------------------------------
EXT=(--set bundledPostgres.enabled=false --set postgres.host=db.example.com)
assert_has   "postgres service is headless"        'clusterIP: None' "${BASE[@]}"
assert_has   "StatefulSet by default"             '^kind: StatefulSet' "${BASE[@]}"
assert_has   "POSTGRES_HOST is the bundled svc"   'POSTGRES_HOST: "rel-ecommerce-postgres"' "${BASE[@]}"
assert_has   "bundled password generated"         'POSTGRES_PASSWORD: ' "${BASE[@]}"
assert_has   "bundled data volume claim"          'volumeClaimTemplates' "${BASE[@]}"
assert_lacks "no claim template without persistence" 'volumeClaimTemplates' "${BASE[@]}" --set bundledPostgres.persistence.enabled=false
assert_lacks "no StatefulSet with external DB"    '^kind: StatefulSet' "${BASE[@]}" "${EXT[@]}"
assert_has   "POSTGRES_HOST is the external host" 'POSTGRES_HOST: "db.example.com"' "${BASE[@]}" "${EXT[@]}"
assert_lacks "no generated pg password with external DB" 'POSTGRES_PASSWORD: ' "${BASE[@]}" "${EXT[@]}"
assert_has   "external pg password from values"   'POSTGRES_PASSWORD: ' "${BASE[@]}" "${EXT[@]}" --set secrets.postgresPassword=s3cret
assert_has   "sslmode passed through"             'POSTGRES_SSL_MODE: "require"' "${BASE[@]}" "${EXT[@]}" --set postgres.sslMode=require

# --- Task 4: mailhog and seeds --------------------------------------------
assert_lacks "no mailhog by default"        'mailhog/mailhog' "${BASE[@]}"
assert_has   "mailhog when enabled"         'image: "mailhog/mailhog:v1\.0\.1"' "${BASE[@]}" --set mailhog.enabled=true
assert_has   "SMTP_HOST points at mailhog"  'SMTP_HOST: "rel-ecommerce-mailhog:1025"' "${BASE[@]}" --set mailhog.enabled=true
assert_has   "explicit smtp.host wins"      'SMTP_HOST: "smtp.example.com:587"' "${BASE[@]}" --set mailhog.enabled=true --set smtp.host=smtp.example.com:587
assert_lacks "no SMTP_HOST by default"      'SMTP_HOST' "${BASE[@]}"
assert_lacks "no empty MAIL_FROM"           'MAIL_FROM: ""' "${BASE[@]}" --set smtp.from=""
assert_lacks "no seeds job by default"      '^kind: Job' "${BASE[@]}"
assert_has   "seeds job when enabled"       '^kind: Job' "${BASE[@]}" --set seeds.enabled=true
assert_has   "seeds job is a post-install hook" 'helm.sh/hook": post-install|helm.sh/hook: post-install' "${BASE[@]}" --set seeds.enabled=true
if out=$(helm template rel "$CHART" --show-only templates/seeds-job.yaml "${BASE[@]}" --set seeds.enabled=true 2>&1); then
  if grep -Eq -- '- seeds' <<<"$out"; then pass "seeds job runs the seeds command"; else fail "seeds job runs the seeds command (missing: - seeds)"; fi
else
  fail "seeds job runs the seeds command (render failed: $out)"
fi
assert_has   "seeds job uses the cli image" 'ecommerce-cli:0\.1\.1' "${BASE[@]}" --set seeds.enabled=true

# --- Task 5: guards and schema --------------------------------------------
assert_fails "prod requires baseURL"            'config\.baseURL is required' "${BASE[@]}" --set config.env=prod --set config.baseURL=
assert_has   "dev env does not require baseURL" 'BASE_URL: "http://localhost:8080"' --set config.env=dev
assert_fails "external DB requires host"        'postgres\.host is required' "${BASE[@]}" --set bundledPostgres.enabled=false
assert_fails "s3 requires bucket"               'storage\.s3\.bucket is required' "${BASE[@]}" --set storage.backend=s3
assert_fails "stripe in prod requires keys"     'stripeSecretKey and secrets\.stripeWebhookSecret' "${BASE[@]}" --set payment.gateway=stripe
assert_has   "stripe in prod ok with existingSecret" 'PAYMENT_GATEWAY: "stripe"' "${BASE[@]}" --set payment.gateway=stripe --set existingSecret=mine
assert_has   "stripe in prod ok with keys"      'PAYMENT_GATEWAY: "stripe"' "${BASE[@]}" --set payment.gateway=stripe --set secrets.stripeSecretKey=sk --set secrets.stripeWebhookSecret=wh
assert_fails "seeds need sslmode disable"       'seeds\.enabled requires postgres\.sslMode=disable' "${BASE[@]}" "${EXT[@]}" --set seeds.enabled=true --set postgres.sslMode=require
assert_fails "multi replica needs RWX or s3"    'replicaCount > 1' "${BASE[@]}" --set replicaCount=2
assert_has   "multi replica ok with RWX"        'replicas: 2' "${BASE[@]}" --set replicaCount=2 --set storage.persistence.accessMode=ReadWriteMany
assert_has   "multi replica ok with s3"         'replicas: 2' "${BASE[@]}" --set replicaCount=2 --set storage.backend=s3 --set storage.s3.bucket=b
assert_fails "schema rejects bad storage backend" 'storage.backend' "${BASE[@]}" --set storage.backend=ftp
assert_fails "schema rejects bad gateway"       'payment.gateway' "${BASE[@]}" --set payment.gateway=paypal
assert_has   "schema accepts cookieSecure true"  'COOKIE_SECURE: "true"' "${BASE[@]}" --set config.cookieSecure=true
assert_has   "schema accepts cookieSecure false" 'COOKIE_SECURE: "false"' "${BASE[@]}" --set config.cookieSecure=false

# --- Admin account job ------------------------------------------------------
ADMIN=(--set admin.create=true --set admin.email=ops@example.com --set secrets.adminPassword=S3cret-passphrase)
assert_lacks "no admin job by default"          'create-admin' "${BASE[@]}"
assert_has   "admin job when enabled"           '^kind: Job' "${BASE[@]}" "${ADMIN[@]}"
if out=$(helm template rel "$CHART" --show-only templates/admin-job.yaml "${BASE[@]}" "${ADMIN[@]}" 2>&1); then
  for want in 'post-install' '- create-admin' '- "--email=ops@example.com"' 'ecommerce-cli:0\.1\.1'; do
    if grep -Eq -- "$want" <<<"$out"; then pass "admin job contains: $want"; else fail "admin job contains: $want"; fi
  done
  if grep -Eq -- 'S3cret-passphrase' <<<"$out"; then fail "admin job must not embed the password"; else pass "admin job does not embed the password"; fi
else
  fail "admin job renders (render failed: $out)"
fi
assert_has   "admin password lands in the Secret" 'ADMIN_PASSWORD: ' "${BASE[@]}" "${ADMIN[@]}"
assert_lacks "no ADMIN_PASSWORD key unless set"   'ADMIN_PASSWORD' "${BASE[@]}"
assert_fails "admin.create requires an email"     'admin\.email is required' "${BASE[@]}" --set admin.create=true --set secrets.adminPassword=x
assert_fails "admin.create requires a password"   'secrets\.adminPassword' "${BASE[@]}" --set admin.create=true --set admin.email=ops@example.com
assert_has   "admin.create ok with existingSecret" '^kind: Job' "${BASE[@]}" --set admin.create=true --set admin.email=ops@example.com --set existingSecret=mine
assert_fails "admin job needs sslmode disable"    'admin\.create requires postgres\.sslMode=disable' "${BASE[@]}" "${EXT[@]}" "${ADMIN[@]}" --set postgres.sslMode=require

# --- Schema validation of rendered manifests (when kubeconform is available) ---
if command -v kubeconform >/dev/null 2>&1; then
  SCENARIOS=(
    "default|${BASE[*]}"
    "external-db-s3|${BASE[*]} --set bundledPostgres.enabled=false --set postgres.host=db --set storage.backend=s3 --set storage.s3.bucket=b"
    "ingress-tls|${BASE[*]} --set ingress.enabled=true --set ingress.tls[0].secretName=t --set ingress.tls[0].hosts[0]=shop.example.com"
    "everything|${BASE[*]} --set mailhog.enabled=true --set seeds.enabled=true --set ingress.enabled=true --set admin.create=true --set admin.email=ops@example.com --set secrets.adminPassword=x"
  )
  for s in "${SCENARIOS[@]}"; do
    name=${s%%|*}; args=${s#*|}
    # shellcheck disable=SC2086
    set -f
    if helm template rel "$CHART" $args | kubeconform -strict -summary -ignore-missing-schemas >/dev/null; then
      set +f; pass "kubeconform: $name"
    else
      set +f; fail "kubeconform: $name"
    fi
  done
else
  echo "skip - kubeconform not installed"
fi

echo
if [ "$FAILS" -ne 0 ]; then echo "$FAILS test(s) failed"; exit 1; fi
echo "all tests passed"
