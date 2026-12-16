local UIS=game:GetService("UserInputService")
local Controls=require(script.Parent.UI.Components.Controls)
local Style=require(script.Parent.UI.InteractionStyle)
local Confirm=require(script.Parent.UI.ConfirmActions)
local Palette=require(script.Parent.UI.Theme).palettes.Engineering
-- A single editor panel for the account library. Tank drafts remain in BWIDE.
local View={}
View.__index=View
local function widget(parent,class,name,text,x,y,w,h)
 local item=Instance.new(class)
 item.Name=name;item.Text=text
 if class=="TextButton" then Style.paintAction(item,"Secondary",Palette)
 else Style.fill(item,if class=="TextBox" then Palette.Input else Palette.Panel);Style.text(item,"Caption",Palette.TextPrimary) end
 item.BorderSizePixel=0;item.ZIndex=if parent:IsA("GuiObject") then parent.ZIndex+1 else 1
 item.TextWrapped=true;item.Position=UDim2.new(x,0,0,y);item.Size=UDim2.new(w,0,0,h);item.Parent=parent
 return item
end
local function detail(report)
 if not report then return "" end
 local lines={report.status}
 for _,issue in report.issues do
  table.insert(lines,(if issue.line then "Line "..issue.line.." · " else "")..issue.message)
 end
 return table.concat(lines,"\n")
end
function View.new(ide,request,context)
 local self=setmetatable({ide=ide,request=request,context=context,bindings={},serial=0,autosave=false},View)
 local bar=widget(ide.frame,"TextButton","ProgramLibrary","File ▾",.02,63,.46,22)
 bar.TextScaled=true
 local limit=Instance.new("UITextSizeConstraint");limit.MaxTextSize=13;limit.Parent=bar
 self.bar=bar
 local panel=Instance.new("Frame")
 panel.Name="ProgramLibraryPanel";panel.ZIndex=14;panel.Size=UDim2.new(1,-16,1,-34);panel.Position=UDim2.fromOffset(8,30)
 panel.BackgroundColor3=Palette.Window;panel.Active=true;panel.Visible=false;panel.Parent=ide.frame
 self.panel=panel
 local function button(name,label,x,y,w,action)
  local item=widget(panel,"TextButton",name,label,x,y,w,26)
  item.Activated:Connect(action)
  return item
 end
 self.closeButton=button("ClosePrograms","Close",.79,5,.19,function() self:close() end)
 self.title=widget(panel,"TextLabel","LoadedProgram","",.02,5,.75,26)
 self.status=widget(panel,"TextLabel","ProgramSaveStatus","",.02,34,.96,27)
 self.name=widget(panel,"TextBox","ProgramName","",.02,65,.96,28)
 self.name.ClearTextOnFocus=false;self.name.PlaceholderText="Program name"
 self.name.TextWrapped=false
 self.newButton=button("NewProgram","New",.02,97,.20,function() self:replace(false) end)
 self.saveButton=button("SaveProgram","Save",.24,97,.20,function()
  local pending=self.pendingTest
  if self.fileMenu and not self.name.Visible and not self:binding() then
   self:requestName(false,nil,nil,"Name this program, then choose Save.",true)
   return
  end
  self:save(self.namingAsNew==true,pending and pending.after,pending and pending.source)
 end)
 self.saveAsButton=button("SaveAsProgram","Save As",.46,97,.22,function()
  self:requestName(true,nil,nil,nil,true)
 end)
 self.cancelNameButton=Controls.button(panel,"Cancel","Secondary",function() self:cancelName() end,{size="Compact"})
 self.cancelNameButton.Name="CancelProgramSave"
 self.cancelNameButton.Position=UDim2.new(.46,0,0,97)
 self.cancelNameButton.Visible=false
 table.insert(ide.connections,UIS.InputBegan:Connect(function(input)
  if input.KeyCode==Enum.KeyCode.Escape and ide.frame.Visible and self.cancelNameButton.Visible then self:cancelName() end
 end))
 self.auto=button("AutosaveProgram","",.70,97,.28,function() self.autosave=not self.autosave;self:update() end)
 self.loadButton=button("ApplyProgram","Use Program",.02,128,.21,function() if self.selected then self:replace(self.selected,not self.fileMenu) end end)
 local list=Instance.new("ScrollingFrame")
 list.Name="SavedPrograms";list.ZIndex=15;list.BackgroundColor3=panel.BackgroundColor3;list.BorderSizePixel=0
 list.Position=UDim2.new(.02,0,0,160);list.Size=UDim2.new(.96,0,1,-164)
 list.ScrollBarThickness=6;list.CanvasSize=UDim2.fromOffset(0,0);list.Parent=panel;self.list=list
 bar.Activated:Connect(function() if panel.Visible then self:close() else self:open() end end)
 self:update()
 return self
