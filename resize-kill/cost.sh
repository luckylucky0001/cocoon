#!/bin/bash
# time of an undisturbed vm resize, vm start and vm stop --force, both builds alternating on one VM, order swapped every round. usage: cost.sh ROUNDS [vm run flags]
rounds=$1; shift; BIN=/share/bin/cocoon-master; . /share/lib.sh; vm=t-$RANDOM$RANDOM; newvm $vm "$@" || exit 1; g=10; : > $WORK/t
ms() { local a=$(date +%s%N); "$@" >/dev/null 2>&1 || echo "failed: $*" >&2; echo $(( ($(date +%s%N) - a) / 10000 )); }
for r in $(seq 1 $rounds); do [ $((r % 2)) = 0 ] && order="master change" || order="change master"
  for a in $order; do b=/share/bin/cocoon-$a; g=$((g+1)); echo "$a resize $(ms $b vm resize $vm --storage ${g}G)" >> $WORK/t; echo "$a start $(ms $b vm start $vm)" >> $WORK/t; echo "$a stop $(ms $b vm stop --force $vm)" >> $WORK/t; done; done
for v in resize start stop; do for a in master change; do grep "^$a $v" $WORK/t | awk '{print $3/100}' | sort -n | awk -v n="$v, $a:" '{x[NR]=$1} END{printf "%s median %.1f ms (%.1f to %.1f, n=%d)\n", n, x[int((NR+1)/2)], x[1], x[NR], NR}'; done; done
need "recorded size" $(recorded $vm) $g; need "lock files left" "$(ls /var/lib/cocoon/locks/vm 2>/dev/null | wc -l)" 0; verdict
$BIN vm rm --force $vm >/dev/null 2>&1; rm -rf $WORK
