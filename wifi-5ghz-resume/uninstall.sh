#!/bin/sh
set -e; cd "$(dirname "$0")"; . ../lib/common.sh; need_root
rm -fv /usr/local/sbin/wifi-fem /usr/lib/systemd/system-sleep/wifi-fem
