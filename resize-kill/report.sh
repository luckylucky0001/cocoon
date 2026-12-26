#!/bin/bash
# usage: report.sh BACKEND PART; the table of the job summary, exit 1 when the change fails a case or a case has no verdict
d=${SHARE_OUT:-/share/out}; [ -s $d/cases.txt ] || { echo "### $1, $2: NOT RUN, a step before the cases failed, nothing was tested"; exit 0; }
echo "### $1, $2"; echo; awk '{print $0 "<br>"}' $d/host.txt; echo; echo "| case | verdict | what happened |"; echo "|---|---|---|"; bad=0; blind=
for n in $(cut -d' ' -f1 $d/cases.txt) $([ "$2" != singles ] || echo cost-both); do f=$d/cases/$n.log; [ -e $f ] || f=/dev/null
  v=$(sed -n 's/^VERDICT //p' $f | tail -1); echo "| $n | ${v:-NO RESULT} | $(grep -v '^VERDICT ' $f | awk '{gsub(/\|/, "\\|"); printf "%s%s", (NR > 1 ? "<br>" : ""), $0}') |"
  case "$n ${v:-none}" in *" none"|*-change\ FAIL*|cost-both\ FAIL*) bad=1;; esac
  case "$n $v" in gc-master*|cancel-master*) ;; *-master\ PASS) blind="$blind $n";; esac
done
[ -z "$blind" ] || { echo; echo "master passed:$blind. The bug did not show on this host, so the PASS of the change proves nothing for these cases."; }
exit $bad
