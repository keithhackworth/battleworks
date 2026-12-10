-- Existing simulator wiring, hosted by the application shell or Royale client.
local BattleClient={}
local profileBegin=debug.profilebegin or function()end
local profileEnd=debug.profileend or function()end
function BattleClient.new(onMenu,options)
options=options or {}
local royale=options.royale==true
local controlEpoch,controlRevision=nil,-1
local awaitingManualSnapshot=false
local driving=not royale
local active=nil
local savedCamera
local self={}
local Components=require(game.ReplicatedStorage.Shared.VehicleComponents)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local network = game.ReplicatedStorage:WaitForChild("TankNetwork")
local input = network:WaitForChild("Input")
local snapshot = network:WaitForChild("Snapshot")
local shot = network:WaitForChild("Shot")
local selectTank = network:WaitForChild("SelectTank")
local prepareShot = network:WaitForChild("PrepareShot")
local bwRun,bwStop=network:WaitForChild("BWRun"),network:WaitForChild("BWStop")
local resetBattle=network:WaitForChild("ResetBattle")
local bwOutput=network:WaitForChild("BWOutput")
local bwHardware=network:WaitForChild("BWHardware")
local bwRuntimeState=network:WaitForChild("BWRuntimeState")
local BWIDE = require(script.Parent.BWIDE)
local InputController = require(script.Parent.InputController)
local Renderer = require(script.Parent.TankRenderer)
local TankRenderers = require(script.Parent.TankRenderers)
local SpeedDebugHud = require(script.Parent.SpeedDebugHud)
local TankSelector = require(script.Parent.TankSelector)
local BattlefieldCamera = require(script.Parent.BattlefieldCamera)
local CameraDebug = require(script.Parent.CameraDebug)
local AudioListener = require(script.Parent.BattleAudioListener)
local states, renderers = {}, {}
local player = Players.LocalPlayer
local selectedId=if royale then nil else tostring(player.UserId)
local battleState={}
local battlefieldCamera = BattlefieldCamera.new(player:WaitForChild("PlayerGui"))
if RunService:IsStudio() then
 -- Team Test can pair a Studio client with a non-Studio cloud server.
 -- Optional development tools must never block snapshots/tank rendering.
 local function discoverRedraw(child)
  if child.Name=="RedrawMap" and child:IsA("RemoteEvent")then
   battlefieldCamera.redrawMap=function(size)child:FireServer(size)end
  end
 end
 network.ChildAdded:Connect(discoverRedraw)
 local redraw=network:FindFirstChild("RedrawMap")
 if redraw then discoverRedraw(redraw)end
end
	do
	local arena = workspace:WaitForChild("Arena")
	local function syncMap()
		local width, depth = arena:GetAttribute("MapWidth"), arena:GetAttribute("MapDepth")
		if width and depth then battlefieldCamera:setActualMapSize(Vector2.new(width,depth)) end
	end
	arena:GetAttributeChangedSignal("MapRevision"):Connect(syncMap)
	syncMap()
