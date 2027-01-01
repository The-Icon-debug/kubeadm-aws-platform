
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# Argo CD Installation
#
# Installs Argo CD into an EXISTING Kubernetes cluster.
#
# Does NOT:
#   - Create or configure a Kubernetes cluster.
#   - Install Docker, kind, kubeadm or a CNI.
#   - Change the active kubectl context.
#   - Configure ingress, external access or TLS.
#   - Deploy application workloads.
#
# Supports:
#   - Standard installation (local lab)
#   - HA installation (production-oriented clusters)
#
# Example:
#   ./install-argocd.sh \
#       --context kubernetes-admin@kubernetes \
#       --kubeconfig "$HOME/.kube/cka-config" \
#       --argocd-version v3.4.4 \
#       --profile standard
#
# ============================================================


# ------------------------------------------------------------
# Defaults
# ------------------------------------------------------------

ARGOCD_VERSION="v3.4.4"
ARGOCD_NAMESPACE="argocd"
INSTALL_PROFILE="standard"

KUBECONFIG_FILE=""
KUBE_CONTEXT=""

INSTALL_TIMEOUT="600s"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

TEMP_DIR=""


# ------------------------------------------------------------
# Colours
# ------------------------------------------------------------

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'


# ------------------------------------------------------------
# Logging
# ------------------------------------------------------------

info() {
    printf '%b[INFO]%b %s\n' "$BLUE" "$NC" "$*"
}

success() {
    printf '%b[SUCCESS]%b %s\n' "$GREEN" "$NC" "$*"
}

warning() {
    printf '%b[WARNING]%b %s\n' "$YELLOW" "$NC" "$*"
}

error() {
    printf '%b[ERROR]%b %s\n' "$RED" "$NC" "$*" >&2
}


# ------------------------------------------------------------
# Usage
# ------------------------------------------------------------

usage() {
    cat <<EOF

Argo CD Installation

Usage:
    $0 --context NAME [OPTIONS]

Required:

    --context NAME
        Kubernetes context to install Argo CD into.

Options:

    --kubeconfig PATH
        Path to the kubeconfig file.

        Default:
            kubectl's configured kubeconfig.

    --argocd-version VERSION
        Argo CD release version.

        Default:
            ${ARGOCD_VERSION}

    --argocd-namespace NAME
        Kubernetes namespace for Argo CD.

        Default:
            ${ARGOCD_NAMESPACE}

    --profile PROFILE
        Installation profile: standard or ha.

        Default:
            ${INSTALL_PROFILE}

    --help
        Display this help message.

Examples:

    # Local kubeadm lab
    $0 \\
        --context kubernetes-admin@kubernetes \\
        --kubeconfig "$HOME/.kube/cka-config" \\
        --profile standard

    # Future AWS cluster
    $0 \\
        --context my-aws-cluster \\
        --kubeconfig "$HOME/.kube/aws-config" \\
        --profile ha

EOF
}


# ------------------------------------------------------------
# Argument parsing
# ------------------------------------------------------------

require_value() {
    local option="$1"

    if [[ $# -lt 2 || -z "${2:-}" || "$2" == --* ]]; then
        error "Missing value for ${option}."
        exit 1
    fi
}

parse_args() {

    while [[ $# -gt 0 ]]; do

        case "$1" in

            --context)
                require_value "$@"
                KUBE_CONTEXT="$2"
                shift 2
                ;;

            --kubeconfig)
                require_value "$@"
                KUBECONFIG_FILE="$2"
                shift 2
                ;;

            --argocd-version)
                require_value "$@"
                ARGOCD_VERSION="$2"
                shift 2
                ;;

            --argocd-namespace)
                require_value "$@"
                ARGOCD_NAMESPACE="$2"
                shift 2
                ;;

            --profile)
                require_value "$@"
                INSTALL_PROFILE="$2"
                shift 2
                ;;

            --help|-h)
                usage
                exit 0
                ;;

            *)
                error "Unknown argument: $1"
                echo
                usage
                exit 1
                ;;

        esac

    done
}


