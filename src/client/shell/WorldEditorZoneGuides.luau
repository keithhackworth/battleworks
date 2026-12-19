local Markers=require(game.ReplicatedStorage.Shared.GameplayMarkers)
local Guides={}

local teamZones={
 {"TeamSpawn","Required option"},{"TeamSpawnGroup","Required option"},{"SpecificTankStart","Optional"},
}
local teamSetup=
 "In the context menu, create or select a named game. In Game Rules → Match, enable 1v1, 2v2, 3v3 or a custom team format. Custom formats support 1–6 per side. Build for the largest enabled capacity on each side, including uneven teams.\n\n"..
 "In Gameplay Markers, choose Team spawn and click Place, then click clear, level ground. Add one position per tank for each team. Set Team ID to alpha for Team A or bravo for Team B, even if you rename those teams. Set Heading to point tanks toward the arena. Leave Spawn group and Game mode ID blank. For an elevated start use fitted solid support under the whole tank.\n\n"..
 "A Team spawn group can replace single starts. Set its team and Spawn capacity to the number of positions it replaces. Use 16 studs of spacing on a wide, clear pad and leave room on either side of the center. Move apart any overlapping positions. A Specific Tank Start can supply a position with an authored tank. Assign its team and choose a tank compatible with the game's equipment rules."
Guides.test={
 "Save, reload and launch",
 "Use File → Save, then reopen the world with File → Open World and select the named game. Click its Setup checklist to review missing bindings or starts. For each enabled format, open Test → Test this game and choose the format to save and launch. For manual participant selection, use Save & Play This Game. The server checks the course geometry, starts and equipment at launch.",
}
local combatOptions={
 {"RaceCheckpoint","Optional"},{"ScoringZone","Optional"},{"OccupancyZone","Optional"},
}
local zoneSize="Set the zone width and depth to cover the playable area, height to include tanks on that surface, and bottom offset to 0 when the zone sits directly on its support. Name it so it is easy to find in target pickers."

