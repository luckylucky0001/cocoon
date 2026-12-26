#!/bin/bash
# SIGTERM while resize2fs runs: the CLI waits for the tool, records the new size and leaves no lock file. usage: cancel.sh BIN [vm run flags]
BIN=$1; shift; . /share/lib.sh; vm=c-$RANDOM$RANDOM; newvm $vm "$@" || exit 1; lock=$(lockfile $(vmid $vm)); standin e2fsck 0; standin resize2fs 3; : > $TOOL_LOG
PATH=$WORK/bin:$PATH $BIN vm resize $vm --storage 20G >$WORK/cli.out 2>&1 & CLI=$!; wait_line 'start resize2fs' || exit 1; t=$(now); kill -TERM $CLI; wait $CLI; rc=$?
done=$(grep -c 'end resize2fs' $TOOL_LOG); r=$(recorded $vm); [ -e $lock ] && l=yes || l=no
echo "CLI exit $rc $(since $t)s after SIGTERM; tool finished: $done; recorded size ${r}G; lock file left: $l"
need "CLI exit" $rc 0; need "tool finished" $done 1; need "recorded size" $r 20; need "lock file left" $l no; verdict
$BIN vm rm --force $vm >/dev/null 2>&1; rm -rf $WORK
