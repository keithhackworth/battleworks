local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local studio=RunService:IsStudio()
local profileBegin=debug.profilebegin or function()end
local profileEnd=debug.profileend or function()end
local startupAt=os.clock()
local function startup(stage) if studio then print(string.format("[BattleWorks startup/server] +%.3fs %s",os.clock()-startupAt,stage)) end end
startup("server started")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.TankConfig)
local ArenaLayout = require(Shared.ArenaLayout)
local Environment = require(Shared.Environment)
local Playground=require(Shared.PlaygroundTerrain)
local WorldSettings = require(Shared.WorldSettings)
local Heightfield = require(Shared.WorldHeightfield)
local EnvironmentBuilder = require(script.EnvironmentBuilder)
local mapSize = Vector2.new(Config.ArenaLimit*2, Config.ArenaLimit*2)
local weather=workspace:GetAttribute("ArenaWeather") or "Normal"
local environment
local singleModelWorld=false
local worldObjects
local worldSettings
local editablePlayground=false
local Command = require(Shared.InputCommand)
local BWController = require(script.BWController)
local ScannerConfig=require(Shared.ScannerConfig)
local ScannerGeometry=require(Shared.ScannerGeometry)
local ScannerTiming=require(Shared.ScannerTiming)
local ScannerValues=require(Shared.BWValue)
local DirectionalScanner=require(script.DirectionalScanner)
local ManualScanner=require(script.ManualScanner)
local DamageEffects = require(Shared.DamageEffects)
local Simulation = require(Shared.TankSimulation)
local MovementTelemetry = require(Shared.MovementTelemetry)
local MovementDiagnostics=require(Shared.MovementDiagnostics)
local Components = require(Shared.VehicleComponents)
local TurretRecoil = require(Shared.TurretRecoil)
local RattlerRecoil = require(Shared.RattlerRecoil)
local RattlerWeapon = require(Shared.RattlerWeapon)
local Battle = require(script.LocalBattle)
local WeaponWindup = require(Shared.WeaponWindup)
local PracticeTargets = require(script.PracticeTargets)
local VehicleContacts=require(Shared.VehicleContacts)
local Projectiles = require(script.ProjectileSimulation)
local Paint = require(Shared.TankPaint)
local Debris = game:GetService("Debris")
local storage=game:GetService("ServerStorage")
local studioConfiguration=if storage then storage:FindFirstChild("BattleWorksStudio") else nil
local RoyaleConfig=require(Shared.BattleRoyaleConfig)
local gameMode=RoyaleConfig.mode(studioConfiguration,workspace:GetAttribute("BattleWorksGameMode"))
local labOwner
local playgroundLaunch
local sandboxArrival
if not studio and game.PrivateServerId and game.PrivateServerId~="" and game.PrivateServerOwnerId==0 then
 local arriving=Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
 local join=arriving:GetJoinData()
 local data=join.TeleportData
 if join.SourcePlaceId==game.PlaceId
  and type(data)=="table" and data.mode=="InnovationLab" and data.owner==arriving.UserId then
  gameMode="InnovationLab";labOwner=arriving.UserId
 elseif join.SourcePlaceId==game.PlaceId and type(data)=="table" and data.battleWorksWorld==true
  and data.owner==arriving.UserId and type(data.id)=="string" and type(data.revision)=="number" then
  sandboxArrival=data.sandbox==true
  if data.playground==true then
   gameMode="BattleRoyale"
   if not sandboxArrival then playgroundLaunch=data end
  else gameMode="Classic" end
 end
end
local isLab=gameMode=="InnovationLab"
local Lab=if isLab then require(script.InnovationLab) else nil
local lab=Lab and Lab.new(labOwner)
local isRoyale=gameMode=="BattleRoyale" or isLab
local diagnostics
if isRoyale and not isLab and studio then
 local setting=studioConfiguration and studioConfiguration:FindFirstChild("PlaygroundProfileWindowSeconds")
 local window=if setting and setting:IsA("IntValue") then math.clamp(setting.Value,1,30) else 5
 diagnostics=require(script.PlaygroundDiagnostics).new(window,os.clock())
end
print(string.format("[BattleWorks build] revision=%s mode=%s workspaceOverride=%s",RoyaleConfig.Revision,gameMode,tostring(workspace:GetAttribute("BattleWorksGameMode"))))
local royale
Players.CharacterAutoLoads = false -- enable native spawns after arena/pool initialization
local network = Instance.new("Folder")
network.Name = "TankNetwork"
local function remote(name)
	local event = Instance.new("RemoteEvent")
	event.Name = name; event.Parent = network
	return event
end
local input, snapshot, shot = remote("Input"), remote("Snapshot"), remote("Shot")
local prepareShot = remote("PrepareShot")
local selectTank = remote("SelectTank")
local bwRun,bwStop = remote("BWRun"),remote("BWStop")
local resetBattle = remote("ResetBattle")
local battleSession = remote("BattleSession")
local royaleControl=remote("RoyaleControl")
local royaleSprint=if isRoyale then remote("RoyaleSprint") else nil
local labTravel=if isRoyale then remote("InnovationLabTravel") else nil
local courseAction=if isRoyale and not isLab then remote("ProvingGroundsAction") else nil
network:SetAttribute("GameMode",gameMode)
network:SetAttribute("WorldSandboxArrival",sandboxArrival==true)
network:SetAttribute("StartInMenu",isRoyale and not playgroundLaunch)
network:SetAttribute("PlaygroundBWEnabled",isLab or not isRoyale or RoyaleConfig.bwEnabled(studioConfiguration))
local bwExecution
if diagnostics and network:GetAttribute("PlaygroundBWEnabled") then
 bwExecution=remote("PlaygroundBWExecution")
 bwExecution:SetAttribute("Enabled",true)
end
network:SetAttribute("BuildRevision",RoyaleConfig.Revision)
local sessions = {}
local tankProfiles=if isRoyale and not isLab then require(script.PlayerTankPersistence).roblox(studio) else nil
local Progression=require(script.PlayerProgression)
local RewardPolicy=require(script.RewardPolicy)
local settlement=if tankProfiles then require(script.MatchSettlement).roblox(tankProfiles,studio) else nil

local function canClaimTank(session,tank)
 local profile=session.appearance
 local chassis=tank.assembly and tank.assembly.Chassis
 return (chassis==nil or chassis=="chassis.standard" or chassis=="chassis.bunny") and tank.public and not tank.sandbox and not tank.ownedTankId and profile~=nil and not profile.stale and not profile.record.starterAssignment
end
local function publishAssignedTank(player,profile)
 local assignment=profile.record.starterAssignment
 local tank=assignment and profile.record.tanks and profile.record.tanks[assignment.tankId]
 player:SetAttribute("BattleWorksAssignedTank",tank and tank.name)
 local progress=profile.record.progression
 if progress then
  player:SetAttribute("BattleWorksRank",progress.rank)
  player:SetAttribute("BattleWorksHighestClass",progress.highestClass)
  player:SetAttribute("BattleWorksCredits",progress.credits)
 end
end
local function filterTankName(player,value)
 if type(value)~="string" or #value>128 then return nil end
 local name=value:match("^%s*(.-)%s*$")
 local length=name and utf8.len(name)
 if not length or length<1 or length>32 then return nil end
 local ok,filtered=pcall(function()
  return game:GetService("TextService"):FilterStringAsync(name,player.UserId,Enum.TextFilterContext.PublicChat):GetNonChatStringForBroadcastAsync()
 end)
 if ok and type(filtered)=="string" and filtered~="" and #filtered<=128 then return filtered end
end
local deployOwned
local assignmentConfirmed="ASSIGNMENT CONFIRMED — Recruit, your new tank is available in the Motor Pool."
local function finishStarterAssignment(player,session,profile,lease)
 if sessions[player.UserId]~=session then return end
 publishAssignedTank(player,profile)
 local member=royale and royale.members[player.UserId]
 local tank=lease and lease.tank
 if tank and member and member.tank==tank and tank.occupant==player.UserId and tank.state.controlEpoch==lease.epoch then
  royale:release(member,assignmentConfirmed,false,true)
  local owned,message=deployOwned(member,profile.record.starterAssignment.tankId)
  if owned then royale:seatReplacement(member,owned,assignmentConfirmed)
  else royale:notify(member,assignmentConfirmed..(if message then " "..message else "")) end
 end
end
local function loadAppearance(player,session,retryKind)
 if not tankProfiles or session.appearanceLoading then return end
 local previous=session.appearance
 if previous and (previous.saving or (not previous.stale and
  (not previous.pending or previous.pending.kind==retryKind))) then return end
 session.appearanceLoading=true
 local profile=tankProfiles:load(player.UserId)
 if sessions[player.UserId]~=session then return end
 session.appearanceLoading=false
 if not profile then return end
 local pending=session.appearance and session.appearance.pending
 local confirmed=profile.record.starterAssignment
 session.appearance=profile
 if pending and pending.kind=="starter" and confirmed and confirmed.transactionId==pending.id then
  finishStarterAssignment(player,session,profile,session.assignmentLease)
 else
  publishAssignedTank(player,profile)
 end
 session.assignmentLease=nil
 session.paint=profile.record.appearanceDefaults
end
local playerWorlds
local restoreTrainingGrounds
local bwOutput=remote("BWOutput")
local bwHardware=remote("BWHardware")
local garage=Instance.new("RemoteFunction");garage.Name="GarageConfiguration";garage.Parent=network
local bwRuntimeState=remote("BWRuntimeState")
local Hardware=require(Shared.BWChassis)
network.Parent = ReplicatedStorage
local tanks, targets, battles = {}, {}, {}
local shells = {}
local editorPreview=workspace:FindFirstChild("BattleWorksEditorPreview"); if editorPreview then editorPreview:Destroy() end
local arena = Instance.new("Folder")
arena.Name = "Arena"; arena.Parent = workspace
local editorMetadata=if not isLab and studioConfiguration then studioConfiguration:FindFirstChild("EditorAssetCatalog") else nil
local assetCatalog
if editorMetadata then
 local ok,result=pcall(function()
  return require(script.EditorAssetCatalog).open(storage,editorMetadata,game:GetService("HttpService"))
 end)
 if ok then
  assetCatalog=result;startup("editor catalog metadata ready")
  if studio and workspace:GetAttribute("BattleWorksBenchmarkEagerCatalog")==true then
   startup("eager catalog benchmark started")
   local library,reason=assetCatalog:publishTemplates(ReplicatedStorage)
   if not library then warn("BattleWorks eager catalog benchmark failed: "..tostring(reason)) end
   startup("eager catalog benchmark finished")
  end
 else warn("BattleWorks editor library unavailable: "..tostring(result)) end
end
local function stageWorld(specs,settings,sandboxDocument)
 local candidate=require(script.WorldObjects).new(storage:FindFirstChild("BattleWorksAssets"),storage:FindFirstChild("BattleWorksBuiltinAssets"))
 local staging=Instance.new("Folder")
 local ok,reason=pcall(function()
  local models,err=require(Shared.ModelPlacement).placeMany(storage:FindFirstChild("BattleWorksAssets"),specs,staging,function(model,spec) candidate:add(model,spec) end)
  assert(models,err)
  candidate:stepMotion(0)
  candidate:buildSpatialIndex()
  local bodies=candidate:obstacles()
  if settings.sandboxOwner then
   candidate:sandboxHazards(bodies)
   if sandboxDocument then
    settings.specificTankStarts=require(script.SpecificTankDeployment).compile(sandboxDocument,settings.sandboxGameId,candidate)
   end
   if not settings.specificTankStarts or #settings.specificTankStarts==0 then
    assert(WorldSettings.sandboxSpawn(settings,"Boomer",1,bodies),
     "No safe tank start in this sandbox. Clear a level area on dry ground or place a safe starting marker.")
   end
  else WorldSettings.checkSpawns(settings,bodies) end
 end)
 if not ok then staging:Destroy();error(reason,0) end
 return candidate,staging
end
local function mountScenery(staging)
 local old=arena:FindFirstChild("WorldScenery");if old then old:Destroy() end
 staging:FindFirstChild("WorldScenery").Parent=arena;staging:Destroy()
end
local publishedWorld=if studioConfiguration then studioConfiguration:FindFirstChild("PublishedWorld") else nil
local productionWorld=if not RunService:IsStudio() and publishedWorld and publishedWorld:IsA("StringValue") and publishedWorld.Value~="" then publishedWorld.Value else nil
if not isLab and not playgroundLaunch and (studio or productionWorld) then
 local selection=require(script.StudioWorldSelector).start(RunService,storage,arena,nil,productionWorld,assetCatalog)
 singleModelWorld=selection.active.profile=="single-model"
 worldObjects=selection.objects
 worldSettings=selection.active.settings
 editablePlayground=isRoyale and selection.active.id=="playground"
 if worldSettings then mapSize=Vector2.new(worldSettings.width,worldSettings.depth) end
end
startup("startup world selection finished")
local starterPlayground=isRoyale and not isLab and not singleModelWorld and not worldSettings and assetCatalog
if playgroundLaunch or starterPlayground then
 local ok,reason=pcall(function()
  local http=game:GetService("HttpService")
  local raw
  if playgroundLaunch then
   local context=require(script.WorldTestContext).resolve(RunService,game,studioConfiguration)
   local store=require(script.PlayerWorldStorage).create(http,studioConfiguration,context.studio,context)
   local saved=store:load(playgroundLaunch.owner,playgroundLaunch.id)
   assert(saved.revision==playgroundLaunch.revision,"Saved world changed before launch")
   raw=saved.document
  else
   raw=require(Shared.PlaygroundWorld).new()
  end
  assert(assetCatalog,"Editor asset library unavailable")
  local document,specs,settings=require(script.PlayerWorldDocument).validate(raw,assetCatalog.entries,storage:FindFirstChild("BattleWorksAssets"),assetCatalog)
  WorldSettings.ready(settings)
  settings.labelAuthor=playgroundLaunch and playgroundLaunch.owner
  local candidate,staging=stageWorld(specs,settings)
  mountScenery(staging)
  worldObjects=candidate;worldSettings=settings;singleModelWorld=true;editablePlayground=true
  mapSize=Vector2.new(settings.width,settings.depth)
  arena:SetAttribute("WorldId",document.id);arena:SetAttribute("WorldName",document.name)
 end)
 if not ok then
  warn("BattleWorks could not load the requested Playground world: "..tostring(reason))
  if playgroundLaunch then arena:SetAttribute("PlaygroundLoadFailed",true) end
 end
end
startup("active world assets ready")
-- The imported-asset world uses ground/boundaries and registered model placements.
-- Normal arena creation, including weather and terrain, is unchanged.
if singleModelWorld or isLab then weather="Normal" end
if isLab then mapSize=Lab.Size
elseif isRoyale and not worldSettings and not singleModelWorld then mapSize=Playground.DefaultSize end
local function createEnvironment(size)
 local data=Environment.create(size,weather)
 if singleModelWorld or isLab then data.rocks={}; data.logs={}; data.trees={}; data.zones={} end
 if worldSettings then
  data.zones=table.clone(worldSettings.zones);data.startPositions=worldSettings.spawns
  if worldSettings.terrain then data.terrainSettings=worldSettings end
 end
 if isRoyale and not isLab and (not worldSettings or ((not worldSettings.sandboxOwner or worldSettings.trainingPreview) and editablePlayground and worldSettings.terrain and size.X==Playground.DefaultSize.X and size.Y==Playground.DefaultSize.Y)) then
  Playground.configure(data,size)
  if worldSettings then
   -- Keep the test course, practice ranges and blue zones. The saved
   -- document owns terrain, bridge, structures and trees.
   data.playground.authored=true
   data.playground.staticBoxes={}
   data.trees={}
   data.zones=table.clone(worldSettings.zones)
  end
 end
 if worldSettings and worldSettings.disableConfigurationZones then
  if data.playground then data.playground.configurationZones={} end
 elseif isRoyale and not isLab and worldSettings and worldSettings.configurationZones and #worldSettings.configurationZones>0 then
  data.configurationZones=worldSettings.configurationZones
  if data.playground then data.playground.configurationZones={} end
 end
 data.worldObjects=worldObjects
 return data
end
environment=createEnvironment(mapSize)
local course=if environment.playground and environment.playground.course then require(script.ProvingGrounds).new(environment.playground.course) else nil
arena:SetAttribute("DebugCombat", false)
arena:SetAttribute("Weather",weather)
if environment.wind then
 arena:SetAttribute("WindMaxForce",environment.wind.maxForce)
 arena:SetAttribute("WindDriftSpeed",environment.wind.driftSpeed)
end
local function part(name, size, position, color, deferParent)
	local p = Instance.new("Part")
	p.Name = name; p.Anchored = true; p.Size = size; p.Position = position; p.Color = color
	if not deferParent then p.Parent = arena end
	return p
end
local function buildCourseTargets()
 if not course then return end
 for i,spec in course.layout.rangeTargets do
  local target=part("CourseTarget",Vector3.new(1.5,5.5,if i==1 then 7 else 6),course:targetPosition(i,0),Color3.fromRGB(51,66,75))
  target.CanCollide=false;target:SetAttribute("ScannerType","object")
  target:SetAttribute("RangeDistance",spec.distance)
  local face=Instance.new("SurfaceGui");face.Face=Enum.NormalId.Left;face.Parent=target
  for ring=1,3 do
   local mark=Instance.new("Frame");mark.AnchorPoint=Vector2.new(.5,.5);mark.Position=UDim2.fromScale(.5,.5)
   local diameter=.9-(ring-1)*.28
   mark.Size=UDim2.fromScale(diameter,diameter);mark.BorderSizePixel=0;mark.ZIndex=ring
   mark.BackgroundColor3=if ring==2 then Color3.fromRGB(44,57,66) else Color3.fromRGB(255,174,71)
   mark.Parent=face
   local round=Instance.new("UICorner");round.CornerRadius=UDim.new(.5,0);round.Parent=mark
  end
  course.targets[target]=i
 end
end
buildCourseTargets()
-- Build the ground with the arena rather than relying on an optional place
-- Baseplate or Terrain. Its top is exactly the simulation's ground plane Y=0.
local floor = part("Floor", Vector3.new(240, 1, 240), Vector3.new(0, -0.5, 0), Color3.fromRGB(100, 112, 86))
floor.Material = Enum.Material.Concrete
floor.Transparency = 0
floor.CanCollide = isRoyale -- native characters need ground; scripted tanks remain non-collidable
floor.CanTouch = false
floor.CanQuery = true -- downward combat rays should still hit the ground
floor.Material = Enum.Material.Grass
EnvironmentBuilder.build(arena,environment,floor)
if environment.playground then require(script.PlaygroundBuilder).build(arena,environment.playground,floor)end
require(script.PlaygroundBuilder).authoredMarkers(arena,environment.configurationZones,worldSettings and worldSettings.groundLabels,worldSettings and worldSettings.labelAuthor)
if isLab then
 floor.Size=Vector3.new(mapSize.X+8,1,mapSize.Y+8)
 floor.Material=Enum.Material.Concrete
 floor.Color=Color3.fromRGB(120,127,130)
elseif worldSettings then
 floor.Size=Vector3.new(mapSize.X+10,1,mapSize.Y+10)
 floor.Material=Enum.Material[worldSettings.ground.material]
 floor.Color=Color3.fromRGB(table.unpack(worldSettings.ground.color))
