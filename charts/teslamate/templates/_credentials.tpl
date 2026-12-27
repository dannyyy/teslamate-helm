{{/*
All credential blocks in use, as a YAML map: id -> {path, cfg, fields, secret, optional}.
`fields` lists all fields, `secret` the one that must not stay empty.
*/}}
{{- define "teslamate.credentials" -}}
{{- $v := .Values }}
{{- $userPass := list "username" "password" }}
{{- $all := dict
  "encryption" (dict "path" "encryption" "cfg" $v.encryption "fields" (list "key") "secret" "key")
  "database" (dict "path" "database.credentials" "cfg" $v.database.credentials "fields" $userPass "secret" "password") }}
{{- if and $v.mqtt.enabled $v.mqtt.auth }}
{{- $_ := set $all "mqtt" (dict "path" "mqtt.credentials" "cfg" $v.mqtt.credentials "fields" $userPass "secret" "password") }}
{{- end }}
{{- if $v.grafana.enabled }}
{{- $_ := set $all "grafana-admin" (dict "path" "grafana.admin" "cfg" $v.grafana.admin "fields" $userPass "secret" "password") }}
{{- if $v.grafana.databaseCredentials.enabled }}
{{- $_ := set $all "grafana-database" (dict "path" "grafana.databaseCredentials" "cfg" $v.grafana.databaseCredentials "fields" $userPass "secret" "password") }}
{{- end }}
{{- end }}
{{- if $v.teslamateApi.enabled }}
{{- $auth := $v.teslamateApi.auth }}
{{- if or $auth.token $auth.existingSecret $auth.externalSecret.enabled $v.teslamateApi.commands.enabled }}
{{- $_ := set $all "api" (dict "path" "teslamateApi.auth" "cfg" $auth "fields" (list "token") "secret" "token") }}
{{- end }}
{{- end }}
{{- toYaml $all }}
{{- end }}

{{/* Name of the Secret of a credential block. Args: root, id, cfg */}}
{{- define "teslamate.credential.secretName" -}}
{{- .cfg.existingSecret | default (printf "%s-%s" (include "teslamate.fullname" .root) .id) }}
{{- end }}

{{/*
"true" if a field comes from the values although the block uses a Secret:
its secret key is empty, or the ExternalSecret does not provide it. Args: cfg, field
*/}}
{{- define "teslamate.credential.inline" -}}
{{- $es := .cfg.externalSecret }}
{{- if not (index .cfg.secretKeys .field) }}true
{{- else if and $es.enabled (not $es.dataFrom) (not (hasKey ($es.data | default dict) .field)) }}true
{{- end }}
{{- end }}

{{/* One `env` entry for a credential field. Args: root, id, field, env */}}
{{- define "teslamate.credential.env" -}}
{{- $cred := index (include "teslamate.credentials" .root | fromYaml) .id }}
{{- if $cred }}
- name: {{ .env }}
  {{- if include "teslamate.credential.inline" (dict "cfg" $cred.cfg "field" .field) }}
  value: {{ index $cred.cfg .field | quote }}
  {{- else }}
  valueFrom:
    secretKeyRef:
      name: {{ include "teslamate.credential.secretName" (dict "root" .root "id" .id "cfg" $cred.cfg) }}
      key: {{ index $cred.cfg.secretKeys .field }}
  {{- end }}
{{- end }}
{{- end }}

{{/* Hash of the credentials the chart itself renders, to restart pods on change. Args: root, ids */}}
{{- define "teslamate.credential.checksum" -}}
{{- $all := include "teslamate.credentials" .root | fromYaml }}
{{- $used := dict }}
{{- range .ids }}
{{- with index $all . }}{{- $_ := set $used .path .cfg }}{{- end }}
{{- end }}
{{- toJson $used | sha256sum }}
{{- end }}

{{/* `spec` head of an ExternalSecret. Args: root, cfg (externalSecret block) */}}
{{- define "teslamate.externalSecret.head" -}}
{{- $defaults := .root.Values.externalSecrets }}
refreshInterval: {{ .cfg.refreshInterval | default $defaults.refreshInterval }}
secretStoreRef:
  {{- toYaml (merge (deepCopy (.cfg.secretStoreRef | default dict)) $defaults.secretStoreRef) | nindent 2 }}
{{- end }}

{{/* `data` and `dataFrom` of an ExternalSecret. Args: cred */}}
{{- define "teslamate.externalSecret.data" -}}
{{- $cfg := .cred.cfg }}
{{- with $cfg.externalSecret.data }}
data:
  {{- range $field, $ref := . }}
  - secretKey: {{ index $cfg.secretKeys $field }}
    remoteRef:
      {{- toYaml $ref | nindent 6 }}
  {{- end }}
{{- end }}
{{- with $cfg.externalSecret.dataFrom }}
dataFrom:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end }}
