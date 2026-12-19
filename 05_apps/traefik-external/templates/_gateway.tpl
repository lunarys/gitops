{{/*
The httpRoute preset named by .Values.servesPreset, validated, as YAML; empty
when servesPreset is empty. Everything the Gateway, its Certificate and the
redirect route need comes from here.

Missing values fail the render, pointing at the private overlay, unless
global.baseSettings.preview is set (CI's PR diff, which has no overlay): then
each missing value renders as a placeholder naming it, like generic-service
does, and the namespace check is skipped. The pipeline never sets preview.
*/}}
{{- define "gw-preset.preset" -}}
{{- $name := .Values.servesPreset | default "" -}}
{{- if $name -}}
  {{- $global := .Values.global | default dict -}}
  {{- $preview := dig "baseSettings" "preview" false $global -}}
  {{- $presets := dig "baseSettings" "httpRoute" "presets" dict $global -}}
  {{- if and (not $presets) (not $preview) -}}
    {{- fail "global.baseSettings.httpRoute.presets is missing: this app needs the private overlay (gitops-private/overlay/_global)" -}}
  {{- end -}}
  {{- $p := index $presets $name | default dict -}}
  {{- if and (not $p) (not $preview) -}}
    {{- fail (printf "httpRoute preset %q not found in global.baseSettings.httpRoute.presets (private overlay); set servesPreset to \"\" where this environment has no such Gateway" $name) -}}
  {{- end -}}
  {{- $g := $p.gateway | default dict -}}
  {{- $out := dict "gateway" dict -}}
  {{- range $field := list "suffix" "gateway.name" "gateway.namespace" "gateway.sectionName" "gateway.issuer" -}}
    {{- $key := trimPrefix "gateway." $field -}}
    {{- $v := ternary (index $g $key) (index $p $key) (hasPrefix "gateway." $field) -}}
    {{- if not $v -}}
      {{- if $preview -}}
        {{- $v = printf "<preview:global.baseSettings.httpRoute.presets.%s.%s>" $name $field -}}
      {{- else -}}
        {{- fail (printf "httpRoute preset %q has no %s (private overlay, gitops-private/overlay/_global)" $name $field) -}}
      {{- end -}}
    {{- end -}}
    {{- if hasPrefix "gateway." $field -}}
      {{- $_ := set $out.gateway $key $v -}}
    {{- else -}}
      {{- $_ := set $out $key $v -}}
    {{- end -}}
  {{- end -}}
  {{- if and (not $preview) (ne $out.gateway.namespace $.Release.Namespace) -}}
    {{- fail (printf "httpRoute preset %q places its Gateway in namespace %q, but this app deploys to namespace %q" $name $out.gateway.namespace $.Release.Namespace) -}}
  {{- end -}}
  {{- toYaml $out -}}
{{- end -}}
{{- end -}}
