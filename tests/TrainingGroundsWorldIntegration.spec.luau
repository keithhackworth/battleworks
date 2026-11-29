local arena=workspace:FindFirstChild("Arena")
local worlds=network:FindFirstChild("PlayerWorlds")
local original=arena:FindFirstChild("WorldScenery")
local originalId=arena:GetAttribute("WorldId")
local originalWidth=arena:GetAttribute("MapWidth")
local testWorld=require("WorldEditorDocument").fresh()
testWorld.id="training_test"
testWorld.spawns={
 {id="start_1",slot=1,position={-45,0,34.5},heading=90},
 {id="start_2",slot=2,position={45,0,34.5},heading=270},
 {id="start_3",slot=3,position={-70,0,-70},heading=0},
 {id="start_4",slot=4,position={70,0,-70},heading=0},
 {id="start_5",slot=5,position={0,0,80},heading=0},
}
local saved=worlds.OnServerInvoke(first,"Save",{document=testWorld,revision=0})
check(saved.ok,"editor saves the test world: "..tostring(saved.message))
local play=worlds.OnServerInvoke(first,"Play",{id=testWorld.id,revision=saved.revision})
check(play.ok and play.launch,"editor can still install its test world: "..tostring(play.message))
local testScenery=arena:FindFirstChild("WorldScenery")
remote.OnServerEvent:Fire(first,"Join",1)
check(controls[101].mode=="OnFoot" and arena:GetAttribute("WorldId")==testWorld.id,"the editor's test join keeps the test world")
local clock=os.clock
local time=clock()
os.clock=function() return time end
remote.OnServerEvent:Fire(second,"Join",1,nil,"TrainingGrounds")
check(controls[102].mode=="Menu" and arena:GetAttribute("WorldId")==testWorld.id,"Training Grounds never replaces another player's active test")
remote.OnServerEvent:Fire(first,"Menu",2)
time+=1
remote.OnServerEvent:Fire(first,"Join",3,nil,"TrainingGrounds")
os.clock=clock
check(controls[101].mode=="OnFoot" and arena:GetAttribute("WorldId")==originalId
 and arena:GetAttribute("MapWidth")==originalWidth,"Training Grounds restores the original world after the test")
check(testScenery.destroyed and original.Parent==arena,"temporary scenery is removed and original scenery is remounted")
print("Training Grounds world isolation passed")
end
