{{/*
The httpRoute preset named by .Values.servesPreset, validated, as YAML; empty
when servesPreset is empty. Everything the Gateway, its Certificate and the
redirect route need comes from here.
*/}}
{{- define "gw-preset.preset" -}}
{{- $name := .Values.servesPreset | default "" -}}
{{- if $name -}}
  {{- $presets := dig "baseSettings" "httpRoute" "presets" dict (.Values.global | default dict) -}}
  {{- if not $presets -}}
    {{- fail "global.baseSettings.httpRoute.presets is missing: this app needs the private overlay (gitops-private/overlay/_global)" -}}
  {{- end -}}
  {{- $p := index $presets $name | default dict -}}
  {{- if not $p -}}
    {{- fail (printf "httpRoute preset %q not found in global.baseSettings.httpRoute.presets (private overlay); set servesPreset to \"\" where this environment has no such Gateway" $name) -}}
  {{- end -}}
  {{- $g := $p.gateway | default dict -}}
  {{- range $k, $v := dict "suffix" $p.suffix "gateway.name" $g.name "gateway.namespace" $g.namespace "gateway.sectionName" $g.sectionName "gateway.issuer" $g.issuer -}}
    {{- if not $v -}}
      {{- fail (printf "httpRoute preset %q has no %s (private overlay, gitops-private/overlay/_global)" $name $k) -}}
    {{- end -}}
  {{- end -}}
  {{- if ne $g.namespace $.Release.Namespace -}}
    {{- fail (printf "httpRoute preset %q places its Gateway in namespace %q, but this app deploys to namespace %q" $name $g.namespace $.Release.Namespace) -}}
  {{- end -}}
  {{- toYaml $p -}}
{{- end -}}
{{- end -}}
