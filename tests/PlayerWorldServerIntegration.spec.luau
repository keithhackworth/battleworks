local arena=workspace:FindFirstChild("Arena")
local worlds=network:FindFirstChild("PlayerWorlds")
check(worlds and worlds.OnServerInvoke,"production server exposes saved-world service")
check(not game.ReplicatedStorage:FindFirstChild("BattleWorksEditorAssets"),"normal startup leaves editor-only templates unpublished")
local doc=require("WorldEditorDocument").fresh();doc.id="players_forest"
local H=require("WorldHeightfield")
doc.settings.terrain=H.new(230,230)
H.brush(doc.settings.terrain,230,230,Vector3.new(-27,0,34.5),"Raise",20,7,1,0,1)
H.brush(doc.settings.terrain,230,230,Vector3.new(45,0,-35),"Lower",22,12,1,0,1)
doc.settings.terrain.water=table.create(doc.settings.terrain.columns*doc.settings.terrain.rows,0)
doc.settings.terrain.water[1]=H.WaterOffset+20
doc.settings.terrain.water[2]=H.WaterOffset+21
do
 local field=doc.settings.terrain
 local startX,startZ=H.cell(field,230,230,8,24)
 local endX,endZ=H.cell(field,230,230,24,48)
 for z=startZ,endZ do for x=startX,endX do
  field.water[z*field.columns+x+1]=H.WaterOffset+32
 end end
end
local _,paintLimited=H.mark(doc.settings.terrain,230,230,Vector3.zero,100,0xABC123)
check(not paintLimited,"a full large brush fits in the saved-world draft")
local savedHeights=table.concat(doc.settings.terrain.heights,",")
doc.spawns={{id="start_1",slot=1,position={-45,0,34.5},heading=90},{id="start_2",slot=2,position={45,0,34.5},heading=270},{id="start_3",slot=3,position={-70,0,-70},heading=0},{id="start_4",slot=4,position={70,0,-70},heading=0},{id="start_5",slot=5,position={0,0,80},heading=0}}
doc.objects={{id="wall_1",type="builtin.block",asset="Builtin/BW_block",position={0,0,34.5},rotation={0,0,0},scale=1,stretch={1.25,.8,1.5},bounds={.01,.01,.01},solid=true,destructible=true,hp=75}}
doc.objects[2]={id="ramp_1",type="builtin.bridge",asset="Builtin/BW_bridge",position={0,8,-50},rotation={15,25,-5},scale=1,bounds={.01,.01,.01},solid=true,destructible=true,hp=75}
local Shapes=require("WorldShapes")
local tube=Shapes.draft("Circle",{{-5,-5},{5,5}},{171,193,35},1)
doc.objects[3]={id="cylinder_1",type=Shapes.id,asset=Shapes.asset,shape=tube,position={62,5,-42},
 rotation={25,38,65},scale=2,stretch={1.5,7,.5},bounds={10,1,10},solid=true,destructible=false,hp=100}
for _,action in {"ArenaGames","ArenaValidateMode","ArenaSaveMode","ArenaPublishMode","ArenaDisableMode","ArenaArchiveMode","ArenaPublishWorld","ArenaWithdrawWorld"} do
 local denied=worlds.OnServerInvoke(first,action,{actor=1,owner=1})
 check(not denied.ok and denied.message:find("developer permission",1,true),"real RemoteFunction rejects unauthorized "..action)
end
do
 local original=worlds.OnServerInvoke(first,"ArenaPermissions")
 check(original.ok and original.developer==false,"missing allowlist returns an explicit denial through the real remote")
 local ids=Instance.new("StringValue");ids.Name="ArenaDeveloperUserIds";ids.Value=tostring(first.UserId);ids.Parent=config
 local granted=worlds.OnServerInvoke(first,"ArenaPermissions")
 check(granted.ok and granted.developer==true,"the running remote recognizes an allowlist added after the first request")
 local denied=worlds.OnServerInvoke(second,"ArenaPermissions",{actor=first.UserId})
 check(denied.ok and denied.developer==false,"the permission response uses the caller and ignores client actor claims")
 ids.Value=""
 check(worlds.OnServerInvoke(first,"ArenaPermissions").developer==false,"the running remote picks up revoked access")
 ids:Destroy()
