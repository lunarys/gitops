https://doc.traefik.io/traefik/middlewares/http/ipallowlist/

## Gateway API

This instance runs Traefik's Gateway API provider, restricted by
`labelSelector` to GatewayClasses labelled `custom.gateway/instance: internal`
(traefik-external uses `external`). Nothing Gateway-related is rendered here,
so the bootstrap install stays independent of it:

- Gateway API CRDs: `05_apps/gateway-api-crds`
- GatewayClass `traefik-internal`, the internal Gateway, its wildcard
  Certificate and the HTTP→HTTPS redirect: `05_apps/traefik-internal`

Until the CRDs exist (fresh cluster, before Argo has synced them), the gateway
provider waits for them; the Ingress and CRD providers are unaffected.

## CRDs

`skipCrds: false` in `settings.yaml`: this app owns Traefik's own CRDs
(`traefik.io`, `hub.traefik.io`) from the traefik chart's `crds/`, so a chart
bump updates them through the normal promotion.
