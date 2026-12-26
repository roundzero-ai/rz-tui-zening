#!/usr/bin/env bash
# The one line of the README on a machine that has nothing yet; only for throwaway machines (CI).
#   docker run --rm -v "$PWD:/repo:ro" ubuntu:24.04 /repo/tests/fresh.sh     as root: makes a user and goes on as that one
#   tests/fresh.sh here                                                                      as that user
#   FULL=1 ...                                                                               also the font, yazi and lazygit
#   PASSWORD=1 ...                                                                           sudo asks for one; it is typed once
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "${1:-}" != here ]]; then
    # What a new server has: curl and sudo, no git
    if command -v apt-get >/dev/null; then apt-get update -qq; apt-get install -qqy curl ca-certificates sudo >/dev/null
    elif command -v dnf >/dev/null; then dnf install -qy curl sudo; fi
    useradd -m -s /bin/bash me
    if [[ -z "${PASSWORD:-}" ]]; then
        echo 'me ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/me
        exec sudo -iu me env FULL="${FULL:-}" bash "$REPO/tests/fresh.sh" here
    fi
    echo 'me:new-machine' | chpasswd
    echo 'me ALL=(ALL) ALL' > /etc/sudoers.d/me
    if command -v apt-get >/dev/null; then apt-get install -qqy expect >/dev/null; else dnf install -qy expect; fi
    exec expect "$REPO/tests/password.exp" "$REPO"
fi

[[ "$(uname)" == Darwin || -z "$(command -v git)" ]] || { echo "git is there already: not a fresh machine"; exit 1; }
# GitHub main is this checkout for the test
printf '[safe]\n\tdirectory = *\n[url "file://%s"]\n\tinsteadOf = https://github.com/roundzero-ai/rz-tui-zening.git\n' "$REPO" > ~/.gitconfig
start=$SECONDS
flags=(--headless)
[[ -n "${FULL:-}" ]] && flags=(--yazi)              # Ghostty too, where the system has it
[[ "$(uname)" == Darwin ]] && flags=()          # there everything, with Ghostty and the font
# The line of the README; nobody there to answer anything
bash -s -- ${flags[@]+"${flags[@]}"} < "$REPO/bootstrap.sh"
echo "== setup took $((SECONDS - start)) s; a second run changes nothing and is quick"
bash -s -- ${flags[@]+"${flags[@]}"} < "$REPO/bootstrap.sh" > ~/second.log 2>&1 || { cat ~/second.log; exit 1; }

shell=$(basename "${SHELL:-/bin/bash}")
bad=0
check() { local what=$1; shift; if "$@" >/dev/null 2>&1; then echo "ok    $what"; else echo "FAIL  $what"; bad=1; fi; }
in_shell() { ZEN_NO_TMUX=1 "$shell" -ic "$1" 2>/dev/null; }
check "current tmux in a new shell"  in_shell 'tmux -V | grep -E "tmux (3[.]([89]|[1-9][0-9])|[4-9])"'
check "prompt program"               in_shell 'command -v oh-my-posh'
if [[ -n "${FULL:-}" ]]; then
    check "yazi and lazygit"         in_shell 'yazi --version && lazygit --version'
    check "the font"                 bash -c 'ls ~/.local/share/fonts/JetBrainsMono | grep -q "NerdFontMono-Regular"'
fi
check "zen"                          in_shell 'zen list || type zen'
check "keys and status scripts"      test -x "$HOME/.tmux/scripts/agents.sh"
check "nothing left to do by hand"   bash -c '! grep -E "needs sudo|Installing|kept as|not found" ~/second.log'
grep -E "needs sudo|Installing|kept as|not found" ~/second.log || true
command -v python3 >/dev/null || sudo sh -c 'apt-get install -qqy python3 || dnf install -qy python3' >/dev/null 2>&1       # only for this test
if [[ "$(uname)" == Darwin ]]; then
    check "Ghostty"                  test -d /Applications/Ghostty.app
    check "its settings and keys"    test -s "$HOME/Library/Application Support/com.mitchellh.ghostty/zengarden-keys.conf"
    check "the font"                 bash -c 'ls ~/Library/Fonts /Library/Fonts | grep -qi "JetBrainsMono.*Nerd"'
fi
# A login over ssh lands in tmux, with our keys and without an error
export TERM=xterm-256color
SSH_TTY=/dev/x python3 -c 'import os,pty,sys
pid, fd = pty.fork()
if pid == 0: os.execvp(sys.argv[1], [sys.argv[1], "-il"])
try:
    while os.read(fd, 9999): pass
except OSError: pass' "$shell" & login=$!
sleep 8
PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"
check "an ssh login is in tmux"      bash -c 'tmux list-clients | grep -q .'
check "its keys are ours"            bash -c 'tmux list-keys -T root | grep -q zen.sh'
check "no message of an error"       bash -c '! tmux show-messages | grep -iE "error|unknown|invalid"'
tmux kill-server 2>/dev/null || true
kill $login 2>/dev/null || true                     # without tmux it goes on as a plain shell
exit $bad
