-- An editor test leases the local battlefield. The engine owns sequencing and
-- results. The composition root supplies the existing world and tank services.
local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Markers=require(Shared.GameplayMarkers)
local Height=require(Shared.WorldHeightfield)
local Validation=require(Shared.ArenaMarkerValidation)
local Host={}
Host.__index=Host

function Host.new(adapter)
 return setmetatable({adapter=adapter},Host)
end

local function deployment(document,modeId)
 local points={}
 local settings=document.settings
 for _,marker in Markers.list(document) do
  if (marker.kind=="TeamSpawn" or marker.kind=="TeamSpawnGroup" or marker.kind=="IndividualSpawn") and (not marker.modeId or marker.modeId==modeId) then
   local group=marker.team or false
   points[group]=points[group] or {}
   local capacity=marker.capacity or 1
   local heading=math.rad(marker.heading)
   for index=1,capacity do
    local offset=(index-(capacity+1)/2)*(marker.properties.spacing or 0)
    local x=marker.position[1]+math.cos(heading)*offset
    local z=marker.position[3]+math.sin(heading)*offset
    local y=marker.properties.elevation or Height.sample(settings.terrain,settings.width,settings.depth,x,z)
    table.insert(points[group],{x=x,y=y,z=z,yaw=-heading,elevated=marker.properties.elevation~=nil})
   end
  end
 end
 return points
end

function Host.checkDeployment(world,modeId,teams,vehicles,maxPlayers)
 local points=deployment(world.document,modeId)
 for team,capacity in teams do
  if #(points[team] or {})<capacity then return false,"Add "..capacity.." deployment positions for "..team end
 end
 if maxPlayers and #(points[false] or {})<maxPlayers then return false,"Add "..maxPlayers.." individual deployment positions" end
 local markers={}
 for _,marker in Markers.list(world.document) do
  if (teams[marker.team] or (maxPlayers and marker.kind=="IndividualSpawn")) and (not marker.modeId or marker.modeId==modeId) then table.insert(markers,marker) end
 end
 return Validation.teamSpawns(world.document,markers,vehicles,world.bodies)
end

function Host:create(config)
 local adapter=self.adapter
 local points=deployment(config.world.document,config.mode.id)
 local run
 local function spawn(ctx,slot,index,pose)
  local current=ctx.view()
  local life=(run.lives[slot.id] or 0)+1
  local tank=adapter.spawn(ctx.config.id,current.run,if current.state=="Active" then current.round else current.round+1,slot,index,pose,life)
  if not tank then return nil end
  run.tanks[slot.id]=tank
  run.lives[slot.id]=life
  if (slot.kind=="Bunny" or tank.arenaAutoOnly) and not adapter.startBunny(tank,slot) then error("The test Bunny program did not start") end
  return tank
 end
 local function deploy(ctx,slot)
  local group=slot.team or false
  local index=(run.assigned[group] or 0)+1
  run.assigned[group]=index
  local pose=assert(points[group] and points[group][index],"Add a deployment position for "..(slot.team or "individual participants"))
  if adapter.spawnClear then assert(adapter.spawnClear(slot,pose),"Deployment position is obstructed") end
  local tank=assert(spawn(ctx,slot,index,pose),"Could not create the test tank")
  if slot.kind=="Player" then run.awaiting[slot.userId]=tank end
 end
 local function respawn(ctx,id)
  local slot
  for _,candidate in config.participants do if candidate.id==id then slot=candidate;break end end
  if not slot then return false,"Participant unavailable" end
  local group=slot.team or false
  local best,chosen=-math.huge,nil
  for index,pose in points[group] or {} do
   if adapter.spawnClear and not adapter.spawnClear(slot,pose) then continue end
   local distance=math.huge
   for otherId,tank in run.tanks do
    if otherId~=slot.id and (if not slot.team then config.rules.weapons~=false else ctx.relationship(slot.team,tank.arenaTeam)=="Hostile") and tank.state.health>0 then
     local p=tank.state.position
     distance=math.min(distance,(p.X-pose.x)^2+(p.Z-pose.z)^2)
    end
   end
   if not chosen or distance>best then best,chosen=distance,index end
  end
  if not chosen then return false,"All team spawns are occupied or invalid" end
  local previous=run.tanks[id]
  if previous then adapter.remove(previous);run.tanks[id]=nil end
  local tank=spawn(ctx,slot,chosen,points[group][chosen])
  if not tank then return false,"Tank creation failed" end
  if slot.kind=="Player" then
   if run.players[slot.userId] then adapter.reseat(slot.userId,tank)
   elseif run.awaiting[slot.userId] or run.reconnecting[slot.userId] then run.awaiting[slot.userId]=tank end
  end
  ctx.note("RespawnSpawnSelected",{participant=id,team=slot.team,position=points[group][chosen],index=chosen})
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
   run={config=config,tanks={},awaiting={},players={},assigned={},lives={},reconnecting={},deadline=adapter.clock()+(adapter.admissionTimeout or 30)}
   self.active=run
  end,
  load=function()
   run.loading=true
   adapter.load(config.hostUserId,Data.copy(config.world.document))
  end,
  deploy=deploy,
  respawn=respawn,
  ready=function()
   assert(not next(run.awaiting) or adapter.clock()<run.deadline,"Test participants did not enter in time")
   return not next(run.awaiting)
  end,
  resetRound=function(ctx)
   for user in run.players do adapter.unseat(user) end
   removeTanks()
   run.assigned={};run.lives={}
   adapter.load(config.hostUserId,Data.copy(config.world.document),true)
   for _,slot in config.participants do deploy(ctx,slot) end
   for user in run.players do
    adapter.reseat(user,assert(run.awaiting[user]))
    run.awaiting[user]=nil
   end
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
 end
 return tank
end

return Host
