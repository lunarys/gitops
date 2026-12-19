#!/bin/bash
#set -x
set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PPD="$(pwd)"

# Default values
DIRECTORY="."
ENVIRONMENT=""
DRY_RUN=false
TEMPLATE_ONLY=false
UNINSTALL=false
PREVIEW=false
OVERLAY=""

# Parse command line arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    -d|--directory)
      DIRECTORY="$2"
      shift 2
      ;;
    -e|--env|--environment)
      ENVIRONMENT="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    --experimental)
      EXPERIMENTAL_HELM_CHART=true
      echo "⚠️  Using local, experimental Helm chart version!" >&2
      shift
      ;;
    --template)
      TEMPLATE_ONLY=true
      shift
      ;;
    --overlay)
      OVERLAY="$2"
      shift 2
      ;;
    --preview)
      PREVIEW=true
      shift
      ;;
    --uninstall)
      UNINSTALL=true
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [OPTIONS]"
      echo "Options:"
      echo "  -d, --directory DIR       App directory with a Chart.yaml (default: current directory)"
      echo "  -e, --env ENVIRONMENT     Environment (test, prod, dev, etc.)"
      echo "      --dry-run             Print the helm command that would be run (don't execute)"
      echo "      --experimental        Use the local ../helm-charts checkout for every dependency it has"
      echo "      --template            Render the Helm chart templates without installing"
      echo "      --overlay DIR         Layer the private overlay (the directory holding _global/ and <app>/)"
      echo "      --preview             Render without the private overlay: missing central values become placeholders"
      echo "      --uninstall           Uninstall the Helm release"
      echo "  -h, --help                Show this help message"
      echo ""
      echo "Examples:"
      echo "  $0 --directory /path/to/app --env test"
      echo "  $0 -d ../myapp -e prod"
      echo "  $0 --env test"
      echo "  $0 --dry-run --env test"
      echo "  $0 --template --env test"
      echo "  $0 -d 05_apps/jellyfin --env prod --uninstall"
      echo "  $0 -d 05_apps/traefik-internal --env prod --overlay ../gitops-private/overlay"
      exit 0
      ;;
    *)
      echo "Unknown option: $1"
      echo "Use --help for usage information"
      exit 1
      ;;
  esac
done

# Resolved before the cd below, so a relative path means relative to the caller.
if [ -n "$OVERLAY" ]; then
  if [ ! -d "$OVERLAY" ]; then
    echo "Error: overlay directory $OVERLAY not found" >&2
    exit 1
  fi
  OVERLAY="$(realpath "$OVERLAY")"
fi

cd "$DIRECTORY"

if [ ! -f "Chart.yaml" ]; then
  echo "Error: no Chart.yaml found in $(pwd)" >&2
  exit 1
fi

# Check if environment is set, if not ask for confirmation (skip for uninstall)
if [ "$UNINSTALL" = false ] && [ -z "$ENVIRONMENT" ]; then
  echo "⚠️  No environment specified. This will install using only base values.yaml"
  echo "Available environment files in this directory:"
  for values_file in values-*.yaml; do
    if [ -f "$values_file" ]; then
      env_name=$(basename "$values_file" .yaml | sed "s/values-//")
      echo "  - $env_name (use --env $env_name)"
    fi
  done
  echo
  read -p "Continue without environment-specific values? [y/N]: " -n 1 -r
  echo
  if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Installation cancelled."
    exit 0
  fi
fi

DIRNAME="$(basename "$(pwd)")"
# Remove numeric prefix if it exists (e.g., 00_cilium -> cilium)
APPNAME="$(echo "$DIRNAME" | sed 's/^[0-9][0-9]*_//')"
#GROUPNAME="$(basename "$(dirname "$(pwd)")" | cut -d_ -f2)"

# --experimental: render against the local helm-charts checkout instead of the
# published charts. Works on a copy of the app directory, so the worktree's
# Chart.yaml, Chart.lock and charts/ stay untouched. Every dependency that exists
# locally (generic-service = the helm-charts root, any other name = charts/<name>)
# is pointed at it with file://, at the local version; the rest stay as pinned.
if [ "$EXPERIMENTAL_HELM_CHART" = true ] && [ "$UNINSTALL" = false ]; then
  helm_charts_dir="$(realpath "$SCRIPT_DIR/../../helm-charts")"
  if [ ! -f "$helm_charts_dir/Chart.yaml" ]; then
    echo "Error: --experimental needs the helm-charts repo at $helm_charts_dir" >&2
    exit 1
  fi
  helm_charts_root="$(yq '.name' "$helm_charts_dir/Chart.yaml")"
  work_dir="$(mktemp -d)"
  trap 'rm -rf "$work_dir"' EXIT
  cp -r . "$work_dir/app"
  rm -rf "$work_dir/app/charts" "$work_dir/app/Chart.lock"
  cd "$work_dir/app"
  dep_count="$(yq '.dependencies | length' Chart.yaml)"
  for ((i = 0; i < dep_count; i++)); do
    dep_name="$(yq ".dependencies[$i].name" Chart.yaml)"
    if [ "$dep_name" = "$helm_charts_root" ]; then
      dep_dir="$helm_charts_dir"
    elif [ -f "$helm_charts_dir/charts/$dep_name/Chart.yaml" ]; then
      dep_dir="$helm_charts_dir/charts/$dep_name"
    else
      continue
    fi
    DEP_REPO="file://$dep_dir" DEP_VERSION="$(yq '.version' "$dep_dir/Chart.yaml")" \
      yq -i ".dependencies[$i].repository = strenv(DEP_REPO) | .dependencies[$i].version = strenv(DEP_VERSION)" Chart.yaml
    echo "   $dep_name -> $dep_dir" >&2
  done