end
local gui = Instance.new("ScreenGui")
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.Name = "TankHUD"; gui.ResetOnSpawn = false; gui.Parent = player:WaitForChild("PlayerGui")
gui.Enabled=false
local label = Instance.new("TextLabel")
label.Size = UDim2.new(1, -260, 0, 44); label.BackgroundColor3 = Color3.fromRGB(24, 31, 35)
label.BackgroundTransparency = 0.15; label.TextColor3 = Color3.fromRGB(237, 235, 218)
label.Font = Enum.Font.GothamMedium; label.TextSize = 14; label.TextWrapped = true; label.Parent = gui
label.Text = "BATTLEWORKS  /  Connecting to tank server…"
local speedDebug=SpeedDebugHud.new(gui)
local controller = InputController.new(gui, function(command) if active and driving then input:FireServer(command,selectedId,controlEpoch) end end)
self.inputController=controller -- shared modal input integration (chat, on foot or in tank)
controller:setExternalControl(true)
if royale then controller:setCharacterControl(true)end
local ide
local selector = TankSelector.new(gui,function(id)
    if not active or royale then return end
	if ide then ide:close() end
	controller:release(); controller:setExternalControl(true)
	selectTank:FireServer(id)
end)
local bwRequest=0
ide=BWIDE.new(player:WaitForChild("PlayerGui"),function(source)
    if not active or not driving then return bwRequest end
	controller:release(); bwRequest+=1
	bwRun:FireServer(source,bwRequest,selectedId,controlEpoch)
	return bwRequest
end,function()
    if not active or not driving then return bwRequest end
	bwRequest+=1; bwStop:FireServer(bwRequest,selectedId,controlEpoch)
	return bwRequest
end,function(configuration) if active and driving then bwHardware:FireServer(configuration,selectedId,controlEpoch) end end,function()if active and driving and selectedId then bwRuntimeState:FireServer("Source",selectedId,controlEpoch)end end)
ide.gui.Enabled=false
ide.garageOnly=royale
function self:editedProgram()
 if active and driving and ide.tankId==selectedId and (ide.dirtyDrafts[selectedId] or (ide.programLibrary and ide.programLibrary:binding())) then
  return ide.editor.Text
 end
end
local touch=controller.providers.Touch
ide:fitAboveTouchDrive(touch.root,touch.sticks.Drive.frame)
if not royale then
 local ui=game:GetService("UserInputService")
 ui.InputBegan:Connect(function(event,processed)
  if processed or event.KeyCode~=Enum.KeyCode.N or not active or not battleState.sandbox
   or controller.textEntryActive or controller.menuOpen or ui:GetFocusedTextBox() or self:isBunnyEditorOpen() then return end
  controller:release()
  local previous=ui:IsKeyDown(Enum.KeyCode.LeftShift) or ui:IsKeyDown(Enum.KeyCode.RightShift)
  selectTank:FireServer(if previous then "SandboxPrevious" else "SandboxNext")
 end)
end
bwRuntimeState.OnClientEvent:Connect(function(id,reading) if active and (not royale or (driving and id==selectedId and reading.controlEpoch==controlEpoch)) then ide:receiveRuntime(id,reading) end end)
local resetButton=Instance.new("TextButton")
resetButton.Name="ResetBattle"; resetButton.Text="Reset Battle"
resetButton.AnchorPoint=Vector2.new(1,0); resetButton.Position=UDim2.new(1,-8,0,204)
resetButton.Size=UDim2.fromOffset(194,28); resetButton.Font=Enum.Font.GothamMedium; resetButton.TextSize=14
resetButton.BackgroundColor3=Color3.fromRGB(153,62,39); resetButton.TextColor3=Color3.fromRGB(255,249,222)
resetButton.Selectable=true; resetButton.Parent=gui
resetButton.Activated:Connect(function() if active and not royale then controller:release(); resetBattle:FireServer() end end)
local menuButton=Instance.new("TextButton"); menuButton.Name="ReturnToMainMenu"; menuButton.Text=if royale then "Exit Tank (F / B)" else "Main Menu"
menuButton.AnchorPoint=Vector2.new(.5,0); menuButton.Position=UDim2.new(.5,0,0,50); menuButton.Size=UDim2.fromOffset(120,44)
menuButton.Font=Enum.Font.GothamMedium; menuButton.TextSize=14; menuButton.TextColor3=Color3.fromRGB(237,239,224)
menuButton.BackgroundColor3=Color3.fromRGB(32,47,52); menuButton.Selectable=true; menuButton.Parent=gui
menuButton.Activated:Connect(function() if active then onMenu() end end)
local garageRemote=if royale then network:FindFirstChild("GarageConfiguration") else nil
if garageRemote then ide:enableProgramLibrary(function(operation,payload)
 return garageRemote:InvokeServer("ProgramLibrary",operation,payload)
end) end
function self:prepareAuto(callback)
 local library=ide.programLibrary
 if not library or not library.autosave then callback(self:editedProgram());return end
 ide.frame.Visible=true
 library:beforeTest(callback)
