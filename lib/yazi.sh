# shellcheck shell=bash
# lib/yazi.sh — yazi file manager + lazygit integration, opt-in via --yazi
# (sourced by setup.sh)

setup_yazi() {
    # Asked for once is enough: where our config is, it stays current
    [[ "$INSTALL_YAZI" == true ]] || grep -qs '^# yazi.toml — tui_zening' "$HOME/.config/yazi/yazi.toml" || return 0

    local tool
    for tool in yazi lazygit; do
        if [[ "$OS" == Linux ]]; then install_program "$tool"
        elif command -v "$tool" &>/dev/null; then success "$tool"
        elif [[ "$DRY_RUN" == true ]]; then would "install $tool"
        else info "Installing $tool"; brew install "$tool"; fi
    done

    # Deploy yazi config files
    local yazi_conf_dir="$HOME/.config/yazi" f
    for f in yazi.toml keymap.toml theme.toml; do
        deploy_file "$SCRIPT_DIR/config/yazi/$f" "$yazi_conf_dir/$f" "yazi $f"
    done
}
