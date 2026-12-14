#!/bin/sh
# Setup A: keep the Radeon driving the internal panel and still have working S3.
# Omarchy boots a unified kernel image through the EFI stub by default; after S3,
# amdgpu cannot restore the Radeon Pro 455 when booted that way. Letting Limine
# load the kernel itself (protocol: linux) fixes resume. This is the boot we used
# for suspend from late November until the Radeon-off setup replaced it.
set -e; cd "$(dirname "$0")"; . ../lib/common.sh
need_root; need_model
[ -f /etc/default/limine ] || { echo "/etc/default/limine not found; this targets Omarchy's Limine setup." >&2; exit 1; }
V=/sys/firmware/efi/efivars/gpu-power-prefs-fa4ce28d-b62f-4c99-9cc3-6815686e30f9
if [ -e "$V" ] && [ "$(od -An -tx1 -j4 -N1 "$V" | tr -d ' ')" = 01 ]; then
    echo "gpu-power-prefs is set to Intel. Without the EFI stub the Intel GPU stays hidden," >&2
    echo "so the panel would stay dark. Run ../radeon-off/gpu-power-prefs.sh restore first." >&2
    exit 1
fi
if [ -e /etc/systemd/system/radeon-off.service ]; then
    echo "radeon-off (setup B) is installed. Run ../radeon-off/uninstall.sh first." >&2
    exit 1
fi
[ -e /etc/default/limine.pre-dgpu ] || cp /etc/default/limine /etc/default/limine.pre-dgpu
[ -e /boot/limine.conf.pre-dgpu ] || cp /boot/limine.conf /boot/limine.conf.pre-dgpu
grep -qx 'ENABLE_UKI=no' /etc/default/limine || echo 'ENABLE_UKI=no' >> /etc/default/limine
limine-mkinitcpio
echo "Done. Backups: /etc/default/limine.pre-dgpu, /boot/limine.conf.pre-dgpu. Reboot."
