local Style=require(script.Parent.UI.InteractionStyle)
local Controls=require(script.Parent.UI.Components.Controls)
local Palette=require(script.Parent.UI.Theme).palettes.Engineering
local Confirm=require(script.Parent.UI.ConfirmActions)
-- Compact in-game editor. Only source text/Stop intent go to the server.
local Config=require(game.ReplicatedStorage.Shared.BWConfig)
local EditorController=require(script.Parent.BWEditorController)
local Parser=require(game.ReplicatedStorage.Shared.BWParser)
local Hardware=require(game.ReplicatedStorage.Shared.BWChassis)
local Workbench=require(script.Parent.shell.HardwareWorkbench)
local Allocation=require(game.ReplicatedStorage.Shared.BusAllocation)
local Components=require(game.ReplicatedStorage.Shared.VehicleComponents)
local HandbookView=require(script.Parent.BWHandbookView)
local IDE={}
IDE.__index=IDE
local statusKeys={"generation","controlEpoch","bwProgramSerial","bwRunRequestId","bwRequestId","bwRunning","bwProgramKind","tankType","bwStatus","bwLine","bwIndex","bwCount","bwInstruction","bwMessage","bwWarning","bwSkipped"}
local function text(parent,class,name)
	local item=Instance.new(class); item.Name=name; item.Parent=parent
	if class=="TextButton" then Style.paintAction(item,"Secondary",Palette)
	else Style.fill(item,Palette.Input);Style.text(item,if class=="TextBox" then "Code" else "Body",Palette.TextPrimary) end
	return item
end
-- Keep each native TextBox page small, even while retained scan dictionaries
-- contain hundreds of thousands of characters. History remains available.
function IDE.pages(message)
 local units={}
 for line in (message.."\n"):gmatch("([^\n]*)\n") do
  while #line>Config.MaxOutputPageBytes do
   local cut=Config.MaxOutputPageBytes
   while cut>0 do local nextByte=line:byte(cut+1); if not nextByte or nextByte<128 or nextByte>=192 then break end; cut-=1 end
   table.insert(units,line:sub(1,cut)); line=line:sub(cut+1)
  end
  table.insert(units,line)
 end
 -- Pack from newest to oldest: the latest page must contain recent prints,
 -- never just a dangling "Running" footer after a full earlier page.
 local reversed,lines,bytes={}, {},0
 local function flush()
  local ordered={}; for i=#lines,1,-1 do table.insert(ordered,lines[i]) end
  table.insert(reversed,table.concat(ordered,"\n")); lines={}; bytes=0
 end
 for index=#units,1,-1 do
  local line=units[index]; local needed=#line+(if #lines>0 then 1 else 0)
  if #lines>0 and (bytes+needed>Config.MaxOutputPageBytes or #lines>=Config.MaxOutputPageLines) then flush(); needed=#line end
  table.insert(lines,line); bytes+=needed
 end
 if #lines>0 or #reversed==0 then flush() end
 local pages={}; for i=#reversed,1,-1 do table.insert(pages,reversed[i]) end
 return pages