end
local gear,zoneGui,zoneGarage,zoneLease
local function closeConfiguration()
 if not zoneLease then return end
 zoneLease=nil
 zoneGarage:exit();zoneGui.Enabled=false
end
local function updateConfiguration(own)
 local available=active and driving and own~=nil and own.controlEpoch==controlEpoch and own.health>0
  and own.controlMode=="Manual" and own.configurationZone~=nil
 if gear then gear.Visible=available end
 controller.providers.KeyboardMouse:setZoneCursor(available==true)
 if zoneLease and not available then closeConfiguration() end
end
local function updateInput(own)
 if not active then return end
 updateConfiguration(own)
 if own then awaitingManualSnapshot=false end
 local manual=if own then own.health>0 and not own.bwRunning and own.controlMode~="Auto" else awaitingManualSnapshot
 controller:setExternalControl(zoneLease~=nil or not manual)
end
if garageRemote then
 gear=Instance.new("TextButton")
 gear.Name="ZoneConfigurationGear";gear.Text="⚙";gear.TextSize=26;gear.AnchorPoint=Vector2.new(1,0)
 gear.Position=UDim2.new(1,-8,0,48);gear.Size=UDim2.fromOffset(44,40)
 gear.BackgroundColor3=Color3.fromRGB(28,65,99);gear.TextColor3=Color3.fromRGB(232,244,255)
 gear.Visible=false;gear.Parent=gui
 gear.Activated:Connect(function()
  if not gear.Visible or zoneLease or not active then return end
  if not zoneGarage then
   zoneGui=Instance.new("ScreenGui");zoneGui.Name="ZoneGarage";zoneGui.ResetOnSpawn=false
   -- Keep the active bay above the routed BattleWorks menu.
   zoneGui.DisplayOrder=110;zoneGui.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets
   zoneGui.Parent=player:WaitForChild("PlayerGui")
   zoneGarage=require(script.Parent.shell.ShellGarage).new({parent=zoneGui,inWorld=true,
    home=function() closeConfiguration();updateInput(states[selectedId]) end,
    garageRequest=function(action,_,draft)
     local lease=zoneLease
     if action=="AcceptAssignment" and ide.tankId==lease.id and ide.dirtyDrafts[lease.id] then
      draft.source=ide.editor.Text
     end
     return garageRemote:InvokeServer(action.."Zone",lease.id,draft,lease.epoch)
    end})
  end
  zoneLease={id=selectedId,epoch=controlEpoch}
  ide:close();controller:setExternalControl(true)
  zoneGui.Enabled=true;zoneGarage:enter()
 end)
