#!/bin/sh
set -e; cd "$(dirname "$0")"; . ../lib/common.sh; need_root
rm -fv /etc/udev/rules.d/90-thunderbolt-xhci-d3.rules
echo "Reboot to return to the default."
