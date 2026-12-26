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

main() {
    local dest="${TUI_ZENING_DIR:-$HOME/Workspace/rz-tui-zening}"
    local before="$HOME/Workspace/tui-zening"          # the name until December 2026
    local repo="https://github.com/roundzero-ai/rz-tui-zening.git"

    command -v git &>/dev/null || {
        echo "[bootstrap] git is needed first (macOS: xcode-select --install, Ubuntu: sudo apt-get install -y git)." >&2
        exit 1
    }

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
