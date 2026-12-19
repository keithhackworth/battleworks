# BattleWorks HTTP world storage

The game now uses `https://groupboard.app/api/battleworks/v1`, hosted by the
existing GroupBoard public API. World documents live in dedicated TiDB/MySQL
tables, independent of Roblox place files, Rojo sync and game/server restarts.
This is private saving, not public world publishing or multiplayer invitations.

## One-time owner setup

1. In Studio, **File → Experience Settings → Security → Allow HTTP Requests**.
2. In **Local Secrets**, add **BattleWorksStudioWorlds** with the supplied Studio
   key. If a domain is requested, use **groupboard.app**. This supports ordinary
   local Play without writing to Roblox's live DataStore. Saves go to the private
   Studio namespace and persist when Play stops.
3. For the published game, in **Creator Dashboard → your experience → Secrets**,
   add **BattleWorksLiveWorlds** with the supplied live key, domain **groupboard.app**.
   Published saves use a separate production namespace. Studio's local secret
   does not automatically become a live secret, or vice versa.
4. Let the Rojo plugin sync, then stop/restart Play so modules/config reload.
   **World Editor → My Worlds → Save** should say **Saved to world service**,
   with a revision. Stop Play, restart, and Open the world to verify persistence.

Terrain paint is saved in the optional `settings.terrain.markings` map. The HTTP validator accepts up to 10,000 in-bounds 2-stud cells with packed RGB values from 0 to 16,777,215. Terrain speed preferences are stored in optional `settings.terrain.speed` and `settings.terrain.speedCells`. The HTTP validator accepts 0–200% and uses −1 for inherited painted cells. The GroupBoard validator must be deployed with the 10,000-cell limit before saving worlds with more than 1,024 painted cells to an older endpoint. The total 260 KB document limit still applies.

Keys belong only in Roblox's secret settings and the API's environment, not game
scripts, replicated storage, world exports or Git. Missing credentials/disabled
HTTP produce an actionable error and leave the draft available; there is no
silent fallback to temporary saves.

## Shared Team Test using local Studio saves

Team Test runs on a cloud server. Local Secrets are not uploaded with the place,
and the private server ID must not be interpreted as proof of a saved-world
teleport. Enable the explicit test configuration instead of relying on IsStudio.

1. Save the world in ordinary local Studio Play using the HTTP provider. Use your
   real Roblox account; synthetic local test users have separate save identities.
2. In Creator Dashboard's experience Secrets, also configure
   **BattleWorksStudioWorlds**, domain **groupboard.app**, using the **same Studio
   key** configured in Local Secrets. Keep the existing live key unchanged.
3. Before starting Team Test, set
   `ServerStorage/BattleWorksStudio/TeamTestMode.Value` to **true** in Studio.
   `TeamTestHostUserId.Value` defaults to `"0"`, which uses the experience owner's
   user ID for user-owned experiences. For a group-owned experience, set this
   StringValue to the hosting person's Roblox user ID, not the group ID.
   The equivalent values live in `default.project.json` if configuring via Rojo.
4. Sync the current code and ensure the updated place/configuration is available
   to the shared cloud test (publish/commit it as required by your Studio setup).
   Restart Team Test; a Rojo update of a local client alone does not update an
   already-running cloud server.
5. Both players stay at the BattleWorks main menu. The host opens World Editor →
   My Worlds. The library banner says **TEAM TEST • Your Studio saves**. Open the
   saved world and choose Save & Play. It loads into that shared server without
   teleporting. Collaborators then choose Play BattleWorks.
6. Disable **TeamTestMode** for ordinary published play. The flag is off by
   default, refuses public servers, and intentionally selects the Studio save
   namespace only when explicitly enabled for a private test.

Only the configured host can list, load, save or install worlds in this mode.
Collaborators can enter the installed battle but cannot read the host's private
save library or replace the battlefield. Before installation, Play explains that
the host must load a test world first. Host disconnect does not discard the loaded
world; normal disconnect cleanup still removes their tanks.

If the host's list is empty, confirm the same Roblox user ID and Studio key are
used in both local and cloud testing. A cloud live namespace list is separate
from Studio saves; an empty list does not itself imply deletion. If the Studio
secret is missing from Creator Dashboard, the library reports its name rather
than silently falling back to temporary storage. This explicit mode does not
enable multiplayer invitations to normal private saved-world launches.

## Preserve the world currently open in temporary Studio Play

