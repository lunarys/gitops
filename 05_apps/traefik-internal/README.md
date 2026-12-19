Gateway API entry point of the internal traefik instance (`02_bootstrap/03_traefik`):

- `Gateway` with a `web` (HTTP) and a `websecure` (HTTPS) listener, both for
  `*.<suffix>`, open to routes from all namespaces
- the wildcard `Certificate` for `*.<suffix>` the HTTPS listener serves
- a catch-all `HTTPRoute` redirecting HTTP to HTTPS

Nothing is configured here directly. The app serves one httpRoute preset
(`servesPreset`, from `global.baseSettings.httpRoute.presets` in the private
overlay) and takes the Gateway's name and namespace, the suffix and the
certificate issuer from it. Apps attach their routes through the same preset,
so both sides always agree. Rendering without the overlay fails.

It is a separate app rather than part of the bootstrap traefik chart because
it needs the domain (private overlay) and cert-manager, neither of which
exists at bootstrap. The templates are shared with `traefik-external` by copy;
keep them in step.

**Known gap:** a failed renewal of the wildcard breaks every route on this
Gateway at once, and nothing alerts on it yet. cert-manager renews 30 days
before expiry; check `kubectl get certificate -A` now and then.
