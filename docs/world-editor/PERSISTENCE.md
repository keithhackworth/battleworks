# World Editor persistence and publication

## Save worker and recovery acceptance

To import into a saved world, open it in Global, choose **File → Import JSON**, paste the document, and confirm **Import into World**. The import stages the replacement in the editor. Save uses the opened world’s ID, source identity, and acknowledged revision. Global-only JSON keeps existing named games and defaults. An authoring envelope supplies replacements for those configurations. The confirmation identifies the scope, and a failed flush or stale revision protects the saved world from overwrite.

Save and Save & Play use the current world's internal ID. New drafts receive one automatically. Save As allocates a separate ID and retains it on retry. The optional World name field edits the display name. A blank field keeps the current name.

The server-only atomic authoring adapter stores an isolated owner record with per-world revisions, ID tombstones and the latest-write receipt. Its limits are 99 worlds and 3 MB per owner record. Legacy worlds load as authoring revision zero while retaining the legacy source revision. Each committed adapter write uses one atomic update and the first write also reads the checked baseline.

Run one save worker over detached snapshots. New World drafts and reopened saves debounce committed changes by 500 ms. Initial scratch drafts and imports begin autosaving after explicit Save. Undo and redo schedule saves through the same worker. Explicit Save remains available.

For an ambiguous Global acknowledgement, recognize success only when the authoritative next revision matches the canonical requested content. Game retries reuse the original receipt and expected revision. If Global succeeds and the game write fails, retry the retained game intent before advancing Global again. Offer retry or explicit cancellation after a failed flush. Save As can preserve a separate copy, and explicit reopen can discard pending edits. Reopen reads the sidecar for the same world identity. Legacy JSON export carries Global only.

Verify rapid edits, delayed responses during context switches, explicit Save with no changes, undo and redo, and successful reopen after a degraded sidecar read. Verify that a newer revision conflicts safely with an older retry.

Draft state is private editor/document state. Logical gestures enter one history record; autosave is debounced after explicit Save and uses independent Global/game acknowledgements. Flush before context changes, World Settings, leaving/replacing a draft, or Save & Play. Failed writes retain pending edits and report failure; stale acknowledgements cannot reopen a closed editor or launch an old revision.

Save & Play resolves an acknowledged revision, validates it, and launches a private sandbox. It does not publish, change catalog pointers, or expose editable source. Private drafts, invite-only match snapshots, and public published versions are separate records.

Publication validates a detached pair, writes an immutable version, then advances a catalog pointer with an expected revision. Failed pointer writes leave the previous version usable. Active matches pin their versions. Disable/rollback changes future selection or chooses a prior known-good version; it never rewrites an immutable snapshot.

Source boundary: `WorldEditorDocument`, `WorldAuthoringStore`, `PlayerWorldService`, `PlayerWorldStorage`, `HttpWorldStore`, `ArenaService`, and `ArenaCatalog`. Verify storage, revision conflict, builder integration, publication, reserved-server, and disconnect cleanup tests; native HTTP/secret/stop-play-open acceptance remains a release gate.

## Authoring save state transitions

| State | Required behavior |
|---|---|
| Draft dirty | Keep edits in memory and show the dirty state. A failed or delayed write must not discard the draft. |
| Save requested | Bind the request to owner, world ID, expected Global/game revision, canonical content, and an idempotent write identity. Do not issue a second logical write merely because acknowledgement is delayed. |
| Acknowledged | Record the authoritative revision and receipt. Explicit Save confirms success in the save dialog and editor status bar after acknowledgement. Global and game acknowledgements are independent. |
| Acknowledgement lost | Reconcile the write identity and canonical content against the server before retrying. A receipt can be replayed only with the same content and expected revision. |
| Revision conflict | Preserve pending changes and offer reload or reconciliation. A retry based on an older expected revision must conflict safely after a newer write. |
| Global succeeded, game failed | Retain the game-sidecar intent and retry it against the acknowledged Global revision. Do not advance Global again to make the game write appear complete. |
| Sidecar read fails | Keep Global authoring available, disable game authoring until the sidecar can be read successfully, and report the degraded state. Do not interpret a missing sidecar as an empty game set. |
| Editor closes or changes context | Flush pending writes first. Late acknowledgements are ignored if their editor/session lease is no longer current. |

The authoring envelope wraps the existing world document as Global. A game stores stable identity, additions, exclusions, and typed `set`/`clear` operations. It does not store a flattened world copy. Whole-property replacement applies to arrays and unsupported nested structures. Stable IDs and ID tombstones prevent reuse from binding old references to new entities. Legacy reads remain available and the first authoring write forks a checked legacy baseline without changing the legacy record.

Acceptance covers ambiguous acknowledgement, identical retry, conflict preservation, separate Global/game revision advancement, Global-success/game-failure retry, sidecar read failure, owner isolation, Save As, close/reopen, two-client conflicts, and a Save & Play launch from the acknowledged revision.

## Delete a saved world

**File → Delete World** is available to the administrator who owns the open save. The confirmation uses the saved name, named-game count and exact Global and game revisions. System worlds are protected.

The authoring store records a deletion intent before withdrawing matching game and legacy world publication pointers. The catalog fences that source identity against new publication in the same indexed update that withdraws its pointers. The Global provider then deletes the exact revision. The authoring store clears the sidecar and records the latest completion receipt. If a service interrupts the operation, retry the confirmation to resume it. If another server committed a newer Global revision before deletion, review and confirm that revision before retrying. Exact published snapshots remain readable for matches that already pinned them.
