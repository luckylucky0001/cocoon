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
# killed_resize NAME SIZE TOOL: starts a resize, SIGKILLs the CLI while TOOL runs
killed_resize() { : > $TOOL_LOG; PATH=$WORK/bin:$PATH $BIN vm resize $1 --storage $2 >$WORK/cli.out 2>&1 & CLI=$!; wait_line "start $3" || return 1; kill -9 $CLI; wait $CLI 2>/dev/null; need "exit of the killed CLI" $? 137; }
guest_report() { inguest $1 'echo "marker=$(cat /root/marker 2>&1)"; df -B1 --output=size / | tail -1 | awk "{printf \"rootfs=%.1fGiB\n\", \$1/1073741824}"'; }
# preen DISK: repairs a copy the way a boot would, sets disk=consistent or CORRUPT(exit) and left=problems that remain
preen() { local c=/var/lib/cocoon/fsck-$(basename $WORK).raw f; cp --reflink=always $1 $c; e2fsck -f -p $c > $WORK/preen.txt 2>&1; f=$?
  [ $f -le 1 ] && disk="consistent" || disk="CORRUPT($f)"; left=$(e2fsck -f -n $c 2>&1 | grep -c -E '\? no'); rm -f $c; }
