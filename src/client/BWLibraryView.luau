-- A single editor panel for the account library. Tank drafts remain in BWIDE.
local View={}
View.__index=View
local function widget(parent,class,name,text,x,y,w,h)
 local item=Instance.new(class)
 item.Name=name;item.Text=text;item.Font=Enum.Font.GothamMedium;item.TextSize=13
 item.TextColor3=Color3.fromRGB(235,237,222);item.BackgroundColor3=Color3.fromRGB(41,56,62)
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
 local bar=widget(ide.frame,"TextButton","ProgramLibrary","Programs",.02,63,.46,22)
 bar.TextScaled=true
 local limit=Instance.new("UITextSizeConstraint");limit.MaxTextSize=13;limit.Parent=bar
 self.bar=bar
 local panel=Instance.new("Frame")
 panel.Name="ProgramLibraryPanel";panel.ZIndex=14;panel.Size=UDim2.new(1,-16,1,-34);panel.Position=UDim2.fromOffset(8,30)
 panel.BackgroundColor3=Color3.fromRGB(24,35,42);panel.Active=true;panel.Visible=false;panel.Parent=ide.frame
 self.panel=panel
 local function button(name,label,x,y,w,action)
  local item=widget(panel,"TextButton",name,label,x,y,w,26)
  item.Activated:Connect(action)
  return item
 end
 button("ClosePrograms","Close",.79,5,.19,function() self:close() end)
 self.title=widget(panel,"TextLabel","LoadedProgram","",.02,5,.75,26)
 self.status=widget(panel,"TextLabel","ProgramSaveStatus","",.02,34,.96,27)
 self.name=widget(panel,"TextBox","ProgramName","",.02,65,.96,28)
 self.name.ClearTextOnFocus=false;self.name.PlaceholderText="Program name for Save As, Rename or Duplicate"
 self.name.TextWrapped=false
 button("NewProgram","New",.02,97,.20,function() self:replace(false) end)
 button("SaveProgram","Save",.24,97,.20,function()
  local pending=self.pendingTest
  self:save(false,pending and pending.after,pending and pending.source)
 end)
 button("SaveAsProgram","Save As",.46,97,.22,function() self:save(true) end)
 self.auto=button("AutosaveProgram","",.70,97,.28,function() self.autosave=not self.autosave;self:update() end)
 button("ApplyProgram","Apply",.02,128,.21,function() if self.selected then self:replace(self.selected) end end)
 button("RenameProgram","Rename",.25,128,.21,function() self:manage("Rename") end)
 button("DuplicateProgram","Duplicate",.48,128,.23,function() self:manage("Duplicate") end)
 button("DeleteProgram","Delete",.73,128,.25,function()
  if self.selected then self:confirm("Delete “"..self.selected.name.."”?",{{"Delete",function() self:manage("Delete") end}}) end
 end)
 local list=Instance.new("ScrollingFrame")
 list.Name="SavedPrograms";list.ZIndex=15;list.BackgroundColor3=panel.BackgroundColor3;list.BorderSizePixel=0
 list.Position=UDim2.new(.02,0,0,160);list.Size=UDim2.new(.96,0,1,-164)
 list.ScrollBarThickness=6;list.CanvasSize=UDim2.fromOffset(0,0);list.Parent=panel;self.list=list
 bar.Activated:Connect(function() if panel.Visible then self:close() else self:open() end end)
 self:update()
 return self
end
function View:binding()
 return self.bindings[self.ide.tankId]
end
function View:update()
 local current=self:binding()
 local dirty=current and current.source~=self.ide.editor.Text or (not current and self.ide.dirtyDrafts[self.ide.tankId])
 local name=if current then current.name else "Working source"
 local title=name..(if dirty then " • Unsaved changes" else "")
 self.title.Text=title
 self.status.Text=(self.message or "")..(if self.report then (if self.message then " • " else "")..self.report.status else "")
 self.auto.Text=(if self.autosave then "☑ " else "☐ ").."Autosave as I test"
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
   if self.panel.Visible and not self.message then self.status.Text=detail(self.report) end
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
 local modal=Instance.new("Frame")
 modal.Name="ProgramConfirmation";modal.ZIndex=21;modal.Position=UDim2.fromScale(.06,.40)
 modal.Size=UDim2.new(.88,0,0,100);modal.BackgroundColor3=Color3.fromRGB(52,67,70);modal.Active=true;modal.Visible=true;modal.Parent=self.panel
 self.dialog=modal
 widget(modal,"TextLabel","Prompt",message,.02,5,.96,43)
 table.insert(actions,{"Cancel",function() end})
 for index,action in actions do
  widget(modal,"TextButton",action[1],action[1],(index-1)/#actions+.02,58,1/#actions-.04,30).Activated:Connect(function()
   self:clearConfirmation();action[2]()
  end)
 end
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
 self.serial+=1
 self:clearConfirmation();self.name:ReleaseFocus();self.panel.Visible=false
