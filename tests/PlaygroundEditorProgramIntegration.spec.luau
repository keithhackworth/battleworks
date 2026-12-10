advance(4)
local boxes={}
for _,p in created do if p.Name=="TankHitbox"then boxes[p:GetAttribute("TankId")]=p end end
local ids={};for id in snapshots do table.insert(ids,id)end;table.sort(ids)
local a=ids[1]
local BW=require("BWController");local realInput=BW.input;local editorTank
BW.input=function(tank,...)if tank.id==a then editorTank=tank end;return realInput(tank,...)end
roots[101].CFrame=CFrame.new(snapshots[a].position+Vector3.new(0,3,0))
remote.OnServerEvent:Fire(first,"Enter",1,a,snapshots[a].controlEpoch);advance(4)
BW.input=realInput
local runtimeTanks={[snapshots[a].personalityId]=editorTank}
local oldClock=os.clock;local wall=oldClock()+1;os.clock=function()return wall end
editorTank.state.position=Vector3.new(110,0,40)
local editorTank=runtimeTanks[snapshots[a].personalityId]
editorTank.state.yaw=0
wall+=1
bwRun.OnServerEvent:Fire(first,require("BWConfig").DefaultSource,1,a,controls[101].epoch)
local userRuntime=editorTank.bw;local userSerial=editorTank.state.bwProgramSerial
check(userRuntime and editorTank.state.bwProgramKind=="Player"and not editorTank.autonomyActive,"editor Run explicitly detaches built-in personality lifecycle")
advance(1200)
check(userRuntime.status=="completed"and editorTank.bw==userRuntime and editorTank.state.bwProgramSerial==userSerial,"completed editor program is never silently replaced with personality")
check(editorTank.state.controlMode=="Manual"and not editorTank.state.bwRunning,"completed editor program returns occupant to Manual")
local ownLogs=0
for _,event in privateOutputs do
 if event.recipient==first and event.args[1]==a and event.args[4].programSerial==userSerial then
  ownLogs+=1
  check(not event.args[4].text:find("turn_right",1,true),"posted editor program cannot emit a personality right-turn log")
  check(event.args[4].programKind=="Player","private logs identify actual program origin")
 end
end
check(ownLogs>0,"production user program produced private output")
wall+=1
bwRun.OnServerEvent:Fire(first,"forward()\nwait_for_clock(get_clock().time + 30)",2,a,controls[101].epoch);advance(8)
check(editorTank.state.controlMode=="Auto","running editor code gives the occupied tank Auto control")
local edited="resume_marker = 42\nwait_for_clock(get_clock().time + 30)"
wall+=1
bwRun.OnServerEvent:Fire(first,edited,3,a,controls[101].epoch);advance(12)
local editedRuntime=editorTank.bw
check(editedRuntime.variables.resume_marker==42,"an edit run while in Auto takes effect")
wall+=1
remote.OnServerEvent:Fire(first,"Manual",2,a,controls[101].epoch);advance(15)
check(editorTank.bw==nil and editedRuntime.status=="stopped" and snapshots[a].controlMode=="Manual","Manual stops the edited invocation")
local manualSource
for _,event in privateRuntime do
 local diagnostic=event.args[2]
 if event.recipient==first and diagnostic.controlEpoch==controls[101].epoch and diagnostic.source then manualSource=diagnostic.source end
end
check(manualSource and manualSource.text==edited and manualSource.kind=="Player","the manual lease still reports the last successfully run source")
wall+=1
remote.OnServerEvent:Fire(first,"Auto",3,a,controls[101].epoch);advance(15)
check(editorTank.bw~=editedRuntime and editorTank.bwSource==edited and editorTank.bw.variables.resume_marker==42
 and editorTank.state.bwProgramKind=="Player" and not editorTank.autonomyActive,"Manual to Auto restarts the occupant's exact edited program")
network:FindFirstChild("BWStop").OnServerEvent:Fire(first,4,a,controls[101].epoch);advance(130)
check(not editorTank.state.bwRunning and editorTank.state.controlMode=="Manual"and not editorTank.autonomyActive,"Stop cannot cause the public Auto retry loop to resume a personality")
wall+=1
editorTank.state.position=Vector3.new(110,0,40)
remote.OnServerEvent:Fire(first,"Exit",4,a,controls[101].epoch);advance(4)
check(not controls[101].selected and editorTank.occupantBWSource==nil and editorTank.bwSource==editorTank.personality.source
 and editorTank.state.bwProgramKind=="Personality","the vacant public tank restores its stock personality")
local function reenter(player,requestId)
 roots[player.UserId].CFrame=CFrame.new(editorTank.state.position+Vector3.new(0,3,0))
 wall+=1
 remote.OnServerEvent:Fire(player,"Enter",requestId,a,editorTank.state.controlEpoch)
 advance(15)
 check(controls[player.UserId].selected==a,"the public tank can be occupied again")
end
reenter(second,1)
check(editorTank.occupantBWSource==nil and editorTank.bwSource==editorTank.personality.source,
 "another operator receives the stock personality rather than private editor source")
for _,event in privateRuntime do
 local diagnostic=event.args[2]
 if event.recipient==second and event.args[1]==a and diagnostic.source then
  check(diagnostic.source.text~=edited,"the earlier operator's source never replicates to the next operator")
 end
end
wall+=1
remote.OnServerEvent:Fire(second,"Exit",2,a,controls[102].epoch);advance(4)
reenter(first,5)
local restored
for _,event in privateRuntime do
 local diagnostic=event.args[2]
 if event.recipient==first and event.args[1]==a and diagnostic.controlEpoch==controls[101].epoch and diagnostic.source then
  restored=diagnostic.source
 end
end
check(restored and restored.text==edited and restored.kind=="Player","re-entry delivers the original operator's accepted source")
wall+=1
remote.OnServerEvent:Fire(first,"Auto",6,a,controls[101].epoch);advance(15)
check(editorTank.bw and editorTank.bw.variables.resume_marker==42,"Auto restarts the accepted source after re-entry")
local garageRemote=network:FindFirstChild("GarageConfiguration")
local program=garageRemote.OnServerInvoke(first,"ProgramLibrary","Save",{name="Combat draft",source=edited}).program
check(program and program.source==edited,"the seated editor can save directly to the account library")
check(not garageRemote.OnServerInvoke(second,"ProgramLibrary","Read",{id=program.id}).ok,"another player cannot read the program ID")
check(garageRemote.OnServerInvoke(first,"ProgramLibrary","Delete",{id=program.id,revision=program.revision,confirm=true}).ok
 and editorTank.bwSource==edited and editorTank.bw.variables.resume_marker==42,"deleting an asset leaves the active source and interpreter intact")
local invalid=garageRemote.OnServerInvoke(first,"ProgramLibrary","Save",{name="Broken draft",source="with thread("}).program
wall+=1
bwRun.OnServerEvent:Fire(first,invalid.source,1,a,controls[101].epoch);advance(4)
check(editorTank.state.bwStatus=="error" and garageRemote.OnServerInvoke(first,"ProgramLibrary","Read",{id=invalid.id}).program.source==invalid.source,
 "a failed test leaves the exact bad source persisted")

os.clock=oldClock
print("Playground editor program isolation passed: "..count.." assertions")
end
CFrame.new,CFrame.Angles,CFrame.lookAt=saveNew,saveAngles,saveLookAt
Instance.new,game.GetService=saveInstance,saveService
