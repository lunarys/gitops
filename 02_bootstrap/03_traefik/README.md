https://doc.traefik.io/traefik/middlewares/http/ipallowlist/

## Gateway API

This chart enables Traefik's Gateway API provider and renders the GatewayClass
`traefik-internal` (label `custom.gateway/instance: internal`; the provider's
`labelSelector` keeps this instance away from traefik-external's class).

The internal Gateway, its wildcard Certificate and the HTTP→HTTPS redirect
route live in `05_apps/traefik-internal`, not here: they need the domain from
the private overlay and cert-manager, neither of which exists at bootstrap.

## CRDs

This app owns two sets of CRDs (`skipCrds: false` in `settings.yaml`):

- Traefik's own (`traefik.io`), from the traefik chart's `crds/`.
- The Gateway API CRDs, standard channel, from the `gateway-crds-helm`
  dependency. On a bump, check that the Gateway API version it ships matches
  the one the traefik chart's README names.

⚠️ The Gateway API CRDs are ordinary templates without
`helm.sh/resource-policy: keep`. The bootstrap `helm upgrade --install` makes
the Helm release `traefik` their owner, so Helm deletes them — and with them
every Gateway and HTTPRoute in the cluster — on `uninstall.sh`, or when
`install.sh` is re-run after the dependency has been removed from `Chart.yaml`.
Don't run either against an existing cluster in that state.
