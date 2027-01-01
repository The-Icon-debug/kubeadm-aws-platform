
#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
APPLICATION_FILE="${SCRIPT_DIR}/application.yaml"

KUBECONFIG_PATH=""
KUBE_CONTEXT=""

usage() {
    cat <<EOF
Usage: $(basename "$0") --context CONTEXT [OPTIONS]

Apply the user-app Argo CD Application manifest.

Options:
  --context NAME          Kubernetes context to use (required)
  --kubeconfig PATH       Path to kubeconfig file (optional)
  -h, --help              Display this help message

Examples:
  $(basename "$0") --context kubernetes-admin@kubernetes

  $(basename "$0") \\
    --kubeconfig ~/.kube/cka-config \\
    --context kubernetes-admin@kubernetes
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --context)
            [[ $# -ge 2 ]] || { echo "ERROR: --context requires a value." >&2; exit 1; }
            KUBE_CONTEXT="$2"
            shift 2
            ;;
        --kubeconfig)
            [[ $# -ge 2 ]] || { echo "ERROR: --kubeconfig requires a path." >&2; exit 1; }
            KUBECONFIG_PATH="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "ERROR: Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ -z "$KUBE_CONTEXT" ]]; then
    echo "ERROR: --context is required." >&2
    usage >&2
    exit 1
fi

if ! command -v kubectl >/dev/null 2>&1; then
    echo "ERROR: kubectl is required but was not found." >&2
    exit 1
fi

if [[ ! -f "$APPLICATION_FILE" ]]; then
    echo "ERROR: Application manifest not found: $APPLICATION_FILE" >&2
    exit 1
fi

KUBECTL=(kubectl --context "$KUBE_CONTEXT")

if [[ -n "$KUBECONFIG_PATH" ]]; then
    KUBECONFIG_PATH="${KUBECONFIG_PATH/#\~/$HOME}"

    if [[ ! -f "$KUBECONFIG_PATH" ]]; then
        echo "ERROR: Kubeconfig file not found: $KUBECONFIG_PATH" >&2
        exit 1
    fi

    KUBECTL+=(--kubeconfig "$KUBECONFIG_PATH")
fi

echo "Applying Argo CD Application..."
"${KUBECTL[@]}" apply -f "$APPLICATION_FILE"