end
if not isLab and not singleModelWorld and not environment.playground then
 local stick=part("CenterStick",Vector3.new(10,1,1),Vector3.new(0,.5,0),Color3.fromRGB(125,79,40))
 stick.Shape=Enum.PartType.Cylinder; stick.Material=Enum.Material.Wood
 stick.CanCollide=false; stick.CanTouch=false; stick.CanQuery=false
end
local walls = {}
for _, data in ipairs({ {Vector3.new(0, 3, -118), Vector3.new(240, 6, 4)}, {Vector3.new(0, 3, 118), Vector3.new(240, 6, 4)}, {Vector3.new(-118, 3, 0), Vector3.new(4, 6, 240)}, {Vector3.new(118, 3, 0), Vector3.new(4, 6, 240)} }) do
	table.insert(walls, part("Boundary", data[2], data[1], Color3.fromRGB(57, 66, 73)))
end
if isLab then
 for i,wall in walls do
  local axis=if i<=2 then mapSize.Y else mapSize.X
  local edge=(axis/2+2)*(if i%2==1 then -1 else 1)
  wall.Size=if i<=2 then Vector3.new(mapSize.X+8,16,4) else Vector3.new(4,16,mapSize.Y)
  wall.Position=if i<=2 then Vector3.new(0,8,edge) else Vector3.new(edge,8,0)
 end
elseif worldSettings or environment.playground then
 walls[1].Size=Vector3.new(mapSize.X+10,6,4); walls[1].Position=Vector3.new(0,3,-mapSize.Y/2-3)
 walls[2].Size=walls[1].Size; walls[2].Position=Vector3.new(0,3,mapSize.Y/2+3)
 walls[3].Size=Vector3.new(4,6,mapSize.Y+10); walls[3].Position=Vector3.new(-mapSize.X/2-3,3,0)
 walls[4].Size=walls[3].Size; walls[4].Position=Vector3.new(mapSize.X/2+3,3,0)
end
local scannerScene=require(script.ScannerScene).new(arena,workspace,floor,tanks,targets)
local function buildTargets(size)
 if isLab or (singleModelWorld and not environment.playground) then return end
	local locations=environment.playground and environment.playground.targets
 local count = if locations then #locations else math.clamp(math.floor((size.X-10)/9),1,5)
	for i = 1, count do
		local p = part("Target", Vector3.new(7, 7, 5), Vector3.new((i-(count+1)/2)*math.min(18,(size.X-10)/count), 3.5, -size.Y*65/230), Color3.fromRGB(210, 102, 60),true)
		scannerScene:markDynamic(p);p.Parent=arena
		if locations then local location=locations[i];p.Position=Vector3.new(location.x,location.y,location.z);p:SetAttribute("PracticeTargetId",location.id)
  elseif environment.playground then p.Position=Vector3.new(38+(i-1)*16,3.5,-90)end
		local target = PracticeTargets.new(p)
        target.collisionId="target:"..i
		targets[p] = target
		local gui = Instance.new("BillboardGui")
		gui.Name = "TargetHealth"; gui.Size = UDim2.fromOffset(100, 26)
		gui.StudsOffset = Vector3.new(0, 5, 0); gui.AlwaysOnTop = false
		gui.MaxDistance = 250; gui.Adornee = p; gui.Parent = p
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1); label.BackgroundTransparency = 0.3
		label.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
		label.TextColor3 = Color3.fromRGB(255, 255, 255)
		label.TextSize = 18; label.Font = Enum.Font.GothamBold; label.Parent = gui
		target.label = label
		PracticeTargets.sync(p, target, 0)
	end
end
buildTargets(mapSize)
local simulationTime=0
local function bwClock(tank)
 return if diagnostics and tank.state.controlMode=="Auto" then diagnostics.clock else simulationTime
