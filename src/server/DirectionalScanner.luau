-- One bounded server observation per BW instruction or scheduled driver sweep step.
local Shared=game.ReplicatedStorage.Shared
local Config=require(Shared.ScannerConfig)
local Components=require(Shared.VehicleComponents)
local Geometry=require(Shared.ScannerGeometry)
local Value=require(Shared.BWValue)
local Terrain=require(script.Parent.ScannerTerrain)
local Timing=require(Shared.ScannerTiming)
local Hardware=require(Shared.BWChassis)
local Scanner={}
-- Only queryable, server-allowlisted geometry reaches classification. Metadata
-- distinguishes scenery from structural walls without exposing occluded objects.
local function objectInfo(part)
 local id=part:GetAttribute("WorldObjectId") or part:GetAttribute("ScannerObjectId")
 if id~=nil or part:GetAttribute("ScannerType")=="object" then
  local p=part.CFrame.Position
  local identity=id or (part:GetFullName()..string.format("/%.17g/%.17g/%.17g",p.X,p.Y,p.Z))
  return "object",identity,part:GetAttribute("ScannerObjectName") or part.Name
 end
 return "wall",nil,nil
end
Scanner.__index=Scanner
-- Stable record IDs distinguish multiple tanks of the same type and owner.
function Scanner.identity(record)
	local owner=record.playerName or "AI"
	local name=record.tankName or record.state.tankType or "Tank"
	return owner.."."..name.."#"..tostring(record.id)
end
function Scanner.new(world,scene,affiliation,assetHealth,groundReading)
	return setmetatable({world=world,scene=scene,affiliation=affiliation,assetHealth=assetHealth,groundReading=groundReading,tokens=Config.ServerBurst,lastTime=0,completed=0},Scanner)
