# Matchmaking, voting, and handoff

## Admission failure and selection worker rules

Use atomic MemoryStore updates for user, tank and equipment assignments. A cancellation must fence admission and allow a claimed destination to stop gameplay before equipment is released. Deploy only after all required arrivals. Start countdown only after all required participants enter the battlefield. Insufficient pre-match participation cancels the match and returns eligible players to matchmaking with priority where practical. Preserve lobby membership and rematch configuration when the origin job is available. Exercise unauthorized, duplicate and late arrivals, overlapping launches for the same account or tank, and abandoned reservations.

The public map ballot lasts eight seconds. Sample up to three distinct eligible worlds without replacement. Authenticated origins submit the ballot ID and a choice index or abstention. Use a short fenced selection lease so competing workers avoid duplicate catalog scans. Poll only in origins with participants, back off on failures, and expire unfinished selection and preparation automatically. Exercise simultaneous vote changes and final votes, expiry, service throttling, and withdrawal during each ballot and at pinning.

Queues are formed by playlist and supported format. The No Teams queue selects published games with an individual format whose configured maximum fits the human roster and whose minimum is met by players or permitted autonomous tanks. A lobby records participants, team assignments, selected tanks, readiness, a versioned candidate set, voting state, and deadlines. Voting is server-owned and counts one response per human. The ballot can show one published map when that is the only eligible option. Private hosts select their own game and world.

Before handoff, revalidate eligibility, tank/equipment readiness, world and game versions, participant capacity, and permissions. Reserve resources only after validation; release them on cancellation, disconnect, failed handoff, completion, or server failure. The match host receives an authorized pinned reference, not an editable world document. Private matches are access-controlled and progression-disabled unless a later approved policy changes that boundary.

Start with `ArenaQueue`, `ArenaVoting`, `ArenaPublicMatchmaking`, `ArenaPrivateLobby`, `ArenaTransport`, and `ArenaRobloxTransport`. Target `ArenaTransport.spec.luau` and the Arena phase groups.

The public pre-match screen can request aggregate waiting counts by format. Counts exclude expired entries and participants already assigned to offers. Reads are shared and throttled per origin server. Find a Match displays eligible approved game types for the selected format, with waiting rosters grouped by type and ordered by remaining wait. Players can queue for a specific type or any eligible type. The public browser exposes waiting groups only. Invitations and limited pending publications use the private catalog. Maps become available after the server forms a roster and resolves the game policy.

## Timed public fill

Start Battle validates the selected format and owned tank, then closes the player’s previous Arena lobby, test, or assignment before entering the queue. When cancellation is still settling, the matchmaking screen shows progress and retries admission after cleanup. Starting the same queued entry again resumes it. Players see the oldest open group’s 30-second deadline. A full group can proceed sooner. At expiry, formation atomically seals the waiting roster. Players who joined at or after the deadline stay queued for a later match. Public formation never adds a participant to an existing offer, allocation or active match.

Empty seats in public team matches are filled at deployment with randomly selected compatible stock tanks and BW programs. At the fill deadline No Teams seals the compatible human roster and adds only enough autonomous tanks to meet the selected game’s minimum. A race bot drives toward the next checkpoint exposed by the game’s Bunny course-information rule. Games that disallow Bunny or withhold course information from racers wait for enough humans. The published game and its concrete participant range are pinned before travel. No Teams discovery uses the pinned format definition and retries an empty server-side cache on explicit join. Arena reports whether the current catalog is empty, published content is excluded, or published games fail launch validation. Only human players vote, need readiness snapshots or receive admission grants. The origin validates committed tanks during preparation. That validation provides a timeout fallback without marking anyone Ready.

Studio uses a session-local queue and the existing local Arena runtime. The review catalog includes Iron Yard Team Battle for 1v1, 2v2 and 3v3.

Named games with **Autonomous Opponents** apply their own human minimum and vacancy policy. At the fill deadline, the queue offers games that can start with the available humans, then fills the chosen format using that game’s published autonomous pool. Later arrivals may satisfy a human minimum when the deadline roster was too small. Named games without an autonomous configuration retain legacy stock fill behavior.

## Ballot and queue transitions

1. Queue admission records participant identity, queue priority, playlist, supported format, selected tank, readiness, and the origin job. Duplicate requests are idempotent.
2. Candidate selection snapshots the eligible active published game/world pairs and the format before opening a ballot. Assigned-world and required-world policies are applied before sampling. The ballot keeps the chosen game type consistent across the offered maps and avoids duplicate worlds. An empty rotation ends the offer with an explanation.
3. The ballot records phase, deadline, immutable candidate manifest, one vote or abstention per participant, replacement responses, and the committed winner in the same atomic membership record. The final human response closes the ballot. The deadline also resolves an incomplete or no-vote ballot.
4. Ties and no-vote outcomes use the server voting policy. The current implementation uses random selection among tied candidates. Do not use client randomness or candidate order as an implicit tie policy.
5. Before preparation commit, re-read active publication pointers and validate the winning pair. If withdrawal or incompatibility occurs, cancel the offer and return eligible participants with their original queue priority. After pinning, later drafts, republishes, and pointer withdrawals do not change the match.

