#!/bin/bash
# the real resize2fs, only slowed: every pwrite64 waits DELAY us, the CLI is SIGKILLed after about 20 writes, then vm start runs at once. usage: race.sh BIN DELAY [vm run flags]
BIN=$1; DELAY=$2; shift 2; . /share/lib.sh; vm=r-$RANDOM$RANDOM; newvm $vm "$@" || exit 1; file=$(cow $vm)
cat > $WORK/bin/resize2fs <<EOS
#!/bin/bash
echo "start resize2fs" >> $TOOL_LOG
strace -f -o $WORK/strace.out -e trace=pwrite64 -e inject=pwrite64:delay_enter=$DELAY /usr/sbin/resize2fs "\$@"
EOS
chmod +x $WORK/bin/resize2fs
writes() { local n; n=$(grep -c pwrite64 $WORK/strace.out 2>/dev/null); echo ${n:-0}; } # 0 before strace has made its file
running() { pgrep -c -f "^/usr/sbin/resize2fs .*$file" || true; }
PATH=$WORK/bin:$PATH $BIN vm resize $vm --storage 20G >$WORK/cli.out 2>&1 & CLI=$!
wait_line 'start resize2fs' || exit 1
for _ in $(seq 1 2000); do [ "$(writes)" -ge 20 ] && break; sleep 0.005; done
kill -9 $CLI; wait $CLI 2>/dev/null; need "exit of the killed CLI" $? 137; need "resize2fs processes when vm start begins" "$(running)" 1
echo "CLI killed after $(writes) writes of resize2fs"
t=$(now); $BIN vm start $vm > $WORK/start.out 2>&1; rc=$?; r=$(running)
echo "start: exit $rc after $(since $t)s; writes done by then: $(writes); resize2fs still running: $r"; need "exit of start" $rc 0; need "resize2fs running when start returned" $r 0
t=$(now); if wait_guest $vm; then echo "guest answers after $(since $t)s"
w=$(inguest $vm 'mkdir -p /root/d; for i in $(seq 1 40); do head -c 2000000 /dev/urandom > /root/d/$i; done; sync; cd /root/d && sha256sum * > /root/sums && sync && echo written' 2>&1 | tail -n 2 | paste -sd' '); echo "80 MB in the guest: ${w:=no answer in 60 s}; resize2fs still running: $(running)"; need "80 MB in the guest" "$w" written; else tail -3 $WORK/start.out; fi
for _ in $(seq 1 1200); do [ "$(running)" = 0 ] && break; sleep 0.1; done
echo "resize2fs made $(writes) writes in total; guest: $(guest_report $vm | paste -sd' ')"
inguest $vm 'dmesg | grep -E "EXT4-fs (error|warning)" | head -3' 2>/dev/null | sed 's/^/guest dmesg: /'
stopvm $vm; preen $file; echo "disk $disk, problems left after the automatic repair: $left"; need disk "$disk" consistent; need "problems left" "$left" 0
$BIN vm start $vm > $WORK/start.out 2>&1 || tail -n 2 $WORK/start.out; n=0; if wait_guest $vm; then n=$(inguest $vm 'cd /root/d && sha256sum -c /root/sums 2>/dev/null | grep -c OK'); fi
echo "after a reboot: ${n:-0} of 40 files intact"; need "files intact" "${n:-0}" 40; verdict
$BIN vm rm --force $vm >/dev/null 2>&1; rm -rf $WORK
