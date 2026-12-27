{{/*
Shared building blocks. All take: root, component; the values are looked up from these.
*/}}

{{/*
Pod template. Further args:
  env, configMaps (names for envFrom), ports, volumes, volumeMounts, initContainers (YAML strings)
  command, args (lists), checksums (map), defaultTag
*/}}
{{- define "teslamate.podTemplate" -}}
{{- $root := .root }}
{{- $cfg := index $root.Values (include "teslamate.valuesKey" .) -}}
metadata:
  {{- include "teslamate.meta" (dict "podLabelsOnly" true "root" $root "component" .component "labels" (list $cfg.podLabels) "annotations" (list $cfg.podAnnotations .checksums)) | nindent 2 }}
spec:
  serviceAccountName: {{ include "teslamate.serviceAccountName" . }}
  automountServiceAccountToken: {{ $cfg.serviceAccount.automountToken }}
  # Service links would inject e.g. TESLAMATE_PORT=tcp://..., which TeslaMateApi reads as its own setting.
  enableServiceLinks: false
  {{- with $root.Values.imagePullSecrets }}
  imagePullSecrets:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  securityContext:
    {{- toYaml $cfg.podSecurityContext | nindent 4 }}
  terminationGracePeriodSeconds: {{ $cfg.terminationGracePeriodSeconds }}
  {{- with $cfg.priorityClassName }}
  priorityClassName: {{ . }}
  {{- end }}
  {{- with $cfg.runtimeClassName }}
  runtimeClassName: {{ . }}
  {{- end }}
  {{- range $key := list "nodeSelector" "tolerations" "affinity" "topologySpreadConstraints" "hostAliases" "dnsConfig" }}
  {{- with index $cfg $key }}
  {{ $key }}:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- end }}
  {{- if or .initContainers $cfg.initContainers }}
  initContainers:
    {{- with .initContainers }}
    {{- . | trim | nindent 4 }}
    {{- end }}
    {{- with $cfg.initContainers }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
  {{- end }}
  containers:
    - name: {{ .component }}
      image: {{ include "teslamate.image" (dict "root" $root "image" $cfg.image "defaultTag" .defaultTag) }}
      imagePullPolicy: {{ $cfg.image.pullPolicy }}
      {{- with .command }}
      command:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .args }}
      args:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      securityContext:
        {{- toYaml $cfg.securityContext | nindent 8 }}
      {{- if or .configMaps $cfg.extraEnvFrom }}
      envFrom:
        {{- range .configMaps }}
        - configMapRef:
            name: {{ . }}
        {{- end }}
        {{- with $cfg.extraEnvFrom }}
        {{- toYaml . | nindent 8 }}
        {{- end }}
      {{- end }}
      {{- if or (trim (.env | default "")) $cfg.extraEnv }}
      env:
        {{- with trim (.env | default "") }}
        {{- . | nindent 8 }}
        {{- end }}
        {{- with $cfg.extraEnv }}
        {{- toYaml . | nindent 8 }}
        {{- end }}
      {{- end }}
      ports:
        {{- .ports | trim | nindent 8 }}
      {{- range $key := list "startupProbe" "livenessProbe" "readinessProbe" "resources" }}
      {{- with index $cfg $key }}
      {{ $key }}:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- end }}
      volumeMounts:
        {{- .volumeMounts | trim | nindent 8 }}
        {{- with $cfg.extraVolumeMounts }}
        {{- toYaml . | nindent 8 }}
        {{- end }}
    {{- with $cfg.sidecars }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
  volumes:
    {{- .volumes | trim | nindent 4 }}
    {{- with $cfg.extraVolumes }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
{{- end }}

{{- define "teslamate.workloadMeta" -}}
{{- $cfg := index .root.Values (include "teslamate.valuesKey" .) -}}
metadata:
  name: {{ include "teslamate.componentName" . }}
  namespace: {{ .root.Release.Namespace }}
  {{- include "teslamate.meta" (dict "root" .root "component" .component "labels" (list $cfg.labels) "annotations" (list $cfg.annotations)) | nindent 2 }}
{{- end }}

{{/* ServiceAccount, Service, Ingress, HTTPRoute, PDB. Further args: portName, targetPort */}}
{{- define "teslamate.commonResources" -}}
{{- $root := .root }}
{{- $cfg := index $root.Values (include "teslamate.valuesKey" .) }}
{{- $name := include "teslamate.componentName" . }}
{{- if $cfg.serviceAccount.create }}
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: {{ include "teslamate.serviceAccountName" . }}
  namespace: {{ $root.Release.Namespace }}
  {{- include "teslamate.meta" (dict "root" $root "component" .component "annotations" (list $cfg.serviceAccount.annotations)) | nindent 2 }}
automountServiceAccountToken: {{ $cfg.serviceAccount.automountToken }}
{{- end }}
{{- $svc := $cfg.service }}
---
apiVersion: v1
kind: Service
metadata:
  name: {{ $name }}
  namespace: {{ $root.Release.Namespace }}
  {{- include "teslamate.meta" (dict "root" $root "component" .component "labels" (list $svc.labels) "annotations" (list $svc.annotations)) | nindent 2 }}
spec:
  type: {{ $svc.type }}
  {{- range $key := list "clusterIP" "loadBalancerClass" "externalTrafficPolicy" }}
  {{- with index $svc $key }}
  {{ $key }}: {{ . }}
  {{- end }}
  {{- end }}
  {{- with $svc.loadBalancerSourceRanges }}
  loadBalancerSourceRanges:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  selector:
    {{- include "teslamate.selectorLabels" . | nindent 4 }}
  ports:
    - name: {{ .portName }}
      port: {{ $svc.port }}
      targetPort: {{ .portName }}
      protocol: TCP
      {{- with $svc.nodePort }}
      nodePort: {{ . }}
      {{- end }}
    {{- with $svc.extraPorts }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
{{- if and $cfg.ingress $cfg.ingress.enabled }}
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: {{ $name }}
  namespace: {{ $root.Release.Namespace }}
  {{- include "teslamate.meta" (dict "root" $root "component" .component "labels" (list $cfg.ingress.labels) "annotations" (list $cfg.ingress.annotations)) | nindent 2 }}
spec:
  {{- with $cfg.ingress.className }}
  ingressClassName: {{ . }}
  {{- end }}
  {{- with $cfg.ingress.tls }}
  tls:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  rules:
    {{- range $cfg.ingress.hosts }}
    - host: {{ .host | quote }}
      http:
        paths:
          {{- range (.paths | default (list (dict "path" "/"))) }}
          - path: {{ .path }}
            pathType: {{ .pathType | default "Prefix" }}
            backend:
              service:
                name: {{ $name }}
                port:
                  name: http
          {{- end }}
    {{- end }}
{{- end }}
{{- if and $cfg.httpRoute $cfg.httpRoute.enabled }}
{{- $route := $cfg.httpRoute }}
---
apiVersion: {{ $route.apiVersion }}
kind: HTTPRoute
metadata:
  name: {{ $name }}
  namespace: {{ $root.Release.Namespace }}
  {{- include "teslamate.meta" (dict "root" $root "component" .component "labels" (list $route.labels) "annotations" (list $route.annotations)) | nindent 2 }}
spec:
  parentRefs:
    {{- toYaml $route.parentRefs | nindent 4 }}
  {{- with $route.hostnames }}
  hostnames:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  rules:
    {{- with $route.additionalRules }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
    - backendRefs:
        - name: {{ $name }}
          port: {{ $svc.port }}
      {{- range $key := list "matches" "filters" "timeouts" }}
      {{- with index $route $key }}
      {{ $key }}:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- end }}
{{- end }}
{{- if and $cfg.podDisruptionBudget $cfg.podDisruptionBudget.enabled }}
---
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: {{ $name }}
  namespace: {{ $root.Release.Namespace }}
  {{- include "teslamate.meta" . | nindent 2 }}
spec:
  {{- if not (kindIs "invalid" $cfg.podDisruptionBudget.minAvailable) }}
  minAvailable: {{ $cfg.podDisruptionBudget.minAvailable }}
  {{- else }}
  maxUnavailable: {{ $cfg.podDisruptionBudget.maxUnavailable }}
  {{- end }}
  selector:
    matchLabels:
      {{- include "teslamate.selectorLabels" . | nindent 6 }}
{{- end }}
{{- end }}

{{/* PersistentVolumeClaim. Args: root, component, name, cfg (persistence block) */}}
{{- define "teslamate.pvc" -}}
{{- if and .cfg.enabled (not .cfg.existingClaim) }}
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: {{ .name }}
  namespace: {{ .root.Release.Namespace }}
  {{- $keep := .cfg.retain | ternary (dict "helm.sh/resource-policy" "keep") dict }}
  {{- include "teslamate.meta" (dict "root" .root "component" .component "labels" (list .cfg.labels) "annotations" (list $keep .cfg.annotations)) | nindent 2 }}
spec:
  accessModes:
    {{- toYaml .cfg.accessModes | nindent 4 }}
  {{- with .cfg.storageClass }}
  storageClassName: {{ eq . "-" | ternary "" . | quote }}
  {{- end }}
  {{- with .cfg.volumeName }}
  volumeName: {{ . }}
  {{- end }}
  resources:
    requests:
      storage: {{ .cfg.size }}
{{- end }}
{{- end }}

{{/* Volume for a persistence block, an emptyDir if disabled. Args: volume, name, cfg */}}
{{- define "teslamate.persistentVolume" }}
- name: {{ .volume }}
  {{- if .cfg.enabled }}
  persistentVolumeClaim:
    claimName: {{ .cfg.existingClaim | default .name }}
  {{- else }}
  emptyDir: {}
  {{- end }}
{{- end }}

{{/* ---------- NetworkPolicy ---------- */}}

{{/* Peer for the pods of a component. Args: root, component */}}
{{- define "teslamate.np.peer" -}}
- podSelector:
    matchLabels:
      {{- include "teslamate.selectorLabels" . | nindent 6 }}
{{- end }}

{{/* Egress rules for DNS and the chosen targets. Args: root, targets (database, mqtt, teslamate, https) */}}
{{- define "teslamate.np.egress" -}}
{{- $v := .root.Values }}
- ports:
    - {port: 53, protocol: UDP}
    - {port: 53, protocol: TCP}
{{- if has "database" .targets }}
{{- if $v.postgresql.enabled }}
- to:
    {{- include "teslamate.np.peer" (dict "root" .root "component" "postgresql") | nindent 4 }}
  ports:
    - {port: 5432, protocol: TCP}
{{- else }}
- ports:
    - {port: {{ $v.database.port }}, protocol: TCP}
  {{- with $v.networkPolicy.databasePeers }}
  to:
    {{- toYaml . | nindent 4 }}
  {{- end }}
{{- end }}
{{- end }}
{{- if and (has "mqtt" .targets) $v.mqtt.enabled }}
{{- if $v.mosquitto.enabled }}
- to:
    {{- include "teslamate.np.peer" (dict "root" .root "component" "mosquitto") | nindent 4 }}
  ports:
    - {port: 1883, protocol: TCP}
{{- else }}
- ports:
    - {port: {{ include "teslamate.mqtt.port" .root }}, protocol: TCP}
  {{- with $v.networkPolicy.mqttPeers }}
  to:
    {{- toYaml . | nindent 4 }}
  {{- end }}
{{- end }}
{{- end }}
{{- if has "teslamate" .targets }}
- to:
    {{- include "teslamate.np.peer" (dict "root" .root "component" "teslamate") | nindent 4 }}
  ports:
    - {port: 4000, protocol: TCP}
{{- end }}
{{- if has "https" .targets }}
- ports:
    - {port: 443, protocol: TCP}
{{- end }}
{{- end }}

{{/*
NetworkPolicy. Further args: port (container port), egress (YAML string),
clients (component names allowed in; without it the port is open to `ingressFrom` or everyone)
*/}}
{{- define "teslamate.networkPolicy" -}}
{{- $root := .root }}
{{- $cfg := index $root.Values (include "teslamate.valuesKey" .) }}
{{- if $root.Values.networkPolicy.enabled }}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {{ include "teslamate.componentName" . }}
  namespace: {{ $root.Release.Namespace }}
  {{- include "teslamate.meta" . | nindent 2 }}
spec:
  podSelector:
    matchLabels:
      {{- include "teslamate.selectorLabels" . | nindent 6 }}
  policyTypes:
    - Ingress
    {{- if $root.Values.networkPolicy.restrictEgress }}
    - Egress
    {{- end }}
  ingress:
    - ports:
        - {port: {{ .port }}, protocol: TCP}
      {{- if .clients }}
      from:
        {{- range (append .clients "test") }}
        {{- include "teslamate.np.peer" (dict "root" $root "component" .) | nindent 8 }}
        {{- end }}
      {{- else if $cfg.networkPolicy.ingressFrom }}
      from:
        {{- toYaml $cfg.networkPolicy.ingressFrom | nindent 8 }}
        {{- range (eq .component "teslamate" | ternary (list "api" "test") (list "test")) }}
        {{- include "teslamate.np.peer" (dict "root" $root "component" .) | nindent 8 }}
        {{- end }}
      {{- end }}
    {{- with $cfg.networkPolicy.extraIngress }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
  {{- if $root.Values.networkPolicy.restrictEgress }}
  {{- if or (trim (.egress | default "")) $cfg.networkPolicy.extraEgress }}
  egress:
    {{- with trim (.egress | default "") }}
    {{- . | nindent 4 }}
    {{- end }}
    {{- with $cfg.networkPolicy.extraEgress }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
  {{- else }}
  egress: []
  {{- end }}
  {{- end }}
{{- end }}
{{- end }}
