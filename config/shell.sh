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
        if tmux has-session 2>/dev/null; then tmux attach; else tmux new-session -s "$(hostname -s)"; fi && exit
        echo "tmux did not start; this is a plain shell."
    fi
fi

# ── ssh: leave no mouse codes behind after a lost connection ─
# Only on a terminal, and with ssh's own exit status: scripts and agents use
# this function too.
# (Written as `function` so that an alias of the same name is no syntax error; the alias wins.)
function ssh {
    local code=0
    TERM=xterm-256color command ssh "$@" || code=$?
    [ -t 1 ] && printf '\033[?1000l\033[?1002l\033[?1003l\033[?1006l\033[?1015l'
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
# 30 s or more: tmux marks the window (●) if you are elsewhere, like for an agent.
_zen_short() { case "$1" in ''|*[!0-9]*) return 1 ;; *) [ "$1" -lt 50000 ] ;; esac; }   # empty and -1 mean: no limit
_zen_long=${ZEN_BELL_AFTER:-30}
_zen_start=
_zen_done() {
    [ -n "$_zen_start" ] && [ $((SECONDS - _zen_start)) -ge "$_zen_long" ] && printf '\a'
    _zen_start=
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
    _zen_short "${HISTFILESIZE:-}" && HISTFILESIZE=50000
    shopt -s histappend
    if [[ "${PS0:-}" != *_zen_start* ]]; then
        # PS0 is shown when a command starts; this expands to nothing but notes the time
        PS0="${PS0:-}"'${_zen_long:$((_zen_start = SECONDS, 0)):0}'
        PROMPT_COMMAND[${#PROMPT_COMMAND[@]}]='_zen_done; history -a'
    fi
fi
