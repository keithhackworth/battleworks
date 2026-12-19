-- Arena ownership and temporary control leases. All methods run synchronously
-- through occupancy assignment: prompts/RPCs cannot yield into a second winner.
local Shared=game.ReplicatedStorage.Shared
local Config=require(Shared.BattleRoyaleConfig)
local BWConfig=require(Shared.BWConfig)
local BW=require(script.Parent.BWController)
local Components=require(Shared.VehicleComponents)
local Simulation=require(Shared.TankSimulation)
local Hardware=require(Shared.BWChassis)
local Motion=require(Shared.VehicleMotion)
local Effects=require(Shared.DamageEffects)
local Battle=require(script.Parent.LocalBattle)
local Command=require(Shared.InputCommand)
local R={};R.__index=R
-- Used only for owned tanks without an assigned or session program.
local drivingDrill=[[
while true:
    forward(3)
    wait_for_clock(get_clock().time + 3)
    stop()
    wait_for_clock(get_clock().time + 0.5)
    back(3)
    wait_for_clock(get_clock().time + 3)
    stop()
    wait_for_clock(get_clock().time + 0.5)
]]
local function clearControl(tank,reason)
 BW.stop(tank,reason);BW.clearInputs(tank);tank.bw=nil;tank.autonomyActive=false
 tank.state.bwProgramKind=nil;tank.state.bwProgramName=nil
 tank.lastBWRequest=0;tank.bwRunRequestId=0;tank.lastBWRun=nil
 tank.arenaManualOverride=nil;tank.lastPacket=-math.huge
 local state=tank.state
 state.bwRunning=false;state.bwRequestId=0;state.bwRunRequestId=0
 state.bwStatus="stopped";state.bwMessage=reason;state.bwIndex=0;state.bwCount=0;state.bwLine=0;state.bwInstruction="";state.bwWarning="";state.bwSkipped=0
