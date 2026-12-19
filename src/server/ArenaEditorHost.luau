local Teams=require(game.ReplicatedStorage.Shared.ArenaTeams)
-- An editor test leases the local battlefield. The engine owns sequencing and
-- results. The composition root supplies the existing world and tank services.
local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Markers=require(Shared.GameplayMarkers)
local Height=require(Shared.WorldHeightfield)
local Validation=require(Shared.ArenaMarkerValidation)
local Aim=require(Shared.TurretAim)
local Objectives=require(Shared.ArenaObjectives)
local DamagePolicy=require(Shared.ArenaDamagePolicy)
local Specific=require(script.Parent.SpecificTankDeployment)
local Host={}
Host.__index=Host

function Host.new(adapter)
 return setmetatable({adapter=adapter},Host)
end

local function spawnPose(settings,marker,x,z)
 local y=marker.properties.elevation or Height.sample(settings.terrain,settings.width,settings.depth,x,z)
 return {x=x,y=y,z=z,yaw=-math.rad(marker.heading),elevated=marker.properties.elevation~=nil,
  supportAnchor=if marker.properties.elevation then {x=marker.position[1],y=marker.properties.elevation,z=marker.position[3]} else nil}
end

local function deployment(document,modeId)
 local points={}
 for _,marker in Markers.list(document) do
  if (marker.kind=="TeamSpawn" or marker.kind=="TeamSpawnGroup" or marker.kind=="IndividualSpawn") and (not marker.modeId or marker.modeId==modeId) then
   local group=marker.team or false
   points[group]=points[group] or {}
   for index=1,marker.capacity or 1 do
    local x,z=Markers.spawnXZ(marker,index)
    table.insert(points[group],spawnPose(document.settings,marker,x,z))
   end
  end
 end
 return points
end

function Host.racePositions(document,grid)
 local points={}
 for group,slots in grid do
  local positions={}
  for _,slot in slots do
   local x,z=Markers.raceSlotXZ(slot.marker,slot.slot)
   local pose=spawnPose(document.settings,slot.marker,x,z)
   pose.raceGrid=true
   table.insert(positions,pose)
  end
  points[group]=positions
 end
 return points
end

function Host.spawnCounts(document,modeId)
 local counts={}
 for team,positions in deployment(document,modeId) do counts[team]=#positions end
 return counts
end

function Host.checkDeployment(world,modeId,teams,vehicles,maxPlayers,rules)
 local racing=rules and rules.raceEnabled
 local grid
 local points
 if racing then
  local counts=table.clone(teams)
  counts[false]=maxPlayers
  grid=Markers.raceGrid(world.document,modeId,counts)
  points=grid
 else
  points=deployment(world.document,modeId)
 end
 local ok,authored=pcall(Specific.compile,world.document,modeId,Specific.geometry(world.bodies))
 if not ok then return false,tostring(authored) end
 if #authored>0 and racing then return false,"Specific Tank Starts are unavailable in race formats",{code="specificRace",entity=authored[1].markerId,team=authored[1].team and teams[authored[1].team] and authored[1].team} end
 for _,entry in authored do
  local key=entry.team or false
  if entry.team and not teams[entry.team] or not entry.team and not maxPlayers then
   return false,entry.markerId..": choose a team for this format",{code="team",entity=entry.markerId,current=entry.team}
  end
  points[key]=points[key] or {}
  table.insert(points[key],entry.pose)
 end
 for team,capacity in teams do
  if #(points[team] or {})<capacity then
   return false,if racing then "Add a Race start for "..team else "Add "..capacity.." deployment positions for "..team
  end
 end
 if maxPlayers and #(points[false] or {})<maxPlayers then
  return false,if racing then "Add one Race start with Starting team ID blank." else "Add "..maxPlayers.." individual deployment positions"
 end
 if grid then
  local markers,slotCounts={},{}
  for _,slots in grid do
   for _,slot in slots do slotCounts[slot.marker.id]=slot.slot end
  end
  for _,marker in Markers.list(world.document) do
   if slotCounts[marker.id] then table.insert(markers,marker) end
  end
  return Validation.teamSpawns(world.document,markers,vehicles,world.bodies,slotCounts)
 end
 local markers={}
 for _,marker in Markers.list(world.document) do
  if (teams[marker.team] or (maxPlayers and marker.kind=="IndividualSpawn")) and (not marker.modeId or marker.modeId==modeId) then table.insert(markers,marker) end
 end
 return Validation.teamSpawns(world.document,markers,vehicles,world.bodies)