Guides.sections={
 {
  id="race", name="Racing",
  zones={{"RaceStart","Required"},{"RaceCheckpoint","Required"},{"RaceFinish","Required"},{"RaceRecovery","Optional"},{"ScoringZone","Optional"}},
  guide={
   {"How it works","Drivers cross checkpoints in course order, then cross the finish in the forward direction. A valid finish counts a lap or completes the attempt."},
   {"1. Set the rules","Create or select a named game. In Game Rules → Objectives → Race course, enable racing. For a first test use one lap, one attempt, simultaneous starts and First to finish. For a time trial with repeated attempts or spaced starts, use Best time instead. Allow enough time to cover an attempt. Restore world between attempts requires multiple attempts and exclusively solo formats."},
   {"2. Choose the format and place starts","Under Match, enable the team format you want. For an individual-only race, open Individual racing (no teams) and choose Use No Teams only. To offer both team and individual formats, choose Add individual racing. For No Teams, choose a minimum and maximum from 1 to 12. Leave Starting team ID blank. One Race start line serves the whole field. The format minimum controls how many racers are needed to run the match. For 1v1, 2v2, 3v3 or custom teams, place at least one Race start line for each team. Use alpha for Team A and bravo for Team B. When offering both formats, place both sets on separate clear pads. Team race outcomes require exclusively team formats.\n\nIn Gameplay Markers, choose Race start, click Place and click a clear position behind the first gate. Point Heading down the course. Set Gate width to the usable width of the line. Racers fill each line side by side, then form rows behind it. With several lines, racers alternate between them and fill the front rows before moving back. Leave Grid spacing blank for automatic spacing based on the tank footprint. Keep the full grid clear and supported. Use Delete in the game context to exclude inherited Specific Tank Starts from the race."},
   {"3. Place and bind the gates","Place at least one Checkpoint and exactly one Race finish. Give each gate a unique name. Use the same Checkpoint sequence ID (main is fine), number checkpoints 1, 2 and so on, and leave Equivalent checkpoint group blank for a single path. Aim each Heading in the direction of travel. Set width across the drivable route, depth to a shallow crossing volume, and height to cover the tank. Fit each gate to the road surface and keep every gate and start separate. Leave Game mode ID blank on game-local markers.\n\nIn Game Rules → Objectives → Race course, use Choose markers under Ordered checkpoint course and select the checkpoints in driving order. Use the reorder controls if needed and Apply targets. Use Choose markers under Finish line, select the finish gate and Apply targets. The bound order determines the route. For multiple laps, provide a driveable return from the finish to the first checkpoint."},
   {"Optional recovery and hazards","Place a Race recovery on clear ground within "..Markers.raceRecoveryDistance.." studs behind a bound checkpoint, facing the driving direction. Use one recovery per checkpoint stage. Select the recovery marker and use Object actions → Gameplay rules → Recovery checkpoint. Choose Recover at checkpoint for the relevant incident in Race incidents. Recovery uses the most recently passed checkpoint. If that checkpoint lacks a recovery point, the attempt is invalidated. Before the first checkpoint, recovery returns to the start.\n\nTo add a failure area, place a Scoring zone over the hazard. "..zoneSize.." In Object actions → Gameplay rules for the marker, choose Use as race failure zone, then set On entering a failure zone to the desired behavior. For example, Add a time penalty adds the configured penalty seconds to the attempt."},
   {"4. Save and check","Save, reopen the game and check its readiness for every enabled format. If deployment is short, check the test roster size or each team's capacity and the start assignments. If a crossing fails to count, check target order, forward heading and the gate volume. With alternate gates, use the same Equivalent checkpoint group on each alternative and bind just one representative per stage. If recovery fails readiness, verify its checkpoint and move it closer on the approach side. Test with the chosen format and drive the complete route."},
  },
 },
 {
  id="bridges",name="Falling Bridges",zones=table.clone(teamZones),
  guide={
   {"How it works","Teams can destroy opposing tanks directly or destroy the ground supporting them. Environmental kills can also score."},
   {"1. Deploy both teams",teamSetup},
   {"2. Build destructible crossings","Use the Assets tool to place solid, destructible bridge sections between safe platforms. Give separate sections distinct names. Below the bridge, place a solid floor. In its Contact Effects, set damage to Destroy so a falling tank is destroyed on contact. Keep starts out of the collapsing area. The scoring rules need no bridge bindings. In Combat allow weapons and damage to destructible assets and tanks. Turn off bridge regeneration for a crossing that stays broken. Set Environmental damage to tanks to Allow."},
   {"3. Configure scoring and test","In Game Rules → Scoring enable Score environmental destruction and set Points for environmental destruction to 1. To match the shipped example, set match duration to 3 minutes, score limit to 8 and disable sudden-death overtime. Save and reopen, check readiness for each format, then deploy. Shoot a section out from under a tank and confirm that the resulting environmental destruction scores. If the bridge stays in place, check solidity, destructibility and projectile asset targeting. If tanks survive the drop, check the terrain and environmental damage rules."},
   {"Optional: Back-and-forth team scoring","Place one Checkpoint at each end of the map, inside the scoring area you want tanks to reach. Name them West and East, use the same Checkpoint sequence ID, and set Checkpoint number to 1 and 2. Make each volume wide and deep enough to catch all valid approaches, including three tanks side by side. Fit its height to the driving surface.\n\nSelect West and choose Object actions → Gameplay rules → Add Reach checkpoints in order. In Game Rules → Objectives, open the objective and its Target groups. Select both checkpoints in the same group in West, East order and Apply targets. Set Applies to = Each participant, Traversal direction = Both, Sequence repetition = Alternating, Points per completed sequence = 1, Award points to = Team, Complete goal on traversal = Off and Can finish the match = Off. In Advanced objective settings keep intermediate points at 0 and destruction and respawn policies at Reset.\n\nEach tank must visit one end before the opposite end awards a point to its team. The scored endpoint automatically starts the return leg. Returning to the same endpoint cannot score again. Three teammates can earn three team points independently, even if their crossings are out of sync. The checkpoint volumes themselves detect the scoring arrivals. If you already have Zone entry scoring objectives for the two endpoints, remove those objectives to avoid extra points. Ordinary objective prerequisites unlock completed goals and do not enforce repeated alternating visits.\n\nFor crossing-only scoring, set Points for destroying an opponent and Friendly destruction penalty to 0 and turn off Score environmental destruction. Choose a score limit or match duration. Test by driving into the first endpoint, then the opposite endpoint, then returning. Try reentering the same endpoint and crossing with multiple teammates at different times."},
  },
 },
 {
  id="hill",name="King of the Hill",
  zones=table.clone(teamZones),
  guide={
   {"How it works","A team wins by continuously occupying a designated hill. Set up the hill using the Hold objective zones objective."},
   {"1. Deploy both teams",teamSetup},
   {"2. Place and bind the hill","Place one Occupancy zone on the hill. "..zoneSize.." On the selected zone, open Object actions → Gameplay rules and choose Add Hold objective zones to bind it. Keep the objective scoped to Each team and eligible to either team. Choose Any occupancy and 10 continuous seconds. One eligible tank can hold the hill. Set interruption to Reset so leaving the hill clears the timer. Keep completion frequency Single and enable Can finish the match and choose Victory. Use Allow Bunny and stationary tanks if those tanks should count."},
   {"3. Save and test","For a hold-only victory, remove tank destruction scoring from the Objectives list and set the Match duration and score limit to 0. Save and reopen, then verify readiness and start the selected format. Enter the hill, leave before ten seconds, then enter again and stay until the outcome. If progress does not start, inspect the target binding, eligible team, zone volume and bot eligibility."},
  },
 },
 {
  id="deathmatch",name="Team Deathmatch",
  zones=table.clone(teamZones),
  guide={
   {"How it works","Teams score for destroying enemy tanks. The rules can end a match on score or time and control respawns and overtime."},
   {"1. Deploy both teams",teamSetup},
   {"2. Set match rules","Keep weapons, weapon damage and tank destruction scoring enabled. Use one point per enemy destroyed, a positive score limit such as 5, and a match duration such as 5 minutes. Keep respawning enabled for repeated engagements. Choose allowed weapons that match the participants' tanks."},
   {"Optional objectives","A Checkpoint can score route progress through a Reach checkpoints objective. Number gates in driving order and bind them in that order. A Scoring zone can award points on entry through a Zone entry scoring objective. Choose the entering team, points recipient and repeat frequency. An Occupancy zone measures who stays inside for Hold objective zones. "..zoneSize.." All objective targets are bound in Game Rules."},
   {"3. Save and test","Save, reopen and check readiness for every enabled format. If a team lacks capacity, check its Team ID and count positions rather than markers. If deployment reports a blocked start, move it to clear solid ground. Start the match, destroy an opposing tank, and verify score and respawn."},
  },
 },
 {
  id="ravine",name="Ravine Top/Bottom",
  zones=table.clone(teamZones),
  guide={
   {"How it works","Team A crosses bridges to score. Team B shoots bridge sections and scores when crossers enter the ravine floor."},
   {"1. Deploy the teams",teamSetup.." Put Team A at bridge approaches and Team B on safe high ground overlooking the spans."},
   {"2. Author the crossings","Place solid, destructible bridge sections and name them. In Combat set projectile tank targets to None and projectile asset targets to None. Select a bridge section and use Object actions → Gameplay rules → Add Asset condition. In its Target groups, add all bridge sections to that same target group. Keep Can finish the match off and completion points at 0. In Combat → Projectile targeting, set Team B world objects to Bound objective assets and select the bridge target group in that row. Adjust Team B turret limits in Controls for the intended firing position."},
   {"3. Bind the gates and floor","Place two separate Checkpoints at opposite ends of each crossing. Give each crossing its own sequence ID, give its gates consecutive numbers, and on the first gate of each route choose Object actions → Gameplay rules → Add Reach checkpoints in order. In Target groups, add the other gate and apply them in driving order. Scope it to Team A, set repetition to Restartable, direction to Both, attribution to Team and points to 1. Leave it running for repeat scoring.\n\nPlace a Scoring zone on the ravine floor. "..zoneSize.." Choose Object actions → Gameplay rules → Add Zone entry scoring. Scope it to Team A, set entering team to Team A and recipient to Opposing team. Award 1 point once per deployment, in advanced settings reset checkpoint progress and suppress environmental credit for the same incident."},
   {"4. Save and test","Disable tank destruction scoring and sudden-death overtime. Set a score limit such as 8 and a duration such as 3 minutes. Save and reopen, check readiness for each team format, then test both directions across a bridge and destroy a bound section from Team B's position. Verify an entering Team A tank awards Team B a point. Check team scope and target bindings if a crossing or fall does not score."},
  },
 },
 {id="general",name="General-purpose",zones={{"LegacyStart"},{"IndividualSpawn"},{"SpecificTankStart"},{"ObjectiveZone"},{"GroundLabel"},{"ConfigurationZone"}}},
}

table.insert(Guides.sections[2].zones,{"RaceCheckpoint","Optional"})
table.insert(Guides.sections[2].zones,{"ScoringZone","Optional"})
table.insert(Guides.sections[3].zones,{"OccupancyZone","Required"})
for _,zone in combatOptions do table.insert(Guides.sections[4].zones,zone) end
table.insert(Guides.sections[5].zones,{"RaceCheckpoint","Required"})
table.insert(Guides.sections[5].zones,{"ScoringZone","Required"})

function Guides.relevant(mode)
 if not mode then return "general" end
 if mode.rules.raceEnabled then return "race" end
 local checkpoint,occupancy,entry
 for _,goal in mode.goals or {} do
  checkpoint=checkpoint or goal.kind=="ReachCheckpoints"
  occupancy=occupancy or goal.kind=="ZoneOccupancy"
  entry=entry or goal.kind=="ZoneEntryScoring"
 end
 if checkpoint and entry and mode.rules.projectileAssetsTeamB=="Objective" then return "ravine" end
 if occupancy then return "hill" end
 if mode.rules.environmentKills then return "bridges" end
 return "deathmatch"
end

return Guides
