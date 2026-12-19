local Data=require("ArenaData")
local Definitions=require("ArenaDefinitions")
local Authoring=require("WorldAuthoring")
local Store=require("WorldAuthoringStore")
local Adapter=require("PlayerWorldDocument")
local Catalog=require("ArenaCatalog")
local Service=require("ArenaService")
local Setup=require("ArenaMatchSetup")
local Match=require("ArenaMatch")
local Private=require("ArenaPrivateLobby")
local Public=require("ArenaPublicMatchmaking")
local Formats=require("ArenaFormats")
local Host=require("ArenaEditorHost")
local Config=require("WorldGameConfig")

local blockSize=Vector3.new(8,5,8)
local frame={Position=Vector3.zero,RightVector=Vector3.new(1,0,0),UpVector=Vector3.new(0,1,0),LookVector=Vector3.new(0,0,-1)}
local block={Shape=Enum.PartType.Block,CFrame=frame,IsA=function(_,kind)return kind=="Part" or kind=="BasePart" end,GetChildren=function()return {}end}
local model={Name="BW_block",IsA=function(_,kind)return kind=="Model" end,
 GetPivot=function()return frame end,GetBoundingBox=function()return frame,blockSize end,GetDescendants=function()return {block}end}
local assets={GetChildren=function()return {{Name="Builtin",GetChildren=function()return {model}end}}end}
local items={{id="builtin.block",model="Builtin/BW_block",available=true,collider={widthFraction=1,heightFraction=1,depthFraction=1}}}
local function validate(document) return Adapter.validate(document,items,assets) end

local registry=Definitions.new()
local idCount=0
local function id() idCount+=1;return "reference_"..idCount end
local store=Store.new(Catalog.memory(),function()end,validate,function()return "" end)
local official=Service.new({registry=registry,catalog=Catalog.new(Catalog.memory(),id),authorize=Service.developerPolicy({[1]=true}),
 loadWorld=function(owner,world) return assert(store:load(owner,world)).document.global end,
 loadGameSource=function(owner,world,g,r)
  local saved=assert(store:load(owner,world))
  assert(saved.revision==r and g==1)
  return saved.document,saved.document.global.gameplay.sourceIdentity
 end,validateWorld=validate,checkDeployment=Host.checkDeployment})
local options={validateWorld=validate,checkDeployment=Host.checkDeployment,newId=id,authorizeParticipant=function()return true end,
 resolveTank=function()return {assembly={Weapon="weapon.cannon"},hardware={}}end}
local private=Private.new({setup=options})
local now,queueState=0,nil
local snapshots={}
local transfer={options={snapshots={
 put=function(_,key,value) snapshots[key]=Data.copy(value) end,
 get=function(_,key) return Data.copy(snapshots[key]) end,
}},read=function()return Data.copy(queueState) end,
 change=function(_,_,_,update) queueState=update(Data.copy(queueState),now);return Data.copy(queueState) end}
local public=Public.new({service=function()return official end,setup=options,revision=function()return 1 end,
 clock=function()return now end,transport=transfer,job="fixture",coordinator={},id=id,fillAfter=30,preMatch=true,
 presence=60,allocation=60,present=function()return true end,busy=function()return false end,
 bot=function()return {name="Reference opponent",assembly={Weapon="weapon.cannon"},hardware={},source="stop()"} end})

