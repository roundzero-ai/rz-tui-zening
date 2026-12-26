# shellcheck shell=bash
# lib/download.sh — programs for Linux from their makers' releases (sourced by setup.sh and build/pins.sh)
#
# Only what lib/pins.txt names: that version, with that checksum. They go into ~/.local/bin, without sudo.
# On a Mac all of this comes from Homebrew, which has checksums of its own.

PINS="${SCRIPT_DIR:?}/lib/pins.txt"

pinned() { awk -v name="$1" '$1 == name {print $2}' "$PINS"; }

pin_url() {   # name version arch
    local x86_64=$3 amd64=$3 github=https://github.com
    if [[ "$3" == x86_64 ]]; then amd64=amd64; else x86_64=arm64 amd64=arm64; fi
    case "$1" in
        tmux)                echo "$github/roundzero-ai/rz-tui-zening/releases/download/tmux-$2/tmux-$2-linux-$3" ;;
        oh-my-posh)          echo "$github/JanDeDobbeleer/oh-my-posh/releases/download/v$2/posh-linux-$amd64" ;;
        yazi)                echo "$github/sxyazi/yazi/releases/download/v$2/yazi-$3-unknown-linux-musl.zip" ;;
        lazygit)             echo "$github/jesseduffield/lazygit/releases/download/v$2/lazygit_$2_linux_$x86_64.tar.gz" ;;
        zsh-autosuggestions) echo "https://raw.githubusercontent.com/zsh-users/zsh-autosuggestions/v$2/zsh-autosuggestions.zsh" ;;
        JetBrainsMono)       echo "$github/ryanoasis/nerd-fonts/releases/download/v$2/JetBrainsMono.tar.xz" ;;
    esac
}

sha256_of() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

# Fails, and leaves nothing, when it is not exactly the pinned file
fetch() {   # name file
    local arch=$ARCH column sum=''
    [[ "$arch" == arm64 ]] && arch=aarch64
    case "$arch" in x86_64) column=3 ;; aarch64) column=4 ;; *) column='' ;; esac
    [[ -z "$column" ]] || sum=$(awk -v name="$1" -v column="$column" '$1 == name {print $column}' "$PINS")
    [[ -n "$sum" ]] || { warn "$1: nothing for $ARCH"; return 1; }
    if ! curl -fsSL --retry 3 -o "$2" "$(pin_url "$1" "$(pinned "$1")" "$arch")"; then warn "$1 could not be downloaded"
    elif [[ "$(sha256_of "$2")" != "$sum" ]]; then warn "$1: the download is not the file we know; not installed"
    else return 0; fi
    rm -f "$2"
    return 1
}

# yazi has changed its wording once already: the first thing that looks like a version
version_of() {
    case "$1" in
        oh-my-posh) oh-my-posh version ;;
        lazygit)    lazygit --version | sed 's/.*, version=//' ;;
        *)          "$1" --version ;;
    esac 2>/dev/null | grep -oE '[0-9]+(\.[0-9]+)+' | sed -n 1p
}

# The newer of the two is the first
newer_or_same() { [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" == "$1" ]]; }

# The program in its pinned version. A newer one stays, and one that is not in ~/.local/bin is not ours.
install_program() {   # name [file in the archive]
    local name=$1 inside=${2:-$1} want have='' dir new="$HOME/.local/bin/.$1.new"
    want=$(pinned "$name")
    if command -v "$name" &>/dev/null; then
        have=$(version_of "$name") || true
        if [[ "$(command -v "$name")" != "$HOME/.local/bin/$name" ]] || { [[ -n "$have" ]] && newer_or_same "$have" "$want"; }; then
            success "$name ${have:-(your own)}"
            return 0
        fi
    fi
    if [[ "$DRY_RUN" == true ]]; then would "install $name $want → ~/.local/bin${have:+ (now $have)}"; return 0; fi
    info "Installing $name $want${have:+ (now $have)}"
    dir=$(mktemp -d)
    mkdir -p "$HOME/.local/bin"
    if fetch "$name" "$dir/download" && unpack "$name" "$dir" && cp "$dir/$inside" "$new" && chmod 755 "$new" && "$new" --version &>/dev/null; then
        mv -f "$new" "$HOME/.local/bin/$name"           # by rename: one that runs goes on
        hash -r
        success "$name $want"
    else
        warn "$name $want is not installed${have:+; $have stays}"
    fi
    rm -rf "$dir" "$new"
}

unpack() {   # name folder
    case "$1" in
        oh-my-posh) mv "$2/download" "$2/oh-my-posh" ;;
        lazygit)    tar -xzf "$2/download" -C "$2" lazygit ;;
        yazi)       # python3 is on every Ubuntu with a desktop; unzip often is not
                    command -v unzip &>/dev/null || command -v python3 &>/dev/null || install_pkg unzip || return 1
                    if command -v unzip &>/dev/null; then unzip -q "$2/download" -d "$2"; else python3 -m zipfile -e "$2/download" "$2"; fi
                    mv "$2"/yazi-*/yazi "$2/yazi" ;;
    esac
}
