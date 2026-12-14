#!/bin/sh
# Restore the BCM43602's 5 GHz front-end setup after every wake.
set -e; cd "$(dirname "$0")"; . ../lib/common.sh
need_root; need_model
put wifi-fem /usr/local/sbin/wifi-fem 755
put wifi-fem.sleep /usr/lib/systemd/system-sleep/wifi-fem 755
echo "Done. After the next wake: journalctl -b -t wifi-fem"
