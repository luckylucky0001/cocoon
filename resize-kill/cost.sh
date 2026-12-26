#!/bin/bash
# time of an undisturbed vm resize, vm start and vm stop --force, both builds alternating on one VM, order swapped every round. usage: cost.sh ROUNDS [vm run flags]
rounds=$1; shift; BIN=/share/bin/cocoon-master; . /share/lib.sh; vm=t-$RANDOM$RANDOM; newvm $vm "$@" || exit 1; g=10; : > $WORK/t; : > $WORK/failed
for r in $(seq 1 $rounds); do for a in $(order $r); do b=/share/bin/cocoon-$a; g=$((g+1))
  echo "$a resize $(ms $b vm resize $vm --storage ${g}G)" >> $WORK/t; echo "$a start $(ms $b vm start $vm)" >> $WORK/t; echo "$a stop $(ms $b vm stop --force $vm)" >> $WORK/t; done; done
medians resize start stop
need "commands that failed" $(wc -l < $WORK/failed) 0; need "recorded size" $(recorded $vm) $g; need "lock files left" "$(ls /var/lib/cocoon/locks/vm 2>/dev/null | wc -l)" 0; verdict
$BIN vm rm --force $vm >/dev/null 2>&1; rm -rf $WORK
