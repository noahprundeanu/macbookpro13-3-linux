#!/bin/sh
# Read or set Apple's NVRAM variable gpu-power-prefs, which picks the GPU the
# firmware connects the internal panel to at power-on.
#   gpu-power-prefs.sh show | intel | radeon | restore
# The first change saves the original to /root/gpu-power-prefs.orig.
# Apple stores the variable with attributes 0x80000007, which efivarfs will not
# write in place, so it is deleted and recreated with attributes 0x7.
set -e
V=/sys/firmware/efi/efivars/gpu-power-prefs-fa4ce28d-b62f-4c99-9cc3-6815686e30f9
B=/root/gpu-power-prefs.orig
[ "$(id -u)" = 0 ] || { echo "Run this with sudo." >&2; exit 1; }
show() { if [ -e $V ]; then od -An -tx1 $V; else echo "(not set: firmware default, Radeon)"; fi; }
write() { # write <value byte as octal escape>
    [ -e $B ] || { if [ -e $V ]; then cp $V $B; else : > $B; fi; echo "saved original to $B"; }
    if [ -e $V ]; then chattr -i $V; rm $V; fi
    printf "\\007\\000\\000\\000$1\\000\\000\\000" > $V
    show
}
case "$1" in
    show) show ;;
    intel) write '\001' ;;
    radeon) write '\000' ;;
    restore)
        [ -e $B ] || { echo "no saved original at $B" >&2; exit 1; }
        [ -e $V ] && { chattr -i $V; rm $V; }
        # efivarfs refuses Apple's 0x80000007 attributes: write the saved data
        # back with attributes 0x7, in a single write
        if [ -s $B ]; then
            t=$(mktemp); { printf '\007\000\000\000'; tail -c +5 $B; } > $t; cat $t > $V; rm -f $t
        fi
        show ;;
    *) echo "usage: $0 show|intel|radeon|restore" >&2; exit 1 ;;
esac
