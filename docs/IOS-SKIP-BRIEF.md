# RW iPhone skip contract: brief (25 Nov 2026)

Work only in this worktree (`/Users/adrian/projects/rw-skip`, branch `ios-rw-skip`). Commit locally. Do not push.
Name no AI tool in commits. No attribution lines. No dashes in user facing text.

The contract (from the lead, web and Android follow it; read `web/src` and `android/` for the same rule first):
- Every skip writes a revision {target: observation id, field: "skipped", old, new: reason, by: "staff"}.
  A later real capture of that part writes a revision with new: "".
- The stored count stays as today.
- NOT COUNTED means: the latest "skipped" revision for that observation has a non empty new AND count == 0.
- Readers ignore NOT COUNTED rows in: counts, the missing list, the pair board (show the `capture.skipped` words, no
  chip), the next default count, and the packet.
- Packet and Missing lines read: "<part label> (<pair.out or pair.back>): <capture.skipped>" using the string keys.

Do:
1. Find the iOS skip path and every reader above under `ios/ReturnWitness`.
2. RED FIRST: unit tests for each reader with a skipped row, and for skip then real capture. Show they fail first.
3. Make them pass. Add a UI test that skips a part and shows the pair board line, with a screenshot attachment.
4. Build with xcodebuild into `/Users/adrian/projects/build-rw-skip`. The lane runs the simulator tests.
5. Write `docs/IOS-SKIP-REPORT.md`: files changed, how each reader changed, how red was shown.
