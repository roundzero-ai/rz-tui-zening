#!/usr/bin/env bash
# ============================================================
#  tui_zening — fleet sync
#
#  Brings every machine of your list to GitHub main, all at once:
#  runs bootstrap.sh there (clone or pull, then setup.sh).
#
#  Usage:
#    bash sync-fleet.sh               # all machines
#    bash sync-fleet.sh mini big      # only those (part of a name is enough)
#    bash sync-fleet.sh --check       # change nothing: who runs what
#
#  The list is ~/.config/zening/machines (see machines.example), private and
#  never in this repo. It is copied to each machine, so Option+s works there.
#
#  Needs ssh keys on the machines. A machine that lacks a system package says so;
#  run setup.sh once in a terminal there, for the sudo password.
# ============================================================

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/lib/log.sh"
MACHINES="$HOME/.config/zening/machines"
[[ -r "$MACHINES" ]] || MACHINES="$HERE/machines.local"      # the place until December 2026
[[ -r "$MACHINES" ]] || {
    warn "No list of machines yet:  mkdir -p ~/.config/zening && cp $HERE/machines.example ~/.config/zening/machines" >&2
    exit 1
}

CHECK=false
FILTER=()
for arg in "$@"; do
    case "$arg" in
        --check) CHECK=true ;;
        -*)      warn "Unknown option: $arg (there is only --check)" >&2; exit 2 ;;
        *)       FILTER+=("$arg") ;;
    esac
done

main_of() { git ls-remote "https://github.com/roundzero-ai/$1.git" refs/heads/main 2>/dev/null | cut -c1-7; }
WANT="$(main_of rz-tui-zening) $(main_of rz-tmux-zengarden)"
[[ "$WANT" =~ ^[0-9a-f]{7}\ [0-9a-f]{7}$ ]] || { die "GitHub does not answer"; }
if [[ "$CHECK" == false && "$(git -C "$HERE" rev-parse --short=7 HEAD 2>/dev/null)" != "${WANT% *}" ]]; then
    warn "This checkout is not GitHub main; the machines get GitHub main (${WANT% *})"
fi

LOGS="$(mktemp -d)"
trap 'rm -rf "$LOGS"' EXIT

# On that machine; the one we are on is reached without ssh
remote() {
    local target="$1"
    shift
    if "$HOME/.tmux/scripts/zen.sh" here "$target" 2>/dev/null; then bash -c "$*"; else far "$target" "$@"; fi
}
far() { ssh -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=15 "$@"; }

# One machine, in the background; the last line of its log is what the summary says
one() {
    local target="$1" flags="$2" version
    if [[ "$CHECK" == false ]]; then
        # shellcheck disable=SC2029  # the flags are meant for the far side
        remote "$target" "ZEN_UNATTENDED=1 bash -s -- $flags" < "$HERE/bootstrap.sh" || { echo "✗ failed (see above)"; return; }
        remote "$target" 'cat > ~/.config/zening/machines.new && mv ~/.config/zening/machines.new ~/.config/zening/machines' < "$MACHINES" \
            || { echo "✗ the list of machines could not be copied"; return; }
    fi
    version=$(remote "$target" 'echo "version $(cat ~/.config/zening/version 2>/dev/null || echo none)"' | sed -n 's/^version //p')
    case "$version" in
        "")      echo "✗ no connection" ;;
        "$WANT") echo "✓ current" ;;
        none)    echo "! never set up by this version" ;;
        *)       echo "! behind: runs $version, main is $WANT" ;;
    esac
}

NAMES=()
while read -r first flags; do
    [[ -n "$first" ]] || continue
    target=${first#*=}
    name=${first%%=*}
    if (( ${#FILTER[@]} )); then
        match=false
        for f in "${FILTER[@]}"; do [[ "$first" == *"$f"* ]] && match=true; done
        [[ "$match" == true ]] || continue
    fi
    one "$target" "$flags" > "$LOGS/${#NAMES[@]}" 2>&1 < /dev/null &
    NAMES+=("$name")
done < <(sed 's/#.*//' "$MACHINES")
wait

bad=0
for i in "${!NAMES[@]}"; do
    result=$(tail -n 1 "$LOGS/$i")
    if [[ "$result" != "✓ current" ]]; then
        bad=$((bad + 1))
        [[ "$CHECK" == false ]] && { echo "── ${NAMES[$i]}"; tail -n 25 "$LOGS/$i" | sed '$d'; }
    fi
    # What a machine still needs by hand
    [[ "$CHECK" == false ]] && grep -aE 'needs sudo|still has a changed' "$LOGS/$i" | sed "s/^/${NAMES[$i]}: /"
done
echo ""
for i in "${!NAMES[@]}"; do
    result=$(tail -n 1 "$LOGS/$i")
    text=$(printf '%-22s %s' "${NAMES[$i]}" "${result#[✓!✗] }")
    case "$result" in ✓*) success "$text" ;; ✗*) echo "  ${CORAL}✗${RESET} $text" ;; *) warn "$text" ;; esac
done
(( ${#NAMES[@]} )) || { die "No machine of that name"; }
(( bad == 0 ))