fi

# Values files, mirroring 04_apps_generator's discovery (templates/_scan.tpl), so a
# local render and a promotion render layer the same files in the same order:
#   values.yaml, values-<label>.part.yaml, values-<env>.yaml, values-<label>-<env>.part.yaml
# each group in byte order. A fragment whose label ends in -<environment> belongs to that
# environment only; the environment names are the generator's.
GENERATOR_ENVS="test prod"
discover_values() {
  local dir="$1" env="$2" f stem e is_env
  local LC_ALL=C
  if [ -f "$dir/values.yaml" ]; then printf '%s\n' "$dir/values.yaml"; fi
  for f in "$dir"/values-*.part.yaml; do
    [ -f "$f" ] || continue
    stem="$(basename "$f" .part.yaml)"
    stem="${stem#values-}"
    is_env=false
    for e in $GENERATOR_ENVS; do
      if [[ "$stem" == *-"$e" ]]; then is_env=true; fi
    done
    if [ "$is_env" = false ]; then printf '%s\n' "$f"; fi
  done
  [ -n "$env" ] || return 0
  if [ -f "$dir/values-$env.yaml" ]; then printf '%s\n' "$dir/values-$env.yaml"; fi
  for f in "$dir"/values-*-"$env".part.yaml; do
    if [ -f "$f" ]; then printf '%s\n' "$f"; fi
  done
}

# --overlay: layered like 04_apps_generator's Stages (templates/_kargo_stages.tpl):
# the overlay's _global, the app's own files, the overlay's <name>/ -- base before
# env within each. _global is skipped for apps with settings.yaml
# overlay.global: false; <name> is applicationName, else the directory (prefix kept).
overlay_global_files=""
overlay_app_files=""
if [ -n "$OVERLAY" ]; then
  overlay_name="$DIRNAME"
  use_global="true"
  if [ -f "settings.yaml" ]; then
    overlay_name="$(yq -r ".applicationName // \"$DIRNAME\"" settings.yaml)"
    use_global="$(yq -r '.overlay.global' settings.yaml)"
  fi
  if [ "$use_global" != "false" ]; then
    overlay_global_files="$(discover_values "$OVERLAY/_global" "$ENVIRONMENT")"
  fi
  if [ -d "$OVERLAY/$overlay_name" ]; then
    overlay_app_files="$(discover_values "$OVERLAY/$overlay_name" "$ENVIRONMENT")"
  fi
fi

# Build values file options (use relative paths since we've already cd'd into DIRECTORY)
values_file_option=""
for f in $overlay_global_files $(discover_values . "$ENVIRONMENT") $overlay_app_files; do
  values_file_option="$values_file_option -f $f"
done

if [ -n "$ENVIRONMENT" ]; then
  export KUBECONFIG="$HOME/.kube/config-$ENVIRONMENT"
fi

# Named like the generator names it: settings.yaml applicationName / namespace,
# else the directory.
RELEASE_NAME="$APPNAME"
NAMESPACE="$APPNAME"
if [ -f "settings.yaml" ]; then
  RELEASE_NAME="$(yq -r ".applicationName // \"$RELEASE_NAME\"" settings.yaml)"
  NAMESPACE="$(yq -r ".namespace // \"$RELEASE_NAME\"" settings.yaml)"
fi

# --preview: this render lacks the private overlay's _global values, so charts
# that read central settings (generic-service's ingress presets) render
# placeholders instead of failing. Skipped for apps that opt out of the overlay's
# _global (settings.yaml overlay.global: false) -- their chart rejects `global`.
if [ "$PREVIEW" = true ]; then
  overlay_global="true"
  if [ -f "settings.yaml" ]; then
    overlay_global="$(yq -r '.overlay.global' settings.yaml)"
  fi
  if [ "$overlay_global" != "false" ]; then
    values_file_option="$values_file_option --set global.baseSettings.preview=true"
  fi
fi

if [ "$UNINSTALL" = true ]; then
  if [ "$DRY_RUN" = true ]; then
    echo "Dry run mode - would execute:"
    echo "helm uninstall \"$RELEASE_NAME\" --namespace \"$NAMESPACE\""
  else
    helm uninstall "$RELEASE_NAME" --namespace "$NAMESPACE"
  fi
elif [ "$DRY_RUN" = true ]; then
  echo "Dry run mode - would execute:"
  echo "helm dependency build ."
  echo "helm upgrade --install \"$RELEASE_NAME\" . --create-namespace --namespace \"$NAMESPACE\" $values_file_option"
elif [ "$TEMPLATE_ONLY" = true ]; then
  { helm dependency build . 2>/dev/null || helm dependency update .; } >&2
  helm template "$RELEASE_NAME" . --skip-tests --namespace "$NAMESPACE" $values_file_option
else
  helm dependency build . 2>/dev/null || helm dependency update .
  helm upgrade --install "$RELEASE_NAME" . --create-namespace --namespace "$NAMESPACE" $values_file_option
fi
