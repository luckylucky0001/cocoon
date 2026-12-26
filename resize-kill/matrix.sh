#!/bin/bash
# usage: matrix.sh BACKEND PART; runs the cases of PART on both builds, a pair at a time, one log per case; the times of part cost are taken with nothing else running
fc=; [ "$1" = firecracker ] && fc=--fc; part=$2; p=2; [ $part = cost ] && p=1; o=/share/out/cases; s=$(date +%s)
line() { local l="$*"; echo $l; } # unquoted on purpose: xargs -L joins a line that ends in a blank with the next one
both() { for a in master change; do line "$1-$a" "$2" /share/bin/cocoon-$a "${@:3}" $fc; done; }
{ if [ $part = cost ]; then line cost-both cost.sh 100 $fc; line clones-both clones.sh 30 $fc
  elif [ $part = singles ]; then
    both e2fsck-start accept.sh e2fsck start; both rm accept.sh resize2fs rm; both gc accept.sh resize2fs gc; both cancel cancel.sh; both clone accept.sh resize2fs clone
    line pipe-e2fsck-change accept.sh /share/bin/cocoon-change e2fsck+pipe start $fc; line pipe-resize2fs-change accept.sh /share/bin/cocoon-change resize2fs+pipe start $fc
  else
    both race race.sh 15000; both start accept.sh resize2fs start; both resize accept.sh resize2fs resize; both natural rerun.sh
  fi; } > /share/out/cases.txt
cat /share/out/cases.txt
xargs -P $p -L 1 bash -c 'n=$0; s=$1; shift; timeout -k 10 600 bash /share/$s "$@" > /share/out/cases/$n.log 2>&1 || echo "the case script ended with exit $?" >> /share/out/cases/$n.log' < /share/out/cases.txt
for f in $o/*.log; do echo "::group::$(basename $f .log)"; cat $f; echo "::endgroup::"; done
echo "$(ls $o | wc -l) cases in $(( $(date +%s) - s ))s"; df -h / | tail -1; true
