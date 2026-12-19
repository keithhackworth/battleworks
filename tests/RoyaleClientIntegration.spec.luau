-- Exercise the extracted production client with real input and BW UI modules.
-- Render geometry is replaced at its established factory boundary.
local count=0
local function check(ok,message) assert(ok,message); count+=1 end
local originalService=game.GetService
local savedNew=Instance.new
local created={}
Instance.new=function(class) local p=savedNew(class);table.insert(created,p);return p end
local function named(name)
 for _,p in created do if p.Name==name then return p end end
 error("Missing UI "..name)
end
local remotes={}
local requests={}
for _,name in {"RoyaleControl","RoyaleSprint","Input","Snapshot","Shot","SelectTank","PrepareShot","BWRun","BWStop","ResetBattle","BWOutput","BWHardware","BWRuntimeState"} do
 local remote={OnClientEvent=signal()}
 remote.FireServer=function(_,...) table.insert(requests,{name=name,args={...}}) end
 remotes[name]=remote
end
local courseActions={}
remotes.ProvingGroundsAction={FireServer=function(_,...)table.insert(courseActions,{...})end}
local network={GetAttribute=function() return nil end,WaitForChild=function(_,name) return assert(remotes[name],name) end,FindFirstChild=function(_,name)return remotes[name]end,ChildAdded=signal()}
local access="Recruit"
local libraryProgram={id="test-program",name="Eight threads",revision=1,source="with thread(8):\n    print(8)"}
local libraryWrites={}
local duringLibrarySave, librarySaveFailure
remotes.GarageConfiguration={InvokeServer=function(_,action,id,draft,epoch)
 table.insert(requests,{name=action,args={id,epoch,draft}})
 if action=="ProgramLibrary" then
  local report={status="Incompatible",issues={{message="BW code requires 8 threads. This tank has 6.",line=1}}}
  if id=="Inspect" then return {ok=true,compatibility=report} end
  if id=="List" then
   local row=table.clone(libraryProgram);row.compatibility=report
   return {ok=true,programs={row}}
  end
  if id=="Read" then return {ok=true,program=table.clone(libraryProgram)} end
  if id=="Save" then
   table.insert(libraryWrites,table.clone(draft))
   if librarySaveFailure then return {ok=false,message=librarySaveFailure} end
   if duringLibrarySave then duringLibrarySave() end
   libraryProgram={id=draft.id or "fork",name=draft.name,source=draft.source,revision=(draft.revision or 0)+1}
   return {ok=true,program=table.clone(libraryProgram)}
  end
 end
 if action=="SaveZone" then return {ok=true,draft=draft,paint=draft.paint} end
 if action=="AcceptAssignmentZone" then return {ok=true,assigned=true,message="Assignment confirmed."} end
 return {ok=true,choices={{id=id,kind="Boomer",weapon="weapon.cannon",tier="Bunny",canAcceptAssignment=access=="Recruit",canEditPaint=access~="Borrower",owned=access~="Recruit",
  canRename=access=="Owner",name=if access=="Owner" then "Merlin" else nil,
  assembly=require("VehicleAssemblies").Boomer,
  draft={allocations={drivetrain=25,turret=25,weapon=25,scanners=25},tuning={weapon=.5,scanners=.5}}}}}
end}
local arena=Instance.new("Folder")
arena:SetAttribute("MapWidth",160);arena:SetAttribute("MapDepth",120)
workspace.WaitForChild=function(_,name) assert(name=="Arena");return arena end
game.ReplicatedStorage.WaitForChild=function(_,name) assert(name=="TankNetwork");return network end
game.ReplicatedStorage.FindFirstChild=function() return nil end
local bindings={}
local actions={BindAction=function(_,name,fn)bindings[name]=fn end,BindActionAtPriority=function(_,name,fn)bindings[name]=fn end,UnbindAction=function(_,name)bindings[name]=nil end}
local frame
local run={PreSimulation=signal(),RenderStepped=signal(),IsStudio=function() return false end,BindToRenderStep=function(_,_,_,callback) frame=callback end}
if run:IsStudio() then
 local execution=Instance.new("RemoteEvent")
 execution:SetAttribute("Enabled",true)
 function execution:FireServer(value)table.insert(requests,{name="PlaygroundBWExecution",args={value}})end
 remotes.PlaygroundBWExecution=execution
end
local chatService=Instance.new("TextChatService");chatService.ChatVersion=Enum.ChatVersion.TextChatService;chatService.MessageReceived=signal()
local chatBar=Instance.new("ChatInputBarConfiguration");chatBar.Enabled=true;chatBar.IsFocused=false
local chatHistory=Instance.new("ChatWindowConfiguration");chatHistory.Enabled=true
local chatChannels=Instance.new("Folder");chatChannels.Name="TextChannels"
local chatChannel=Instance.new("TextChannel");chatChannel.Name="RBXGeneral";chatChannel.ChildRemoved=signal()
local chatSource=Instance.new("TextSource");chatSource.UserId=101;chatSource.CanSend=true;chatChannel.children={chatSource}
function chatService:FindFirstChildOfClass(name)return if name=="ChatInputBarConfiguration"then chatBar elseif name=="ChatWindowConfiguration"then chatHistory else nil end
function chatService:FindFirstChild(name)return if name=="TextChannels"then chatChannels else nil end
function chatChannels:FindFirstChild(name)return if name=="RBXGeneral"then chatChannel else nil end
function chatService:CanUserChatAsync()return true end
Players.PlayerRemoving=signal()
local prompts={Enabled=true}
game.GetService=function(self,name)
 if name=="RunService" then return run elseif name=="ContextActionService"then return actions elseif name=="TextChatService"then return chatService end
 if name=="ProximityPromptService" then return prompts end
 return originalService(self,name)
end
Enum.RenderPriority.Camera={Value=200}
player.UserId=101
workspace.CurrentCamera={CameraType="Custom",CameraSubject="Original",CFrame=CFrame.new(Vector3.new(0,20,40)),Focus=CFrame.new(Vector3.zero),FieldOfView=70,FieldOfViewMode="Diagonal",ViewportSize=Vector2.new(1280,720)}
workspace.CurrentCamera.ScreenPointToRay=function() return {Origin=Vector3.new(0,20,0),Direction=Vector3.new(0,-1,0)} end
UIS.GetMouseLocation=function() return Vector2.new(100,100) end
local Renderer=require("TankRenderer")
local renderers={}
local effects=0
local effectOrigin,effectDirection
Renderer.new=function(id,kind,weapon)
 local renderer={tankType=kind,weaponId=weapon,update=function() end,resetPose=function(self,state) self.position=state.position end,destroy=function(self) self.destroyed=true end}
 table.insert(renderers,renderer);return renderer
end
Renderer.shot=function(origin,direction)effects+=1;effectOrigin=origin;effectDirection=direction end
local humanoid={Health=100}
player.Character={FindFirstChildOfClass=function()return humanoid end}
local client=require("RoyaleClient").start()
client.chat.box.ReleaseFocus=function(self)
 assert(chatBar.TextBox~=self,"Roblox reserves ReleaseFocus for its registered chat box")
end
local fireControl=remotes.RoyaleControl.OnClientEvent.Fire
remotes.RoyaleControl.OnClientEvent.Fire=function(event,value)
 if value.requestId==nil then value.requestId=client.session.requestId end
 fireControl(event,value)