end
function View:embed(parent,show,showCode,menuBar,menuHost,closeOtherMenu)
 self.bar.Name="StandaloneProgramLibrary"
 self.bar:Destroy()
 self.panel.Parent=parent
 self.panel.Position=UDim2.fromOffset(0,0)
 self.panel.Size=UDim2.fromScale(1,1)
 self.panel.BackgroundColor3=Palette.Window
 self.closeButton.Visible=false
 self.showEmbedded,self.showCode=show,showCode
 local popup=Controls.scroll(menuHost)
 popup.Name="BWFileMenu";popup.ZIndex=18;popup.Visible=false
 popup.Position=UDim2.fromOffset(8,32);popup.Size=UDim2.new(.92,0,1,-40)
 popup.BackgroundTransparency=0
 Style.surface(popup,Palette.Card,Palette.ControlBorder,Style.metrics.controlRadius)
 Controls.padding(popup,Style.spacing.sm,Style.spacing.xs)
 Controls.stack(popup,Style.spacing.xs)
 Controls.create(popup,"UISizeConstraint",{MaxSize=Vector2.new(288,235)})
 self.fileMenu=popup
 local function menuItem(item,order)
  item.Parent=popup;item.LayoutOrder=order;item.ZIndex=19;item.Size=UDim2.new(1,0,0,Style.metrics.compact)
 end
 Controls.toolbarButton(menuBar,"File","Secondary",function()
  closeOtherMenu()
  if popup.Visible then self:closeMenu() else popup.Visible=true end
 end)
 local load=Controls.button(popup,"Open / Load","Secondary",function() self:closeMenu();show() end,{size="Compact"})
 self.openButton=load
 load.Name="LoadProgram";load.AutomaticSize=Enum.AutomaticSize.None
 menuItem(self.name,0);menuItem(self.status,1);menuItem(self.newButton,2);menuItem(load,3)
 menuItem(self.saveButton,4);menuItem(self.saveAsButton,5);menuItem(self.auto,6)
 self.ide.tankCode.Text="Load Tank Program"
 menuItem(self.ide.tankCode,7);menuItem(self.cancelNameButton,8)
 self.name.Visible=false
 Style.paintAction(self.saveButton,"Primary",Palette)
 local libraryActions=Controls.toolbar(self.panel)
 libraryActions.Position=UDim2.fromOffset(4,4)
 libraryActions.Size=UDim2.new(1,-8,0,0);libraryActions.ZIndex=15
 self.libraryActions=libraryActions
 self.filterButton=Controls.toolbarButton(libraryActions,"Compatibility: All","Secondary",function()
  self.compatibilityFilter=((self.compatibilityFilter or 0)+1)%3
  self.filterButton.Text=({"Compatibility: All","Compatible and warnings","Incompatible"})[self.compatibilityFilter+1]
  self:refresh()
 end)
 self.filterButton.Name="CompatibilityFilter";self.filterButton.ZIndex=16
 self.loadButton.Parent=libraryActions;self.loadButton.Size=UDim2.fromOffset(108,28)
 self.editButton=Controls.toolbarButton(libraryActions,"Edit in BW Code","Secondary",function()
  if self.selected then self:replace(self.selected,true) end
 end)
 self.editButton.Name="EditSelectedProgram";self.editButton.ZIndex=16
 self.empty=Controls.text(self.list,"","Body","TextSecondary")
 self.empty.Name="EmptyPrograms";self.empty.ZIndex=16
 table.insert(self.ide.connections,libraryActions:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()self:layoutEmbedded()end))
 self:layoutEmbedded()
