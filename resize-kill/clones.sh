#!/bin/bash
# vm clone and vm restore from one snapshot, both builds alternating, order swapped every round: each guest must answer, hold the marker and not the file written after the snapshot. usage: clones.sh ROUNDS [vm run flags]
rounds=$1; shift; BIN=/share/bin/cocoon-master; . /share/lib.sh; vm=k-$RANDOM$RANDOM; newvm $vm "$@" || exit 1; : > $WORK/t; : > $WORK/failed; ok=0
snapshot $vm || exit 1
state() { wait_guest $1 && inguest $1 'echo "$(cat /root/marker) $(ls /root/later 2>/dev/null)"' | xargs; }
for r in $(seq 1 $rounds); do for a in $(order $r); do b=/share/bin/cocoon-$a; c=c-$a-$r-$vm
  inguest $vm 'touch /root/later; sync'
  echo "$a clone $(ms $b vm clone s-$vm --name $c)" >> $WORK/t; s=$(state $c); [ "$s" = keep-me ] && ok=$((ok+1)) || echo "clone by $a: $s"; $b vm rm --force $c >/dev/null 2>&1
  echo "$a restore $(ms $b vm restore $vm s-$vm)" >> $WORK/t; s=$(state $vm); [ "$s" = keep-me ] && ok=$((ok+1)) || echo "restore by $a: $s"; done; done
medians clone restore; echo "guests in the state of the snapshot: $ok of $((rounds * 4))"
need "commands that failed" $(wc -l < $WORK/failed) 0; need "guests in the state of the snapshot" $ok $((rounds * 4)); need "lock files left" "$(ls /var/lib/cocoon/locks/vm 2>/dev/null | wc -l)" 0; verdict
$BIN vm rm --force $vm >/dev/null 2>&1; $BIN snapshot rm s-$vm >/dev/null 2>&1; rm -rf $WORK
