#!/bin/bash
# prepares a GitHub runner: both builds, an XFS store with reflink, cocoon's own dependency installer, the guest image
set -euo pipefail
[ -c /dev/kvm ] || { echo "::error::no /dev/kvm on this host ($(systemd-detect-virt || true), kernel $(uname -r)): nothing was tested, run this job again to get another host"; exit 1; }
sudo mkdir -p /share/bin /share/out/cases /var/lib/cocoon; sudo cp resize-kill/*.sh /share/
(cd src/master && CGO_ENABLED=0 go build -o "$RUNNER_TEMP/cocoon-master" .) & m=$!; (cd src/change && CGO_ENABLED=0 go build -o "$RUNNER_TEMP/cocoon-change" .) & c=$!
sudo apt-get update -q >/dev/null; sudo apt-get install -y -q xfsprogs strace jq erofs-utils qemu-utils e2fsprogs >/dev/null
wait $m; wait $c
sudo install -m 0755 "$RUNNER_TEMP/cocoon-master" "$RUNNER_TEMP/cocoon-change" /share/bin/
sudo truncate -s 60G /cocoon-xfs.img; sudo mkfs.xfs -q -m reflink=1 /cocoon-xfs.img; sudo mount -o loop /cocoon-xfs.img /var/lib/cocoon
sudo install -m 0755 /share/bin/cocoon-master /usr/local/bin/cocoon
sudo bash src/master/doctor/check.sh --upgrade 2>&1 | sed 's/\x1b\[[0-9;]*m//g' || echo "check.sh reports a failed item, see above"
sudo cocoon image pull ghcr.io/cocoonstack/cocoon/ubuntu:24.04 2>&1 | tail -2
{ echo "$(uname -m), $(nproc) CPUs, $(lscpu | sed -n 's/^Model name: *//p' | head -1), itself a VM on $(systemd-detect-virt || true), kernel $(uname -r)"
  echo "$(cloud-hypervisor --version | head -1); $(firecracker --version | head -1); $(/usr/sbin/e2fsck -V 2>&1 | head -1); $(mkfs.erofs --version 2>&1 | head -1)"
  for b in master change; do echo "$b is $(git -C src/$b rev-parse --short HEAD)"; done; } | sudo tee /share/out/host.txt
df -h / /var/lib/cocoon; free -m | sed -n 2p
