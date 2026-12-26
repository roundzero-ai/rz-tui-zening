#!/usr/bin/env bash
# ============================================================
#  tui_zening — bootstrap
#
#  One-liner setup on a fresh machine:
#    curl -fsSL https://raw.githubusercontent.com/roundzero-ai/rz-tui-zening/main/bootstrap.sh | bash
#    curl -fsSL https://raw.githubusercontent.com/roundzero-ai/rz-tui-zening/main/bootstrap.sh | bash -s -- --headless
#
#  Clones (or updates) the repo into ~/Workspace/rz-tui-zening, then
#  hands every argument through to setup.sh. sync-fleet.sh runs this
#  same file on each machine.
#  Override the location with TUI_ZENING_DIR=/some/path.
# ============================================================

set -euo pipefail

# A new machine has no git. Asks for the password at most once.
get_git() {
    if [[ "$(uname)" == Darwin ]]; then
        # There git is only a stub that opens a window, until Apple's tools are in; Homebrew brings them
        xcode-select -p &>/dev/null && return 0
        echo "[bootstrap] A new Mac: Homebrew and Apple's command line tools come first (some minutes)."
        root true || return 1
        while sleep 50; do sudo -n true || break; done &>/dev/null &
        local awake=$! status=0
        NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" < /dev/null || status=$?
        kill "$awake" 2>/dev/null || true
        return "$status"
    fi
    command -v git &>/dev/null && return 0
    echo "[bootstrap] Installing git"
    if command -v apt-get &>/dev/null; then root apt-get update -q && root apt-get install -yq git
    elif command -v dnf &>/dev/null; then root dnf install -y git
    elif command -v pacman &>/dev/null; then root pacman -Sy --noconfirm git
    else return 1; fi
}

# sudo asks on the terminal itself; where nobody can answer (sync-fleet.sh) it fails instead of waiting
root() {
    if [[ "$EUID" -eq 0 ]]; then "$@" < /dev/null
    else sudo ${ZEN_UNATTENDED:+-n} "$@" < /dev/null; fi
}

main() {
    local dest="${TUI_ZENING_DIR:-$HOME/Workspace/rz-tui-zening}"
    local before="$HOME/Workspace/tui-zening"          # the name until December 2026
    local repo="https://github.com/roundzero-ai/rz-tui-zening.git"

    get_git || { echo "[bootstrap] git could not be installed; it needs an administrator: run this in a terminal here." >&2; exit 1; }

    if [[ ! -e "$dest" && -d "$before/.git" ]]; then
        echo "[bootstrap] Renaming $before to $dest"
        mv "$before" "$dest"
    fi
    if [[ -d "$dest/.git" ]]; then
        echo "[bootstrap] Updating $dest"
        if [[ "$(git -C "$dest" symbolic-ref --short -q HEAD)" != main || -n "$(git -C "$dest" status --porcelain --untracked-files=no)" ]]; then
            echo "[bootstrap] $dest has changes of its own or is not on main: left alone, nothing updated." >&2
            exit 1
        fi
        git -C "$dest" remote set-url origin "$repo"
        git -C "$dest" pull -q --ff-only origin main || { echo "[bootstrap] $dest could not be updated." >&2; exit 1; }
    else
        echo "[bootstrap] Cloning into $dest"
        mkdir -p "$(dirname "$dest")"
        git clone -q "$repo" "$dest"
    fi

    # Through `curl | bash` the keyboard is not stdin; sudo may need it.
    # sync-fleet.sh runs in the background and says so: nobody could answer there.
    if [[ -z "${ZEN_UNATTENDED:-}" && ! -t 0 ]] && { : < /dev/tty; } 2>/dev/null; then
        exec bash "$dest/setup.sh" "$@" < /dev/tty
    fi
    exec bash "$dest/setup.sh" "$@"
}

# Read completely before anything runs: stdin is this script
main "$@"
