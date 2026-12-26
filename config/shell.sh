# shellcheck shell=bash
# ============================================================
#  tui_zening — the shell part, for bash and zsh
#
#  setup.sh puts this file at ~/.config/zening/shell.sh and one line in the
#  shell's RC file loads it. Every setup run replaces it: change it in the repo,
#  and keep your own settings in the RC file.
#
#  A plain shell once, without tmux:  ZEN_NO_TMUX=1 bash   (or zsh)
# ============================================================

case $- in *i*) ;; *) return 0 ;; esac

for _zen_dir in /opt/homebrew/bin "$HOME/.local/bin"; do
    case ":$PATH:" in
        *":$_zen_dir:"*) ;;
        *) [ -d "$_zen_dir" ] && export PATH="$_zen_dir:$PATH" ;;
    esac
done
unset _zen_dir

# ── tmux by itself in Ghostty and over ssh ───────────────────
# Any live session, else a new one named after the machine. No `exec`: when tmux
# cannot start, you get a plain shell instead of a closed connection.
if [ -z "${TMUX:-}" ]; then
    export TERM=xterm-256color     # known everywhere, unlike xterm-ghostty; inside tmux its own name stays
    if [ -z "${ZEN_NO_TMUX:-}" ] && [ -t 0 ] && [ -t 1 ] && command -v tmux >/dev/null 2>&1 &&
        { [ -n "${SSH_TTY:-}" ] || [ "${TERM_PROGRAM:-}" = ghostty ]; }; then
        # A newer tmux waits for the old one to end (lib/tmux.sh)
        if [ -x "$HOME/.local/bin/tmux.next" ] && ! tmux has-session 2>/dev/null; then
            mv -f "$HOME/.local/bin/tmux.next" "$HOME/.local/bin/tmux" && hash -r
        fi
        if tmux has-session 2>/dev/null; then tmux attach; else tmux new-session -s "$(hostname -s)"; fi && exit
        printf '  \033[38;5;214m!\033[0m tmux did not start; this is a plain shell\n'
    fi
fi

# ── No stray characters after a lost connection or a crash ───
# A program that dies cannot switch off what it switched on: reports of mouse,
# clicks and tab changes, its own encoding of keys. Those then appear as text
# (^[[I, 35;10;10M, 5;99~). Before every prompt they are switched off here.
_zen_reset() {
    [ -t 1 ] && printf '\033[?1000l\033[?1002l\033[?1003l\033[?1006l\033[?1015l\033[?1004l\033[?2031l\033[>4m\033[0m\033[?1l\033>\033[?25h'
}
# After a lost connection also: leave the far side's full screen, its scroll
# area, colours and cursor, and drop what arrived in the meantime.
_zen_lost() {
    local REPLY
    # Only if there is a full screen to leave: else the cursor would jump to where
    # the last one began, and the prompt overwrite what you see
    if [ -z "${TMUX_PANE:-}" ] || [ "$(tmux display-message -p -t "$TMUX_PANE" '#{alternate_on}' 2>/dev/null)" = 1 ]; then
        printf '\033[?1049l'
    fi
    printf '\0337\033[r\0338\033[0m\033(B\017\033[0 q\033[<9u\r'
    _zen_reset
    [ -t 0 ] || return 0
    if [ -n "${ZSH_VERSION:-}" ]; then while read -r -s -k 1 -t 0.05; do :; done
    else while read -r -s -n 1 -t 0.05; do :; done; fi 2>/dev/null
}

# ssh with its own exit status: scripts and agents use this function too.
# 255 is ssh's own end (connection lost, or ~.); above 128, killed.
# (Written as `function` so that an alias of the same name is no syntax error; the alias wins.)
# At the keyboard it also notices a dead connection (a closed lid, lost Wi-Fi) within
# a minute instead of hanging, unless your ~/.ssh/config says how long.
function ssh {
    local code=0 start=$SECONDS
    if [ -t 0 ] && [ -t 1 ]; then
        case "$(command ssh -G "$@" 2>/dev/null)" in *"serveraliveinterval 0"*) set -- -o ServerAliveInterval=15 "$@" ;; esac
    fi
    TERM=xterm-256color command ssh "$@" || code=$?
    if [ "$code" -gt 128 ] && [ -t 1 ]; then
        _zen_lost
        [ "$code" = 255 ] && [ $((SECONDS - start)) -gt 5 ] && printf '  \033[38;5;244m·\033[0m Option+s, or zen ssh NAME, connects again by itself\n'
    fi
    return "$code"
}