end

local function available(tank,now)
 return tank and (tank.state.health>0 and not tank.state.publicRetired or (tank.arenaDeathUntil or 0)>now)
end

function Host:possession(actor)
 local run=self.active
 if not run or not run.config.testPossession or run.config.hostUserId~=actor then return nil end
 local tank=run.current
 return {id=tank and tank.arenaParticipant,name=tank and tank.state.tankName,team=tank and tank.arenaTeam,
  index=run.cursor or 1,total=#run.config.participants,dying=tank and tank.state.health<=0,
  ready=run.players[actor]==true,life=tank and tank.arenaLife,
  health=tank and tank.state.health,weapon=tank and tank.state.weaponId,
  equipment=tank and run.config.participants[run.cursor or 1].tank.assembly,
  bus=tank and tank.hardware and Data.copy(tank.hardware.devices)}
end

function Host:cycle(actor,direction)
 local run=self.active
 assert(run and run.config.classification=="EditorTest" and run.config.testPossession
  and actor==run.config.hostUserId and run.players[actor],"Developer test possession is unavailable")
 local total=#run.config.participants
 local cursor=run.cursor or 1
 local now=self.adapter.clock()
 for step=1,total do
  local index=(cursor-1+direction*step)%total+1
  local tank=run.tanks[run.config.participants[index].id]
  if available(tank,now) then
   if tank~=run.current then self.adapter.possess(actor,tank,run.config.rules.manual~=false) end
   run.cursor=index;run.current=tank
   return true
  end
 end
 if run.current then self.adapter.possess(actor,nil);run.current=nil end
 return false
end

function Host:updatePossession(actor)
 local run=self.active
 if run and run.config.testPossession and run.players[actor] and (not run.current or not available(run.current,self.adapter.clock())) then
  self:cycle(actor,1)
 end
end

