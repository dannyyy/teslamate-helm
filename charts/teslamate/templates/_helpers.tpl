{{/* ---------- Names and labels ---------- */}}

{{- define "teslamate.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 50 | trimSuffix "-" }}
{{- end }}

{{- define "teslamate.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 50 | trimSuffix "-" }}
{{- else if contains (include "teslamate.name" .) .Release.Name }}
{{- .Release.Name | trunc 50 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name (include "teslamate.name" .) | trunc 50 | trimSuffix "-" }}
{{- end }}
{{- end }}

{{/* The values of a component. Args: root, component */}}
{{- define "teslamate.valuesKey" -}}
{{- eq .component "api" | ternary "teslamateApi" .component }}
{{- end }}

{{/* Resource name of a component. Args: root, component */}}
{{- define "teslamate.componentName" -}}
{{- $cfg := index .root.Values (include "teslamate.valuesKey" .) }}
{{- if $cfg.fullnameOverride }}
{{- $cfg.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else if eq .component "teslamate" }}
{{- include "teslamate.fullname" .root }}
{{- else }}
{{- printf "%s-%s" (include "teslamate.fullname" .root) .component }}
{{- end }}
{{- end }}

{{/* Args: root, component */}}
{{- define "teslamate.selectorLabels" -}}
app.kubernetes.io/name: {{ include "teslamate.name" .root }}
app.kubernetes.io/instance: {{ .root.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{/* metadata.labels and metadata.annotations. Args: root, component, labels (list of maps), annotations (list of maps),
podLabelsOnly (leave out version labels, so that a chart update does not restart every pod) */}}
{{- define "teslamate.meta" -}}
{{- $labels := dict }}
{{- range (append (.labels | default list) .root.Values.commonLabels) }}
{{- $labels = merge $labels (. | default dict) }}
{{- end }}
{{- $own := include "teslamate.selectorLabels" . | fromYaml }}
{{- if not .podLabelsOnly }}
{{- $_ := set $own "helm.sh/chart" (printf "%s-%s" .root.Chart.Name .root.Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-") }}
{{- $_ := set $own "app.kubernetes.io/version" .root.Chart.AppVersion }}
{{- $_ := set $own "app.kubernetes.io/part-of" "teslamate" }}
{{- $_ := set $own "app.kubernetes.io/managed-by" .root.Release.Service }}
{{- end -}}
labels:
  {{- toYaml (merge $own $labels) | nindent 2 }}
{{- $annotations := dict }}
{{- range (append (.annotations | default list) .root.Values.commonAnnotations) }}
{{- $annotations = merge $annotations (. | default dict) }}
{{- end }}
{{- with $annotations }}
annotations:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end }}

{{/* Args: root, image, defaultTag */}}
{{- define "teslamate.image" -}}
{{- $registry := .root.Values.imageRegistry | default .image.registry }}
{{- $ref := .image.repository }}
{{- if $registry }}{{ $ref = printf "%s/%s" $registry $ref }}{{ end }}
{{- printf "%s:%s" $ref (.image.tag | default .defaultTag | toString) }}
{{- with .image.digest }}@{{ . }}{{ end }}
{{- end }}

{{/* Args: root, component */}}
{{- define "teslamate.serviceAccountName" -}}
{{- $sa := (index .root.Values (include "teslamate.valuesKey" .)).serviceAccount }}
{{- if $sa.create }}
{{- $sa.name | default (include "teslamate.componentName" .) }}
{{- else }}
{{- $sa.name | default "default" }}
{{- end }}
{{- end }}

{{/* ---------- Connections ---------- */}}

{{- define "teslamate.database.host" -}}
{{- if .Values.postgresql.enabled }}
{{- include "teslamate.componentName" (dict "root" . "component" "postgresql") }}
{{- else }}
{{- .Values.database.host }}
{{- end }}
{{- end }}

{{- define "teslamate.database.port" -}}
{{- .Values.postgresql.enabled | ternary .Values.postgresql.service.port .Values.database.port }}
{{- end }}

{{- define "teslamate.database.verifies" -}}
{{- if has .Values.database.sslMode (list "verify-ca" "verify-full") }}true{{ end }}
{{- end }}

{{- define "teslamate.database.caPath" -}}
/etc/teslamate/database-ca/ca.crt
{{- end }}

{{- define "teslamate.database.caVolume" -}}
{{- if include "teslamate.database.verifies" . }}
{{- $ca := .Values.database.ca }}
- name: database-ca
  {{- if $ca.existingSecret }}
  secret:
    secretName: {{ $ca.existingSecret }}
  {{- else }}
  configMap:
    name: {{ $ca.existingConfigMap | default (printf "%s-database-ca" (include "teslamate.fullname" .)) }}
  {{- end }}
    items:
      - key: {{ empty $ca.value | ternary $ca.key "ca.crt" }}
        path: ca.crt
{{- end }}
{{- end }}

{{- define "teslamate.database.caVolumeMount" -}}
{{- if include "teslamate.database.verifies" . }}
- name: database-ca
  mountPath: {{ dir (include "teslamate.database.caPath" .) }}
  readOnly: true
{{- end }}
{{- end }}

{{- define "teslamate.mqtt.host" -}}
{{- if .Values.mosquitto.enabled }}
{{- include "teslamate.componentName" (dict "root" . "component" "mosquitto") }}
{{- else }}
{{- .Values.mqtt.host }}
{{- end }}
{{- end }}

{{- define "teslamate.mqtt.port" -}}
{{- if .Values.mosquitto.enabled }}
{{- .Values.mosquitto.service.port }}
{{- else }}
{{- .Values.mqtt.port | default (.Values.mqtt.tls.enabled | ternary 8883 1883) }}
{{- end }}
{{- end }}

{{/* MQTT variables shared by TeslaMate and TeslaMateApi, as YAML map */}}
{{- define "teslamate.mqtt.env" -}}
{{- if .Values.mqtt.enabled }}
MQTT_HOST: {{ include "teslamate.mqtt.host" . | quote }}
MQTT_PORT: {{ include "teslamate.mqtt.port" . | quote }}
MQTT_TLS: {{ .Values.mqtt.tls.enabled | quote }}
{{- with .Values.mqtt.namespace }}
MQTT_NAMESPACE: {{ . | quote }}
{{- end }}
{{- else }}
DISABLE_MQTT: "true"
{{- end }}
{{- end }}

{{/* First public host name of TeslaMate */}}
{{- define "teslamate.virtualHost" -}}
{{- $cfg := .Values.teslamate }}
{{- if $cfg.virtualHost }}
{{- $cfg.virtualHost }}
{{- else if and $cfg.httpRoute.enabled $cfg.httpRoute.hostnames }}
{{- first $cfg.httpRoute.hostnames }}
{{- else if and $cfg.ingress.enabled $cfg.ingress.hosts }}
{{- (first $cfg.ingress.hosts).host }}
{{- end }}
{{- end }}
