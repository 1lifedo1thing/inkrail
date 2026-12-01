# Shared by the optional container build and distribution checks.
inkrail_container_engine() {
    local candidate
    local candidates=(docker podman)
    if [[ -n ${CONTAINER_ENGINE:-} ]]; then candidates=("$CONTAINER_ENGINE"); fi
    for candidate in "${candidates[@]}"; do
        if command -v "$candidate" >/dev/null; then
            echo "$candidate"
            return
        fi
    done
    echo "Install Docker or Podman and start its engine." >&2
    return 1
}

inkrail_container_platform() {
    case "$1" in
        x64) echo linux/amd64 ;;
        arm64) echo linux/arm64 ;;
        *) echo "Expected x64 or arm64, got: $1" >&2; return 2 ;;
    esac
}