**Before stopping your current Play session**, choose Export JSON, copy the
selected JSON and save/paste it somewhere safe on your PC. Existing temporary
worlds cannot be recovered after their old server stops.

After source sync, credential setup and restart, open World Editor → Export JSON,
paste the backup into the JSON box and click **Import JSON (replaces draft)**.
Valid imports preserve hierarchical references, height/tilt and properties,
rebuild the private scene and clear previous history. Invalid imports keep the
current draft intact. Then use My Worlds → Save, or use File → Save As to make a separate copy. Keep the JSON as an independent backup.

## Storage behavior

- Same existing v2 schema and native validation. Server validates before saving,
  opening and launching; no client-supplied ownership or executable worlds.
- Ownership comes from Roblox Player.UserId. Studio synthetic -1/-2 test IDs are
  supported only by the Studio key; normal solo testing uses your real user ID.
- Studio and live saves are separate by design. Updates do not clear either.
  Public publishing/copying Studio worlds into live storage is future work;
  JSON import can deliberately transfer your own draft for now.
- 99 worlds/player/namespace, 512 objects and 260 KB/document, 3 MB/profile.
  Updating requires the known revision. Open a saved world before editing it;
  use File → Save As for a separate slot.
- Failed writes never show success. Retrying an identical save reuses its request
  ID to recover from a lost acknowledgment without creating duplicate revisions.
- Last 20 revisions/world are retained on the host for operator recovery, in
  addition to current saves. No revision-restore UI yet. Normal database backups
  remain necessary; version history is not an independent disaster backup.
- HTTP outage/auth errors leave editing/export available. There is no provider
  switching or empty-list substitution on errors.
- Save & Play retains current Studio empty-battle checks and published reserved
  servers; destination servers load from the same service with live credentials.
- Old Roblox DataStore saves are retained, not automatically migrated. Set the
  server-only WorldStorageProvider StringValue to DataStore to access them.
  Explicit Session is available for offline Studio fixtures and is temporary.

## Architecture and operations

`HttpWorldStore` implements the existing list/load/save/forget interface.
`PlayerWorldStorage` selects the provider from ServerStorage's
BattleWorksStudio.WorldStorageProvider (default project: Http). URL and secret
names are server-only; Secret values travel in the Authorization header.
PlayerWorldService distinguishes Studio gameplay behavior from storage durability.
WorldLibrary reports the actual backend; JSON import/export remain independent.

Backend: `/home/studio/defyant-tech/groupboard/groupboard-public-api`, blueprint
`app/routes/battleworks.py`. Additive migration:
`python3 -m scripts.migrate_battleworks_worlds`. Tables:
`battleworks_world_profiles`, `battleworks_world_versions`. Private namespace,
owner row lock, current document and history update in one transaction. This does
not use GroupBoard memberships or expose worlds through its client endpoints.

Contact Effects use an optional object record. The API normalizes Roblox's empty array encoding of a newly enabled Contact Effects record to an empty object. The hosted API was verified in the Studio namespace with a save and reload of a transparent, non-solid block set to `Damage: Destroy`. Roblox validates the target asset's actual geometry during save and load. Scoring-zone markers accept the same optional Contact Effects record, including empty-record normalization. Scoring, occupancy and objective markers preserve the optional `properties.verticalMode` value (`Absolute` or `TerrainRelative`), signed bottom offset, height, and width/depth up to 2,000 studs. Omitted mode remains absolute. The HTTP validator rejects unknown modes and Contact Effects on other marker kinds; the authoring sidecar and publication snapshot preserve game overrides for these properties.

Drawn shapes preserve optional `shape.transparency` (0–1) and `shape.followTerrain` (boolean) through Save and Open. The API validates these fields alongside the outline. Roblox validates polygon geometry and requires terrain-following markings to be non-colliding rectangles. The backend save/load suite covers both optional fields.

Tests: HTTP adapter credential/rate-independent path/retry/response checks,
durable Studio response handling, JSON import restoration and invalid-import
isolation; backend Flask tests exercise real SQL transactions using an isolated
SQLite harness, plus deployed TiDB HTTP smoke checks. Existing full Luau groups
are run without Rojo builds. Native Roblox acceptance must check local Secret
configuration, durable Save/Open after restart, saved-world Play, and published
HTTP secrets/private-server loading. Existing production DataStore saves and
current temporary drafts require explicit transfer; never delete them on upgrade.

Roblox references: [HTTP requests](https://create.roblox.com/docs/cloud-services/http-service)
and [local/live secrets](https://create.roblox.com/docs/cloud-services/secrets).
