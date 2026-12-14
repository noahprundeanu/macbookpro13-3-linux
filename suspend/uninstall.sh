#!/bin/sh
set -e; cd "$(dirname "$0")"; . ../lib/common.sh; need_root
rm -fv /usr/lib/systemd/system-sleep/tb-gpio /usr/local/sbin/tb-resume /usr/local/sbin/tb-audio \
       /etc/systemd/logind.conf.d/zz-lid-suspend.conf /etc/limine-entry-tool.d/mbp-suspend.conf
echo "Then: sudo limine-update, and reboot."
