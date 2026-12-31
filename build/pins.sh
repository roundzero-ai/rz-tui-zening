#!/usr/bin/env bash
# Brings lib/pins.txt up to date.
#
#   bash build/pins.sh           newest releases that are at least a week old, downloaded and summed here
#   bash build/pins.sh --check   change nothing; one line per program that has a newer one (exit status 1)
#
# A week, because a release somebody has tampered with is usually found within days.
# tmux is only reported: we build it ourselves (.github/workflows/tmux.yml).
# Afterwards: bash verify.sh, then a pull request; GitHub installs all of it on new machines.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$SCRIPT_DIR/lib/log.sh"
source "$SCRIPT_DIR/lib/download.sh"
CHECK=false
[[ "${1:-}" == --check ]] && CHECK=true

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
api() { curl -fsSL --retry 3 ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} "https://api.github.com/repos/$1"; }

newest() {   # repo: the newest version a week old or older
    api "$1/releases?per_page=30" | python3 -c '
import sys, json, datetime
week = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=7)
for r in json.load(sys.stdin):
    if not r["draft"] and not r["prerelease"] and datetime.datetime.fromisoformat(r["published_at"].replace("Z", "+00:00")) < week:
        print(r["tag_name"].lstrip("v")); break'
}
known_sum() {   # repo version file name: what GitHub says about it
    api "$1/releases/tags/v$2" | python3 -c '
import sys, json
print(next((a.get("digest") or "").replace("sha256:", "") for a in json.load(sys.stdin)["assets"] if a["name"] == sys.argv[1]))' "$3"
}

news=0
while read -r name repo; do
    have=$(pinned "$name")
    if [[ "$name" == zsh-autosuggestions ]]; then want=$(api "$repo/tags?per_page=1" | sed -n 's/.*"name": "v\(.*\)".*/\1/p' | head -1)
    else want=$(newest "$repo"); fi
    [[ -n "$want" ]] || { warn "$name: GitHub names no release"; continue; }
    if [[ -n "$have" ]] && newer_or_same "$have" "$want"; then success "$name $have"; continue; fi
    news=1
    if [[ "$CHECK" == true ]]; then warn "$name $want is out (pinned: ${have:-none})"; continue; fi
    sums=()
    for arch in x86_64 aarch64; do
        url=$(pin_url "$name" "$want" "$arch")
        curl -fsSL --retry 3 -o "$tmp/file" "$url"
        sums+=("$(sha256_of "$tmp/file")")
        [[ "$name" == zsh-autosuggestions ]] && continue          # a file of the tag, not of a release: GitHub has no sum of it
        [[ "$(known_sum "$repo" "$want" "${url##*/}")" == "${sums[${#sums[@]}-1]}" ]] || die "$name $want: GitHub names another checksum for ${url##*/}"
    done
    { awk -v name="$name" '$1 != name' "$PINS"; printf '%-22s %-8s %s %s\n' "$name" "$want" "${sums[@]}"; } > "$tmp/pins"
    cp "$tmp/pins" "$PINS"
    success "$name $want (before: ${have:-none})"
done <<'LIST'
oh-my-posh JanDeDobbeleer/oh-my-posh
yazi sxyazi/yazi
lazygit jesseduffield/lazygit
zsh-autosuggestions zsh-users/zsh-autosuggestions
JetBrainsMono ryanoasis/nerd-fonts
LIST

want=$(api tmux/tmux/releases/latest | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p')
if newer_or_same "$(pinned tmux)" "$want"; then success "tmux $(pinned tmux)"
else news=1; warn "tmux $want is out (pinned: $(pinned tmux)); read the note in lib/pins.txt first, then .github/workflows/tmux.yml"; fi
[[ "$CHECK" == false ]] || exit "$news"