end
snapshot.OnClientEvent:Connect(function(nextStates,battles)
	states = nextStates
	battleState=(battles or {})[tostring(player.UserId)] or {}
 resetButton.Visible=not royale and not battleState.multiplayer
	if not royale then selectedId=battleState.selected or selectedId end
    if not active then return end
    TankRenderers.sync(renderers,states,Renderer.new)
	local ownId=selectedId
	local own=states[ownId]
 if royale and (not driving or not own or own.controlEpoch~=controlEpoch)then own=nil end
 if ownId then ide:bind(ownId)end
	if own then bwRequest=math.max(bwRequest,own.bwRequestId or 0) end
	updateInput(own)
	if battlefieldCamera:observe(states[ownId]) and renderers[ownId] then
		renderers[ownId]:resetPose(states[ownId])
	end
end)
bwOutput.OnClientEvent:Connect(function(id,generation,requestId,reading,epoch)
	if active and (not royale or (driving and id==selectedId and epoch==controlEpoch)) then ide:receiveOutput(id,generation,requestId,reading) end
end)
prepareShot.OnClientEvent:Connect(function(id, tankType, generation, weaponId, windup)
 if not active then return end
	local renderer = renderers[tostring(id)]
	if renderer and renderer.tankType == (tankType or "Boomer") and renderer.generation == (generation or 0) and (not weaponId or renderer.weaponId==weaponId) then renderer:fire(nil,windup) end
end)
shot.OnClientEvent:Connect(function(id, origin, direction, tankType, generation, rock, weaponId)
 if not active then return end
	local renderer = renderers[tostring(id)]
	if renderer and (generation or 0)<renderer.generation then return end
	profileBegin("BattleWorks.ClientShotEffects")
	local matches = renderer and renderer.tankType == (tankType or "Boomer") and renderer.generation == (generation or 0) and (not weaponId or renderer.weaponId==weaponId)
	if matches and renderer.gatling then renderer:fire(rock) end
 -- Shot effects use the authoritative release muzzle and direction.

	Renderer.shot(origin, direction, tankType,weaponId)
	profileEnd()
end)
local elapsed, debugElapsed = 0, 0
RunService:BindToRenderStep("BattleWorksFrame", Enum.RenderPriority.Camera.Value + 1, function(dt)
    if not active then return end
	local camera = workspace.CurrentCamera
	if not camera then return end
	profileBegin("BattleWorks.ClientFrame")
	profileBegin("BattleWorks.ClientTankRendering")
	for id, state in states do renderers[id]:update(state, dt) end
	profileEnd()
	local own = states[selectedId]
 if royale and (not driving or not own or own.controlEpoch~=controlEpoch)then own=nil end
 local listeningTank=own and own.health>0 and not own.waitingForSpawn and renderers[selectedId]
 AudioListener.set(if listeningTank then listeningTank.chassis else nil,selectedId)
	if speedDebug then speedDebug:update(own) end
	ide:update(own)
	if not royale or driving then
		local orbitDelta=controller:takeOrbitDelta(own~=nil and own.health>0 and not zoneLease)
		if own then battlefieldCamera:orbit(orbitDelta)end
		local renderer=own and renderers[selectedId]
		battlefieldCamera:update(camera, dt, own, renderer and renderer.position)
	end
	if RunService:IsStudio() and battlefieldCamera.gui:GetAttribute("DebugEnabled") == true then
		debugElapsed += dt
		if debugElapsed >= 2 then
			debugElapsed = 0
			CameraDebug.report(camera, own, battlefieldCamera.layout, battlefieldCamera.gui, workspace, selectedId)
			print("[BattleWorks insets] None=", game:GetService("GuiService"):GetInsetArea(Enum.ScreenInsets.None),
				"DeviceSafe=", game:GetService("GuiService"):GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets),
				"CoreUI=", game:GetService("GuiService"):GetInsetArea(Enum.ScreenInsets.CoreUISafeInsets))
		end
	else debugElapsed = 0 end
	if own then
		selector:update(own)
		local status
		if own.waitingForSpawn then status = "Waiting for a clear spawn…"
  elseif own.health <= 0 then status = if battleState.multiplayer then "WRECKED • Respawning…" else "WRECKED • Reset Battle to retry"
		elseif own.configurationZone then status="Configuration zone"
		elseif own.weaponPerformance==0 then status="Weapon disabled"
		elseif Components.forWeapon(own.tankType,own.weaponId).Weapon.Operation=="Heat" then
			status = if (own.weaponCooldown or 0)>0 then string.format("COOLING %.1fs",own.weaponCooldown)
				else string.format("HEAT %d%%%s",math.floor((own.heat or 0)/Components.forWeapon(own.tankType,own.weaponId).Weapon.MaxHeat*100),if own.firing then " / BRRR!" else "")
		elseif (own.weaponPreparationRemaining or 0)>0 then status=string.format("Preparing %.1fs",own.weaponPreparationRemaining)
		else status = if own.cooldown>0 then string.format("Reloading %.1fs",own.cooldown) else "Ready" end
		if own.immobilized then status..=string.format(" / RATTLED %.1fs",own.immobilizedRemaining or 0) end
		if not own.immobilized and (own.rattleSeverity or 0)>0 then status..=" / GATLING DAMAGE" end
		if own.smokeBurst then status..=" / SMOKE" end
		label.Text = string.format("%s / HP %d / %s",own.tankType or "Boomer",own.health,status)..(if battleState.winner=="Draw" then " / DRAW!" elseif battleState.winner then " / "..battleState.winner.." WINS!" else "")
	end
	elapsed += dt
	if elapsed >= 1 / 30 then
  local command=controller:sample(camera,{state=own,id=selectedId},elapsed)
		elapsed %= 1 / 30
		if driving and (own or awaitingManualSnapshot) then input:FireServer(command,selectedId,controlEpoch) end
	end
	profileEnd()
