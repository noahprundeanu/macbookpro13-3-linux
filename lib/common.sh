# Shared checks for the install scripts. Sourced, not run.
need_root() { [ "$(id -u)" = 0 ] || { echo "Run this with sudo." >&2; exit 1; }; }
need_model() {
    model=$(cat /sys/class/dmi/id/product_name 2>/dev/null || true)
    if [ "$model" != "MacBookPro13,3" ] && [ "${FORCE:-0}" != 1 ]; then
        echo "This was only tested on a MacBookPro13,3; this machine reports '$model'." >&2
        echo "PCI addresses and register values may differ. Re-run with FORCE=1 to install anyway." >&2
        exit 1
    fi
}
put() { # put <src> <dst> <mode>
    install -D -m "$3" "$1" "$2" && echo "installed $2"
}