end
function R.new(options)
 local self=setmetatable({options=options,members={},participantCount=0,slots={},scores={},tankScores={},scoreRevision=0,battle={multiplayer=true}},R)
 if options.autonomy then self.busOffset=math.random(0,#Hardware.Categories-1) end
 self:resetPool(options.count,"public:")
 return self
end
function R:resetPool(count,prefix)
 for _,slot in self.slots do
  local tank=slot.tank
  if tank then
   tank.state.publicRetired=true
   local occupant=tank.occupant and self.members[tank.occupant]
   if occupant then self:release(occupant,"Experiment reset.",false,true) end
   if tank.promptConnection then tank.promptConnection:Disconnect() end
   self.options.remove(slot.id,tank)
  end
 end
 table.clear(self.slots);table.clear(self.tankScores)
 self.scoreRevision+=1
 local complete=true
 for index=1,count do
  local slot={id=prefix..index,index=index,epoch=0,generation=-1}
  self.slots[index]=slot;self:spawn(slot)
  complete=complete and slot.tank~=nil
 end
 return complete
end
function R:canSwitchMode(tank)
 if tank.specificStart then return false end
 return not tank.arenaTestPossessable and (tank.arenaMatchId~=nil or tank.personality~=nil or self.options.programAutonomy==true)
end
function R:reading(member,message)
 local tank=member.tank
 return {sandbox=tank~=nil and tank.sandbox==true and tank.owner==member.player.UserId,requestId=member.lastRequest,revision=member.revision,selected=if tank then tank.id else nil,epoch=if tank then tank.state.controlEpoch else nil,generation=if tank then tank.state.generation else nil,controlMode=if tank then tank.state.controlMode else nil,manualInput=tank~=nil and tank.state.health>0 and tank.state.controlMode~="Auto" and not BW.running(tank),canSwitchMode=tank~=nil and self:canSwitchMode(tank),canRunEditorDraft=tank~=nil and self.options.allowEditorSource~=nil and self.options.allowEditorSource(tank),tankName=tank and tank.state.tankName,arenaTeam=tank and tank.state.arenaTeam,arenaTeamName=tank and tank.state.arenaTeamName,personality=if tank then tank.state.personalityName else nil,mode=if not member.inBattle then "Menu" elseif tank then "Tank" else "OnFoot",message=message}
end
function R:notify(member,message)
 self.options.notify(member.player,self:reading(member,message))
end
function R:spawn(slot)
 local kind,assembly=slot.kind,slot.assembly
 if not kind then kind,assembly=(self.options.loadout or Config.loadout)(slot.index,if self.options.autonomy then math.random else nil);slot.kind=kind;slot.assembly=assembly end
 local tank=self.options.create(slot.id,kind,slot.index,assembly)
 if not tank then slot.retryAt=self.options.clock()+1;return end
 slot.retryAt=nil;slot.generation+=1;slot.epoch+=1;slot.tank=tank
 tank.id=slot.id;tank.public=true;tank.slot=slot;tank.owner=0
 tank.state.generation=slot.generation;tank.state.controlEpoch=slot.epoch;tank.state.public=true;tank.state.occupantUserId=nil;tank.state.tankName=Components.get(tank.state).Chassis.VisualClass or kind
 tank.hitbox:SetAttribute("OwnerId",0);tank.hitbox:SetAttribute("OccupantUserId",nil)
 if self.options.autonomy then
  local focus=if slot.generation==0 then (slot.index-1+self.busOffset)%#Hardware.Categories+1 else nil
  self.options.autonomy.attach(tank,slot.index,focus,slot.lastBusAllocation)
  slot.lastBusAllocation=tank.spawnHardware.allocations
  self:startAutonomy(tank)
 end
 if not self.tankScores[slot.index] then
  local name=if tank.personality then tank.personality.name else "Tank "..slot.index
  if tank.personality and slot.index>self.options.autonomy.PersonalityCount then name..=" #"..slot.index end
  self.tankScores[slot.index]={name=name,kills=0,deaths=0}
  self.scoreRevision+=1
 end
 self:attachPrompt(tank)
end
function R:startAutonomy(tank)
 self.options.autonomy.start(tank,(self.options.autonomyClock or self.options.clock)())
end
function R:resumeProgram(tank,intent)
 if not intent or tank.state.health<=0 then return end
 if self.options.autoBlocked and self.options.autoBlocked(tank) then
  tank.parkedProgram=intent
  tank.state.controlMode="Parked"
  return
 end
 if intent.personality then
  self:startAutonomy(tank)
 elseif BW.start(tank,intent.source) then
  tank.state.controlMode="Auto"
  tank.state.bwProgramKind=intent.kind
  tank.state.bwProgramName=intent.name
 end
end
function R:attachPrompt(tank)
 if tank.promptConnection then tank.promptConnection:Disconnect()end
 if tank.prompt then tank.prompt:Destroy()end
 local slot=tank.slot
 local prompt=Instance.new("ProximityPrompt");prompt.Name="EnterPublicTank";prompt.ActionText="Enter tank"
 prompt.ObjectText=(if tank.personality then tank.personality.name.." • "else "")..((tank.assembly and Components.get(tank.state).Chassis.VisualClass) or "Bunny").." • "..(if tank.kind=="Boomer" then "Tracks" else "Wheels").." / "..(if tank.state.weaponId=="weapon.cannon" then "Cannon" else "Gatling")
 prompt.KeyboardKeyCode=Enum.KeyCode.E;prompt.GamepadKeyCode=Enum.KeyCode.ButtonX
 prompt.MaxActivationDistance=Config.InteractionDistance;prompt.HoldDuration=.2;prompt.RequiresLineOfSight=false;prompt.Parent=tank.hitbox
 tank.prompt=prompt
 local epoch=tank.state.controlEpoch
 tank.promptConnection=prompt.Triggered:Connect(function(player)if slot.tank==tank and tank.prompt==prompt then self:enter(player,tank.id,epoch)end end)
end
function R:admit(member)
 self.participantCount+=1
 self.suspendAt=nil
 self.options.admit(member.player,member)
end
function R:participantLeft()
 self.participantCount-=1
 if self.participantCount==0 and self.options.idleSeconds then
  self.suspendAt=os.clock()+self.options.idleSeconds
 end
end
function R:simulationActive()
 return not self.options.idleSeconds or self.participantCount>0 or
  (self.suspendAt~=nil and os.clock()<self.suspendAt)
end
function R:register(player)
 if self.members[player.UserId]then return end
 if self.options.nativeSpawn then player.RespawnLocation=self.options.nativeSpawn end
 self.scores[player.UserId]=self.scores[player.UserId] or {name=player.Name,kills=0,deaths=0}
 self.scoreRevision+=1
 local member={player=player,inBattle=not self.options.startInMenu,revision=1,lastRequest=0,lastAction=-math.huge};self.members[player.UserId]=member
 if member.inBattle then self:admit(member)end
 local function added(character)
  if member.deathConnection then member.deathConnection:Disconnect();member.deathConnection=nil end
  if member.tank and not member.respawnTank then
   if self.options.respawn then self:destroyed(member.tank,nil,true) else self:release(member,"Character changed.") end
  end
  task.spawn(function()
   local root=character:WaitForChild("HumanoidRootPart",10);local humanoid=character:WaitForChild("Humanoid",10)
   if self.members[player.UserId]~=member or player.Character~=character or not root or not humanoid then return end
   if member.respawnTank then
    if humanoid.Health>0 then
     self.options.characters:seat(player,member.respawnTank.state.position)
     self:tryRespawn(member)
    end
   elseif not member.tank then
    -- The fixed-step loop can already have seated the new character.
    self.options.characters:restore(player,nil,false)
   end
   if not member.inBattle then self:park(member)end
   member.deathConnection=humanoid.Died:Connect(function()
    self.options.characters:setSprinting(player,false)
    if member.tank then
     if self.options.respawn then self:destroyed(member.tank,nil,true) else self:release(member,"Character died.") end
    end
   end)
  end)
 end
 member.characterConnection=player.CharacterAdded:Connect(added)
 if player.Character then added(player.Character)end
 self:notify(member)
end
function R:sprint(player,enabled,revision)
 local member=self.members[player.UserId]
 if not member or member.player~=player or not member.inBattle or member.tank
  or revision~=member.revision or type(enabled)~="boolean" then return end
 self.options.characters:setSprinting(player,enabled)
end
function R:controlled(player,id,epoch)
 local member=self.members[player.UserId];local tank=member and member.tank
 if not member or not member.inBattle or not tank or type(id)~="string" or id~=tank.id or type(epoch)~="number" or epoch~=tank.state.controlEpoch or tank.occupant~=player.UserId or tank.state.health<=0 or tank.state.publicRetired then return nil end
 if not self.options.characters:alive(player)then return nil end
 return tank
end
function R:enter(player,id,epoch)
 local member=self.members[player.UserId]
 if not member or not member.inBattle or member.tank or member.respawnTank or type(id)~="string" then return false end
 local tank=self.options.tanks[id]
 if tank and tank.specificStart and (tank.owner~=player.UserId or tank.specificStart.affiliation~="Player") then return false end
 if not tank or not tank.public or tank.occupant or tank.state.publicRetired or tank.state.health<=0 or epoch~=tank.state.controlEpoch then return false end
 local now=os.clock();if now-member.lastAction<Config.ActionInterval then return false end
 if not self.options.characters:alive(player)then return false end
 local root=self.options.characters:root(player)
 if (root.Position-(tank.state.position+Vector3.new(0,2.5,0))).Magnitude>Config.InteractionDistance then return false end
 local blocked=self.options.enterBlocked and self.options.enterBlocked(tank,member)
 if blocked then
  member.revision+=1;self:notify(member,blocked)
  return false,true
 end
 member.lastAction=now;member.tank=tank;tank.occupant=player.UserId
 tank.slot.epoch+=1;tank.state.controlEpoch=tank.slot.epoch;tank.state.occupantUserId=player.UserId
 clearControl(tank,"Manual control.");tank.state.controlMode="Manual";tank.autoRestartAt=nil
 local source=member.editorSources and member.editorSources[tank]
 tank.parkedProgram=nil
 tank.occupantBWSource=source
 if source or tank.ownedTankId then tank.bwSource=source or tank.ownedSource end
 tank.prompt.Enabled=false;tank.hitbox:SetAttribute("OccupantUserId",player.UserId)
 local ok=pcall(self.options.characters.hide,self.options.characters,player,tank.state.position)
 if not ok then self:release(member,"Character unavailable.");return false end
 -- Successful entry grants new-tank HP, not a physical/weapon/spawn reset.
 tank.state.health=Components.get(tank.state).Chassis.Health
 tank.state.damageByWeapon={}
 if tank.effects then Effects.stop(tank.effects,tank.state)end
 Effects.severity(tank.state)
 local restored=self.options.restoreOperatorLoadout and self.options.restoreOperatorLoadout(member,tank)
 member.revision+=1;self.options.select(player,tank,member,restored);self:notify(member)
 return true
end
local function restoreTrainingPaint(tank)
 if tank.temporaryPaint then
  tank.state.paint=tank.temporaryPaint.original
  tank.temporaryPaint=nil
 end
end
function R:release(member,reason,kill,silent,eject)
 local tank=member.tank;if not tank then return false end
 local assigned=eject and self.options.programAutonomy and not tank.arenaMatchId and not tank.specificStart
  and tank.ownedTankId and tank.ownedSource
 local blocked=self.options.autoBlocked and self.options.autoBlocked(tank)
 local keepPersonality=eject and tank.personality and tank.autonomyActive and tank.bwSource==tank.personality.source
  and tank.kind==tank.slot.kind and tank.assembly==tank.slot.assembly
 local keepAssignment=assigned and tank.bwSource==assigned
 local keepProgram=(keepPersonality or keepAssignment) and not blocked and tank.state.health>0
  and not tank.state.publicRetired and BW.running(tank)
 local ejection
 if eject then
  local components=Components.get(tank.state)
  local top=math.max(components.Chassis.HitboxHeight+components.Chassis.Hitbox.Y/2,components.Turret.MuzzleHeight+2)
  local velocity=Motion.ensure(tank.state)
  ejection={position=tank.state.position+Vector3.new(0,top+Config.EjectClearance,0),velocity=Vector3.new(velocity.X,Config.EjectSpeed,velocity.Z)}
 end
 tank.parkedProgram=nil
 if keepProgram then
  tank.lastBWRequest=0;tank.bwRunRequestId=0;tank.lastBWRun=nil
  tank.state.bwRequestId=0;tank.state.bwRunRequestId=0
 else clearControl(tank,reason) end
 tank.course=nil;tank.state.course=nil
 tank.occupantBWSource=nil
 if tank.arenaMatchId then
  tank.prompt.Enabled=false
 elseif tank.ownedTankId then
  if not keepProgram then
   tank.hardware=Hardware.copy(tank.ownedHardware)
   BW.applyHardware(tank)
  end
  tank.bwSource=tank.ownedSource
 else
  tank.bwSource=tank.personality and tank.personality.source or nil
  restoreTrainingPaint(tank)
  if not keepProgram then
   if self.options.restoreLoadout then self.options.restoreLoadout(tank) end
   if tank.personality then self.options.autonomy.hardware(tank)
   else
    tank.hardware=Hardware.forTank(tank.state);BW.applyHardware(tank)
   end
  end
 end
 member.tank=nil;tank.occupant=nil;tank.slot.epoch+=1;tank.state.controlEpoch=tank.slot.epoch;tank.state.occupantUserId=nil
 tank.hitbox:SetAttribute("OccupantUserId",nil)
 if not tank.arenaMatchId and tank.state.health>0 and not tank.state.publicRetired then self:attachPrompt(tank)else tank.prompt.Enabled=false end
 member.revision+=1;self.options.select(member.player,nil,member)
 self.options.characters:restore(member.player,tank.state.position+Vector3.new(12,0,0),kill,ejection)
 if keepProgram then
  tank.state.controlMode="Auto"
  if keepAssignment then tank.state.bwProgramKind="Player";tank.state.bwProgramName="Saved program" end
 elseif assigned and tank.state.health>0 and not tank.state.publicRetired then
  tank.state.controlMode="Manual"
  self:resumeProgram(tank,{source=assigned,kind="Player",name="Saved program"})
 elseif blocked then
  tank.state.controlMode="Parked"
 elseif tank.personality and tank.state.health>0 and not tank.state.publicRetired then self:startAutonomy(tank)
 else tank.state.controlMode=nil end
 if self.options.onVacated then self.options.onVacated(tank) end
 if not silent then self:notify(member,reason)end;return true
end
function R:park(member)
 local characters=self.options.characters
 if characters:alive(member.player)then
  local root=characters:root(member.player)
  characters:seat(member.player,root.Position-Vector3.new(0,3,0))
 end
end
function R:menu(member)
 if member.inBattle then
  self:cancelRespawn(member)
  if member.tank then
   if self.options.onMenu then member.tank.state.publicRetired=true end
   self:release(member,"Returned to Main Menu.",false,true)
  end
  member.inBattle=false;member.revision+=1;self:participantLeft();self.options.depart(member.player);self:park(member)
  if self.options.onMenu then self.options.onMenu(member.player)end
  self.scoreRevision+=1
 end
 self:notify(member)
 if self.options.afterMenu then self.options.afterMenu(member.player) end
 return true
end
function R:join(member,experiment,destination)
 if not member.inBattle then
  local now=os.clock()
  if now-(member.lastJoin or -math.huge)<.5 then member.revision+=1;self:notify(member,"Please wait a moment before rejoining.");return false end
  if self.options.beforeJoin then
   local ok,message=self.options.beforeJoin(member,experiment,destination)
   if not ok then member.revision+=1;self:notify(member,message);return false end
  end
  member.lastJoin=now;member.inBattle=true;member.revision+=1
  self.scoreRevision+=1
  self:admit(member)
  self.options.characters:restore(member.player,nil,false)
  if self.options.joinOwned then
   local tank,message=self.options.joinOwned(member,experiment)
   if tank then self:seatReplacement(member,tank,message);return true end
   if message then self:notify(member,message);return true end
  end
 end
 self:notify(member)
 return true
end
function R:rememberEditorSource(tank,source)
 tank.occupantBWSource=source
 local member=self.members[tank.occupant]
 if not member or tank.arenaMatchId or tank.sandbox or (tank.ownedTankId and tank.owner~=tank.occupant) then return end
 -- Keep the accepted source private to the operator and tied to this deployed tank.
 member.editorSources=member.editorSources or setmetatable({},{__mode="k"})
 member.editorSources[tank]=source
end

function R:request(player,action,requestId,id,epoch,draftSource)
 local member=self.members[player.UserId]
 if not member or (action~="Sync" and action~="Enter" and action~="Exit" and action~="Menu" and action~="Join" and action~="Auto" and action~="Manual" and action~="SandboxNext" and action~="SandboxPrevious") or type(requestId)~="number" or requestId~=requestId or requestId%1~=0 or requestId<1 or requestId>1e9 or requestId<=member.lastRequest then return false end
 member.lastRequest=requestId
 if action=="Sync"then
  local now=os.clock();if now-(member.lastSync or -math.huge)<.5 then return false end;member.lastSync=now;self:notify(member);return true
 elseif action=="SandboxNext" or action=="SandboxPrevious" then
  local tank=self:controlled(player,id,epoch)
  if tank and tank.sandbox and tank.owner==player.UserId then
   local target=Battle.sandboxTarget(self.options.tanks,player.UserId,tank,if action=="SandboxNext" then 1 else -1)
   if target and target.tank~=tank then self:possessTestTank(member,target.tank,not target.tank.arenaAutoOnly);return true end
  end
  self:notify(member);return false
 elseif action=="Auto"or action=="Manual"then
  local tank=self:controlled(player,id,epoch)
  if not tank or not self:canSwitchMode(tank) then
   self:notify(member,"Tank control changed. Try again in the current seat.")
   return false
  end
  if tank.arenaMatchId and self.options.testControl and not self.options.testControl(tank,action) then
   member.revision+=1;self:notify(member,"That control mode is disabled by the Arena rules.");return false
  end
  if action=="Auto" and self.options.autoBlocked and self.options.autoBlocked(tank) then
   member.revision+=1;self:notify(member,"Drive clear of the configuration zone or course before switching to Auto.");return false
  end
  if action=="Auto" and draftSource~=nil then
   if type(draftSource)~="string" or #draftSource>BWConfig.MaxSourceBytes
    or not self.options.allowEditorSource or not self.options.allowEditorSource(tank) then
    self:notify(member,"Editor programs are unavailable for this tank.")
    return false
   end
  else
   draftSource=nil
  end
  local source=draftSource or tank.occupantBWSource or tank.ownedSource
  local useDrill=action=="Auto" and tank.ownedTankId~=nil and not source
  if useDrill then
   if Hardware.effective(tank.hardware,"drivetrain",Components.get(tank.state))<=0 then
    member.revision+=1;self:notify(member,"Allocate bus power to the drivetrain to run the basic driving drill.");return false
   end
   source=drivingDrill
  end
  if action=="Auto" and not tank.personality and not source then
   member.revision+=1;self:notify(member,"Run a Bunny program from the editor before switching to Auto.");return false
  end
  local now=os.clock();if now-member.lastAction<Config.ActionInterval then member.revision+=1;self:notify(member,"Please wait before switching control mode.");return false end
  member.lastAction=now
  tank.parkedProgram=nil
  clearControl(tank,"Control mode changed.")
  tank.slot.epoch+=1;tank.state.controlEpoch=tank.slot.epoch
  tank.state.controlMode="Manual";tank.autoRestartAt=nil
  local message
  if action=="Auto" then
   if source then
    tank.state.bwProgramKind="Player"
    tank.state.bwProgramName=if useDrill then "Basic Driving Drill" elseif draftSource or tank.occupantBWSource then "Editor program" else "Saved program"
    if BW.start(tank,source) then
     if draftSource then self:rememberEditorSource(tank,draftSource) end
     tank.state.controlMode="Auto"
     if useDrill then message="Auto is running the Basic Driving Drill." end
    else
     message=tank.state.bwMessage
    end
   else
    self.options.autonomy.hardware(tank);self:startAutonomy(tank)
   end
  end
  member.revision+=1;self.options.select(player,tank,member);self:notify(member,message);return true
 elseif action=="Menu"then return self:menu(member)
 elseif action=="Join"then return self:join(member,id,epoch)
 elseif action=="Enter"then
  local entered,notified=self:enter(player,id,epoch)
  if not entered and not notified then self:notify(member) end
  return entered
 elseif self:controlled(player,id,epoch)then
  if member.tank.arenaMatchId then
   member.revision+=1;self:notify(member,"Use Return to World Editor to leave this Arena test.");return false
  end
  if self.options.safeExit and not self.options.safeExit(member.tank)then
   member.revision+=1;self:notify(member,"Cannot exit here: move onto safe ground away from the cliff edge.");return false
  end
  return self:release(member,"Exited tank.",false,false,true)
 end
 -- An input sent just before death can reach us after the replacement lease.
 self:notify(member)
 return false
end
function R:scoreActor(tank)
 if tank.sandbox then return nil end
 if tank.occupant and (tank.state.controlMode=="Manual" or tank.ownedTankId) then return self.scores[tank.occupant] end
 return tank.slot and self.tankScores[tank.slot.index]
end
function R:cancelRespawn(member)
 local tank=member.respawnTank
 if not tank then return end
 member.respawnTank=nil;member.respawnRetryAt=nil;tank.course=nil;tank.respawnProgram=nil;tank.retireAt=self.options.clock()
end
function R:tryRespawn(member)
 local tank=member.respawnTank
 if not tank or not member.inBattle or not self.options.characters:alive(member.player) then return end
 local now=self.options.clock()
 if now<(member.respawnRetryAt or 0) then return end
 if not self.options.respawn(tank,member.player) then
  member.respawnRetryAt=now+1
  return
 end
 member.respawnTank=nil;member.respawnRetryAt=nil
 self:seatReplacement(member,tank,if tank.course then "Course restarted. You’re back at the start." else "Respawned in your tank.")
end
function R:seatReplacement(member,tank,message,mode)
 self.options.characters:seat(member.player,tank.state.position)
 if tank.prompt then tank.prompt.Enabled=false end
 member.tank=tank;tank.occupant=member.player.UserId
 local slot=tank.slot
 slot.epoch+=1;slot.generation=tank.state.generation
 tank.state.public=true;tank.state.controlEpoch=slot.epoch;tank.state.occupantUserId=tank.occupant
 tank.state.controlMode=mode or (if tank.arenaAutoOnly then "Auto" else "Manual")
 if tank.ownedTankId then tank.bwSource=tank.ownedSource end
 tank.state.personalityName=tank.personality and tank.personality.name
 tank.state.personalityId=tank.personality and tank.personality.id
 tank.state.personalityHash=tank.personality and tank.personality.hash
 tank.hitbox:SetAttribute("OccupantUserId",tank.occupant)
 local program=tank.respawnProgram
 tank.respawnProgram=nil
 self:resumeProgram(tank,program)
 member.revision+=1;self.options.select(member.player,tank,member,true);self:notify(member,message)
end
local function clearPossessionInput(tank)
 tank.command=Command.neutral()
 tank.tickCommand=Command.neutral()
 tank.lastInput=0
 tank.requireFireRelease=true
end

function R:possessTestTank(member,tank,manual)
 assert(member.inBattle and (tank.arenaTestPossessable or (tank.sandbox and tank.owner==member.player.UserId)) and (not tank.occupant or tank.occupant==member.player.UserId),"Test tank unavailable")
 local previous=member.tank
 if previous==tank then return end
 if previous then
  clearPossessionInput(previous)
  previous.occupant=nil
  previous.state.occupantUserId=nil
  previous.slot.epoch+=1
  previous.state.controlEpoch=previous.slot.epoch
  previous.hitbox:SetAttribute("OccupantUserId",nil)
  previous.arenaManualOverride=nil
  previous.state.controlMode=if previous.arenaTestBunny and BW.running(previous) then "Auto" else "Manual"
  previous.requireFireRelease=not (previous.arenaTestBunny and BW.running(previous))
  BW.sync(previous)
 end
 clearPossessionInput(tank)
 tank.arenaManualOverride=if tank.arenaTestPossessable and manual then true else nil
 -- Keep the interpreter in place. The fixed step suspends it during the lease.
 if manual then tank.state.bwRunning=false else tank.requireFireRelease=false end
 self:seatReplacement(member,tank,nil,if manual then "Manual" else "Auto")
end

function R:destroyed(tank,killer,characterAlreadyDied,cause)
 if tank.state.publicRetired then return end
 if tank.arenaMatchId then
  if tank.state.health>0 then Battle.environmentDamage(self.battle,tank) end
  tank.state.publicRetired=true
  tank.hitbox.CanQuery=false
  if self.options.testTankDestroyed then self.options.testTankDestroyed(tank,killer,cause or (if characterAlreadyDied then "Self" else "Environment")) end
  local member=tank.occupant and self.members[tank.occupant]
  if tank.arenaTestPossessable then
   tank.arenaDeathUntil=(self.options.testClock or self.options.clock)()+Config.TestDeathSequence
   tank.state.editorDeathSequence=Config.TestDeathSequence
   clearPossessionInput(tank)
  elseif member then self:release(member,"Arena test tank destroyed.",false)
  else clearControl(tank,"Arena test tank destroyed.") end
  return
 end
 local victim=self:scoreActor(tank)
 if killer==victim then killer=nil end
 if victim then victim.deaths+=1 end
 if killer then killer.kills+=1 end
 if victim or killer then self.scoreRevision+=1 end
 if self.options.respawn and not tank.specificStart then
  local state=tank.state
  if state.controlMode=="Auto" and (tank.bwSource or tank.autonomyActive) then
   tank.respawnProgram={source=tank.bwSource,kind=state.bwProgramKind,name=state.bwProgramName,personality=tank.autonomyActive}
  else tank.respawnProgram=tank.parkedProgram end
 end
 tank.parkedProgram=nil
 tank.state.publicRetired=true;clearControl(tank,"Tank destroyed.")
 tank.hitbox.CFrame=Simulation.hitboxFrame(tank.state)
 tank.hitbox.CanQuery=false
 Motion.setVelocity(tank.state,Vector3.zero)
 tank.state.angularVelocity=Vector3.zero;Motion.sync(tank.state)
 tank.prompt.Enabled=false;tank.retireAt=self.options.clock()+self.options.delay
 local member=tank.occupant and self.members[tank.occupant]
 if not tank.ownedTankId then
  restoreTrainingPaint(tank)
  -- A destroyed deployment ends all operators’ temporary paint for it.
  for _,operator in self.members do
   local saved=operator.trainingLoadouts and operator.trainingLoadouts[tank]
   if saved then saved.paint=nil end
  end
 end
 if member then
  if not self.options.respawn then
   self:release(member,"Tank destroyed. Find another public tank.",true)
  else
   tank.state.health=0;tank.retireAt=nil
   member.tank=nil;member.respawnTank=tank;tank.occupant=nil
   tank.state.occupantUserId=nil;tank.hitbox:SetAttribute("OccupantUserId",nil)
   member.revision+=1;self.options.select(member.player,nil,member)
   if not characterAlreadyDied then self.options.characters:restore(member.player,tank.state.position,true) end
   self:notify(member,"Respawning in your tank…")
  end
 end
end
function R:step(autonomyPaused)
 local now=self.options.clock()
 if self.options.hazard then
  for _,member in self.members do
   if member.inBattle and not member.tank and not member.respawnTank and self.options.characters:alive(member.player)then
    local root,humanoid=self.options.characters:root(member.player)
    if self.options.hazard(root.Position)then humanoid.Health=0 end
   end
  end
 end
 for _,member in self.members do if member.respawnTank then self:tryRespawn(member)end end
 for _,tank in pairs(self.options.tanks) do
  if (tank.ownedTankId or not self.options.autonomy) and tank.state.controlMode=="Auto" and not BW.running(tank) then
   tank.state.controlMode="Manual"
  end
  if tank.parkedProgram and tank.state.health>0 and not tank.state.publicRetired and not autonomyPaused
   and (not self.options.autoBlocked or not self.options.autoBlocked(tank)) then
   local program=tank.parkedProgram
   tank.parkedProgram=nil
   self:resumeProgram(tank,program)
  end
  if tank.ownedTankId and tank.retireAt and now>=tank.retireAt then
   local owner=self.members[tank.owner]
   if owner and owner.inBattle and self.options.respawn(tank,owner.player) then
    tank.retireAt=nil
    tank.state.public=true
    tank.slot.epoch+=1;tank.slot.generation=tank.state.generation
    tank.state.controlEpoch=tank.slot.epoch
    local program=tank.respawnProgram
    tank.respawnProgram=nil
    tank.state.controlMode="Manual"
    self:resumeProgram(tank,program)
    self:attachPrompt(tank)
   elseif not owner or not owner.inBattle then
    self.options.onVacated(tank)
   end
  end
 end
 for _,slot in self.slots do
  local tank=slot.tank
  if tank and not tank.parkedProgram and tank.state.controlMode=="Parked" and tank.state.health>0
   and not autonomyPaused and not self.options.autoBlocked(tank) then
   if tank.personality then self:startAutonomy(tank) else tank.state.controlMode=nil end
  end
  if tank and tank.state.health>0 and self.options.hazard and self.options.hazard(tank.state.position)then
   Battle.environmentDamage(self.battle,tank)
  end
  if tank and self.options.autonomy and (not autonomyPaused or not tank.autonomyActive) then
   self.options.autonomy.step(tank,if self.options.autonomyClock then self.options.autonomyClock() else now)
  end
  if tank and tank.state.health<=0 then self:destroyed(tank)end
  if tank and tank.retireAt and now>=tank.retireAt then
   tank.promptConnection:Disconnect();self.options.remove(slot.id,tank);slot.tank=nil;self:spawn(slot)
  elseif not tank and slot.retryAt and now>=slot.retryAt then self:spawn(slot)end
 end
end
function R:remove(player)
 local member=self.members[player.UserId];if not member then return end
 self.scoreRevision+=1
 self:cancelRespawn(member)
 if member.tank then self:release(member,"Occupant disconnected.",false,true)end
 if member.characterConnection then member.characterConnection:Disconnect()end
 if member.deathConnection then member.deathConnection:Disconnect()end
 if member.inBattle then self:participantLeft() end
 self.options.characters:forget(player);self.members[player.UserId]=nil;self.options.depart(player)
end
return R