end
function IDE.new(playerGui,onRun,onStop,onConfigure,onSource,libraryMode)
	local self=setmetatable({onSource=onSource,connections={},running=false,sources={},requests={},scanOutputs={},minimumScanRequests={},submittedPrograms={},serverSources={},sourceBaselines={},dirtyDrafts={},editedDrafts={}},IDE)
	local gui=Instance.new("ScreenGui"); gui.Name="BWEditor"; gui.ResetOnSpawn=false
	gui:SetAttribute("EditorVersion","E3.3-live")
	gui.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets; gui.DisplayOrder=30; gui.Parent=playerGui; self.gui=gui
	Style.setTheme(gui,"Engineering")
	local toggle,_,paintToggle=Controls.button(gui,"Configure Tank","Secondary",function()
		if self.frame.Visible then self:requestClose();return end
		self.frame.Visible=true
		if self.onWorkspaceVisibility then self.onWorkspaceVisibility() end
		if self.onSource then self.onSource() end
		if self.programLibrary then self.programLibrary:inspect() end
		if self.bayAvailable then self.selectConfigurationTab("Hardware") end
	end,{touch=true})
	toggle.Name="ToggleBW";toggle.Visible=true;self.toggle=toggle;self.paintToggle=paintToggle
	local frame=Instance.new("Frame"); frame.Name="EditorPanel"; frame.AnchorPoint=Vector2.new(0.5,0.5)
	frame.Position=UDim2.fromScale(0.5,0.5); frame.Size=UDim2.fromScale(0.94,0.88)
	frame.BackgroundColor3=Palette.Window; frame.Active=true; frame.Visible=false; frame.Parent=gui; self.frame=frame
	local size=Instance.new("UISizeConstraint"); size.MaxSize=Vector2.new(780,620); size.MinSize=Vector2.new(240,260); size.Parent=frame
	local current=text(frame,"TextLabel","CurrentInstruction")
	current.Position=UDim2.fromOffset(12,32); current.Size=UDim2.new(1,-206,0,14)
	current.BackgroundTransparency=1; current.TextXAlignment=Enum.TextXAlignment.Left; current.TextSize=12; current.TextWrapped=true
	current.Text="BW v0.2 • Ready"; self.current=current
 local execution=text(frame,"TextLabel","ExecutionPosition")
 execution.Position=UDim2.fromOffset(12,47);execution.Size=UDim2.new(1,-206,0,13)
 execution.BackgroundTransparency=1;execution.TextXAlignment=Enum.TextXAlignment.Left;execution.TextSize=11
 execution.Text="Execution: stopped";self.execution=execution
	local run=text(frame,"TextButton","Run"); run.Position=UDim2.new(1,-184,0,32); run.Size=UDim2.fromOffset(78,28)
	run.Text="Run"; Style.paintAction(run,"Positive",Palette); run.Selectable=true; self.run=run
	local stop=text(frame,"TextButton","Stop"); stop.Position=UDim2.new(1,-96,0,32); stop.Size=UDim2.fromOffset(84,28)
	stop.Text="Stop"; Style.paintAction(stop,"Stop",Palette); stop.Selectable=true; self.stop=stop
	local scroll=Instance.new("ScrollingFrame"); scroll.Name="SourceScroll"
	scroll.Position=UDim2.fromOffset(12,44); scroll.Size=UDim2.new(1,-24,0.75,-64)
	scroll.ScrollBarThickness=6; scroll.BackgroundColor3=Palette.Input; scroll.BorderSizePixel=0
	scroll.ClipsDescendants=true; scroll.Parent=frame; self.scroll=scroll
	local gutter=text(scroll,"TextLabel","LineNumbers"); gutter.Size=UDim2.fromOffset(34,200)
	gutter.TextXAlignment=Enum.TextXAlignment.Right; gutter.TextYAlignment=Enum.TextYAlignment.Top; gutter.BackgroundTransparency=1
	gutter.TextColor3=Color3.fromRGB(132,150,157); self.gutter=gutter
	local highlight=Instance.new("Frame");highlight.Name="ExecutionLineHighlight";highlight.BackgroundColor3=Color3.fromRGB(83,146,86);highlight.BackgroundTransparency=.7;highlight.BorderSizePixel=0;highlight.Active=false;highlight.Visible=false;highlight.Parent=scroll;self.executionHighlight=highlight
 local editor=text(scroll,"TextBox","Source"); editor.Position=UDim2.fromOffset(42,0)
	editor.MultiLine=true; editor.ClearTextOnFocus=false; editor.TextWrapped=false
	editor.TextXAlignment=Enum.TextXAlignment.Left; editor.TextYAlignment=Enum.TextYAlignment.Top
	editor.BackgroundTransparency=1;editor.ZIndex=2;gutter.ZIndex=2
	editor.Text=Config.DefaultSource; self.editor=editor
 local tools=Instance.new("Frame"); tools.Name="SourceTools"; tools.BackgroundTransparency=1
 tools.Position=UDim2.fromOffset(12,90); tools.Size=UDim2.new(1,-24,0,24); tools.Parent=frame; self.sourceTools=tools
 local undo=text(tools,"TextButton","Undo"); undo.Size=UDim2.fromOffset(54,22); undo.Text="Undo"; undo.TextSize=11; self.undo=undo
 local redo=text(tools,"TextButton","Redo"); redo.Position=UDim2.fromOffset(60,0); redo.Size=UDim2.fromOffset(54,22); redo.Text="Redo"; redo.TextSize=11; self.redo=redo
 local pasteMode=text(tools,"TextButton","PasteMode"); pasteMode.Position=UDim2.fromOffset(124,0); pasteMode.Size=UDim2.new(1,-124,0,22)
 pasteMode.TextSize=11; pasteMode.Text="Paste: align"; self.pasteMode=pasteMode
	local outputScroll=Instance.new("ScrollingFrame"); outputScroll.Name="OutputScroll"
	outputScroll.Position=UDim2.new(0,12,0.75,-12); outputScroll.Size=UDim2.new(1,-24,0.25,0)
	outputScroll.ScrollBarThickness=6; outputScroll.BorderSizePixel=0
	outputScroll.Active=true; outputScroll.ScrollingDirection=Enum.ScrollingDirection.XY
	outputScroll.BackgroundColor3=Palette.Input; outputScroll.ClipsDescendants=true
	outputScroll.CanvasPosition=Vector2.zero; outputScroll.Parent=frame; self.outputScroll=outputScroll
	local output=text(outputScroll,"TextBox","Output"); output.Position=UDim2.fromOffset(4,4)
	output.TextXAlignment=Enum.TextXAlignment.Left; output.TextYAlignment=Enum.TextYAlignment.Top
	output.TextWrapped=false; output.TextSize=12; output.Text="Write BW commands, then Run. Scanner(45) prints one observation. Stop releases program control."
	output.MultiLine=true; output.ClearTextOnFocus=false; output.TextEditable=false; output.Selectable=true
	self.output=output
    local older=text(frame,"TextButton","OlderLogs"); older.Position=UDim2.new(0,12,.75,-46); older.Size=UDim2.fromOffset(54,28)
    older.Text="Older"; older.TextSize=11; older.Selectable=true; self.olderLogs=older
    local newer=text(frame,"TextButton","NewerLogs"); newer.Position=UDim2.new(0,72,.75,-46); newer.Size=UDim2.fromOffset(54,28)
    newer.Text="Latest"; newer.TextSize=11; newer.Selectable=true; self.newerLogs=newer
    local logStatus=text(frame,"TextLabel","LogStatus"); logStatus.Position=UDim2.new(0,134,.75,-46); logStatus.Size=UDim2.new(1,-146,0,28)
    logStatus.TextSize=11; logStatus.TextWrapped=true; logStatus.TextXAlignment=Enum.TextXAlignment.Left; logStatus.BackgroundTransparency=1; self.logStatus=logStatus
	local hardware=text(frame,"TextButton","Hardware")
    hardware.Position=UDim2.new(.5,6,0,63); hardware.Size=UDim2.new(.5,-18,0,22); hardware.Text="Hardware Configuration"; hardware.TextScaled=true; self.hardwareButton=hardware
    local hardwareText=Instance.new("UITextSizeConstraint"); hardwareText.MaxTextSize=14; hardwareText.Parent=hardware
    scroll.Position=UDim2.fromOffset(12,118); scroll.Size=UDim2.new(1,-24,0.75,-172)
    local panel=Instance.new("Frame"); panel.Name="HardwarePanel"; panel.Position=UDim2.fromOffset(12,90); panel.Size=UDim2.new(1,-24,0.75,-144)
    panel.BackgroundColor3=Palette.Window; panel.Visible=false; panel.Parent=frame; self.hardwarePanel=panel
    local configEditor=text(panel,"TextBox","HardwareConfiguration"); configEditor.Position=UDim2.fromOffset(0,0); configEditor.Size=UDim2.new(.5,-4,1,-32)
    configEditor.MultiLine=true; configEditor.ClearTextOnFocus=false; configEditor.TextXAlignment=Enum.TextXAlignment.Left; configEditor.TextYAlignment=Enum.TextYAlignment.Top; configEditor.TextSize=12; self.configEditor=configEditor
    local diagnosticScroll=Instance.new("ScrollingFrame"); diagnosticScroll.Name="RuntimeScroll"; diagnosticScroll.Position=UDim2.new(.5,4,0,0); diagnosticScroll.Size=UDim2.new(.5,-4,1,0); diagnosticScroll.ScrollBarThickness=5; diagnosticScroll.Parent=panel; self.diagnosticScroll=diagnosticScroll
    local diagnostics=text(diagnosticScroll,"TextLabel","RuntimeDiagnostics"); diagnostics.Position=UDim2.fromOffset(0,0); diagnostics.Size=UDim2.new(1,-8,1,0)
    diagnostics.TextXAlignment=Enum.TextXAlignment.Left; diagnostics.TextYAlignment=Enum.TextYAlignment.Top; diagnostics.TextSize=11; diagnostics.TextWrapped=true; self.diagnostics=diagnostics
    local apply=text(panel,"TextButton","ApplyHardware"); apply.Position=UDim2.new(0,0,1,-28); apply.Size=UDim2.new(.5,-4,0,28); apply.Text="Apply (program stopped)"; self.applyHardware=apply
    self.runtimeReadings={}
    local handbook=text(frame,"TextButton","OpenHandbook")
    handbook.Position=UDim2.fromOffset(12,63); handbook.Size=UDim2.new(.5,-18,0,22)
    handbook.Text="BW Handbook"; handbook.TextSize=12; handbook.Selectable=true; self.handbookButton=handbook
    self.handbook=HandbookView.new(frame)
    local function connect(event,callback) table.insert(self.connections,event:Connect(callback)) end
    local mode=text(panel,"TextButton","HardwareViewMode")
    mode.Position=UDim2.new(.5,4,1,-28);mode.Size=UDim2.new(.5,-4,0,28)
    mode.Text="Advanced / diagnostics";mode.TextSize=11;mode.Visible=false
    local status=text(panel,"TextLabel","HardwareStatus")
    status.BackgroundTransparency=1;status.TextWrapped=true;status.TextSize=11
    status.Position=UDim2.new(0,0,1,-51);status.Size=UDim2.new(1,0,0,21);status.Visible=false
    self.hardwareWorkbenchStatus=status
    local function report(reason)
     mode.Text=if self.hardwareAdvanced then "Bus & devices" else "Advanced / diagnostics"
     status.Text=reason or "Apply with the program stopped."
    end
    report()
    self.workbench=Workbench.new(panel,connect,{
     active=function()return frame.Visible and panel.Visible and self.workbench.frame.Visible and self.configEditor.TextEditable end,
     allocate=function(id,value)
      Allocation.adjust(self.hardwareDraft.devices,id,math.floor(value*10+.5)/10)
      self:updateHardwareWorkbench();self.workbench:focusDevice(id);report()
     end,
     assign=function(id,bus)
      if not Allocation.assign(self.hardwareDraft.devices,id,bus,Hardware.Tiers[self.hardwareDraft.tier].threads) then
       report("Bus "..bus.." has insufficient capacity")
       return
      end
      self:updateHardwareWorkbench();report()
      return true
     end,
    })
    self.workbench.frame.Size=UDim2.new(1,0,1,-54);self.workbench.frame.Visible=false
    self.hardwareViewToggle=mode
    connect(mode.Activated,function()
     self:releaseTextFocus()
     self.hardwareAdvanced=not self.hardwareAdvanced
     self:updateHardwarePresentation()
     report()
    end)
 local title=text(frame,"TextLabel","EditorTitleBar");title.Position=UDim2.fromOffset(0,0);title.Size=UDim2.new(1,-148,0,24);title.Text="BW Editor • drag to move";title.Active=true;self.titleBar=title
 local close=text(frame,"TextButton","CloseEditor");close.Position=UDim2.new(1,-32,0,0);close.Size=UDim2.fromOffset(32,24);close.Text="×";self.closeButton=close
 connect(close.Activated,function()self:requestClose()end)
 local tankCode=text(frame,"TextButton","LoadTankCode");tankCode.Position=UDim2.new(1,-148,0,0);tankCode.Size=UDim2.fromOffset(116,24);tankCode.Text="Tank code";tankCode.Visible=false;self.tankCode=tankCode
 connect(tankCode.Activated,function()
  local reading=self.serverSources[self.tankId]
  if not reading then return end
  if self.programLibrary and self.programLibrary.fileMenu then self.programLibrary:replace(false,true,reading)
  else self:loadTankSource(reading) end
 end)
 self.window=require(script.Parent.BWEditorWindow).attach(gui,frame,title,connect)
	connect(older.Activated,function()
        self.output:ReleaseFocus(); self.output.SelectionStart=-1
        self.logPageIndex=math.max(1,(self.currentLogPage or #(self.outputPages or {}))-1)
        self:setOutput(self.fullOutputMessage or self.output.Text,true); self:renderLogStatus()
    end)
    connect(newer.Activated,function()
        self.output:ReleaseFocus(); self.output.SelectionStart=-1
        self.logPageIndex=nil; self:setOutput(self.fullOutputMessage or self.output.Text,true); self:renderLogStatus()
    end)
    connect(handbook.Activated,function()
        self:releaseTextFocus()
        self.handbook:open()
    end)
    connect(hardware.Activated,function()
        self:releaseTextFocus()
        self.workbench:cancelDrag()
        panel.Visible=not panel.Visible; scroll.Visible=not panel.Visible; tools.Visible=not panel.Visible
        self:updateHardwarePresentation()
    end)
    connect(apply.Activated,function()
        configEditor:ReleaseFocus()
        local configuration,reason
        if self.workbench.frame.Visible then
         configuration=self.hardwareDraft and Hardware.copy(self.hardwareDraft)
        else
         configuration,reason=self:parseHardware(configEditor.Text)
        end
        if not configuration then diagnostics.Text="Configuration: "..(reason or "hardware unavailable"); return end
        if onConfigure then onConfigure(configuration) end
    end)
	connect(run.Activated,function()
  if libraryMode then
   self.editorController:release()
   local ok,message=libraryMode(editor.Text,self.libraryName.Text)
   if ok then self:close() else self:setOutput(message or "Could not stage the program.",true) end
   return
  end
  if (self.running and not self.personalityRunning) or self.pendingRequest or not onRun then return end
  self.editorController:release();self.handbook:close();self:releaseTextFocus()
  local id,epoch=self.tankId,self.controlEpoch
  local function submit(source)
   if self.tankId~=id or self.controlEpoch~=epoch then return end
   self.logPageIndex=nil;self.fullOutputMessage=nil
   self.pendingRequest=onRun(source)
   if id then
    self.scanOutputs[id]=nil
    self.minimumScanRequests[id]=self.pendingRequest
    local own=self.lastObservedState
    self.submittedPrograms[id]={source=source,requestId=self.pendingRequest,generation=own and own.generation or 0,epoch=own and own.controlEpoch}
   end
   self:setOutput("Submitted for server validation…")
  end
  if self.programLibrary then self.programLibrary:beforeTest(submit) else submit(editor.Text) end
	end)
	connect(stop.Activated,function()
		self:releaseTextFocus()
		self.pendingRequest=onStop()
		self:setOutput("Stop requested…"..(if self.scanOutputs[self.tankId] then self.scanOutputs[self.tankId].text else ""))
	end)
 self.lastEditorText=editor.Text
 self.editorController=EditorController.new(editor,function(source)
  self.lastEditorText=source
  if self.tankId and not self.loadingTankSource then
   self.dirtyDrafts[self.tankId]=source~=((self.serverSources[self.tankId]and self.serverSources[self.tankId].text)or self.sourceBaselines[self.tankId]or Config.DefaultSource)
   if self.dirtyDrafts[self.tankId]then self.editedDrafts[self.tankId]=true end
  end
  self:layoutSource();self:sourceStatusChanged();self:refreshSourceTitle()
  if self.programLibrary then self.programLibrary:inspect() end
 end)
 connect(editor:GetPropertyChangedSignal("CursorPosition"),function()self:renderEditorStatus()end)
 connect(pasteMode.Activated,function()
  self.editorController:release(); self.editorController.smartPaste=not self.editorController.smartPaste
  pasteMode.Text=if self.editorController.smartPaste then "Paste: align" else "Paste: exact"
  self.editorController:focus()
 end)
 connect(undo.Activated,function() self.editorController:release(); self.editorController:focus(); self.editorController:key("undo") end)
 connect(redo.Activated,function() self.editorController:release(); self.editorController:focus(); self.editorController:key("redo") end)
	connect(scroll:GetPropertyChangedSignal("AbsoluteSize"),function() self:layoutSource() end)
	connect(outputScroll:GetPropertyChangedSignal("AbsoluteSize"),function() self:layoutOutput(false) end)
	self:layoutSource(); self:layoutOutput(false);self:sourceStatusChanged()
	return self
end
function IDE:openLibrary(source,name,threads)
 self.toggle.Visible=false
 self.stop.Visible=false
 self.hardwareButton.Visible=false
 self.run.Text="Use in draft"
 local nameBox=text(self.frame,"TextBox","LibraryProgramName")
 nameBox.Position=UDim2.new(.5,6,0,64)
 nameBox.Size=UDim2.new(.5,-18,0,22)
 nameBox.ClearTextOnFocus=false
 nameBox.Text=name
 nameBox.PlaceholderText="Program name"
 self.libraryName=nameBox
 self:bind("motor_pool")
 self:loadTankSource({text=source})
 self:setOutput(if threads then string.format("Installed hardware supports %d BW threads. Use with thread(n) to assign a block.",threads) else "Edit the source, then use it in your Motor Pool draft.",true)
 self.frame.Visible=true
end

function IDE:fitAboveTouchDrive(touchRoot,driveStick)
 local function position()
  local margin=Style.spacing.md
  local bottom=if touchRoot.Visible then driveStick.Size.Y.Offset+44 else margin
  if self.bayAvailable then
   bottom=math.max(bottom,Style.metrics.footer+margin+Style.spacing.sm)
  end
  self.toggle.AnchorPoint=Vector2.new(if self.bayAvailable then .5 else 1,1)
  self.toggle.Position=if self.bayAvailable then UDim2.new(.5,0,1,-bottom) else UDim2.new(1,-margin,1,-bottom)
 end
 self.positionToggle=position
 table.insert(self.connections,touchRoot:GetPropertyChangedSignal("Visible"):Connect(position))
 table.insert(self.connections,driveStick:GetPropertyChangedSignal("Size"):Connect(position))
 position()
end
function IDE:releaseTextFocus()
 self.editor:ReleaseFocus()
 self.output:ReleaseFocus()
 self.configEditor:ReleaseFocus()
 if self.libraryName then self.libraryName:ReleaseFocus() end
 if self.programLibrary then self.programLibrary.name:ReleaseFocus() end
end
function IDE:enableProgramLibrary(request,context)
 self.programLibrary=require(script.Parent.BWLibraryView).new(self,request,context)
end
function IDE:configureWorkspace(selectBay,closeBay)
 Style.setTheme(self.frame,"Engineering")
 local navy,panel=Palette.Window,Palette.Panel
 local function surface(parent,name,position,size,color)
  local frame=Instance.new("Frame")
  frame.Name=name;frame.Position=position;frame.Size=size
  Style.surface(frame,color);frame.Parent=parent
  return frame
 end
 self.frame.BackgroundColor3=navy
 self.titleBar.BackgroundColor3=panel
 self.isConfigureTank=true
 self:refreshSourceTitle()
 local file=self.programLibrary
 local existing=self.frame:GetChildren()
 local touch=game:GetService("UserInputService").TouchEnabled
 local tabsHeight=(if touch then Style.metrics.touch else Style.metrics.compact)+Style.metrics.scrollbar
 local tabsTop=31
 local bodyTop=tabsTop+tabsHeight+Style.spacing.xs
 local content=surface(self.frame,"ConfigurationContentArea",UDim2.fromOffset(8,bodyTop),UDim2.new(1,-16,1,-bodyTop-49),navy)
 local body=surface(content,"TankConfigurationBody",UDim2.fromOffset(0,0),UDim2.fromScale(1,1),navy)
 local footer=surface(self.frame,"TankConfigurationFooter",UDim2.new(0,8,1,-41),UDim2.new(1,-16,0,33),panel)
 for _,item in existing do
  if item:IsA("GuiObject") and item~=self.titleBar and item~=self.closeButton and item~=self.tankCode
   and (not file or (item~=file.bar and item~=file.panel)) then item.Parent=body end
 end
 self.handbookButton.Visible=false
 self.hardwareButton.Visible=false
 local menuBar=Controls.toolbar(body)
 menuBar.Name="BWCodeMenuBar"
 menuBar.Position=UDim2.fromOffset(8,0);menuBar.Size=UDim2.new(1,-16,0,28)
 self.sourceTools.Visible=false
 self.current.Position=UDim2.fromOffset(8,30)
 self.current.Size=UDim2.new(.48,-8,0,20)
 self.execution.Position=UDim2.new(.48,4,0,30)
 self.execution.Size=UDim2.new(.52,-12,0,20)
 self.scroll.Position=UDim2.fromOffset(8,52)
 self.scroll.Size=UDim2.new(1,-16,.75,-106)
 self.hardwarePanel.Position=UDim2.fromOffset(8,42)
 self.hardwarePanel.Size=UDim2.new(1,-16,.75,-82)
 self.run.Parent=footer;self.stop.Parent=footer
 self.run.Position=UDim2.new(1,-173,0,3);self.stop.Position=UDim2.new(1,-88,0,3)
 Style.paintAction(self.run,"Positive",Palette)
 Style.paintAction(self.stop,"Stop",Palette)
 local host=surface(content,"TankHardwareWorkspace",UDim2.fromOffset(0,0),UDim2.fromScale(1,1),navy)
 host.Visible=false
 self.handbook:embed(content)
 local buttons,paintTabs,enableTabs
 local selected="BW Code"
 local function layoutFooter(visible)
  footer.Visible=visible
  content.Size=UDim2.new(1,-16,1,-bodyTop-(if visible then 49 else 8))
 end
 self.setBayFooterVisible=function(visible)
  self.bayHasFooter=visible
  if host.Visible then layoutFooter(visible) end
 end
 local footerNote=text(footer,"TextLabel","ConfigurationAvailability")
 footerNote.Text="Drive onto a blue pad to edit hardware, bus or appearance."
 footerNote.TextWrapped=true;footerNote.TextSize=11
 footerNote.Position=UDim2.fromOffset(8,0);footerNote.Size=UDim2.new(1,-16,1,0)
 footerNote.BackgroundTransparency=1;footerNote.Visible=false
 local editMenu=Controls.card(body)
 editMenu.Name="BWEditMenu";editMenu.Visible=false;editMenu.ZIndex=18
 editMenu.Position=UDim2.fromOffset(60,32);editMenu.Size=UDim2.fromOffset(165,0)
 for index,action in {self.undo,self.redo,self.pasteMode} do
  action.Parent=editMenu;action.LayoutOrder=index;action.Size=UDim2.new(1,0,0,28);action.ZIndex=19
  table.insert(self.connections,action.Activated:Connect(function() editMenu.Visible=false end))
 end
 local compact,showConsole=false,false
 local console=text(footer,"TextButton","ToggleBWConsole")
 console.Text="Console";console.Position=UDim2.fromOffset(2,3);console.Size=UDim2.fromOffset(77,27)
 Style.paintAction(console,"Secondary",Palette)
 local function layoutContent()
  compact=self.frame.AbsoluteSize.Y<395
  local code=selected=="BW Code"
  console.Visible=compact and code
  console.Text=if showConsole then "Source" else "Console"
  local outputVisible=code and (not compact or showConsole)
  self.outputScroll.Visible=outputVisible
  self.olderLogs.Visible=outputVisible;self.newerLogs.Visible=outputVisible;self.logStatus.Visible=outputVisible
  self.scroll.Visible=code and (not compact or not showConsole)
  menuBar.Visible=code
  self.current.Visible=self.scroll.Visible;self.execution.Visible=self.scroll.Visible
  -- The source ends before the console header. Keep the horizontal scrollbar
  -- inside the source viewport and a full gap ahead of the log controls.
  local headerOffset=-46
  local sourceTop=self.scroll.Position.Y.Offset
  self.scroll.Size=if compact then UDim2.new(1,-16,1,-70)
   else UDim2.new(1,-16,.75,headerOffset-sourceTop-Style.spacing.sm)
  self.outputScroll.Position=if compact then UDim2.fromOffset(8,66) else UDim2.new(0,12,.75,-12)
  self.outputScroll.Size=if compact then UDim2.new(1,-16,1,-72) else UDim2.new(1,-24,.25,0)
  for _,label in {self.olderLogs,self.newerLogs,self.logStatus} do
   local x=label.Position.X.Offset
   label.Position=if compact then UDim2.fromOffset(x,37) else UDim2.new(0,x,.75,headerOffset)
  end
  self.hardwarePanel.Size=if compact then UDim2.new(1,-16,1,-49) else UDim2.new(1,-16,.75,-82)
  if file then file:layoutEmbedded(compact) end
 end
 table.insert(self.connections,self.frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutContent))
 table.insert(self.connections,console.Activated:Connect(function()
  self:releaseTextFocus();showConsole=not showConsole;layoutContent()
 end))
 local function select(tab)
  selected=tab
  editMenu.Visible=false
  layoutFooter(tab=="BW Code")
  if file and tab~="Programs" then file:close() end
  self:releaseTextFocus();self.handbook:close()
  host.Visible=false;body.Visible=false;footerNote.Visible=false
  for _,child in footer:GetChildren() do if child.Name=="ConfigurationActions" then child.Visible=false end end
  self.run.Visible=tab=="BW Code";self.stop.Visible=tab=="BW Code"
  paintTabs(tab)
  layoutContent()
  local hardware=tab=="Hardware" or tab=="Bus"
  if hardware or tab=="Appearance" then
   if selectBay(host,tab,footer) then
    for _,child in footer:GetChildren() do if child.Name=="ConfigurationActions" then child.Visible=true end end
    host.Visible=true;layoutFooter(self.bayHasFooter~=false)
    return
   end
  end
  if tab=="Programs" then if file then file:open() end;return end
  if tab=="BW Guide" then self.handbook:open();return end
  body.Visible=true
  footerNote.Visible=hardware
  if hardware then layoutFooter(true) end
  self.hardwarePanel.Visible=hardware
  self:updateHardwarePresentation()
  layoutContent()
 end
 local tabRail=Controls.scroll(self.frame,true)
 tabRail.Name="ConfigurationTabs"
 tabRail.Position=UDim2.fromOffset(8,tabsTop)
 tabRail.Size=UDim2.new(1,-16,0,tabsHeight)
 Controls.stack(tabRail,Style.metrics.buttonGap,true)
 buttons,paintTabs,enableTabs=Controls.tabs(tabRail,{"Programs","Hardware","Bus","Appearance","BW Code","BW Guide"},selected,select,touch)
 for tab,button in buttons do button.Name=if tab=="Programs" then "ProgramLibrary" else "Configure"..tab end
 if file then
  file:embed(content,function()select("Programs")end,function()select("BW Code")end,menuBar,body,function()
   editMenu.Visible=false
  end)
 else enableTabs.Programs(false) end
 local edit=Controls.toolbarButton(menuBar,"Edit","Secondary",function()
  if file then file:closeMenu() end
  editMenu.Visible=not editMenu.Visible
 end)
 edit.Name="BWEdit"
 if file then
  file.title.Parent=menuBar;file.title.Size=UDim2.new(1,-185,0,28)
  file.title.TextWrapped=false;file.title.TextTruncate=Enum.TextTruncate.AtEnd
  file.title.TextXAlignment=Enum.TextXAlignment.Left;file.title.BackgroundTransparency=1
  file.title.ZIndex=2
  file.dirtyIndicator=Controls.text(menuBar,"Unsaved","Caption","TextSecondary")
  file.dirtyIndicator.Name="WorkingProgramDirty"
  file.dirtyIndicator.Size=UDim2.fromOffset(64,0);file.dirtyIndicator.ZIndex=2
  file:update()
 end
 self.selectConfigurationTab=select
 self.updateBayAvailability=function(available)
  available=available==true
  if self.bayAvailable~=available then
   self.bayAvailable=available
   self.paintToggle(if available then "Primary" else "Secondary")
   if self.positionToggle then self.positionToggle() end
  end
  enableTabs.Appearance(available)
  if not available and host.Visible then select("BW Code") end
 end
 self.updateBayAvailability(false)
 self.closeBayWorkspace=function()
  closeBay()
  if selected~="BW Code" then select("BW Code") end
 end
 select("BW Code")
end
function IDE:loadWorkingProgram(source,name)
 if self.libraryName then self.libraryName.Text=name or "" end
 self.loadingTankSource=true
 self.editorController:loadSource(source)
 self.loadingTankSource=false
 self.sources[self.tankId]=source
 self.dirtyDrafts[self.tankId]=true
 self.editedDrafts[self.tankId]=true
 self:refreshSourceTitle()
end
function IDE:requestClose()
 if self.closePrompt then return end
 if self.bayCloseState then
  local pending,save=self.bayCloseState()
  if pending then
   self:releaseTextFocus()
   self.closePrompt=Confirm.show(self.frame,"UnsavedBayChanges","Apply your tank changes before closing?",{
    {label="Apply and close",role="primary",run=function()if save() then self:close() end end},
    {label="Discard bay changes",role="destructive",run=function()self:close()end},
    {label="Cancel"},
   },function()self.closePrompt=nil end)
   return
  end
 end
 self:close()
end
function IDE:close()
 if self.closePrompt then self.closePrompt:Destroy();self.closePrompt=nil end
 if self.closeBayWorkspace then self.closeBayWorkspace() end
 if self.programLibrary then self.programLibrary:close() end
 self.workbench:cancelDrag()
 self.workbench:closeBusPicker()
 if self.window then self.window.stop()end
 self.editorController:release()
	self.handbook:close()
	self:releaseTextFocus()
	self.frame.Visible=false
 if self.onWorkspaceVisibility then self.onWorkspaceVisibility() end
end
-- Editing and pending acknowledgments belong to the selected persistent tank.
function IDE:bind(id)
	if self.tankId==id then return end
 self.editorController:release()
	self.handbook:close()
	if self.tankId then
		self.sources[self.tankId]=self.editor.Text
		self.requests[self.tankId]=self.pendingRequest
	end
	self:releaseTextFocus()
	self.logPageIndex=nil; self.fullOutputMessage=nil; self.outputPages=nil; self.currentLogPage=nil
	self.tankId=id;self.loadingTankSource=true
 self.editorController:bind(id,self.sources[id] or Config.DefaultSource)
 self.loadingTankSource=false
	self.statusMemoTank=nil;self.renderedDiagnosticTank=nil
	self.pendingRequest=self.requests[id]; self.running=false;self.personalityRunning=false;self.lastObservedState=nil
	self:layoutSource();self:sourceStatusChanged();self:refreshSourceTitle()
end
-- A public tank may have many control leases with reset client request IDs.
-- Keep drafts, but never carry a previous lease's output/request fences across.
function IDE:setControlEpoch(epoch)
 if self.controlEpoch==epoch and self.controlTankId==self.tankId then return end
 self.statusMemoTank=nil;self.renderedDiagnosticTank=nil
 self.controlTankId=self.tankId;self.controlEpoch=epoch;self.pendingRequest=nil;self.lastObservedState=nil
 self.lastHardwareTank=nil;self.hardwareDraft=nil;self.hardwareDraftKey=nil;self.configurationAck=nil
 self.hardwareThreads=nil;self:updateHardwarePresentation()
 if self.tankId then
  self.scanOutputs[self.tankId]=nil;self.minimumScanRequests[self.tankId]=0
  self.runtimeReadings[self.tankId]=nil;self.requests[self.tankId]=nil;self.serverSources[self.tankId]=nil
 end
 self:renderEditorStatus();self:refreshSourceTitle()
 if self.programLibrary then self.programLibrary:close();self.programLibrary:update() end
 if self.tankId and self.onSource then self.onSource()end
end
-- Exact observations arrive privately, separate from public tank snapshots.
function IDE:receiveOutput(id,generation,requestId,reading)
	if requestId<(self.minimumScanRequests[id] or 0) then return end
	local output=self.scanOutputs[id]
 local serial=reading.programSerial or 0
 if output and generation==output.generation and requestId==output.requestId and serial<(output.programSerial or 0)then return end
 if output and (generation<output.generation or (generation==output.generation and requestId<output.requestId)) then return end
	if not output or output.generation~=generation or output.requestId~=requestId or output.programSerial~=serial then
		output={generation=generation,requestId=requestId,programSerial=serial,programKind=reading.programKind,programName=reading.programName,readings={},lines={},text=""}; self.scanOutputs[id]=output
	end
	output.receivedCount=(output.receivedCount or 0)+1
 if reading.kind=="print" then output.receivedPrints=(output.receivedPrints or 0)+1 end
	table.insert(output.readings,reading)
	local label=if reading.kind=="diagnostic" then "Log" elseif reading.kind=="print" then "print"
	 elseif reading.angle~=nil then string.format("Scanner(%.6g) ->",reading.angle)
	 elseif reading.kind=="scan" then "Scanner" else "Command"
	table.insert(output.lines,string.format("%s • L%d • t=%.3f • T%s • %s",label,reading.line,reading.timestamp,tostring(reading.thread or 1),reading.text))
	if #output.readings>Config.MaxOutputEvents then
		table.remove(output.readings,1)
		table.remove(output.lines,1)
	end
	if self.updateBayAvailability then
		output.text=nil -- The integrated editor joins once when it renders the log.
	else
		output.text="\n"..table.concat(output.lines,"\n")
	end
end
IDE.receiveScan=IDE.receiveOutput -- preserve existing callers while output now includes print
function IDE:layoutOutput(follow)
	local lines,longest=0,0
	for line in (self.output.Text.."\n"):gmatch("([^\n]*)\n") do lines+=1; longest=math.max(longest,#line) end
	local viewport=self.outputScroll.AbsoluteSize
	local width=math.max(1,viewport.X-12,longest*7.5+12)
	local height=math.max(1,lines*16+12)
	self.output.Size=UDim2.fromOffset(width,height)
	self.outputScroll.CanvasSize=UDim2.fromOffset(width+8,height+8)
	if follow then self.outputScroll.CanvasPosition=Vector2.new(self.outputScroll.CanvasPosition.X,math.max(0,height+8-viewport.Y)) end
end
function IDE:setOutput(message,force)
	-- Keep live log updates from clearing a selection while the player copies.
	if game:GetService("UserInputService"):GetFocusedTextBox()==self.output then
        local first,last=self.output.SelectionStart or -1,self.output.CursorPosition or -1
        if first>0 and last>0 and first~=last then self.outputNeedsRefresh=true;return end
    end
	self.outputNeedsRefresh=false
 local pages=self.outputPages
    if force or self.fullOutputMessage~=message or not pages then
        self.fullOutputMessage=message; pages=IDE.pages(message); self.outputPages=pages
    end
    local page=math.clamp(self.logPageIndex or #pages,1,#pages)
    self.currentLogPage=page
    local visible=pages[page]
    if not force and self.output.Text==visible then return end
	local scroll=self.outputScroll
	local canvas=scroll.CanvasSize
	local atBottom=not canvas or scroll.CanvasPosition.Y>=canvas.Y.Offset-scroll.AbsoluteSize.Y-8
	self.output.Text=visible; self:layoutOutput(self.logPageIndex==nil and atBottom)
end
function IDE:renderLogStatus()
 local reading=self.runtimeReadings and self.runtimeReadings[self.tankId]
 local runtime=reading and reading.runtime
 local own=self.lastObservedState
 if own and reading and ((reading.generation~=nil and reading.generation~=(own.generation or 0)) or (reading.requestId~=nil and reading.requestId~=(own.bwRunRequestId or own.bwRequestId or 0))) then runtime=nil end
 local history=self.scanOutputs[self.tankId]
 local received=if history then history.receivedPrints or 0 else 0
 local prints=if runtime and runtime.printCount~=nil then tostring(runtime.printCount) else "?"
 local pages=self.outputPages or {}
 local suffix=if runtime and (runtime.suppressedLogs or 0)>0 then " • rate-limited: "..tostring(runtime.suppressedLogs) else ""
 local first,last=self.output.SelectionStart or -1,self.output.CursorPosition or -1
 if game:GetService("UserInputService"):GetFocusedTextBox()==self.output and first>0 and last>0 and first~=last then suffix..=" • selection paused" end
 self.logStatus.Text=string.format("Prints run: %s • received: %d • page %d/%d",prints,received,self.currentLogPage or 1,math.max(1,#pages))..suffix
end
function IDE:layoutSource()
	local lines,longest,numbers=0,0,{}
	for line in (self.editor.Text.."\n"):gmatch("([^\n]*)\n") do
		lines+=1; if lines>1000 then break end
		longest=math.max(longest,#line)
		table.insert(numbers,tostring(lines))
	end
	local height=math.max(36,math.min(lines,1000)*18+16)
	local width=math.max(220,self.scroll.AbsoluteSize.X-48,math.min(longest,2000)*8.5+16)
	self.editor.Size=UDim2.fromOffset(width,height); self.gutter.Size=UDim2.fromOffset(34,height)
	self.gutter.Text=table.concat(numbers,"\n"); self.scroll.CanvasSize=UDim2.fromOffset(width+48,height)
end
-- The header describes the visible source/caret, never the tank VM's unrelated
-- program (for example an expanded autonomous personality with library lines).
function IDE:renderEditorStatus()
 local source=self.editor.Text
 local cursor=self.editor.CursorPosition
 if not cursor or cursor<1 then cursor=self.editorController and self.editorController.history.current.cursor or 1 end
 cursor=math.clamp(cursor,1,#source+1)
 local _,lineBreaks=source:sub(1,cursor-1):gsub("\n","")
 local _,allBreaks=source:gsub("\n","")
 local suffix="instruction …"
 if self.statusSource==source then
  if self.statusError then suffix="instruction — (syntax error)"
  else
   local index=0
   for _,entry in self.statusInstructions do if entry.line<=lineBreaks+1 then index=entry.index end end
   suffix=string.format("instruction %d/%d",index,#self.statusInstructions)
  end
 end
 self.current.Text=string.format("Line %d/%d • %s",lineBreaks+1,allBreaks+1,suffix)
 self.executionHighlight.Visible=false
 local own=self.lastObservedState;local submitted=self.submittedPrograms[self.tankId]
 if own and own.bwRunning then
  local authoritative=self.serverSources[self.tankId]
  local matching=(submitted and submitted.source==source and submitted.generation==(own.generation or 0)and submitted.requestId==(own.bwRunRequestId or own.bwRequestId or 0)and submitted.epoch==own.controlEpoch)or(authoritative and authoritative.text==source and authoritative.generation==(own.generation or 0)and authoritative.epoch==own.controlEpoch and authoritative.programSerial==own.bwProgramSerial)
  if matching then
   self.execution.Text=string.format("Running line %d • instruction %d/%d",own.bwLine or 0,own.bwIndex or 0,own.bwCount or 0)
   local line=own.bwLine or 0
   if line>=1 and line<=allBreaks+1 then
    local bounds=self.editor.TextBounds
    local row=if bounds and bounds.Y>0 then bounds.Y/(allBreaks+1)else 18
    self.executionHighlight.Position=UDim2.fromOffset(42,(line-1)*row)
    self.executionHighlight.Size=UDim2.new(0,self.editor.Size.X.Offset,0,row)
    self.executionHighlight.Visible=true
   end
  else self.execution.Text="Execution: different program running in tank"end
 elseif self.pendingRequest then self.execution.Text="Execution: awaiting server"
 else self.execution.Text="Execution: "..(own and own.bwStatus or "stopped")end
end
function IDE:sourceStatusChanged()
 self.statusRevision=(self.statusRevision or 0)+1
 local revision=self.statusRevision;local source=self.editor.Text
 self:renderEditorStatus()
 -- Do not compile the buffer on every render/cursor movement. Debounce typing;
 -- an old callback cannot overwrite a replacement/switch/undo's source mapping.
 task.delay(.2,function()
  if self.destroyed or self.statusRevision~=revision or self.editor.Text~=source then return end
  local parsed,err=Parser.parse(source);local entries={}
  if parsed then
   local ids={};for id in parsed.streams do table.insert(ids,id)end;table.sort(ids)
   for _,id in ids do for _,instruction in ipairs(parsed.streams[id])do
    table.insert(entries,{line=instruction.line,index=#entries+1})
   end end
  end
  self.statusSource=source;self.statusError=err;self.statusInstructions=entries
  self:renderEditorStatus()
 end)
end
function IDE:parseHardware(source)
 local lines={}; for line in (source.."\n"):gmatch("([^\n]*)\n") do if line:match("%S") then table.insert(lines,line) end end
 local config={tier=lines[1],devices={}}
 for i=2,#lines do
  local name,bus,allocation=lines[i]:match("^(%w+)%s+(%d+)%s+([%d.]+)%s*$")
  if not name or config.devices[name] then return nil,"Use: device bus allocation (one per line)." end
  config.devices[name]={bus=tonumber(bus),allocation=tonumber(allocation)}
 end
 local ok,reason=Hardware.validate(config); if not ok then return nil,reason end
 return config
end
function IDE:refreshSourceTitle()
 local source=self.serverSources[self.tankId]
 self.tankCode.Visible=source~=nil
 if self.isConfigureTank then
  self.titleBar.Text=if self.configureTankName then "Configure Tank — "..self.configureTankName else "Configure Tank"
  return
 end
 self.titleBar.Text=if source then source.name..(if self.dirtyDrafts[self.tankId]then " • local draft"else " • drag to move")else "BW Editor • drag to move"
end
function IDE:loadTankSource(source)
 if self.programLibrary then self.programLibrary:bindTankSource(source) end
 self.loadingTankSource=true
 self.editorController:loadSource(source.text)
 self.loadingTankSource=false
 self.sourceBaselines[self.tankId]=source.text;self.dirtyDrafts[self.tankId]=false;self.editedDrafts[self.tankId]=false
 self.sources[self.tankId]=source.text;self:refreshSourceTitle();self:renderEditorStatus()
end
function IDE:receiveTankSource(id,reading)
 local source=reading.source
 if type(source)~="table"or type(source.text)~="string"then return end
 source=table.clone(source);source.name=if type(source.name)=="string"then source.name else "Tank program";source.generation=reading.generation;source.requestId=reading.requestId;source.epoch=reading.controlEpoch
 self.serverSources[id]=source
 if id~=self.tankId then return end
 if self.editor.Text==source.text then
  if source.program and self.programLibrary and not self.programLibrary:binding() and not self.editedDrafts[id] then
   self.programLibrary:bindTankSource(source)
  end
  self.sourceBaselines[id]=source.text;self.dirtyDrafts[id]=false
 elseif not self.dirtyDrafts[id]and not self.editedDrafts[id]then self:loadTankSource(source)else self.dirtyDrafts[id]=true end
 self:refreshSourceTitle();self:renderEditorStatus()
end
function IDE:receiveRuntime(id,reading)
 local old=self.runtimeReadings[id]
 if old and reading.generation~=nil and old.generation~=nil then
  if reading.generation<old.generation or (reading.generation==old.generation and reading.requestId~=nil and old.requestId~=nil and reading.requestId<old.requestId)then return end
 end
 if not reading.configurationResult and old then reading.configurationResult=old.configurationResult end
 self.runtimeReadings[id]=reading
 self:receiveTankSource(id,reading)
 if id==self.tankId and reading.configuration then
  local threads=Hardware.Tiers[reading.configuration.tier].threads
  if self.hardwareThreads~=threads then
   self.hardwareThreads=threads
   self:refreshHardwareTitle()
  end
  if self.programLibrary then self.programLibrary:hardwareChanged(reading.configuration) end
 end
end
function IDE:updateHardwareWorkbench()
 local config=self.hardwareDraft
 local state=self.lastObservedState
 if not config or not state or not state.tankType then return end
 local profile=if state.assembly then Components.resolve(Components.decodeAssembly(state.assembly)) else Components.forWeapon(state.tankType,state.weaponId)
 self.workbench:update(config.devices,Hardware.Tiers[config.tier].threads,config,profile,self.configEditor.TextEditable)
end

function IDE:refreshHardwareTitle()
 self.hardwareButton.Text=if self.hardwarePanel.Visible then "Edit BW Code"
  elseif self.hardwareThreads then string.format("Hardware Configuration / %d threads",self.hardwareThreads) else "Hardware Configuration"
end

function IDE:updateHardwarePresentation()
 self:refreshHardwareTitle()
 local graphical=self.hardwareDraft~=nil
  and self.lastObservedState~=nil and self.lastObservedState.tankType~=nil
 local showGraphical=graphical and not self.hardwareAdvanced
 self.workbench.frame.Visible=showGraphical
 self.configEditor.Visible=not showGraphical
 self.diagnosticScroll.Visible=not showGraphical
 self.hardwareViewToggle.Visible=graphical
  self.hardwareWorkbenchStatus.Visible=showGraphical
 if showGraphical and self.hardwarePanel.Visible then
  local state=self.lastObservedState
  local profileKey=state.tankType..":"..(state.weaponId or "")..":"..(state.assembly and state.assembly.Chassis or "")
  if self.workbench.currentDevices~=self.hardwareDraft.devices or self.hardwareProfileKey~=profileKey then
   self.hardwareProfileKey=profileKey
   self:updateHardwareWorkbench()
  end
 else
  self.workbench:cancelDrag()
  self.workbench:closeBusPicker()
 end
end

function IDE:renderRuntime()
 local reading=self.runtimeReadings[self.tankId]; if not reading then return end
 local own=self.lastObservedState
 local clock=reading.runtime and reading.runtime.clock
 if self.renderedDiagnostic==reading and self.renderedDiagnosticTank==self.tankId and self.renderedDiagnosticGeneration==(own and own.generation)and self.renderedDiagnosticRun==(own and own.bwRunRequestId)and self.renderedDiagnosticSerial==(own and own.bwProgramSerial)and self.renderedDiagnosticClock==clock then return end
 self.renderedDiagnostic=reading;self.renderedDiagnosticTank=self.tankId;self.renderedDiagnosticGeneration=own and own.generation;self.renderedDiagnosticRun=own and own.bwRunRequestId;self.renderedDiagnosticSerial=own and own.bwProgramSerial;self.renderedDiagnosticClock=clock
 local config=reading.configuration
 if config then
  self.hardwareThreads=Hardware.Tiers[config.tier].threads
  self.configEditor.TextEditable=config.allocations==nil and not self.garageOnly
  self.applyHardware.Visible=self.configEditor.TextEditable
  if config.allocations then
   local lines={config.tier,"Garage bus configuration"}
   for _,name in Hardware.Categories do table.insert(lines,string.format("%s %.1f%%",name,config.allocations[name])) end
   self.configEditor.Text=table.concat(lines,"\n")
  elseif self.lastHardwareTank~=self.tankId or reading.configurationResult then
   local lines={config.tier}; local names={}; for name in config.devices do table.insert(names,name) end; table.sort(names)
   for _,name in names do local d=config.devices[name]; table.insert(lines,string.format("%s %d %g",name,d.bus,d.allocation)) end
   self.configEditor.Text=table.concat(lines,"\n")
  end
  if self.configEditor.TextEditable or config.wiring then
   local busKey={tostring(self.tankId),config.tier,tostring(config.tuning and config.tuning.scanners),tostring(config.tuning and config.tuning.weapon)}
   for name,device in config.devices do table.insert(busKey,name..":"..device.bus..":"..tostring(device.allocation)) end
   table.sort(busKey)
   busKey=table.concat(busKey,";")
   if busKey~=self.hardwareDraftKey or (reading.configurationResult and self.configurationAck~=reading.configurationResult) then
    self.hardwareDraft=Hardware.copy(config)
    self.hardwareDraftKey=busKey
   end
   self.configurationAck=reading.configurationResult
  else
   self.hardwareDraft=nil;self.hardwareDraftKey=nil;self.configurationAck=nil
  end
  self:updateHardwarePresentation()
  if reading.configurationResult then self.hardwareWorkbenchStatus.Text="Config: "..reading.configurationResult end
  self.lastHardwareTank=self.tankId
 end
 local spec=Hardware.Tiers[config and config.tier or "Hexadeca"]
 local lines={string.format("%d threads, %d ticks, queue %d",spec.threads,spec.ticks,spec.queue),if reading.configurationResult then "Config: "..reading.configurationResult else "Device bus allocation%"}
 local r=reading.runtime
 local own=self.lastObservedState
 if own and ((reading.generation~=nil and reading.generation~=(own.generation or 0))or(reading.requestId~=nil and reading.requestId~=(own.bwRunRequestId or own.bwRequestId or 0)))then r=nil end
 if r then
  table.insert(lines,string.format("%s • %.3fs • %d ticks/cycle",r.tier,r.clock,r.ticksPerCycle))
  table.insert(lines,string.format("Scans: %d • log attempts: %d • omitted: %d",r.scanCount or 0,r.outputCount or 0,r.suppressedLogs or 0))
  local ids={}; for id in r.threads do table.insert(ids,id) end; table.sort(ids)
  for _,id in ids do local t=r.threads[id]; table.insert(lines,string.format("T%d L%d %s %s ticks=%.1f",id,t.line,t.state,t.waiting,t.ticks)..string.format(" loops=%d prints=%d",t.loopTests or 0,t.prints or 0)..string.format(" depth=%d %s",t.callDepth or 0,t.functionName or "")); if t.error and t.error~="" then table.insert(lines,"  "..t.error) end end
  local names={}; for name in r.devices do table.insert(names,name) end; table.sort(names)
  for _,name in names do local d=r.devices[name]; local idsInQueue={}; for _,c in d.queue do table.insert(idsInQueue,tostring(c.id)..":"..c.op) end
   table.insert(lines,string.format("%s B%d %g%% active=%s Q[%s]",name,d.bus,d.allocation,if d.active then tostring(d.active.id)..":"..d.active.op else "idle",table.concat(idsInQueue,",")))
   if d.steeringDegrees~=nil then table.insert(lines,string.format("  wheel target %.1f degrees (+left / -right)",d.steeringDegrees)) end
   if d.acquisitionSeconds then
    table.insert(lines,string.format("  %.1f° / %.1f studs • %.2fs acquisition",d.coneWidth,d.range,d.acquisitionSeconds))
   end
   if d.active and d.active.acquisitionRemaining then
    table.insert(lines,string.format("  Scan in progress • %.2fs remaining",d.active.acquisitionRemaining))
   end
   if d.lastScan then
    local reading=d.lastScan
    local result=if reading.status=="success" then tostring(reading.count).." objects" else reading.reason or "failed"
    table.insert(lines,string.format("  scans %d ok / %d failed • %s @ %.3fs",d.scanSuccesses or 0,d.scanFailures or 0,result,reading.timestamp))
   end
  end
 end
 if r then for _,c in r.recent or {} do if c.state=="failed" or c.state=="cancelled" then table.insert(lines,string.format("#%d T%d %s %s",c.id,c.thread,c.state,c.reason or "")) end end end
 self.diagnostics.Text=table.concat(lines,"\n")
 local height=math.max(120,#lines*30); self.diagnostics.Size=UDim2.new(1,-8,0,height); self.diagnosticScroll.CanvasSize=UDim2.fromOffset(0,height)
end
function IDE:update(state)
 self.lastObservedState=state
 if self.isConfigureTank and self.configureTankName~=(state and (state.tankName or state.tankType)) then
  self.configureTankName=state and (state.tankName or state.tankType)
  self:refreshSourceTitle()
 end
 local hiddenWorkspace=self.updateBayAvailability and not self.frame.Visible
 if not hiddenWorkspace then self:renderRuntime() end
	if not state then
	 self.running=false;self.personalityRunning=false
	 if not hiddenWorkspace then self:renderEditorStatus() end
	 return
	end
	self.running=state.bwRunning==true
 self.personalityRunning=self.running and state.bwProgramKind=="Personality"
 if self.pendingRequest and (state.bwRequestId or 0)<self.pendingRequest then return end
 self.pendingRequest=nil
 if hiddenWorkspace then return end
	self.editor.TextEditable=not self.running or self.personalityRunning
 local history=self.scanOutputs[self.tankId]
 if history and history.text==nil then history.text="\n"..table.concat(history.lines,"\n") end
 local logText=history and history.text
 local memo=self.statusMemo or{};self.statusMemo=memo
 local same=self.statusMemoTank==self.tankId and self.statusMemoLog==logText and self.statusMemoVisible==self.frame.Visible
 for _,key in statusKeys do if memo[key]~=state[key]then same=false;break end end
 if same and self.outputNeedsRefresh then
  local first,last=self.output.SelectionStart or -1,self.output.CursorPosition or -1
  if game:GetService("UserInputService"):GetFocusedTextBox()~=self.output or first<1 or last<1 or first==last then same=false end
 end
 if same then
  if self.renderedLogReading~=self.runtimeReadings[self.tankId]then self.renderedLogReading=self.runtimeReadings[self.tankId];self:renderLogStatus()end
  return
 end
 for _,key in statusKeys do memo[key]=state[key]end
 self.statusMemoTank=self.tankId;self.statusMemoLog=logText;self.statusMemoVisible=self.frame.Visible
	local status=state.bwStatus or "idle"
	self:renderEditorStatus()
	local message=(if self.running then (state.bwInstruction or "").."\n" else "")..(state.bwMessage or "Ready. BW controls the selected tank while running.")
	local output=self.scanOutputs[self.tankId]
	if output and output.generation==(state.generation or 0) and output.requestId==(state.bwRunRequestId or state.bwRequestId or 0) then
		local provenance=if output.programName then string.format("%s • %s • run %d\n",tostring(self.tankId),output.programName,output.programSerial)else ""
  if state.bwProgramSerial==nil or output.programSerial==state.bwProgramSerial then message=provenance..output.text:sub(2).."\n"..message end
	elseif output and (output.generation<(state.generation or 0) or output.requestId<(state.bwRunRequestId or state.bwRequestId or 0)) then self.scanOutputs[self.tankId]=nil end
	if state.bwWarning and state.bwWarning~="" then message..="\n"..state.bwWarning end
	self:setOutput(message)
 self:renderLogStatus()
	self.output.TextColor3=if status=="error" then Color3.fromRGB(255,157,125) else Color3.fromRGB(238,239,220)
end
function IDE:destroy()
 self.workbench:destroy()
 if self.window then self.window.stop()end
 self.editorController:destroy()
	self.destroyed=true
	self.handbook:destroy()
	for _,connection in self.connections do connection:Disconnect() end
	self.gui:Destroy()
end
return IDE
