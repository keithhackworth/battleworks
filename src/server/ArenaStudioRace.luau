local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local Catalog=require(script.Parent.ArenaCatalog)
local Examples=require(script.Parent.ArenaExamples)
local Service=require(script.Parent.ArenaService)
local Battleground=require(script.Parent.ArenaBattleground)

local Race={}
local WorldId="arena_review_strip"
local GameId="arena_review_sprint"
local BattleWorldId=Battleground.global.id
local BattleId=Battleground.games[1].id

function Race.newService(options,newId)
 local mode
 for _,example in Examples.modes do
  if example.id=="tank_circuit_race" then mode=example;break end
 end
 local world={
  schemaVersion=2,id=WorldId,name="Test Track",description="A flat course for Arena review.",
  settings={width=100,depth=160,boundary=true,ground={material="Concrete",color={101,107,104}}},
  objects={},spawns={},gameplay={sourceIdentity=WorldId,markers={
   {kind="RaceStart",id="start_1",name="Start 1",position={-10,0,55},heading=0,properties={width=8},group="main"},
   {kind="RaceStart",id="start_2",name="Start 2",position={10,0,55},heading=0,properties={width=8},group="main"},
   {kind="RaceCheckpoint",id="gate_1",name="Gate 1",position={0,0,20},heading=0,properties={sequence=1,width=44,depth=4,height=12},group="main"},
   {kind="RaceCheckpoint",id="gate_2",name="Gate 2",position={0,0,-15},heading=0,properties={sequence=2,width=44,depth=4,height=12},group="main"},
   {kind="RaceFinish",id="finish_line",name="Finish",position={0,0,-50},heading=0,properties={width=44,depth=4,height=12},group="main"},
  }},
 }
 local rules=Data.copy(mode.rules)
 rules.raceLaps=1
 local envelope={authoringVersion=1,global=world,defaults={world={officialCatalog=true,privateCompetition=true}},games={{
  id=GameId,name="Test Track Sprint",category="Racing",
  definition={formats=Data.copy(mode.formats),rules=rules,
   description="Drive through both gates and across the finish line.",
   objectiveRequirements=Data.copy(mode.objectiveRequirements)},
  bindings={course={"gate_1","gate_2"},finish={"finish_line"}},
 }}}
 -- Seed a session-local catalog through the same publication validation used by authors.
 local configuration=table.clone(options)
 configuration.catalogScope="Studio review"
 configuration.catalog=Catalog.new(Catalog.memory(),newId)
 configuration.authorize=function(actor,action,subject)
  return if action=="publishGame" then actor==1 and (subject.source.id==WorldId or subject.source.id==BattleWorldId) else false
 end
 configuration.loadGameSource=function(_,id)
  assert(id==WorldId or id==BattleWorldId,"Unknown Studio fixture")
  return Data.copy(if id==WorldId then envelope else Battleground),id
 end
 configuration.filterText=nil
 local service=Service.new(configuration)
 service:gamePublication(1,{worldId=WorldId,worldRevision=1,gameRevision=1,gameId=GameId,publicationRevision=0},true)
 service:gamePublication(1,{worldId=BattleWorldId,worldRevision=1,gameRevision=1,gameId=BattleId,publicationRevision=0},true)
 service.authorize=options.authorize
 service.loadGameSource=options.loadGameSource
 service.filterText=options.filterText
 return service
end

return Race
