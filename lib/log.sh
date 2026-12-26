# shellcheck shell=bash
# lib/log.sh — output helpers and dry-run primitives (sourced by setup.sh)

# The colours of tmux-zengarden (its AGENTS.md, "The look"), for a person only: no codes in a log
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    SKY=$'\033[38;5;75m' GREEN=$'\033[38;5;114m' AMBER=$'\033[38;5;214m' CORAL=$'\033[38;5;203m' VIOLET=$'\033[38;5;183m' GREY=$'\033[38;5;244m' RESET=$'\033[0m'
else
    SKY='' GREEN='' AMBER='' CORAL='' VIOLET='' GREY='' RESET=''
fi

success() { echo "  ${GREEN}✓${RESET} $1"; }               # is there now
info()    { echo "  ${GREY}·${RESET} $1"; }                # happens, or is left out
warn()    { echo "  ${AMBER}!${RESET} $1"; }               # look here
die()     { echo "  ${CORAL}✗${RESET} $1" >&2; exit 1; }

# Dry-run: announce a mutation that is being skipped.
would()   { echo "  ${VIOLET}?${RESET} would $1"; }

same() { [[ -f "$2" && "$(cksum < "$1")" == "$(cksum < "$2")" ]]; }          # a small Fedora has no cmp

# Copy a file into place, backing up any existing non-identical target.
# Usage: deploy_file <src> <dst> <label>
deploy_file() {
    local src="$1" dst="$2" label="$3"
    if same "$src" "$dst"; then
        success "$label"
        return 0
    fi
    if [[ "$DRY_RUN" == true ]]; then
        would "deploy $label → $dst"
        return 0
    fi
    mkdir -p "$(dirname "$dst")"
    if [[ -f "$dst" ]]; then
        local bak
        bak="${dst}.bak.$(date +%Y%m%d_%H%M%S)"
        cp "$dst" "$bak"
        info "$label: the old one is kept as $bak"
        # The three newest are enough
        find "$(dirname "$dst")" -maxdepth 1 -name "$(basename "$dst").bak.*" | sort -r | tail -n +4 | while IFS= read -r bak; do rm -f "$bak"; done
    fi
    # By rename: a program reading the file sees the old or the new one, never half
    cp "$src" "$dst.new"
    mv -f "$dst.new" "$dst"
    success "$label → $dst"
}
