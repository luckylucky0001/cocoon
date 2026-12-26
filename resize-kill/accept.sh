#!/bin/bash
# SIGKILL the CLI while TOOL sleeps 3 s before the real tool runs, then run VERB at once. usage: accept.sh BIN TOOL[+pipe] VERB [vm run flags]
# +pipe: the stand-in execs the real tool on the dead CLI's own pipe, so nothing shields the tool from SIGPIPE
BIN=$1 TOOL=${2%+pipe} RAW=${2#${2%+pipe}} VERB=$3; shift 3; . /share/lib.sh; vm=a-$RANDOM$RANDOM; newvm $vm "$@" || exit 1; file=$(cow $vm); lock=$(lockfile $(vmid $vm))
alive() { pgrep -c -f "($WORK/bin/(e2fsck|resize2fs)|^/usr/sbin/(e2fsck|resize2fs) .*$file)" || true; }
[ -z "$RAW" ] || standin() { printf '#!/bin/bash\necho "$(date +%%s.%%N) start %s $$" >> %s\nsleep %s\nexec /usr/sbin/%s "$@"\n' $1 $TOOL_LOG $2 $1 > $WORK/bin/$1; chmod +x $WORK/bin/$1; }
standin e2fsck 0; standin resize2fs 0; standin $TOOL 3; killed_resize $vm 20G $TOOL || exit 1
[ "$(alive)" -ge 1 ] || bad+=("no tool alive when the second command starts")
t=$(now)
case $VERB in start) $BIN vm start $vm;; resize) PATH=$WORK/bin:$PATH $BIN vm resize $vm --storage 20G;; rm) $BIN vm rm --force $vm;; gc) $BIN gc;; esac > $WORK/verb.out 2>&1; rc=$?
took=$(since $t); [ "$(alive)" = 0 ] && through=no || through=yes
overlap=$(awk '$2=="start"{n++; if(n>1) o=1} $2=="end"{n--} END{print (o?"yes":"no")}' $TOOL_LOG); [ -z "$RAW" ] || overlap="not logged"
for _ in $(seq 1 400); do [ "$(alive)" = 0 ] && break; sleep 0.05; done
echo "$VERB: exit $rc after ${took}s; returned while the tool ran: $through; two tools at once: $overlap"
need "exit of $VERB" $rc 0; [ $VERB = gc ] || need "$VERB returned while the tool ran" $through no; [ -n "$RAW" ] || need "two tools at once" $overlap no
if [ $VERB = rm ]; then
  [ -e $file ] && gone=no || gone=yes; echo "disk gone: $gone"; need "disk gone" $gone yes
else
  [ $VERB = start ] || $BIN vm start $vm >/dev/null 2>&1
  wait_guest $vm; g=$(guest_report $vm | paste -sd' '); stopvm $vm; preen $file; r=$(recorded $vm)
  echo "guest: $g; disk $disk, problems left $left; recorded size ${r}G"
  case "$g" in marker=keep-me\ *) ;; *) bad+=("guest: $g");; esac; need disk "$disk" consistent; need "problems left" "$left" 0; [ $VERB != resize ] || need "recorded size" $r 20
fi
[ -e $lock ] && l=yes || l=no; echo "lock file left: $l"; need "lock file left" $l no; verdict
$BIN vm rm --force $vm >/dev/null 2>&1; rm -rf $WORK
