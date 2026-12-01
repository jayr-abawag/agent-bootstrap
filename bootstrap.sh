#!/usr/bin/env bash
# bootstrap.sh — curl-able skills + agents store setup
# Usage: curl -fsSL https://raw.githubusercontent.com/jayr-abawag/agent-bootstrap/main/bootstrap.sh | bash -s -- [options]
set -Eeuo pipefail

# Defaults
STORE_URL="${AGENTS_STORE_URL:-https://github.com/jayr-abawag/agents-store}"
SKILLS_CLI_VERSION="${SKILLS_CLI_VERSION:-1.9.1}"
STORE_DIR="${HOME}/.agents"
AGENTS="amp,claude-code,cline,codex,cursor,droid,fx,gemini-cli,github-copilot,kilo,kimi-code-cli,opencode,pi,warp,zed"
SOURCES=(
    "mattpocock/skills:*"
    "vercel-labs/skills:find-skills"
)
SKIP_STORE=false
SKIP_SKILLS=false
UPDATE_SKILLS=false
DRY_RUN=false

# Print usage
usage() {
    cat <<'USAGE'
bootstrap.sh — install skills and agents store

Usage:
  curl -fsSL https://raw.githubusercontent.com/jayr-abawag/agent-bootstrap/main/bootstrap.sh | bash -s -- [options]
  ./bootstrap.sh [options]

Options:
  -h, --help              Show this help and exit
  --dry-run               Print actions without executing
  --agents LIST           Comma-separated agent ids (default: all 15 major CLIs; see SKILLS_AGENTS)
  --store-url URL         Git URL of agents store (default: https://github.com/jayr-abawag/agents-store)
  --store-dir DIR         Local directory for agents store (default: ~/.agents)
  --skip-store            Skip cloning/pulling the agents store
  --skip-skills           Skip installing skills via skills CLI
  --update-skills         Update already-installed skills after install

Environment:
  SKILLS_AGENTS           Same as --agents
  AGENTS_STORE_URL        Same as --store-url

Examples:
  # Default (claude-code, public store, all skills)
  curl -fsSL ... | bash

  # Custom agents
  curl -fsSL ... | bash -s -- --agents "claude-code,opencode,zed"

  # Dry run to preview
  curl -fsSL ... | bash -s -- --dry-run
USAGE
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --agents)
            AGENTS="${2:-}"
            shift 2
            ;;
        --store-url)
            STORE_URL="${2:-}"
            shift 2
            ;;
        --store-dir)
            STORE_DIR="${2:-}"
            shift 2
            ;;
        --skip-store)
            SKIP_STORE=true
            shift
            ;;
        --skip-skills)
            SKIP_SKILLS=true
            shift
            ;;
        --update-skills)
            UPDATE_SKILLS=true
            shift
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

# Environment overrides
if [[ -n "${SKILLS_AGENTS:-}" ]]; then
    AGENTS="${SKILLS_AGENTS}"
fi
if [[ -n "${AGENTS_STORE_URL:-}" ]]; then
    STORE_URL="${AGENTS_STORE_URL}"
fi

# Normalize store URL to lowercase github.com/owner/repo for comparison
normalize_store_url() {
    local url="$1"
    # Convert ssh to https
    if [[ "$url" =~ ^git@github\.com: ]]; then
        url="https://github.com/${url#git@github.com:}"
    fi
    # Remove .git suffix
    url="${url%.git}"
    # Lowercase the github.com/owner/repo part
    if [[ "$url" =~ ^https://github\.com/([^/]+)/([^/]+)/?$ ]]; then
        local owner="${BASH_REMATCH[1],,}"
        local repo="${BASH_REMATCH[2],,}"
        echo "https://github.com/${owner}/${repo}"
    else
        echo "$url"
    fi
}

NORMALIZED_STORE_URL=$(normalize_store_url "$STORE_URL")

# Logging functions (all to stderr)
log() { printf '[bootstrap] %s\n' "$*" >&2; }
log_info() { log "INFO: $*"; }
log_warn() { log "WARN: $*"; }
log_error() { log "ERROR: $*"; }
log_step() { log "STEP: $*"; }

# Dry-run execution
run() {
    if [[ "$DRY_RUN" == true ]]; then
        log_info "DRY-RUN: $*"
    else
        "$@"
    fi
}

# Preflight checks
preflight() {
    log_step "Preflight checks"

    # git
    if ! command -v git >/dev/null 2>&1; then
        log_error "git not found in PATH"
        return 1
    fi
    log_info "git: $(git --version)"

    # node (major >= 18)
    if ! command -v node >/dev/null 2>&1; then
        log_error "node not found in PATH"
        log_info "Install Node.js >= 18 (https://nodejs.org/ or via your package manager)"
        return 1
    fi
    local node_version
    node_version=$(node --version | sed 's/^v//')
    local node_major
    node_major="${node_version%%.*}"
    if [[ "$node_major" -lt 18 ]]; then
        log_error "Node.js major version $node_major < 18 (need >= 18)"
        log_info "Upgrade Node.js (https://nodejs.org/ or via your package manager)"
        return 1
    fi
    log_info "node: $node_version (major: $node_major)"

    # npx
    if ! command -v npx >/dev/null 2>&1; then
        log_error "npx not found in PATH"
        return 1
    fi
    log_info "npx: $(npx --version)"

    # Platform-specific hint
    case "$(uname -s)" in
        Darwin)
            log_info "macOS detected: if node missing, try 'brew install node'"
            ;;
        Linux)
            if grep -qi microsoft /proc/version 2>/dev/null; then
                log_info "WSL detected: if node missing, try 'sudo apt update && sudo apt install nodejs npm' or use nvm"
            else
                log_info "Linux detected: if node missing, use your distro's package manager or nvm"
            fi
            ;;
        *)
            log_info "Platform: $(uname -s); ensure Node.js >= 18 is installed"
            ;;
    esac

    log_info "Preflight passed"
}