function Host:create(config)
 local adapter=self.adapter
 local document=config.world.document
 local points=if config.rules.raceEnabled then Host.racePositions(document,Markers.raceGrid(document,config.mode.id,Markers.raceRosterCounts(config.participants)))
  else deployment(document,config.mode.id)
 local run
 local function spawn(ctx,slot,index,pose)
  local current=ctx.view()
  local life=(run.lives[slot.id] or 0)+1
  local tank=adapter.spawn(ctx.config.id,current.run,if current.state=="Active" then current.round else current.round+1,slot,index,pose,life)
  if not tank then return nil end
  tank.state.arenaTeam=slot.team
  tank.state.arenaTeamName=Teams.name(ctx.config.teamNames,slot.team)
  Aim.applyArenaLimits(tank.state,DamagePolicy.turret(ctx.config,slot.team))
  tank.arenaTestPossessable=config.testPossession or nil
  tank.arenaTestBunny=if config.testPossession and config.testBunny~=nil then config.testBunny
   else tank.arenaAutoOnly or (config.testPossession and slot.kind=="Bunny")
  run.tanks[slot.id]=tank
  run.lives[slot.id]=life
  if slot.authoredStart then
   if slot.autoStart then run.startup[slot.id]=slot end
  elseif (slot.kind=="Bunny" or tank.arenaTestBunny) and not adapter.startBunny(tank,slot) then
   error("The test Bunny program did not start")
  end
  return tank
 end
 local function startAuthored()
  for id,slot in run.startup do
   assert(adapter.startBunny(run.tanks[id],slot),"The authored BW program did not start: "..id)
   run.startup[id]=nil
  end
 end
 local function deploy(ctx,slot)
  local group=slot.team or false
  local index=(run.assigned[group] or 0)+1
  if not slot.spawnPose then run.assigned[group]=index end
  local pose=slot.spawnPose or assert(points[group] and points[group][index],"Add a deployment position for "..(slot.team or "individual participants"))
  if adapter.spawnClear then
   local clear,resolved=adapter.spawnClear(slot,pose)
   assert(clear,"Deployment position is obstructed")
   pose=resolved or pose
  end
  local tank=assert(spawn(ctx,slot,index,pose),"Could not create the test tank")
  if config.rules.raceEnabled then run.raceStarts[slot.id]={pose=pose,index=index} end
  if slot.kind=="Player" then run.awaiting[slot.userId]=tank end
 end
 local function respawn(ctx,id)
  local slot
  for _,candidate in config.participants do if candidate.id==id then slot=candidate;break end end
  if not slot then return false,"Participant unavailable" end
  local group=slot.team or false
  local best,chosen,chosenPose=-math.huge,nil,nil
  local eligible=if slot.spawnPose then {slot.spawnPose} else (points[group] or {})
  for index,pose in eligible do
   if adapter.spawnClear then
    local clear,resolved=adapter.spawnClear(slot,pose)
    if not clear then continue end
    pose=resolved or pose
   end
   local distance=math.huge
   for otherId,tank in run.tanks do
    if otherId~=slot.id and (if not slot.team then config.rules.weapons~=false else ctx.relationship(slot.team,tank.arenaTeam)=="Hostile") and tank.state.health>0 then
     local p=tank.state.position
     distance=math.min(distance,(p.X-pose.x)^2+(p.Z-pose.z)^2)
    end
   end
   if not chosen or distance>best then best,chosen,chosenPose=distance,index,pose end
  end
  if not chosen then return false,"All team spawns are occupied or invalid" end
  local previous=run.tanks[id]
  if previous and (previous.arenaDeathUntil or 0)>adapter.clock() then return false,"Death sequence in progress" end
  if previous then adapter.remove(previous);run.tanks[id]=nil end
  local tank=spawn(ctx,slot,chosen,chosenPose)
  if not tank then return false,"Tank creation failed" end
  startAuthored()
  if not config.testPossession and slot.kind=="Player" then
   if run.players[slot.userId] then adapter.reseat(slot.userId,tank)
   elseif run.awaiting[slot.userId] or run.reconnecting[slot.userId] then run.awaiting[slot.userId]=tank end
  end
  ctx.note("RespawnSpawnSelected",{participant=id,team=slot.team,position=chosenPose,index=chosen})
  return true
 end
 local function raceRespawn(ctx,id,checkpoint)
  local start=run.raceStarts[id]
  if not start then return false end
  local slot
  for _,candidate in config.participants do if candidate.id==id then slot=candidate;break end end
  local pose=start.pose
  if checkpoint then
   local document=config.world.document
   for _,marker in Markers.list(document) do
    if marker.kind~="RaceRecovery" or (marker.modeId and marker.modeId~=config.mode.id) then continue end
    local gate
    for _,candidate in Markers.list(document) do
     if candidate.kind=="RaceCheckpoint" and candidate.id==marker.properties.checkpointId
      and (not candidate.modeId or candidate.modeId==config.mode.id) then
      gate=candidate
      break
     end
    end
    if gate and Objectives.checkpointKey(gate.id,gate.properties.checkpointGroup)==checkpoint then
     local settings=config.world.document.settings
     local x,z=marker.position[1],marker.position[3]
     pose={x=x,z=z,y=marker.properties.elevation or Height.sample(settings.terrain,settings.width,settings.depth,x,z),
      yaw=-math.rad(marker.heading),elevated=marker.properties.elevation~=nil}
     break
    end
   end
   if pose==start.pose then return false end
  end
  local previous=run.tanks[id]
  if previous and (previous.arenaDeathUntil or 0)>adapter.clock() then return false end
  if adapter.spawnClear then
   local clear,resolved=adapter.spawnClear(slot,pose,previous)
   if not clear then return false end
   pose=resolved or pose
  end
  local wasAuto=previous and previous.state.controlMode=="Auto"
  local tank=spawn(ctx,slot,start.index,pose)
  if not tank then return false end
  if not config.testPossession and wasAuto and slot.kind=="Player" and slot.tank.source and not tank.arenaAutoOnly and config.rules.bunny then
   if not adapter.startBunny(tank,slot) then error("The racer’s Bunny program did not restart") end
  end
  if config.testPossession and run.current==previous and previous then
   adapter.possess(config.hostUserId,tank,config.rules.manual~=false)
   run.current=tank
  elseif not config.testPossession and slot.userId then
   if run.players[slot.userId] then adapter.reseat(slot.userId,tank)
   elseif run.awaiting[slot.userId] or run.reconnecting[slot.userId] then run.awaiting[slot.userId]=tank end
  end
  if previous then adapter.remove(previous) end
  return true
 end
 local function removeTanks()
  for slot,tank in run.tanks do
   adapter.remove(tank)
   run.tanks[slot]=nil
  end
 end
 return {
  prepare=function()
   assert(not self.active,"The local battlefield is already hosting a test")
   adapter.checkAvailable(config)
   run={config=config,tanks={},startup={},awaiting={},players={},assigned={},lives={},raceStarts={},reconnecting={},deadline=adapter.clock()+(adapter.admissionTimeout or 30)}
   self.active=run
  end,
  load=function()
   run.loading=true
   adapter.load(config.hostUserId,Data.copy(config.world.document),nil,config.world.collisionDiagnostics)
  end,
  deploy=deploy,
  respawn=respawn,raceRespawn=raceRespawn,raceResetWorld=adapter.resetRaceWorld,
  ready=function()
   assert(not next(run.awaiting) or adapter.clock()<run.deadline,"Test participants did not enter in time")
   if next(run.awaiting) then return false end
   startAuthored()
   return true
  end,
  deathSequenceActive=function()
   if not config.testPossession then return false end
   local now=adapter.clock()
   for _,tank in run.tanks do if (tank.arenaDeathUntil or 0)>now then return true end end
   return false
  end,
  resetRound=function(ctx)
   for user in run.players do adapter.unseat(user) end
   removeTanks()
   run.assigned={};run.lives={};run.startup={};run.current=nil;run.cursor=nil
   adapter.load(config.hostUserId,Data.copy(config.world.document),true,config.world.collisionDiagnostics)
   for _,slot in config.participants do deploy(ctx,slot) end
   for user in run.players do
    if config.testPossession then
     local tank=assert(run.awaiting[user])
     adapter.possess(user,tank,config.rules.manual~=false)
     run.current=tank;run.cursor=1
    else adapter.reseat(user,assert(run.awaiting[user])) end
    run.awaiting[user]=nil
   end
   startAuthored()
  end,
  cleanup=function()
   if not run or self.active~=run then return end
   self.active=nil
   local failures={}
   for user in run.players do
    local ok,reason=pcall(adapter.leave,user)
    if not ok then table.insert(failures,tostring(reason)) end
   end
   for _,tank in run.tanks do
    local ok,reason=pcall(adapter.remove,tank)
    if not ok then table.insert(failures,tostring(reason)) end
   end
   if run.loading then
    local ok,reason=pcall(adapter.restore)
    if not ok then table.insert(failures,tostring(reason)) end
   end
   assert(#failures==0,table.concat(failures,"; "))
  end,
 }
end

function Host:admission(userId,destination)
 if not self.active then return destination~="ArenaEditorTest" and destination~="ArenaPrivate" end
 local expected=if self.active.config.classification=="EditorTest" then "ArenaEditorTest" else "ArenaPrivate"
 return destination==expected and self.active.awaiting[userId]~=nil
end

function Host:detach(userId)
 local run=self.active
 if run then run.players[userId]=nil;run.awaiting[userId]=nil;run.reconnecting[userId]=nil end
end

function Host:reconnect(userId)
 local run=self.active
 if not run then return end
 for _,slot in run.config.participants do
  if slot.userId==userId then
   run.reconnecting[userId]=true
   local tank=run.tanks[slot.id]
   if tank and tank.state.health>0 then
    tank.occupantBWSource=slot.tank.source
    run.awaiting[userId]=tank
   end
   return
  end
 end
end

function Host:takeTank(userId)
 local run=self.active
 local tank=run and run.awaiting[userId]
 if tank then
  run.awaiting[userId]=nil
  run.reconnecting[userId]=nil
  run.players[userId]=true
  if run.config.testPossession then
   run.current=tank;run.cursor=1
   tank.arenaManualOverride=run.config.rules.manual~=false or nil
   if tank.arenaManualOverride then tank.state.bwRunning=false end
  end
 end
 return tank
end

return Host
