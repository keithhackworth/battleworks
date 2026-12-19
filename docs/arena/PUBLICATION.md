# World and game publication

Private drafts, invite-only match snapshots, and officially published snapshots are distinct records. Publication validates a detached world/game pair, writes an immutable version, then advances a catalog pointer with an expected revision. A failed pointer update leaves the previous publication usable; active matches keep their pinned versions. Disable/archive affects future rotation, not historical reads.

World ownership, authenticated actor identity, asset access, marker requirements, typed rule ranges, supported formats, and implementation compatibility are checked server-side. Missing setup is distinct from incompatibility and disabled content. A publication or private snapshot never grants access to the editable source.

Primary modules: `ArenaService`, `ArenaCatalog`, `ArenaRegistry`, `ArenaRules`, `ArenaAuthorization`, `PlayerWorldService`, and `HttpWorldStore`. Target publication and world-service integration tests.

## Publication identity and withdrawal

Each world-local game has a stable game identity and independent publication pointer. An immutable publication records source owner, world ID and revision, game ID and revision, resolved inheritance, normalized rules, objective bindings, team names, compatible formats, and the publication version. Sibling games have separate pointers. A Global edit or sibling publication does not alter a live game version.

Publication validates every declared format and all required assets, markers, objectives, spawn capacity, equipment restrictions, and implementation compatibility before writing the immutable snapshot. An individual race needs one starting line. Publication validates the generated grid for its declared maximum. A draft save racing with publication either uses the acknowledged revisions used by validation or fails cleanly. A pointer compare-and-set failure leaves the prior version active.

For autonomous seat filling, publication resolves the author’s saved builds, eligible owned tank members of packages, or stock tanks for Random tanks and class policies with no selected packages, together with the selected BW programs at the time of publication. The immutable game snapshot records package and program revisions, resolved assemblies, bus settings, paint, program source, and per-package program eligibility. Editing or deleting those assets affects subsequent draft checks and publications. The existing version continues to use its frozen assets. Match provisioning copies only the actual selected tanks and programs into the match snapshot.

The winning pair is revalidated immediately before preparation. If a pointer is withdrawn or becomes incompatible before pinning, the offer is cancelled and the original queue priority is restored. Once pinned, the match reads only the immutable snapshot. Rollback selects a prior known-good pointer or disables future rotation and preserves historical snapshots. A missing exact snapshot or runtime at deployment fails allocation and returns the roster through the queue recovery path.

The named-game publication path enforces the official-catalog policy from acknowledged Global world settings. It pins the private-competition policy and thumbnail with the game snapshot. Private and public launches use the published game’s rules and resolved world; the compatibility adapter continues to read legacy world overrides for historical world/mode pairings. Tests cover sibling independence, failed publication retaining the prior pointer, and a reserved host receiving the selected immutable version.


The ordinary private-match catalog lists active named-game publications with at least one server-validated format and private competition enabled. It uses the publication identity and version for selection, so distinct games may share a title. An already selected historical snapshot keeps the existing pinned-version behavior. My Saved Worlds and editor-origin creation are Arena developer workflows for MVP. Private invitations still admit eligible non-developer participants.


### Studio race review build

Studio and live places use separate Arena catalogs. Publish the named game in the environment where it will enter matchmaking. In World Editor, choose **Review publication** from the setup checklist, then **Publish game** to confirm. The editor confirms which catalog received the publication. The publication screen shows the catalog scope, the current published version and formats, and the formats in the saved draft. Studio review publications last only for the current session.

The optional `ServerStorage/BattleWorksStudio/ArenaReviewRace` BoolValue enables a session-local Arena catalog in Studio. `ArenaStudioRace` publishes **Test Track Sprint** and **Iron Yard Team Battle** through normal named-game validation. Iron Yard uses a separate authored world with mirrored cover, flanking lanes and three starts per side. The flat, one-lap course has two ordered gates, one finish, room for one or two owned tanks, and weapons disabled. The review artifact enables the flag and uses session world storage. In an ordinary Studio build with an empty or unavailable Arena catalog, **Load Test Track Sprint** switches that Studio session to the same review catalog. Studio refuses that switch while a private lobby is active or the current Studio catalog already contains published games. Reloading the review track preserves publications within the current review session. It does not write to the hosted Arena catalog. Group 101 checks world validation, publication, ordinary-player discovery, and private match configuration.


## Game classification

A named-game publication pins the game type ID beside its resolved rules and world. Approval governs discovery and does not edit the published runtime data. Legacy revisions without a type retain their race, individual battle, or team battle classification. Pending publications are available only for private matches to the creator, their Roblox friends, and reviewing administrators. Private roster access is evaluated before launch. Reclassifying a pending publication creates a new immutable revision and preserves existing pins. Administrators control official publication. An explicitly authorized creator can publish their own pending type for limited review.
