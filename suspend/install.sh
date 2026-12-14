#!/bin/sh
# Thunderbolt-aware S3 suspend: sleep hook, resume helper, sound reload, lid setting.
set -e; cd "$(dirname "$0")"; . ../lib/common.sh
need_root; need_model
command -v setpci >/dev/null || { echo "setpci missing: install pciutils" >&2; exit 1; }
modprobe acpi_call 2>/dev/null || { echo "acpi_call module missing: install acpi_call-dkms" >&2; exit 1; }
put tb-gpio /usr/lib/systemd/system-sleep/tb-gpio 755
put tb-resume /usr/local/sbin/tb-resume 755
put tb-audio /usr/local/sbin/tb-audio 755
put zz-lid-suspend.conf /etc/systemd/logind.conf.d/zz-lid-suspend.conf 644
if [ -d /etc/limine-entry-tool.d ]; then
    put limine-suspend.conf /etc/limine-entry-tool.d/mbp-suspend.conf 644
    echo "Now run: sudo limine-update   (adds acpi_osi=Darwin pcie_port_pm=force), then reboot."
else
    echo "Add acpi_osi=Darwin pcie_port_pm=force to your kernel command line yourself (not Limine), then reboot."
fi