# ------------------------------------------------------------
# Cleanup
# ------------------------------------------------------------

cleanup() {

    if [[ -n "${TEMP_DIR}" && -d "${TEMP_DIR}" ]]; then
        rm -rf -- "${TEMP_DIR}"
    fi
}

trap cleanup EXIT


# ------------------------------------------------------------
# Configuration validation
# ------------------------------------------------------------

validate_configuration() {

    if [[ -z "${KUBE_CONTEXT}" ]]; then
        error "A Kubernetes context must be supplied using --context."
        exit 1
    fi

    if [[ ! "${ARGOCD_VERSION}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        error "Invalid Argo CD version: ${ARGOCD_VERSION}"
        error "Expected a version such as v3.4.4."
        exit 1
    fi

    if [[ ! "${ARGOCD_NAMESPACE}" =~ ^[a-z0-9]([-a-z0-9]*[a-z0-9])?$ ]]; then
        error "Invalid Kubernetes namespace: ${ARGOCD_NAMESPACE}"
        exit 1
    fi

    case "${INSTALL_PROFILE}" in
        standard|ha)
            ;;
        *)
            error "Invalid installation profile: ${INSTALL_PROFILE}"
            error "Supported profiles: standard, ha."
            exit 1
            ;;
    esac

    if [[ -n "${KUBECONFIG_FILE}" && ! -f "${KUBECONFIG_FILE}" ]]; then
        error "Kubeconfig file does not exist: ${KUBECONFIG_FILE}"
        exit 1
    fi
}


# ------------------------------------------------------------
# kubectl command wrapper
# ------------------------------------------------------------

KUBECTL_ARGS=()

kubectl_cmd() {
    kubectl "${KUBECTL_ARGS[@]}" "$@"
}


# ------------------------------------------------------------
# Prerequisites
# ------------------------------------------------------------

check_command() {

    local command_name="$1"

    if ! command -v "${command_name}" >/dev/null 2>&1; then
        error "Required command '${command_name}' was not found."
        return 1
    fi

    info "Found ${command_name}: $(command -v "${command_name}")"
}


check_prerequisites() {

    info "Checking required tools..."

    check_command kubectl
    check_command curl

    echo

    info "kubectl version:"
    kubectl version --client

    echo

    info "curl version:"
    curl --version | head -1

    echo
}


# ------------------------------------------------------------
# Kubernetes context validation
# ------------------------------------------------------------

configure_kubectl() {

    if [[ -n "${KUBECONFIG_FILE}" ]]; then
        KUBECTL_ARGS+=(--kubeconfig "${KUBECONFIG_FILE}")
    fi

    KUBECTL_ARGS+=(--context "${KUBE_CONTEXT}")

    info "Validating Kubernetes context..."

    local available_contexts

    available_contexts="$(
        kubectl_cmd config get-contexts -o name
    )"

    if ! grep -Fxq -- "${KUBE_CONTEXT}" <<< "${available_contexts}"; then
        error "Context '${KUBE_CONTEXT}' was not found."
        error "Available contexts:"
        printf '%s\n' "${available_contexts}" >&2
        return 1
    fi

    success "Kubernetes context found: ${KUBE_CONTEXT}"

    info "Checking Kubernetes API connectivity..."

    if ! kubectl_cmd cluster-info; then
        error "Unable to communicate with the Kubernetes API."
        return 1
    fi

    success "Kubernetes API is reachable."

    echo

    info "Target cluster nodes:"
    kubectl_cmd get nodes -o wide

    echo
}


# ------------------------------------------------------------
# Manifest preparation
# ------------------------------------------------------------

