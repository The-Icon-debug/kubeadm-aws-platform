#!/usr/bin/env bash

# =============================================================================
# Kubernetes Ansible Orchestration
#
# Stages:
#   prepare    Playbooks 01-07
#   bootstrap  Playbooks 08-09
#   all        All nine playbooks
#
# Inventory:
#   Defaults to the inventory configured in ansible.cfg.
#   Supports explicit inventory selection with -i / --inventory.
#
# =============================================================================

set -Eeuo pipefail

# -----------------------------------------------------------------------------
# Paths and configuration
# -----------------------------------------------------------------------------

readonly SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly ANSIBLE_DIR="$(dirname "$SCRIPT_DIR")"
readonly ANSIBLE_CONFIG_FILE="$ANSIBLE_DIR/ansible.cfg"
readonly DEFAULT_LOG_DIR="$ANSIBLE_DIR/logs"

export ANSIBLE_CONFIG="$ANSIBLE_CONFIG_FILE"

# -----------------------------------------------------------------------------
# Colours
# -----------------------------------------------------------------------------

if [[ -t 1 && -z "${NO_COLOR:-}" ]] || [[ "${FORCE_COLOR:-}" == "1" ]]; then
    readonly BLUE='\033[0;34m'
    readonly GREEN='\033[0;32m'
    readonly YELLOW='\033[0;33m'
    readonly RED='\033[0;31m'
    readonly CYAN='\033[0;36m'
    readonly RESET='\033[0m'
else
    readonly BLUE=''
    readonly GREEN=''
    readonly YELLOW=''
    readonly RED=''
    readonly CYAN=''
    readonly RESET=''
fi

# -----------------------------------------------------------------------------
# Logging
# -----------------------------------------------------------------------------

info() {
    printf '%b[INFO]%b %s\n' "$BLUE" "$RESET" "$*"
}

success() {
    printf '%b[SUCCESS]%b %s\n' "$GREEN" "$RESET" "$*"
}

warning() {
    printf '%b[WARNING]%b %s\n' "$YELLOW" "$RESET" "$*"
}

error() {
    printf '%b[ERROR]%b %s\n' "$RED" "$RESET" "$*" >&2
}

section() {
    printf '\n%b==========================================%b\n' "$CYAN" "$RESET"
    printf '%b%s%b\n' "$CYAN" "$*" "$RESET"
    printf '%b==========================================%b\n' "$CYAN" "$RESET"
}

# -----------------------------------------------------------------------------
# Error handling
# -----------------------------------------------------------------------------

on_error() {
    local exit_code=$?
    local line_number=$1

    error "Unexpected failure at line $line_number (exit code: $exit_code)."
    exit "$exit_code"
}

trap 'on_error "$LINENO"' ERR

# -----------------------------------------------------------------------------
# Usage
# -----------------------------------------------------------------------------

usage() {
    cat <<EOF
Usage:
  ./$SCRIPT_NAME <stage> [options]

Stages:
  prepare                   Run playbooks 01-07
  bootstrap                 Run playbooks 08-09
  all                       Run all nine playbooks

Options:
  -h, --help                Display this help message

  -i, --inventory PATH     Select an inventory file.
                            Defaults to the inventory in ansible.cfg.

  -K, --ask-become-pass     Prompt for privilege escalation password

  -l, --limit HOST          Limit execution to specified hosts

  --syntax-check            Validate playbook syntax without connecting
                            to or modifying remote nodes

  --check, --dry-run        Execute Ansible in check mode. Predict changes
                            without applying supported changes

  --log-file PATH           Write output to the specified log file.
                            Relative paths are resolved from the
                            Ansible project directory.

Examples:
  ./$SCRIPT_NAME --help

  # Normal execution using the default lab inventory
  ./$SCRIPT_NAME prepare -K

  # Explicitly select the lab inventory
  ./$SCRIPT_NAME prepare -i inventory/lab.yml -K

  # Select the AWS inventory
  ./$SCRIPT_NAME prepare -i inventory/aws.yml

  # Validate playbook syntax
  ./$SCRIPT_NAME prepare --syntax-check

  # Dry-run preparation
  ./$SCRIPT_NAME prepare --check -K

  # Bootstrap a specific node
  ./$SCRIPT_NAME bootstrap -l cka-control-plane -K

  # Bootstrap using the AWS inventory
  ./$SCRIPT_NAME bootstrap -i inventory/aws.yml

  # Custom log file
  ./$SCRIPT_NAME all -K --log-file logs/bootstrap.log

Notes:
  - Inventory defaults to the setting in ansible.cfg.
  - Explicit inventory paths override the configured default.
  - Relative inventory paths are resolved from the Ansible project directory.
  - Playbooks execute sequentially.
  - Execution stops when a playbook fails.
  - Syntax validation does not configure remote nodes.
  - Check mode may not accurately predict every task.
  - Log files are appended to rather than overwritten.

EOF
}

