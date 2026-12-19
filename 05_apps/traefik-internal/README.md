Gateway API entry point of the internal traefik instance (`02_bootstrap/03_traefik`):

- the `GatewayClass` `traefik-internal` (label `custom.gateway/instance:
  internal`, matching the instance's `labelSelector`)
- `Gateway` with a `web` (HTTP) and a `websecure` (HTTPS) listener, both for
  `*.<suffix>`, open to routes from all namespaces
- the wildcard `Certificate` for `*.<suffix>` the HTTPS listener serves
- a catch-all `HTTPRoute` redirecting HTTP to HTTPS
- an `HTTPRoute` per traefik dashboard (`dashboards`), as `<host>.<suffix>`,
  rendered into the instance's namespace (`additionalNamespaces` in
  `settings.yaml`). Both instances serve their dashboard on port 8080 only,
  through an extra ClusterIP Service; this Gateway is the only route to
  either of them. No authentication yet: the entrypoint allowlist limits
  access to the LAN and the cluster.

Nothing is configured here directly. The app serves one httpRoute preset
(`servesPreset`, from `global.baseSettings.httpRoute.presets` in the private
overlay) and takes the Gateway's name and namespace, the suffix and the
certificate issuer from it. Apps attach their routes through the same preset,
so both sides always agree. Rendering without the overlay fails.

It is a separate app rather than part of the bootstrap traefik chart because
it needs the domain (private overlay), cert-manager and the Gateway API CRDs
(`05_apps/gateway-api-crds`), none of which exist at bootstrap. On a fresh
cluster its first sync fails until `gateway-api-crds` has synced, then
succeeds on retry. The templates are shared with `traefik-external` by copy;
keep them in step.

**Known gap:** a failed renewal of the wildcard breaks every route on this
Gateway at once, and nothing alerts on it yet. cert-manager renews 30 days
before expiry; check `kubectl get certificate -A` now and then.
