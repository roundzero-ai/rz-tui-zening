#!/usr/bin/env bash
# ============================================================
#  tui_zening — verification gate
#
#  Must pass before any commit is pushed (see AGENTS.md).
#  Also run by CI (.github/workflows/verify.yml).
#
#    1. syntax of every shell script, and shellcheck (when installed)
#    2. setup.sh --dry-run against a throwaway $HOME writes nothing
#    3. repo invariants, and nothing private in this public repo
#    4. the tests: a real setup in a throwaway $HOME, real shells; needs the
#       checkout ../rz-tmux-zengarden (bash verify.sh --quick leaves them out)
# ============================================================

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

FAILURES=0

pass() { echo "  ok    $1"; }
fail() { echo "  FAIL  $1"; FAILURES=$((FAILURES + 1)); }

SHELL_FILES=(setup.sh bootstrap.sh sync-fleet.sh verify.sh build/*.sh lib/*.sh config/shell.sh)

echo "==> 1/4 shell scripts"
for f in "${SHELL_FILES[@]}"; do
    if bash -n "$f"; then pass "$f"; else fail "$f"; fi
done
if command -v zsh >/dev/null; then
    if zsh -n config/shell.sh; then pass "config/shell.sh in zsh"; else fail "config/shell.sh in zsh"; fi
fi
if command -v shellcheck >/dev/null; then
    if shellcheck -S warning -e SC1090,SC2034 -x "${SHELL_FILES[@]}"; then pass "shellcheck"; else fail "shellcheck"; fi
else
    echo "  skip  shellcheck not installed (CI runs it)"
fi

echo "==> 2/4 setup.sh --dry-run (throwaway \$HOME)"
FAKE_HOME="$(mktemp -d)"
if HOME="$FAKE_HOME" bash setup.sh --dry-run --headless > "$FAKE_HOME/dry-run.log" 2>&1; then
    pass "setup.sh --dry-run --headless exits 0"
else
    fail "setup.sh --dry-run --headless failed:"
    tail -20 "$FAKE_HOME/dry-run.log" | sed 's/^/        /'
fi
# Dry run must not create anything in $HOME.
# Tool-internal caches don't count: brew/oh-my-posh write their own caches
# (e.g. Library/Caches/Homebrew) even for read-only queries.
LEAKED="$(find "$FAKE_HOME" -mindepth 1 \
    -not -name 'dry-run.log' \
    -not -path "$FAKE_HOME/Library" \
    -not -path "$FAKE_HOME/Library/Caches*" \
    -not -path "$FAKE_HOME/.cache*" \
    2>/dev/null)"
if [[ -z "$LEAKED" ]]; then
    pass "dry run wrote nothing to \$HOME"
else
    fail "dry run leaked files into \$HOME:"
    echo "$LEAKED" | sed 's/^/        /'
fi
rm -rf "$FAKE_HOME"

echo "==> 3/4 repo invariants"
if [[ -L CLAUDE.md && "$(readlink CLAUDE.md)" == "AGENTS.md" ]]; then
    pass "CLAUDE.md is a symlink to AGENTS.md"
else
    fail "CLAUDE.md must be a symlink to AGENTS.md"
fi
# The boundary: only the interface of tmux-zengarden is used, and no key or option of tmux is set here
code=(setup.sh bootstrap.sh sync-fleet.sh lib/*.sh config/shell.sh)
if found=$(grep -noE '(\$ZENGARDEN_DIR|\.tmux/scripts|tmux-zengarden)/[A-Za-z._-]+' "${code[@]}" | grep -vE '/(tmux\.conf|ghostty-keys\.conf|deploy\.sh|zen\.sh|\.git)$'); then
    fail "more of tmux-zengarden is used than its interface:"; echo "$found"
else pass "uses only the interface of tmux-zengarden"; fi
# On Linux only lib/download.sh fetches programs (Homebrew has checksums of its own)
if found=$(grep -nE 'curl +-|wget |git clone' setup.sh lib/*.sh config/shell.sh | grep -vE '^lib/download\.sh|^[^:]+:[0-9]+: *#|Homebrew/install|ZENGARDEN_REPO'); then
    fail "a download past lib/pins.txt:"; echo "$found"
else pass "downloads only what lib/pins.txt names"; fi
if bad=$(grep -v '^#' lib/pins.txt | grep -vE '^[A-Za-z-]+ +[0-9][0-9a-z.]* +[0-9a-f]{64} [0-9a-f]{64}$'); then fail "lib/pins.txt:"; echo "$bad"; else pass "every pin has its two checksums"; fi
# The palette of tmux-zengarden (its AGENTS.md, "The look")
if found=$(grep -noE '#[0-9a-fA-F]{6}\b|[34]8;5;[0-9]+' config/oh-my-posh.json config/shell.sh lib/*.sh bootstrap.sh | grep -vE '(#(5fafff|87d787|d7afff|ffaf00|ff5f5f|080808)|;(75|114|183|214|203|244))$'); then
    fail "a colour outside the palette:"; echo "$found"
else pass "one palette"; fi
if found=$(grep -nE 'tmux +(-[A-Za-z]+ +)*(bind|bind-key|unbind|unbind-key|set|set-option|setw|set-window-option|set-hook|source|source-file) ' "${code[@]}" | grep -vE '^[^:]+:[0-9]+: *#'); then
    fail "tmux is configured here; that belongs to tmux-zengarden:"; echo "$found"
else pass "sets no tmux option, binds no key"; fi
if grep -q '^config-file = ?zengarden-keys.conf' config/ghostty; then
    pass "config/ghostty includes zengarden-keys.conf"
else
    fail "config/ghostty is missing the 'config-file = ?zengarden-keys.conf' include"
fi
if grep -qE '^keybind' config/ghostty; then
    fail "config/ghostty defines keybinds — they belong in rz-tmux-zengarden/ghostty-keys.conf"
else
    pass "config/ghostty defines no keybinds (keymap owned by tmux-zengarden)"
fi

# Addresses and home folders; and, where the list of machines exists, every name in it
# (the public GitHub name is no leak)
private='(^|[^0-9.])(10|127|192\.168|172\.(1[6-9]|2[0-9]|3[01]))(\.[0-9]{1,3}){2,3}([^0-9]|$)|/(Users|home)/[a-z]'
if found=$(git grep -nIE "$private" -- . ':!verify.sh'); then fail "private address or folder:"; echo "$found"; else pass "no addresses, no home folders"; fi
machines="$HOME/.config/zening/machines"
if [[ -r "$machines" ]]; then
    names=$(sed 's/#.*//' "$machines" | awk 'NF {print $1}' | tr '=@' '\n\n' | grep -E '.{4,}' | sort -u)
    if [[ -n "$names" ]] && git grep -hI '' | sed 's/roundzero-ai//g' | grep -wF "$names" >/dev/null; then fail "a name from $machines is in this repo"; else pass "no machine of yours is named"; fi
fi

echo "==> 4/4 tests"
if [[ "${1:-}" == --quick ]]; then
    echo "  skip  --quick"
elif [[ ! -f ../rz-tmux-zengarden/tmux.conf ]]; then
    fail "the tests need the checkout ../rz-tmux-zengarden"
elif python3 tests/run.py; then
    pass "tests"
else
    fail "tests"
fi

echo ""
if [[ "$FAILURES" -gt 0 ]]; then
    echo "verify: $FAILURES check(s) FAILED — do not push."
    exit 1
fi
echo "verify: all checks passed."