prepare_manifest() {

    local manifest_path

    case "${INSTALL_PROFILE}" in

        standard)
            manifest_path="manifests/install.yaml"
            ;;

        ha)
            manifest_path="manifests/ha/install.yaml"
            ;;

    esac

    ARGOCD_MANIFEST_URL="https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/${manifest_path}"

    TEMP_DIR="$(mktemp -d)"

    ARGOCD_MANIFEST_FILE="${TEMP_DIR}/argocd-install.yaml"

    info "Downloading Argo CD installation manifest..."

    echo "  Version:  ${ARGOCD_VERSION}"
    echo "  Profile:  ${INSTALL_PROFILE}"
    echo "  URL:      ${ARGOCD_MANIFEST_URL}"

    if ! curl \
        --fail \
        --location \
        --silent \
        --show-error \
        --retry 3 \
        --retry-delay 2 \
        --output "${ARGOCD_MANIFEST_FILE}" \
        "${ARGOCD_MANIFEST_URL}"; then

        error "Failed to download the Argo CD installation manifest."
        return 1
    fi

    if [[ ! -s "${ARGOCD_MANIFEST_FILE}" ]]; then
        error "Downloaded Argo CD manifest is empty."
        return 1
    fi

    success "Argo CD manifest downloaded successfully."
}


# ------------------------------------------------------------
# Namespace
# ------------------------------------------------------------

create_argocd_namespace() {

    if kubectl_cmd get namespace "${ARGOCD_NAMESPACE}" >/dev/null 2>&1; then

        success "Namespace '${ARGOCD_NAMESPACE}' already exists."

    else

        info "Creating namespace '${ARGOCD_NAMESPACE}'..."

        kubectl_cmd create namespace "${ARGOCD_NAMESPACE}"

        success "Namespace '${ARGOCD_NAMESPACE}' created."

    fi
}


# ------------------------------------------------------------
# Argo CD installation
# ------------------------------------------------------------

install_argocd() {

    info "Installing Argo CD ${ARGOCD_VERSION}..."

    info "Applying the ${INSTALL_PROFILE} installation manifest..."

    kubectl_cmd apply \
        --server-side \
        --force-conflicts \
        --namespace "${ARGOCD_NAMESPACE}" \
        --filename "${ARGOCD_MANIFEST_FILE}"

    success "Argo CD installation manifest applied."
}


# ------------------------------------------------------------
# CRD verification
# ------------------------------------------------------------

verify_argocd_crds() {

    info "Waiting for Argo CD CRDs..."

    local crds=(
        "applications.argoproj.io"
        "appprojects.argoproj.io"
        "applicationsets.argoproj.io"
    )

    for crd in "${crds[@]}"; do

        if ! kubectl_cmd wait \
            --for=condition=Established \
            "crd/${crd}" \
            --timeout="${INSTALL_TIMEOUT}"; then

            error "CRD is not established: ${crd}"
            return 1
        fi

        success "CRD established: ${crd}"

    done
}


# ------------------------------------------------------------
# Diagnostics
# ------------------------------------------------------------

show_diagnostics() {

    warning "Collecting Argo CD diagnostics..."

    echo
    echo "Pods:"
    kubectl_cmd get pods \
        --namespace "${ARGOCD_NAMESPACE}" \
        -o wide || true

    echo
    echo "Deployments:"
    kubectl_cmd get deployments \
        --namespace "${ARGOCD_NAMESPACE}" || true

    echo
    echo "StatefulSets:"
    kubectl_cmd get statefulsets \
        --namespace "${ARGOCD_NAMESPACE}" || true

    echo
    echo "Recent events:"

    kubectl_cmd get events \
        --namespace "${ARGOCD_NAMESPACE}" \
        --sort-by='.metadata.creationTimestamp' \
        | tail -20 || true
}


# ------------------------------------------------------------
# Readiness verification
# ------------------------------------------------------------

wait_for_argocd() {

    info "Waiting for Argo CD deployments..."

    if ! kubectl_cmd wait \
        --namespace "${ARGOCD_NAMESPACE}" \
        --for=condition=Available \
        deployment \
        --all \
        --timeout="${INSTALL_TIMEOUT}"; then

        error "Argo CD deployments did not become available."
        show_diagnostics
        return 1
    fi

    success "Argo CD deployments are available."

    info "Waiting for Argo CD StatefulSets..."

    local statefulsets
    local statefulset

    statefulsets="$(
        kubectl_cmd get statefulsets \
            --namespace "${ARGOCD_NAMESPACE}" \
            -o name
    )"

    while IFS= read -r statefulset; do

        [[ -z "${statefulset}" ]] && continue

        info "Waiting for ${statefulset}..."

        if ! kubectl_cmd rollout status \
            "${statefulset}" \
            --namespace "${ARGOCD_NAMESPACE}" \
            --timeout="${INSTALL_TIMEOUT}"; then

            error "StatefulSet did not become ready: ${statefulset}"
            show_diagnostics
            return 1
        fi

        success "${statefulset} is ready."

    done <<< "${statefulsets}"

    success "Argo CD workloads are ready."
}