end
function Scanner:execute(source,angle,time,hardware,observationTime)
 -- Range is explicit hardware data, independent of operating/acquisition performance.
 hardware=if type(hardware)=="table" then hardware else {}
 if type(angle)~="number" or angle~=angle or math.abs(angle)==math.huge then return nil,"invalidArgument" end
 local mounting=(Geometry.sensorIndex(angle)-1)*45
 local sensorHardware=Hardware.scannerAt(source.hardware,Components.get(source.state),mounting)
 if not sensorHardware then return nil,"deviceUnavailable" end
 local cone=hardware.coneWidth or sensorHardware.ConeWidth
 local cooldown=sensorHardware.Cooldown
 local originHeight=hardware.originHeight or sensorHardware.OriginHeight
 local ratedRange=hardware.range or sensorHardware.Range
 local percent=hardware.distancePercent or sensorHardware.DistancePercent
 if type(ratedRange)~="number" or ratedRange~=ratedRange or ratedRange<=0 or ratedRange>Config.MaxHardwareRange
  or type(percent)~="number" or percent~=percent or percent<0 or percent>100 then return nil,"invalidArgument" end
 if type(cone)~="number" or cone~=cone or cone<=0 or cone>180 or type(cooldown)~="number" or cooldown~=cooldown or cooldown<=0 or cooldown>5 or type(originHeight)~="number" or originHeight~=originHeight or math.abs(originHeight)>50 then return nil,"invalidArgument" end
 local range=ratedRange*percent/100
	if type(angle)~="number" or angle~=angle or math.abs(angle)==math.huge then return nil,"invalidArgument" end
	if source.state.health<=0 then return nil,"tankDestroyed" end
	angle=Geometry.normalize(angle)
	local sensor=Geometry.sensorIndex(angle)
	local times=source.sensorScanTimes or {}; source.sensorScanTimes=times
	if Timing.cooldownRemaining(sensorHardware,times[sensor],time)>1e-8 then return nil,"sensorCooldown" end
 times[sensor]=time
	self.tokens=math.min(Config.ServerBurst,self.tokens+math.max(0,time-self.lastTime)*Config.ServerRate); self.lastTime=time
	if self.tokens<1 then return nil,"scannerBudgetExceeded" end
	self.tokens-=1
	local state=source.state
 local yaw=state.yaw -- one authoritative orientation for this entire observation
	local origin=state.position+Vector3.new(0,originHeight,0)
	local parts,records,terrainParts=self.scene()
 local allowed,detectable={},{}
 for _,p in parts do
  if p~=source.hitbox and p.CanQuery~=false then
   allowed[p]=true
   table.insert(detectable,p)
  end
 end
 -- Ground participates in visibility and footprint sampling only. Counting
 -- terrain tiles in the object overlap could reject every scan in the same
 -- location even with idle hardware and a full server token bucket.
 local overlap=OverlapParams.new(); overlap.FilterType=Enum.RaycastFilterType.Include
 overlap.FilterDescendantsInstances=detectable; overlap.RespectCanCollide=false; overlap.MaxParts=Config.MaxSpatialParts+1
	local candidates=self.world:GetPartBoundsInRadius(origin,range,overlap)
	if #candidates>Config.MaxSpatialParts then return nil,"scannerBudgetExceeded" end
	local ordered={}
	for _,p in candidates do
		if allowed[p] then
			local probes=Geometry.probes(p,origin,yaw,angle,range,cone)
			if #probes>0 then table.insert(ordered,{part=p,probes=probes,lower=probes[1].distance,key=(records[p] and records[p].id or p:GetFullName())..string.format("/%.17g/%.17g/%.17g",p.CFrame.Position.X,p.CFrame.Position.Y,p.CFrame.Position.Z)}) end
		end
	end
	table.sort(ordered,function(a,b)
		if math.abs(a.lower-b.lower)>1e-9 then return a.lower<b.lower end
		return a.key<b.key
	end)
 local physical=table.clone(detectable)
 local present={}
 for _,p in terrainParts or {} do
  if p~=source.hitbox and p.CanQuery~=false and not allowed[p] and not present[p] then
   table.insert(physical,p)
   present[p]=true
  end
 end
	local ray=RaycastParams.new(); ray.FilterType=Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances=physical; ray.RespectCanCollide=false; ray.IgnoreWater=true
	local visible,casts={},0
 local keys={}; for _,candidate in ordered do keys[candidate.part]=candidate.key end
 local function keyFor(part)
  local record=records[part]
  if record and record.state.health>0 then return "tank/"..tostring(record.id) end
  local kind,id=objectInfo(part)
  return kind.."/"..(id or keys[part] or part:GetFullName())
 end
 for i,candidate in ordered do
  if i>Config.MaxCandidates then return nil,"scannerBudgetExceeded" end
  for _,probe in candidate.probes do
   local found=visible[keyFor(candidate.part)]
   -- Only this object's lower bound may prune its own probes; a nearer object
   -- must never suppress another visible object elsewhere inside the cone.
   if found and found.distance<=candidate.lower+Config.SurfaceTolerance then break end
   if casts>=Config.MaxRaycasts then return nil,"scannerBudgetExceeded" end
   casts+=1
   local direction=(probe.point-origin).Unit
   local hit=self.world:Raycast(origin,direction*range,ray)
   if hit and allowed[hit.Instance] then
    local delta=hit.Position-origin; local distance=delta.Magnitude
    if distance>=Config.MinRange and distance<=range+1e-8 and Geometry.inCone(yaw,angle,delta,cone) then
     local key=keyFor(hit.Instance); local old=visible[key]
     if not old or distance<old.distance then visible[key]={hit=hit,distance=distance,key=key} end
    end
   end
  end
 end
 local found={}; for _,entry in visible do table.insert(found,entry) end
 table.sort(found,function(a,b) if a.distance~=b.distance then return a.distance<b.distance end; return a.key<b.key end)
 if #found>Config.MaxCandidates then return nil,"scannerBudgetExceeded" end
 local detections={}
 for _,entry in found do
  local hit=entry.hit; local record=records[hit.Instance]; local tank=record and record.state.health>0
  local affiliation
  if tank then
   affiliation=if self.affiliation then self.affiliation(source,record) else nil
   affiliation=affiliation or (if source.teamId~=nil and source.teamId==record.teamId then "teammate" else "enemy")
  end
  local kind,objectId,objectName=objectInfo(hit.Instance)
  local health,maximum
  if not tank and objectId and self.assetHealth then health,maximum=self.assetHealth(source,hit.Instance,time) end
  table.insert(detections,Value.dictionary({type=if tank then "tank" else kind,distance=entry.distance,
   asset_health=health or Value.Null,asset_max_health=maximum or Value.Null,
   object_id=if not tank and objectId then objectId else Value.Null,name=if not tank and objectName then objectName else Value.Null,
   relative_direction=Geometry.bearing(yaw,hit.Position-origin),world_direction=Geometry.worldBearing(hit.Position-origin),player=if tank then Scanner.identity(record) else Value.Null,relation=affiliation or Value.Null,
   point=Value.dictionary({x=hit.Position.X,y=hit.Position.Y,z=hit.Position.Z},true)},true))
 end
 local nearest=detections[1] or {}
 local groundParts
 if terrainParts then groundParts={};for _,p in terrainParts do if p~=source.hitbox then table.insert(groundParts,p)end end end
 local groundReading=if self.groundReading and sensorHardware.GroundObservations and range>0 and groundParts then self.groundReading(source) else nil
 local terrain,terrainCasts=Terrain.observe(self.world,groundParts,records,state,angle,range,cone,origin,sensorHardware,Config.MaxRaycasts-casts,groundReading)
 -- Nearest fields remain as conveniences for existing programs; detections is
 -- the authoritative complete visible-object list, zero-indexed in BW.
 local timestamp=observationTime or time
 local result=Value.result(nil,{terrain=terrain,origin=Value.dictionary({x=origin.X,y=origin.Y,z=origin.Z},true),heading=Geometry.normalize(-math.deg(yaw)),sensor=angle,timestamp=timestamp,range=range,cone_degrees=cone,count=#detections,detections=Value.array(detections),
  type=nearest.type or Value.Null,distance=nearest.distance or Value.Null,relative_direction=nearest.relative_direction or Value.Null,world_direction=nearest.world_direction or Value.Null,
  player=nearest.player or Value.Null,relation=nearest.relation or Value.Null,point=nearest.point or Value.Null,
  object_id=nearest.object_id or Value.Null,name=nearest.name or Value.Null})
	self.completed+=1; self.lastRaycasts=casts+terrainCasts
	return Value.observation(result,timestamp,origin,yaw)
end
return Scanner