end
local result=worlds.OnServerInvoke(first,"Save",{document=doc,revision=0})
check(result.ok and result.temporary and result.document.objects[1].bounds[1]==8,"actual server saves a canonical world in Studio session: "..tostring(result.message))
check(not game.ReplicatedStorage:FindFirstChild("BattleWorksEditorAssets"),"world validation prepares its assets without publishing the editor library")
check(worlds.OnServerInvoke(first,"EditorAssets").ok,"opening the editor can request the template library")
do
 local library=game.ReplicatedStorage:FindFirstChild("BattleWorksEditorAssets")
 check(library and library:GetAttribute("Ready") and worlds.OnServerInvoke(first,"EditorAssets").ok
  and game.ReplicatedStorage:FindFirstChild("BattleWorksEditorAssets")==library,"subsequent editor requests reuse the library")
end
check(arena:GetAttribute("WorldId")=="builder_demo","saving never mutates a running battle")
check(not worlds.OnServerInvoke(second,"Load",doc.id).ok,"production remote scopes saved layouts by player")
check(not worlds.OnServerInvoke(first,"Play",{id=doc.id,revision=1}).ok and arena:GetAttribute("WorldId")=="builder_demo","active battle cannot be replaced")
session.OnServerEvent:Fire(first,"Leave",2);session.OnServerEvent:Fire(second,"Leave",2);advance(61)
local oldScenery=arena:FindFirstChild("WorldScenery")
result=worlds.OnServerInvoke(first,"Play",{id=doc.id,revision=1})
check(result.ok and result.launch,"empty Studio battlefield accepts a validated saved-world launch: "..tostring(result.message))
check(oldScenery.destroyed and arena:GetAttribute("WorldId")==doc.id,"world swaps once after staging succeeds")
check(arena:GetAttribute("MapWidth")==230 and arena:GetAttribute("Weather")=="Normal","simulation and replication use saved world dimensions/weather")
local scenery=arena:FindFirstChild("WorldScenery")
local model=scenery:FindFirstChild("wall_1")
check(#scenery:GetChildren()==3 and model:GetAttribute("Health")==75 and model:GetAttribute("Destructible"),"saved world uses existing authoritative durability registry")
local proxy=model:FindFirstChild("WorldObstacleHitbox")
check(proxy and proxy.CanQuery and (proxy.Size-Vector3.new(10,4,12)).Magnitude<.001,"saved world creates existing projectile/scanner/collision proxy")
local rampModel=scenery:FindFirstChild("ramp_1")
local rampProxy=rampModel:FindFirstChild("WorldObstacleHitbox")
local loaded=worlds.OnServerInvoke(first,"Load",doc.id)
check(loaded.ok and loaded.document.objects[2].position[2]==8 and loaded.document.objects[2].rotation[1]==15 and loaded.document.objects[2].rotation[3]==-5,"save/load preserves elevated pitch/yaw/roll")
check(table.concat(loaded.document.settings.terrain.heights,",")==savedHeights,"server save and reload preserves the sculpted hill and pit exactly")
check(rampProxy.CFrame.Position.Y>8 and math.abs(rampProxy.CFrame.UpVector.Z)>.1,"saved tilted item loads with an elevated oriented collision proxy")
local cylinder=scenery:FindFirstChild("cylinder_1")
local cylinderSpec=loaded.document.objects[3]
check(cylinder and cylinderSpec.scale==2 and cylinderSpec.stretch[2]==7 and cylinderSpec.rotation[3]==65,
 "Save & Play and reopen preserve transformed cylinder dimensions, scale and rotation")
local cylinderParts=cylinder:GetChildren()
check(#cylinderParts>1 and cylinderParts[1].CanQuery and math.abs(cylinderParts[1].Size.X-14)<.001,
 "fitted cylinder display and projectile queries use the same stretched wedges")
check(loaded.document.settings.terrain.markings["49:0"]==0xABC123 and loaded.document.settings.terrain.markings["50:0"]==nil,
 "radius 100 paint survives the authoritative save and reopen")
session.OnServerEvent:Fire(first,"Enter",3);advance(4)
check(snapshots[boomerId] and snapshots[require("LocalBattle").id(first.UserId,"Rattler")] and not snapshots["102"],"saved-world entry preserves owned tank collections without orphaned opponents")
check(math.abs(snapshots[boomerId].position.Z-34.5)<1e-5,"existing tank spawn code consumes saved settings")
command.throttle=1
local peak=snapshots[boomerId].position.Y
for _=1,180 do tick(false);peak=math.max(peak,snapshots[boomerId].position.Y)end
check(peak>2,"tank climbs the saved hill during the production playtest")
check(snapshots[boomerId].position.X< -5,"existing server physics blocks movement through player-authored scenery")
local areas=arena:FindFirstChild("Environment")
local surface=areas:FindFirstChild("AuthoredTerrain")
check(surface and #surface:GetChildren()>0 and not arena:FindFirstChild("Floor").CanQuery,"terrain displaces the flat collision floor")
local wedges=0
local shallow,deep
local paintedParts=0
for _,part in surface:GetChildren() do
 if part.Name=="WorldPaint" then
  check(not part.CanCollide and not part.CanQuery,"loaded paint remains purely cosmetic")
  paintedParts+=1;continue
 end
 if part.Name=="WaterSurface" then
  if not shallow or part.CFrame.Position.Y<shallow.CFrame.Position.Y then shallow=part end
  if not deep or part.CFrame.Position.Y>deep.CFrame.Position.Y then deep=part end
  continue
 end
 check(part.CanCollide and part.CanQuery,"terrain surfaces participate in engine collision and queries")
 if part.Shape==Enum.PartType.Wedge then wedges+=1 end
end
check(paintedParts>0,"Save & Play renders the persisted paint")
check(wedges>0,"raised and lowered ground generate native sloped triangle surfaces")
check(shallow and deep and shallow.CFrame.Position.Y<deep.CFrame.Position.Y and shallow.Color[1]>deep.Color[1],"water darkens as depth increases through the half-hull cutoff")
do
 local env=require("Environment").create(Vector2.new(230,230),"Normal")
 env.terrainSettings=loaded.document.settings
 local tank=Sim.new(Vector3.new(45,0,-35),"Rattler")
 local neutral=require("InputCommand").neutral()
 for _=1,120 do Sim.step(tank,neutral,1/60,Vector2.new(230,230),env) end
 check(tank.position.Y< -4 and math.abs(tank.position.Y-tank.groundHeight)<.05,
  "a tank settles on the saved pit below the old flat floor")
end
for slot=1,5 do
 local area=areas:FindFirstChild("StartingPosition"..slot)
 check(area and area:FindFirstChild("Number"..slot),"playable world retains numbered caution starting markings")
 for _,p in area:GetDescendants() do if p:IsA("BasePart") then check(not p.CanCollide and not p.CanQuery,"live starting markings cannot intercept tanks or bullets") end end
end
session.OnServerEvent:Fire(second,"Enter",3)
local third={UserId=103,Name="PlayerThree"};players.PlayerAdded:Fire(third);session.OnServerEvent:Fire(third,"Enter",1);advance(4)
check(snapshots["103"] and math.abs(snapshots["103"].position.X+70)<1e-5 and math.abs(snapshots["103"].position.Z+70)<1e-5,"third player's first tank starts at numbered area 3")
check(snapshots["103:Rattler"] and (snapshots["103:Rattler"].position-snapshots["103"].position).Magnitude>=12,"additional owned tank uses another bay in the same player's starting area")
do
 local entered
 for _=1,180 do
  time+=1/60;input.OnServerEvent:Fire(second,command,"102");heartbeat:Fire(1/60)
  if snapshots["102"].deepWaterRemaining then entered=snapshots["102"].position.X;break end
 end
 check(entered and snapshots["102"].health>0,"server starts the countdown as the tank drives into deep water")
 for _=1,60 do
  time+=1/60;input.OnServerEvent:Fire(second,command,"102");heartbeat:Fire(1/60)
 end
 check(snapshots["102"].health>0 and snapshots["102"].position.X<entered and snapshots["102"].deepWaterRemaining<3,"tank keeps driving while the server counts down")
 advance(135)
 check(snapshots["102"].health==0,"server destroys a tank that stays in deep water")
end
players.PlayerRemoving:Fire(third);session.OnServerEvent:Fire(second,"Leave",4)
players.PlayerRemoving:Fire(first);advance(4)
check(not snapshots[boomerId] and not snapshots[require("LocalBattle").id(first.UserId,"Rattler")],"disconnect removes every owned tank from saved-world battle")
players.PlayerAdded:Fire(first)
check(#worlds.OnServerInvoke(first,"List").worlds==0,"Studio session saves cleaned when their owner disconnects")
do
 local sandbox=require("WorldEditorDocument").editorFresh()
 sandbox.id="bridge_sandbox"
 local function block(id,x,y,z)
  return {id=id,type="builtin.block",asset="Builtin/BW_block",position={x,y,z},rotation={0,0,0},scale=1,
   bounds={8,5,8},solid=true,destructible=false,hp=100}
 end
 local left,right,bridge=block("left_platform",-32,12,-10),block("right_platform",32,12,-10),block("deck",0,12,-10)
 left.scale=4;right.scale=4;bridge.scale=4;bridge.destructible=true;bridge.hp=25;bridge.regenerates=true;bridge.regenerationDelay=2
 sandbox.objects={left,right,bridge}
 local savedSandbox=worlds.OnServerInvoke(first,"Save",{document=sandbox,revision=0})
 check(savedSandbox.ok,"blank sandbox composition saves without any Arena setup: "..tostring(savedSandbox.message))
 local previous=arena:GetAttribute("WorldId")
 local play=worlds.OnServerInvoke(first,"SandboxPlay",{id=sandbox.id,revision=1})
 check(play.ok and play.launch,"sandbox launches the acknowledged world: "..tostring(play.message))
 local deck=arena:FindFirstChild("WorldScenery"):FindFirstChild("deck")
 local proxy=deck:FindFirstChild("WorldObstacleHitbox")
 session.OnServerEvent:Fire(first,"Enter",1);advance(4)
 local stock=snapshots[boomerId]
 local tankCount=0
 for _,part in arena:GetChildren() do if part.Name=="TankHitbox" and not part.destroyed and part:GetAttribute("OwnerId")==first.UserId then tankCount+=1 end end
 check(stock and stock.position.Y==0 and stock.position.X==0 and stock.position.Z==0 and tankCount==1,
  "one temporary stock tank spawns on dry ground beneath the elevated deck")
 local raycast=workspace.Spherecast
 workspace.Spherecast=function(_,origin,radius,delta,params)
  local source=params.FilterDescendantsInstances[1]
  if source and source:GetAttribute("TankId")==boomerId and proxy.CanQuery then
   return {Instance=proxy,Position=origin+delta.Unit*.01,Distance=.01}
  end
 end
 command.throttle=0;command.steer=0;command.turretY=0
 tick(false) -- A new tank requires release before its first trigger pull.
 for _=1,60 do
  tick(true)
  if deck:GetAttribute("Destroyed") then break end
 end
 workspace.Spherecast=raycast
 check(deck:GetAttribute("Destroyed") and deck:GetAttribute("Health")==0 and not proxy.CanQuery,
  "stock cannon uses the production projectile impact and removes the deck collider")
 tick(false);advance(135)
 check(not deck:GetAttribute("Destroyed") and deck:GetAttribute("Health")==25 and proxy.CanQuery,
  "production regeneration restores the deck and collider")
 local reloaded=worlds.OnServerInvoke(first,"Load",sandbox.id)
 check(reloaded.ok and reloaded.revision==1 and #reloaded.document.spawns==0 and reloaded.document.objects[3].hp==25,
  "temporary test spawn and destruction never change the saved revision")
 session.OnServerEvent:Fire(first,"Leave",2);advance(4)
 check(arena:GetAttribute("WorldId")==previous and deck.destroyed,"leaving sandbox restores the previous battlefield and clears test geometry")
 local enclosed=require("WorldEditorDocument").editorFresh()
 enclosed.id="unsafe_sandbox";enclosed.settings.width=25;enclosed.settings.depth=25
 local obstruction=block("obstruction",0,0,0);obstruction.scale=3
 enclosed.objects={obstruction}
 check(worlds.OnServerInvoke(first,"Save",{document=enclosed,revision=0}).ok,"a world with no safe start remains saveable")
 local denied=worlds.OnServerInvoke(first,"SandboxPlay",{id=enclosed.id,revision=1})
 check(not denied.ok and denied.message:find("No safe tank start",1,true) and arena:GetAttribute("WorldId")==previous,
  "unsafe sandbox fails before replacing the running battlefield")
end
do
 advance(60)
 local sharedWorld=worlds.OnServerInvoke(first,"Load","bridge_sandbox")
 local rules={}
 for key,spec in require("ArenaDefinitions").worldAuthoring().rules do
  if key~="duration" then rules[key]=spec.default end
 end
 local save=worlds.OnServerInvoke(first,"SaveAuthoring",{
  id="bridge_sandbox",worldRevision=sharedWorld.revision,revision=0,requestId="scope_first",
  document={authoringVersion=1,global=sharedWorld.document,defaults={rules={duration=134},world={thumbnail="456",privateCompetition=false}},games={
   {id="game_a",name="Game A",category="Bridges",definition={rules=rules},overrides={{id="deck",properties={{path="tint",op="set",value={25,75,125}}}}}},
   {id="game_b",name="Game B",category="Racing",exclusions={"deck"}},
  }},
 })
 check(save.ok and save.revision==1,"server persists both game configurations next to the legacy revision: "..tostring(save.message))
 sharedWorld.document.objects[3].scale=5
 local update=worlds.OnServerInvoke(first,"Save",{document=sharedWorld.document,revision=sharedWorld.revision})
 check(update.ok and update.revision==2,"Global can be edited through its existing revision API")
 local opened=worlds.OnServerInvoke(first,"LoadEditing","bridge_sandbox")
 local resolve=require("WorldAuthoring").resolve
 local a,resolvedRules=resolve(opened.authoring.document,"game_a")
 check(opened.authoring.document.defaults.world.thumbnail=="456" and opened.authoring.document.defaults.world.privateCompetition==false
  and resolvedRules.definition.rules.duration==134,"Global policy and inherited rules survive the production storage boundary")
 for key,value in rules do
  check(resolvedRules.definition.rules[key]==value,"Round-trip game rule "..key)
 end
 local b=opened.ok and resolve(opened.authoring.document,"game_b")
 check(a and #a.objects==3 and a.objects[3].tint[2]==75 and a.objects[3].scale==5
  and b and #b.objects==2 and not opened.document.objects[3].tint,
  "reopen applies saved game overrides to the current Global without altering the legacy world")
 check(not worlds.OnServerInvoke(second,"LoadEditing","bridge_sandbox").ok,"owner scope also protects game configurations")
 local authoring=opened.authoring.document
 authoring.games[2].exclusions={}
 advance(60)
 local restored=worlds.OnServerInvoke(first,"SaveAuthoring",{
  id="bridge_sandbox",worldRevision=2,revision=1,requestId="scope_restore",document=authoring,
 })
 check(restored.ok and restored.revision==2 and resolve(restored.document,"game_b").objects[3].scale==5,
  "restoring an exclusion persists the current inherited bridge")
end
do
 advance(60)
 local opened=worlds.OnServerInvoke(first,"LoadEditing","bridge_sandbox")
 local data=opened.authoring.document
 local game=data.games[1]
 game.definition={objectiveRequirements={{id="bonus_zone",name="Scoring zone",capability="ScoringZone",cardinality="Many"}},
  goals={{id="bonus",kind="ZoneEntryScoring",name="Zone points",description="",scope="Everyone",parameters={recipient="Individual"},endsMatch=false,
   objectives={"bonus_zone"}}}}
 local saved=worlds.OnServerInvoke(first,"SaveAuthoring",{id="bridge_sandbox",worldRevision=opened.revision,revision=opened.authoring.revision,
  requestId="scope_incomplete",document=data})
 check(saved.ok,"incomplete competitive rules save through the production sidecar: "..tostring(saved.message))
 local launched=worlds.OnServerInvoke(first,"SandboxPlay",{id="bridge_sandbox",revision=opened.revision,gameId=game.id,gameRevision=saved.revision})
 local deck=arena:FindFirstChild("WorldScenery"):FindFirstChild("deck"):FindFirstChild("Geometry")
 check(launched.ok and launched.launch,"incomplete authored game can launch its own sandbox: "..tostring(launched.message))
 check(deck and deck.Color:ToHex()=="194B7D","sandbox renders the selected game tint rather than the Global asset")
 session.OnServerEvent:Fire(first,"Enter",3);advance(4)
 session.OnServerEvent:Fire(first,"Leave",4);advance(4)
 advance(60)
 local stale=worlds.OnServerInvoke(first,"SandboxPlay",{id="bridge_sandbox",revision=opened.revision,gameId=game.id,gameRevision=saved.revision-1})
 check(not stale.ok and stale.message:find("Game configuration changed",1,true),"sandbox rejects a stale game revision")
end
do
 advance(60)
 local world=require("WorldEditorDocument").editorFresh()
 world.id="two_start_sandbox"
 world.spawns={{id="start_1",slot=1,position={-32,0,0},heading=90},{id="start_2",slot=2,position={32,0,0},heading=270}}
 local saved=worlds.OnServerInvoke(first,"Save",{document=world,revision=0})
 check(saved.ok,"a world with two starts saves")
 local launched=worlds.OnServerInvoke(first,"SandboxPlay",{id=world.id,revision=1})
 check(launched.ok,"Save & Play Sandbox launches a world with two starts")
 session.OnServerEvent:Fire(first,"Enter",5);advance(4)
 check(snapshots[boomerId] and snapshots[require("LocalBattle").id(first.UserId,"Rattler")] and snapshots[boomerId].position.X==-32 and snapshots[require("LocalBattle").id(first.UserId,"Rattler")].position.X==32,
  "Save & Play Sandbox deploys a tank at each authored start")
 session.OnServerEvent:Fire(first,"Leave",6);advance(4)
 check(not snapshots[boomerId] and not snapshots[require("LocalBattle").id(first.UserId,"Rattler")],"both temporary sandbox tanks are cleaned up after leaving")
end
do
 advance(60)
 local world=require("WorldEditorDocument").editorFresh()
 world.id="marker_sandbox"
 local markers=require("GameplayMarkers")
 local left=markers.new("TeamSpawn","team_left",-36,0)
 left.team="alpha"
 local right=markers.new("IndividualSpawn","individual_right",36,0)
 world.gameplay.markers={left,right}
 check(worlds.OnServerInvoke(first,"Save",{document=world,revision=0}).ok,"gameplay spawn markers save without numbered starts")
 check(worlds.OnServerInvoke(first,"SandboxPlay",{id=world.id,revision=1}).ok,"Save & Play Sandbox accepts gameplay spawns without Arena Configuration")
 session.OnServerEvent:Fire(first,"Enter",7);advance(4)
 local rattler= snapshots[require("LocalBattle").id(first.UserId,"Rattler")]
 check(snapshots[boomerId] and rattler and snapshots[boomerId].position.X==-36 and rattler.position.X==36,
  "sandbox places tanks at both gameplay markers")
 select.OnServerEvent:Fire(first,"SandboxNext");advance(4)
 check(selected()==require("LocalBattle").id(first.UserId,"Rattler"),"Sandbox next selects the second tank")
 select.OnServerEvent:Fire(first,"SandboxPrevious");advance(4)
 check(selected()==boomerId,"Sandbox previous selects the first tank")
 select.OnServerEvent:Fire(first,"SandboxPrevious");advance(4)
 check(selected()==require("LocalBattle").id(first.UserId,"Rattler"),"Sandbox previous wraps to the last tank")
 session.OnServerEvent:Fire(first,"Leave",8);advance(4)
end
do
 advance(60)
 local world=require("WorldEditorDocument").editorFresh()
 world.id="authored_tank_sandbox"
 local markers=require("GameplayMarkers")
 local start=require("SpecificTankStart")
 local driver=markers.new("SpecificTankStart","driver",-36,0)
 driver.heading=90
 local enemy=markers.new("SpecificTankStart","enemy",36,0)
 enemy.properties.tank=start.default("Raptor","mobility.wheels","weapon.gatling")
 enemy.properties.tank.affiliation="Enemy"
 enemy.properties.tank.controller="BW"
 enemy.properties.tank.source="wait_for_clock(get_clock().time + 100)"
 enemy.properties.tank.autoStart=true
 world.gameplay.markers={driver,enemy}
 local result=worlds.OnServerInvoke(first,"Save",{document=world,revision=0})
 check(result.ok,"save authored tanks: "..tostring(result.message))
 result=worlds.OnServerInvoke(first,"SandboxPlay",{id=world.id,revision=1})
 check(result.ok,"launch authored tanks: "..tostring(result.message))
 session.OnServerEvent:Fire(first,"Enter",9);advance(4)
 local prefix="sandbox:"..first.UserId..":specific:"
 local playerState,targetState=snapshots[prefix.."driver"],snapshots[prefix.."enemy"]
 check(playerState and playerState.position.X==-36 and math.abs(playerState.yaw+math.pi/2)<.001,"player uses the authored position and heading")
 check(targetState and targetState.position.X==36 and targetState.weaponId=="weapon.gatling" and targetState.bwRunning,
  "the independent target uses its own equipment and auto-starts BW")
 session.OnServerEvent:Fire(first,"Leave",10);advance(4)
 check(not snapshots[prefix.."driver"] and not snapshots[prefix.."enemy"],"leaving removes both authored tanks")
end
do
 local geometry=require("WorldObjectGeometry")
 local contacts=require("VehicleContacts")
 local settings=require("WorldSettings")
 local profiles={}
 for _,item in sandboxProfiles do profiles[item.model]=item.collider end
 local bodies={}
 local objects=require("WorldObjects").new()
 for index,asset in {
  {"Forest/rocks-low",{-88.41464614868164,0,-89.56025695800781},{0,0,0},{1,.52276611328125,1},49.562108428979389},
  {"Forest/rocks-low",{21.97016143798828,0,-88.22451782226563},{0,0,0},{1,.52276611328125,1},49.562108428979389},
  {"Forest/rope_bridge",{-33.394843101501468,8.532841682434082,-88.92108154296875},{0,358.74191950332246,359.8242981608926},
   {1.0411063432693482*1.6840679507777119,.47294366359710696,.8011062145233154},45},
 } do
  local name,position,rotation,bounds,scale=table.unpack(asset)
  local profile=profiles[name]
  local box=geometry.from(position,rotation,bounds,scale,{profile.widthFraction,profile.heightFraction,profile.depthFraction})
  local faces=geometry.faces(box,profile.faces,profile.bases,profile.walls)
  local record={solid=true,proxy={Parent=true},geometries=faces,bodies={}}
  objects.records[tostring(index)]=record
  for faceIndex,face in faces do
   face.assetId=tostring(index)
   local body=contacts.polygon("world:"..index..":"..faceIndex,face.points,face.position.Y-face.extents.Y,face.position.Y+face.extents.Y,face.wall)
   if body then body.surface=face;table.insert(bodies,body);table.insert(record.bodies,body) end
  end
 end
 local world={width=230,depth=230,zones={},spawns={}}
 local alpha=settings.sandboxSpawn(world,"Boomer",1,bodies,{position={-89.91167449951172,0,-90.62699127197266},
  elevation=19.82469940185547,heading=138.40980098588114})
 local bravo=settings.sandboxSpawn(world,"Rattler",2,bodies,{position={-45.15275573730469,0,-26.31386947631836},heading=0})
 check(alpha and math.abs(alpha.Y-19.82469940185547)<.01 and bravo and bravo.Y==0,
  "bridge2 fitted rock and ground spawn both pass sandbox clearance")
 local sim=require("TankSimulation")
 local components=require("VehicleComponents")
 local env={size=Vector2.new(230,230),rocks={},logs={},trees={},zones={},worldObjects=objects}
 local drive=require("InputCommand").neutral()
 drive.throttle=1
 for _,direction in {-1,1} do
  local z=-88.9
  local x=-33.4
  local y=assert(objects:support(x,z,40))
  local tank=sim.new(Vector3.new(x,y,z),"Boomer")
  tank.yaw=-direction*math.pi/2-.02196
  local reachedTower=false
  for _=1,540 do
   sim.step(tank,drive,1/60,env.size,env,true)
   local hull=contacts.body("tank",tank,components.get(tank).Chassis)
   contacts.solve({hull},bodies,1/60)
   sim.reconcileGround(tank,env)
   if (if direction<0 then tank.position.X< -67 else tank.position.X> 8) then
    local _,face=objects:support(tank.position.X,tank.position.Z,tank.position.Y+.5)
    if face and face.assetId==(if direction<0 then "1" else "2") then reachedTower=true;break end
   end
  end
  check(reachedTower,"bridge2 tank drives from the fitted bridge onto the tower at end "..direction)
 end
end
print(string.format("Player worlds production server integration passed: %d assertions",count))
end -- server fixture
