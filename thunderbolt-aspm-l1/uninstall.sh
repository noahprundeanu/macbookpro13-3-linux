#!/bin/sh
set -e; cd "$(dirname "$0")"; . ../lib/common.sh; need_root
rm -fv /etc/udev/rules.d/91-thunderbolt-aspm-l1.rules /usr/local/sbin/tb-aspm-l1
echo "Reboot to return to the default."