end)

function self:isBunnyEditorOpen()
 return ide.gui.Enabled and ide.frame.Visible
end

function self:setActive(enabled)
 if active==enabled then return end
 active=enabled
 player:WaitForChild("PlayerGui"):SetAttribute("BattleWorksGameplayActive",enabled)
 if enabled and options.worldPlaytest then
  menuButton.Text=if options.worldPlaytest() then "Back to Editor" else "Main Menu"
 end
 if royale then controller:setTankPromptsSuppressed(enabled and driving) end
 gui.Enabled=enabled and driving; ide.gui.Enabled=enabled and driving
 battlefieldCamera.gui.Enabled=enabled and driving
 if battlefieldCamera.testPanel and battlefieldCamera.testPanel.gui then battlefieldCamera.testPanel.gui.Enabled=enabled and driving end
 if enabled then
  if royale then controller:setCharacterControl(not driving)end
  local camera=workspace.CurrentCamera
  if camera and not royale then savedCamera={camera=camera,CameraType=camera.CameraType,CameraSubject=camera.CameraSubject,CFrame=camera.CFrame,Focus=camera.Focus,FieldOfView=camera.FieldOfView,FieldOfViewMode=camera.FieldOfViewMode} end
  battlefieldCamera.layoutKey=nil; battlefieldCamera.lastState=nil; battlefieldCamera.focus=nil
  battlefieldCamera:resetOrbit()
  battlefieldCamera.gui:SetAttribute("PauseCamera",false)
  TankRenderers.sync(renderers,states,Renderer.new)
  local own=states[selectedId]
  if royale and own and own.controlEpoch~=controlEpoch then own=nil end
  updateInput(own)
 else
  AudioListener.set(nil)
  updateConfiguration(nil)
  controller:setExternalControl(true); controller:release(); controller:takeOrbitDelta(false); ide:close()
  local focused=game:GetService("UserInputService"):GetFocusedTextBox()
  if focused then
   local chat=game:GetService("TextChatService")
   local bar=chat and chat:FindFirstChildOfClass("ChatInputBarConfiguration")
   if not bar or bar.TextBox~=focused then focused:ReleaseFocus() end
  end
  if battlefieldCamera.testPanel then
   battlefieldCamera.testPanel.drag=nil
   if battlefieldCamera.testPanel.frame then battlefieldCamera.testPanel.frame.Visible=false end
  end
  TankRenderers.sync(renderers,{},Renderer.new)
  states={}; battleState={}; selectedId=if royale then nil else tostring(player.UserId)
  if royale then driving=false;controlEpoch=nil;controller:setCharacterControl(false);controller:setExternalControl(true)end
  if savedCamera then
   local camera=savedCamera.camera
   camera.CameraType=savedCamera.CameraType; camera.CameraSubject=savedCamera.CameraSubject
   camera.CFrame=savedCamera.CFrame; camera.Focus=savedCamera.Focus; camera.FieldOfView=savedCamera.FieldOfView; camera.FieldOfViewMode=savedCamera.FieldOfViewMode
   savedCamera=nil
  end
 end
 elapsed=0; debugElapsed=0
