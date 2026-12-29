# shellcheck shell=bash
# lib/tmux.sh — a current tmux (sourced by setup.sh)
#
# Ubuntu's own is years old, and links, keys and clipboard through two layers of
# tmux need a newer one. On Linux this puts our build of the official release
# (build/tmux.sh, .github/workflows/tmux.yml) into ~/.local/bin, without sudo.
# A tmux of 3.4 and one of 3.8 do not understand each other. So while one runs, the
# new one waits as ~/.local/bin/tmux.next, and config/shell.sh puts it in place at
# the first login without a running tmux. Nobody is locked out of their sessions.

TMUX_VERSION=$(pinned tmux)

# A tmux that runs keeps the faults of its version, also after an update: 3.6b once ended itself with every session
# in it, days after 3.8a was installed. Newer Linux ones cannot even talk to an old one and say so.
warn_old_server() {
    local runs
    if runs="$(tmux display-message -p '#{version}' 2>&1)"; then
        [[ "$runs" =~ ^[0-9] && "$runs" != "$1" ]] || return 0
        newer_or_same "$runs" "$1" && return 0
    elif [[ "$runs" == *mismatch* || "$runs" == *unexpectedly* ]]; then runs="an older version"
    else return 0; fi
    warn "The running tmux is still $runs, with its known faults; $1 is installed. When nothing works in it: tmux kill-server, then a new window"
}

# Fails only when there is no tmux at all afterwards
setup_tmux() {
    local have new
    have="$(tmux -V 2>/dev/null | awk '{print $2}')"
    if [[ -n "$have" ]] && { [[ "$KEEP_TMUX" == true ]] || newer_or_same "$have" "$TMUX_VERSION"; }; then
        [[ "$DRY_RUN" == true ]] || rm -f "$HOME/.local/bin/tmux.next"
        success "tmux $have"
        warn_old_server "$have"
        return 0
    fi
    if [[ "$("$HOME/.local/bin/tmux.next" -V 2>/dev/null)" == "tmux $TMUX_VERSION" ]]; then
        warn "tmux $TMUX_VERSION waits until the running tmux $have has ended. When nothing works in it: tmux kill-server, then a new window"
        return 0
    fi
    if [[ "$OS" == "Darwin" ]]; then
        [[ -n "$have" ]] || { install_pkg tmux; return; }
        warn "tmux $have is older than $TMUX_VERSION. When it suits you: brew upgrade tmux"
        return 0
    fi
    if [[ "$ARCH" == x86_64 || "$ARCH" == aarch64 ]]; then
        if [[ "$DRY_RUN" == true ]]; then would "install tmux $TMUX_VERSION → ~/.local/bin${have:+ (now $have)}"; return 0; fi
        info "Installing tmux $TMUX_VERSION${have:+ (now $have)}"
        mkdir -p "$HOME/.local/bin"
        new="$(mktemp "$HOME/.local/bin/.tmux.XXXXXX")"
        if fetch tmux "$new" && chmod 755 "$new" && [[ "$("$new" -V)" == "tmux $TMUX_VERSION" ]]; then
            if [[ -n "$have" ]] && tmux list-sessions &>/dev/null; then
                mv -f "$new" "$HOME/.local/bin/tmux.next"
                info "A tmux $have is running and stays; $TMUX_VERSION takes over at the first login after it has ended."
            else
                mv -f "$new" "$HOME/.local/bin/tmux"
                hash -r
                success "tmux $TMUX_VERSION"
            fi
            return 0
        fi
        rm -f "$new"
        warn "tmux $TMUX_VERSION is not installed${have:+; $have stays}"
    fi
    [[ -n "$have" ]] || install_pkg tmux
}