local function play(config,runtime,win)
 local cleaned,respawned=0,0
 local host={cleanup=function()cleaned+=1 end,raceRespawn=function()return true end,respawn=function()respawned+=1;return true end}
 local match=Match.new(config,runtime,host)
 local started,reason=match:start();assert(started,tostring(reason));assert(match:step(3))
 local function emit(kind,participant,details)
  match:emit({matchId=config.id,run=match.run,round=match.round,kind=kind,participant=participant,details=details})
 end
 local pilot,rival
 for _,participant in config.participants do
  if participant.userId==1 then pilot=participant.id
  elseif participant.team=="bravo" then rival=participant.id end
 end
 if win then
  if match.race then
   local serial=0
   match:step(1)
   for _=1,config.rules.raceLaps do
    local gates=match.race.route
    for _,gate in gates do
     serial+=1
     emit("CheckpointCrossed",pilot,{checkpoints={gate},contact=serial})
    end
   end
   assert(match.terminal or match.race.byId[pilot].best~=nil,"race has a valid timed attempt")
  else
   local name=config.mode.id
   if name=="king_of_the_hill" then
    for interval=1,3 do
     emit("OccupancySample",nil,{serial=interval,dt=2,time=2*interval,zones={hill={pilot}},status={[pilot]={}}})
     assert(match.scores.alpha==2*interval and match.terminal==(interval==3),"the hill scores continuously until the configured limit")
    end
   elseif name=="checkpoint_route" then
    emit("CheckpointCrossed",pilot,{checkpoints={"route_start"},contact=1})
    emit("CheckpointCrossed",pilot,{checkpoints={"route_end"},contact=2})
   elseif name=="target_objective" then
    emit("AssetDestroyed",pilot,{assetId="target_block"})
   elseif name=="team_deathmatch" then
    emit("TankDestroyed",rival,{attacker=pilot,life=1,cause="Weapon"})
    assert(match.scores.alpha==1)
    match:step(1.1)
    assert(respawned==1)
    emit("TankDestroyed",rival,{attacker=pilot,life=2,cause="Weapon"})
   elseif name=="falling_bridges" then
    emit("TankDestroyed",pilot,{life=1,cause="Environment",collapse={attacker=rival,assetId="north_center"}})
    assert(match.scores.bravo==1,"attributed collapse scores")
   elseif name=="ravine_top_bottom" then
    emit("CheckpointCrossed",pilot,{checkpoints={"north_gate_a"},contact=1})
    emit("CheckpointCrossed",pilot,{checkpoints={"north_gate_b"},contact=2})
    emit("ZoneEntered",pilot,{goal="ravine_falls",contact=3,deployment=1})
    assert(match.scores.alpha==1 and match.scores.bravo==1,"crossing and ravine reward opposing teams")
   end
   if name=="king_of_the_hill" or name=="checkpoint_route" or name=="target_objective" or name=="team_deathmatch" then
    assert(match.terminal and match.results.winnerTeam=="alpha" and match.scores.alpha==(if name=="king_of_the_hill" then 6 else 2),name.." outcome")
   end
  end
 end
 if not match.terminal then match:step((config.rules.raceDuration or config.rules.duration)+5) end
 assert(match.terminal and match.results and cleaned==1,config.mode.id.." did not finish and clean up")
 if win and config.rules.raceEnabled then assert(match.results.winnerParticipant==pilot,"timed race standings name the valid finisher") end
end

