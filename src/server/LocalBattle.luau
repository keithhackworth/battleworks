-- Lifecycle/ownership for solo testing and shared multiplayer. Movement and weapons
-- remain in the same authoritative simulation used by manual and BW controls.
local Shared=game.ReplicatedStorage.Shared
local Simulation=require(Shared.TankSimulation)
local Effects=require(Shared.DamageEffects)
local Components=require(Shared.VehicleComponents)
local WorldSettings=require(Shared.WorldSettings)
local Weapon=require(Shared.RattlerWeapon)
local Hardware=require(Shared.BWChassis)
local Geometry=require(Shared.ScannerGeometry)
local Value=require(Shared.BWValue)
local BW=require(script.Parent.BWController)
local Battle={}
function Battle.id(owner,kind)
	return if kind=="Boomer" then tostring(owner) else tostring(owner)..":Rattler"
end
function Battle.new(owner,index)
	return {owner=owner,index=index,selected=Battle.id(owner,"Boomer"),tanks={},winner=nil}
end
function Battle.pose(size,index,kind)
	local x=math.min(22,(size.X-10)/2)
	local z=math.clamp(size.Y*0.15-(index-1)*22,-size.Y/2+5,size.Y/2-5)
	return Vector3.new(if kind=="Boomer" then -x else x,0,z),if kind=="Boomer" then -math.pi/2 else math.pi/2
end
function Battle.resetTank(tank,size,index,reason,spawnPosition,spawnYaw)
 if not spawnPosition and tank.findSpawn then
  spawnPosition,spawnYaw=tank.findSpawn(tank)
  if not spawnPosition then return false end
 end
	BW.stop(tank,reason)
 tank.bw=nil -- discard previous lifecycle command history and observation snapshots
	local generation=(tank.state and tank.state.generation or -1)+1
	local position,yaw=Battle.pose(size,index,tank.kind)
 if tank.worldSettings and not spawnPosition then
  local profile=if tank.assembly then Components.resolve(tank.assembly) else Components.get(tank.kind)
  position,yaw=WorldSettings.spawn(tank.worldSettings,tank.kind,index,if tank.worldObjects then tank.worldObjects:obstacles() else {},profile.Chassis)
 end
	if spawnPosition then position,yaw=spawnPosition,spawnYaw end
 tank.respawnAt=nil
 tank.spawn=position; tank.spawnYaw=yaw
	tank.state=Simulation.new(position,tank.kind,tank.seed,tank.assembly)
 tank.state.bwRunning=false; tank.state.bwStatus="stopped"; tank.state.bwMessage=reason or "Battle reset."
 tank.state.bwIndex=0; tank.state.bwCount=0; tank.state.bwLine=0; tank.state.bwInstruction=""
	tank.effects=Effects.new(tank.state)
	tank.sensorScanTimes=nil; tank.bwRunRequestId=0; tank.manualSensors=nil
	tank.state.yaw=yaw; tank.state.turretYaw=yaw; tank.state.generation=generation
	tank.rattler=Weapon.new(Components.get(tank.state).Weapon); tank.rattler.aimSeed=tank.seed
	tank.boomerAim={aimSeed=tank.seed}
	BW.applyHardware(tank); BW.clearInputs(tank); BW.sync(tank)
	tank.hitbox.CFrame=CFrame.new(position+Vector3.new(0,Components.get(tank.state).Chassis.HitboxHeight,0))*CFrame.Angles(0,yaw,0)
	local size=Components.get(tank.state).Chassis.Hitbox
 tank.hitbox.Size=Vector3.new(size.X,size.Y,size.Z)
	tank.hitbox.CanQuery=true
 return true
end
function Battle.sandboxTarget(tanks,owner,previous,direction)
 local roster={}
 for id,tank in tanks do
  if tank.sandbox and tank.owner==owner and (not tank.specificStart or tank.specificStart.affiliation=="Player") and (tank==previous or (tank.state.health>0
   and not tank.state.publicRetired and not tank.state.waitingForSpawn and not tank.occupant)) then
   table.insert(roster,{id=id,tank=tank})
  end
 end
 table.sort(roster,function(a,b)
  if a.tank.spawnIndex==b.tank.spawnIndex then return a.id<b.id end
  return a.tank.spawnIndex<b.tank.spawnIndex
 end)
 for index,entry in roster do
  if entry.tank==previous and #roster>1 then return roster[(index-1+direction)%#roster+1] end
 end
end

function Battle.select(battle,kind)
 local id=Battle.id(battle.owner,kind)
 if kind=="SandboxNext" or kind=="SandboxPrevious" then
  local target=Battle.sandboxTarget(battle.tanks,battle.owner,battle.tanks[battle.selected],if kind=="SandboxNext" then 1 else -1)
  if not target then return false end
  id=target.id
 elseif kind~="Boomer" and kind~="Rattler" then return false end
 if not battle.tanks[id] or id==battle.selected then return false end
	local old=battle.tanks[battle.selected]
	if old and not BW.running(old) then BW.clearInputs(old) end
	battle.selected=id
	local nextTank=battle.tanks[id]
	if not BW.running(nextTank) then BW.clearInputs(nextTank) end
	return true
end
local function applyDamage(battle,victim,source,damage,weaponType,position,travelDirection)
	if not victim.effects then victim.effects=Effects.new(victim.state) end
	local applied=math.min(victim.state.health,damage)
	victim.state.health=math.max(0,victim.state.health-applied)
	Effects.record(victim.effects,victim.state,weaponType or "Cannon",applied,position)
	if victim.state.health==0 then
		BW.stop(victim,"Tank destroyed."); BW.clearInputs(victim)
		victim.hitbox.CanQuery=false; victim.state.scanVisual=nil; victim.state.scanBW=nil; victim.state.scanManual=nil; victim.state.manualScannerActive=false
		if not battle.multiplayer then battle.winner=if source and source.state.health>0 then source.kind else "Draw" end
	elseif applied>0 and BW.running(victim) and Hardware.retaliatorOperational(victim.hardware) then
		local direction=Value.Null
		if travelDirection and travelDirection.X^2+travelDirection.Z^2>=1e-20 then
			direction=Geometry.bearing(victim.state.yaw,travelDirection * -1)
		end
		BW.emitEvent(victim,"OnDamageTaken",{amount=applied,direction=direction,remaining_hp=victim.state.health})
	end
	return true
end
function Battle.damage(battle,victim,source,damage,weaponType,position,travelDirection)
 if victim.state.configurationZone then return false end
 -- Projectile authority and friendly/solo rules stay at this boundary.
 if not source or source==victim or (source.owner~=victim.owner and not battle.multiplayer) or victim.state.health<=0 or type(damage)~="number" or damage~=damage or damage<=0 or damage==math.huge then return false end
 return applyDamage(battle,victim,source,damage,weaponType or Components.get(source.state).Weapon.WeaponType,position,travelDirection)
end
function Battle.environmentDamage(battle,victim,damage,position)
 -- Server-only environmental death shares damage effects and dead-state cleanup.
 if victim.state.health<=0 or (damage~=nil and (type(damage)~="number" or damage<=0 or damage~=damage)) then return false end
 return applyDamage(battle,victim,nil,damage or victim.state.health,"Cannon",position or victim.state.position)
end
function Battle.courseProjectileDamage(battle,victim,damage,position,direction)
 if victim.state.configurationZone or victim.state.health<=0 then return false end
 return applyDamage(battle,victim,nil,damage,"Cannon",position,direction)
end
return Battle
