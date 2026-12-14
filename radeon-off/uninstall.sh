#!/bin/sh
set -e; cd "$(dirname "$0")"; . ../lib/common.sh; need_root
systemctl disable radeon-off.service 2>/dev/null || true
rm -fv /etc/systemd/system/radeon-off.service /usr/local/sbin/radeon-off /etc/limine-entry-tool.d/mbp-radeon-off.conf
systemctl daemon-reload
echo "Then: sudo limine-update, and sudo ./gpu-power-prefs.sh restore (or radeon), and reboot."