end
local scanner=DirectionalScanner.new(workspace,function()return scannerScene:read()end,function(source,target)
 local sessions=playerWorlds and playerWorlds.arenaTests
 if source.specificStart and target.specificStart then
  if target.teamId=="neutral" or source.teamId=="neutral" then return "neutral" end
  return if source.teamId==target.teamId then "teammate" else "enemy"
 end
 if sessions then return sessions:affiliation(source,target) end
end,function(source,part,now)
 local sessions=playerWorlds and playerWorlds.arenaTests
 local record=worldObjects and worldObjects.byPart[part]
 if sessions and record and source.arenaMatchId and worldObjects.matchId==source.arenaMatchId then
  return sessions:scanAsset(source,record,now)
 end
end,function(source)
 if not environment then return nil end
 local current=environment
 local vehicle=Components.get(source.state)
 if current.worldObjects then
  current=table.clone(current)
  local chassis=vehicle.Chassis
  local distances=ScannerConfig.TerrainDistances
  local extent=distances[#distances]+chassis.ContactLength+chassis.ContactWidth+2
  current.worldObjects=current.worldObjects:groundRegion(source.state.position,extent)
 end
 local performance=Hardware.effective(source.hardware or Hardware.forTank(source.state),"drivetrain",vehicle)
 return function(position,yaw)
  return Simulation.observeGround(source.state,position,yaw,current,performance)
 end
end)
local function executeScan(tank,angle,hardware,observationTime)
 local started=if diagnostics then os.clock() else 0
 profileBegin("BattleWorks.Scan")
 local observation,reason=scanner:execute(tank,angle,simulationTime,hardware,observationTime)
 profileEnd()
 if diagnostics then diagnostics.scan+=os.clock()-started end
 return observation,reason
end
local function publishScan(tank,angle,observation,manual)
	local values=observation.value
    -- Show the strongest completed observation; a nearby wall must not mask a
    -- visible enemy elsewhere in this same cone.
    local priority=if values.type=="tank" then (if values.relation=="enemy" then 4 else 3) elseif (values.type=="wall" or values.type=="object") then 2 else 1
    for _,detection in values.detections or {} do
        local rank=if detection.type=="tank" then (if detection.relation=="enemy" then 4 else 3) else 2
        if rank>priority then values=detection; priority=rank end
    end
	local distance=if values.distance~=ScannerValues.Null then values.distance else nil
	tank.scanSerial=(tank.scanSerial or 0)+1
	-- Public decoration state contains no name, exact range, target ID or hit point.
	local visual={serial=tank.scanSerial,angle=angle,scannerMount=Hardware.scannerMount(tank.hardware,(ScannerGeometry.sensorIndex(angle)-1)*45),kind=if values.type~=ScannerValues.Null then values.type else "none",
		affiliation=if values.relation~=ScannerValues.Null then values.relation else nil,
		proximity=if not distance then 0 elseif distance<=ScannerConfig.NearDistance then 1 elseif distance<=ScannerConfig.MidDistance then 0.55 else 0.2,
		remaining=if manual then ScannerConfig.ManualVisualDuration else ScannerConfig.VisualDuration}
	if manual then
		ManualScanner.record(tank,angle,visual)
	else
        tank.state.scanBW=tank.state.scanBW or {}
        tank.state.scanBW[tostring(ScannerGeometry.sensorIndex(angle))]=visual
        tank.state.scanVisual=table.clone(visual) -- legacy latest event; separate expiry
    end
end
local spawnCount = 0
-- Existing tank collections and selection survive joining the shared battle. Studio regression
-- fixtures can explicitly retain isolated pairs; published battles cannot.
local soloFixture=RunService:IsStudio() and workspace:GetAttribute("SoloTankPairs")==true
local multiplayer=false
local function findSpawn(tank)
 if tank.specificStart then
  local entry=tank.specificStart
  local safety=require(script.ArenaSpawnSafety)
  local pose=entry.pose
  if safety.clear(entry,pose,worldSettings,worldObjects,tanks,tank) then
   return Vector3.new(pose.x,pose.y,pose.z),pose.yaw
  end
  return nil
 end
 local profile=if tank.assembly then Components.resolve(tank.assembly) else Components.get(tank.kind)
 local chassis=profile.Chassis
 local bodies=table.clone(VehicleContacts.obstacles(environment,mapSize))
 if worldObjects then for _,body in worldObjects:obstacles() do table.insert(bodies,body) end end
 for p,target in targets do if target.health>0 then table.insert(bodies,VehicleContacts.box("spawn-target",p.Position,p.Size.X/2,p.Size.Z/2,-p.Size.Y/2,p.Size.Y/2)) end end
 for _,other in tanks do
  if other~=tank and not other.state.waitingForSpawn then table.insert(bodies,VehicleContacts.body("spawn-tank",other.state,Components.get(other.state).Chassis)) end
 end
 if isRoyale then
  for _,player in Players:GetPlayers()do
   local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
   if root and not root.Anchored and player.UserId~=tank.characterUserId then table.insert(bodies,VehicleContacts.box("spawn-character",root.Position-Vector3.new(0,3,0),3,3,0,6))end
  end
 end
 if worldSettings and worldSettings.sandboxOwner then
  if worldObjects then worldObjects:sandboxHazards(bodies) end
  return WorldSettings.sandboxSpawn(worldSettings,tank.kind,tank.spawnIndex,bodies,tank.sandboxAnchor,chassis)
 end
 local preferred,yaw=Battle.pose(mapSize,tank.spawnIndex,tank.kind)
 if isLab and tank.public then preferred,yaw=Lab.pose(tank.spawnIndex) end
 if environment.playground then preferred=environment.playground.spawns[(tank.spawnIndex-1)%#environment.playground.spawns+1]end
 if worldSettings then
  -- Use authored headings/anchors, then the same bounded fallback search.
  for _,spawn in worldSettings.spawns do
   if spawn.tank==tank.kind then preferred=Vector3.new(table.unpack(spawn.position)); yaw=-math.rad(spawn.heading) end
  end
  local ok,position,heading=pcall(WorldSettings.spawn,worldSettings,tank.kind,tank.spawnIndex,bodies,chassis)
  if ok then preferred,yaw=position,heading end
 end
 local function clear(p)
  if worldSettings and WorldSettings.deepWater(worldSettings,p,chassis) then return false end
  if environment.terrainSettings then
   local _,dx,dz=Heightfield.sample(worldSettings.terrain,worldSettings.width,worldSettings.depth,p.X,p.Z,true)
   if dx*dx+dz*dz>.49 then return false end
  end
  if Playground.inCourse(environment.playground,p,8) then return false end
  local entry=environment.playground and environment.playground.characterSpawn
  if tank.public and entry and (p-entry).Magnitude<14 then return false end
  if tank.public then
   for _,other in tanks do
    if other~=tank and not other.state.waitingForSpawn and (p-other.state.position).Magnitude<14 then return false end
   end
  end
  if environment.playground and not environment.playground.authored and not Playground.safe(environment.playground,p,7)then return false end
  if math.abs(p.X)>mapSize.X/2-7 or math.abs(p.Z)>mapSize.Y/2-7 then return false end
  for _,body in bodies do if not body.plane and WorldSettings.blocked(p,body,7) then return false end end
  return true
 end
 local function supported(p)
  if tank.characterUserId~=nil or environment.terrainSettings then
   local height=Environment.sample(environment,p.X,p.Z,if environment.terrainSettings then nil else p.Y+1.5)
   return Vector3.new(p.X,height,p.Z)
  end
  return p
 end
 if tank.preferred then preferred=tank.preferred end
 preferred=supported(preferred)
 if environment.playground then
  if tank.public and environment.playground.provingGround and not environment.playground.authored then
   -- Bounded random candidates use the same land/support/obstacle checks.
   for _=1,160 do
    local x=(math.random()-.5)*(mapSize.X-28);local z=(math.random()-.5)*(mapSize.Y-28)
    local height=Playground.sample(environment.playground,x,z)
    local p=Vector3.new(x,height,z)
    if clear(p)then return p,math.random()*math.pi*2 end
   end
  end
  if clear(preferred)then return preferred,yaw end
  for _,entry in environment.playground.entries do local p=supported(entry);if clear(p)then return p,yaw end end
 end
 if clear(preferred) then return preferred,yaw end
 if isRoyale then
  for distance=14,56,14 do for _,offset in {{1,0},{-1,0},{0,1},{0,-1},{1,1},{-1,1},{1,-1},{-1,-1}}do
   local p=supported(preferred+Vector3.new(offset[1]*distance,0,offset[2]*distance))
   if clear(p)then return p,yaw end
  end end
 end
 for z=-mapSize.Y/2+7,mapSize.Y/2-7,14 do
  for x=-mapSize.X/2+7,mapSize.X/2-7,14 do
   local p=supported(Vector3.new(x,0,z))
   if clear(p) then return p,yaw end
  end
 end
 return nil
end
local function removeOwnedShells(id)
 for i=#shells,1,-1 do if shells[i].owner==id then shells[i].model:Destroy(); table.remove(shells,i) end end
end
local function removeTank(id,tank)
 removeOwnedShells(id)
 BWController.stop(tank,"Tank removed.")
 tank.hitbox:Destroy(); tanks[id]=nil
end
local function enterMultiplayer()
 multiplayer=true
 for _,battle in battles do
  battle.multiplayer=true; battle.winner=nil
  for _,tank in battle.tanks do
   tank.findSpawn=findSpawn
   if tank.state.health<=0 and not tank.respawnAt then tank.respawnAt=simulationTime+3 end
  end
 end
end
local function owned(player,id,epoch)
 if royale then return royale:controlled(player,id,epoch)end
	if id~=nil and type(id)~="string" then return nil end
	local battle=battles[player.UserId]
 local tank=battle and battle.tanks[id or battle.selected]
 if tank and tank.specificStart and tank.specificStart.affiliation~="Player" then return nil end
 return tank
end
local function zoneAt(position,clearance)
 return Playground.configurationZone(if environment.configurationZones then environment else environment.playground,position,clearance)
end
local function autoBlocked(tank)
 local chassis=Components.get(tank.state).Chassis
 local x,z=(chassis.CollisionWidth or chassis.Radius*2)/2,(chassis.CollisionLength or chassis.Radius*2)/2
 local clearance=math.sqrt(x*x+z*z)+VehicleContacts.Skin
 return zoneAt(tank.state.position,clearance)~=nil or Playground.inCourse(environment.playground,tank.state.position,clearance)
end
local function syncConfigurationZone(tank)
 local state=tank.state
 local zone=zoneAt(state.position)
 local id=zone and zone.id
 if state.configurationZone==id then return end
 state.configurationZone=id
 if id and BWController.running(tank) then BWController.stop(tank,"BW is disabled in configuration zones.") end
 BWController.disarm(tank)
end
local startSpecificSandbox
local function resetOccupiedTank(tank,player)
 tank.characterUserId=player.UserId
 local checkpoint=course and tank.course and course.layout.start
 if checkpoint then
  local safe
  for _,offset in {Vector3.zero,Vector3.new(0,0,-14),Vector3.new(0,0,14),Vector3.new(-14,0,0)} do
   local candidate=checkpoint+offset
   local occupied=false
   for _,other in tanks do
    if other~=tank and other.state.health>0 and (other.state.position-candidate).Magnitude<13 then occupied=true;break end
   end
   if not occupied then safe=candidate;break end
  end
  if not safe then tank.characterUserId=nil;return false end
  checkpoint=safe
 end
 local paint=tank.state.paint
 local reset=Battle.resetTank(tank,mapSize,tank.spawnIndex,"Respawned.",checkpoint,if checkpoint then -math.pi/2 else nil)
 tank.characterUserId=nil
 if reset then
  removeOwnedShells(tank.id)
  tank.state.paint=if tank.ownedTankId then tank.ownedPaint else paint
  if tank.ownedTankId then tank.state.ownedTankId=tank.ownedTankId;tank.state.tankName=tank.tankName end
  if tank.specificStart then startSpecificSandbox(tank) end
  if checkpoint then course:begin(tank,simulationTime);syncConfigurationZone(tank) end
 end
 return reset
end
local function applyPublicLoadout(tank,kind,assembly,configuration)
 if tank.assembly~=assembly or tank.kind~=kind then
  local previous=tank.state
  tank.assembly=assembly;tank.kind=kind;tank.hardware=configuration
  Battle.resetTank(tank,mapSize,tank.spawnIndex,"Equipment changed.",previous.position,previous.yaw)
  local state=tank.state
  state.health=math.min(previous.health,Components.get(state).Chassis.Health)
  for _,key in {"public","controlEpoch","occupantUserId","controlMode","personalityName","personalityId","personalityHash","configurationZone","damageByWeapon","course","paint","tankName"} do state[key]=previous[key] end
  tank.slot.generation=state.generation
  tank.lastInput=-math.huge;tank.tickCommand=nil;tank.lastBWRequest=0
  DamageEffects.severity(state)
  removeOwnedShells(tank.id)
 end
 tank.hardware=configuration
 tank.manualSensors=nil;tank.state.scanManual=nil
 BWController.clearInputs(tank);BWController.applyHardware(tank)
end
local function restorePublicLoadout(tank)
 local slot=tank.slot
 if tank.kind==slot.kind and tank.assembly==slot.assembly then return end
 local old=tank.state
 local spawn,spawnYaw,query=tank.spawn,tank.spawnYaw,tank.hitbox.CanQuery
 tank.kind,tank.assembly=slot.kind,slot.assembly
 tank.hardware=nil
 Battle.resetTank(tank,mapSize,tank.spawnIndex,"Training loadout restored.",old.position,old.yaw)
 tank.spawn,tank.spawnYaw,tank.hitbox.CanQuery=spawn,spawnYaw,query
 local state=tank.state
 for _,key in {"public","publicRetired","controlEpoch","occupantUserId","configurationZone","damageByWeapon","fatalWeapon","personalityName","personalityId","personalityHash","paint","tankName"} do
  state[key]=old[key]
 end
 state.health=math.min(old.health,Components.get(state).Chassis.Health)
 DamageEffects.severity(state)
 slot.generation=state.generation
end

local function createTank(id,player,kind,index,assembly,spawnPose)
 local owner=if player then player.UserId else 0

		local size=(if assembly then Components.resolve(assembly) else Components.get(kind)).Chassis.Hitbox
		local hitbox=part("TankHitbox",Vector3.new(size.X,size.Y,size.Z),Vector3.zero,Color3.new(),true)
		scannerScene:markDynamic(hitbox);hitbox.Parent=arena
		hitbox.Transparency=1; hitbox.CanCollide=false
		hitbox:SetAttribute("OwnerId",owner); hitbox:SetAttribute("TankId",id)
		local tank={assembly=assembly,public=player==nil,owner=owner,playerName=(if player then player.Name else "Arena"),kind=kind,seed=(math.abs(owner)+(if not player then index*104729 else 0)+(if kind=="Rattler" then 7919 else 0))%2147483646+1,hitbox=hitbox,lastPacket=0}
		tank.worldSettings=worldSettings; tank.worldObjects=worldObjects
  tank.spawnIndex=index; tank.findSpawn=if spawnPose then function() return Vector3.new(spawnPose.x,spawnPose.y,spawnPose.z),spawnPose.yaw end
   elseif not player or multiplayer or (worldSettings and (worldSettings.sandboxOwner or WorldSettings.numbered(worldSettings))) then findSpawn else nil
		if not Battle.resetTank(tank,mapSize,index,"Battle started.") then
   if not player then hitbox:Destroy();return nil end
   -- A full authored map leaves the player waiting for a free spawn, with no
   -- targetable or controllable body. Retry through the normal respawn path.
   tank.findSpawn=function() return Battle.pose(mapSize,index,tank.kind) end
   Battle.resetTank(tank,mapSize,index,"Waiting for a safe spawn.")
   tank.findSpawn=findSpawn; tank.state.health=0; tank.hitbox.CanQuery=false
   tank.state.waitingForSpawn=true
   tank.respawnAt=simulationTime+3
  end
        if player then tank.state.generation=sessions[owner].generation end
		tanks[id]=tank
  local function sendOutput(event)
   event.programSerial=tank.state.bwProgramSerial or 0
   event.programKind=tank.state.bwProgramKind
   event.programName=tank.state.bwProgramName
   local recipient=if tank.public then Players:GetPlayerByUserId(tank.occupant or -1) else player
   if recipient then bwOutput:FireClient(recipient,id,tank.state.generation,tank.bwRunRequestId or 0,event,tank.state.controlEpoch)end
  end
		tank.bwServices={
   outputEnabled=function()return not tank.public or tank.occupant~=nil end,
			getClock=function() return bwClock(tank) end,
            getGameObjectives=function()
             local sessions=playerWorlds and playerWorlds.arenaTests
             return if sessions and tank.arenaMatchId then sessions:gameObjectives(tank) else nil
            end,
            getOwnTank=function()local clock=bwClock(tank);return tank,clock,math.floor(clock/Config.Step+.5),Config.Step end,
            cancelWeapon=function() tank.pendingShot=nil; tank.rattlerShot=false; tank.state.weaponPreparationRemaining=nil end,
            scanReadyIn=function(angle,sensor)
                local index=ScannerGeometry.sensorIndex(angle)
                return ScannerTiming.cooldownRemaining(sensor,tank.sensorScanTimes and tank.sensorScanTimes[index],simulationTime)
            end,
            scan=function(angle,_,_,hardware)
                return executeScan(tank,angle,hardware,bwClock(tank))
            end,
            onScanComplete=function(devices,state,angle,observation)
                if tank.state==state and tank.bw and tank.bw.devices==devices and tank.bw.status=="running" then
                    publishScan(tank,angle,observation,false)
                end
            end,
            onEvent=function(event)
                if event.kind~="scan" and event.kind~="print" then sendOutput(event) end
            end,
            formatScan=function(value)
                if not value.detections then return ScannerValues.format(value) end
                local lines={string.format("%d detections • range %.6g studs",value.count,value.range)}
                local ground=ScannerValues.terrainSummary(value.terrain)
                if ground then table.insert(lines,ground) end
                for index,detection in value.detections do
                    table.insert(lines,string.format("[%d] %s",index-1,ScannerValues.format(detection)))
                end
                return table.concat(lines,"\n")
            end,
            onValue=function(observation,line,angle,thread,text)
                sendOutput({thread=thread,kind="scan",angle=angle,text=text,timestamp=observation.timestamp,line=line})
            end,
			onPrint=function(text,line,thread)
				sendOutput(
					{thread=thread,kind="print",text=text,timestamp=bwClock(tank),line=line})
			end,
		}
 return tank
end
local function ownedRuntimeId(userId,id)
 return "owned:"..userId..":"..id
end
local function releaseOwnedRuntime(tank)
 if tank.ownedTankId and not tank.occupant then
  local owner=royale and royale.members[tank.owner]
  if not owner or not owner.inBattle then
   if tank.promptConnection then tank.promptConnection:Disconnect() end
   removeTank(tank.id,tank)
  end
 end
end
local OwnedLoadout=require(script.OwnedLoadout)
local resolveOwnedConfiguration=OwnedLoadout.resolve

deployOwned=function(member,selectedId)
 local session=sessions[member.player.UserId]
 local profile=session and session.appearance
 if not profile then return nil end
 if session.configuring or profile.saving or profile.pending or profile.stale then return nil,"Wait for the Motor Pool save to finish." end
 local owned=profile.record.tanks or {}
 local id=selectedId
 if not id then
  id=next(owned)
  if id and next(owned,id) then return nil,"Choose a tank in Motor Pool before entering Training Grounds." end
 end
 if not id then return nil end
 local transport=playerWorlds and playerWorlds.arenaCoordinator and playerWorlds.arenaCoordinator.transport
 if transport then
  local ok,lease=pcall(transport.read,transport,"e:"..member.player.UserId..":tank:"..id)
  if not ok or lease then return nil,"This tank is reserved or the Arena equipment service is unavailable." end
 end
 local resolved,why=resolveOwnedConfiguration(profile.record,id)
 if not resolved then return nil,why end
 if resolved.programError then return nil,resolved.programError end
 local saved,assembly,hardware,program,parsed=resolved.saved,resolved.assembly,resolved.hardware,resolved.program,resolved.parsed
 local runtimeId=ownedRuntimeId(member.player.UserId,id)
 local existing=tanks[runtimeId]
 if existing then
  if existing.occupant then return nil,"Your tank is currently occupied." end
  if existing.state.health>0 then
   existing.ownedHardware=hardware;existing.hardware=Hardware.copy(hardware)
   existing.ownedPaint=resolved.paint
   existing.state.paint=existing.ownedPaint
   existing.ownedSource=program and program.source;existing.ownedProgram=parsed
   existing.assignedProgram=program and {id=saved.software.programId,name=program.name,revision=program.revision}
   existing.tankName=saved.name;existing.state.tankName=saved.name
   BWController.applyHardware(existing)
   return existing
  end
  removeTank(runtimeId,existing)
 end
 local tank=createTank(runtimeId,nil,saved.model,#royale.slots+1,assembly)
 if not tank then return nil,"No clear spawn is available for your tank." end
 tank.id=runtimeId;tank.owner=member.player.UserId;tank.ownedTankId=id
 tank.ownedHardware=hardware;tank.hardware=Hardware.copy(hardware)
 tank.ownedPaint=resolved.paint
 tank.ownedSource=program and program.source
 tank.ownedProgram=parsed
 tank.assignedProgram=program and {id=saved.software.programId,name=program.name,revision=program.revision}
 tank.state.paint=tank.ownedPaint;tank.state.ownedTankId=id
 tank.tankName=saved.name;tank.state.tankName=tank.tankName
 tank.slot={id=runtimeId,index=0,epoch=0,generation=session.generation,tank=tank}
 tank.state.generation=session.generation
 session.generation+=1
 tank.hitbox:SetAttribute("OwnerId",tank.owner)
 BWController.applyHardware(tank)
 royale:attachPrompt(tank)
 return tank
end
local function garageKey(kind,vehicle)
 local key=kind.."/"..vehicle.Installed.Weapon
 local class=vehicle.Chassis.VisualClass
 return if class and class~="Bunny" then key.."/"..class else key
end
local function spawnSpecificSandbox(entry,player,index)
 local config=entry.tank
 local id="sandbox:"..player.UserId..":specific:"..entry.markerId
 local tank=createTank(id,if isRoyale then nil else player,config.model,index,Components.decodeAssembly(config.assembly),entry.pose)
 assert(tank,"Could not deploy "..entry.markerId)
 tank.id=id;tank.sandbox=true;tank.owner=player.UserId;tank.specificStart=entry
 tank.teamId=if entry.affiliation=="Player" or entry.affiliation=="Friendly" then "friendly" else entry.affiliation:lower()
 tank.arenaAutoOnly=entry.controller~="Manual"
 tank.hardware=Hardware.copy(config.hardware)
 tank.findSpawn=findSpawn
 tank.occupantBWSource=config.source
 tank.state.tankName=config.name
 tank.state.controlMode=if tank.arenaAutoOnly then "Auto" else "Manual"
 tank.slot={id=id,index=index,epoch=0,generation=tank.state.generation,kind=config.model,assembly=tank.assembly,tank=tank}
 BWController.applyHardware(tank)
 return tank
end

startSpecificSandbox=function(tank)
 local entry=tank.specificStart
 tank.state.controlMode=if tank.arenaAutoOnly then "Auto" else "Manual"
 tank.state.tankName=entry.tank.name
 if entry.autoStart then assert(BWController.start(tank,entry.tank.source),"Could not start "..entry.markerId) end
end

local function applyGarageConfiguration(player,tank)
 local saved=sessions[player.UserId].garage
 if not saved then return end
 local profile=Components.get(tank.state)
 local configuration=saved[garageKey(tank.kind,profile)]
 if configuration then
  tank.hardware=Hardware.copy(configuration)
  tank.manualSensors=nil; tank.state.scanManual=nil
  BWController.applyHardware(tank)
 end
end
local function addPlayer(player)
	if battles[player.UserId] then return end
	if not soloFixture and next(battles) then enterMultiplayer() end
 spawnCount=1
 local used={}
 for _,existing in battles do used[existing.index]=true end
 while used[spawnCount] do spawnCount+=1 end
	local battle=Battle.new(player.UserId,spawnCount); battles[player.UserId]=battle
 local sandbox=worldSettings and worldSettings.sandboxOwner~=nil
 battle.multiplayer=multiplayer or sandbox==true
 if sandbox then
  local authored={}
  for index,entry in worldSettings.specificTankStarts or {} do
   local tank=spawnSpecificSandbox(entry,player,index)
   table.insert(authored,tank)
   if entry.affiliation=="Player" then
    battle.tanks[tank.id]=tank
    if not battle.tanks[battle.selected] then battle.selected=tank.id end
   end
  end
  for _,tank in authored do
   startSpecificSandbox(tank)
   battle.tanks[tank.id]=tank
  end
  for index,anchor in worldSettings.sandboxStarts do
   local kind=anchor.tank or (if not battle.tanks[Battle.id(player.UserId,"Boomer")] then "Boomer" else "Rattler")
   local id=Battle.id(player.UserId,kind)
   if battle.tanks[id] then id..=":sandbox:"..index end
   local position,yaw=findSpawn({kind=kind,spawnIndex=index,sandboxAnchor=anchor})
   if position then
    local tank=createTank(id,player,kind,index,nil,{x=position.X,y=position.Y,z=position.Z,yaw=yaw})
    tank.sandbox=true;tank.findSpawn=findSpawn
    battle.tanks[id]=tank
   end
  end
  if not next(battle.tanks) and #authored==0 then
   local id=Battle.id(player.UserId,"Boomer")
   local tank=createTank(id,player,"Boomer",spawnCount)
   tank.sandbox=true;battle.tanks[id]=tank
  elseif not battle.tanks[battle.selected] then
   Battle.select(battle,"Rattler")
  end
  return
 end
 for _,kind in {"Boomer","Rattler"} do
  local id=Battle.id(player.UserId,kind)
  local tank=createTank(id,player,kind,spawnCount)
  battle.tanks[id]=tank
  applyGarageConfiguration(player,tank)
 end
end

-- Presence in the experience is separate from participation in a battle.
local function registerPlayer(player)
 if not sessions[player.UserId] then sessions[player.UserId]={lastRequest=0,lastEnter=-math.huge,generation=0} end
 if playerWorlds then playerWorlds:register(player) end
 if royale then royale:register(player)end
 if tankProfiles then
  local session=sessions[player.UserId]
  task.spawn(function() loadAppearance(player,session) end)
 end
end
local function leaveBattle(player)
 local battle=battles[player.UserId]
 if not battle then return end
 local session=sessions[player.UserId]
 for id,tank in battle.tanks do
  if session then session.generation=math.max(session.generation,tank.state.generation+1) end
  removeTank(id,tank)
 end
 battles[player.UserId]=nil
 if not next(battles) then
  multiplayer=false
  if worldSettings and worldSettings.sandboxOwner and restoreTrainingGrounds then restoreTrainingGrounds() end
 end
end
Players.PlayerAdded:Connect(registerPlayer)
Players.PlayerRemoving:Connect(function(player)
 local departing=sessions[player.UserId]
 if departing then departing.departing=true end
 if lab and royale then lab:clear(royale,player,true) end
 if playerWorlds and playerWorlds.arenaPrivate then playerWorlds.arenaPrivate:depart(player.UserId) end
 if playerWorlds and playerWorlds.arenaPublic then playerWorlds.arenaPublic:depart(player.UserId) end
 if playerWorlds and playerWorlds.arenaTests then
  local coordinator=playerWorlds.arenaCoordinator
  if not coordinator or not coordinator:depart(player.UserId) then playerWorlds.arenaTests:depart(player.UserId) end
 end
 if royale then royale:remove(player)else leaveBattle(player)end
 if worldSettings and worldSettings.sandboxOwner==player.UserId and not next(battles) and restoreTrainingGrounds then restoreTrainingGrounds() end
 sessions[player.UserId]=nil
 if playerWorlds then playerWorlds:remove(player) end
end)
for _,player in Players:GetPlayers() do registerPlayer(player) end
local function garageConfiguration(draft,vehicle,tier)
 if isRoyale and type(draft)=="table" and type(draft.allocations)=="table" and draft.allocations.retaliatorMesh~=nil then
  return nil,"Retaliator Mesh is available in the Innovation Lab."
 end
 return Hardware.fromCategories(draft,vehicle,tier)
end
local function rememberGarage(session,key,configuration)
 session.garage=session.garage or {}
 session.garage[key]=configuration
end
local function renameOwnedTank(player,session,profile,id,value,stillInBay)
 if type(id)~="string" or not (profile.record.tanks and profile.record.tanks[id]) then
  return {ok=false,message="Tank not found."}
 end
 local name=filterTankName(player,value)
 if not name then return {ok=false,message="Enter a tank name of up to 32 characters. Name filtering must be available."} end
 if sessions[player.UserId]~=session or session.appearance~=profile or (stillInBay and not stillInBay()) then
  return {ok=false,message="Reopen the tank configuration and try again."}
 end
 local saved=tankProfiles:renameTank(profile,id,name)
 if not saved then return {ok=false,message="The rename could not be confirmed. Reopen the configuration and retry."} end
 name=saved.tanks[id].name
 if sessions[player.UserId]==session then
  publishAssignedTank(player,profile)
  local runtime=tanks[ownedRuntimeId(player.UserId,id)]
  if runtime then
   runtime.tankName=name
   runtime.state.tankName=name
  end
 end
 return {ok=true,name=name,message="Tank name saved."}
end
local function inspectMotorPoolTank(player,session,action,id,draft)
 local profile=session.appearance
 local record=profile.record
 if type(id)~="string" then return {ok=false,message="Select an owned tank."} end
 local actor=player.UserId
 local public=playerWorlds and playerWorlds.arenaPublic
 local private=playerWorlds and playerWorlds.arenaPrivate
 local transport=playerWorlds and playerWorlds.arenaCoordinator and playerWorlds.arenaCoordinator.transport
 local function leased(key)
  key=tostring(actor)..":"..key
  return (private and private.reservations[key]~=nil) or (transport and transport:read("e:"..key)~=nil)
 end
 local ok,result=pcall(function()
  if action=="ReadOwnedProgram" then
   local program=assert(record.programLibrary and record.programLibrary[id],"Select an owned program.")
   return {ok=true,program=program}
  end
  local resolved,reason=resolveOwnedConfiguration(record,id,nil,action=="SaveMotorPoolConfiguration")
  assert(resolved,reason)
  if action=="ReadOwnedTank" then
   local reserved={}
   local match=transport and transport:assigned(actor)
   local prefix=tostring(actor)..":"
   for _,key in match and match.keys or {} do
    if key:sub(1,#prefix)==prefix then reserved[key:sub(#prefix+1)]=true end
   end
   for instance in record.equipmentInventory or {} do
    if private and private.reservations[prefix..instance] then reserved[instance]=true end
   end
   return {ok=true,tank=OwnedLoadout.describe(record,resolved,reserved)}
  end
  if action=="ValidateOwnedTank" then
   local runtime=tanks[ownedRuntimeId(actor,id)]
   assert(not battles[actor] and not (runtime and runtime.occupant),"Return to the menu and wait until this tank is vacant.")
   assert(not resolved.programError,resolved.programError)
   assert(not leased("tank:"..id),"This tank is reserved by an Arena match.")
   return {ok=true}
  end
  assert(type(draft)=="table","Invalid configuration draft.")
  -- The original Motor Pool bus/paint client has no full-draft fields.
  if draft.equipment==nil then
   draft=table.clone(draft)
   draft.equipment=resolved.saved.hardware.equipmentBySlot
   draft.profileRevision=record.revision
   draft.programId=resolved.saved.software and resolved.saved.software.programId
  end
  local plan=OwnedLoadout.plan(record,id,draft,"program-config-"..record.revision)
  local issue=plan.resolved.programError
  if not issue and draft.arenaLobby then
   local eligible,arenaError=pcall(function()
    assert(public,"Arena preparation is unavailable.")
    public:checkPreparation(actor,draft.arenaLobby,plan.resolved)
   end)
   if not eligible then issue="Arena: "..tostring(arenaError):gsub("^.-:%d+:%s*","") end
  end
  if action=="PreviewMotorPoolConfiguration" then
   return {ok=true,issue=issue,programs=OwnedLoadout.programChoices(record,plan.resolved)}
  end
  assert(not issue,issue)
  assert(not session.configuring and not profile.saving,"Wait for the current configuration save.")
  local function checkVacant()
   assert(sessions[actor]==session and not session.departing and session.appearance==profile and profile.record==record and not battles[actor],
    "Your session or configuration changed. Reopen Motor Pool.")
   assert(not (playerWorlds and playerWorlds.arenaTests and playerWorlds.arenaTests:matchFor(actor)),
    "Return from your Arena match before configuring tanks.")
   assert(not (royale and royale.members[actor] and royale.members[actor].inBattle),"Return to the menu before configuring tanks.")
   for affected in plan.changed do
    local runtime=tanks[ownedRuntimeId(actor,affected)]
    assert(not (runtime and runtime.occupant),"Wait until all affected tanks are vacant.")
   end
  end
  checkVacant()
  local keys={}
  for key in plan.keys do
   key=tostring(actor)..":"..key
   assert(not (private and private.reservations[key]),"Affected equipment is reserved by an Arena match.")
   table.insert(keys,key)
  end
  table.sort(keys)
  assert(transport or RunService:IsStudio() or not (playerWorlds and playerWorlds.arenaPrivate),
   "Arena equipment reservation service is unavailable.")
  session.configuring=true
  local finished,saved,commitResult=pcall(OwnedLoadout.withReservations,transport,keys,function()
   checkVacant()
   if draft.arenaLobby then
    public:request(actor,"Unready",{lobby=draft.arenaLobby})
    checkVacant()
   end
   local committed,saveIssue=tankProfiles:saveLoadout(profile,plan)
   assert(committed,if saveIssue=="reload_required" then "Your configuration changed. Reopen Motor Pool." else "Could not confirm the save. Retry Apply or reopen Motor Pool.")
   for affected in plan.changed do
    local runtime=tanks[ownedRuntimeId(actor,affected)]
    if runtime and not runtime.occupant then
     if runtime.promptConnection then runtime.promptConnection:Disconnect() end
     removeTank(runtime.id,runtime)
    end
   end
   return committed
  end)
  session.configuring=false
  if not finished then error(saved,0) end
  if not saved then error(commitResult,0) end
  local committed=commitResult
  local current,readIssue=resolveOwnedConfiguration(committed,id)
  assert(current,readIssue)
  return {ok=true,tank=OwnedLoadout.describe(committed,current)}
 end)
 if ok then return result end
 return {ok=false,message=tostring(result):gsub("^.-:%d+:%s*","")}
end

garage.OnServerInvoke=function(player,action,key,draft,epoch)
 if isLab then return {ok=false,message="Lab equipment is set by the experiment."} end
 local session=sessions[player.UserId]
 if not session or session.departing then return {ok=false,message="Your player session is closing."} end
 if action=="ReadProgression" and tankProfiles then
  local now=os.clock()
  local cached=session.progressionRead
  if session.progressionLoading or (cached and now-cached.time<3) then
   local current=session.appearance or (cached and cached.profile)
   if not current then return {ok=false,message="Progression is loading."} end
   return {ok=true,progression=Progression.describe(current.record.progression,RewardPolicy.active())}
  end
  session.progressionLoading=true
  local current=tankProfiles:load(player.UserId)
  session.progressionLoading=false
  if sessions[player.UserId]~=session or session.departing or not current then
   return {ok=false,message="Progression could not be loaded."}
  end
  session.progressionRead={time=now,profile=current}
  local previous=session.appearance
  if not session.appearanceLoading and not session.configuring and (not previous or
   (not previous.saving and not previous.pending and (previous.stale or current.record.revision>previous.record.revision))) then
   session.appearance=current
   session.paint=current.record.appearanceDefaults
  end
  publishAssignedTank(player,current)
  return {ok=true,progression=Progression.describe(current.record.progression,RewardPolicy.active())}
 end
 if action=="SaveFleetTheme" and tankProfiles then
  if battles[player.UserId] or session.configuring then return {ok=false,message="Return to Motor Pool to save fleet paint."} end
  loadAppearance(player,session,"appearance")
  local profile=session.appearance
  if not profile or session.appearanceLoading or sessions[player.UserId]~=session or session.departing then
   return {ok=false,message="Fleet paint is unavailable."}
  end
  local saved=tankProfiles:saveAppearance(profile,key)
  if not saved then return {ok=false,message="Fleet paint could not be saved. Refresh and retry."} end
  session.paint=saved.appearanceDefaults
  return {ok=true,paint=saved.appearanceDefaults}
 end
 if action=="TankPackages" and session and tankProfiles then
  if battles[player.UserId] or (royale and royale.members[player.UserId] and royale.members[player.UserId].inBattle) then
   return {ok=false,message="Return to Motor Pool to manage tank packages."}
  end
  local retryKind=if key=="Apply" then "loadout" elseif key~="List" and key~="Inspect" then "package" else nil
  loadAppearance(player,session,retryKind)
  local profile=session.appearance
  if sessions[player.UserId]~=session or session.departing or session.appearanceLoading or not profile or profile.stale then return {ok=false,message="Tank packages are unavailable. Try again."} end
  local Packages=require(script.TankPackages)
  if type(key)=="string" and key:sub(1,10)=="Collection" then
   return Packages.collections(tankProfiles,profile,key:sub(11),draft,function(name)
    local filtered=filterTankName(player,name)
    if sessions[player.UserId]==session and session.appearance==profile and not session.departing and not battles[player.UserId] then return filtered end
   end)
  end
  if key=="Apply" then
   local ok,packageDraft=pcall(function()
    assert(type(draft)=="table" and profile.record.revision==draft.profileRevision,"Motor Pool changed. Reload the selected tank.")
    local package=profile.record.tankPackages and profile.record.tankPackages[draft.id]
    assert(package and package.revision==draft.revision,"The package changed. Inspect it again.")
    return Packages.draft(profile.record,package,draft.tankId,draft.arenaLobby)
   end)
   if not ok then return {ok=false,message=tostring(packageDraft):gsub("^.-:%d+:%s*","")} end
   return inspectMotorPoolTank(player,session,"SaveMotorPoolConfiguration",draft.tankId,packageDraft)
  end
  local function check(plan)
   local private=playerWorlds and playerWorlds.arenaPrivate
   local transport=playerWorlds and playerWorlds.arenaCoordinator and playerWorlds.arenaCoordinator.transport
   for id in plan.changed do
    local runtime=tanks[ownedRuntimeId(player.UserId,id)]
    assert(not (runtime and runtime.occupant),"Wait until the selected tank is vacant.")
   end
   for key in plan.keys do
    local leaseKey=player.UserId..":"..key
    assert(not ((private and private.reservations[leaseKey]) or (transport and transport:read("e:"..leaseKey))),"Required equipment is reserved by an Arena match.")
   end
   if draft and draft.arenaLobby then
    local public=assert(playerWorlds and playerWorlds.arenaPublic,"Arena preparation is unavailable.")
    public:checkPreparation(player.UserId,draft.arenaLobby,plan.resolved)
   end
  end
  return Packages.request(tankProfiles,profile,key,draft,function(name)
   local filtered=filterTankName(player,name)
   if sessions[player.UserId]==session and not session.departing and session.appearance==profile and not battles[player.UserId] then return filtered end
  end,check)
 end
 if action=="ProgramLibrary" and session and tankProfiles then
  local retryKind=if key=="Save" or key=="Rename" or key=="Duplicate" or key=="Delete" then "program" else nil
  loadAppearance(player,session,retryKind)
  local profile=session.appearance
  if sessions[player.UserId]~=session or session.departing or session.appearanceLoading or not profile or profile.stale then return {ok=false,message="Program library unavailable. Try again."} end
  local tank=royale and royale.members[player.UserId] and royale.members[player.UserId].tank
  local vehicle,bus
  if tank then vehicle=Components.get(tank.state);bus=tank.hardware
  elseif type(draft)=="table" and type(draft.tankId)=="string" then
   local resolved=resolveOwnedConfiguration(profile.record,draft.tankId,nil,true)
   if (key=="Inspect" or key=="List") and resolved and type(draft.tankDraft)=="table" then
    local preview=table.clone(draft.tankDraft);preview.programEdit=nil;preview.programId=false
    local ok,plan=pcall(OwnedLoadout.plan,profile.record,draft.tankId,preview)
    if ok then resolved=plan.resolved end
   end
   if resolved then vehicle=resolved.vehicle;bus=resolved.hardware end
  end
  return require(script.BWProgramLibrary).request(tankProfiles,profile,key,draft,vehicle,bus,function(name)
   local filtered=filterTankName(player,name)
   if sessions[player.UserId]==session and not session.departing and session.appearance==profile then return filtered end
  end)
 end
 if session and tankProfiles and (action=="ReadMotorPool" or action=="RenameTank" or action=="ReadOwnedTank" or action=="SaveMotorPoolConfiguration" or action=="ValidateOwnedTank" or action=="ReadOwnedProgram" or action=="PreviewMotorPoolConfiguration") then
  loadAppearance(player,session)
  local profile=session.appearance
  if sessions[player.UserId]~=session or not profile or profile.stale then
   return {ok=false,message="Motor Pool records are unavailable. Reopen the page to retry."}
  end
  if action=="ReadOwnedTank" or action=="SaveMotorPoolConfiguration" or action=="ValidateOwnedTank" or action=="ReadOwnedProgram" or action=="PreviewMotorPoolConfiguration" then
   return inspectMotorPoolTank(player,session,action,key,draft)
  end
  if action=="RenameTank" then
   local result=renameOwnedTank(player,session,profile,key,draft)
   if not result.ok then return result end
  end
  local roster={}
  for id, tank in pairs(profile.record.tanks or {}) do
   local weapon=tank.hardware.equipmentBySlot.Weapon
   local entry={id=id,name=tank.name,model=tank.model,weapon=weapon and profile.record.equipmentInventory[weapon] and profile.record.equipmentInventory[weapon].catalogId}
   if action=="ReadMotorPool" and draft=="inspection" then
    local resolved=resolveOwnedConfiguration(profile.record,id,nil,true)
    if resolved then
     entry.assembly=Components.encodeAssembly(resolved.assembly)
     entry.paint=resolved.paint
     entry.inheritsFleet=not tank.appearance or tank.appearance.inheritFleet==true or (tank.appearance.inheritFleet==nil and tank.appearance.colorOverrides==nil)
    end
   end
   table.insert(roster,entry)
  end
  table.sort(roster,function(a,b)return a.id<b.id end)
  local inventory,programs={},{}
  local assigned=OwnedLoadout.assignments(profile.record.tanks or {})
  for id,item in profile.record.equipmentInventory or {} do
   table.insert(inventory,{id=id,catalogId=item.catalogId,assigned=assigned[id]})
  end
  for id,program in profile.record.programLibrary or {} do table.insert(programs,{id=id,name=program.name,revision=program.revision}) end
  return {ok=true,tanks=roster,inventory=inventory,programs=programs,fleetTheme=profile.record.appearanceDefaults}
 end
 if session and (action=="ReadZone" or action=="SaveZone" or action=="RenameZone" or action=="AcceptAssignmentZone") then
  local tank=royale and royale:controlled(player,key,epoch)
  if tank and tank.sandbox then return {ok=false,message="Sandbox tanks use temporary stock equipment."} end
  if tank and tank.arenaMatchId then return {ok=false,message="Arena test tanks use their pinned match configuration."} end
  if not tank or tank.state.controlMode~="Manual" or BWController.running(tank) or not zoneAt(tank.state.position) then
   return {ok=false,message="Manually occupy a tank inside a configuration zone."}
  end
  if action=="RenameZone" then
   if not tank.ownedTankId or tank.owner~=player.UserId then
    return {ok=false,message="Only the owner can rename this tank."}
   end
   local function stillInBay()
    return royale:controlled(player,key,epoch)==tank and tank.state.controlMode=="Manual"
     and not BWController.running(tank) and zoneAt(tank.state.position)~=nil
   end
   loadAppearance(player,session)
   local profile=session.appearance
   if not profile or profile.stale or not stillInBay() then
    return {ok=false,message="Reopen the configuration bay to rename your tank."}
   end
   return renameOwnedTank(player,session,profile,tank.ownedTankId,draft,stillInBay)
  end
  local vehicle=Components.get(tank.state)
  local tier=vehicle.Computer.Tier
  local weapon=vehicle.Installed.Weapon
  if action=="ReadZone" then
   loadAppearance(player,session)
   if sessions[player.UserId]~=session or royale:controlled(player,key,epoch)~=tank or not zoneAt(tank.state.position) then
    return {ok=false,message="Reopen the configuration bay."}
   end
   local canClaim=canClaimTank(session,tank)
   local canEditPaint=if tank.ownedTankId then tank.owner==player.UserId else tank.public
   return {ok=true,choices={{id=key,kind=tank.kind,weapon=weapon,tier=tier,assembly=Components.encodeAssembly(tank.assembly),allowRetaliatorMesh=false,
    current=Hardware.copy(tank.hardware),draft=Hardware.categoryDraft(tank.hardware),paint=tank.state.paint,canEditPaint=canEditPaint,
    owned=tank.ownedTankId~=nil, name=tank.state.tankName,
    canRename=tank.ownedTankId~=nil and tank.owner==player.UserId, canAcceptAssignment=canClaim}},
    message=if not session.appearance or session.appearance.stale then "Saved colors are unavailable. Reopen the bay to retry loading them." else nil}
  end
  if session.configuring then return {ok=false,message="Wait for the current configuration save."} end
  local kind=if type(draft)=="table" and draft.kind~=nil then draft.kind else tank.kind
  local nextWeapon=if type(draft)=="table" and draft.weapon~=nil then draft.weapon else weapon
  local swapping=kind~=tank.kind or nextWeapon~=weapon
  if tank.ownedTankId and (swapping or tank.owner~=player.UserId) then return {ok=false,message="Owned equipment is locked in configuration bays."} end
  local assembly
  if swapping then
   assembly=Components.zoneAssembly(tank.assembly,kind,nextWeapon)
   if not assembly then return {ok=false,message="Choose a supported drivetrain and weapon."} end
   local state=tank.state
   if not state.linearVelocity or state.linearVelocity.Magnitude>.5 or (state.angularVelocity and state.angularVelocity.Magnitude>.1) or (state.lift or 0)>.05 then
    return {ok=false,message="Bring the tank to a complete stop before changing equipment."}
   end
   vehicle=Components.resolve(assembly)
  end
  local paint=tank.state.paint or (if canClaimTank(session,tank) then session.paint else nil)
  local paintChanged=type(draft)=="table" and draft.paint~=nil
  if paintChanged then
   if not tank.ownedTankId and not tank.public then
    return {ok=false,message="You can only change paint on your own tanks."}
   end
   paint=Paint.normalize(draft.paint)
   if not paint then return {ok=false,message="Enter three six-digit hex colors, such as #79968A."} end
  end
  local configuration,reason
  if tank.ownedTankId then
   local record=session.appearance and session.appearance.record
   local resolved
   if record then resolved,reason=resolveOwnedConfiguration(record,tank.ownedTankId,draft) end
   if resolved and resolved.programError then reason=resolved.programError
   elseif resolved then configuration=resolved.hardware end
  else configuration,reason=garageConfiguration(draft,vehicle,tier) end
  if not configuration then return {ok=false,message=reason} end
  if action=="AcceptAssignmentZone" then
   local profile=session.appearance
   if not canClaimTank(session,tank) then
    return {ok=false,message="Starter assignment is unavailable. Check your Motor Pool or reopen the bay."}
   end
   session.configuring=true
   local name=filterTankName(player,draft.name)
   if not name or sessions[player.UserId]~=session or session.appearance~=profile or royale:controlled(player,key,epoch)~=tank
    or tank.state.controlMode~="Manual" or BWController.running(tank) or not zoneAt(tank.state.position) then
    session.configuring=false
    return {ok=false,message=if name then "Reopen the bay and confirm again." else "Enter a tank name of up to 32 characters. Name filtering must be available."}
   end
   local stockProgram=draft.source==nil and tank.occupantBWSource==nil
   local source=if draft.source~=nil then draft.source else tank.occupantBWSource or (tank.personality and tank.personality.source)
   local starterDraft=table.clone(draft)
   if starterDraft.scannerAngles then
    starterDraft.scannerAngles={}
    for mount in Components.BunnyScannerMounts do
     local key=tostring(mount)
     starterDraft.scannerAngles[key]=draft.scannerAngles[key]
    end
   end
   if source~=nil and type(source)~="string" then
    session.configuring=false
    return {ok=false,message="Invalid Bunny program."}
   end
   session.assignmentLease={tank=tank,epoch=epoch}
   local saved,code,details=tankProfiles:grantStarter(profile,kind,nextWeapon,starterDraft,{name=name,source=source,stockProgram=stockProgram,paint=paint})
   session.configuring=false
   if not saved then
    local reason=if code=="program_syntax" then details.message
     elseif code=="program_incompatible" then (function()
      local messages={}
      for _,issue in ipairs(details) do table.insert(messages,issue.code:gsub("_"," ")..": "..issue.requirement) end
      return "Bunny program incompatible: "..table.concat(messages,"; ")
     end)()
     else "Assignment could not be confirmed. Retry with the same selections, or reopen the bay."
    return {ok=false,message=reason,issues=if code=="program_incompatible" then details else nil}
   end
   finishStarterAssignment(player,session,profile,session.assignmentLease)
   session.assignmentLease=nil
   local starter=saved.tanks[saved.starterAssignment.tankId]
   local message=assignmentConfirmed
   if source and source~="" and not starter.software.programId then
    message..=" The stock program is in your BW Library and needs edits for the four-scanner setup."
   end
   return {ok=true,assigned=true,message=message}
  end
  if tank.ownedTankId then
   if tank.ownedProgram and not require(script.BWProgramCompatibility).validate(tank.ownedProgram,vehicle,configuration).ok then
    return {ok=false,message="The new bus settings would disable a device required by your saved Bunny program."}
   end
   local profile=session.appearance
   if not profile then return {ok=false,message="Reopen the bay after your tank loads."} end
   local bus=Hardware.categoryDraft(configuration)
   session.configuring=true
   local transport=playerWorlds and playerWorlds.arenaCoordinator and playerWorlds.arenaCoordinator.transport
   local private=playerWorlds and playerWorlds.arenaPrivate
   local leaseKey=player.UserId..":tank:"..tank.ownedTankId
   local ok,saved,code
   if private and (private.reservations[leaseKey] or (not transport and not studio)) then
    ok,saved,code=true,false,"reserved"
   elseif not transport then
    ok,saved,code=pcall(tankProfiles.saveOwnedConfiguration,tankProfiles,profile,tank.ownedTankId,bus,if paintChanged then paint else nil)
   else
    local result
    ok,saved=OwnedLoadout.withReservations(transport,{leaseKey},function()
     assert(royale:controlled(player,key,epoch)==tank and zoneAt(tank.state.position),"Reopen the configuration bay.")
     result=table.pack(tankProfiles:saveOwnedConfiguration(profile,tank.ownedTankId,bus,if paintChanged then paint else nil))
     return result[1]
    end)
    code=result and result[2] or "reserved"
   end
   session.configuring=false
   if not ok then
    warn("[BattleWorks] Owned tank configuration save failed: "..tostring(saved))
    return {ok=false,message="Owned tank settings could not be saved. Retry Apply."}
   end
   if not saved then
    local failures={
     reload_required="Your saved tank settings changed elsewhere. Reopen the bay before applying.",
     save_unconfirmed="Could not confirm the save. Retry Apply with the same settings.",
     retry_previous="Retry Apply with your previous settings, or reopen the bay to reload them.",
     reserved="This tank is reserved by an Arena match.",
    }
    return {ok=false,message=failures[code] or "Owned tank settings could not be saved. Retry Apply."}
   end
   tank.ownedHardware=configuration;tank.ownedPaint=paint;tank.state.paint=paint
   if sessions[player.UserId]~=session or royale:controlled(player,key,epoch)~=tank then
    return {ok=false,message="Owned tank settings saved. Re-enter your tank to use them."}
   end
   tank.hardware=Hardware.copy(configuration)
   BWController.clearInputs(tank);BWController.applyHardware(tank)
   return {ok=true,draft=Hardware.categoryDraft(configuration),kind=kind,weapon=nextWeapon,assembly=Components.encodeAssembly(tank.assembly),
    paint=paint,ownedSaved=true}
  end
  local paintMessage
  if paintChanged and canClaimTank(session,tank) then
   session.configuring=true
   local saved=tankProfiles:saveAppearance(session.appearance,paint)
   session.configuring=false
   if saved then
    paint=saved.appearanceDefaults
    session.paint=paint
   else
    paintMessage="Temporary paint applied. Your default colors could not be saved."
   end
   if sessions[player.UserId]~=session or royale:controlled(player,key,epoch)~=tank
    or tank.state.controlMode~="Manual" or BWController.running(tank) or not zoneAt(tank.state.position) then
    return {ok=false,message="Reopen the bay to apply the configuration."}
   end
   if swapping then
    local state=tank.state
    if not state.linearVelocity or state.linearVelocity.Magnitude>.5 or (state.angularVelocity and state.angularVelocity.Magnitude>.1) or (state.lift or 0)>.05 then
     return {ok=false,message="Stop the tank before changing equipment."}
    end
   end
  end
  -- A blue-bay save belongs to this operator and physical tank. The Garage
  -- preset key describes a class and equipment combination, which can be shared.
  applyPublicLoadout(tank,kind,if swapping then assembly else tank.assembly,Hardware.copy(configuration))
  if paintChanged then
   if not tank.temporaryPaint then tank.temporaryPaint={original=tank.state.paint} end
   tank.state.paint=paint
   paintMessage=paintMessage or "Temporary paint applied until you exit this tank."
  end
  local member=royale.members[player.UserId]
  member.trainingLoadouts=member.trainingLoadouts or setmetatable({},{__mode="k"})
  member.trainingLoadouts[tank]={kind=tank.kind,assembly=tank.assembly,hardware=Hardware.copy(configuration),
   paint=tank.temporaryPaint and tank.state.paint}
  return {ok=true,draft=Hardware.categoryDraft(configuration),kind=kind,weapon=nextWeapon,assembly=Components.encodeAssembly(tank.assembly),paint=tank.state.paint,message=paintMessage}
 end
 if not session or battles[player.UserId] then return {ok=false,message="Open Garage from Main Menu."} end
 if action~="Read" and action~="Save" then return {ok=false,message="Invalid request."} end
 if action=="Save" and type(key)~="string" then return {ok=false,message="Invalid loadout."} end
 local choices={}
 local classes=if isRoyale and not isLab then require(Shared.TankClasses).Order else {"Bunny"}
 for _,class in classes do
  for _,kind in {"Boomer","Rattler"} do
   local base=Components.get(kind)
   local weapons=if isRoyale then {"weapon.cannon","weapon.gatling"} else {base.Installed.Weapon}
   for _,weapon in weapons do
    local assembly=if class~="Bunny" then Components.classAssembly(class,base.Installed.Mobility,weapon) else nil
    local vehicle=if assembly then Components.resolve(assembly) else Components.forWeapon(kind,weapon)
    local id=garageKey(kind,vehicle)
    local tier=vehicle.Computer.Tier
    if action=="Save" and key==id then
     local configuration,reason=garageConfiguration(draft,vehicle,tier)
     if not configuration then return {ok=false,message=reason} end
     rememberGarage(session,id,configuration)
     return {ok=true,draft=Hardware.categoryDraft(configuration)}
    elseif action=="Read" then
     local saved=session.garage and session.garage[id]
     local original=if assembly then Hardware.fromCategories(Hardware.categoryDraft(Hardware.default(tier,vehicle)),vehicle,tier)
      elseif isRoyale then Hardware.playgroundDefault(vehicle) else Hardware.forTank(kind)
     choices[#choices+1]={id=id,kind=kind,weapon=weapon,tier=tier,allowRetaliatorMesh=not isRoyale,
      assembly=assembly and Components.encodeAssembly(assembly),
      label=if assembly then class.." / "..vehicle.Mobility.Kind else nil,
      draft=Hardware.categoryDraft(saved or original)}
    end
   end
  end
 end
 if action=="Read" then return {ok=true,choices=choices} end
 return {ok=false,message="Invalid loadout."}
end
battleSession.OnServerEvent:Connect(function(player,action,requestId)
 if isRoyale then return end
 local session=sessions[player.UserId]
 if not session or (action~="Enter" and action~="Leave") or type(requestId)~="number"
  or requestId~=requestId or requestId%1~=0 or requestId<1 or requestId>1000000000 or requestId<=session.lastRequest then return end
 session.lastRequest=requestId
 if action=="Leave" then
  leaveBattle(player)
 elseif not battles[player.UserId] then
  if worldSettings and worldSettings.sandboxOwner and worldSettings.sandboxOwner~=player.UserId and not (playerWorlds and playerWorlds.testHost) then
   battleSession:FireClient(player,requestId,false,"This battlefield is running a private world sandbox.")
   return
  end
  if playerWorlds and not playerWorlds:canEnter(player) then
   battleSession:FireClient(player,requestId,false,playerWorlds:entryMessage())
   return
  end
  local now=os.clock()
  if now-session.lastEnter<1 then
   battleSession:FireClient(player,requestId,false,"Please wait a moment before entering again.")
   return
  end
  session.lastEnter=now
  addPlayer(player)
 end
 battleSession:FireClient(player,requestId,battles[player.UserId]~=nil)
end)
input.OnServerEvent:Connect(function(player,value,id,epoch)
	local battle=battles[player.UserId]
	local tank=owned(player,id,epoch)
	local now=os.clock()
	if not tank or (id and id~=battle.selected) or tank.state.health<=0 or ((BWController.running(tank) and not tank.arenaManualOverride) or tank.state.controlMode=="Auto") or now-tank.lastPacket<1/60 then return end
	tank.lastPacket=now
	local command=Command.validate(value)
	if command then
		tank.command=command; tank.lastInput=now
		if tank.requireFireRelease and not command.fire then tank.requireFireRelease=false end
	end
end)
selectTank.OnServerEvent:Connect(function(player,kind)
 if isRoyale then return end
	local battle=battles[player.UserId]
	if not battle or type(kind)~="string" then return end
 Battle.select(battle,kind)
end)
local function acceptBWRequest(tank,id)
	if type(id)~="number" or id~=id or id%1~=0 or id<1 or id>1000000000 or id<=(tank.lastBWRequest or 0) then return false end
	tank.lastBWRequest=id; tank.state.bwRequestId=id
	return true
end
bwRun.OnServerEvent:Connect(function(player,source,requestId,id,epoch)
	local tank=owned(player,id,epoch)
	local now=os.clock()
	if not tank or not acceptBWRequest(tank,requestId) then return end
	if tank.arenaMatchId and not playerWorlds.arenaTests:control(tank,"Auto") then
		BWController.reject(tank,"Bunny control is disabled by the Arena rules.")
		return
	end
 if tank.arenaMatchId then
  local validator=require(script.BWProgramCompatibility)
  local program=validator.parse(source)
  if not program or not validator.validate(program,Components.get(tank.state),tank.hardware).ok then
   BWController.reject(tank,"The Bunny program is incompatible with this test tank.")
   return
  end
 end
 if tank.specificStart and tank.specificStart.controller~="BW" then
  BWController.reject(tank,"This authored tank uses manual controls.")
  return
 end
	if autoBlocked(tank) then
		BWController.reject(tank,"Drive clear of the configuration zone or course before running BW.")
		return
	end
	if not tank.arenaMatchId and not tank.specificStart and not network:GetAttribute("PlaygroundBWEnabled") then
		BWController.reject(tank,"Playground BW execution is disabled for this server.")
		return
	end
	-- An occupant's source must never be replaced by the public Auto retry loop.
 tank.autonomyActive=false;tank.autoRestartAt=nil
 tank.state.bwProgramKind="Player";tank.state.bwProgramName="Editor program"
	if now-(tank.lastBWRun or -math.huge)<0.5 then
		BWController.reject(tank,"Wait half a second between Run requests.")
		return
	end
	tank.lastBWRun=now
 local ok=BWController.start(tank,source)
 if ok then tank.parkedProgram=nil end
 if royale and tank.public and ok then royale:rememberEditorSource(tank,source) end
 if ok and (tank.personality or tank.ownedTankId or tank.arenaTestPossessable) then
  tank.arenaManualOverride=nil
  tank.state.controlMode="Auto"
 end
end)
bwStop.OnServerEvent:Connect(function(player,requestId,id,epoch)
	local tank=owned(player,id,epoch)
 if not tank or not acceptBWRequest(tank,requestId) then return end
 BWController.stop(tank,"Stopped by player.")
 tank.parkedProgram=nil
 tank.autonomyActive=false
 if tank.arenaTestPossessable and playerWorlds.arenaTests:control(tank,"Manual") then
  tank.arenaManualOverride=true
  tank.state.controlMode="Manual"
 elseif royale and royale:canSwitchMode(tank) then
  tank.state.controlMode="Manual"
  tank.autoRestartAt=nil
 end
end)
-- Re-request private source after a lease ACK or reopening the editor. The first
-- delivery may precede the client's control ACK; no source goes to nonoccupants.
bwRuntimeState.OnServerEvent:Connect(function(player,action,id,epoch)
 if action~="Source"then return end
 local tank=owned(player,id,epoch);if not tank then return end
 local now=os.clock()
 if tank.sourceRequestEpoch==tank.state.controlEpoch and now-(tank.lastSourceRequest or -math.huge)<.5 then return end
 tank.sourceRequestEpoch=tank.state.controlEpoch;tank.lastSourceRequest=now;tank.sourceDelivery=nil
end)
bwHardware.OnServerEvent:Connect(function(player,configuration,id,epoch)
 local tank=owned(player,id,epoch); if not tank then return end
 local now=os.clock(); if now-(tank.lastHardwareRequest or -math.huge)<0.25 then return end
 tank.lastHardwareRequest=now
 if isRoyale then
  bwRuntimeState:FireClient(player,id,{controlEpoch=tank.state.controlEpoch,configuration=Hardware.copy(tank.hardware),configurationResult="Use the Garage to configure a Playground loadout."})
  return
 end
 local ok,reason=BWController.configure(tank,configuration)
 bwRuntimeState:FireClient(player,id,{configuration=Hardware.copy(tank.hardware or Hardware.forTank(tank.state)),configurationResult=if ok then "success" else reason,controlEpoch=tank.state.controlEpoch})
end)
local shellFolder = Instance.new("Folder")
shellFolder.Name = "ArtilleryShells"; shellFolder.Parent = workspace
local function shellPart(parent, name, size, color, shape)
	local p = Instance.new("Part")
	p.Name = name; p.Size = size; p.Color = color; p.Shape = shape
	p.Anchored = true; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false
	p.Material = Enum.Material.SmoothPlastic; p.Parent = parent
	return p
end
local function poseShell(shell)
	local frame = CFrame.lookAt(shell.position, shell.position + shell.direction)
	shell.body.CFrame = frame * CFrame.new(0,0,0.65*(shell.visualScale or 1)) * CFrame.Angles(0,math.pi/2,0)
	shell.nose.CFrame = frame
	shell.band.CFrame = frame * CFrame.new(0,0,1.1*(shell.visualScale or 1)) * CFrame.Angles(0,math.pi/2,0)
end
local function addShellVisual(shell,id,small,paint)
 shell.visualScale=if small then .4 else 1
 local scale=shell.visualScale
 shell.model=Instance.new("Model");shell.model.Name="Shell_"..id;shell.model.Parent=shellFolder
 shell.body=shellPart(shell.model,"Body",Vector3.new(1.5,1.3,1.3)*scale,if paint then Paint.color(paint.primary) else Color3.fromRGB(77,87,57),Enum.PartType.Cylinder)
 shell.nose=shellPart(shell.model,"Nose",Vector3.new(1.3,1.3,1.3)*scale,if paint then Paint.color(paint.secondary) else Color3.fromRGB(244,158,36),Enum.PartType.Ball)
 shell.band=shellPart(shell.model,"Band",Vector3.new(.3,1.4,1.4)*scale,if paint then Paint.color(paint.trim) else Color3.fromRGB(255,215,64),Enum.PartType.Cylinder)
 poseShell(shell);table.insert(shells,shell)
end
local function launchShell(id, tank, origin, direction, deferEffects)
	-- Spawn at the muzzle after checking the pivot-to-tip path for cover.
	tank.state.weaponShotSerial=(tank.state.weaponShotSerial or 0)+1
	local tuning = Components.get(tank.state).Weapon
 if zoneAt(tank.state.position) or zoneAt(origin) or zoneAt(origin+direction*tuning.MuzzleOffset) then return nil end
 if tank.arenaMatchId and not playerWorlds.arenaTests:canFire(tank) then return nil end
 local airborne,ground=Simulation.projectileFlight(tank.state)
 local flight={physical=true,speed=tank.state.projectileSpeed,muzzleHeight=Components.get(tank.state).Turret.MuzzleHeight,airborne=airborne,findGround=if worldObjects then function(position,heading,range,radius,baseline)
  return worldObjects:projectileGround(position,heading,range,radius,baseline)
 end else nil}
	local shell, blocked = Projectiles.launch(workspace,origin,direction,{tank.hitbox,shellFolder},tuning,ground,flight)
	local small = Components.get(tank.state).Weapon.Operation=="Heat"
	shell.pendingHit = blocked
 if blocked and (environment.configurationZones or (environment.playground and environment.playground.configurationZones)) then
  local victim=tanks[blocked.Instance:GetAttribute("TankId") or ""]
  shell.pendingHitProtected=victim and victim.state.configurationZone~=nil
 end
	if tank.arenaMatchId then
  playerWorlds.arenaTests:fired(tank)
  shell.arenaSource={matchId=tank.arenaMatchId,participant=tank.arenaParticipant,team=tank.arenaTeam,source=tank.state.weaponId}
 end
	shell.owner = id
	shell.courseRun=tank.course
	shell.rangeShot=course and tank.course and course:fromFiringLine(tank.state.position)
	shell.scoreOwner = if royale then royale:scoreActor(tank) else nil
	shell.weaponType=Components.get(tank.state).Weapon.WeaponType
	addShellVisual(shell,id,small,tank.state.paint)
	if not deferEffects then shot:FireAllClients(id,shell.position,direction,tank.state.tankType,tank.state.generation,nil,tank.state.weaponId) end
	if arena:GetAttribute("DebugCombat") then
		print("[BattleWorks shell launch]",id,"muzzle",shell.position,"direction",direction,"speed",shell.speed)
	end
	return shell
end
local function reportAssetDamage(authority,source,record,before,after,removed,parent)
 if not authority or not source then return end
 local details={assetId=record.id,damage=before-after,health=after,maxHealth=record.maxHealth,attackerTeam=source.team,
  source=source.source,linkedFrom=parent,supportRemoved=removed and record.solid or nil}
 authority:queueEvent(source.matchId,"AssetDamaged",source.participant,details)
 if removed then
  authority:queueEvent(source.matchId,"AssetDestroyed",source.participant,details)
  authority:supportDestroyed(tanks,record.id,source,simulationTime)
 end
end
local function updateShells(now)
	for i = #shells,1,-1 do
		local shell = shells[i]
		local hit = shell.pendingHit
		local protected = shell.pendingHitProtected
		shell.pendingHit = nil
		shell.pendingHitProtected = nil
		if not hit then hit = Projectiles.step(workspace,shell,Config.Step) end
		poseShell(shell)
		if hit then
   if shell.rangeShot then course:hit(hit.Instance,tanks[shell.owner],shell.courseRun) end
			local _, before, after = PracticeTargets.impact(hit,targets,now,shell.damage)
   if worldObjects then
    local source=shell.arenaSource
    local authority=playerWorlds and playerWorlds.arenaTests
    local function allows(record)
     if source then return authority and worldObjects.matchId==source.matchId and authority:canDamageAsset(source,record.id) end
     return worldObjects.matchId==nil
    end
    local record,oldHealth,newHealth,destroyed,collapsed,rejection=worldObjects:impact(hit,shell.damage,shell,"Projectile",allows)
    if source and authority then
     if record then
      reportAssetDamage(authority,source,record,oldHealth,newHealth,destroyed)
      for _,section in collapsed or {} do reportAssetDamage(authority,source,section.record,section.before,0,true,section.parent) end
     elseif rejection then
      local target=worldObjects.byPart[hit.Instance]
      authority:queueEvent(source.matchId,"DamageRejected",source.participant,{assetId=target.id,reason=rejection,source="Projectile"})
     end
    end
    if destroyed then
     -- Lightweight wood-chip burst, never a physics Explosion or damage source.
     for index=1,8 do
      local angle=index*math.pi/4
      local chip=shellPart(shellFolder,"WoodChip",Vector3.new(.45,.3,1.2),Color3.fromRGB(157,103,53))
      chip.Material=Enum.Material.Wood
      chip.CFrame=CFrame.new(record.proxy.CFrame.Position+Vector3.new(math.cos(angle)*2,index%3,math.sin(angle)*2))*CFrame.Angles(angle,angle,0)
      Debris:AddItem(chip,.5); worldObjects:trackEffect(chip)
     end
    end
   end
			for _, other in tanks do
				if other.hitbox == hit.Instance then
					local battle=if other.public then royale.battle else battles[other.owner]
                    local applied=false
                    local beforeHealth=other.state.health
                    local arenaTests=playerWorlds and playerWorlds.arenaTests
                    local scoped=not (shell.arenaSource or other.arenaMatchId) or
                     (arenaTests and arenaTests:combat(shell.arenaSource,other))
                    if scoped and not protected then
                     if shell.owner=="course:emitters" then
                      if other.course and other.course.phase=="Bullet Gauntlet" then applied=Battle.courseProjectileDamage(battle,other,shell.damage,hit.Position,shell.direction) end
                     elseif not shell.courseRun and not other.course then
                      applied=Battle.damage(battle,other,tanks[shell.owner],shell.damage,shell.weaponType,hit.Position,shell.direction)
                     end
                    end
                    if applied and other.arenaMatchId and arenaTests then
                     local source=shell.arenaSource
                     arenaTests:queueEvent(other.arenaMatchId,"TankDamaged",other.arenaParticipant,
                      {life=other.arenaLife,damage=beforeHealth-other.state.health,attacker=source.participant,
                       attackerTeam=source.team,targetTeam=other.arenaTeam,source=source.source,cause="Weapon"})
                    end
					if applied and multiplayer and other.state.health<=0 then
                        if other.public then royale:destroyed(other,shell.arenaSource or shell.scoreOwner,nil,"Weapon")
                        else other.respawnAt=simulationTime+3 end
                    end
				end
			end
			if arena:GetAttribute("DebugCombat") then
				print("[BattleWorks shell impact]",shell.owner,hit.Instance:GetFullName(),hit.Position,
					"targetHP",before,after)
			end
			-- Cosmetic impact only: no physics Explosion, splash damage or impulse.
			local puff = shellPart(shellFolder,"Impact",Vector3.new(2,2,2),Color3.fromRGB(255,178,47),Enum.PartType.Ball)
			puff.Material = Enum.Material.Neon; puff.Position = hit.Position
			Debris:AddItem(puff,0.18)
		end
		if shell.done then shell.model:Destroy(); table.remove(shells,i) end
	end
end
local gauntletTuning={Range=109,ShellSpeed=62,ShellRadius=.65,Damage=20,MuzzleOffset=0}
local function fireGauntlet(turret)
 local origin=turret.base+Vector3.new(0,2.7,0)+turret.direction*6
 local shell=Projectiles.new(origin,turret.direction,{shellFolder},gauntletTuning)
 shell.owner="course:emitters"
 addShellVisual(shell,shell.owner,false)
 shot:FireAllClients(shell.owner,origin,turret.direction,"Boomer",0,nil,"weapon.cannon")
end
local function reset(battle,reason)
	for i=#shells,1,-1 do
		local shell=shells[i]
		if battle.tanks[shell.owner] then shell.model:Destroy(); table.remove(shells,i) end
	end
	battle.winner=nil
	for _,tank in battle.tanks do Battle.resetTank(tank,mapSize,battle.index,reason) end
end
resetBattle.OnServerEvent:Connect(function(player)
 if isRoyale then return end
	local battle=battles[player.UserId]
	if not battle or os.clock()-(battle.lastReset or -math.huge)<0.5 then return end
	battle.lastReset=os.clock()
 if battle.multiplayer and not (worldSettings and worldSettings.sandboxOwner) then return end
 if worldObjects then worldObjects:reset();scannerScene:invalidate() end
 reset(battle,"Battle reset.")
end)
-- Development redraw is server-authoritative and never exposed in published play.
arena:SetAttribute("MapWidth", mapSize.X); arena:SetAttribute("MapDepth", mapSize.Y)
arena:SetAttribute("MapRevision", 0)
if RunService:IsStudio() then
	local redraw = remote("RedrawMap")
	local lastRedraw = -math.huge
	redraw.OnServerEvent:Connect(function(player, size)
		if isRoyale or worldSettings or not battles[player.UserId] or not ArenaLayout.validSize(size) or os.clock()-lastRedraw < 1 then return end
		lastRedraw = os.clock(); mapSize = size
  if worldObjects then worldObjects:reset() end
		environment=createEnvironment(size); EnvironmentBuilder.build(arena,environment,floor)
		floor.Size = Vector3.new(size.X+10,1,size.Y+10)
		walls[1].Size = Vector3.new(size.X+10,6,4); walls[1].Position = Vector3.new(0,3,-size.Y/2-3)
		walls[2].Size = walls[1].Size; walls[2].Position = Vector3.new(0,3,size.Y/2+3)
		walls[3].Size = Vector3.new(4,6,size.Y+10); walls[3].Position = Vector3.new(-size.X/2-3,3,0)
		walls[4].Size = walls[3].Size; walls[4].Position = Vector3.new(size.X/2+3,3,0)
		for _, shell in shells do shell.model:Destroy() end
		table.clear(shells)
		for p in targets do p:Destroy() end
		table.clear(targets); buildTargets(size)
		scannerScene:invalidate()
		for _,battle in battles do reset(battle,"Map redrawn.") end
		arena:SetAttribute("Redrawn", true)
		arena:SetAttribute("MapWidth", size.X); arena:SetAttribute("MapDepth", size.Y)
		arena:SetAttribute("MapRevision", arena:GetAttribute("MapRevision")+1)
	end)
end
-- Player worlds are installed only into an empty battlefield. Studio keeps the
-- normal arena available while a local playtest temporarily takes its place.
local normalArena
local function clearPlayerWorld()
 if isRoyale then
  local terrain=arena:FindFirstChild("PlaygroundTerrain")
  if terrain then terrain:Destroy() end
  if course then
   for target in course.targets do target:Destroy() end
   course=nil
  end
  local spawn=royale.options.nativeSpawn
  if spawn then
   for _,member in royale.members do member.player.RespawnLocation=nil end
   spawn:Destroy();royale.options.nativeSpawn=nil
  end
  for _,shell in shells do shell.model:Destroy() end;table.clear(shells)
 end
 for target in targets do target:Destroy() end;table.clear(targets)
 local stick=arena:FindFirstChild("CenterStick");if stick then stick:Destroy() end
end
local function rebuildPlayerArena(id,name,poolCount)
 environment=createEnvironment(mapSize);EnvironmentBuilder.build(arena,environment,floor)
 if worldSettings then
  floor.Material=Enum.Material[worldSettings.ground.material]
  floor.Color=Color3.fromRGB(table.unpack(worldSettings.ground.color))
 end
 floor.CanCollide=isRoyale and not (worldSettings and worldSettings.terrain)
 if isRoyale and environment.playground then
  require(script.PlaygroundBuilder).build(arena,environment.playground,floor)
  course=if environment.playground.course then require(script.ProvingGrounds).new(environment.playground.course) else nil
  if poolCount~=0 then buildCourseTargets();buildTargets(mapSize) end
 end
 require(script.PlaygroundBuilder).authoredMarkers(arena,environment.configurationZones,worldSettings and worldSettings.groundLabels,worldSettings and worldSettings.labelAuthor)
 scannerScene:invalidate()
 floor.Size=Vector3.new(mapSize.X+10,1,mapSize.Y+10)
 walls[1].Size=Vector3.new(mapSize.X+10,6,4);walls[1].Position=Vector3.new(0,3,-mapSize.Y/2-3)
 walls[2].Size=walls[1].Size;walls[2].Position=Vector3.new(0,3,mapSize.Y/2+3)
 walls[3].Size=Vector3.new(4,6,mapSize.Y+10);walls[3].Position=Vector3.new(-mapSize.X/2-3,3,0)
 walls[4].Size=walls[3].Size;walls[4].Position=Vector3.new(mapSize.X/2+3,3,0)
 arena:SetAttribute("Weather",weather);arena:SetAttribute("WorldId",id)
 arena:SetAttribute("WorldName",name)
 arena:SetAttribute("MapWidth",mapSize.X);arena:SetAttribute("MapDepth",mapSize.Y)
 arena:SetAttribute("MapRevision",arena:GetAttribute("MapRevision")+1)
 if isRoyale then
  for _,part in arena:FindFirstChild("Environment"):GetChildren() do
   if part:IsA("BasePart") and (part.Name=="Rock" or part.Name=="FallenLog" or part.Name=="TreeTrunk") then part.CanCollide=true end
  end
  royale:resetPool(poolCount or #royale.slots,"public:")
 end
end
local function installPlayerWorld(player,document,specs,settings,action,collisionDiagnostics)
 assert(not isLab,"Saved worlds cannot replace an Innovation Lab experiment.")
 assert(action=="ArenaTest" or action=="ArenaTestReset" or not (playerWorlds and playerWorlds.arenaHost and playerWorlds.arenaHost.active),
  "An Arena editor test has reserved this battlefield.")
 assert(sessions[player.UserId] and (action=="ArenaTestReset" or not next(battles)),"The battlefield is busy. Return every Studio client to the menu before testing a world.")
 settings.labelAuthor=player.UserId
 local training=action=="TrainingGroundsTest"
 local sandbox=action=="SandboxPlay" or training
 if training then
  assert(settings.terrain and settings.width==Playground.DefaultSize.X and settings.depth==Playground.DefaultSize.Y,
   "Training Grounds preview requires the original course dimensions and terrain.")
 end
 settings.trainingPreview=training
 settings.sandboxOwner=if sandbox then player.UserId else nil
 if sandbox then settings.sandboxStarts=WorldSettings.sandboxStarts(document) end
 settings.disableConfigurationZones=(sandbox and not training) or action=="ArenaTest" or action=="ArenaTestReset"
 local arenaTest=action=="ArenaTest" or action=="ArenaTestReset"
 local zoneEffects={}
 if not arenaTest then
  local markers=require(Shared.GameplayMarkers)
  local geometry=require(Shared.GameplayZoneGeometry)
  local effects=require(Shared.AssetContactEffects)
  for _,marker in markers.list(document) do
   if marker.kind=="ScoringZone" and marker.contactEffects and (not marker.modeId or marker.modeId==settings.sandboxGameId) then
    local volume=geometry.volume(marker,document.settings)
    local config=effects.validate(marker.contactEffects)
    table.insert(zoneEffects,{volume=volume,config=config})
    if sandbox and config.damage~="None" and (config.damage=="Destroy" or config.amount>0) then
     settings.sandboxZoneHazards=settings.sandboxZoneHazards or {}
     table.insert(settings.sandboxZoneHazards,volume)
    end
   end
  end
 end
 local candidate,staging=stageWorld(specs,settings,if sandbox then document else nil)
 if arenaTest then
  candidate.matchId=assert(playerWorlds.arenaHost.active).config.id
 else
  -- Contact-only scoring markers work in sandbox without physical blocks.
  for _,effect in zoneEffects do
   candidate.contactRuntime=candidate.contactRuntime or require(script.AssetContactRuntime).new()
   candidate.contactRuntime:addZone(effect.volume,effect.config,staging:FindFirstChild("WorldScenery"))
  end
 end
 if (sandbox or (isRoyale and (action=="Play" or action=="ArenaTest"))) and not normalArena then
  normalArena={objects=worldObjects,settings=worldSettings,singleModel=singleModelWorld,
   weather=weather,editable=editablePlayground,size=mapSize,id=arena:GetAttribute("WorldId"),name=arena:GetAttribute("WorldName"),
   scenery=arena:FindFirstChild("WorldScenery"),spawn=royale and royale.options.nativeSpawn,poolCount=royale and #royale.slots,
   arenaTest=action=="ArenaTest",suspendAt=royale and royale.suspendAt}
  if normalArena.scenery then normalArena.scenery.Parent=nil end
  if normalArena.spawn then
   normalArena.spawn.Parent=nil;royale.options.nativeSpawn=nil
   for _,member in royale.members do member.player.RespawnLocation=nil end
  end
 elseif action=="PlaygroundEnter" and normalArena then
  if normalArena.scenery then normalArena.scenery:Destroy() end
  if normalArena.spawn then normalArena.spawn:Destroy() end
  normalArena=nil
 end
 mountScenery(staging)
 clearPlayerWorld()
 if isRoyale then
  candidate.characterCollision=true
  for _,record in candidate.records do candidate:sync(record) end
 end
 worldObjects=candidate;worldSettings=settings;singleModelWorld=true;weather="Normal";editablePlayground=isRoyale
 mapSize=Vector2.new(settings.width,settings.depth)
 rebuildPlayerArena(document.id,document.name,if (sandbox and not training) or action=="ArenaTest" or action=="ArenaTestReset" then 0 else nil)
 if studio and (action=="ArenaTest" or action=="ArenaTestReset") then
  local active=playerWorlds and playerWorlds.arenaHost and playerWorlds.arenaHost.active
  local config=active and active.config
  local reportContext=collisionDiagnostics or (config and config.world and config.world.collisionDiagnostics)
  if not reportContext then
   warn("[BattleWorks world collision] Arena Test report context missing; using installed world identity")
   local mode=config and config.mode
   reportContext={
    worldId=document.id,worldName=document.name,
    gameId=if mode then "mode:"..mode.id else "unknown",gameName=mode and mode.name or "unknown",
    globalObjectCount=#(document.objects or {}),resolvedObjectCount=#(specs or {}),
    markerCount=#(document.gameplay and document.gameplay.markers or {}),
    objectiveCount=#(document.gameplay and document.gameplay.objectives or {}),
   }
  end
  require(script.WorldCollisionDiagnostics).report(reportContext,specs,worldObjects)
 end
end
restoreTrainingGrounds=function()
 if not normalArena then return true end
 if next(battles) then return false,"A world playtest is active. Return all players to the menu before opening Training Grounds." end
 local original=normalArena
 local wasSandbox=worldSettings and worldSettings.sandboxOwner~=nil
 clearPlayerWorld()
 local testScenery=arena:FindFirstChild("WorldScenery");if testScenery then testScenery:Destroy() end
 if original.scenery then original.scenery.Parent=arena end
 if original.spawn then
  original.spawn.Parent=arena;royale.options.nativeSpawn=original.spawn
  for _,member in royale.members do member.player.RespawnLocation=original.spawn end
 end
 worldObjects=original.objects;worldSettings=original.settings;singleModelWorld=original.singleModel
 weather=original.weather;editablePlayground=original.editable;mapSize=original.size
 rebuildPlayerArena(original.id,original.name,original.poolCount)
 if original.arenaTest then royale.suspendAt=original.suspendAt end
 normalArena=nil
 if wasSandbox and playerWorlds and playerWorlds.testHost then playerWorlds.testReady=false end
 return true
end
if RunService:IsStudio() then
 print("[BattleWorks Arena/server] PlayerWorlds registration","editor catalog configured",editorMetadata~=nil)
end
if editorMetadata then
 local worldRemote=Instance.new("RemoteFunction");worldRemote.Name="PlayerWorlds"
 local ok,reason=pcall(function()
  local http=game:GetService("HttpService")
  assert(assetCatalog,"Editor asset library unavailable")
  local context=require(script.WorldTestContext).resolve(RunService,game,studioConfiguration)
  local studio=context.studio
  local teleport=if not studio then game:GetService("TeleportService") else nil
  playerWorlds=require(script.PlayerWorldService).new({
   studio=studio,reserved=context.reserved,testHost=context.testHost,playground=isRoyale and not isLab,activePlayground=if editablePlayground then playgroundLaunch else nil,
   placeId=game.PlaceId,http=http,items=assetCatalog.entries,assetCatalog=assetCatalog,assets=storage:FindFirstChild("BattleWorksAssets"),
   store=require(script.PlayerWorldStorage).create(http,studioConfiguration,studio,context),
   isPresent=function(player) return sessions[player.UserId]~=nil end,
   inBattle=function(player) return battles[player.UserId]~=nil end,
   install=installPlayerWorld,
   teleport=function(player,data)
    local options=Instance.new("TeleportOptions");options.ReservedServerId=http:GenerateGUID(false);options:SetTeleportData(data)
    teleport:TeleportAsync(game.PlaceId,{player},options)
   end,
  })
  for _,player in Players:GetPlayers() do playerWorlds:register(player) end
  if teleport then teleport.TeleportInitFailed:Connect(function(player,_,message)
   -- The client remains in its editor; an event reports asynchronous failures.
   battleSession:FireClient(player,0,false,"World launch failed: "..tostring(message)..". Your saved world is safe; try Play again.")
  end) end
 end)
 if not ok then warn("BattleWorks saved worlds unavailable: "..tostring(reason)) end
 local arenaRequest
 worldRemote.OnServerInvoke=function(player,action,payload)
  if action=="ArenaPermissions" and RunService:IsStudio() then
   print("[BattleWorks Arena/server] PlayerWorlds received ArenaPermissions",player.UserId,"world service ready",playerWorlds~=nil)
  end
  if action=="EditorAssets" then
   if not assetCatalog or not sessions[player.UserId] then return {ok=false,message="Editor asset library unavailable."} end
   local library,reason=assetCatalog:publishTemplates(ReplicatedStorage)
   return {ok=library~=nil,message=reason}
  end
  if not playerWorlds then return {ok=false,message="Saved worlds are unavailable in this place build."} end
  if type(action)=="string" and action:sub(1,5)=="Arena" then
   arenaRequest=arenaRequest or require(script.ArenaEditorService).connect(playerWorlds,studioConfiguration,RunService:IsStudio())
   return arenaRequest(player,action,payload)
  end
  if action=="List" or action=="Delete" or action=="DeletePreview" or action=="Playground" or action=="Bootstrap" or (action=="SandboxPlay" and type(payload)=="table" and payload.trainingPreview) then
   arenaRequest=arenaRequest or require(script.ArenaEditorService).connect(playerWorlds,studioConfiguration,RunService:IsStudio())
  end
  return playerWorlds:request(player,action,payload)
 end
 worldRemote.Parent=network
 if RunService:IsStudio() then print("[BattleWorks Arena/server] PlayerWorlds published","world service ready",playerWorlds~=nil) end
end
if isRoyale then
 multiplayer=true
 local settings=RoyaleConfig.settings(studioConfiguration)
 local characterEntry=environment.playground and environment.playground.characterSpawn
 local nativeSpawn
 if characterEntry then
  nativeSpawn=Instance.new("SpawnLocation")
  nativeSpawn.Name="PlaygroundCharacterSpawn";nativeSpawn.Neutral=true;nativeSpawn.Duration=0
  nativeSpawn.Size=Vector3.new(6,.2,6);nativeSpawn.Position=characterEntry+Vector3.new(0,.15,0)
  nativeSpawn.Anchored=true;nativeSpawn.Transparency=1
  nativeSpawn.CanCollide=false;nativeSpawn.CanTouch=false;nativeSpawn.CanQuery=false
  nativeSpawn.Parent=arena
 end
 local Characters=require(script.RoyaleCharacters).new(function(preferred,player)
  return findSpawn({kind="Boomer",spawnIndex=1,characterUserId=player and player.UserId,preferred=preferred or characterEntry or Vector3.new(0,0,mapSize.Y*.35)})
 end)
 -- Only native characters collide with this geometry: tank bodies/art remain
 -- anchored/non-collidable and continue through VehicleContacts exclusively.
 for _,p in arena:GetDescendants()do
  if p:IsA("BasePart")and (p.Name=="Boundary" or p.Name=="Rock" or p.Name=="FallenLog" or p.Name=="TreeTrunk")then p.CanCollide=true end
 end
 if worldObjects then worldObjects.characterCollision=true;for _,record in worldObjects.records do worldObjects:sync(record)end end
 local bwEnabled=network:GetAttribute("PlaygroundBWEnabled")
 startup("Playground BW execution enabled: "..tostring(bwEnabled))
 local randomClasses=studioConfiguration and studioConfiguration:FindFirstChild("RandomizeTrainingTankClasses")
 local trainingLoadout=if RunService:IsStudio() and randomClasses and randomClasses:IsA("BoolValue") and randomClasses.Value
  then RoyaleConfig.trainingLoadouts(math.random) else nil
 royale=require(script.BattleRoyale).new({count=if lab then 0 else settings.count,delay=settings.delay,
  autonomy=if lab then Lab.autonomy elseif bwEnabled and settings.personalities then require(script.PlaygroundAutonomy)else nil,tanks=tanks,characters=Characters,
  startInMenu=not playgroundLaunch,loadout=if lab then Lab.loadout elseif trainingLoadout then function(index,random)
   if not normalArena or worldSettings==normalArena.settings or (worldSettings and worldSettings.trainingPreview) then return trainingLoadout(index) end
   return RoyaleConfig.loadout(index,random)
  end else nil,
  idleSeconds=if lab then nil else 30,
  nativeSpawn=nativeSpawn,programAutonomy=bwEnabled,
  beforeJoin=if lab then function(member,id)return lab:start(royale,member,id)end else function(member,id,destination)
   if playerWorlds and playerWorlds.arenaCoordinator and playerWorlds.arenaCoordinator.dedicated and destination~="ArenaPrivate" then
    return false,"This server is reserved for an Arena match."
   end
   local sandboxOwner=worldSettings and worldSettings.sandboxOwner
   if sandboxOwner and destination~="TrainingGrounds" then
    if (destination=="WorldSandbox" or destination==nil) and (sandboxOwner==member.player.UserId or playerWorlds.testHost) then return true end
    return false,"This battlefield is running a private world sandbox."
   end
   if destination=="WorldSandbox" then return false,"Launch your saved sandbox from World Editor first." end
   if playerWorlds and playerWorlds.arenaHost then
    if not playerWorlds.arenaHost:admission(member.player.UserId,destination) then return false,"An Arena editor test has reserved this server." end
    if destination=="ArenaEditorTest" or destination=="ArenaPrivate" then return true end
   end
   local session=sessions[member.player.UserId]
   if session and session.configuring then return false,"Wait for the current configuration save." end
   local profile=session and session.appearance
   if id and not profile then return false,"Your Motor Pool is unavailable." end
   local owned=profile and profile.record.tanks or {}
   local first=next(owned)
   if id and not owned[id] then return false,"That tank is not in your Motor Pool." end
   if not id and first and next(owned,first) then return false,"Choose a tank before entering Training Grounds." end
   if destination=="TrainingGrounds" then
    local selected=id or first
    if selected then
     if profile.stale or profile.pending or profile.saving then
      return false,"Wait for your Motor Pool changes to finish saving before deploying."
     end
     local resolved,reason=resolveOwnedConfiguration(profile.record,selected)
     if not resolved then return false,reason end
     if resolved.programError then return false,resolved.programError end
     local runtime=tanks[ownedRuntimeId(member.player.UserId,selected)]
     if runtime and runtime.occupant then return false,"Your tank is currently occupied." end
    end
    return restoreTrainingGrounds()
   end
   return true
  end,
  onMenu=if lab then function(player)lab:clear(royale,player)end else nil,
  testControl=function(tank,mode) return playerWorlds.arenaTests:control(tank,mode) end,
  testTankDestroyed=function(tank,attacker,cause)
   if playerWorlds and playerWorlds.arenaTests then
    playerWorlds.arenaTests:queueEvent(tank.arenaMatchId,"TankDestroyed",tank.arenaParticipant,{
     life=tank.arenaLife,attacker=attacker and attacker.participant,attackerTeam=attacker and attacker.team,
     targetTeam=tank.arenaTeam,source=attacker and attacker.source or cause,cause=cause,collapse=attacker and attacker.collapse,
    })
   end
  end,
  afterMenu=function(player)
   if worldSettings and worldSettings.sandboxOwner and not next(battles) then restoreTrainingGrounds() end
   if playerWorlds and playerWorlds.arenaHost and playerWorlds.arenaHost.active then
    playerWorlds.arenaTests:cancelParticipant(player.UserId,"Participant returned to the editor")
   end
  end,
  hazard=function(position)
   local data=environment.playground
   if not data then return nil end
   if not data.authored then return Playground.hazard(data,position) end
   if position.Y< -20 and Playground.inCourse(data,position) then return "Ravine" end
  end,
  autoBlocked=autoBlocked,
  safeExit=function(tank)
   if not environment.playground or environment.playground.authored then
    local p=tank.state.position
    return not worldSettings or not WorldSettings.deepWater(worldSettings,p,Components.get(tank.state).Chassis)
   end
   local p=tank.state.position
   local v=require(Shared.VehicleMotion).ensure(tank.state)
   local landing=p+Vector3.new(v.X,0,v.Z)*.7
   return Playground.safe(environment.playground,p,5,true)and Playground.safe(environment.playground,landing,5,true)
  end,
  clock=function()return simulationTime end,
  testClock=os.clock,
  autonomyClock=if diagnostics then function()return diagnostics.clock end else nil,
  create=function(id,kind,index,assembly)return createTank(id,nil,kind,index,assembly)end,remove=removeTank,
  respawn=if lab then nil else resetOccupiedTank,
  restoreLoadout=if lab then nil else restorePublicLoadout,
  joinOwned=if lab then nil else function(member,id)
   if playerWorlds and playerWorlds.arenaHost and playerWorlds.arenaHost.active then
    return playerWorlds.arenaHost:takeTank(member.player.UserId)
   end
   if worldSettings and worldSettings.sandboxOwner then
    local userId=member.player.UserId
    local first
    local session=sessions[userId]
    local function populate(index,anchor)
     local kind,assembly=RoyaleConfig.loadout(index)
     local position,yaw=findSpawn({kind=kind,assembly=assembly,spawnIndex=index,characterUserId=userId,sandboxAnchor=anchor})
     if not position then return end
     local id="sandbox:"..userId..(if first then ":"..index else "")
     local tank=createTank(id,nil,kind,index,assembly,{x=position.X,y=position.Y,z=position.Z,yaw=yaw})
     if not tank then return end
     tank.id=id;tank.sandbox=true;tank.owner=userId;tank.findSpawn=findSpawn
     tank.state.controlEpoch=0
     tank.state.generation=session.generation
     session.generation+=1
     tank.slot={id=id,index=0,epoch=0,generation=tank.state.generation,kind=kind,assembly=assembly,tank=tank}
     tank.tankName=kind;tank.state.tankName=kind
     royale:attachPrompt(tank)
     first=first or tank
    end
    local authored={}
    for index,entry in worldSettings.specificTankStarts or {} do
     local tank=spawnSpecificSandbox(entry,member.player,index)
     table.insert(authored,tank)
     if entry.affiliation=="Player" then
      royale:attachPrompt(tank)
      first=first or tank
     end
    end
    for index,anchor in worldSettings.sandboxStarts do populate(#authored+index,anchor) end
    for _,tank in authored do startSpecificSandbox(tank) end
    if not first and #authored==0 then populate(1) end
    return first,if first then nil else "No safe tank start is currently free."
   end
   return deployOwned(member,id)
  end,
  allowEditorSource=function(tank)
   return not tank.arenaMatchId and network:GetAttribute("PlaygroundBWEnabled")==true
  end,
  onVacated=releaseOwnedRuntime,
  admit=function(player,member)battles[player.UserId]={owner=player.UserId,index=player.UserId,tanks={},multiplayer=true,royale=true,controlRevision=member.revision}end,
  depart=function(player)
   battles[player.UserId]=nil
   for _,tank in pairs(tanks) do
    if (tank.sandbox or tank.ownedTankId) and tank.owner==player.UserId and not tank.occupant then
     if tank.promptConnection then tank.promptConnection:Disconnect() end
     removeTank(tank.id,tank)
    end
   end
  end,
  enterBlocked=function(tank,member)
   local owner=tank.ownedTankId and sessions[tank.owner]
   if owner and owner.configuring then return "The owner is saving this tank. Try again shortly." end
   local class=Components.get(tank.state).Chassis.VisualClass
   if studio and trainingLoadout and not tank.ownedTankId then return end
   local session=sessions[member.player.UserId]
   local record=session and session.appearance and session.appearance.record or {}
   if not Progression.allowed(record,class) then return "Unlock "..class.." through gameplay before entering this tank." end
  end,
  restoreOperatorLoadout=function(member,tank)
   local saved=member.trainingLoadouts and member.trainingLoadouts[tank]
   if not saved then return false end
   applyPublicLoadout(tank,saved.kind,saved.assembly,Hardware.copy(saved.hardware))
   if saved.paint then
    tank.temporaryPaint={original=tank.state.paint}
    tank.state.paint=saved.paint
   end
   return true
  end,
  select=function(player,tank,member,preserveHardware)
   local battle=battles[player.UserId];battle.tanks={};battle.selected=if tank then tank.id else nil;battle.controlRevision=member.revision
   if tank then
    battle.tanks[tank.id]=tank
    if not tank.sandbox and not tank.ownedTankId and not preserveHardware and not isLab and tank.state.controlMode=="Manual" then
     local applied=member.trainingLoadouts and member.trainingLoadouts[tank]
     if applied and applied.assembly==tank.assembly then
      tank.hardware=Hardware.copy(applied.hardware)
      tank.manualSensors=nil;tank.state.scanManual=nil
      BWController.applyHardware(tank)
     else applyGarageConfiguration(player,tank) end
    end
   end
  end,
  notify=function(player,reading)royaleControl:FireClient(player,reading)end,
 })
 if playerWorlds and not isLab then
  require(script.ArenaEditorTestIntegration).install({
   worlds=playerWorlds,players=Players,royale=royale,sessions=sessions,tanks=tanks,settlement=settlement,
   battlefieldAvailable=function() return not normalArena and next(battles)==nil end,
   installWorld=installPlayerWorld,restoreWorld=restoreTrainingGrounds,resolveOwned=resolveOwnedConfiguration,
   spawnTank=createTank,removeTank=removeTank,
   resetRaceWorld=function() if worldObjects then worldObjects:reset() end end,
   spawnClear=function(slot,pose,except) return require(script.ArenaSpawnSafety).clear(slot,pose,worldSettings,worldObjects,tanks,except) end,
   http=game:GetService("HttpService"),
   distributed=not RunService:IsStudio(),
   reconnectTimeout=math.clamp(tonumber(studioConfiguration and studioConfiguration:GetAttribute("ArenaReconnectTimeout")) or 60,10,180),
   queuePoll=math.clamp(tonumber(studioConfiguration and studioConfiguration:GetAttribute("ArenaQueuePoll")) or 2,2,15),
   queueCapacity=math.floor(math.clamp(tonumber(studioConfiguration and studioConfiguration:GetAttribute("ArenaQueueCapacity")) or 40,2,40)),
   admissionTimeout=math.clamp(tonumber(studioConfiguration and studioConfiguration:GetAttribute("ArenaAdmissionTimeout")) or 30,5,120),
  })
  if game.BindToClose then game:BindToClose(function()
   if playerWorlds.arenaPublic then playerWorlds.arenaPublic:shutdown() end
   playerWorlds.arenaPrivate:shutdown()
   if playerWorlds.arenaCoordinator then playerWorlds.arenaCoordinator:shutdown() end
  end) end
 end
 for _,player in Players:GetPlayers()do royale:register(player)end
 Players.CharacterAutoLoads=true
 for _,player in Players:GetPlayers()do
  if not player.Character then task.spawn(function()
   if sessions[player.UserId] and not player.Character then
    local ok,reason=pcall(player.LoadCharacterAsync,player)
    if not ok then warn("BattleWorks character spawn failed: "..tostring(reason))end
   end
  end)end
 end
 royaleControl.OnServerEvent:Connect(function(player,...)royale:request(player,...)end)
 if courseAction then
  courseAction.OnServerEvent:Connect(function(player,action,id,epoch)
   if not course then return end
   local tank=royale:controlled(player,id,epoch)
   if not tank or not tank.course or tank.state.controlMode~="Manual" or (action~="Restart" and action~="Return") then return end
   if simulationTime<(tank.courseActionAt or 0) then return end
   tank.courseActionAt=simulationTime+1
   local run=tank.course
   if action=="Return" then tank.course=nil end
   if resetOccupiedTank(tank,player) then
    royale:seatReplacement(royale.members[player.UserId],tank,if action=="Return" then "Returned to the Playground." else "Course restarted.")
   else tank.course=run end
  end)
 end
 local teleport=if not studio then game:GetService("TeleportService") else nil
 if teleport then
  teleport.TeleportInitFailed:Connect(function(player,_,message)
   local session=sessions[player.UserId]
   if session and session.labTravel then session.labTravel=nil;labTravel:FireClient(player,message)end
  end)
 end
 labTravel.OnServerEvent:Connect(function(player,action)
  local session=sessions[player.UserId]
  if not session or Players:GetPlayerByUserId(player.UserId)~=player or session.labTravel
   or action~=(if lab then "Return" else "Enter") then return end
  if not teleport then
   labTravel:FireClient(player,if lab then "In Studio, restart Play with GameMode set to BattleRoyale." else "In Studio, restart Play with GameMode set to InnovationLab.")
   return
  end
  session.labTravel=true
  local ok=pcall(function()
   local options=Instance.new("TeleportOptions")
   if lab then options.ForcePublicServer=true
   else
    options.ReservedServerId=game:GetService("HttpService"):GenerateGUID(false)
    options:SetTeleportData({mode="InnovationLab",owner=player.UserId})
   end
   teleport:TeleportAsync(game.PlaceId,{player},options)
  end)
  if not ok then session.labTravel=nil;labTravel:FireClient(player,"Travel failed. Try again.") end
 end)
 royaleSprint.OnServerEvent:Connect(function(player,enabled,revision)royale:sprint(player,enabled,revision)end)
 if bwExecution then
  bwExecution.OnServerEvent:Connect(function(player,enabled)
   if not RunService:IsStudio() or Players:GetPlayerByUserId(player.UserId)~=player
    or type(enabled)~="boolean" or enabled==diagnostics.enabled then return end
   diagnostics.enabled=enabled
   diagnostics:reset(os.clock())
   if not enabled then
    for _,tank in tanks do
     if tank.state.controlMode=="Auto" then BWController.suspendInputs(tank) end
    end
   end
   bwExecution:SetAttribute("Enabled",enabled)
  end)
 end
end
local layout=if isLab then "InnovationLab"elseif environment.playground and environment.playground.provingGround then "ProvingGround"elseif worldSettings or singleModelWorld then "AuthoredWorld"elseif environment.playground then "LegacyPlayground"else "ClassicArena"
local publicCount,autoCount=0,0
for _,tank in tanks do if tank.public then publicCount+=1;if tank.state.controlMode=="Auto"then autoCount+=1 end end end
arena:SetAttribute("BuildRevision",RoyaleConfig.Revision);arena:SetAttribute("StartupLayout",layout)
arena:SetAttribute("StartupPublicTanks",publicCount);arena:SetAttribute("StartupAutoTanks",autoCount)
print(string.format("[BattleWorks ready] revision=%s mode=%s layout=%s world=%s size=%dx%d publicTanks=%d autoTanks=%d",RoyaleConfig.Revision,gameMode,layout,tostring(arena:GetAttribute("WorldId")or"default"),mapSize.X,mapSize.Y,publicCount,autoCount))
startup("arena and battle services ready")
if studio and assetCatalog then assetCatalog:report("gameplay") end
local function platformTerrainBlocked(state,body,stats)
 return Simulation.platformTerrainBlocked(state,body,environment,stats)
end
local function soundGroundHeight(point)
 if math.abs(point.X)>mapSize.X/2 or math.abs(point.Z)>mapSize.Y/2 then return nil end
 return Environment.terrainHeight(environment,point)
end
local function platformUnder(body,stats)
 local state=body.state
 local height,_,_,_,_,_,platform=Environment.pose(environment,state.position,state.yaw,Components.get(state).Chassis,stats)
 return if math.abs(state.position.Y-height-(state.groundPlaneY or 0))<.05 then platform else nil
end
local function regenerationBlocked(record)
 for _,tank in tanks do
  local state=tank.state
  if state.health<=0 or state.waitingForSpawn or state.publicRetired then continue end
  local radius=Components.get(state).Chassis.Radius
  for _,body in record.bodies do
   if WorldSettings.blocked(state.position,body,radius) then return true end
  end
 end
 return false
end
local accumulator, snapshotClock = 0, 0
RunService.Heartbeat:Connect(function(dt)
 local detailMetrics=if diagnostics then diagnostics:newDetails() else nil
 if settlement then settlement:tick(os.time()) end
 if playerWorlds and playerWorlds.arenaTests then playerWorlds.arenaTests:step(math.min(dt,.1),detailMetrics) end
 if playerWorlds and playerWorlds.arenaPrivate then playerWorlds.arenaPrivate:step() end
 if playerWorlds and playerWorlds.arenaPublic then playerWorlds.arenaPublic:step() end
 if playerWorlds and playerWorlds.arenaCoordinator then playerWorlds.arenaCoordinator:tick() end
 -- A temporary editor playtest keeps its existing lifecycle until the
 -- shared Training Grounds world is restored.
 if royale and not normalArena and not royale:simulationActive() then
  accumulator,snapshotClock=0,0
  return
 end
	profileBegin("BattleWorks.ServerHeartbeat")
 local waitingForTest=playerWorlds and playerWorlds.arenaHost and playerWorlds.arenaHost.active
 if waitingForTest then
  local match=playerWorlds.arenaTests.matches[waitingForTest.config.id]
  waitingForTest=match and (match.state~="Active" or match.pendingTestOutcome~=nil)
 end
 if waitingForTest then accumulator=0 else accumulator += math.min(dt, 0.1) end
	local buffered,steps=accumulator,0
	while accumulator >= Config.Step do
		profileBegin("BattleWorks.FixedStep")
		accumulator -= Config.Step
		steps+=1
		local now = os.clock()
        local paused=diagnostics~=nil and not diagnostics.enabled and not (playerWorlds and playerWorlds.arenaHost and playerWorlds.arenaHost.active)
        local bwTime=0
        if diagnostics then diagnostics.scan=0 end
  if worldObjects then
   worldObjects:stepRegeneration(Config.Step,regenerationBlocked,function(record)
    local active=playerWorlds and playerWorlds.arenaHost and playerWorlds.arenaHost.active
    if active and playerWorlds.arenaTests then
     playerWorlds.arenaTests:queueEvent(active.config.id,"AssetRestored",nil,{assetId=record.id,health=record.health})
    end
   end)
  end
  if royale then royale:step(paused)end
		local targetClock=if royale and not isLab and not normalArena then simulationTime else now
		for p, target in targets do PracticeTargets.update(p, target, targetClock, tanks) end
		for id, tank in tanks do
			if not tank.public and tank.respawnAt and simulationTime>=tank.respawnAt then
                if not Battle.resetTank(tank,mapSize,battles[tank.owner].index,"Respawned.") then tank.respawnAt=simulationTime+1
                elseif tank.specificStart then startSpecificSandbox(tank) end
            end
            DamageEffects.step(tank.effects,tank.state,Config.Step)
            local visual=tank.state.scanVisual
			if visual then visual.remaining=math.max(0,visual.remaining-Config.Step); if visual.remaining==0 then tank.state.scanVisual=nil end end
            for key,event in tank.state.scanBW or {} do
                event.remaining=math.max(0,event.remaining-Config.Step)
                if event.remaining==0 then tank.state.scanBW[key]=nil end
            end
            if tank.state.scanBW and next(tank.state.scanBW)==nil then tank.state.scanBW=nil end
   if tank.arenaMatchId and playerWorlds and playerWorlds.arenaTests then tank.raceInfo=playerWorlds.arenaTests:raceInfo(tank) end
			local command
			if tank.state.health<=0 or (tank.arenaTestPossessable and not tank.occupant and not tank.arenaTestBunny) then
				command=Command.neutral()
   elseif tank.arenaManualOverride then
    command=nil
			elseif paused and tank.state.controlMode=="Auto" then
				command=tank.command -- Neutralized on pause or when Auto started.
			elseif diagnostics and BWController.running(tank) then
				local started,scanBefore=os.clock(),diagnostics.scan
				command=BWController.input(tank,Config.Step)
				bwTime+=math.max(0,os.clock()-started-(diagnostics.scan-scanBefore))
			else
				command=BWController.input(tank,Config.Step)
			end
			command=command or (if now - tank.lastInput <= Config.InputTimeout then tank.command else Command.neutral())
   local arenaSessions=tank.arenaMatchId and playerWorlds and playerWorlds.arenaTests
   if arenaSessions then
    tank.raceLocked=not arenaSessions:raceInput(tank,command)
    if tank.raceLocked then command=Command.neutral() end
   end
   if tank.arenaAutoOnly and not BWController.running(tank) then command=Command.neutral() end
   if tank.arenaMatchId and command.fire and not playerWorlds.arenaTests:canFire(tank) then
    command=table.clone(command);command.fire=false
   end
			tank.tickCommand=command
			local trigger = command.fire and not tank.requireFireRelease and not tank.state.configurationZone
			tank.rattlerShot = RattlerWeapon.step(tank.rattler,Components.get(tank.state).Weapon.Operation=="Heat" and tank.state.health > 0,trigger,Config.Step,tank.state.weaponPerformance)
			tank.state.firing = Components.get(tank.state).Weapon.Operation=="Heat" and tank.rattler.firing
			tank.state.heat = tank.rattler.heat; tank.state.weaponCooldown = tank.rattler.cooldown
		end
		-- BW gets first use of the shared query budget. Manual sweeps run only for
		-- the selected living tank without an active program, never into BW output.
		for id,tank in tanks do
			local battle=battles[tank.occupant or tank.owner]
			ManualScanner.step(tank,battle and battle.selected==id and (tank.arenaManualOverride or not BWController.running(tank)),simulationTime,Config.Step,
				function(angle)
                    local sensor=math.floor((angle%360+22.5)/45)%8*45
                    local hardware=tank.hardware.devices["sensor"..sensor]
                    if not hardware or hardware.allocation<=0 then return nil end
                    return executeScan(tank,angle,hardware)
                end,
				function(angle,observation) publishScan(tank,angle,observation,true) end)
		end
		-- All BW observations precede movement, so every hitbox/state corresponds
		-- to the same completed simulation timestamp, regardless of table order.
        local physicsStarted=if diagnostics then os.clock() else 0
        profileBegin("BattleWorks.TankSimulation")
        local contactBodies={}
        local tankProcessingTimes={}
        local effects=worldObjects and worldObjects.contactRuntime
        local arenaTests=playerWorlds and playerWorlds.arenaTests
        if effects then effects:begin() end
        local contactStats=if diagnostics then {accumulate=true} else nil
        local movementDiagnosticsEnabled=MovementDiagnostics.enabled(studio,workspace:GetAttribute("BattleWorksMovementDiagnostics"))
        local contactObstacles=table.clone(VehicleContacts.obstacles(environment,mapSize,nil,contactStats))
        if worldObjects and detailMetrics then detailMetrics.staticObstacleBodies+=worldObjects:spatialBodyCount() end
        for p,target in targets do
            if target.health>0 then table.insert(contactObstacles,VehicleContacts.box(target.collisionId,p.Position,p.Size.X/2,p.Size.Z/2,-p.Size.Y/2,p.Size.Y/2)) end
        end
		for id,tank in tanks do
			local command=tank.tickCommand
			tank.state.groundPlaneY=floor.Position.Y+floor.Size.Y/2
            if not tank.raceLocked and not tank.state.waitingForSpawn and not tank.state.publicRetired then
                MovementDiagnostics.begin(tank.state,id,movementDiagnosticsEnabled)
                local tankStarted=if diagnostics then os.clock() else nil
                local beforeContactVelocity=effects and tank.state.linearVelocity
                local platform=Simulation.step(tank.state, command, Config.Step, mapSize, environment,true,detailMetrics)
                if diagnostics then tankProcessingTimes[id]=os.clock()-tankStarted end
                local body=VehicleContacts.body(id,tank.state,Components.get(tank.state).Chassis)
                body.platform=platform
                local rules=tank.arenaMatchId and arenaTests and arenaTests:gameplayRules(tank.arenaMatchId)
                body.arenaRules=rules
                body.ignoreVehicles=rules and rules.raceEnabled and rules.raceTankContact==false
                body.vehicleDamage=rules and rules.collisionDamage==true
                if effects or body.vehicleDamage or (worldObjects and worldObjects.hasImpactAssets) then
                 body.observeContact=require(script.AssetContactRuntime).observe
                 if effects then
                  local current=tank.state.linearVelocity
                  body.effectStartVelocity=Vector3.new(current.X,(beforeContactVelocity or current).Y,current.Z)
                 end
                end
                if worldObjects and worldObjects.sounds then body.soundSource=tank.hitbox end
                if studio and (tank.occupant or not tank.public) then
                 body.trackContacts=true
                 tank.state.motionDebugThrottle=command.throttle
                end
                body.ignoreConfigurationZones=tank.state.controlMode=="Parked" or (tank.occupant~=nil and tank.state.controlMode=="Manual" and not BWController.running(tank))
                table.insert(contactBodies,body)
            end
        end
        local solverStarted=if diagnostics then os.clock() else 0
        profileBegin("BattleWorks.VehicleContacts")
        if worldObjects and #worldObjects.moving>0 then
         worldObjects:solveContacts(contactBodies,contactObstacles,Config.Step,platformTerrainBlocked,platformUnder,contactStats,true)
        else
         VehicleContacts.solve(contactBodies,contactObstacles,Config.Step,contactStats,nil,nil,worldObjects)
        end
        profileEnd()
        if detailMetrics and contactStats then
         diagnostics:addContactStats(detailMetrics,contactStats)
        end
        local solverTime=if diagnostics then os.clock()-solverStarted else 0
        for _,record in contactBodies do
            local tankStarted=if diagnostics then os.clock() else nil
            local tank=tanks[record.id]
            Simulation.reconcileGround(tank.state,environment,record.carryVelocity~=nil,detailMetrics)
            local movementReport=MovementDiagnostics.finish(tank.state,tank.state.position,record.carryVelocity,Config.Step)
            if movementReport and MovementDiagnostics.shouldReport(tank.state,movementReport,os.clock(),1) then
             warn(MovementDiagnostics.format(movementReport))
            end
            local drowned=Simulation.stepDeepWater(tank.state,environment.terrainSettings,Config.Step,environment)
            -- Authored worlds are walled. This catches tanks that escape the wall solver.
            local outside=tank.arenaMatchId and (math.abs(tank.state.position.X)>mapSize.X/2+1 or math.abs(tank.state.position.Z)>mapSize.Y/2+1)
            local hazard=if outside then "World boundary" elseif drowned then "Deep water" else nil
            local tests=arenaTests
            local rules=record.arenaRules
            if tests and tank.arenaMatchId then
             tests:scoringZones(tank,tank.state.motionStepStart,tank.state.position,simulationTime,detailMetrics)
            end
            local checkpointReset=false
            local function contactDamage(amount,source,point)
             if amount<=0 or tank.state.health<=0 then return end
             local battle=if tank.public then royale and royale.battle else battles[tank.owner]
             local before=tank.state.health
             if battle and Battle.environmentDamage(battle,tank,amount,point) then
              if tank.arenaMatchId and tests then
               tests:queueEvent(tank.arenaMatchId,"TankDamaged",tank.arenaParticipant,{
                life=tank.arenaLife,damage=before-tank.state.health,targetTeam=tank.arenaTeam,source=source,cause="Environment",
               })
              end
              if tank.state.health<=0 then
               if tank.public then
                local collapse=if tests and tank.supportLoss then tests:supportCause(tank,simulationTime,false) else nil
                royale:destroyed(tank,if tank.arenaMatchId then {source=source,collapse=collapse} else nil,nil,"Environment")
               elseif multiplayer or tank.sandbox then tank.respawnAt=simulationTime+3 end
              end
             end
            end
            local environmentAllowed=not tank.arenaMatchId or (tests and tests:environmentDamage(tank))
            if tests and tank.arenaMatchId then
             tests:applyScoringZoneEffects(tank,record,simulationTime,Config.Step,function(runtime,asset,hit,began,damage)
              local config=asset.config
              if began then runtime:feedback(asset,hit.point,Debris) end
              if (began or (config.points>0 and (config.scoreFrequency=="Attempt" or config.scoreFrequency=="Cooldown")))
               and (config.points>0 or config.checkpointReset) then
               tests:queueEvent(tank.arenaMatchId,"AssetContacted",tank.arenaParticipant,{assetId=asset.id,began=began,life=tank.arenaLife})
              end
              if began and config.checkpointReset then checkpointReset=true end
              contactDamage(damage,asset.id,hit.point)
             end,environmentAllowed,detailMetrics)
            end
            if worldObjects and worldObjects.hasImpactAssets and rules and worldObjects.matchId==tank.arenaMatchId then
             local source={matchId=tank.arenaMatchId,participant=tank.arenaParticipant,team=tank.arenaTeam,source="Collision"}
             tank.nextAssetImpact=tank.nextAssetImpact or {}
             for id,impact in record.effectHits or {} do
              local asset=worldObjects.records[id]
              if not asset or not table.find(asset.durability.sources or {},"Collision") or impact.speed<=18
               or simulationTime<(tank.nextAssetImpact[id] or 0) then continue end
              tank.nextAssetImpact[id]=simulationTime+.4
              local target,before,after,removed,collapsed,rejected=worldObjects:impact({Instance=asset.proxy},(impact.speed-18)*.75,nil,"Collision",
               function()return tests:canDamageAsset(source,id,"Collision")end)
              if target then
               reportAssetDamage(tests,source,target,before,after,removed)
               for _,section in collapsed or {} do reportAssetDamage(tests,source,section.record,section.before,0,true,section.parent) end
              elseif rejected then tests:queueEvent(source.matchId,"DamageRejected",source.participant,{assetId=id,reason=rejected,source="Collision"}) end
             end
            end
            if effects and tank.state.health>0 and (not tank.arenaMatchId or rules) then
             effects:step(record,tank.arenaTeam,simulationTime,Config.Step,function(asset,hit,began,damage)
              local config=asset.config
              if began then effects:feedback(asset,hit.point,Debris) end
              if rules and (began or (config.points>0 and (config.scoreFrequency=="Attempt" or config.scoreFrequency=="Cooldown"))) and
               (config.points>0 or config.checkpointReset) then
               tests:queueEvent(tank.arenaMatchId,"AssetContacted",tank.arenaParticipant,{
                assetId=asset.id,began=began,life=tank.arenaLife,
               })
              end
              if began and config.checkpointReset then checkpointReset=true end
              contactDamage(damage,asset.id,hit.point)
             end,environmentAllowed)
            end
            local collisionAttacker=record.collisionTarget and tanks[record.collisionTarget]
            if record.vehicleDamage and collisionAttacker and tests:collisionDamage(collisionAttacker,tank)
             and (record.collisionSpeed or 0)>18 and simulationTime>=(tank.nextCollisionDamage or 0) then
             tank.nextCollisionDamage=simulationTime+.4
             contactDamage(math.min(50,(record.collisionSpeed-18)*.75),"Vehicle collision",tank.state.position)
            end
            local collapse=if tank.supportLoss and tests then tests:supportCause(tank,simulationTime,outside) else nil
            if outside and tests then tests:queueEvent(tank.arenaMatchId,"CheckpointProgressReset",tank.arenaParticipant,{reason="Outside"}) end
            if hazard and (outside or environmentAllowed) then
                local battle=if tank.public then royale.battle else battles[tank.owner]
                local beforeHealth=tank.state.health
                if battle and Battle.environmentDamage(battle,tank) then
                    if tank.arenaMatchId and playerWorlds and playerWorlds.arenaTests then
                     playerWorlds.arenaTests:queueEvent(tank.arenaMatchId,"TankDamaged",tank.arenaParticipant,{
                      life=tank.arenaLife,damage=beforeHealth,targetTeam=tank.arenaTeam,source=hazard,cause="Environment",
                     })
                    end
                    if tank.public then royale:destroyed(tank,if tank.arenaMatchId then {source=hazard,collapse=collapse} else nil,nil,"Environment")
                    elseif multiplayer or tank.sandbox then tank.respawnAt=simulationTime+3 end
                end
            end
            if tests and tank.arenaMatchId and not checkpointReset and not outside then
             tests:checkpoints(tank,tank.state.motionStepStart,tank.state.position)
            end
            MovementTelemetry.update(tank.state,tank.state.motionStepStart,Config.Step)
            tank.hitbox.CFrame=Simulation.hitboxFrame(tank.state)
            tank.hitbox.CanQuery=tank.state.health>0
            if (environment.configurationZones or (environment.playground and environment.playground.configurationZones)) then syncConfigurationZone(tank) end
            if diagnostics then
             tankProcessingTimes[record.id]=(tankProcessingTimes[record.id] or 0)+os.clock()-tankStarted
            end
        end
        if detailMetrics then
         for _,elapsed in tankProcessingTimes do
          detailMetrics.tankPhysicsSteps+=1
          detailMetrics.tankPhysicsSeconds+=elapsed
          detailMetrics.tankPhysicsMaxSeconds=math.max(detailMetrics.tankPhysicsMaxSeconds,elapsed)
         end
        end
        if worldObjects and worldObjects.sounds then worldObjects.sounds:step(contactBodies,Config.Step,worldObjects.moving,soundGroundHeight) end
        profileEnd()
        local projectileStarted=if diagnostics then os.clock() else 0
        profileBegin("BattleWorks.Projectiles")
  if course then
   local gauntlet,rangeActive=false,false
   for _,tank in tanks do
    if tank.occupant and tank.state.health>0 then
     local state=tank.state
     if not tank.course and state.controlMode=="Manual" and state.configurationZone=="course:start" then course:begin(tank,simulationTime) end
     if tank.course then
      if not Playground.inCourse(environment.playground,state.position,2) and tank.course.phase~="Complete"
       and (environment.playground.authored or Playground.safe(environment.playground,state.position,1,true)) then
       tank.course=nil;state.course=nil
      else
       local run=tank.course
       if settlement and not (worldSettings and worldSettings.trainingPreview) and not run.rewardPolicy then
        run.rewardPolicy=RewardPolicy.pin("Training","ProvingGrounds",true)
        run.rewardUser=tank.occupant;run.rewardEpoch=state.controlEpoch
        if run.rewardPolicy.enabled then run.settlementId="t_"..game:GetService("HttpService"):GenerateGUID(false) end
       end
       local completed=run.finished
       course:advance(tank,simulationTime);course:publish(tank,simulationTime)
       if run.rewardPolicy and not completed and run.finished then
        local eligible=run.rewardUser==tank.occupant and run.rewardEpoch==state.controlEpoch
        local plan=RewardPolicy.plan({id=run.settlementId,rewardPolicy=run.rewardPolicy,participants={{id="driver",userId=tank.occupant}}},
         {success=true,cancelled=not eligible,authoritativeDuration=run.finished,scores={},goals={{status="Complete",kind="Everyone"}}},
         {driver={connected=true,active=run.finished,actions=run.hits+run.nextGate-1,opponents=0,destructions=0,defeats=0}},os.time())
        state.course.reward=plan.views[tostring(tank.occupant)]
        if run.settlementId then settlement:offer(plan) end
       end
       local reward=state.course.reward
       if run.settlementId and reward and reward.status=="Pending" and not run.rewardReading
        and simulationTime>=(run.nextRewardRead or 0) then
        run.rewardReading=true;run.nextRewardRead=simulationTime+5
        task.spawn(function()
         local ok,views=pcall(settlement.result,settlement,run.settlementId)
         if ok and views and tank.course==run and tank.state==state and state.course then
          state.course.reward=views[tostring(run.rewardUser)] or state.course.reward
         end
         run.rewardReading=false
        end)
       end
       gauntlet=gauntlet or tank.course.phase=="Bullet Gauntlet"
       rangeActive=rangeActive or tank.course.phase=="Moving Target Range"
      end
     end
    end
   end
   if not gauntlet and course.nextVolley~=0 then removeOwnedShells("course:emitters") end
   course:step(simulationTime,fireGauntlet,gauntlet,rangeActive)
  end
		updateShells(targetClock)
  if arenaTests then
   arenaTests:occupancy(tanks,Config.Step,simulationTime,detailMetrics)
   arenaTests:observeAssets(tanks,worldObjects,simulationTime)
  end
		for id, tank in tanks do
			if tank.state.configurationZone or (paused and tank.state.controlMode=="Auto") then continue end
			local command = tank.tickCommand or Command.neutral()
			if Components.get(tank.state).Weapon.Operation=="Heat" then
				if tank.rattlerShot and tank.state.health > 0 then
					local origin,direction = Simulation.shotPose(tank.state)
					tank.state.weaponActivationSerial=(tank.state.weaponActivationSerial or 0)+1
					local shell=launchShell(id,tank,origin,direction,true)
					if not shell then continue end
					TurretRecoil.kick(tank.state,tank.rattler)
					RattlerRecoil.kick(tank.state,tank.rattler.heat,direction)
					tank.hitbox.CFrame=Simulation.hitboxFrame(tank.state)
					shot:FireAllClients(id,shell.position,direction,tank.state.tankType,tank.state.generation,
						{serial=tank.state.flightShotSerial,roll=tank.state.flightRoll},tank.state.weaponId)
				end
				continue
			end
			if tank.requireFireRelease then command = Command.neutral() end
			if tank.pendingShot then
				local done, origin, direction = WeaponWindup.step(tank.pendingShot, tank.state, Config.Step)
				if done then
					tank.pendingShot = nil
					if origin then
						if launchShell(id,tank,origin,direction) then TurretRecoil.kick(tank.state,tank.boomerAim) end
					end
				end
			end
			if not tank.pendingShot then
				tank.pendingShot = WeaponWindup.begin(tank.state, command)
				if tank.pendingShot then
					tank.state.weaponActivationSerial=(tank.state.weaponActivationSerial or 0)+1
					prepareShot:FireAllClients(id,tank.state.tankType,tank.state.generation,tank.state.weaponId,tank.pendingShot.remaining)
				end
			end
			tank.state.weaponPreparationRemaining=tank.pendingShot and tank.pendingShot.remaining
		end

        profileEnd()
		if arenaTests then arenaTests:flushEvents(detailMetrics) end
		simulationTime+=Config.Step
		if diagnostics then
			if not paused then diagnostics.clock+=Config.Step end
			local finished=os.clock()
			diagnostics:record(finished,bwTime,diagnostics.scan,projectileStarted-physicsStarted,solverTime,finished-projectileStarted,finished-now)
		end
		profileEnd()
	end
	snapshotClock += dt
	if snapshotClock >= Config.SnapshotInterval then
		profileBegin("BattleWorks.Snapshot")
		snapshotClock %= Config.SnapshotInterval
		local states = {}
  local arenaTests=playerWorlds and playerWorlds.arenaTests
		for id, tank in tanks do
   if tank.assembly then
    if tank.renderAssemblySource~=tank.assembly then
     tank.renderAssemblySource=tank.assembly
     tank.renderAssembly=Components.encodeAssembly(tank.assembly)
    end
    tank.state.assembly=tank.renderAssembly
   end
   if arenaTests then
    tank.state.arenaTeam,tank.state.arenaTeamName=arenaTests:teamIdentity(tank)
   else
    tank.state.arenaTeam,tank.state.arenaTeamName=nil,nil
   end
   states[tostring(id)]=tank.state
  end
		for owner,battle in battles do
            local player=Players:GetPlayerByUserId(owner)
            if player then
                for id,tank in battle.tanks do
                    if simulationTime-(tank.lastDiagnostics or -math.huge)>=0.2 then
                        tank.lastDiagnostics=simulationTime
                        local source=if tank.state.bwProgramKind=="Player" then tank.bwSource
                         elseif tank.occupantBWSource then tank.occupantBWSource
                         elseif tank.personality then tank.personality.source else tank.bwSource
                        local kind=if tank.personality and tank.state.bwProgramKind~="Player" and not tank.occupantBWSource then "Personality" else "Player"
                        local previous=tank.sourceDelivery
                        local delivery
                        if source and(not previous or previous.player~=owner or previous.epoch~=tank.state.controlEpoch or previous.generation~=tank.state.generation or previous.serial~=tank.state.bwProgramSerial or previous.text~=source or previous.kind~=kind)then
                         delivery={text=source,kind=kind,name=if kind=="Personality"then tank.personality.name else "Editor program",programSerial=tank.state.bwProgramSerial or 0}
                         local assigned=tank.assignedProgram
                         if assigned and tank.owner==owner and source==tank.ownedSource then
                          delivery.name=assigned.name
                          delivery.program={id=assigned.id,name=assigned.name,revision=assigned.revision}
                         end
                         tank.sourceDelivery={player=owner,epoch=tank.state.controlEpoch,generation=tank.state.generation,serial=tank.state.bwProgramSerial,text=source,kind=kind}
                        end
                        local direction=if tank.arenaMatchId and playerWorlds and playerWorlds.arenaTests
                         then playerWorlds.arenaTests:objectiveDirection(tank) else nil
                        bwRuntimeState:FireClient(player,id,{source=delivery,objectiveDirection=direction,generation=tank.state.generation,requestId=tank.bwRunRequestId or 0,configuration=Hardware.copy(tank.hardware or Hardware.forTank(tank.state)),runtime=if tank.bw then tank.bw:diagnostics() else nil,controlEpoch=tank.state.controlEpoch})
                    end
                end
            end
        end
        local battleStates={}
		for owner,battle in battles do battleStates[tostring(owner)]={selected=battle.selected,winner=battle.winner,multiplayer=battle.multiplayer,royale=battle.royale,controlRevision=battle.controlRevision,sandbox=worldSettings and worldSettings.sandboxOwner==owner,score=if royale then royale.scores[owner] else nil} end
		snapshot:FireAllClients(states,battleStates,if royale then royale.scoreRevision else nil,if royale then royale.tankScores else nil)
		profileEnd()
	end
	if diagnostics then
		local now=os.clock()
		diagnostics:heartbeat(now,steps,buffered,accumulator,math.max(0,dt-0.1))
		if worldObjects then worldObjects:drainSpatialStats(detailMetrics) end
		diagnostics:recordDetails(now,detailMetrics)
		diagnostics:report(now,tanks)
	end
	profileEnd()
end)
