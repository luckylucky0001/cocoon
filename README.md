# Resize kill checks on x86_64

A test branch, not for merge. It builds two commits of cocoon, `master` and the change that keeps the VM ops lock with the disk tool, and runs the same checks on both with Cloud Hypervisor and Firecracker on GitHub's x86_64 runners.

A check kills `cocoon vm resize` with SIGKILL while `e2fsck` or `resize2fs` runs and starts a second command at once. The rule for PASS is the same for both builds: the second command must not use the disk before the tool is gone, and the disk and the guest must be intact afterwards. `master` is expected to fail every such case except `gc`, `cancel` and `clone`, and a job is red when it does not.

`cost.sh` and `clones.sh` time undisturbed commands on an otherwise idle runner. The builds take turns, and the table gives the difference within a round with its 95% interval. `clones.sh` also checks the guests of `vm clone` and `vm restore`.

- `resize-kill/setup.sh` prepares the runner, `smoke.sh` boots one guest.
- `resize-kill/matrix.sh` runs the cases, `report.sh` prints the table of the job summary.
