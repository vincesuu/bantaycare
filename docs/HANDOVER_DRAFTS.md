# Local handover drafts

Caregiver members on Android/iOS can compose **Draft — not sent** online or
during valid offline access. There is one local draft per authenticated user and
care circle, containing the note, an optional recipient ID, the local save time,
and a warning flag for an attempted send. A note and a different current caregiver
are required to send, but incomplete notes and no recipient are valid drafts.
The draft is private to this installation; other members cannot see it.

The Handover tab offers **Write draft** or **Continue draft** during valid mobile
access, including while a background refresh/reconnect request is pending. The
entry point uses the local draft permission rather than treating every cloud
loading state as a reason to disable composition. Previously that loading guard
blocked an authorized offline caregiver until the request timed out; immediate
network-failure test doubles did not reproduce the pending-request interval.
Patient accounts, expired access, and unsupported offline platforms remain
blocked. Review/send retain their independent online validation and loading
guards; no shared write is enabled by opening a local draft.

## Storage and lifetime

`OfflineCareCache` provides draft read/save/delete operations. The existing
`EncryptedCareCache` implementation stores versioned draft JSON under separate
user/circle keys in the authenticated encrypted Hive box. It uses the same
platform-secure-storage-protected key as cached care reads, never the legacy
demo store. Existing cached care entries remain compatible.

`HandoverDraftState` debounces edits by 400 ms, serializes saves, and exposes
saving/saved/error feedback. Closing the editor, changing circles, or backgrounding
the app attempts to flush pending changes. Failed saves retain the latest text in
memory, show an error and a retry control, and block normal editor closure/circle
switching until saved or explicitly discarded. An abrupt process kill before a
save finishes can lose the latest unsaved keystrokes; **Saved** describes the last
confirmed local write. Unreadable drafts are reported and not overwritten by
an empty editor. Discard requires confirmation.

Local draft access requires the user's verified caregiver membership and the
existing care cache's **less-than-24-hour** verification allowance. Editing or
saving a draft never renews membership verification. Expired drafts may remain
encrypted on disk, inaccessible until successful online verification. Logout,
account/project change, confirmed Auth denial, and confirmed membership removal
use the existing cache cleanup and generation guards. Removing one circle clears
its draft while preserving other circles. Late reads/saves cannot restore a
discarded draft or a revoked/account-switched scope.

**Revocation cannot be immediate offline.** A disconnected, previously verified
caregiver can view cached care and edit their local draft until the allowance
expires. Reconnect must verify membership and purge denied data before restoring
live access. Device clock and native storage limitations are described in
[offline access](OFFLINE_ACCESS.md).

## Review and send

Offline mode permits local draft edits only. Tasks, sent handovers, snapshots,
acknowledgments, cancellation, membership, and all other shared records remain
read-only. Reconnecting does not send a draft or queue any care action.

1. **Review handover** saves the local draft and fetches current care data through
   the existing membership-checked cloud read. It validates the sender's current
   caregiver membership, nonblank note, and a different current caregiver
   recipient. An unavailable saved recipient stays in the draft, with a prompt
   to choose a current caregiver.
2. The review shows the note, recipient, and actual current pending tasks. Back to
   edit retains the draft. **Send handover** explicitly confirms this review.
3. Before the send RPC, the client verifies membership/recipient again and compares
   current pending task contents with the review. Changed tasks require another
   review. The server still authorizes every send and captures the **final
   immutable snapshot when sent**; concurrent changes at the server can affect
   that final snapshot. The client review is not a stored snapshot.
4. Before contacting the send RPC, the mobile draft durably records a
   check-history-before-retry warning. It is cleared only after the RPC returns
   the saved ID and the existing confirmed cloud reread succeeds. A failed or
   uncertain response retains the draft and warning, including after restart,
   with a **Check handover history** action. A local deletion failure after a
   confirmed send is reported separately and retains the warning/draft.

There is no automatic retry, send on reconnect, or new server idempotency
mechanism. An uncertain request may already have created a handover: refresh and
check history before deliberately retrying to avoid duplicates. A blocked attempt
may also retain this conservative warning; it is not proof of a sent record.

The existing send RPC reports a removed recipient and revoked sender access using
the same permission error code. On that error, the client requires another
successful online membership read before retaining an accessible draft. A valid
sender whose recipient was removed keeps their draft and receives the command
error. A denied or unverifiable membership check clears access conservatively;
cached data is never used to override a permission denial.

Web/desktop stay online-only: their form is ephemeral and explicitly says it is
not saved locally. They use the online review/send flow without opening draft
storage. Supabase authentication, RLS, handover rules, and immutable history are
unchanged. No handover deletion is added.

## Setup and verification

No dependency, configuration, native setup, or SQL migration is added for drafts.
Use the existing [mobile storage setup](OFFLINE_ACCESS.md#dependencies-and-platform-setup).
Migration 006 was successfully applied according to the user's earlier report;
this change does not inspect or modify the hosted database.

Run `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`,
and `flutter test`. Focused tests in `offline_handover_entry_test.dart`,
`handover_draft_test.dart`, and `encrypted_care_cache_test.dart` cover
autosave/restoration, encrypted-file
restart, optional/stale recipients, user/circle isolation, expiry, logout,
revocation, stale saves, storage failures, current-task review, confirmed and
uncertain send outcomes, no replay, discard confirmation, and a small screen with
large text and keyboard insets. Cloud services and platform key storage use test
doubles; actual encrypted Hive files are exercised.

The entry regression follows real app navigation through caregiver login,
successful online refresh, a disconnected/pending cloud read, opening the editor,
local autosave, and offline app restart/restoration. It checks that review/send
and shared-record actions stay disabled, and that a patient cannot use the same
entry point. This is automated coverage with Auth/cloud/storage test doubles,
not a live emulator or hosted verification.

### User-reported Android emulator results

On **2026-10-13**, the user reported that offline draft editing, restoration after
reopening the app, and successful **manual sending after reconnecting** work on
the Android emulator. These results were not independently repeated during this
backup. Manual sending does not verify automatic-send prevention or every
membership, snapshot, failure, or multi-account scenario.

### Remaining unverified checks

Physical-device, iOS, manual cache-expiry, offline-revocation, and the full hosted
multi-account checks remain **unverified**. Beyond the reported emulator flows,
still verify:

- Force-stop/reopen after **Saved**, online and offline; confirm note, recipient,
  and attempted-send warning restore. Test background/keyboard behavior and
  secure-storage/disk failures on signed Android and iOS builds.
- Switch users/circles, log out offline, pass cache expiry, and reconnect after
  patient removal. Confirm inaccessible drafts disappear and other circles remain
  isolated. Physical-device, iOS, manual cache-expiry, and offline-revocation
  checks remain unverified.
- With two hosted caregivers, remove/change a recipient or change pending tasks
  during review. Verify revalidation, final server snapshot, authorization,
  acknowledgment restrictions, and history after an interrupted send. Confirm
  reconnect never sends and checking history prevents an accidental retry.
- Check the ephemeral online-only web form and screen-reader announcements on
  actual targets. Automated layout checks do not replace rendered device checks.

No new remote migration is required; existing versioned SQL files are unchanged.
