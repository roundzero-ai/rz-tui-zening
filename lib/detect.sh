# shellcheck shell=bash
# lib/detect.sh — OS/arch/shell detection, package-manager plumbing (sourced by setup.sh)

detect_platform() {
    OS="$(uname)"
    ARCH="$(uname -m)"
    [[ "$OS" == "Darwin" || "$OS" == "Linux" ]] || die "Unsupported OS: $OS"

    # Over ssh without a terminal these are not on the PATH yet; without them
    # every installed tool would look missing.
    export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

    CURRENT_SHELL="$(basename "${SHELL:-bash}")"
    if [[ "$CURRENT_SHELL" == "zsh" ]]; then
        RC_FILE="$HOME/.zshrc"
    else
        RC_FILE="$HOME/.bashrc"
        CURRENT_SHELL="bash"
    fi

    info "$OS, $ARCH, $CURRENT_SHELL"
}

setup_package_manager() {
    [[ "$OS" == "Linux" ]] || return 0
    [[ "$EUID" -eq 0 ]] || SUDO="sudo"
    export DEBIAN_FRONTEND=noninteractive

    if command -v apt-get &>/dev/null; then
        PM_INSTALL="$SUDO apt-get install -y"
        PM_UPDATE="$SUDO apt-get update -o Acquire::Retries=3 -o Acquire::http::Timeout=15 -o Acquire::https::Timeout=15 -o Acquire::ForceIPv4=true"
    elif command -v dnf &>/dev/null; then
        PM_INSTALL="$SUDO dnf install -y"
        PM_UPDATE="$SUDO dnf makecache -y"
    elif command -v pacman &>/dev/null; then
        PM_INSTALL="$SUDO pacman -S --noconfirm"
        PM_UPDATE="$SUDO pacman -Sy"
    else
        die "No supported package manager found (apt, dnf, pacman)."
    fi
}

# Whether a system package can be installed now. sudo is asked for here, when
# something really is missing, so a plain update needs no password and no terminal.
may_install() {
    [[ "$OS" == "Darwin" ]] || may_sudo
}
may_sudo() {
    [[ "$EUID" -eq 0 ]] && return 0
    command -v sudo &>/dev/null || return 1
    if [[ -t 0 ]]; then sudo -v; else sudo -n true 2>/dev/null; fi
}

# Whether the package manager knows it; asked without sudo, so that an update does not want a password for nothing
pm_has() {
    if command -v apt-cache &>/dev/null; then [[ -n "$(apt-cache madison "$1" 2>/dev/null)" ]]
    elif command -v dnf &>/dev/null; then dnf -q list "$1" &>/dev/null
    else pacman -Si "$1" &>/dev/null; fi
}

run_pm_update_once() {
    [[ "$PM_UPDATED" == true ]] && return 0
    info "Updating package index"
    PM_UPDATED=true
    # shellcheck disable=SC2086  # the words of PM_UPDATE are meant to split
    if command -v timeout &>/dev/null; then timeout 300 $PM_UPDATE; else $PM_UPDATE; fi \
        || warn "Package index update failed or took over 5 minutes; continuing with what is known."
}

# Install a package if its command is missing.
# Fails when it could not be installed; the caller decides whether that matters.
install_pkg() {
    local cmd="$1" pkg="${2:-$1}"
    if command -v "$cmd" &>/dev/null; then
        success "$cmd"
        return 0
    fi
    if [[ "$DRY_RUN" == true ]]; then
        would "install $pkg"
        return 0
    fi
    if ! may_install; then
        warn "$pkg is missing and needs sudo; run setup.sh once in a terminal on this machine."
        return 1
    fi
    info "Installing $pkg"
    if [[ "$OS" == "Darwin" ]]; then
        brew install "$pkg"
    else
        $PM_INSTALL "$pkg" || { run_pm_update_once; $PM_INSTALL "$pkg"; }
    fi
}
