{{- define "root.syncPolicy" -}}
syncPolicy:
  automated:
    prune: true
    selfHeal: true
  syncOptions:
    - CreateNamespace=true
    - ServerSideApply=true
  # Retries cover CRDs and webhooks that another Application installs
  retry:
    limit: 15
    # Retry the newest commit, not the one that failed
    refresh: true
    backoff:
      duration: 10s
      factor: 2
      maxDuration: 1m
{{- end }}
