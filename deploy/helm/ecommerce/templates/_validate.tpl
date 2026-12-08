{{/* Cross-field guards; filled in by Task 5. Included from configmap.yaml. */}}
{{- define "ecommerce.validate" -}}
{{- if and (include "ecommerce.isProd" .) (not .Values.config.baseURL) }}
{{- fail "config.baseURL is required when config.env is prod/production (e.g. https://shop.example.com)" }}
{{- end }}
{{- if and (not .Values.bundledPostgres.enabled) (not .Values.postgres.host) }}
{{- fail "postgres.host is required when bundledPostgres.enabled=false" }}
{{- end }}
{{- if and (eq .Values.storage.backend "s3") (not .Values.storage.s3.bucket) }}
{{- fail "storage.s3.bucket is required when storage.backend=s3" }}
{{- end }}
{{- if and (eq .Values.payment.gateway "stripe") (include "ecommerce.isProd" .) (not .Values.existingSecret) }}
{{- if not (and .Values.secrets.stripeSecretKey .Values.secrets.stripeWebhookSecret) }}
{{- fail "payment.gateway=stripe in prod requires secrets.stripeSecretKey and secrets.stripeWebhookSecret (or existingSecret)" }}
{{- end }}
{{- end }}
{{- if and .Values.seeds.enabled (ne .Values.postgres.sslMode "disable") }}
{{- fail "seeds.enabled requires postgres.sslMode=disable (the CLI image connects without TLS)" }}
{{- end }}
{{- if .Values.admin.create }}
{{- if not .Values.admin.email }}
{{- fail "admin.email is required when admin.create=true" }}
{{- end }}
{{- if and (not .Values.secrets.adminPassword) (not .Values.existingSecret) }}
{{- fail "admin.create=true requires secrets.adminPassword (or an ADMIN_PASSWORD key in existingSecret)" }}
{{- end }}
{{- if ne .Values.postgres.sslMode "disable" }}
{{- fail "admin.create requires postgres.sslMode=disable (the CLI image connects without TLS)" }}
{{- end }}
{{- end }}
{{- if and (gt (int .Values.replicaCount) 1) (include "ecommerce.persistUploads" .) (eq .Values.storage.persistence.accessMode "ReadWriteOnce") }}
{{- fail "replicaCount > 1 with disk storage needs storage.persistence.accessMode=ReadWriteMany, or use storage.backend=s3" }}
{{- end }}
{{- end }}
