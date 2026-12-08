# World and game publication

Private drafts, invite-only match snapshots, and officially published snapshots are distinct records. Publication validates a detached world/game pair, writes an immutable version, then advances a catalog pointer with an expected revision. A failed pointer update leaves the previous publication usable; active matches keep their pinned versions. Disable/archive affects future rotation, not historical reads.

World ownership, authenticated actor identity, asset access, marker requirements, typed rule ranges, supported formats, and implementation compatibility are checked server-side. Missing setup is distinct from incompatibility and disabled content. A publication or private snapshot never grants access to the editable source.

Primary modules: `ArenaService`, `ArenaCatalog`, `ArenaRegistry`, `ArenaRules`, `ArenaAuthorization`, `PlayerWorldService`, and `HttpWorldStore`. Target publication and world-service integration tests.

## Publication identity and withdrawal

Each world-local game has a stable game identity and independent publication pointer. An immutable publication records source owner, world ID and revision, game ID and revision, resolved inheritance, normalized rules, objective bindings, team names, compatible formats, and the publication version. Sibling games have separate pointers. A Global edit or sibling publication does not alter a live game version.

Publication validates every declared format and all required assets, markers, objectives, spawn capacity, equipment restrictions, and implementation compatibility before writing the immutable snapshot. A draft save racing with publication either uses the acknowledged revisions used by validation or fails cleanly. A pointer compare-and-set failure leaves the prior version active.

The winning pair is revalidated immediately before preparation. If a pointer is withdrawn or becomes incompatible before pinning, the offer is cancelled and the original queue priority is restored. Once pinned, the match reads only the immutable snapshot. Rollback selects a prior known-good pointer or disables future rotation and preserves historical snapshots. A missing exact snapshot or runtime at deployment fails allocation and returns the roster through the queue recovery path.

The named-game publication path enforces the official-catalog policy from acknowledged Global world settings. It pins the private-competition policy and thumbnail with the game snapshot. Private and public launches use the published game’s rules and resolved world; the compatibility adapter continues to read legacy world overrides for historical world/mode pairings. Tests cover sibling independence, failed publication retaining the prior pointer, and a reserved host receiving the selected immutable version.
