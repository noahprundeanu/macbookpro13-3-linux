#!/bin/sh
set -e; cd "$(dirname "$0")"; . ../lib/common.sh
need_root; need_model
command -v setpci >/dev/null || { echo "setpci missing: install pciutils" >&2; exit 1; }
put tb-aspm-l1 /usr/local/sbin/tb-aspm-l1 755
put 91-thunderbolt-aspm-l1.rules /etc/udev/rules.d/91-thunderbolt-aspm-l1.rules 644
udevadm control --reload
echo "Active from the next boot (check: journalctl -b -t tb-aspm)."
