#!/bin/bash
# usage: smoke.sh BACKEND; one guest of this backend boots, answers and shuts down
fc=; [ "$1" = firecracker ] && fc=--fc; BIN=/share/bin/cocoon-master; . /share/lib.sh; vm=s-$RANDOM$RANDOM; t=$(now)
if ! $BIN vm run --name $vm --cpu 2 --memory 1G --storage 10G --nics 0 $fc $IMG > $WORK/run.out 2>&1 || ! wait_guest $vm; then
  tail -20 $WORK/run.out; find /var/log/cocoon -type f -size +0 2>/dev/null | head -5 | xargs -r tail -n 20; dmesg | tail -15; exit 1
fi
echo "guest answers after $(since $t)s: $(inguest $vm 'uname -srm; nproc' | paste -sd' ') vCPUs"
ps -eo comm=,args= | grep -E '^(cloud-hyperviso|firecracker) ' | cut -c1-160
t=$(now); stopvm $vm; echo "vm stop: exit=$? after $(since $t)s"; $BIN vm rm --force $vm >/dev/null 2>&1; rm -rf $WORK