# ------------------------------------------------------------
# Final verification
# ------------------------------------------------------------

verify_argocd() {

    info "Verifying Argo CD installation..."

    echo

    info "Argo CD pods:"
    kubectl_cmd get pods \
        --namespace "${ARGOCD_NAMESPACE}" \
        -o wide

    echo

    info "Argo CD services:"
    kubectl_cmd get services \
        --namespace "${ARGOCD_NAMESPACE}"

    echo

    info "Argo CD CRDs:"
    kubectl_cmd get crds | grep 'argoproj.io'

    echo
}


# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

print_summary() {

    # Build shell-safe kubectl arguments for commands shown to the user.
    # Keep the displayed commands aligned with the kubeconfig/context used
    # by kubectl_cmd during installation.
    local -a display_args=(kubectl)
    local kubectl_display

    if [[ -n "${KUBECONFIG_FILE}" ]]; then
        display_args+=(--kubeconfig "${KUBECONFIG_FILE}")
    fi

    display_args+=(--context "${KUBE_CONTEXT}")
    printf -v kubectl_display '%q ' "${display_args[@]}"
    kubectl_display="${kubectl_display% }"

    echo
    echo "============================================================"
    echo "                  Argo CD Installation"
    echo "============================================================"
    echo

    echo "Target:"
    echo "  Context:       ${KUBE_CONTEXT}"
    echo "  Kubeconfig:    ${KUBECONFIG_FILE:-Default kubectl configuration}"
    echo "  Namespace:     ${ARGOCD_NAMESPACE}"
    echo

    echo "Installation:"
    echo "  Version:       ${ARGOCD_VERSION}"
    echo "  Profile:       ${INSTALL_PROFILE}"
    echo

    echo "Useful commands:"
    echo
    printf '  %s get pods -n %q\n' "${kubectl_display}" "${ARGOCD_NAMESPACE}"
    echo
    printf '  %s get applications -n %q\n' "${kubectl_display}" "${ARGOCD_NAMESPACE}"
    echo
    printf '  %s get crds | grep argoproj.io\n' "${kubectl_display}"
    echo

    echo "To access the Argo CD UI locally:"
    echo
    printf '  %s -n %q port-forward svc/argocd-server 8080:443\n' \
        "${kubectl_display}" "${ARGOCD_NAMESPACE}"
    echo
    echo "Then open:"
    echo "  https://localhost:8080"
    echo

    echo "Initial admin credentials can be retrieved separately."
    echo "The installer does not print or expose passwords."
    echo

    echo "============================================================"

    success "Argo CD installation completed successfully."
}


# ------------------------------------------------------------
# Main
# ------------------------------------------------------------

main() {

    parse_args "$@"

    validate_configuration

    echo
    echo "============================================================"
    echo "                  Argo CD Installation"
    echo "============================================================"
    echo

    info "Configuration:"
    echo "  Context:       ${KUBE_CONTEXT}"
    echo "  Kubeconfig:    ${KUBECONFIG_FILE:-Default kubectl configuration}"
    echo "  Version:       ${ARGOCD_VERSION}"
    echo "  Namespace:     ${ARGOCD_NAMESPACE}"
    echo "  Profile:       ${INSTALL_PROFILE}"
    echo

    check_prerequisites
    configure_kubectl
    prepare_manifest
    create_argocd_namespace
    install_argocd
    verify_argocd_crds
    wait_for_argocd
    verify_argocd

    print_summary
}


main "$@"
