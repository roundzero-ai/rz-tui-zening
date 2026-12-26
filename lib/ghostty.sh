# shellcheck shell=bash
# lib/ghostty.sh — Ghostty install + config deployment (sourced by setup.sh)
#
# Two files are deployed into the Ghostty config dir:
#   config               — appearance/behavior (this repo: config/ghostty)
#   zengarden-keys.conf  — tmux keymap aliases (from tmux-zengarden: ghostty-keys.conf)
# The main config includes the keys file via `config-file = ?zengarden-keys.conf`.

setup_ghostty() {
    if [[ "$SKIP_GHOSTTY" == true ]]; then
        info "Ghostty: left out"
        return 0
    fi

    if [[ "$OS" == "Darwin" ]]; then
        # macOS: install via Homebrew cask if not present
        if ! command -v ghostty &>/dev/null && [[ ! -d "/Applications/Ghostty.app" ]]; then
            if [[ "$DRY_RUN" == true ]]; then
                would "install Ghostty via Homebrew cask"
            else
                info "Installing Ghostty"
                brew install --cask ghostty
            fi
        else
            success "Ghostty"
        fi
        GHOSTTY_CONF_DIR="$HOME/Library/Application Support/com.mitchellh.ghostty"
    else
        # Linux: package manager first, then snap
        if command -v ghostty &>/dev/null; then
            success "Ghostty"
        elif [[ "$DRY_RUN" == true ]]; then
            would "install Ghostty (package manager, then snap)"
        elif pm_has ghostty && may_install && $PM_INSTALL ghostty; then
            success "Ghostty"
        elif command -v snap &>/dev/null && may_install && $SUDO snap install ghostty --classic; then
            success "Ghostty"
        else
            warn "Ghostty: neither the package manager nor snap has it. By hand: https://ghostty.org/docs/install/binary"
            SKIP_GHOSTTY=true
        fi
        GHOSTTY_CONF_DIR="$HOME/.config/ghostty"
    fi

    [[ "$SKIP_GHOSTTY" == true ]] && return 0

    GHOSTTY_CONF="$GHOSTTY_CONF_DIR/config"
    deploy_file "$SCRIPT_DIR/config/ghostty" "$GHOSTTY_CONF" "Ghostty config"

    # Keymap layer from tmux-zengarden (see header comment)
    if [[ -n "$ZENGARDEN_DIR" && -f "$ZENGARDEN_DIR/ghostty-keys.conf" ]]; then
        deploy_file "$ZENGARDEN_DIR/ghostty-keys.conf" "$GHOSTTY_CONF_DIR/zengarden-keys.conf" "Ghostty keys"
    elif [[ "$DRY_RUN" == true ]]; then
        would "deploy zengarden-keys.conf (after tmux-zengarden clone)"
    else
        warn "ghostty-keys.conf is not in the tmux-zengarden checkout: Ghostty gets no keys"
    fi
}
