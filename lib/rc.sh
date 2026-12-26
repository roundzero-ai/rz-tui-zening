# shellcheck shell=bash
# lib/rc.sh — the one line in the shell's RC file (sourced by setup.sh)
#
# Everything we do in a shell is in config/shell.sh, replaced on every run. The
# RC file holds only the line that loads it. Until December 2026 the blocks were
# pasted into the RC file itself, where no later version could reach them;
# legacy_blocks lists them, so they can be taken out.

RC_LINE='[ -f "$HOME/.config/zening/shell.sh" ] && . "$HOME/.config/zening/shell.sh"  # tui_zening'

# Each block exactly as it was added, ended by a line with only %%
legacy_blocks() {
    cat <<BLOCKS
export TERM=xterm-256color
%%
export CLICOLOR=1
%%
# oh-my-posh shell prompt
if [ "\$TERM_PROGRAM" != "Apple_Terminal" ]; then
  eval "\$(oh-my-posh init ${CURRENT_SHELL} --config ${HOME}/.config/oh-my-posh/zengarden.json)"
fi
%%
eval "\$(oh-my-posh init ${CURRENT_SHELL} --config ~/.config/oh-my-posh/zengarden.json)"
%%
${ZSH_AUTOSUGGEST_SOURCE:-# none}
%%
BLOCKS
    cat <<'BLOCKS'
# tui_zening: auto-attach tmux on interactive Ghostty or SSH shell.
# Attaches to any existing session if one is live; otherwise starts a new
# one named after the short hostname.
if [ -z "$TMUX" ] && [ -t 1 ] && { [ -n "$SSH_TTY" ] || [ "$TERM_PROGRAM" = "ghostty" ]; }; then
  if tmux ls >/dev/null 2>&1; then
    exec tmux attach
  else
    exec tmux new-session -s "$(hostname -s)"
  fi
fi
%%
# yazi shell wrapper: `y` to launch yazi and cd into the last directory on exit
function y() {
    local tmp cwd
    tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
    yazi "$@" --cwd-file="$tmp"
    if cwd="$(command cat -- "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
        builtin cd -- "$cwd"
    fi
    rm -f -- "$tmp"
}
%%
# ssh_mouse_reset — clear tmux mouse tracking after SSH disconnect
ssh() {
    command ssh "$@"
    printf '\033[?1000l\033[?1002l\033[?1003l\033[?1006l\033[?1015l'
}
%%
BLOCKS
}

# Whether the shell itself can read this text
readable() { printf '%s' "$1" | "$CURRENT_SHELL" -n 2>/dev/null; }

patch_shell_rc() {
    deploy_file "$SCRIPT_DIR/config/shell.sh" "$HOME/.config/zening/shell.sh" "shell settings"

    local before='' after block='' line removed=0 shorter
    [[ -f "$RC_FILE" ]] && before=$'\n'"$(cat "$RC_FILE")"$'\n'
    after=$before

    # Only exact copies go; a block you changed yourself stays
    while IFS= read -r line; do
        if [[ "$line" != '%%' ]]; then
            block+="$line"$'\n'
            continue
        fi
        if [[ "$after" == *$'\n'"$block"* ]]; then
            # Not out of the middle of something of yours, like the only line of an `if`
            shorter=${after/$'\n'"$block"/$'\n'}
            if readable "$shorter" || ! readable "$after"; then
                after=$shorter
                removed=$((removed + 1))
            fi
        fi
        block=''
    done <<< "$(legacy_blocks)"

    [[ "$after" == *'# tui_zening'$'\n'* ]] || after+=$'\n'"$RC_LINE"$'\n'

    if [[ "$after" == "$before" ]]; then
        info "$RC_FILE: up to date."
    elif [[ "$DRY_RUN" == true ]]; then
        would "change $RC_FILE: take out $removed old block(s), load ~/.config/zening/shell.sh"
    else
        [[ -f "$RC_FILE" ]] && cp -p "$RC_FILE" "$RC_FILE.bak.$(date +%Y%m%d_%H%M%S)"
        # Written into the same file, so a link and its permissions stay
        printf '%s' "${after#$'\n'}" > "$RC_FILE"
        success "$RC_FILE: $removed old block(s) taken out; loads ~/.config/zening/shell.sh (the old file is kept beside it)"
    fi

    for line in 'tui_zening: auto-attach tmux' 'ssh_mouse_reset' 'yazi-cwd.XXXXXX'; do
        if [[ "$after" == *"$line"* ]]; then
            warn "$RC_FILE still has a changed copy of the old block '$line'. It wins or loses by its position: please take it out by hand."
        fi
    done
}
