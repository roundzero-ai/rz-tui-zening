# shellcheck shell=bash
# lib/tmux.sh — a current tmux (sourced by setup.sh)
#
# Ubuntu's own is years old, and links, keys and clipboard through two layers of
# tmux need a newer one. On Linux this puts our build of the official release
# (build/tmux.sh, .github/workflows/tmux.yml) into ~/.local/bin, without sudo.
# A tmux of 3.4 and one of 3.8 do not understand each other. So while one runs, the
# new one waits as ~/.local/bin/tmux.next, and config/shell.sh puts it in place at
# the first login without a running tmux. Nobody is locked out of their sessions.

TMUX_VERSION="3.8a"
TMUX_SHA256_x86_64="e6b98e06d33cc35eca88be11b12efb5b3d83cd8a7718020bf16aa223c7bb48d0"
TMUX_SHA256_aarch64="8eb41fb2cf64d704c9fb6718d22edc4ff99b1322eee1c0c12052593ee5cb9e6c"

# Fails only when there is no tmux at all afterwards
setup_tmux() {
    local have sum new
    have="$(tmux -V 2>/dev/null | awk '{print $2}')"
    if [[ -n "$have" && ( "$KEEP_TMUX" == true || "$(printf '%s\n%s\n' "$have" "$TMUX_VERSION" | sort -V | tail -1)" == "$have" ) ]]; then
        [[ "$DRY_RUN" == true ]] || rm -f "$HOME/.local/bin/tmux.next"
        info "tmux $have — already installed."
        return 0
    fi
    if [[ "$("$HOME/.local/bin/tmux.next" -V 2>/dev/null)" == "tmux $TMUX_VERSION" ]]; then
        info "tmux $TMUX_VERSION waits until the running tmux $have has ended."
        return 0
    fi
    if [[ "$OS" == "Darwin" ]]; then
        [[ -n "$have" ]] || { install_pkg tmux; return; }
        warn "tmux $have is older than $TMUX_VERSION. When it suits you: brew upgrade tmux"
        return 0
    fi
    sum="TMUX_SHA256_$ARCH"
    if [[ -n "${!sum:-}" ]]; then
        if [[ "$DRY_RUN" == true ]]; then would "install tmux $TMUX_VERSION → ~/.local/bin (now: ${have:-none})"; return 0; fi
        info "Installing tmux $TMUX_VERSION (now: ${have:-none})..."
        mkdir -p "$HOME/.local/bin"
        new="$(mktemp "$HOME/.local/bin/.tmux.XXXXXX")"
        if curl -fsSL --retry 3 -o "$new" "https://github.com/roundzero-ai/rz-tui-zening/releases/download/tmux-$TMUX_VERSION/tmux-$TMUX_VERSION-linux-$ARCH" \
            && echo "${!sum}  $new" | sha256sum -c --quiet - \
            && chmod 755 "$new" && [[ "$("$new" -V)" == "tmux $TMUX_VERSION" ]]; then
            if [[ -n "$have" ]] && tmux list-sessions &>/dev/null; then
                mv -f "$new" "$HOME/.local/bin/tmux.next"
                info "A tmux $have is running and stays; $TMUX_VERSION takes over at the first login after it has ended."
            else
                mv -f "$new" "$HOME/.local/bin/tmux"
                hash -r
            fi
            return 0
        fi
        rm -f "$new"
        warn "tmux $TMUX_VERSION could not be installed; ${have:+tmux $have stays}"
    fi
    [[ -n "$have" ]] || install_pkg tmux
}