end
check(requests[#requests].name=="RoyaleControl" and requests[#requests].args[1]=="Sync","default Royale client requests authoritative admission state")
if run:IsStudio() then
 local toggle=named("PlaygroundBWExecution")
 check(toggle.Text=="BW Execution: ON","diagnostic button renders the server's initial state")
 toggle.Activated:Fire()
 check(requests[#requests].name=="PlaygroundBWExecution" and requests[#requests].args[1]==false and toggle.Text=="BW Execution: ON","click requests OFF without optimistic state changes")
 local execution=remotes.PlaygroundBWExecution
 execution:SetAttribute("Enabled",false);execution:GetAttributeChangedSignal("Enabled"):Fire()
 check(toggle.Text=="BW Execution: OFF","server replication updates the diagnostic button")
else
 for _,widget in created do assert(widget.Name~="PlaygroundBWExecution","published HUD has no diagnostic toggle")end
end
remotes.RoyaleControl.OnClientEvent:Fire({revision=1,mode="OnFoot"})
local shift={KeyCode=Enum.KeyCode.LeftShift}
local sprint=bindings.BattleWorksSprint
check(sprint(nil,Enum.UserInputState.Begin,shift)==Enum.ContextActionResult.Sink
 and requests[#requests].name=="RoyaleSprint" and requests[#requests].args[1]==true,"on-foot Shift requests sprint")
sprint(nil,Enum.UserInputState.End,shift)
check(requests[#requests].args[1]==false,"Shift release requests normal walking")
local state=require("TankSimulation").new(Vector3.zero,"Boomer");state.public=true;state.controlEpoch=2
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{
 ["101"]={royale=true,selected="public:1",score={name="Driver",kills=0,deaths=1}},
 ["102"]={royale=true,score={name="Leader",kills=1,deaths=0}},
},1,{{name="Duelist",kills=2,deaths=0},{name="Wallflower",kills=0,deaths=0}})
local scoreText=named("ScoreboardRows").Text
check(named("PlaygroundScoreboard").Visible and scoreText:find("Duelist")==1
 and scoreText:find("@Leader",1,true) and scoreText:find("Wallflower",1,true),"scoreboard ranks personalities and players together and includes zero scores")
local initial=workspace.CurrentCamera.CFrame
frame(1/30)
check(#renderers==1 and not named("TankHUD").Enabled and workspace.CurrentCamera.CameraType=="Custom","on-foot players see public tank art without activating its HUD/camera")
check(defaultControls.controlsEnabled and defaultTouchGui.Enabled,"on-foot native movement and touch controls remain available")
local function inputCount()local n=0;for _,r in requests do if r.name=="Input"then n+=1 end end;return n end
local function lastInput()for i=#requests,1,-1 do if requests[i].name=="Input"then return requests[i]end end end
local before=inputCount()
UIS.InputBegan:Fire({KeyCode=Enum.KeyCode.W,UserInputType=Enum.UserInputType.Keyboard},false);frame(1/30)
check(inputCount()==before,"on-foot held keys cannot send tank input, even when a stale snapshot selects a tank")
local previousSnapshot=table.clone(state);previousSnapshot.controlEpoch=1
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=previousSnapshot},{})
remotes.RoyaleControl.OnClientEvent:Fire({revision=2,mode="Tank",selected="public:1",epoch=2,manualInput=true,sandbox=true})
check(sprint(nil,Enum.UserInputState.Begin,shift)==Enum.ContextActionResult.Pass,"tank controls retain Shift")
frame(1/30)
check(named("TankHUD").Enabled and not client.gui.Enabled and not defaultControls.controlsEnabled,"server occupancy activates tank HUD and disables native character controls")
check(not prompts.Enabled,"entering a tank hides local proximity prompts")
check(lastInput().args[1].throttle==0 and lastInput().args[3]==2,"entry clears held keys and stamps authoritative control lease")
UIS.InputBegan:Fire({KeyCode=Enum.KeyCode.W,UserInputType=Enum.UserInputType.Keyboard},false);frame(1/30)
check(lastInput().args[1].throttle==1 and lastInput().args[3]==2,"a fresh key after the seat acknowledgment works before the first matching snapshot")
bindings.BattleWorksExitTank(nil,Enum.UserInputState.Begin)
remotes.RoyaleControl.OnClientEvent:Fire({revision=2,mode="Tank",selected="public:1",epoch=2,manualInput=true,sandbox=true,message="Cannot exit here."})
frame(1/30)
check(lastInput().args[1].throttle==1,"a same-seat rejection preserves the held movement key")
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
frame(1/30)
check(lastInput().args[1].throttle==1 and workspace.CurrentCamera.CameraType==Enum.CameraType.Scriptable,"the first matching snapshot preserves active input and attaches the tank camera")
do
 local cycleKey={KeyCode=Enum.KeyCode.N,UserInputType=Enum.UserInputType.Keyboard}
 UIS.WindowFocusReleased:Fire()
 local beforeCycle=#requests
 UIS.InputBegan:Fire(cycleKey,true)
 check(#requests==beforeCycle,"a UI-processed cycle key cannot change tanks")
 UIS.InputBegan:Fire(cycleKey,false)
 check(requests[#requests].args[1]=="SandboxNext" and requests[#requests].args[4]==2,
  "the first gameplay cycle key works when Studio omits the focus-return event")
end
named("Run").Activated:Fire()
local firstRun=requests[#requests]
check(firstRun.name=="BWRun" and firstRun.args[3]=="public:1" and firstRun.args[4]==2,"BW editor Run carries the occupied public tank lease")
state.bwRequestId=firstRun.args[2];state.bwRunRequestId=firstRun.args[2];frame(1/30)
local function exitAndEnter(revision,epoch)
 remotes.RoyaleControl.OnClientEvent:Fire({revision=revision,mode="OnFoot"})
 check(defaultControls.controlsEnabled and defaultTouchGui.Enabled and not named("TankHUD").Enabled and client.gui.Enabled,"exit restores native movement, touch UI and on-foot presentation")
 check(prompts.Enabled,"exiting restores on-foot proximity prompts")
 check(workspace.CurrentCamera.CameraType=="Custom" and workspace.CurrentCamera.CameraSubject==humanoid,"exit restores character camera subject/type")
 local total=inputCount();frame(1/30);check(total==inputCount(),"abandoned tank receives no more input")
 remotes.RoyaleControl.OnClientEvent:Fire({revision=revision-1,mode="Tank",selected="public:1",epoch=epoch-2})
 check(not named("TankHUD").Enabled,"out-of-order occupancy cannot reactivate a stale tank")
 state.controlEpoch=epoch
 state.bwRequestId=0;state.bwRunRequestId=0
 remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{["101"]={royale=true}})
 remotes.RoyaleControl.OnClientEvent:Fire({revision=revision+1,mode="Tank",selected="public:1",epoch=epoch})
 frame(1/30)
 check(not lastInput().args[1].fire and lastInput().args[1].throttle==0,"re-entry starts with released controls")
 check(workspace.CurrentCamera.CameraType==Enum.CameraType.Scriptable,"a replacement Tank lease restores the tank camera without input")
end
local reentryDraft='print("unsaved re-entry draft")'
named("Source").Text=reentryDraft
named("Source"):GetPropertyChangedSignal("Text"):Fire()
GuiService.SelectedObject=named("ToggleBW")
exitAndEnter(3,4)
check(GuiService.SelectedObject==nil,"exit clears tank-owned GUI selection without a click")
remotes.BWRuntimeState.OnClientEvent:Fire("public:1",{controlEpoch=4,generation=state.generation,requestId=0,
 source={text='print("stock")',kind="Personality",name="Stock"}})
check(named("Source").Text==reentryDraft,"re-entering the same seat preserves an unsaved draft when source arrives")
named("Run").Activated:Fire()
local secondRun=requests[#requests]
check(secondRun.name=="BWRun" and secondRun.args[2]>firstRun.args[2] and secondRun.args[4]==4,"BW request IDs remain monotonic across leases so old log/Stop fences cannot suppress a new program")
state.bwRequestId=secondRun.args[2];state.bwRunRequestId=secondRun.args[2];frame(1/30)
UIS.PreferredInput=Enum.PreferredInput.Gamepad;UIS.preferredSignal:Fire()
UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.Thumbstick1,Position=Vector3.new(0,1,0)})
UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.Gamepad1,KeyCode=Enum.KeyCode.ButtonR2,Position=Vector3.new(0,0,1)})
frame(1/30)
check(lastInput().args[1].throttle==1 and lastInput().args[1].fire,"gamepad drives/fires through existing provider")
-- An Exit press on the destroyed lease can overtake the replacement notification.
local beforeDeathRequest=client.session.requestId
bindings.BattleWorksExitTank(nil,Enum.UserInputState.Begin)
local pendingExit=client.session.requestId
check(pendingExit==beforeDeathRequest+1,"exit input captures the pre-respawn lease")
remotes.RoyaleControl.OnClientEvent:Fire({revision=6,mode="Tank",selected="public:1",epoch=6,requestId=beforeDeathRequest})
exitAndEnter(5,6)
UIS.PreferredInput=Enum.PreferredInput.Touch;UIS.preferredSignal:Fire()
local drive=named("Drive");drive.AbsoluteSize=Vector2.new(160,160);drive.AbsolutePosition=Vector2.zero
local function finger(x,y)return {UserInputType=Enum.UserInputType.Touch,Position=Vector3.new(x,y,0),GetPropertyChangedSignal=function()return signal()end}end
drive.InputBegan:Fire(finger(80,8));named("Fire").InputBegan:Fire(finger(200,100));frame(1/30)
check(lastInput().args[1].throttle>.5 and lastInput().args[1].fire,"touch drive/fire paths remain usable in occupied tank")
exitAndEnter(7,8)
state.course={phase="Complete",elapsed=28.5,hits=3,required=3}
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{["101"]={royale=true}})
check(named("ProvingGroundsHUD").Visible and named("Restart Course").Text=="Replay","a completed run offers Replay")
named("Restart Course").Activated:Fire()
check(courseActions[1][1]=="Restart" and courseActions[1][2]=="public:1" and courseActions[1][3]==8,"replay uses the current possession lease")
state.course=nil
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{["101"]={royale=true}})
check(not named("ProvingGroundsHUD").Visible,"the course HUD only shows for an active run")
UIS.WindowFocusReleased:Fire();frame(1/30)
check(not lastInput().args[1].fire and lastInput().args[1].throttle==0,"window focus loss releases all tank intent")
local beforeRefocus=#requests
bindings.BattleWorksExitTank(nil,Enum.UserInputState.Cancel)
bindings.BattleWorksExitTank(nil,Enum.UserInputState.Begin)
check(#requests==beforeRefocus,"unfocused or canceled input cannot eject the player")
UIS.WindowFocused:Fire();frame(1/30)
check(not lastInput().args[1].fire,"focus restoration cannot revive a held trigger")
named("ReturnToMainMenu").Activated:Fire()
check(requests[#requests].name=="RoyaleControl" and requests[#requests].args[1]=="Exit" and requests[#requests].args[3]=="public:1" and requests[#requests].args[4]==8,"touch/mouse Exit action requests current server occupancy release")
local beforeKeyExit=#requests
bindings.BattleWorksExitTank(nil,Enum.UserInputState.Begin)
check(#requests==beforeKeyExit+1 and requests[#requests].args[1]=="Exit" and requests[#requests].args[4]==8,"F/controller B can exit the current lease after regaining focus")
remotes.RoyaleControl.OnClientEvent:Fire({revision=9,mode="OnFoot"})
local total=#created
for i=1,6 do exitAndEnter(9+i*2,8+i*2)end
check(#created==total,"rapid switching reuses one renderer/input/HUD/camera instead of duplicating listeners or widgets")
remotes.RoyaleControl.OnClientEvent:Fire({revision=99,mode="OnFoot"})
local effectsBefore=effects
remotes.Shot.OnClientEvent:Fire("public:1",Vector3.zero,Vector3.new(0,0,-1),"Boomer",0)
check(effects==effectsBefore+1,"on-foot clients continue seeing shared battle firing effects")
check(effectOrigin==Vector3.zero and effectDirection.Z== -1,"shot effects retain authoritative release origin/direction")
check(#renderers==1,"public tank renderer persists through all occupancy changes")
if run:IsStudio()then
 local redraw={Name="RedrawMap",IsA=function(_,kind)return kind=="RemoteEvent"end,FireServer=function(_,...)table.insert(requests,{name="RedrawMap",args={...}})end}
 remotes.RedrawMap=redraw;network.ChildAdded:Fire(redraw)
 named("RedrawMap").Activated:Fire()
 check(requests[#requests].name=="RedrawMap","a late optional Studio tool binds without delaying gameplay startup")
end
-- The actual existing shell is created once, and its first action returns to
-- the same Royale session without allocating a second battle client.
local background=require("MenuBackground")
local createBackground=background.new
local previousRequest=client.session.requestId
background.new=function() error("injected menu startup failure") end
named("RoyaleMainMenu").Activated:Fire()
check(client.session.mode=="Battle" and client.session.requestId==previousRequest and client.navigation.Enabled,
 "menu startup failure leaves the current Playground session and navigation active")
background.new=createBackground
local labScreen=Shell.ShellInnovationLab
Shell.ShellInnovationLab=nil
named("RoyaleMainMenu").Activated:Fire()
Shell.ShellInnovationLab=labScreen
local shell=client.getShell()
local menuRequest=client.session.requestId
check(shell and shell.manager.current=="MainMenu" and requests[#requests].args[1]=="Menu","battlefield Main Menu opens the existing shell and requests server departure")
check(shell.gui.Enabled and shell.manager:get("MainMenu").frame.Visible,"Playground menu is visible without requiring the Lab screen module")
check(not client.navigation.Enabled and not defaultControls.controlsEnabled and not named("TankHUD").Enabled,"menu suspends native movement and every battlefield control layer")
remotes.RoyaleControl.OnClientEvent:Fire({revision=100,mode="Menu",requestId=menuRequest})
remotes.RoyaleControl.OnClientEvent:Fire({revision=101,mode="Tank",selected="public:1",epoch=20,requestId=menuRequest-1})
check(shell.manager.current=="MainMenu" and not named("TankHUD").Enabled,"late occupancy from before menu departure cannot reopen controls")
check(not defaultControls.controlsEnabled,"the menu acknowledgment leaves native movement disabled")
UIS.MouseBehavior=Enum.MouseBehavior.LockCenter;UIS.MouseIconEnabled=false
named("EditPlayground").Activated:Fire()
check(shell.manager.current=="WorldEditor","Edit Playground opens the world editor directly from the menu")
check(UIS.MouseBehavior==Enum.MouseBehavior.Default and UIS.MouseIconEnabled,"editor entry clears leftover turret mouse capture")
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
remotes.RoyaleControl.OnClientEvent:Fire({revision=101,mode="Tank",selected="public:1",epoch=20,requestId=menuRequest-1})
check(not client.navigation.Enabled and not defaultControls.controlsEnabled and not named("TankHUD").Enabled and UIS.MouseIconEnabled,
 "late Playground traffic cannot restore gameplay controls in the editor")
do
 local view=shell.manager:get("WorldEditor").view
 local field=view.name
 field.Visible=true
 field.CaptureFocus=function(self)
  UIS.focusedTextBox=self
  UIS.TextBoxFocused:Fire(self)
 end
 field.ReleaseFocus=function(self)
  if UIS.focusedTextBox==self then UIS.focusedTextBox=nil end
 end
 field:CaptureFocus()
 view.markerSections.race.instructions.Activated:Fire()
 check(view.zoneGuide and UIS.focusedTextBox==nil,"the setup guide temporarily takes ownership from the editor field")
 view:closeZoneGuide()
 check(UIS.focusedTextBox==field,"closing the guide inside the editor restores its field")
 view.markerSections.race.instructions.Activated:Fire()
 shell.home()
 check(UIS.focusedTextBox==nil,"leaving the editor with the guide open cannot refocus a hidden field")
end
check(shell.manager.current=="MainMenu" and shell.gui.Enabled,"returning from the editor restores the visible main menu")
local main=shell.manager:get("MainMenu")
check(main.buttons[1].Text=="The Playground","main screen clearly offers the shared running Royale")
main.buttons[1].Activated:Fire()
check(requests[#requests].args[1]=="Join" and client.session.mode=="Joining","main screen The Playground requests authoritative re-entry")
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
remotes.RoyaleControl.OnClientEvent:Fire({revision=102,mode="OnFoot"})
check(shell.manager.current=="Battle" and client.navigation.Enabled and defaultControls.controlsEnabled and not named("TankHUD").Enabled,"return to Royale resumes on foot with native controls and shared tank rendering")
check(bindings.BattleWorksShellNavigation(nil,Enum.UserInputState.Begin,{KeyCode=Enum.KeyCode.ButtonB})==Enum.ContextActionResult.Pass,"shell does not steal Royale's controller-B tank exit binding")
-- The server can already be in Playground and acknowledge a new Join
-- under the same lease. A missing departure ACK must not strand the shell.
named("RoyaleMainMenu").Activated:Fire()
main.buttons[1].Activated:Fire()
remotes.RoyaleControl.OnClientEvent:Fire({revision=102,mode="OnFoot"})
check(client.session.mode=="Battle" and client.navigation.Enabled and defaultControls.controlsEnabled,
 "a new Join acknowledgment restores gameplay even when the lease revision is unchanged")
state.controlEpoch=22
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
remotes.RoyaleControl.OnClientEvent:Fire({revision=103,mode="Tank",selected="public:1",epoch=22,manualInput=true})
check(named("TankHUD").Enabled and client.navigation.Enabled,"Main Menu action remains available while driving")
do
 local previousInput=UIS.PreferredInput
 UIS.PreferredInput=Enum.PreferredInput.KeyboardAndMouse;UIS.preferredSignal:Fire()
 local key={KeyCode=Enum.KeyCode.W,UserInputType=Enum.UserInputType.Keyboard}
 UIS.InputBegan:Fire(key,false);frame(1/30)
 check(lastInput().args[1].throttle==1,"a new driving key works after the editor to Training Grounds handoff")
 UIS.InputEnded:Fire(key)
 UIS.PreferredInput=previousInput;UIS.preferredSignal:Fire()
end
named("RoyaleMainMenu").Activated:Fire()
remotes.RoyaleControl.OnClientEvent:Fire({revision=104,mode="Menu"})
check(shell.manager.current=="MainMenu" and not named("TankHUD").Enabled,"leaving while driving closes tank controls before returning home")
main.buttons[1].Activated:Fire()
local canceledJoin=client.session.requestId
shell.home()
remotes.RoyaleControl.OnClientEvent:Fire({revision=105,mode="OnFoot",requestId=canceledJoin})
check(shell.manager.current=="MainMenu" and not client.navigation.Enabled,"canceling re-entry fences the delayed Join acknowledgment")
remotes.RoyaleControl.OnClientEvent:Fire({revision=106,mode="Menu"})
shell.manager:show("Garage");shell.home()
local widgets=#created
main.buttons[1].Activated:Fire()
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
remotes.RoyaleControl.OnClientEvent:Fire({revision=107,mode="OnFoot"})
named("RoyaleMainMenu").Activated:Fire()
remotes.RoyaleControl.OnClientEvent:Fire({revision=108,mode="Menu"})
check(client.getShell()==shell and #created==widgets,"menu/battle round trips reuse the existing shell, HUD, camera and input providers")
main.buttons[1].Activated:Fire()
remotes.RoyaleControl.OnClientEvent:Fire({revision=109,mode="Tank",selected="public:1",epoch=22,message="Cannot exit here: move onto safe ground away from the cliff edge."})
check(named("RoyaleNotice").Visible and string.find(named("RoyaleNotice").Text,"Cannot exit"),"unsafe-exit reason is visible in battlefield UI")
remotes.RoyaleControl.OnClientEvent:Fire({revision=110,mode="OnFoot"})
check(not named("RoyaleNotice").Visible,"next control acknowledgment clears old hazard feedback")
remotes.RoyaleControl.OnClientEvent:Fire({revision=111,mode="Tank",selected="public:1",epoch=22})
named("MouseAimSelector").Activated:Fire();named("Mouse Direct").Activated:Fire()
check(named("MouseAimSelector"):GetAttribute("MouseAimMode")=="Mouse Direct","in-game selector changes mouse preference")
exitAndEnter(112,24)
check(named("MouseAimSelector"):GetAttribute("MouseAimMode")=="Mouse Direct","mouse preference persists across public tank lease/death-style control changes")
named("MouseAimSelector").Activated:Fire();named("Mouse Points").Activated:Fire()
local editorToggle=named("ToggleBW")
local touchProvider=client.battle.inputController.providers.Touch
check(editorToggle.AnchorPoint.Y==1 and editorToggle.Position.Y.Scale==1 and editorToggle.Position.Y.Offset==-12,"BW Editor is docked along the bottom of the tank HUD")
touchProvider.root.Visible=true;touchProvider.root:GetPropertyChangedSignal("Visible"):Fire()
check(-editorToggle.Position.Y.Offset>16+touchProvider.sticks.Drive.frame.Size.Y.Offset,"editor dock clears the touch drive stick")
touchProvider.root.Visible=false;touchProvider.root:GetPropertyChangedSignal("Visible"):Fire()
check(editorToggle.Position.Y.Offset==-12,"editor dock returns to the bottom when touch controls hide")
-- Chat persists across real RoyaleClient control acknowledgments, not a second HUD.
UIS.PreferredInput=Enum.PreferredInput.KeyboardAndMouse;UIS.preferredSignal:Fire()
check(client.chat.ready and client.chat.gui.Enabled and client.chat.window.Target==chatChannel,"production Playground client mounts native global chat both on foot/in tank")
local chatWindow=client.chat.window;local chatWidgets=#created
client.chat:setExpanded(true)
chatBar.IsFocused=true;chatBar:GetPropertyChangedSignal("IsFocused"):Fire()
local beforeExit=#requests
bindings.BattleWorksExitTank(nil,Enum.UserInputState.Begin)
check(#requests==beforeExit,"typing F/B cannot eject through the separate Royale action binding")
UIS.InputBegan:Fire({KeyCode=Enum.KeyCode.W,UserInputType=Enum.UserInputType.Keyboard},false)
UIS.InputBegan:Fire({KeyCode=Enum.KeyCode.C,UserInputType=Enum.UserInputType.Keyboard},false)
frame(1/30)
check(lastInput().args[1].throttle==0 and not lastInput().args[1].fire and lastInput().args[1].turretX==0 and lastInput().args[1].turretY==0,"chat focus emits only neutral gameplay intent through real client routing")
remotes.RoyaleControl.OnClientEvent:Fire({revision=114,mode="OnFoot"})
check(client.chat.gui.Enabled and not defaultControls.controlsEnabled,"death/respawn-style on-foot ACK cannot restore movement through active chat")
state.controlEpoch=26;remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
remotes.RoyaleControl.OnClientEvent:Fire({revision=115,mode="Tank",selected="public:1",epoch=26})
check(client.chat.window==chatWindow and client.battle.inputController.textEntryActive,"switching tanks retains singleton chat/history and native focus lease")
chatBar.IsFocused=false;chatBar:GetPropertyChangedSignal("IsFocused"):Fire()
client.chat:setExpanded(false)
check(not client.battle.inputController.textEntryActive and named("MouseAimSelector"):GetAttribute("MouseAimMode")=="Mouse Points","chat blur restores existing input mode without changing aim preference")
check(not prompts.Enabled,"closing chat while in a tank keeps prompts hidden")
remotes.RoyaleControl.OnClientEvent:Fire({revision=116,mode="OnFoot"})
check(defaultControls.controlsEnabled and client.chat.gui.Enabled,"on-foot native controls and chat resume after text entry")
check(prompts.Enabled,"on-foot prompts return after the tank and chat both release suppression")
client.chat:setExpanded(true)
UIS.focusedTextBox=client.chat.box
client.chat.box.Focused:Fire()
named("RoyaleMainMenu").Activated:Fire();remotes.RoyaleControl.OnClientEvent:Fire({revision=117,mode="Menu"})
check(not client.chat.gui.Enabled and not chatBar.Enabled and not client.battle.inputController.textEntryActive,
 "leaving Playground while native chat has focus disables the chat UI and clears the gameplay focus lease")
named("EditPlayground").Activated:Fire()
check(shell.manager.current=="WorldEditor" and shell.manager:get("WorldEditor").frame.Visible and not client.navigation.Enabled,
 "the Playground editor becomes visible after leaving focused native chat")
UIS.focusedTextBox=nil
shell.home()
main.buttons[1].Activated:Fire();remotes.RoyaleControl.OnClientEvent:Fire({revision=118,mode="OnFoot"})
check(client.chat.window==chatWindow and #created==chatWidgets,"returning to Playground reuses chat across menu transitions without duplicate UI")
state.controlEpoch=30;state.controlMode="Manual";state.bwRunning=false
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
remotes.RoyaleControl.OnClientEvent:Fire({revision=119,mode="Tank",selected="public:1",epoch=30,controlMode="Manual",personality="Marauder"})
check(client.modeSwitch.Visible and client.modeSwitch.Text:find("MANUAL",1,true),"large bottom switch reflects automatic Manual entry")
state.arenaTeam="alpha";state.arenaTeamName="Ice"
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
check(client.modeSwitch.Text:find("Ice",1,true),"bottom HUD identifies the runtime team")
state.arenaTeam="bravo";state.arenaTeamName="Fire"
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
check(client.modeSwitch.Text:find("Fire",1,true) and not client.modeSwitch.Text:find("Ice",1,true),"team assignment updates on the current lease")
state.arenaTeam=nil;state.arenaTeamName=nil
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
check(not client.modeSwitch.Text:find("Fire",1,true),"non-team snapshot clears team identification")
local appearanceTab=named("ConfigureAppearance")
check(not appearanceTab.Active and editorToggle.Text=="Configure Tank","the permanent Configure Tank entry replaces the gear")
state.configurationZone="config:west"
client.battle.inputController:setMouseMode("Mouse Direct")
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
check(appearanceTab.Active and UIS.MouseIconEnabled,"server zone snapshot enables appearance and releases Mouse Direct cursor")
check(editorToggle.Visible and editorToggle.Selectable and editorToggle.Position.X.Scale==.5
 and editorToggle.Position.Y.Offset < client.modeSwitch.Position.Y.Offset-client.modeSwitch.Size.Y.Offset,
 "the bay action is centered above the mode switch at desktop and compact widths")
touchProvider.root.Visible=true;touchProvider.root:GetPropertyChangedSignal("Visible"):Fire()
check(-editorToggle.Position.Y.Offset>16+touchProvider.sticks.Drive.frame.Size.Y.Offset,"the bay action clears touch driving controls")
touchProvider.root.Visible=false;touchProvider.root:GetPropertyChangedSignal("Visible"):Fire()
local function openBay()
 if not named("EditorPanel").Visible then editorToggle.Activated:Fire() end
 named("ConfigureHardware").Activated:Fire()
end
editorToggle.Activated:Fire()
local zoneGui=named("TankHardwareWorkspace")
local zoneRequest=requests[#requests]
check(zoneGui.Visible and zoneRequest.name=="ReadZone" and zoneRequest.args[1]=="public:1" and zoneRequest.args[2]==30,"Configure Tank opens Hardware directly using the current lease")
local bayFrame=named("Tank Configuration")
local bayContent=named("ConfigurationContent")
local bayTabs=named("ConfigurationTabs")
local actionBar=named("ConfigurationActions")
local baySave
for _,widget in created do
 if widget.Name=="SaveBus" and widget.Parent==actionBar then baySave=widget end
end
check(named("HardwareContents").Visible and not named("BusContents").Visible and not named("AppearanceContents").Visible,
 "the blue bay opens on Hardware with the other tabs hidden")
for _,size in {Vector2.new(1180,820),Vector2.new(640,310),Vector2.new(342,650)} do
 bayFrame.AbsoluteSize=size
 bayFrame:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 check(not bayTabs.Visible and bayContent.Position.X.Offset<20 and size.Y+bayContent.Size.Y.Offset>100
  and bayContent.Position.Y.Offset+bayContent.Size.Y.Offset<actionBar.Position.Y.Offset,
  "the embedded content uses the full width between the top tabs and action bar")
end
local beforeTabs=#requests
check(not baySave.Active,"a clean bay leaves Apply disabled")
check(named("ZoneDrivetrain").Parent.Name=="MobilityEquipmentRow" and named("ZoneWeapon").Parent.Name=="WeaponEquipmentRow",
 "equipment actions are embedded in their matching rows")
named("ZoneDrivetrain").Activated:Fire()
check(baySave.Active,"changing eligible equipment enables Apply")
named("ZoneWeapon").Activated:Fire()
named("ConfigureBus").Activated:Fire()
check(named("BusContents").Visible and not named("HardwareContents").Visible
 and baySave.Parent==actionBar and named("CloseConfiguration").Parent==actionBar
 and named("AcceptTankAssignment").Parent==actionBar,"tab changes keep all actions in the fixed action bar")
for _,widget in created do
 if widget.ClassName=="ScrollingFrame" then
  local ancestor=widget.Parent
  while ancestor and ancestor~=bayContent do ancestor=ancestor.Parent end
  check(ancestor==nil,"the blue bay uses one scrolling content area")
 end
end
local allocationSlider
for _,widget in created do
 if widget.Name=="Slider" and widget.Parent.Name=="Allocation_weapon" then allocationSlider=widget end
end
check(allocationSlider~=nil,"the bus panel provides a weapon allocation slider")
local beforeSliders=#requests
allocationSlider.InputBegan:Fire({UserInputType=Enum.UserInputType.MouseButton1,Position=Vector3.new(allocationSlider.AbsoluteSize.X*.4,0,0)})
UIS.InputEnded:Fire({UserInputType=Enum.UserInputType.MouseButton1,KeyCode=Enum.KeyCode.Unknown})
local tuningSlider
for _,widget in created do
 if widget.Name=="Slider" and widget.Parent.Name=="Device_weapon" then tuningSlider=widget end
end
check(tuningSlider~=nil and allocationSlider.Parent.Parent.Parent.Parent.Name=="BusConfiguration"
 and tuningSlider.Parent.Parent.Parent.Name=="DeviceConfiguration","allocation and tuning are in simultaneous separate panels")
local tuneTouch={UserInputType=Enum.UserInputType.Touch,KeyCode=Enum.KeyCode.Unknown,Position=Vector3.new(tuningSlider.AbsoluteSize.X*.8,0,0)}
tuningSlider.InputBegan:Fire(tuneTouch)
UIS.InputEnded:Fire(tuneTouch)
check(#requests==beforeSliders and beforeSliders==beforeTabs,"tab and slider changes send no server requests")
named("ConfigureAppearance").Activated:Fire()
check(named("AppearanceContents").Visible and not named("BusContents").Visible,"Appearance is the only visible content tab")
for _,widget in created do
 if widget.Name=="primary" and widget.Parent.Name=="TankPaint" then widget.Text="#AA5032" end
end
local custom=named("Custom_secondary")
check(custom.Text=="CUSTOM" and custom.Position.Y.Offset==138,"the custom button is on the secondary swatch row")
custom.Activated:Fire()
local pickerPanel=named("TankColorPicker")
check(pickerPanel.Visible,"CUSTOM opens the existing visual color controls")
local hue,plane=named("Hue"),named("SaturationValue")
hue.InputBegan:Fire({UserInputType=Enum.UserInputType.MouseButton1,Position=Vector3.new(hue.AbsoluteSize.X/2,0,0)})
UIS.InputEnded:Fire({UserInputType=Enum.UserInputType.MouseButton1,KeyCode=Enum.KeyCode.Unknown})
local touch={UserInputType=Enum.UserInputType.Touch,KeyCode=Enum.KeyCode.Unknown,Position=Vector3.new(plane.AbsoluteSize.X,0,0)}
plane.InputBegan:Fire(touch)
touch.Position=Vector3.new(plane.AbsoluteSize.X,plane.AbsoluteSize.Y/2,0)
UIS.InputChanged:Fire(touch)
UIS.InputEnded:Fire(touch)
check(named("ColorPreview").Text=="#008080","hue click and touch drag update the displayed custom color")
for _,widget in created do
 if widget.Name=="Done" and widget.Parent==pickerPanel then widget.Activated:Fire() end
end
check(not pickerPanel.Visible,"Done collapses the picker before applying the configuration")
named("ConfigureHardware").Activated:Fire()
check(#requests==beforeTabs and named("HardwareContents").Visible,"returning to Hardware retains the pending draft")
baySave.Activated:Fire()
check(requests[#requests].name=="SaveZone" and requests[#requests].args[2]==30,"Apply sends the draft through the live lease route")
local payload=requests[#requests].args[3]
check(payload.allocations.weapon==40 and payload.allocations.drivetrain==20 and payload.allocations.turret==20
 and payload.allocations.scanners==20 and payload.tuning.weapon==.2 and payload.tuning.scanners==.5 and payload.kind=="Rattler"
 and payload.weapon=="weapon.gatling","Apply includes pending hardware, allocation, and tuning from every tab")
local customPaint=payload.paint
check(customPaint and customPaint.primary=="AA5032" and customPaint.secondary=="008080" and customPaint.trim=="FFBD59",
 "Apply sends all three validated cosmetic colors through the bay")
named("ConfigureAppearance").Activated:Fire()
for _,widget in created do
 if widget.Name=="primary" and widget.Parent.Name=="TankPaint" then widget.Text="#112233" end
end
named("ConfigureBus").Activated:Fire()
local beforeConfirm=#requests
named("AcceptTankAssignment").Activated:Fire()
check(named("AssignmentConfirmation").Visible and named("AssignmentConfirmation").Text:find("one%-time"),"starter selection opens a permanent assignment confirmation")
named("CancelTankAssignment").Activated:Fire()
check(#requests==beforeConfirm and named("AcceptTankAssignment").Visible and named("BusContents").Visible,
 "cancel restores the previous tab without changing the draft or consuming the claim")
named("AcceptTankAssignment").Activated:Fire()
named("TankAssignmentName").Text="Merlin"
named("ConfirmTankAssignment").Activated:Fire()
check(requests[#requests].name=="AcceptAssignmentZone" and requests[#requests].args[3].name=="Merlin"
 and requests[#requests].args[3].paint.primary=="112233" and requests[#requests].args[3].kind=="Rattler"
 and requests[#requests].args[3].allocations.weapon==40 and not named("AcceptTankAssignment").Visible,
 "confirmation sends all pending sections and hides the consumed assignment action")
named("CloseEditor").Activated:Fire()
access="Borrower"
openBay()
check(not named("TabAppearance").Visible and not named("ZoneDrivetrain").Visible and not named("ZoneWeapon").Visible
 and not baySave.Visible and not named("AcceptTankAssignment").Visible,
 "borrowers see installed hardware and bus information without edit or assignment controls")
named("CloseEditor").Activated:Fire()
access="Owner"
openBay()
check(named("TabAppearance").Visible and named("TabBus").Visible and not named("ZoneDrivetrain").Visible
 and baySave.Visible and not named("AcceptTankAssignment").Visible,
 "owners can apply bus and appearance changes while equipment and assignment stay locked")
named("ConfigureAppearance").Activated:Fire()
check(named("OwnedTankName").Text=="Merlin" and named("OwnedTankName").Visible,"the existing rename control is in Appearance")
for _,widget in created do
 if widget.Name=="primary" and widget.Parent.Name=="TankPaint" then widget.Text="#112233" end
end
named("CloseEditor").Activated:Fire()
check(named("UnsavedBayChanges").Parent~=nil,"closing dirty appearance prompts before discarding")
for _,widget in created do
 if widget.Name=="Cancel" then
  local ancestor=widget.Parent
  while ancestor and ancestor~=named("UnsavedBayChanges") do ancestor=ancestor.Parent end
  if ancestor then widget.Activated:Fire();break end
 end
end
check(zoneGui.Visible,"cancel preserves the open bay draft")

access="Recruit"
local beforeAuto=#requests
client.modeSwitch.Activated:Fire()
check(#requests==beforeAuto,"Auto button is inhibited in the protected zone")
state.configurationZone=nil
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
check(not appearanceTab.Active and not zoneGui.Visible and client.battle.inputController.externalControl,"leaving closes the bay and keeps controls suspended while Configure Tank is open")
check(editorToggle.Position.X.Scale==1 and editorToggle.Position.Y.Offset==-12,"leaving the bay restores the regular HUD dock")
named("CloseEditor").Activated:Fire()
check(not client.battle.inputController.externalControl and not UIS.MouseIconEnabled,"closing Configure Tank restores manual controls and mouse capture")
client.modeSwitch.Activated:Fire()
check(requests[#requests].name=="RoyaleControl"and requests[#requests].args[1]=="Auto"and requests[#requests].args[4]==30,"switch requests Auto using current authoritative lease")
local sourceRequested=false
for _,request in requests do if request.name=="BWRuntimeState"and request.args[1]=="Source"then sourceRequested=true end end
check(sourceRequested,"authoritative control ACK requests source after client begins accepting tank packets")
local pendingRequests=#requests;client.modeSwitch.Activated:Fire()
check(#requests==pendingRequests,"rapid duplicate toggle waits for authoritative acknowledgment")
state.controlEpoch=31;state.controlMode="Auto";state.bwRunning=true
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
remotes.RoyaleControl.OnClientEvent:Fire({revision=120,mode="Tank",selected="public:1",epoch=31,controlMode="Auto",personality="Marauder"})
frame(1/30)
check(client.modeSwitch.Text:find("AUTO",1,true)and client.battle.inputController.externalControl,"Auto mode suspends manual providers while keeping tank camera")
client.modeSwitch.Activated:Fire()
check(requests[#requests].args[1]=="Manual"and requests[#requests].args[4]==31,"same touch/click button requests Manual with refreshed lease")
state.controlEpoch=32;state.controlMode="Manual";state.bwRunning=false
remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
remotes.RoyaleControl.OnClientEvent:Fire({revision=121,mode="Tank",selected="public:1",epoch=32,controlMode="Manual",personality="Marauder"})
local hardwareButton=named("Hardware")
do
 local Classes=require("TankClasses")
 local Components=require("VehicleComponents")
 local Hardware=require("BWChassis")
 local oldKind,oldAssembly,oldWeapon=state.tankType,state.assembly,state.weaponId
 for _,class in Classes.Order do
  for _,mobility in {"mobility.wheels","mobility.tracks"} do
   local assembly=Components.classAssembly(class,mobility,"weapon.cannon")
   local profile=Components.resolve(assembly)
   local config=assert(Hardware.fromCategories({
    allocations={drivetrain=20,turret=20,weapon=20,scanners=20},tuning={weapon=.5,scanners=.5},
   },profile,profile.Computer.Tier))
   state.tankType=assembly.Id;state.assembly=Components.encodeAssembly(assembly);state.weaponId=assembly.Weapon
   remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
   remotes.BWRuntimeState.OnClientEvent:Fire("public:1",{configuration=config,controlEpoch=32})
   frame(1/30)
   check(hardwareButton.Text==string.format("Hardware Configuration / %d threads",profile.Computer.threads),
    "the occupied tank's Bunny editor shows its actual thread capacity")
  end
 end
 state.tankType=oldKind;state.assembly=oldAssembly;state.weaponId=oldWeapon
 remotes.Snapshot.OnClientEvent:Fire({["public:1"]=state},{})
 remotes.BWRuntimeState.OnClientEvent:Fire("public:1",{configuration=Hardware.default("Bunny"),controlEpoch=32})
 frame(1/30)
end
local hardwareBox=named("HardwareConfiguration")
hardwareBox.ReleaseFocus=function(self)
 if UIS.focusedTextBox==self then UIS.focusedTextBox=nil end
end
local function focusHardware()
 UIS.focusedTextBox=hardwareBox
 UIS.TextBoxFocused:Fire(hardwareBox)
 check(client.battle.inputController.suspended,"hardware typing suspends gameplay")
end
editorToggle.Activated:Fire()
hardwareButton.Activated:Fire()
check(hardwareButton.Text=="Edit BW Code","hardware view offers a clear return to the code editor")
focusHardware()
hardwareButton.Activated:Fire()
check(hardwareButton.Text=="Hardware Configuration / 1 threads","code view names the hardware destination")
check(UIS.focusedTextBox==nil,"leaving the hardware panel releases its hidden text box")
hardwareButton.Activated:Fire()
focusHardware()
named("CloseEditor").Activated:Fire()
frame(1/30)
UIS.InputBegan:Fire({KeyCode=Enum.KeyCode.W,UserInputType=Enum.UserInputType.Keyboard},false)
frame(1/30)
check(UIS.focusedTextBox==nil and lastInput().args[1].throttle==1,"closing editor restores keyboard motion even without a focus-release signal")
bindings.BattleWorksExitTank(nil,Enum.UserInputState.Begin)
check(requests[#requests].name=="RoyaleControl" and requests[#requests].args[1]=="Exit","F exits the tank without an alt-tab after closing the editor")
remotes.RoyaleControl.OnClientEvent:Fire({revision=122,mode="OnFoot"})
check(not client.modeSwitch.Visible,"switch hides outside occupancy")
remotes.RoyaleControl.OnClientEvent:Fire({revision=123,mode="Tank",selected="owned:101:merlin",epoch=1,
 controlMode="Manual",canSwitchMode=true,canRunEditorDraft=true,tankName="Merlin II"})
check(client.modeSwitch.Visible and client.modeSwitch.Text:find("Merlin II",1,true),"owned tank exposes its named mode switch without a public personality")
local ownedDraft='print("Latest owner draft")'
named("Source").Text=ownedDraft
named("Source"):GetPropertyChangedSignal("Text"):Fire()
frame(1/30)
client.modeSwitch.Activated:Fire()
check(requests[#requests].args[1]=="Auto" and requests[#requests].args[3]=="owned:101:merlin"
 and requests[#requests].args[5]==ownedDraft,"owned Auto submits the editor draft with the current lease")
named("ToggleBW").Activated:Fire()
named("ProgramLibrary").Activated:Fire()
local savedRow=named("SavedProgram")
check(savedRow.Text:find("Incompatible",1,true),"library rows show compatibility")
savedRow.Activated:Fire()
named("ApplyProgram").Activated:Fire()
check(named("ProgramConfirmation").Visible,"replacing a dirty draft asks first")
named("Discard").Activated:Fire()
check(named("Source").Text==libraryProgram.source and requests[#requests].name~="BWRun","applying incompatible source does not execute it")
check(named("ProgramLibraryPanel").Visible,"Use Program keeps the library open")
local beforeEditing=#requests
named("EditSelectedProgram").Activated:Fire()
local ranWhileEditing=false
for index=beforeEditing+1,#requests do if requests[index].name=="BWRun" then ranWhileEditing=true end end
check(named("TankConfigurationBody").Visible and not named("ProgramLibraryPanel").Visible and not ranWhileEditing,
 "Edit in BW Code opens the selected source without submitting Run")
named("File").Activated:Fire()
check(named("BWFileMenu").Visible and named("AutosaveProgram").Parent==named("BWFileMenu"),"code File menu owns autosave")
named("AutosaveProgram").Activated:Fire()
named("Source").Text="with thread("
named("Source"):GetPropertyChangedSignal("Text"):Fire()
named("Run").Activated:Fire()
check(#libraryWrites==1 and libraryWrites[1].id=="test-program" and libraryWrites[1].source=="with thread("
 and requests[#requests].name=="BWRun" and requests[#requests].args[1]=="with thread(",
 "Run autosaves exact invalid source to the selected program before execution")
local ownedState=table.clone(state)
ownedState.controlEpoch=1;ownedState.bwRunning=false;ownedState.controlMode="Manual"
local function acceptLastRun()
 ownedState.bwRequestId=requests[#requests].args[2]
 ownedState.bwRunRequestId=ownedState.bwRequestId
 remotes.Snapshot.OnClientEvent:Fire({["owned:101:merlin"]=ownedState},{})
 frame(1/30)
end
acceptLastRun()
named("ConfigureBW Code").Activated:Fire()
named("File").Activated:Fire()
named("NewProgram").Activated:Fire()
named("Source").Text="print(23)"
named("Source"):GetPropertyChangedSignal("Text"):Fire()
named("Run").Activated:Fire()
check(#libraryWrites==1 and named("BWFileMenu").Visible and named("ProgramName").Visible and named("ProgramName").Text=="",
 "an unnamed program prompts for an autosave destination before submission")
check(named("CancelProgramSave").Visible,"the naming dialog provides a visible Cancel button")
named("ProgramName").Text="Do not save"
named("CancelProgramSave").Activated:Fire()
check(not named("BWFileMenu").Visible and named("Source").Text=="print(23)" and #libraryWrites==1,
 "Cancel leaves the draft intact and drops the pending save and test")
named("File").Activated:Fire();named("SaveProgram").Activated:Fire()
UIS.InputBegan:Fire({KeyCode=Enum.KeyCode.Escape,UserInputType=Enum.UserInputType.Keyboard},true)
check(not named("BWFileMenu").Visible and named("Source").Text=="print(23)" and #libraryWrites==1,
 "Escape dismisses explicit first Save even while typing its name")
named("Run").Activated:Fire()
named("ProgramName").Text="Separate experiment"
named("SaveProgram").Activated:Fire()
check(#libraryWrites==2 and not libraryWrites[2].id and libraryWrites[2].name=="Separate experiment","naming an experiment establishes a new destination")
acceptLastRun()
named("Source").Text="print(24)"
named("Source"):GetPropertyChangedSignal("Text"):Fire()
named("Run").Activated:Fire()
check(#libraryWrites==3 and libraryWrites[3].id=="fork" and libraryWrites[3].revision==1
 and libraryWrites[3].source=="print(24)","repeated autosave updates the destination rather than creating another program")
acceptLastRun()
named("Source").Text="print(25)";named("Source"):GetPropertyChangedSignal("Text"):Fire()
named("ProgramLibrary").Activated:Fire()
named("SavedProgram").Activated:Fire();named("ApplyProgram").Activated:Fire()
duringLibrarySave=function()
 named("Source").Text="print(26)";named("Source"):GetPropertyChangedSignal("Text"):Fire()
end
named("Save").Activated:Fire()
duringLibrarySave=nil
check(libraryWrites[4].source=="print(25)" and named("Source").Text=="print(26)",
 "a save-before-replace acknowledgement cannot discard a newer edit")
do
 local function runs()
  local total=0
  for _,request in requests do if request.name=="BWRun" then total+=1 end end
  return total
 end
 named("EditSelectedProgram").Activated:Fire()
 if named("ProgramConfirmation").Visible then named("Cancel").Activated:Fire() end
 named("ConfigureBW Code").Activated:Fire()
 local before=runs()
 librarySaveFailure="Could not confirm save."
 named("Run").Activated:Fire()
 check(#libraryWrites==5 and runs()==before and named("Source").Text=="print(26)"
  and named("ProgramSaveStatus").Text:find(librarySaveFailure,1,true),"failed autosave reports failure and keeps the draft without running")
 librarySaveFailure=nil
 named("AutosaveProgram").Activated:Fire()
 named("Run").Activated:Fire()
 check(#libraryWrites==5 and runs()==before+1,"testing with autosave off leaves the stored program untouched")
 acceptLastRun()
end

do
 ownedState.bwRunning=true
 ownedState.controlMode="Auto"
 remotes.Snapshot.OnClientEvent:Fire({["owned:101:merlin"]=ownedState},{})
 frame(1/30)
 local panel=named("EditorPanel")
 local position,size=panel.Position,panel.Size
 local before=#requests
 named("ProgramLibrary").Activated:Fire()
 check(named("ProgramLibraryPanel").Visible and not named("TankConfigurationBody").Visible,"Programs uses the shared panel without a code editor")
 check(named("SaveProgram").Parent==named("BWFileMenu") and named("EditSelectedProgram").Visible~=false,"library offers editing without the working file controls")
 check(named("ConfigurationTabs").Position.Y.Offset>=31 and named("EditorTitleBar").Text:find("Configure Tank",1,true),"Configure Tank title clears the tab strip")
 panel.AbsoluteSize=Vector2.new(320,260);panel:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 local listSize=named("SavedPrograms").Size.Y
 check(150*listSize.Scale+listSize.Offset>=65,"compact Programs retains a usable list")

 named("CompatibilityFilter").Activated:Fire()
 named("ConfigureHardware").Activated:Fire()
 check(named("HardwarePanel").Visible,"Hardware can inspect while BW runs")
 named("ConfigureBus").Activated:Fire()
 check(named("HardwarePanel").Visible,"Bus retains the existing read-only hardware view in motion")
 check(not named("ConfigureAppearance").Active,"Appearance still requires an authorized blue-zone lease")
 named("ConfigureBW Guide").Activated:Fire()
 check(named("BWGuideContent").Visible and not named("CloseHandbook").Visible,"the handbook renders as the guide tab")
 named("ConfigureBW Code").Activated:Fire()
 check(named("Source").Text=="print(26)" and named("Stop").Visible,"returning to BW Code preserves the draft and execution controls")
 panel.AbsoluteSize=Vector2.new(550,395);panel:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 local sourceScroll=named("SourceScroll")
 local function y(offset,bodyHeight) return offset.Scale*bodyHeight+offset.Offset end
 local bodyHeight=395+named("ConfigurationContentArea").Size.Y.Offset
 check(y(sourceScroll.Position.Y,bodyHeight)+y(sourceScroll.Size.Y,bodyHeight)<y(named("OlderLogs").Position.Y,bodyHeight),
  "split source viewport and horizontal scrollbar end above log paging controls")
 panel.AbsoluteSize=Vector2.new(320,260);panel:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 local sourceSize=named("SourceScroll").Size.Y
 check(150*sourceSize.Scale+sourceSize.Offset>=78,"compact source editor retains a usable text area")
 named("ToggleBWConsole").Activated:Fire()
 check(named("OutputScroll").Visible and not named("SourceScroll").Visible,"compact console can be inspected separately")
 named("ToggleBWConsole").Activated:Fire()

 check(panel.Position==position and panel.Size==size,"none of the tabs changes the shared window dimensions or position")
 for index=before+1,#requests do
  check(requests[index].name~="BWRun" and requests[index].name~="BWStop","tabs never submit an execution command")
 end
end




do
 local platform=Instance.new("Part")
 platform.Parent=arena;platform.CanCollide=true
 platform:SetAttribute("CharacterMovingPlatform",true)
 local function translation(offset)
  return {
   PointToObjectSpace=function(_,point) return point-offset end,
   PointToWorldSpace=function(_,point) return point+offset end,
  }
 end
 platform.CFrame=translation(Vector3.zero)
 local rootFrame={__add=function(_,offset) return offset end}
 local root={Position=Vector3.new(0,3,0),Size=Vector3.new(2,2,1),CFrame=setmetatable({},rootFrame)}
 local humanoid={Health=100,HipHeight=2,FloorMaterial=Enum.Material.Grass,RigType=Enum.HumanoidRigType.R15,
  GetState=function() return Enum.HumanoidStateType.Running end}
 local character={FindFirstChild=function()return root end,FindFirstChildOfClass=function()return humanoid end}
 local supported=true
 local world={Raycast=function()
  if supported then return {Instance=platform,Normal=Vector3.new(0,1,0),Distance=3} end
 end}
 local ride=require("MovingPlatformRide").new(world)
 ride:step(character)
 platform.CFrame=translation(Vector3.new(1,.5,-1))
 ride:step(character)
 check((root.CFrame-Vector3.new(1,.5,-1)).Magnitude<.001,"standing rider follows horizontal and vertical platform displacement")
 local previous=root.CFrame
 humanoid.Jump=true
 platform.CFrame=translation(Vector3.new(2,1,-2))
 ride:step(character)
 check(root.CFrame==previous and not ride.platform,"jumping releases the platform without a carry step")
 humanoid.Jump=false
 ride:step(character)
 supported=false
 platform.CFrame=translation(Vector3.new(3,1,-2))
 ride:step(character)
 check(root.CFrame==previous and not ride.platform,"stepping off releases the platform")
end
Players.PlayerRemoving:Fire(player)
check(client.chat.destroyed and not bindings.BattleWorksTextEntry_PlaygroundChat,"production departure cleans chat input route and native wrapper")
Instance.new=savedNew;game.GetService=originalService
print(string.format("Battle Royale production client transitions passed: %d assertions",count))