end

function View:layoutEmbedded()
 if not self.libraryActions then return end
 local top=math.clamp(self.libraryActions.AbsoluteSize.Y+8,36,67)
 self.list.Position=UDim2.new(.02,0,0,top)
 self.list.Size=UDim2.new(.96,0,1,-top-4)
end

function View:cancelName()
 if self.busy then return end
 self.pendingTest=nil
 self.namingAsNew=nil
 self.cancelNameButton.Visible=false
 self.name:ReleaseFocus()
 if self.fileMenu then self:closeMenu() else self:close() end
 self:show(nil)
end

function View:closeMenu()
 if not self.fileMenu then return end
 self.fileMenu.Visible=false
 self.name:ReleaseFocus()
 self.name.Visible=false
 self.cancelNameButton.Visible=false
 for _,item in {self.newButton,self.openButton,self.saveAsButton,self.auto,self.ide.tankCode} do item.Visible=true end
 self.ide.tankCode.Visible=self.ide.serverSources[self.ide.tankId]~=nil
 self.saveButton.Text="Save"
 self.pendingTest=nil
 self.namingAsNew=nil
end

function View:requestName(asNew,after,source,message,clear)
 if self.showCode then self.showCode() end
 self.namingAsNew=asNew
 self.pendingTest=if after then {after=after,source=source} else nil
 local surface=self.fileMenu or self.panel
 surface.Visible=true;self.name.Visible=true;self.cancelNameButton.Visible=true
 if self.fileMenu then
  for _,item in {self.newButton,self.openButton,self.saveAsButton,self.auto,self.ide.tankCode} do item.Visible=false end
 else self.saveAsButton.Visible=false end
 self.saveButton.Text=if asNew then "Save copy" else "Save"
 if self.fileMenu then self.fileMenu.CanvasPosition=Vector2.zero end
 if clear then self.name.Text="" end
 self:show(message or "Name the copy, then choose Save.")
 self.name:CaptureFocus()
end

function View:binding()
 return self.bindings[self.ide.tankId]
end
function View:bindTankSource(source)
 local program=source.program
 local id=self.ide.tankId
 if program and type(program.id)=="string" and type(program.name)=="string" and type(program.revision)=="number" then
  local current=self:binding()
  if not current or current.id~=program.id or current.revision<=program.revision then
   self.bindings[id]={id=program.id,name=program.name,revision=program.revision,source=source.text}
  end
  self.name.Text=self.bindings[id].name
 else
  self.bindings[id]=nil
  self.name.Text=""
 end
 self:update()
end
function View:update()
 local current=self:binding()
 local dirty=current and current.source~=self.ide.editor.Text or (not current and self.ide.dirtyDrafts[self.ide.tankId])
 local tankSource=self.ide.serverSources[self.ide.tankId]
 local name=if current then current.name elseif tankSource and not dirty then tankSource.name else "Working source"
 local title=name..(if dirty then " • Unsaved changes" else "")
 self.title.Text=if self.dirtyIndicator then name else title
 if self.dirtyIndicator then self.dirtyIndicator.Visible=dirty==true end
 self.status.Text=(self.message or "")..(if self.report then (if self.message then " • " else "")..self.report.status else "")
 self.auto.Text="Autosave as I test: "..(if self.autosave then "On" else "Off")
 self.bar.Text=if current or dirty then title else "Programs"
 if self.message then self.bar.Text..=" • "..self.message
 elseif self.report then self.bar.Text..=" • "..self.report.status end
end
function View:call(operation,payload)
 payload=payload or {}
 if self.context then payload.tankId,payload.tankDraft=self.context() end
 local ok,value=pcall(self.request,operation,payload)
 if ok and type(value)=="table" then return value end
 return {ok=false,message="Program library unavailable. Try again."}