# -----------------------------------------------------------------------------
# Argument parsing
# -----------------------------------------------------------------------------

STAGE=""
INVENTORY_FILE=""
ASK_BECOME_PASS=false
HOST_LIMIT=""
SYNTAX_CHECK=false
CHECK_MODE=false
LOG_FILE=""

# Help takes precedence over all other arguments.
for arg in "$@"; do
    if [[ "$arg" == "-h" || "$arg" == "--help" ]]; then
        usage
        exit 0
    fi
done

while [[ $# -gt 0 ]]; do
    case "$1" in

        prepare|bootstrap|all)
            if [[ -n "$STAGE" ]]; then
                error "Only one execution stage may be specified."
                exit 2
            fi

            STAGE="$1"
            shift
            ;;

        -i|--inventory)
            if [[ $# -lt 2 || -z "$2" || "$2" == -* ]]; then
                error "Option '$1' requires an inventory path."
                exit 2
            fi

            if [[ -n "$INVENTORY_FILE" ]]; then
                error "The inventory option may only be specified once."
                exit 2
            fi

            INVENTORY_FILE="$2"
            shift 2
            ;;

        -K|--ask-become-pass)
            ASK_BECOME_PASS=true
            shift
            ;;

        -l|--limit)
            if [[ $# -lt 2 || -z "$2" || "$2" == -* ]]; then
                error "Option '$1' requires a host argument."
                exit 2
            fi

            if [[ -n "$HOST_LIMIT" ]]; then
                error "The --limit option may only be specified once."
                exit 2
            fi

            HOST_LIMIT="$2"
            shift 2
            ;;

        --syntax-check)
            SYNTAX_CHECK=true
            shift
            ;;

        --check|--dry-run)
            CHECK_MODE=true
            shift
            ;;

        --log-file)
            if [[ $# -lt 2 || -z "$2" || "$2" == -* ]]; then
                error "Option '--log-file' requires a file path."
                exit 2
            fi

            if [[ -n "$LOG_FILE" ]]; then
                error "The --log-file option may only be specified once."
                exit 2
            fi

            LOG_FILE="$2"
            shift 2
            ;;

        -*)
            error "Unknown option: $1"
            usage >&2
            exit 2
            ;;

        *)
            error "Unknown argument: $1"
            usage >&2
            exit 2
            ;;
    esac
done

if [[ -z "$STAGE" ]]; then
    error "An execution stage is required."
    usage >&2
    exit 2
fi

if [[ "$SYNTAX_CHECK" == true && "$CHECK_MODE" == true ]]; then
    error "--syntax-check and --check cannot be used together."
    exit 2
fi

# -----------------------------------------------------------------------------
# Playbook selection
# -----------------------------------------------------------------------------

case "$STAGE" in

    prepare)
        PLAYBOOKS=(
            01-host-preparation.yml
            02-swap.yml
            03-kernel.yml
            04-networking.yml
            05-container-runtime.yml
            06-kubernetes-packages.yml
            07-validation.yml
        )
        ;;

    bootstrap)
        PLAYBOOKS=(
            08-kubeadm.yml
            09-calico.yml
        )
        ;;

    all)
        PLAYBOOKS=(
            01-host-preparation.yml
            02-swap.yml
            03-kernel.yml
            04-networking.yml
            05-container-runtime.yml
            06-kubernetes-packages.yml
            07-validation.yml
            08-kubeadm.yml
            09-calico.yml
        )
        ;;
esac

# -----------------------------------------------------------------------------
# Log file configuration
# -----------------------------------------------------------------------------

if [[ -z "$LOG_FILE" ]]; then
    mkdir -p "$DEFAULT_LOG_DIR"
    LOG_FILE="$DEFAULT_LOG_DIR/run-ansible-$(date +%Y%m%d-%H%M%S).log"
