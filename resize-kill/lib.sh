# helpers for the resize kill checks; BIN is the cocoon binary under test
IMG=ghcr.io/cocoonstack/cocoon/ubuntu:24.04
WORK=$(mktemp -d /tmp/e2e.XXXXXX); export TOOL_LOG=$WORK/tools.log; : > $TOOL_LOG
mkdir -p $WORK/bin; bad=()
now() { date +%s.%N; }
since() { awk -v a="$1" -v b="$(now)" 'BEGIN{printf "%.2f", b-a}'; }
need() { [ "$2" = "$3" ] || bad+=("$1: $2, not $3"); }
verdict() { if [ ${#bad[@]} = 0 ]; then echo "VERDICT PASS"; else (IFS=';'; echo "VERDICT FAIL ${bad[*]}"); fi; }
# standin TOOL SECONDS: sleep first, then run the real tool with its output kept away from the dead CLI's pipe
standin() {
  cat > $WORK/bin/$1 <<EOS
#!/bin/bash
echo "\$(date +%s.%N) start $1 \$\$" >> $TOOL_LOG
sleep $2
/usr/sbin/$1 "\$@" >> $WORK/$1.out 2>&1; rc=\$?
echo "\$(date +%s.%N) end $1 \$\$ rc=\$rc" >> $TOOL_LOG
exit \$rc
EOS
  chmod +x $WORK/bin/$1
}
wait_line() { for _ in $(seq 1 4000); do grep -q "$1" $TOOL_LOG && return 0; sleep 0.005; done; echo "no '$1' in the tool log"; return 1; }
# vm exec has no deadline of its own, and a guest on a broken disk can hang
inguest() { local n=$1; shift; timeout -k 5 60 $BIN vm exec $n -- sh -c "$*"; }
wait_guest() { local end=$(( $(date +%s) + 90 )); until timeout -k 2 5 $BIN vm exec $1 -- true 2>/dev/null; do [ $(date +%s) -lt $end ] || { echo "guest $1 never answered"; return 1; }; sleep 0.1; done; }
stopvm() { $BIN vm stop --timeout 15 $1 >/dev/null 2>&1; }
vmid() { $BIN vm inspect $1 | jq -r .id; }
cow() { $BIN vm inspect $1 | jq -r '.storage_configs[] | select(.role=="cow") | .path'; }
recorded() { echo $(( $($BIN vm inspect $1 | jq -r .config.storage) >> 30 )); }
lockfile() { echo /var/lib/cocoon/locks/vm/$1.lock; }
# newvm NAME [flags]: boots at 10G, leaves a marker, stops
newvm() { local n=$1; shift; $BIN vm run --name $n --cpu 2 --memory 1G --storage 10G --nics 0 "$@" $IMG > $WORK/run.out 2>&1 || { echo "vm run $n failed: $(tail -2 $WORK/run.out)"; return 1; }
  wait_guest $n && inguest $n 'echo keep-me > /root/marker; sync' && stopvm $n; }
# snapshot NAME: boots the VM and saves it as s-NAME, the VM keeps running
snapshot() { $BIN vm start $1 > $WORK/snap.out 2>&1 && wait_guest $1 && $BIN snapshot save $1 --name s-$1 >> $WORK/snap.out 2>&1 || { echo "no snapshot of $1: $(tail -n 2 $WORK/snap.out | paste -sd' ')"; return 1; }; }
# killed_resize NAME SIZE TOOL: starts a resize, SIGKILLs the CLI while TOOL runs
killed_resize() { : > $TOOL_LOG; PATH=$WORK/bin:$PATH $BIN vm resize $1 --storage $2 >$WORK/cli.out 2>&1 & CLI=$!; wait_line "start $3" || return 1; kill -9 $CLI; wait $CLI 2>/dev/null; need "exit of the killed CLI" $? 137; }
guest_report() { inguest $1 'echo "marker=$(cat /root/marker 2>&1)"; df -B1 --output=size / | tail -1 | awk "{printf \"rootfs=%.1fGiB\n\", \$1/1073741824}"'; }
# preen DISK: repairs a copy the way a boot would, sets disk=consistent or CORRUPT(exit) and left=problems that remain
preen() { local c=/var/lib/cocoon/fsck-$(basename $WORK).raw f; cp --reflink=always $1 $c; e2fsck -f -p $c > $WORK/preen.txt 2>&1; f=$?
  [ $f -le 1 ] && disk="consistent" || disk="CORRUPT($f)"; left=$(e2fsck -f -n $c 2>&1 | grep -E '\? no' | grep -v -c -E 'could be (shorter|narrower)'); rm -f $c; }
# ms COMMAND...: its time in units of 10 us; a command that fails is noted in $WORK/failed
ms() { local a=$(date +%s%N); "$@" > $WORK/ms.out 2>&1 || { echo "$*" >> $WORK/failed; echo "failed: $*: $(tail -n 2 $WORK/ms.out | paste -sd' ')" >&2; }; echo $(( ($(date +%s%N) - a) / 10000 )); }
# medians VERB...: from the lines "BUILD VERB TIME" in $WORK/t; the two builds of a round are a pair, the interval is the one of the sign test
medians() { local v a; for v in "$@"; do
  for a in master change; do awk -v a=$a -v v=$v '$1==a && $2==v {print $3/100}' $WORK/t | sort -n | awk -v n="$v, $a:" '{x[NR]=$1} END{printf "%s median %.1f ms (%.1f to %.1f, n=%d)\n", n, (x[int((NR+1)/2)]+x[int(NR/2)+1])/2, x[1], x[NR], NR}'; done
  awk -v v=$v '$2==v {n[$1]++; x[$1,n[$1]]=$3/100} END{for(i=1; i<=n["change"]; i++) print x["change",i]-x["master",i]}' $WORK/t | sort -n | awk -v v=$v '{d[NR]=$1} END{lo=int((NR-1.96*sqrt(NR))/2); if(lo<1) lo=1; printf "%s, change minus master: median %+.1f ms (95%% interval %+.1f to %+.1f)\n", v, (d[int((NR+1)/2)]+d[int(NR/2)+1])/2, d[lo], d[NR+1-lo]}'; done; }
order() { [ $(($1 % 2)) = 0 ] && echo "master change" || echo "change master"; }
