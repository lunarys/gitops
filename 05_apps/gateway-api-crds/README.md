The Gateway API CRDs (standard channel) for every controller in the cluster,
packaged by Envoy Gateway's `gateway-crds-helm` chart. Owned here rather than
by a controller's app: both traefik instances and cert-manager use them, and
removing them removes every Gateway and HTTPRoute.

On a chart bump, check that the Gateway API version it ships matches the one
the traefik chart's README names (both traefik instances implement it).

## Argo CD only — not installable as a Helm release

Rendered and applied by Argo CD (server-side apply). A `helm install` of this
chart fails: Helm stores the whole chart, including the disabled Envoy and
experimental CRD templates, in its release Secret — about 1.6 MiB here,
against Kubernetes' 1 MiB Secret limit. If it ever has to be applied outside
Argo (e.g. bootstrapping without Argo), use Envoy's documented way instead:

    helm template gateway-api-crds . -f values.yaml | kubectl apply --server-side -f -

The same limit is why these CRDs are not part of `02_bootstrap/03_traefik`.

## Deletion

The CRDs are ordinary templates. Deleting this Application with cascade (or
pruning them) deletes every Gateway and HTTPRoute in the cluster.