elif [[ "$LOG_FILE" != /* ]]; then
    LOG_FILE="$ANSIBLE_DIR/$LOG_FILE"
fi

LOG_DIR="$(dirname "$LOG_FILE")"

if ! mkdir -p "$LOG_DIR"; then
    error "Unable to create log directory: $LOG_DIR"
    exit 1
fi

if ! touch "$LOG_FILE"; then
    error "Unable to create or write log file: $LOG_FILE"
    exit 1
fi

# Send output to both console and log file.
# ANSI escape sequences are stripped from the file.
exec > >(tee >(sed -u -E 's/\x1B\[[0-9;]*[[:alpha:]]//g' >> "$LOG_FILE")) 2>&1

# -----------------------------------------------------------------------------
# Pre-flight validation
# -----------------------------------------------------------------------------

section "PRE-FLIGHT VALIDATION"

info "Validating execution environment..."

if [[ ! -f "$ANSIBLE_CONFIG_FILE" ]]; then
    error "Ansible configuration not found: $ANSIBLE_CONFIG_FILE"
    exit 1
fi

for command_name in ansible-playbook ansible-inventory; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        error "Required command not found: $command_name"
        exit 1
    fi
done

cd "$ANSIBLE_DIR"

# Resolve explicit inventory path.
if [[ -n "$INVENTORY_FILE" && "$INVENTORY_FILE" != /* ]]; then
    INVENTORY_FILE="$ANSIBLE_DIR/$INVENTORY_FILE"
fi

if [[ -n "$INVENTORY_FILE" && ! -f "$INVENTORY_FILE" ]]; then
    error "Inventory file not found: $INVENTORY_FILE"
    exit 1
fi

# Confirm selected playbooks exist before execution.
for playbook in "${PLAYBOOKS[@]}"; do
    if [[ ! -f "playbooks/$playbook" ]]; then
        error "Playbook not found: playbooks/$playbook"
        exit 1
    fi
done

# Build inventory arguments once and reuse them.
INVENTORY_ARGS=()

if [[ -n "$INVENTORY_FILE" ]]; then
    INVENTORY_ARGS=(-i "$INVENTORY_FILE")
fi

info "Validating Ansible inventory..."

if ! ansible-inventory "${INVENTORY_ARGS[@]}" --list >/dev/null; then
    error "Ansible inventory validation failed."
    exit 1
fi

success "Pre-flight validation completed."

# -----------------------------------------------------------------------------
# Execution summary
# -----------------------------------------------------------------------------

section "ANSIBLE ORCHESTRATION"

info "Stage:          $STAGE"
info "Inventory:      ${INVENTORY_FILE:-Configured in ansible.cfg}"
info "Host limit:     ${HOST_LIMIT:-All inventory hosts}"
info "Become prompt:  $ASK_BECOME_PASS"
info "Syntax check:   $SYNTAX_CHECK"
info "Check mode:     $CHECK_MODE"
info "Log file:       $LOG_FILE"
info "Playbook count: ${#PLAYBOOKS[@]}"

START_TIME=$SECONDS
EXECUTED=0

# -----------------------------------------------------------------------------
# Execute selected playbooks
# -----------------------------------------------------------------------------

for index in "${!PLAYBOOKS[@]}"; do

    PLAYBOOK="${PLAYBOOKS[$index]}"
    PLAYBOOK_PATH="playbooks/$PLAYBOOK"

    section "PLAYBOOK $((index + 1))/${#PLAYBOOKS[@]}: $PLAYBOOK"

    ANSIBLE_ARGS=("${INVENTORY_ARGS[@]}")

    if [[ "$ASK_BECOME_PASS" == true ]]; then
        ANSIBLE_ARGS+=(--ask-become-pass)
    fi

    if [[ -n "$HOST_LIMIT" ]]; then
        ANSIBLE_ARGS+=(--limit "$HOST_LIMIT")
    fi

    if [[ "$SYNTAX_CHECK" == true ]]; then
        ANSIBLE_ARGS+=(--syntax-check)
    elif [[ "$CHECK_MODE" == true ]]; then
        ANSIBLE_ARGS+=(--check)
    fi

    if ansible-playbook "${ANSIBLE_ARGS[@]}" "$PLAYBOOK_PATH"; then
        ((EXECUTED += 1))
        success "$PLAYBOOK completed successfully."
    else
        error "$PLAYBOOK failed. Remaining playbooks will not execute."
        exit 1
    fi

done

# -----------------------------------------------------------------------------
# Final summary
# -----------------------------------------------------------------------------

DURATION=$((SECONDS - START_TIME))

section "EXECUTION SUMMARY"

success "Stage '$STAGE' completed successfully."
info "Playbooks completed: $EXECUTED/${#PLAYBOOKS[@]}"
info "Execution duration:  ${DURATION}s"
info "Log file:            $LOG_FILE"

if [[ "$SYNTAX_CHECK" == true ]]; then
    success "All selected playbooks passed syntax validation."
elif [[ "$CHECK_MODE" == true ]]; then
    success "Check-mode execution completed."
else
    success "All selected playbooks executed successfully."
fi

exit 0