# zen: the actions behind the tmux keys (zen keys, zen go NAME, ...)
function zen { "$HOME/.tmux/scripts/zen.sh" "$@"; }

# y: yazi, and stay in the folder where you left it
if command -v yazi >/dev/null 2>&1; then
    function y {
        local tmp cwd
        tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
        yazi "$@" --cwd-file="$tmp"
        cwd="$(command cat -- "$tmp")"
        rm -f -- "$tmp"
        if [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then builtin cd -- "$cwd" || return; fi
    }
fi

[ "$(uname)" = Darwin ] && export CLICOLOR=1

# ── Prompt ───────────────────────────────────────────────────
if [ "${TERM_PROGRAM:-}" != Apple_Terminal ] && command -v oh-my-posh >/dev/null 2>&1; then
    if [ -n "${ZSH_VERSION:-}" ]; then _zen_shell=zsh; else _zen_shell=bash; fi
    eval "$(oh-my-posh init "$_zen_shell" --config "$HOME/.config/oh-my-posh/zengarden.json")"
    unset _zen_shell
fi

# ── History: long, and written at once ───────────────────────
# A closed window or a dropped connection loses nothing.
#
# ── Bell after a long command ────────────────────────────────
# 30 s or more: tmux marks the tab (●) if you are elsewhere, like for an agent.
_zen_short() { case "$1" in ''|*[!0-9]*) return 1 ;; *) [ "$1" -lt 50000 ] ;; esac; }   # empty and -1 mean: no limit
_zen_long=${ZEN_BELL_AFTER:-30}
_zen_start=
_zen_done() {
    [ -n "$_zen_start" ] && [ $((SECONDS - _zen_start)) -ge "$_zen_long" ] && printf '\a'
    _zen_start=
    _zen_reset
}
if [ -n "${ZSH_VERSION:-}" ]; then
    _zen_short "${HISTSIZE:-}" && HISTSIZE=50000
    _zen_short "${SAVEHIST:-}" && SAVEHIST=50000
    setopt INC_APPEND_HISTORY HIST_IGNORE_DUPS
    _zen_begin() { _zen_start=$SECONDS; }
    autoload -Uz add-zsh-hook
    add-zsh-hook preexec _zen_begin
    add-zsh-hook precmd _zen_done

    for _zen_file in /opt/homebrew /usr/local /usr "$HOME/.zsh"; do
        case "$_zen_file" in "$HOME"/*) ;; *) _zen_file="$_zen_file/share" ;; esac
        _zen_file="$_zen_file/zsh-autosuggestions/zsh-autosuggestions.zsh"
        if [ -r "$_zen_file" ]; then . "$_zen_file"; break; fi
    done
    unset _zen_file
else
    _zen_short "${HISTSIZE:-}" && HISTSIZE=50000
    if _zen_short "${HISTFILESIZE:-}"; then
        # The usual .bashrc sets 2000, and bash cuts ~/.bash_history at that very
        # moment, before this line. So the long history has a file of its own.
        if [ "${HISTFILE:-}" = "$HOME/.bash_history" ]; then
            [ -e "$HISTFILE.long" ] || (umask 077; cat "$HISTFILE" > "$HISTFILE.long") 2>/dev/null
            [ -w "$HISTFILE.long" ] && HISTFILE="$HISTFILE.long"
        fi
        HISTFILESIZE=50000
    fi
    shopt -s histappend
    if [[ "${PS0:-}" != *_zen_start* ]]; then
        # PS0 is shown when a command starts; this expands to nothing but notes the time
        PS0="${PS0:-}"'${_zen_long:$((_zen_start = SECONDS, 0)):0}'
        PROMPT_COMMAND[${#PROMPT_COMMAND[@]}]='_zen_done; history -a'
    fi
fi