for _,raw in examples do
 local draft=Authoring.load(raw)
 local worldId=draft.global.id
 draft.global.gameplay.sourceIdentity=worldId
 for _,marker in draft.global.gameplay.markers or {} do
  if marker.id=="ravine_floor" then
   marker.properties.verticalMode="TerrainRelative"
   marker.properties.bottomOffset=-2
   marker.contactEffects={damage="Destroy",force="None"}
  end
 end
 assert(store:save(1,draft,0,id()).revision==1)
 local saved=assert(store:load(1,worldId)).document
 assert(#saved.games==#draft.games)
 for _,game in saved.games do
  local format=Formats.id(game.definition.formats[1])
  local individual=Formats.isIndividual(format)
  local participants={
   {id="pilot",kind="Player",userId=1,tankId="owned",team=if individual then nil else "alpha"},
  }
  if not individual then table.insert(participants,{id="rival",kind="Player",userId=2,tankId="owned",team="bravo"}) end
  local ready=Config.readiness(Authoring.resolve(saved,game.id),game,Definitions.worldAuthoring())
  assert(ready.ready,game.id.." checklist "..table.concat(ready.missing or {},", ").." "..table.concat(ready.invalid or {},", "))
  local required=game.definition.objectiveRequirements[1]
  if required then
   local broken=Data.copy(game)
   broken.bindings[required.id]=nil
   local issues=Config.readiness(Authoring.resolve(saved,game.id),broken,Definitions.worldAuthoring())
   assert(not issues.ready and #issues.missing>0,game.id.." must flag missing target bindings")
  end
  local config,runtime=Setup.editor(official,options,1,false,{authoring=saved,gameId=game.id,format=format,participants=participants})
  play(config,runtime,false)
  local pointer=official:gamePublication(1,{worldId=worldId,worldRevision=1,gameRevision=1,gameId=game.id,publicationRevision=0},true)
  local visible=false
  for _,item in official:listPublished("game") do if item.id==pointer.id then visible=item.active end end
  assert(visible,game.id.." did not register")
  local selected=private:selection(official,{host=1,world={kind="Game",id=pointer.id,version=pointer.version},
   mode={id=game.id,version=pointer.version},format=format},{})
  assert(selected.version==pointer.version)
  if game.id=="ravine_top_bottom" then
   local source=official:getPublished("game",pointer.id,pointer.version).value.document
   local zone
   for _,marker in source.gameplay.markers do if marker.id=="ravine_floor" then zone=marker end end
   assert(zone and zone.properties.verticalMode=="TerrainRelative" and zone.properties.bottomOffset==-2
    and zone.contactEffects.damage=="Destroy","published snapshot pins the terrain-relative combined zone")
  end
  local playlist=if individual then "no_teams" else format
  public.options.playlistAllows=function(_,ref)return ref.game==pointer.id end
  local maps=public.selection:mapCandidates(playlist,#participants,false,false,function()return 0 end)
  assert(#maps==1 and maps[1].reference.game==pointer.id and maps[1].reference.modeVersion==pointer.version)
  if game.id=="king_of_the_hill" then
   local resolved=public:resolvePinned({format=playlist,selection=maps[1].reference})
   resolved.mode.goals[1].parameters.allowBots=false
   local Selection=require("ArenaSelection")
   assert(not Selection.fitsRoster(resolved,1,true) and Selection.fitsRoster(resolved,2,false),
    "public matchmaking must wait for eligible human occupiers when Bunny is excluded")
  end
  queueState=nil
  local lobbyId=id()
  local slots,sizes,_,filled=public:availability(playlist,true)
  public.queue:join("1","fixture",playlist,"owned","Pilot")
  if game.id=="team_deathmatch" then public.queue:join("2","fixture",playlist,"owned","Rival")
  else now+=30 end
  local waiting=public.queue:form(playlist,lobbyId,slots,sizes,filled)
  local state=public:advance(waiting,lobbyId)
  local ballot=assert(state.lobbies[lobbyId]).ballot
  assert(ballot.count==1 and state.lobbies[lobbyId].deadline==now+8)
  for user,entry in state.entries do
   if entry.lobby==lobbyId then public:request(tonumber(user),"Vote",{lobby=lobbyId,phase="VoteWorld",ballot=ballot.id,choice=1}) end
  end
  state=public:advance(public.queue:read(),lobbyId)
  local preparation=assert(state.lobbies[lobbyId])
  assert(preparation.phase=="Prepare" and preparation.selection.modeVersion==pointer.version and preparation.deadline==now+30)
  for user,entry in state.entries do
   if entry.lobby==lobbyId then public:request(tonumber(user),"Ready",{lobby=lobbyId,tankId="owned"}) end
  end
  local launched=false
  public.options.localLaunch=function(published,publishedRuntime)
   assert(published.world.version==pointer.version and published.modeVersion==pointer.version)
   if not individual and game.id~="team_deathmatch" then
    assert(#published.participants==2 and published.participants[1].kind=="Bunny")
   end
   play(published,publishedRuntime,true)
   launched=true
   return {}
  end
  state=public.queue:claim(lobbyId,"allocator")
  public:deploy(state,lobbyId,state.lobbies[lobbyId])
  assert(launched and not public.queue:read().lobbies[lobbyId],public.history[#public.history].message)
  print("BW-087 authoring, store, publication and simulated match passed",game.id)
 end
end
