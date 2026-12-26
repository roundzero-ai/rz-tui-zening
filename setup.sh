#!/usr/bin/env bash
# ============================================================
#  tui_zening — terminal environment setup
#  Brings Macs and Linux machines into one consistent terminal state.
#
#  Safe to run repeatedly — all steps are idempotent.
#
#  Usage:  bash setup.sh [options]
#
#  Options:
#    --headless     SSH/remote-only mode: skip Ghostty and fonts
#                   Use this on machines you only access via SSH
#    --no-ghostty   Skip Ghostty installation and config
#    --no-fonts     Skip font installation
#    --yazi         Install yazi + lazygit integration (opt-in)
#    --keep-tmux    Leave the tmux of this machine as it is
#    --local        Use the checkout ../rz-tmux-zengarden instead of
#                   the GitHub cache (test unpushed changes end-to-end)
#    --dry-run      Report what would be installed/patched; change nothing
#
#  Implementation lives in lib/*.sh; this file is the orchestrator.
# ============================================================

set -euo pipefail
export HOMEBREW_NO_ASK=1          # in a terminal it would ask before every program
PATH="$HOME/.local/bin:$PATH"          # a newer tmux than the system's; "ssh host command" does not look there

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib/log.sh
source "$SCRIPT_DIR/lib/log.sh"
# shellcheck source=lib/detect.sh
source "$SCRIPT_DIR/lib/detect.sh"
# shellcheck source=lib/packages.sh
source "$SCRIPT_DIR/lib/packages.sh"
# shellcheck source=lib/tmux.sh
source "$SCRIPT_DIR/lib/tmux.sh"
# shellcheck source=lib/ghostty.sh
source "$SCRIPT_DIR/lib/ghostty.sh"
# shellcheck source=lib/zengarden.sh
source "$SCRIPT_DIR/lib/zengarden.sh"
# shellcheck source=lib/yazi.sh
source "$SCRIPT_DIR/lib/yazi.sh"
# shellcheck source=lib/rc.sh
source "$SCRIPT_DIR/lib/rc.sh"

# ── Parse flags ───────────────────────────────────────────────
SKIP_GHOSTTY=false
SKIP_FONTS=false
INSTALL_YAZI=false
KEEP_TMUX=false
HEADLESS=false
LOCAL_MODE=false
DRY_RUN=false
for arg in "$@"; do
    case "$arg" in
        --headless)   HEADLESS=true; SKIP_GHOSTTY=true; SKIP_FONTS=true ;;
        --no-ghostty) SKIP_GHOSTTY=true ;;
        --no-fonts)   SKIP_FONTS=true ;;
        --yazi)       INSTALL_YAZI=true ;;
        --keep-tmux)  KEEP_TMUX=true ;;
        --local)      LOCAL_MODE=true ;;
        --dry-run)    DRY_RUN=true ;;
        -h|--help)    grep '^#' "$0" | sed -n '2,22p'; exit 0 ;;
        *)            die "Unknown option: $arg (see --help)" ;;
    esac
done

# Globals set by the lib modules as setup progresses
OS="" ARCH="" CURRENT_SHELL="" RC_FILE=""
SUDO="" PM_INSTALL="" PM_UPDATE="" PM_UPDATED=false
ZENGARDEN_DIR="" GHOSTTY_CONF="" ZSH_AUTOSUGGEST_SOURCE="" OMP_CONFIG=""

echo -e "${BOLD}"
echo "  ████████╗██╗   ██╗██╗    ███████╗███████╗███╗   ██╗██╗███╗   ██╗ ██████╗ "
echo "     ██╔══╝██║   ██║██║    ╚══███╔╝██╔════╝████╗  ██║██║████╗  ██║██╔════╝ "
echo "     ██║   ██║   ██║██║      ███╔╝ █████╗  ██╔██╗ ██║██║██╔██╗ ██║██║  ███╗"
echo "     ██║   ██║   ██║██║     ███╔╝  ██╔══╝  ██║╚██╗██║██║██║╚██╗██║██║   ██║"
echo "     ██║   ╚██████╔╝██║    ███████╗███████╗██║ ╚████║██║██║ ╚████║╚██████╔╝"
echo "     ╚═╝    ╚═════╝ ╚═╝    ╚══════╝╚══════╝╚═╝  ╚═══╝╚═╝╚═╝  ╚═══╝ ╚═════╝ "
echo -e "${RESET}"
echo "  Ghostty · oh-my-posh · tmux ZenGarden"
[[ "$HEADLESS" == true ]] && echo -e "  ${YELLOW}Headless mode — Ghostty and fonts skipped${RESET}"
[[ "$DRY_RUN"  == true ]] && echo -e "  ${MAGENTA}Dry-run mode — nothing will be changed${RESET}"
echo ""

# ── Run ───────────────────────────────────────────────────────
detect_platform
setup_package_manager          # Linux only (no-op on macOS)
install_homebrew               # macOS only (no-op on Linux)
install_core_packages          # git, curl, nano, tmux
install_oh_my_posh
install_zsh_autosuggestions
install_fonts
resolve_zengarden              # clone/update .cache, or --local sibling
setup_ghostty                  # app + config + zengarden-keys.conf
deploy_zengarden               # ~/.tmux.conf + ~/.tmux/scripts + live reload
deploy_posh_theme              # config/oh-my-posh.json → ~/.config/oh-my-posh/
deploy_file "$SCRIPT_DIR/config/nanorc" "$HOME/.nanorc" "nanorc"
setup_yazi                     # opt-in via --yazi
patch_shell_rc                 # ~/.config/zening/shell.sh + one line in the RC file
write_version

# ── Done ──────────────────────────────────────────────────────
echo ""
if [[ "$DRY_RUN" == true ]]; then
    success "Dry run complete — nothing was changed."
    exit 0
fi
success "All done!"
echo ""
[[ "$SKIP_GHOSTTY" == false ]] && echo "  • Ghostty: restart it, or Cmd+Shift+, to load the new config"
echo "  • New shells have everything; this one after:  source $RC_FILE"
echo "  • Keys on one page:  Option+i, or: zen keys"
[[ -r "$HOME/.config/zening/machines" ]] || echo "  • Machines for Option+s and sync-fleet.sh: see machines.example"
echo ""