end
function View:show(message)
 self.message=message
 self.status.Text=message or ""
 self:update()
end
function View:inspect()
 self:update()
 if not self.ide.tankId or not self.ide.frame.Visible then return end
 self.serial+=1
 local serial,source,id=self.serial,self.ide.editor.Text,self.ide.tankId
 task.delay(.35,function()
  if self.serial~=serial or not self.ide.frame.Visible then return end
  local result=self:call("Inspect",{source=source})
  if self.serial==serial and self.ide.tankId==id and self.ide.editor.Text==source and result.ok then
   self.report=result.compatibility
   self:update()
   if (self.panel.Visible or (self.fileMenu and self.fileMenu.Visible)) and not self.message then self.status.Text=detail(self.report) end
  end
 end)
end
function View:hardwareChanged(config)
 local entries={config.tier}
 for name,device in config.devices do
  table.insert(entries,string.format("%s/%s/%s",name,device.bus,device.allocation))
 end
 table.sort(entries)
 local key=table.concat(entries,",")
 if self.hardwareKey~=key then
  self.hardwareKey=key
  self:inspect()
  if self.panel.Visible then self:refresh() end
 end
end
function View:clearConfirmation()
 if self.dialog then self.dialog:Destroy();self.dialog=nil end
end
function View:confirm(message,actions)
 self:clearConfirmation()
 local buttons={{label="Cancel"}}
 for _,action in actions do
  table.insert(buttons,{label=action[1],role=if action[1]=="Save" then "primary" else "destructive",run=action[2]})
 end
 self.dialog=Confirm.show(if self.panel.Visible then self.panel else self.ide.frame,"ProgramConfirmation",message,buttons,function() self.dialog=nil end)
end
function View:open()
 self.ide:releaseTextFocus();self.ide.workbench:cancelDrag()
 self.panel.Visible=true
 self:show(nil)
 self:refresh()
 self:inspect()
end
function View:close()
 self.listSerial=(self.listSerial or 0)+1
 self.pendingTest=nil
 self.namingAsNew=nil
 self.saveButton.Text="Save"
 self.cancelNameButton.Visible=false
 self.saveAsButton.Visible=true
 self.serial+=1
 self:clearConfirmation();self:closeMenu();self.name:ReleaseFocus();self.panel.Visible=false
end
function View:refresh()
 for _,child in self.list:GetChildren() do if child~=self.empty then child:Destroy() end end
 if self.empty then self.empty.Visible=false end
 self:enableSelection(false)
 self.selected=nil
 self.listSerial=(self.listSerial or 0)+1
 local serial,id=self.listSerial,self.ide.tankId
 local result=self:call("List")
 if serial~=self.listSerial or not self.panel.Visible or id~=self.ide.tankId then return end
 if not result.ok then
  self:show(result.message)
  if self.empty then self.empty.Text=result.message or "Could not load your programs.";self.empty.Visible=true end
  return
 end
 local y=0
 local selectedRow
 for _,entry in result.programs do
  local incompatible=entry.compatibility and entry.compatibility.status=="Incompatible"
  if (self.compatibilityFilter==1 and (incompatible or not entry.compatibility))
   or (self.compatibilityFilter==2 and not incompatible) then continue end
  local value=(if entry.revision then ("Revision %s • "):format(entry.revision) else "")..detail(entry.compatibility)
  local _,breaks=value:gsub("\n","")
  local height=38+breaks*20
  local row=widget(self.list,"TextButton","SavedProgram",entry.name.."\n"..value,0,y,.97,height)
  y+=height+3
  row.Activated:Connect(function()
   self.selected=entry
   if selectedRow then Style.paintAction(selectedRow,"Secondary",Palette) end
   selectedRow=row;Style.paintAction(row,"Selection",Palette)
   self:enableSelection(true)
   if not self.fileMenu then self.name.Text=entry.name end
  end)
 end
 if self.empty and y==0 then
  self.empty.Text=if #result.programs==0 then "No saved programs. Save your working source from File in BW Code."
   else "No programs match this compatibility filter."
  self.empty.Visible=true
 end
 self.list.CanvasSize=UDim2.fromOffset(0,math.max(y,if self.empty and y==0 then 44 else 0))
