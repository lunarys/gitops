{{- /*
  Where the rendered tree lands. Same helper as 04_apps_generator's
  apps-generator.renderedRepo.
*/ -}}
{{- define "app-of-apps.renderedRepo" -}}
{{ (required "renderedRepo must be set (gitops-values.yaml)" .Values.renderedRepo) }}
{{- end }}

{{- /*
  A meta branch in renderedRepo, named after the Application reading it:
  <env>/<meta segment>/<name>. Must match 02_kargo_meta's apps-kargo.metaBranch,
  which builds the branch the Stage writes. Takes (dict "root" $ "name" <name>).
*/ -}}
{{- define "app-of-apps.metaBranch" -}}
{{ .root.Values.environment }}/{{ .root.Values.renderedBranchSegments.meta }}/{{ .name }}
{{- end }}
