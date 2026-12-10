#!/usr/bin/env bash
#
# Render the meta resources locally -- the same three renders the platform
# Stages perform in Kargo.
#
# Helm's .Files can only read inside the chart directory, and the apps live in
# a sibling (../05_apps). So this assembles a workspace with the apps copied to
# <chart>/apps/, which is exactly what the promotion's `copy` step does before
# helm-template. Nothing is written to the repository.
#
# Repository-wide values come from ../gitops-values.yaml, shared with
# 03_meta/01_app_of_apps and 03_meta/02_kargo_meta.
#
# The private overlay is copied in too (OVERLAY_SRC, default: a gitops-private
# checkout next to this repository); without one, apps render without it.
#
# Usage: ./render.sh [out-dir]      (default: ./.render, gitignored)

set -euo pipefail

CHART_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$CHART_DIR/.." && pwd)"
APPS_DIR="$REPO_ROOT/05_apps"
SHARED_VALUES="$REPO_ROOT/gitops-values.yaml"
# Where the app tree is assembled inside the chart, declared once: it is both
# copied there and passed to the render, the same pairing 03_meta/02_kargo_meta's copy
# and helm-template steps perform.
APPS_SUBDIR="apps"
OUT="${1:-$CHART_DIR/.render}"
OVERLAY_SRC="${OVERLAY_SRC:-$REPO_ROOT/../gitops-private/overlay}"
# Where the overlay is assembled inside the chart; passed with --set like
# APPS_SUBDIR, mirroring 03_meta/02_kargo_meta's overlayDir.
OVERLAY_SUBDIR="overlay"

WS="$(mktemp -d)"
trap 'rm -rf "$WS"' EXIT

cp -r "$CHART_DIR" "$WS/chart"
rm -rf "$WS/chart/.render"
cp -r "$APPS_DIR" "$WS/chart/$APPS_SUBDIR"
[ -d "$OVERLAY_SRC" ] && cp -r "$OVERLAY_SRC" "$WS/chart/$OVERLAY_SUBDIR"

mkdir -p "$OUT"

render() {
  local name="$1" values="$2" dest="$3"
  printf '%-28s -> %s\n' "$name" "${dest#"$OUT"/}" >&2
  # The chart's own values.yaml is loaded automatically as the base, so it is
  # not passed again here -- passing it after the shared file would let a stray
  # generator default shadow a repository-wide one.
  #
  # gitops-values.yaml is referenced where it lies, NOT copied into the
  # workspace: it is read via -f rather than .Files, so it has no reason to be
  # inside the chart.
  helm template apps-generator "$WS/chart" \
    -f "$SHARED_VALUES" \
    -f "$WS/chart/$values" \
    --set "appsDir=$APPS_SUBDIR" \
    --set "overlayDir=$OVERLAY_SUBDIR" \
    > "$dest"
}

render "argo (test)"  values-argo-test.yaml "$OUT/argo-test.yaml"
render "argo (prod)"  values-argo-prod.yaml "$OUT/argo-prod.yaml"
render "kargo"        values-kargo.yaml     "$OUT/kargo.yaml"

echo >&2
for f in "$OUT"/*.yaml; do
  printf '  %-24s %3s objects\n' "$(basename "$f")" "$(grep -c '^kind:' "$f" || true)" >&2
done
