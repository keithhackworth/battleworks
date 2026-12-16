# Arena reference worlds

Copy the entire JSON file into **World Editor → File → Import JSON** while editing Global. Use a fresh World ID for a separate copy, then save in **My Worlds**. Reopen the save and choose a named game in **Games**. Use the **Setup checklist** and **Test** to preview it. With Arena developer permission, use **Review publication → Publish game** in a Studio review session, then find the game in the private catalog. Public playlists only offer active eligible publications. These files are fixtures, so keep them out of production rotation.

| File | Named games and setup |
|---|---|
| [reference_flat.json](reference_flat.json) | **Team Deathmatch** uses clear team starts and awards points for enemy destruction. **King of the Hill** awards two points every two seconds of uncontested control of the center zone. Six points wins. **Checkpoint Route** binds two ordered checkpoints to a finishing traversal goal. **Target Objective** binds the destructible block to a Team A finish goal. All four share flat ground and team starts. |
| [reference_bridges.json](reference_bridges.json) | **Falling Bridges** uses destructible bridge spans and environmental kill scoring. **Ravine Top/Bottom** uses the same geometry with asymmetric starts, two ordered crossing routes, a ravine Scoring Zone and bound deck sections for defender fire. |
| [reference_tank_circuit_race.json](reference_tank_circuit_race.json) | **Circuit Race** uses a clear starting grid, four directional checkpoint gates, a finish, two laps and a finish grace period. |
| [reference_downhill_time_trial.json](reference_downhill_time_trial.json) | **Downhill Time Trial** uses graded terrain, a start grid, three downhill gates, a finish, a failure zone and a recovery position. Three attempts count toward the best adjusted time. |

JSON import accepts both a Global backup and the versioned authoring envelope in these examples. The existing JSON export is Global-only. My Worlds saves and reopens the named games through normal authoring storage.
