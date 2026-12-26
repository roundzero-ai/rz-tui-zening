# shellcheck shell=bash
# lib/packages.sh — Homebrew, core tools, tmux, oh-my-posh, autosuggestions, fonts
# (sourced by setup.sh)

install_homebrew() {
    [[ "$OS" == "Darwin" ]] || return 0
    if ! command -v brew &>/dev/null; then
        if [[ "$DRY_RUN" == true ]]; then
            would "install Homebrew"
            return 0
        fi
        info "Installing Homebrew"
        may_sudo || die "Homebrew needs an administrator: run setup.sh in a terminal on this Mac."
        NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        [[ -f /opt/homebrew/bin/brew ]] && eval "$(/opt/homebrew/bin/brew shellenv)"
    else
        success "$(brew --version | head -1)"
    fi
}

install_core_packages() {
    install_pkg git  || die "git is needed."
    install_pkg curl || die "curl is needed."

    # macOS ships pico 5.09 as /usr/bin/nano — it lacks bracketed paste support,
    # which causes multi-line paste into nano (inside tmux) to lose line breaks.
    # Install GNU nano via Homebrew so the modern version takes precedence.
    if [[ "$OS" == "Darwin" ]]; then
        if ! brew list nano &>/dev/null; then
            if [[ "$DRY_RUN" == true ]]; then
                would "install GNU nano via Homebrew"
            else
                info "Installing GNU nano (the one of macOS loses line breaks on paste)"
                brew install nano
            fi
        else
            success "GNU nano"
        fi
    fi

    setup_tmux || die "tmux is needed."
}

install_oh_my_posh() {
    if [[ "$OS" == Linux ]]; then install_program oh-my-posh
    elif command -v oh-my-posh &>/dev/null; then success "oh-my-posh"
    elif [[ "$DRY_RUN" == true ]]; then would "install oh-my-posh"
    else
        info "Installing oh-my-posh"
        brew install jandedobbeleer/oh-my-posh/oh-my-posh
    fi
}

install_zsh_autosuggestions() {
    ZSH_AUTOSUGGEST_SOURCE=""   # the line older versions put into the RC file; lib/rc.sh takes it out
    if [[ "$CURRENT_SHELL" != "zsh" ]]; then
        info "zsh-autosuggestions: only for zsh, left out"
        return 0
    fi
    if [[ "$OS" == "Darwin" ]]; then
        if ! command -v brew &>/dev/null; then
            # Fresh Mac in dry-run: Homebrew itself is still pending
            would "install zsh-autosuggestions via Homebrew"
            return 0
        fi
        local path
        path="$(brew --prefix)/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
        if [[ ! -f "$path" ]]; then
            if [[ "$DRY_RUN" == true ]]; then
                would "install zsh-autosuggestions via Homebrew"
            else
                info "Installing zsh-autosuggestions"
                brew install zsh-autosuggestions
            fi
        else
            success "zsh-autosuggestions"
        fi
        ZSH_AUTOSUGGEST_SOURCE="source $(brew --prefix)/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
    else
        local dir="$HOME/.zsh/zsh-autosuggestions" want have
        want=$(pinned zsh-autosuggestions)
        have=$(sed -n 's/^# v\([0-9.]*\)$/\1/p' "$dir/zsh-autosuggestions.zsh" 2>/dev/null | head -1) || true
        if [[ -n "$have" ]] && newer_or_same "$have" "$want"; then success "zsh-autosuggestions $have"
        elif [[ "$DRY_RUN" == true ]]; then would "install zsh-autosuggestions $want → $dir"
        else
            info "Installing zsh-autosuggestions $want"
            mkdir -p "$dir"
            if fetch zsh-autosuggestions "$dir/.new"; then mv -f "$dir/.new" "$dir/zsh-autosuggestions.zsh"; success "zsh-autosuggestions $want"; fi
        fi
        ZSH_AUTOSUGGEST_SOURCE="source $dir/zsh-autosuggestions.zsh"
    fi
}

install_fonts() {
    if [[ "$SKIP_FONTS" == true ]]; then
        info "Fonts: left out"
        return 0
    fi
    # macOS and a small Linux have no fc-list: look at the files
    if { fc-list; ls "$HOME/Library/Fonts" /Library/Fonts "$HOME/.local/share/fonts/JetBrainsMono" || true; } 2>/dev/null | grep -qi "JetBrainsMono.*Nerd"; then
        success "JetBrainsMono Nerd Font"
        return 0
    fi
    if [[ "$DRY_RUN" == true ]]; then
        would "install JetBrainsMono Nerd Font"
        return 0
    fi
    info "Installing JetBrainsMono Nerd Font"
    if [[ "$OS" == "Darwin" ]]; then
        brew install --cask font-jetbrains-mono-nerd-font
    else
        local font_dir="$HOME/.local/share/fonts/JetBrainsMono" file
        install_pkg xz "$(command -v apt-get &>/dev/null && echo xz-utils || echo xz)" || { warn "The font needs xz to unpack; left out"; return 0; }
        file=$(mktemp)
        fetch JetBrainsMono "$file" || return 0
        mkdir -p "$font_dir"
        tar -xJf "$file" -C "$font_dir"
        rm -f "$file"
        if command -v fc-cache &>/dev/null; then fc-cache -f "$font_dir" &>/dev/null || true; fi
        success "JetBrainsMono Nerd Font → $font_dir"
    fi
}
