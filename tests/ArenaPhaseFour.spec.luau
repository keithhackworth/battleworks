local Data=require("ArenaData")
local Registry=require("ArenaRegistry")
local Match=require("ArenaMatch")
local Setup=require("ArenaMatchSetup")
local Sessions=require("ArenaTestSessions")
local Catalog=require("ArenaCatalog")
local Service=require("ArenaService")
local Editor=require("ArenaEditorService")
local View=require("ArenaMatchView")
assert(View.scoreText({raceViewer="pilot",scores={alpha=0,bravo=2},
 teamNames={alpha="Team A",bravo="Team B"},individualScores={pilot=1}})
 =="Team A  0   •   Team B  2   •   Your points  1")
assert(View.scoreText({individual=true,raceViewer="pilot",scores={pilot=0,other=2}})=="Your score  0")

local ownView=Match.forViewer({viewers={["101"]={id="pilot",team="bravo"}},scores={alpha=0,bravo=2},teamNames={alpha="Ice",bravo="Fire"}},101)
assert(ownView.viewerTeam=="bravo" and View.scoreText(ownView)=="YOUR TEAM · Fire  2   •   Ice  0")
assert(View.scoreText(ownView,true):find("#FFD082",1,true))
assert(Match.forViewer({individual=true,viewers={["101"]={id="pilot",team="bravo"}}},101).viewerTeam==nil)
local scoreBar={AbsoluteSize=Vector2.new(520,30),FindFirstChild=function()return nil end}
ownView.state="Active"
assert(View.updateScoreBar(scoreBar,ownView)==0 and scoreBar.Visible and scoreBar.RichText)
scoreBar.AbsoluteSize=Vector2.new(160,30)
assert(View.updateScoreBar(scoreBar,ownView)>0 and scoreBar.TextWrapped and scoreBar.Text:find("YOUR TEAM",1,true))
assert(View.updateScoreBar(scoreBar,{individual=true,state="Active",raceViewer="pilot",scores={pilot=3}})==0
 and not scoreBar.RichText and not scoreBar.TextWrapped and scoreBar.Text=="Your score  3")


local calls={}
local function note(value) table.insert(calls,value) end
local runtime={
 initialize=function(ctx) ctx.present({name=ctx.config.mode.name,objective="Complete the test objective",showRound=true});note("initialize") end,
 deploy=function(_,slot) note("deploy "..slot.id) end,
 countdown=function()return 1 end,
 start=function()note("start")end,
 startRound=function(_,round)note("round "..round)end,
 step=function()note("step")end,
 event=function(ctx,event)
  if event.kind=="ObjectiveCompleted" then ctx.score("alpha",1,event.kind) end
 end,
 evaluate=function(ctx)
  local view=ctx.view()
  if view.scores.alpha>=view.round then
   return {kind="Round",final=view.round==2,result={winnerTeam="alpha",reason="Objective complete"}}
  end
 end,
 resetRound=function()note("reset runtime")end,
 results=function()return {objectives=2}end,
 cleanup=function()note("cleanup runtime")end,
}
local host={
 prepare=function()note("prepare")end,load=function()note("load")end,deploy=function(_,slot)note("seat "..slot.id)end,
 resetRound=function()note("reset host")end,cleanup=function()note("cleanup host")end,
}
local registry=Registry.new()
registry:register("authoring",1,{executable=false,rules={},formats={duel={teams={alpha=1,bravo=1}}}})
assert(not registry:describe()[1].playable)
assert(not pcall(registry.registerRuntime,registry,"authoring",1,runtime))
registry:register("fixture",1,{rules={laps={kind="integer",default=2,min=1,max=4,privateOverride=true}},formats={duel={teams={alpha=1,bravo=1}}}})
assert(not registry:runtime("fixture",1))
registry:registerRuntime("fixture",1,runtime)
assert(registry:describe()[2].playable)
assert(not pcall(registry.registerRuntime,registry,"fixture",1,runtime))
local serial=0
local function unique()serial+=1;return "test_"..serial end
local catalog=Catalog.new(Catalog.memory(),unique)
local authorize=Service.developerPolicy({[41]=true})
local service=Service.new({catalog=catalog,registry=registry,authorize=authorize,loadWorld=function() error("Editor tests use their submitted draft") end})
local function mode(id,implementation)
 return {id=id,name=id,description="",instructions="",schemaVersion=1,enabled=true,
  implementation=implementation,implementationVersion=1,formats={"duel"},selection={policy="AnyCompatibleWorld"},privateOverrides=if implementation=="fixture" then {"laps"} else {}}
end
service:saveModeDraft(41,mode("authoring","authoring"),0)
service:publish(41,"mode","authoring",1,0)
service:saveModeDraft(41,mode("exercise","fixture"),0)
local input={document={id="world",objects={},settings={width=220,depth=220},gameplay={markers={},objectives={}}},
 mode={id="exercise",draftRevision=1},format="duel",rules={laps=3},
 participants={{id="pilot",team="alpha",kind="Player",userId=41,tankId="owned"},
  {id="dummy",team="bravo",kind="Stationary",tankId="stock"}}}
