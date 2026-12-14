#!/bin/sh
set -e; cd "$(dirname "$0")"; . ../lib/common.sh
need_root; need_model
put radeon-off /usr/local/sbin/radeon-off 755
put radeon-off.service /etc/systemd/system/radeon-off.service 644
systemctl daemon-reload
systemctl enable radeon-off.service
if [ -d /etc/limine-entry-tool.d ]; then
    put limine-radeon-off.conf /etc/limine-entry-tool.d/mbp-radeon-off.conf 644
    echo "Now run: sudo limine-update   (adds apple_gmux.force_igd=1 to the default entry)"
else
    echo "Add apple_gmux.force_igd=1 to your kernel command line yourself (not Limine)."
fi
echo "And, once: sudo ./gpu-power-prefs.sh intel   then reboot."
