#!/bin/sh
set -e; cd "$(dirname "$0")"; . ../lib/common.sh
need_root; need_model
put radeon-off /usr/local/sbin/radeon-off 755
put radeon-off.service /etc/systemd/system/radeon-off.service 644
systemctl daemon-reload
systemctl enable radeon-off.service
if [ -d /etc/limine-entry-tool.d ]; then
    put limine-radeon-off.conf /etc/limine-entry-tool.d/mbp-radeon-off.conf 644
    grep -q 'apple_gmux.force_igd=1' /proc/cmdline ||
        echo "Now run: sudo limine-update   (adds apple_gmux.force_igd=1 to the default entry)"
else
    grep -q 'apple_gmux.force_igd=1' /proc/cmdline ||
        echo "Add apple_gmux.force_igd=1 to your kernel command line yourself (not Limine)."
fi
V=/sys/firmware/efi/efivars/gpu-power-prefs-fa4ce28d-b62f-4c99-9cc3-6815686e30f9
[ "$(od -An -tx1 -j4 -N1 $V 2>/dev/null | tr -d ' ')" = 01 ] ||
    echo "Once: sudo $(pwd)/gpu-power-prefs.sh intel"
echo "Reboot to apply."