local options={
 validateWorld=function(document)assert(document.id=="world");return document end,
 ownsSource=function()return false end,
 authorizeParticipant=function(actor,participant)return actor==participant end,
 resolveTank=function(_,slot)if slot.tankId=="owned" or slot.tankId=="stock" then return {id=slot.tankId,paint="green"} end end,
 participantChoices=function()return {{name="Merlin",kind="Player",tankId="owned",userId=41}} end,
 createHost=function()return host end,newId=unique,
}
assert(#Setup.options(service,options,42,false,input)==0,"unpublished modes and authoring-only publications are hidden")
assert(#Setup.options(service,options,41,true,input)==1)
local config,implementation=Setup.editor(service,options,41,true,input)
assert(config.classification=="EditorTest" and not config.rewardEligible and config.rules.laps==3 and implementation==registry:runtime("fixture",1))
local invalid=Data.copy(input);invalid.participants[1].userId=42
assert(not pcall(Setup.editor,service,options,41,true,invalid))
invalid=Data.copy(input);invalid.participants[2].team="alpha"
assert(not pcall(Setup.editor,service,options,41,true,invalid))
invalid=Data.copy(input);invalid.rules.laps=5
assert(not pcall(Setup.editor,service,options,41,true,invalid))
invalid=Data.copy(input);invalid.participants[1].tankId="another_players_tank"
assert(not pcall(Setup.editor,service,options,41,true,invalid))

local sessions=Sessions.new(options)
local rpc=Editor.new({authorize=authorize,isPresent=function()return true end,service=function()return service end,
 testSessions=function()return sessions end})
local function request(actor,action,payload)return rpc:request({UserId=actor},action,payload)end
local started=request(41,"ArenaTestStart",input)
assert(started.ok,started.message)
assert(started.match.state=="Countdown" and not request(41,"ArenaTestStart",input).ok)
assert(not request(42,"ArenaTestState").ok and not request(42,"ArenaTestDiagnostics").ok)
local match=sessions:matchFor(41)
assert(not pcall(match.transition,match,"Results"))
input.document.settings.width=42
assert(match.config.world.document.settings.width==220)
assert(not pcall(function() match.config.world.document.settings.width=100 end))
local function event(run,round,id)
 return {kind="ObjectiveCompleted",matchId=id or match.config.id,run=run,round=round,participant="pilot"}
end
assert(not sessions:emit(event(1,1)),"countdown does not score")
sessions:step(1)
assert(match.state=="Active" and not sessions:emit(event(1,1,"unrelated")))
for _=1,73 do assert(sessions:emit({kind="ZoneEntered",matchId=match.config.id,run=1,round=1})) end
assert(#match:diagnostics().events==64)
assert(sessions:emit(event(1,1)) and match.state=="Countdown" and match.round==2)
sessions:step(1)
assert(not sessions:emit(event(1,1)),"prior round events cannot score")
assert(sessions:emit(event(1,2)))
assert(match.state=="Results" and match.results.winnerTeam=="alpha" and #match.results.rounds==2 and not match.results.rewardEligible)
assert(not sessions:emit(event(1,2)) and not match:cancel("Duplicate completion"))
assert(View.summary(match:view()):find("Winning team",1,true))
assert(View.diagnostics(match:diagnostics()):find("Cleanup",1,true))
local restart=request(41,"ArenaTestRestart")
assert(restart.ok and restart.match.run==2 and restart.match.scores.alpha==0)
assert(match.config.world.document.settings.width==220)
sessions:step(1)
assert(not sessions:emit(event(1,1)),"prior run events cannot score")
assert(request(41,"ArenaTestReturn").ok and not sessions:matchFor(41) and match.results.cancelled)
local cleanupCount=0
for _,value in calls do if value=="cleanup host" then cleanupCount+=1 end end
assert(cleanupCount==2,"cleanup runs once per generation")

local badHost={load=function()error("Could not stage world")end,cleanup=function()note("cleanup failed load")end}
local broken=Match.new(config,runtime,badHost)
assert(not broken:start() and broken.state=="Results" and broken.results.cancelled)
assert(calls[#calls]=="cleanup failed load")
local endImmediately=Match.new(config,{evaluate=function()return {kind="Match",result={draw=true}}end},host)
assert(endImmediately:start() and endImmediately:step(0) and endImmediately:step(0) and endImmediately.results.draw)
print("Arena Phase 4 lifecycle, scoped events, team assignments, test authorization, results, restart and isolation passed")


do
 local parent=Instance.new("Folder")
 local camera={CFrame={RightVector=Vector3.new(1,0,0)}}
 local position=Vector3.new(0,0,0)
 local arrow=View.updateDirection(nil,parent,camera,position,{x=20,y=0,z=0})
 assert(arrow.gui.Enabled and math.abs(arrow.label.Rotation-90)<.001,"the local guidance arrow points right")
 View.updateDirection(arrow,parent,camera,position,{x=0,y=0,z=-20})
 assert(math.abs(arrow.label.Rotation)<.001,"the same arrow follows the next objective")
 View.updateDirection(arrow,parent,camera,position,nil)
 assert(not arrow.gui.Enabled,"removing the applicable target hides the arrow")
 View.destroyMarker(arrow)
end