## Tank preparation

The pinned map opens a 30-second preparation stage. Configure Tank opens Motor Pool with its Arena rules and the same deadline. Ready submits a validated saved build. All humans Ready permits allocation immediately. At expiry each origin finalizes its players from their latest eligible committed configurations. Unsaved drafts remain in Motor Pool. A short fenced settlement window lets origins finish that check. If a required saved configuration is unavailable, the offer closes and eligible teammates can requeue. Dropping or disconnecting before allocation closes the offer and returns the remaining players to matchmaking with their original priority.

## Reserved-server admission and leases

The origin validates readiness, acquires expiring tank/equipment leases, and pins the world/game/configuration before releasing travel. The destination verifies the authenticated account assignment, reserved-server ID, job identity, match ID, and pinned snapshot before admitting a participant. Client teleport data identifies a route or request and does not grant admission authority.

Preparation and deployment wait for required arrivals. Countdown uses the arrival gate above. Expiry ends the wait and follows insufficient-participation cleanup. `ArenaAdmissionTimeout` is 30 seconds by default with a 5–120 second range. `ArenaReconnectTimeout` is 60 seconds by default with a 10–180 second range.

Lease updates use ownership tokens. Partial preparation rolls back claimed leases. An active destination renews leases. Cancellation first fences admission and gameplay, then releases equipment and tank leases. A crashed or abandoned match relies on bounded lease and snapshot expiry. Normal closure deletes the distributed snapshot after results are committed.

## Reconnect and terminal cleanup

Within the reconnect window, a participant returns to the same match and reattaches to the current tank or waits for its ordinary respawn. Team, score, equipment, and participant identity remain in the destination match instance. After expiry, the match cancels or applies the registered mode’s disconnect policy. Return routing offers the origin lobby job when available and a public-server fallback when it is not. Private sessions issue no competitive rewards or records.

Acceptance includes simultaneous formation workers, same-platform and mixed-platform parties, duplicate admission, missing arrivals, synchronous and asynchronous teleport errors, reservation recovery after crash, alive and awaiting-respawn reconnect, expiration, withdrawal concurrent with final pinning, and cleanup after cancellation.

## Configuration and rollout

`ArenaQueueCapacity` defaults to 40 (2–40) under `ServerStorage/BattleWorksStudio`. Public formation, the map ballot and preparation use fixed 30-, 8- and 30-second deadlines. Typed queues use a separate queue record so older jobs cannot combine incompatible playlists. A selected type travels with Queue Again and the existing offer and ballot lifecycle. The existing distributed admission and match leases are shared.

For public acceptance, use two Studio clients and a cross-job hosted session. Capture the waiting roster, ballot and preparation at desktop and compact sizes. Verify thumbnails, voting and abstention, Drop From Game, a timeout with an open Motor Pool draft, and automatic battlefield entry. Exercise no maps, an autonomous fill, publication changes and a departure in each phase.

## Native private admission acceptance

**Native Studio multi-client**

1. Open two clients in the same server and run the existing local private lobby. Invite, assign, select owned tanks, confirm readiness, and verify countdown remains blocked until both enter.
2. Repeat through World Editor → Play With Friends from a saved unpublished world. Check results, rematch, return to the editor, and confirm the saved world and tanks remain intact.
3. Try an expired invitation, another account’s code, changed equipment after readiness, and a missing second participant. Check cleanup and reserved equipment release.

**Published Roblox experience with separate accounts**

1. Start in different server jobs. Invite an online friend through the prompt and an offline friend through a notification. Test direct code entry, revocation, expiration, and a third account entering the same code.
2. Verify both players reach the same reserved match instance. Use unauthorized, duplicate, and late arrivals. Check that no countdown starts until the complete roster has deployed.
3. Force synchronous and asynchronous teleport failures at each leg. Check the retry status and actions, admission timeout, origin-job return, and fallback when the origin server has closed.
4. Disconnect and reconnect while alive and while awaiting respawn. Verify equipment, participant identity, team, health, and scores remain associated with the existing match. Repeat after the window expires.
5. Start overlapping launches from different servers with the same account or tank, including a deliberately failed partial reservation. Stop a match server without orderly cleanup and verify the expired leases become reusable.

A private match host can choose **Extra wait before start** while configuring the lobby. The server validates and pins the delay with the match. It adds time to the first countdown after deployment, including on reserved servers. Public queue and admission timing retain their existing policies.