# Store step: clone or pull
setup_store() {
    if [[ "$SKIP_STORE" == true ]]; then
        log_info "Skipping store step (--skip-store)"
        return 0
    fi

    log_step "Setting up agents store at $STORE_DIR"

    # If directory exists, check if it's a git repo with correct origin
    if [[ -d "$STORE_DIR" ]]; then
        if [[ -d "$STORE_DIR/.git" ]]; then
            log_info "Existing git repo found at $STORE_DIR"
            local current_origin
            current_origin=$(git -C "$STORE_DIR" remote get-url origin 2>/dev/null || echo "")
            local normalized_current
            normalized_current=$(normalize_store_url "$current_origin")
            if [[ "$normalized_current" == "$NORMALIZED_STORE_URL" ]]; then
                log_info "Origin matches; pulling latest (--ff-only)"
                run git -C "$STORE_DIR" pull --ff-only
            else
                log_error "Directory $STORE_DIR exists and is a git repo but origin ($current_origin) does not match expected store ($NORMALIZED_STORE_URL)"
                log_error "Refusing to overwrite. Use a different --store-dir or resolve manually."
                return 1
            fi
        else
            log_error "Directory $STORE_DIR exists but is not a git repository"
            log_error "Refusing to overwrite. Use a different --store-dir or resolve manually."
            return 1
        fi
    else
        log_info "Cloning store from $STORE_URL"
        # Try gh auth first, then ssh, then https
        if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
            log_info "Using gh CLI (authenticated)"
            run gh repo clone "$STORE_URL" "$STORE_DIR"
        elif [[ "$STORE_URL" =~ ^git@ ]] || [[ "$STORE_URL" =~ ^ssh:// ]]; then
            log_info "Using SSH URL"
            run git clone "$STORE_URL" "$STORE_DIR"
        else
            log_info "Using HTTPS URL"
            run git clone "$STORE_URL" "$STORE_DIR"
        fi
    fi

    # Run setup.sh if it exists
    if [[ -f "$STORE_DIR/setup.sh" ]]; then
        log_info "Running $STORE_DIR/setup.sh"
        run bash "$STORE_DIR/setup.sh"
    else
        log_warn "No setup.sh found in $STORE_DIR"
    fi
}

# Skills installation
install_skills() {
    if [[ "$SKIP_SKILLS" == true ]]; then
        log_info "Skipping skills installation (--skip-skills)"
        return 0
    fi

    log_step "Installing skills via skills CLI"

    local agents_csv="$AGENTS"
    local agent
    # The CLI rejects a comma-separated -a value; each id needs its own -a.
    local agent_args=()
    IFS=',' read -ra agent_list <<< "$agents_csv"
    for agent in "${agent_list[@]}"; do
        agent="${agent// /}"
        [ -n "$agent" ] && agent_args+=("-a" "$agent")
    done
    local any_failed=false

    # Add --update if requested
    if [[ "$UPDATE_SKILLS" == true ]]; then
        log_info "Updating existing skills first"
        run npx -y "skills@${SKILLS_CLI_VERSION}" update -g -y </dev/null
    fi

    # Install from each source
    for source in "${SOURCES[@]}"; do
        local repo="${source%%:*}"
        local skills="${source##*:}"
        local skills_args=("-g" "-y" "${agent_args[@]}")
        
        if [[ "$skills" == "*" ]]; then
            skills_args+=("-s" "*")
        else
            skills_args+=("-s" "$skills")
        fi

        log_info "Installing from $repo (skills: $skills) for agents: $agents_csv"
        run npx -y "skills@${SKILLS_CLI_VERSION}" add "$repo" "${skills_args[@]}" </dev/null || {
            log_warn "Failed to install from $repo (continuing)"
            any_failed=true
            continue
        }
    done

    if [[ "$any_failed" == true ]]; then
        log_error "One or more skill sources failed to install"
        return 1
    fi

    log_info "Skills installation complete"
}

# Main
main() {
    log_info "Starting bootstrap (dry-run: $DRY_RUN)"
    log_info "Store URL: $STORE_URL (normalized: $NORMALIZED_STORE_URL)"
    log_info "Store dir: $STORE_DIR"
    log_info "Agents: $AGENTS"
    log_info "Sources: ${SOURCES[*]}"

    preflight || exit 1
    setup_store || exit 1
    install_skills || exit 1

    log_info "Bootstrap completed successfully"
}

main "$@"
