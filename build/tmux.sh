#!/usr/bin/env bash
# Builds tmux from its official release, for the Linux machines whose own is older.
# Runs as root in a fresh ubuntu:22.04 (see .github/workflows/tmux.yml):
#   build/tmux.sh VERSION SHA256-OF-THE-SOURCE OUTPUT-FILE
# libevent, ncurses and utf8proc are linked in; only glibc 2.35 or newer is needed.
set -euo pipefail
version=$1 sha=$2 out=$3

export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -yq --no-install-recommends build-essential bison pkg-config curl ca-certificates libevent-dev libncurses-dev libutf8proc-dev

dir=$(mktemp -d)
cd "$dir"
curl -fsSLo tmux.tar.gz "https://github.com/tmux/tmux/releases/download/$version/tmux-$version.tar.gz"
echo "$sha  tmux.tar.gz" | sha256sum -c -
tar -xzf tmux.tar.gz --strip-components=1

# Without the .so files the linker takes the .a files
rm -f /usr/lib/*/lib{event,event_core,ncurses,ncursesw,tinfo,utf8proc}.so
./configure --enable-utf8proc --disable-jemalloc
make -j"$(nproc)"
strip tmux
ldd tmux
if ldd tmux | grep -E 'event|curses|tinfo|utf8proc'; then echo "something is not linked in" >&2; exit 1; fi
[[ "$(./tmux -V)" == "tmux $version" ]]
install -m 755 tmux "$out"

# What is linked in asks for its licence text to go along
for part in COPYING /usr/share/doc/lib{event,ncurses,utf8proc}-dev/copyright; do
    printf '\n======== %s ========\n\n' "$part"
    cat "$part"
done > "$(dirname "$out")/LICENSES-tmux.txt"
