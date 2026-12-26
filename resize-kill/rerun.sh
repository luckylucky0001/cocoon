#!/bin/bash
# nothing slowed: SIGKILL the CLI while the real resize2fs grows 10G to 8T, run the same resize again at once. The wrapper execs the tool, so only the tool itself can hold the lock. usage: rerun.sh BIN [vm run flags]
BIN=$1; shift; . /share/lib.sh; vm=q-$RANDOM$RANDOM; newvm $vm "$@" || exit 1; file=$(cow $vm); lock=$(lockfile $(vmid $vm))
for t in e2fsck resize2fs; do cat > $WORK/bin/$t <<EOS
#!/bin/bash
echo "\$(date +%s.%N) start $t others=\$(pgrep -c -f "^/usr/sbin/(e2fsck|resize2fs) .*$file")" >> $TOOL_LOG
exec /usr/sbin/$t "\$@" >> $WORK/$t.out 2>&1
EOS
chmod +x $WORK/bin/$t; done
killed_resize $vm 8T resize2fs || exit 1
for _ in $(seq 1 100); do p=$(pgrep -f "^/usr/sbin/resize2fs .*$file" | head -1); [ -n "$p" ] && break; done; fd=$(readlink /proc/$p/fd/3 2>/dev/null || echo none)
[ -n "$p" ] || bad+=("no resize2fs alive when the second resize starts"); [ "$fd" = $lock ] && fd="the VM's lock file" || fd=${fd##*/}
t=$(now); PATH=$WORK/bin:$PATH $BIN vm resize $vm --storage 8T > $WORK/second.out 2>&1; rc=$?; took=$(since $t)
while pgrep -f "^/usr/sbin/(e2fsck|resize2fs) .*$file" >/dev/null; do sleep 0.05; done
n=$(tail -n +3 $TOOL_LOG | grep -c -v 'others=0'); m=$(tail -n +3 $TOOL_LOG | grep -c start); preen $file; r=$(recorded $vm)
echo "descriptor 3 of the surviving resize2fs: $fd"; echo "second resize: exit $rc after ${took}s; $n of its $m tools started beside a live one; disk $disk, problems left $left; recorded size ${r}G"; [ $rc = 0 ] || tail -q -n 2 $WORK/second.out $WORK/e2fsck.out $WORK/resize2fs.out
need "exit of the second resize" $rc 0; need "tools of the second resize" $m 2; need "tools started beside a live one" $n 0; need disk "$disk" consistent; need "problems left" "$left" 0; need "recorded size" $r 8192; verdict
$BIN vm rm --force $vm >/dev/null 2>&1; rm -rf $WORK
