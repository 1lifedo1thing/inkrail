#!/usr/bin/env bash
# Launch a headless Wayland compositor and run the packaged editor in it.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
export XDG_RUNTIME_DIR
XDG_RUNTIME_DIR=$(mktemp -d)
export WAYLAND_DISPLAY=inkrail-test GDK_BACKEND=wayland
weston --backend=headless --renderer=pixman --width=1280 --height=1024 \
    --socket="$WAYLAND_DISPLAY" --idle-time=0 --log="$XDG_RUNTIME_DIR/weston.log" &
compositor=$!
cleanup() {
    kill "$compositor" 2>/dev/null || true
    wait "$compositor" || true
    rm -rf -- "$XDG_RUNTIME_DIR"
}
trap cleanup EXIT
for ((i=0; i<100; i++)); do
    [[ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]] && break
    kill -0 "$compositor" || { cat "$XDG_RUNTIME_DIR/weston.log"; exit 1; }
    sleep .1
done
bash "$here/check-package.sh" "$1"