end
local function restoreCharacterCamera()
 if savedCamera then
  local camera=savedCamera.camera
  camera.CameraType=savedCamera.CameraType;camera.CameraSubject=savedCamera.CameraSubject
  camera.CFrame=savedCamera.CFrame;camera.Focus=savedCamera.Focus;camera.FieldOfView=savedCamera.FieldOfView;camera.FieldOfViewMode=savedCamera.FieldOfViewMode
  savedCamera=nil
 end
 local camera=workspace.CurrentCamera
 local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
 if camera then camera.CameraType=Enum.CameraType.Custom;if humanoid then camera.CameraSubject=humanoid end end
end
function self:setControl(reading,reapply)
 if not royale or type(reading)~="table" or type(reading.revision)~="number" or reading.revision~=reading.revision or reading.revision%1~=0 or reading.revision<1 or reading.revision<controlRevision or (reading.revision==controlRevision and not reapply) then return false end
 if reading.mode~="Tank" and reading.mode~="OnFoot" then return false end
 if reading.mode=="Tank" and (type(reading.selected)~="string" or type(reading.epoch)~="number" or reading.epoch~=reading.epoch or reading.epoch%1~=0 or reading.epoch<1)then return false end
 local nextId=if reading.mode=="Tank" then reading.selected else nil
 local nextEpoch=if nextId then reading.epoch else nil
 local sameSeat=controlRevision>=0 and selectedId==nextId and controlEpoch==nextEpoch
 controlRevision=reading.revision
 if sameSeat then return true end
 closeConfiguration();updateConfiguration(nil)
 controller:setExternalControl(true);controller:release();controller:takeOrbitDelta(false);ide:close()
 if driving then restoreCharacterCamera()end
 local previousId=selectedId
 selectedId=nextId
 if selectedId~=previousId then battlefieldCamera:resetOrbit() end
 controlEpoch=nextEpoch;driving=selectedId~=nil
 awaitingManualSnapshot=driving and reading.manualInput==true
 controller:setTankPromptsSuppressed(driving)
 if active then controller:setCharacterControl(not driving) end
 if driving then
  local camera=workspace.CurrentCamera
  if camera then savedCamera={camera=camera,CameraType=camera.CameraType,CameraSubject=camera.CameraSubject,CFrame=camera.CFrame,Focus=camera.Focus,FieldOfView=camera.FieldOfView,FieldOfViewMode=camera.FieldOfViewMode}end
  ide:bind(selectedId);ide:setControlEpoch(controlEpoch) -- request IDs stay monotonic across this client's leases
  battlefieldCamera.layoutKey=nil;battlefieldCamera.lastState=nil;battlefieldCamera.focus=nil
 else
  ide:bind(nil);ide:setControlEpoch(nil)
  restoreCharacterCamera()
 end
 gui.Enabled=active and driving;ide.gui.Enabled=active and driving;battlefieldCamera.gui.Enabled=active and driving
 if battlefieldCamera.testPanel and battlefieldCamera.testPanel.gui then battlefieldCamera.testPanel.gui.Enabled=active and driving end
 local own=states[selectedId]
 updateInput(if driving and own and own.controlEpoch==controlEpoch then own else nil)
 elapsed=0
 return true
end
if royale then selector.frame.Visible=false;resetButton.Visible=false end
-- Constructors create persistent widgets; shell entry starts with all gameplay
-- layers hidden and all providers suspended, including delayed PlayerModule setup.
battlefieldCamera.gui.Enabled=false
if battlefieldCamera.testPanel and battlefieldCamera.testPanel.gui then battlefieldCamera.testPanel.gui.Enabled=false end
return self
end
return BattleClient