end
function View:enableSelection(enabled)
 for _,button in {self.loadButton,self.editButton} do
  button.Active=enabled;button.Interactable=enabled;button.Selectable=enabled
 end
end

function View:save(asNew,after,source)
 if self.busy or not self.ide.tankId then return end
 local bound=if asNew then nil else self:binding()
 if not bound and not self.name.Text:find("%S") then
  self:requestName(asNew,after,source,"Enter a name, then choose Save.")
  return
 end
 local id,epoch=self.ide.tankId,self.ide.controlEpoch
 source=source or self.ide.editor.Text
 self.pendingTest=nil
 self.busy=true
 self.cancelNameButton.Active=false
 self:show("Saving…")
 local result=self:call("Save",{id=bound and bound.id,revision=bound and bound.revision,name=if bound then bound.name else self.name.Text,source=source})
 self.busy=false
 self.cancelNameButton.Active=true
 if result.ok then self.bindings[id]=result.program end
 if id~=self.ide.tankId or epoch~=self.ide.controlEpoch then return end
 if result.ok and self.ide.libraryName then self.ide.libraryName.Text=result.program.name end
 if result.ok then
  self.cancelNameButton.Visible=false
  self.namingAsNew=nil
  self.saveButton.Text="Save"
  self.saveAsButton.Visible=true
  self:closeMenu()
 elseif after and self.cancelNameButton.Visible then self.pendingTest={after=after,source=source} end
 if not result.ok and after and not self.cancelNameButton.Visible then
  if self.fileMenu then self.fileMenu.Visible=true else self.panel.Visible=true end
 end
 self:show(if result.ok then "Saved" else result.message or "Program could not be saved. Try again.")
 if after then after(result.ok) elseif result.ok and self.panel.Visible then self:refresh() end
end
function View:replace(entry,edit,tankSource)
 if self.busy then return end
 local id,epoch=self.ide.tankId,self.ide.controlEpoch
 local function apply()
  local serial=self.listSerial
  local source=self.ide.editor.Text
  local result=if entry then self:call("Read",{id=entry.id}) else {ok=true}
  if self.listSerial~=serial or self.ide.tankId~=id or self.ide.controlEpoch~=epoch or self.ide.editor.Text~=source or not (self.panel.Visible or (self.fileMenu and self.ide.frame.Visible)) then return end
  if not result.ok then self:show(result.message);return end
  local program=result.program
  if tankSource then self.ide:loadTankSource(tankSource)
  else
   self.bindings[id]=program
   self.name.Text=if program then program.name else ""
   self.ide:loadWorkingProgram(if program then program.source else "",program and program.name)
  end
  self:show(if tankSource then "Loaded tank program" elseif program then "Loaded "..program.name else "New program")
  self:closeMenu()
  if edit~=false or not entry then
   self:close()
   if self.showCode then self.showCode() end
  end
 end
 local current=self:binding()
 if (current and current.source~=self.ide.editor.Text) or (not current and self.ide.dirtyDrafts[id]) then
  self:confirm("Save your changes before loading another program?",{
   {"Save",function()
    local original=self.ide.editor.Text
    self:save(false,function(ok)
     if ok and self.ide.editor.Text==original then apply()
     elseif ok then self:show("Saved earlier changes. The newer draft is still open.") end
    end,original)
   end},
   {"Discard",apply},
  })
 else apply() end
end
function View:beforeTest(run)
 local source=self.ide.editor.Text
 if not self.autosave then run(source);return end
 if self.busy then return end
 local function saveAndRun(ok)
  if not ok then return end
  self:close()
  if self.showCode then self.showCode() end
  run(source)
 end
 if not self:binding() then
  self:requestName(false,saveAndRun,source,"Name this program and choose Save to test.",true)
  return
 end
 self:save(false,saveAndRun,source)
end

return View
