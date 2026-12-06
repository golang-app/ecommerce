{{- define "ecommerce.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "ecommerce.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "ecommerce.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* Usage: include "ecommerce.selectorLabels" (dict "ctx" . "component" "web") */}}
{{- define "ecommerce.selectorLabels" -}}
app.kubernetes.io/name: {{ include "ecommerce.name" .ctx }}
app.kubernetes.io/instance: {{ .ctx.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{- define "ecommerce.labels" -}}
helm.sh/chart: {{ include "ecommerce.chart" .ctx }}
{{ include "ecommerce.selectorLabels" . }}
app.kubernetes.io/version: {{ .ctx.Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .ctx.Release.Service }}
{{- end }}

{{- define "ecommerce.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "ecommerce.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{- define "ecommerce.secretName" -}}
{{- default (include "ecommerce.fullname" .) .Values.existingSecret }}
{{- end }}

{{- define "ecommerce.image" -}}
{{- printf "%s:%s" .Values.image.repository (default .Chart.AppVersion .Values.image.tag) }}
{{- end }}

{{- define "ecommerce.migrationsImage" -}}
{{- printf "%s:%s" .Values.migrations.image.repository (default .Chart.AppVersion .Values.migrations.image.tag) }}
{{- end }}

{{- define "ecommerce.cliImage" -}}
{{- printf "%s:%s" .Values.seeds.image.repository (default .Chart.AppVersion .Values.seeds.image.tag) }}
{{- end }}

{{- define "ecommerce.postgresHost" -}}
{{- if .Values.bundledPostgres.enabled }}
{{- printf "%s-postgres" (include "ecommerce.fullname" . | trunc 54 | trimSuffix "-") }}
{{- else }}
{{- .Values.postgres.host }}
{{- end }}
{{- end }}

{{- define "ecommerce.mailhogName" -}}
{{- printf "%s-mailhog" (include "ecommerce.fullname" . | trunc 54 | trimSuffix "-") }}
{{- end }}

{{- define "ecommerce.smtpHost" -}}
{{- if .Values.smtp.host }}
{{- .Values.smtp.host }}
{{- else if .Values.mailhog.enabled }}
{{- printf "%s:1025" (include "ecommerce.mailhogName" .) }}
{{- end }}
{{- end }}

{{- define "ecommerce.isProd" -}}
{{- if or (eq .Values.config.env "prod") (eq .Values.config.env "production") }}true{{- end }}
{{- end }}

{{- define "ecommerce.baseURL" -}}
{{- if .Values.config.baseURL }}
{{- .Values.config.baseURL }}
{{- else }}
{{- "http://localhost:8080" }}
{{- end }}
{{- end }}

{{- define "ecommerce.cookieSecure" -}}
{{- if kindIs "string" .Values.config.cookieSecure }}
{{- if and .Values.ingress.enabled .Values.ingress.tls }}true{{ else }}false{{ end }}
{{- else }}
{{- .Values.config.cookieSecure }}
{{- end }}
{{- end }}

{{- define "ecommerce.persistUploads" -}}
{{- if and (eq .Values.storage.backend "disk") .Values.storage.persistence.enabled }}true{{- end }}
{{- end }}

{{- define "ecommerce.uploadsClaimName" -}}
{{- default (printf "%s-uploads" (include "ecommerce.fullname" . | trunc 55 | trimSuffix "-")) .Values.storage.persistence.existingClaim }}
{{- end }}

{{/* envFrom shared by the web container, migrate initContainer and seeds Job */}}
{{- define "ecommerce.envFrom" -}}
- configMapRef:
    name: {{ include "ecommerce.fullname" . }}
- secretRef:
    name: {{ include "ecommerce.secretName" . }}
{{- end }}
