#!/bin/sh
# Back to Omarchy's default boot (unified kernel image through the EFI stub).
set -e; cd "$(dirname "$0")"; . ../lib/common.sh; need_root
sed -i '/^ENABLE_UKI=no$/d' /etc/default/limine
limine-mkinitcpio
echo "Done. Reboot. Note: suspend with the Radeon active does not resume on this boot."
