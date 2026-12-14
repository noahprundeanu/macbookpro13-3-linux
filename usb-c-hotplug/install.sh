#!/bin/sh
set -e; cd "$(dirname "$0")"; . ../lib/common.sh
need_root; need_model
put 90-thunderbolt-xhci-d3.rules /etc/udev/rules.d/90-thunderbolt-xhci-d3.rules 644
udevadm control --reload
for d in /sys/bus/pci/devices/*; do
    [ "$(cat $d/vendor)" = 0x8086 ] && [ "$(cat $d/device)" = 0x15d4 ] && echo 0 > $d/d3cold_allowed && echo "applied to ${d##*/}"
done
true
