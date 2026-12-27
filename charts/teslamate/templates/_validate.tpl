{{/* Fails early with a readable message instead of deploying something broken */}}
{{- define "teslamate.validate" -}}
{{- $v := .Values }}
{{- $errors := list }}
{{- if and $v.postgresql.enabled $v.database.host }}
{{- $errors = append $errors "database.host is set but postgresql.enabled is true: set postgresql.enabled=false to use an existing database, or clear database.host" }}
{{- end }}
{{- if and (not $v.postgresql.enabled) (not $v.database.host) }}
{{- $errors = append $errors "database.host is required when postgresql.enabled is false" }}
{{- end }}
{{- if and $v.postgresql.enabled (ne $v.database.sslMode "disable") }}
{{- $errors = append $errors "database.sslMode must be disable when postgresql.enabled is true: the bundled PostgreSQL has no TLS" }}
{{- end }}
{{- $caSources := compact (list $v.database.ca.value $v.database.ca.existingSecret $v.database.ca.existingConfigMap) }}
{{- if and (include "teslamate.database.verifies" .) (ne (len $caSources) 1) }}
{{- $errors = append $errors (printf "database.sslMode=%s needs exactly one of database.ca.value, database.ca.existingSecret, database.ca.existingConfigMap" $v.database.sslMode) }}
{{- end }}
{{- if $v.mqtt.enabled }}
{{- if and $v.mosquitto.enabled $v.mqtt.host }}
{{- $errors = append $errors "mqtt.host is set but mosquitto.enabled is true: set mosquitto.enabled=false to use an existing broker, or clear mqtt.host" }}
{{- end }}
{{- if and (not $v.mosquitto.enabled) (not $v.mqtt.host) }}
{{- $errors = append $errors "mqtt.host is required when mosquitto.enabled is false (or set mqtt.enabled=false)" }}
{{- end }}
{{- if and $v.mosquitto.enabled $v.mqtt.tls.enabled }}
{{- $errors = append $errors "mqtt.tls.enabled is not supported with the bundled Mosquitto" }}
{{- end }}
{{- end }}
{{- range $id, $cred := include "teslamate.credentials" . | fromYaml }}
{{- $cfg := $cred.cfg }}
{{- $sources := compact (list (index $cfg $cred.secret) $cfg.existingSecret ($cfg.externalSecret.enabled | ternary "x" "")) }}
{{- if ne (len $sources) 1 }}
{{- $errors = append $errors (printf "%s needs exactly one source, found %d: %s.%s, %s.existingSecret or %s.externalSecret.enabled" $cred.path (len $sources) $cred.path $cred.secret $cred.path $cred.path) }}
{{- end }}
{{- if not (index $cfg.secretKeys $cred.secret) }}
{{- $errors = append $errors (printf "%s.secretKeys.%s must not be empty" $cred.path $cred.secret) }}
{{- end }}
{{- if $cfg.externalSecret.enabled }}
{{- $es := $cfg.externalSecret }}
{{- if not (or (dig "name" "" ($es.secretStoreRef | default dict)) $v.externalSecrets.secretStoreRef.name) }}
{{- $errors = append $errors (printf "%s.externalSecret needs a store: set externalSecrets.secretStoreRef.name" $cred.path) }}
{{- end }}
{{- if not (or $es.dataFrom (hasKey ($es.data | default dict) $cred.secret)) }}
{{- $errors = append $errors (printf "%s.externalSecret needs data.%s or dataFrom" $cred.path $cred.secret) }}
{{- end }}
{{- range $field, $_ := $es.data }}
{{- if not (index $cfg.secretKeys $field) }}
{{- $errors = append $errors (printf "%s.externalSecret.data.%s has no matching %s.secretKeys.%s" $cred.path $field $cred.path $field) }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
{{- $token := $v.teslamateApi.auth.token }}
{{- if and $v.teslamateApi.enabled $token (lt (len $token) 32) }}
{{- $errors = append $errors "teslamateApi.auth.token must have at least 32 characters" }}
{{- end }}
{{- if and $v.teslamateApi.enabled (regexMatch `[\s'\\]` ($v.database.credentials.password | toString)) }}
{{- $errors = append $errors "database.credentials.password must not contain whitespace, single quotes or backslashes: TeslaMateApi cannot connect with them" }}
{{- end }}
{{- range $key := list "teslamate" "teslamateApi" "grafana" }}
{{- $cfg := index $v $key }}
{{- if or (eq $key "teslamate") $cfg.enabled }}
{{- if and $cfg.httpRoute.enabled (not $cfg.httpRoute.parentRefs) }}
{{- $errors = append $errors (printf "%s.httpRoute.parentRefs is required when the HTTPRoute is enabled" $key) }}
{{- end }}
{{- if and $cfg.ingress.enabled (not $cfg.ingress.hosts) }}
{{- $errors = append $errors (printf "%s.ingress.hosts is required when the Ingress is enabled" $key) }}
{{- end }}
{{- end }}
{{- end }}
{{- if and $v.dashboards.enabled $v.dashboards.datasource.enabled }}
{{- $ds := $v.dashboards.datasource }}
{{- if and (eq $v.dashboards.provisioner "sidecar") $v.database.credentials.existingSecret (not $ds.passwordEnv) }}
{{- $errors = append $errors "dashboards.datasource.passwordEnv is required: the chart cannot read the password from database.credentials.existingSecret (or set dashboards.datasource.enabled=false)" }}
{{- end }}
{{- if and (has ($ds.sslMode | default $v.database.sslMode) (list "verify-ca" "verify-full")) (not $v.database.ca.value) }}
{{- $errors = append $errors "dashboards.datasource with verify-ca or verify-full needs the certificate in database.ca.value; otherwise set dashboards.datasource.sslMode=require" }}
{{- end }}
{{- end }}
{{- if $errors }}
{{- fail (printf "\n\nInvalid values:\n  - %s\n" (join "\n  - " $errors)) }}
{{- end }}
{{- end }}