end
function View:refresh()
 for _,child in self.list:GetChildren() do child:Destroy() end
 self.selected=nil
 self.listSerial=(self.listSerial or 0)+1
 local serial,id=self.listSerial,self.ide.tankId
 local result=self:call("List")
 if serial~=self.listSerial or not self.panel.Visible or id~=self.ide.tankId then return end
 if not result.ok then self:show(result.message);return end
 local y=0
 for _,entry in result.programs do
  local value=detail(entry.compatibility)
  local _,breaks=value:gsub("\n","")
  local height=38+breaks*20
  local row=widget(self.list,"TextButton","SavedProgram",entry.name.."\n"..value,0,y,.97,height)
  y+=height+3
  row.Activated:Connect(function()
   self.selected=entry
   self.name.Text=entry.name
   self:show("Selected "..entry.name..". Choose Apply to load its source.")
  end)
 end
 self.list.CanvasSize=UDim2.fromOffset(0,y)
end
function View:save(asNew,after,source)
 if self.busy or not self.ide.tankId then return end
 local bound=if asNew then nil else self:binding()
 if not bound and not self.name.Text:find("%S") then
  self.panel.Visible=true
  self:show("Enter a name, then choose Save.")
  if after then self.pendingTest={after=after,source=source} end
  return
 end
 local id,epoch=self.ide.tankId,self.ide.controlEpoch
 source=source or self.ide.editor.Text
 self.pendingTest=nil
 self.busy=true
 self:show("Saving…")
 local result=self:call("Save",{id=bound and bound.id,revision=bound and bound.revision,name=self.name.Text,source=source})
 self.busy=false
 if result.ok then self.bindings[id]=result.program end
 if id~=self.ide.tankId or epoch~=self.ide.controlEpoch then return end
 if result.ok and self.ide.libraryName then self.ide.libraryName.Text=result.program.name end
 self:show(if result.ok then "Saved" else result.message)
 if after then after(result.ok) elseif result.ok and self.panel.Visible then self:refresh() end
end
function View:replace(entry)
 if self.busy then return end
 local id,epoch=self.ide.tankId,self.ide.controlEpoch
 local function apply()
  local source=self.ide.editor.Text
  local result=if entry then self:call("Read",{id=entry.id}) else {ok=true}
  if self.ide.tankId~=id or self.ide.controlEpoch~=epoch or self.ide.editor.Text~=source or not self.panel.Visible then return end
  if not result.ok then self:show(result.message);return end
  local program=result.program
  self.bindings[id]=program
  self.name.Text=if program then program.name else ""
  self.ide:loadWorkingProgram(if program then program.source else "",program and program.name)
  self:show(if program then "Loaded "..program.name else "New program")
  self:close()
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
function View:manage(operation)
 if self.busy or not self.selected then return end
 local entry=self.selected
 local id,epoch=self.ide.tankId,self.ide.controlEpoch
 self.busy=true
 local result=self:call(operation,{id=entry.id,revision=entry.revision,name=self.name.Text,confirm=operation=="Delete"})
 self.busy=false
 if not result.ok then self:show(result.message);return end
 for tank,binding in self.bindings do
  if binding.id==entry.id then
   if operation=="Delete" then self.bindings[tank]=nil
   elseif operation=="Rename" then self.bindings[tank]=result.program end
  end
 end
 if id~=self.ide.tankId or epoch~=self.ide.controlEpoch then return end
 self:show(if operation=="Delete" then "Program deleted. Working source retained." else "Saved")
 self:refresh()
end
function View:beforeTest(run)
 local source=self.ide.editor.Text
 if not self.autosave then run(source);return end
 if self.busy then return end
 local function saveAndRun()
  self:close()
  run(source)
 end
 if not self:binding() then
  self.panel.Visible=true
  self.name.Text=""
  self.pendingTest={after=saveAndRun,source=source}
  self:show("Name this program and choose Save to test.")
  return
 end
 self:save(false,saveAndRun,source)
end

return View
