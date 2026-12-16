local ArenaFormats=require(game.ReplicatedStorage.Shared.ArenaFormats)
-- Private saved-world UI. All network waits are cancellable from this screen.
local State=require(game.ReplicatedStorage.Shared.WorldEditorState)
local Http=game:GetService("HttpService")
local Filter=require(game.ReplicatedStorage.Shared.ArenaWorldFilter)
local Style=require(script.Parent.Parent.UI.InteractionStyle)
local Skin=require(script.Parent.WorldEditorSkin)
local Controls=require(script.Parent.Parent.UI.Components.Controls)
local Rows=require(script.Parent.WorldPickerRows)
local Library={};Library.__index=Library
local function make(class,parent,props)
 local node=Instance.new(class);for k,v in props do node[k]=v end;node.Parent=parent;return node
end
local function button(parent,text,x,y,width)
 local control=make("TextButton",parent,{Text=text,Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(width,32),TextSize=14})
 Style.control(control,"panel")
 control.Selectable=false
 return control
end
function Library.new(parent,request,onLoad,onPlay)
 local self=setmetatable({request=request,onLoad=onLoad,onPlay=onPlay,revisions={},saved={},authoringSaved={},authoringPending={},globalPending={},autosaveWorlds={},authoringUnavailable={},epoch=0},Library)
 self.frame=make("Frame",parent,{Name="MyWorlds",Position=UDim2.fromScale(.1,.12),Size=UDim2.fromScale(.8,.76),BackgroundColor3=Color3.fromRGB(33,39,25),Visible=false,Active=true,ZIndex=20})
 Style.surface(self.frame,Style.navy)
 self.backdrop=make("TextButton",parent,{Name="WorldLibraryBackdrop",Visible=false,Text="",BackgroundTransparency=1,
  Size=UDim2.fromScale(1,1),ZIndex=19})
 self.backdrop.Activated:Connect(function() self:hide() end)
 local title=make("TextLabel",self.frame,{Text="MY WORLDS  /  private saves",Position=UDim2.fromOffset(20,12),Size=UDim2.new(1,-40,0,32),BackgroundTransparency=1,TextColor3=Color3.fromRGB(244,178,78),TextSize=20,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left})
 local function field(name,y)
  return make("TextBox",self.frame,{Name=name,PlaceholderText=name,Text="",ClearTextOnFocus=false,Position=UDim2.fromOffset(20,y),Size=UDim2.new(1,-40,0,32),TextColor3=Color3.fromRGB(241,222,174),BackgroundColor3=Color3.fromRGB(61,71,45),Font=Enum.Font.Gotham,TextSize=14})
 end
 self.name=field("World name",56);self.id=field("World ID (change for a new save)",96)
 self.save=button(self.frame,"Save",20,140,90)
 self.play=button(self.frame,"Save & Play",120,140,150);Style.action(self.play,"primary");self.play.Selectable=false
 self.refresh=button(self.frame,"Refresh saves",280,140,140)
 for index, control in ipairs({self.save,self.play,self.refresh}) do
  control.Position=UDim2.new((index-1)/3,20,0,140)
  control.Size=UDim2.new(1/3,-17,0,32)
  control.TextScaled=true
  make("UITextSizeConstraint",control,{MaxTextSize=14})
 end
 self.status=make("TextLabel",self.frame,{Text="",Position=UDim2.fromOffset(20,180),Size=UDim2.new(1,-40,0,60),BackgroundTransparency=1,TextColor3=Color3.fromRGB(241,222,174),TextSize=14,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left,Font=Enum.Font.Gotham})
 self.list=make("ScrollingFrame",self.frame,{Position=UDim2.fromOffset(20,248),Size=UDim2.new(1,-40,1,-300),BackgroundTransparency=1,CanvasSize=UDim2.fromOffset(0,0),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=5,BorderSizePixel=0})
 make("UIListLayout",self.list,{Padding=UDim.new(0,8),SortOrder=Enum.SortOrder.LayoutOrder})
 self.close=button(self.frame,"Back to editing",20,0,160);self.close.Position=UDim2.new(0,20,1,-42)
 self.close.Activated:Connect(function() self:hide() end)
 self.save.Activated:Connect(function() self:saveWorld(false) end)
 self.play.Activated:Connect(function() self:saveWorld(true) end)
 self.refresh.Activated:Connect(function() self:run(function(epoch) self:fetch(epoch) end) end)
 self:buildPicker()
 return self
end
function Library:current(epoch) return self.frame.Visible and self.epoch==epoch end
function Library:call(action,payload)
 assert(self.request,"Saved worlds are unavailable in this build")
 local response=self.request(action,payload)
 assert(type(response)=="table" and response.ok,response and response.message or "World service did not reply")
 return response
end
function Library:run(fn)
 if self.busy or not self.frame.Visible then return end
 self:cancelDelete()
 self.busy=true;local epoch=self.epoch
 local status=if self.picker.Visible then self.pickerStatus else self.status
 status.Text="Working…"
 task.spawn(function()
  local ok,err=pcall(fn,epoch)
  if not self:current(epoch) then return end
  self.busy=false
  if not ok then
   local message=tostring(err)
   status.Text=if message:match("^%[[a-z_]+%]") then message else message:gsub("^.-:%d+:%s*","")
   if self.onStatus then self.onStatus(status.Text) end
  end
 end)
end
function Library:buildPicker()
 self.legacy=self.frame:GetChildren()
 local picker=Skin.inset(self.frame,"OpenWorldPicker")
 picker.BackgroundColor3=Style.navy
 picker.Size=UDim2.fromScale(1,1);picker.Visible=false
 self.picker=picker
 local header=Skin.header(picker,"OPEN WORLD  /  MY WORLDS")
 header.Position=UDim2.fromOffset(10,8);header.Size=UDim2.new(1,-20,0,28)
 self.search=make("TextBox",picker,{Name="SearchWorlds",Text="",PlaceholderText="Search by world or game name",ClearTextOnFocus=false,
  Position=UDim2.fromOffset(12,45),Size=UDim2.new(1,-116,0,30),Font=Skin.font})
 self.pickerStatus=make("TextLabel",picker,{Name="PickerStatus",Text="",Position=UDim2.new(0,12,1,-85),
  Size=UDim2.new(1,-24,0,38),BackgroundTransparency=1,TextColor3=Skin.ink,TextWrapped=true,TextSize=12,
  TextXAlignment=Enum.TextXAlignment.Left,Font=Skin.font})
 local style={on=function(_,signal,callback) signal:Connect(callback) end}
 self.pickerStyle=style
 Skin.field(style,self.search)
 local refresh=button(picker,"Refresh",0,45,88);refresh.Position=UDim2.new(1,-96,0,44)
 self.publishedFilter=button(picker,"Published only",12,80,132)
 Skin.button(style,self.publishedFilter)
 self.publishedFilter.Activated:Connect(function()
  self.publishedOnly=not self.publishedOnly
  self.publishedFilter.Text=if self.publishedOnly then "✓ Published only" else "Published only"
  self:renderPicker()
 end)
 self.pickerList=make("ScrollingFrame",picker,{Name="WorldResults",Position=UDim2.fromOffset(12,112),Size=UDim2.new(1,-24,1,-202),
  BackgroundColor3=Skin.recess,BorderSizePixel=0,CanvasSize=UDim2.fromOffset(0,0),AutomaticCanvasSize=Enum.AutomaticSize.Y,
  ScrollingDirection=Enum.ScrollingDirection.Y,ScrollBarThickness=4})
 make("UIListLayout",self.pickerList,{SortOrder=Enum.SortOrder.LayoutOrder})
 local cancel=button(picker,"Cancel",0,0,72);cancel.Position=UDim2.new(1,-84,1,-40)
 self.pickerDelete=button(picker,"Delete",12,0,112);self.pickerDelete.Position=UDim2.new(0,12,1,-40)
 for _,control in {refresh,cancel,self.pickerDelete} do Skin.button(style,control) end
 self:buildArenaFilters(picker,style)
 cancel.Activated:Connect(function() self:hide() end)
 refresh.Activated:Connect(function() self:run(function(epoch) self:fetch(epoch) end) end)
 self.search:GetPropertyChangedSignal("Text"):Connect(function() if picker.Visible then self:renderPicker() end end)
 self.search.FocusLost:Connect(function(enter) if enter and picker.Visible then self:openSelected() end end)
 self.pickerDelete.Activated:Connect(function()
  local world=self.selectedWorld
  if not world or self.busy then return end
  if self.confirmDelete~=self.pickerDelete then
   self.confirmDelete=self.pickerDelete;self.pickerDelete.Text="Confirm Delete"
   self.pickerStatus.Text="Delete the saved world “"..world.name.."”? Select Confirm Delete to continue."
   return
  end
  self:run(function(epoch)
   self:call("Delete",{id=world.id,revision=self.revisions[world.id] or world.revision})
   if not self:current(epoch) then return end
   self.revisions[world.id]=nil;self.saved[world.id]=nil
   self.authoringSaved[world.id]=nil;self.authoringPending[world.id]=nil
   self.selectedWorld=nil
   self:fetch(epoch)
  end)
 end)
end
local formats={one_vs_one="1v1",two_vs_two="2v2",three_vs_three="3v3"}
local function choices(entries)
 local result={}
 for id,name in entries do table.insert(result,{id=id,name=name}) end
 table.sort(result,function(a,b)return a.name<b.name or (a.name==b.name and a.id<b.id) end)
 return result
end

function Library:buildArenaFilters(picker,style)
 self.arenaFilterToggle=button(picker,"Filters",0,45,68)
 self.arenaFilterToggle.Position=UDim2.new(1,-168,0,44);self.arenaFilterToggle.Visible=false
 Skin.button(style,self.arenaFilterToggle)
 self.arenaFilterRow=Skin.inset(picker,"ArenaFilters")
 self.arenaFilterRow.Position=UDim2.fromOffset(12,79);self.arenaFilterRow.Size=UDim2.new(1,-24,0,84)
 self.arenaFilterRow.ZIndex=4;self.arenaFilterRow.Active=true;self.arenaFilterRow.Visible=false
 self.arenaFilterToggle.Activated:Connect(function() self.arenaFilterRow.Visible=not self.arenaFilterRow.Visible end)
 local done=button(self.arenaFilterRow,"Done",0,0,72)
 done.Position=UDim2.new(1,-76,1,-27);done.Size=UDim2.fromOffset(72,23)
 Skin.button(style,done)
 done.Activated:Connect(function() self.arenaFilterRow.Visible=false end)
 self.arenaFilterButtons={}
 local definitions={{"arena","Arena"},{"mode","Compatible"},{"assignment","Assigned"},{"format","Format"},
  {"publication","Catalog"},{"private","Private"}}
 for index,definition in definitions do
  local key,label=definition[1],definition[2]
  local control=button(self.arenaFilterRow,label,0,0,0)
  control.Position=UDim2.new(((index-1)%3)/3,0,0,math.floor((index-1)/3)*27)
  control.Size=UDim2.new(1/3,-4,0,25);control.TextScaled=true
  make("UITextSizeConstraint",control,{MaxTextSize=12})
  self.arenaFilterButtons[key]={control=control,label=label}
  Skin.button(style,control)
  control.Activated:Connect(function()
   local options=self.arenaChoices[key] or {}
   local current=0
   for i,option in options do if option.id==self.arenaFilters[key] then current=i end end
   local choice=options[current+1]
   self.arenaFilters[key]=choice and choice.id
   control.Text=label..": "..(choice and choice.name or "Any")
   self:renderPicker()
  end)
 end
 self.arenaPublish=button(picker,"Publish",0,0,100)
 self.arenaWithdraw=button(picker,"Withdraw",0,0,98)
 for i,control in {self.arenaPublish,self.arenaWithdraw} do
  control.Size=UDim2.new(.48,-6,0,23);control.Position=UDim2.new((i-1)*.5,12,1,-104);control.Visible=false
  Skin.button(style,control)
 end
 self.arenaPublish.Activated:Connect(function() self:publishArena("ArenaPublishWorld") end)
 self.arenaWithdraw.Activated:Connect(function() self:publishArena("ArenaWithdrawWorld") end)
end

function Library:setArenaFiltersVisible(visible)
 self.arenaFilterToggle.Visible=visible
 if not visible then self.arenaFilterRow.Visible=false end
 self.search.Size=UDim2.new(1,if visible then -185 else -116,0,30)
 self.pickerList.Size=UDim2.new(1,-24,1,-202-(if visible and self.arenaDeveloper then 20 else 0))
end

function Library:fetchArena(epoch)
 if self.arenaLoading==epoch then return end
 self.arenaLoading=epoch
 task.spawn(function()
  local catalogOk,catalog=pcall(self.request,"ArenaOpenWorldGames")
  if not self:current(epoch) or not self.picker.Visible then return end
  if catalogOk and catalog and catalog.ok then
   self.worldGames=catalog.games
   self.worldOwner=catalog.owner
   self:renderPicker()
  end
  local ok,response=pcall(self.request,"ArenaListWorlds")
  if self.arenaLoading==epoch then self.arenaLoading=nil end
  if not self:current(epoch) or not self.picker.Visible then return end
  if not ok or type(response)~="table" or not response.ok then
   self.arenaError="Arena metadata unavailable. Saved worlds can still be opened."
   if not self.busy then self:renderPicker() end
   return
  end
  self.arenaError=nil
  self.arena=response.worlds
  self.arenaDeveloper=response.developer
  local names,availableFormats={},{}
  for id,name in formats do availableFormats[id]=name end
  for _,info in self.arena do
   for _,mode in info.modes or {} do names[mode.id]=mode.name end
   for _,format in info.metadata.formats do availableFormats[format]=availableFormats[format] or ArenaFormats.label(format) end
  end
  self.arenaChoices={arena={{id=true,name="Eligible"}},private={{id=true,name="Ready"}},mode=choices(names),
   assignment=choices(names),format=choices(availableFormats),publication=choices({
    published="Published",unpublished="Unpublished",withdrawn="Withdrawn",changed="Draft changed",
   })}
  for key,entry in self.arenaFilterButtons do
   entry.control.Text=entry.label..": Any"
   for _,choice in self.arenaChoices[key] do
    if self.arenaFilters[key]==choice.id then entry.control.Text=entry.label..": "..choice.name end
   end
  end
  self:setArenaFiltersVisible(true)
  self:renderPicker()
 end)
end

function Library:updateArenaActions(world)
 local info=world and self.arena and self.arena[world.id]
 local pointer=info and info.publication
 self.arenaPublish.Visible=self.arenaDeveloper==true and info~=nil and info.publicReady==true and not info.needsSourceSave and (not pointer or not pointer.active or info.changed)
 self.arenaWithdraw.Visible=self.arenaDeveloper==true and pointer~=nil and pointer.active
 self.arenaPublish.Text=if pointer and pointer.active then "Publish updated revision" else "Publish saved world"
 if info and not self.busy then
  local status=if info.error then "Arena validation: "..info.error elseif pointer and pointer.active then
   (if info.changed then "Published with unpublished draft changes" else "Published")
   elseif info.publicReady then "Ready for official publication"
   elseif pointer then "Withdrawn" else "Unpublished"
  self.pickerStatus.Text=status..(if info.needsSourceSave then "  /  Resave Arena configuration for this revision." else "")..(if info.privateReady then "  /  Ready for private matches when available" else "")
 end
end

function Library:publishArena(action)
 local world=self.selectedWorld
 local info=world and self.arena and self.arena[world.id]
 if not info or not self.arenaDeveloper then return end
 self:run(function(epoch)
  self:call(action,{id=world.id,revision=info.revision,sourceIdentity=info.sourceIdentity,publicationRevision=info.publication and info.publication.revision or 0})
  if not self:current(epoch) then return end
  self.busy=false
  self:fetchArena(epoch)
 end)
end

function Library:selectWorld(world)
 if self.selectedWorld~=world then self:cancelDelete() end
 self.selectedWorld=world
 for item,row in pairs(self.pickerRows or {}) do
  row.BackgroundColor3=if item==world then Skin.active else Skin.recess
 end
 self.pickerDelete.Interactable=world~=nil
 self:updateArenaActions(world)
 Skin.refresh(self.pickerDelete)
end
function Library:renderPicker()
 for _,row in self.pickerList:GetChildren() do if row:IsA("GuiObject") then row:Destroy() end end
 self.pickerRows={}
 self.lastClick=nil
 local query=self.search.Text:lower()
 local catalog=self.worldGames or {}
 local function published(world)
  local info=self.arena and self.arena[world.id]
  if info and info.publication and info.publication.active then return true end
  for _,game in catalog[world.id] or {} do if game.publication=="Published" then return true end end
  return false
 end
 local worlds=Rows.hierarchy(self.worlds or {},query,catalog,function(world)
  return (not self.publishedOnly or published(world)) and Filter.matches(self.arena and self.arena[world.id],self.arenaFilters or {})
 end)
 local selected
 local id=self.selectedWorld and self.selectedWorld.id
 for index,world in worlds do
  local row=Controls.card(self.pickerList)
  row.Name="SavedWorldRow"
  row.LayoutOrder=index
  self.pickerRows[world]=row
  if world.id==id then selected=world end
  Controls.text(row,world.name,"Heading3")
  Controls.text(row,(self.worldOwner or "Your save").." · "..(if published(world) then "Published" else "Unpublished"),"Caption")
  for _,game in catalog[world.id] or {} do
   if self.publishedOnly and game.publication~="Published" then continue end
   local labels,seen={},{}
   for _,format in game.formats do
    local label=if ArenaFormats.isIndividual(format) then "No Teams" else ArenaFormats.label(format)
    if not seen[label] then seen[label]=true;table.insert(labels,label) end
   end
   local gameRow=Controls.column(row)
   Controls.padding(gameRow,Style.spacing.md,0)
   Controls.text(gameRow,game.name,"Body")
   Controls.text(gameRow,game.gameType.." · "..game.publication.." · "..table.concat(labels,", "),"Caption","TextSecondary")
  end
  Controls.button(row,"Open","Primary",function()
   if self.busy then return end
   self:selectWorld(world)
   self:openSelected()
  end)
  if self.arena and self.arena[world.id] then
   Controls.button(row,"Publication details","Secondary",function() self:selectWorld(world) end)
  end
 end
 self:selectWorld(selected)
 if not self.busy and not (selected and self.arena and self.arena[selected.id]) then
  local prompt=(if #worlds==0 then (if query=="" then "No saved worlds." else "No worlds match your search.")
   else string.format("%d saved worlds shown. Opening replaces the current draft.",#worlds))
  self.pickerStatus.Text=(self.pickerStorage or "")..prompt..(if self.arenaError then " "..self.arenaError else "")
 end
end
function Library:applyLoad(saved)
 local id=saved.document.id
 self.document=self.onLoad(saved.document,saved.authoring and saved.authoring.document)
 self.authoringSaved[id]=saved.authoring
 self.authoringUnavailable[id]=if saved.authoringUnavailable then true else nil
 self.authoringPending[id]=nil
 self.globalPending[id]=nil
 self.revisions[id]=saved.revision
 self.saved[id]=State.copy(self.document)
 self.copyMode=false
 self.name.Text=saved.document.name;self.id.Text=id
 if saved.authoringUnavailable and self.onStatus then
  self.onStatus("Global opened. Game configurations are unavailable. Reopen this world to retry.")
 end
end

function Library:loadWorld(world,epoch)
 local saved=self:call(if self.editingAuthoring then "LoadEditing" else "Load",world.id)
 if self:current(epoch) then self:applyLoad(saved) end
end
function Library:openSelected()
 local world=self.selectedWorld
 if not world then return end
 self:run(function(epoch)
  self:loadWorld(world,epoch)
  if self:current(epoch) then self:hide() end
 end)
end
function Library:fetch(epoch, retryBusy)
 local result
 if retryBusy then
  -- A recent save or list can still occupy the per-player world service.
  for attempt=1,3 do
   local response=self.request and self.request("List")
   if not self:current(epoch) then return end
   if response and response.ok then result=response;break end
   local message=response and response.message or "Saved worlds are unavailable."
   if message~="Please wait a moment and try again." or attempt==3 then error(message,0) end
   self.pickerStatus.Text="Waiting for the world service…"
   task.wait(1)
   if not self:current(epoch) then return end
  end
 else
  result=self:call("List")
 end
 if not self:current(epoch) then return end
 self.editingAuthoring=result.editingAuthoring==true
 if self.picker.Visible then
  local listed={}
  for _,world in ipairs(result.worlds) do listed[world.id]=world.revision end
  for id,revision in pairs(self.revisions) do
   if listed[id]~=revision then self.revisions[id]=nil;self.saved[id]=nil end
  end
  self.pickerStorage=if result.teamTest then "TEAM TEST • Your Studio saves. " elseif result.temporary then "STUDIO SESSION ONLY • " else ""
  self.worlds=result.worlds
  self.busy=false
  self:renderPicker()
  self:fetchArena(epoch)
  return
 end
 for _,node in self.list:GetChildren() do if node:IsA("GuiObject") then node:Destroy() end end
 local listed={}
 for index,world in result.worlds do
  listed[world.id]=world.revision
  local row=make("Frame",self.list,{Size=UDim2.new(1,-8,0,36),LayoutOrder=index,BackgroundTransparency=1})
  local open=button(row,"Open  •  "..world.name.."  ["..world.id.."]",0,0,200)
  open.Size=UDim2.new(1,-126,1,0);open.TextTruncate=Enum.TextTruncate.AtEnd
  local delete=button(row,"Delete",0,0,118)
  delete.Position=UDim2.new(1,-118,0,0);delete.Size=UDim2.new(0,118,1,0)
  delete.BackgroundColor3=Color3.fromRGB(110,48,48)
  open.Activated:Connect(function()
   self:run(function(token)
    self:loadWorld(world,token)
    if self:current(token) then self.status.Text="Opened revision "..self.revisions[world.id]..". Return to editing, or Save & Play." end
   end)
  end)
  delete.Activated:Connect(function()
   if self.busy or not self.frame.Visible then return end
   if self.confirmDelete~=delete then
    self:cancelDelete()
    self.confirmDelete=delete
    delete.Text="Confirm Delete"
    self.status.Text="Delete the saved world “"..world.name.."”? Select Confirm Delete to continue."
    return
   end
   self:run(function(token)
    self:call("Delete",{id=world.id,revision=self.revisions[world.id] or world.revision})
    self.revisions[world.id]=nil;self.saved[world.id]=nil
   self.authoringSaved[world.id]=nil;self.authoringPending[world.id]=nil
    if not self:current(token) then return end
    row:Destroy()
    self.status.Text="Deleted the save for “"..world.name.."”. The current editor draft is still open."
   end)
  end)
 end
 for id,revision in self.revisions do
  if listed[id]~=revision then self.revisions[id]=nil;self.saved[id]=nil end
 end
 self.status.Text=(if result.temporary then "STUDIO: saves last only until you stop Play. " elseif result.storage=="Http" then "Saved privately to the BattleWorks world service. " else "Saved privately to your Roblox account. ").."Open a save before updating it. Opening replaces your draft. Change World ID for a separate save."
 if result.teamTest then self.status.Text="TEAM TEST • Your Studio saves. Open a world, then Save & Play to load it for everyone in this test session."..(if #result.worlds==0 then " No saves found for this account; check that you saved in local Studio using the same account." else "") end
end
function Library:cancelDelete()
 if self.confirmDelete then self.confirmDelete.Text="Delete";self.confirmDelete=nil end
end
function Library:open(document,mode)
 self:cancelDelete()
 self.save.Text="Save"
 self.epoch+=1;self.busy=false;self.document=document
 self.name.Text=document.name;self.id.Text=if mode=="copy" then "" else document.id;self.frame.Visible=true
 self.backdrop.Visible=true
 self.copyMode=mode=="copy"
 self.picker.Visible=mode=="open"
 for _,control in ipairs(self.legacy) do if control:IsA("GuiObject") then control.Visible=mode~="open" end end
 if self.picker.Visible then
  self.busy=true
  self.selectedWorld=nil;self.worlds=nil;self.pickerStorage=nil;self.search.Text=""
  self.worldGames=nil;self.worldOwner=nil;self.publishedOnly=false;self.publishedFilter.Text="Published only"
  self.arena=nil;self.arenaFilters={};self.arenaDeveloper=false;self.arenaError=nil
  self:setArenaFiltersVisible(false)
  self:renderPicker()
  self.busy=false
  self:run(function(epoch)
   self.pickerStatus.Text="Loading saved worlds…"
   self:fetch(epoch,true)
  end)
  return
 end
 if mode=="playground" then
  self:run(function(epoch)
   local saved=self:call("Playground",{authoring=true})
   if not self:current(epoch) then return end
   self:applyLoad(saved)
   self:hide()
  end)
 elseif mode=="save" then self:saveWorld(false)
 elseif mode=="test" then self:saveWorld(true)
 elseif self.copyMode then self.status.Text="Enter a new World ID and select Save."
 else self:run(function(epoch) self:fetch(epoch) end) end
end
function Library:hasUnsavedGames()
 local envelope=self.gameContexts:envelope()
 local saved=self.authoringSaved[envelope.global.id]
 return not State.equal(envelope.games,saved and saved.document.games or {})
  or not State.equal(envelope.defaults,saved and saved.document.defaults)
end

function Library:saveNotice(message,failed)
 self.saveMessage=message
 if self.onSaveStatus then self.onSaveStatus(message,failed) end
end

function Library:write(action,payload,pending,id)
 assert(self.request,"Saved worlds are unavailable in this build")
 local result=self.request(action,payload)
 if type(result)=="table" and not result.ok and result.writeAttempted==false then pending[id]=nil end
 assert(type(result)=="table" and result.ok,result and result.message or "World service did not confirm the save")
 return result
end

function Library:persist(envelope)
 local copy=envelope.global
 local id=copy.id
 local revision=self.revisions[id] or 0
 local pending=self.globalPending[id]
 if self.saved[id] then copy.gameplay.sourceIdentity=self.saved[id].gameplay.sourceIdentity end
 if pending or revision==0 or not State.equal(copy,self.saved[id]) then
  local intent=pending or {document=State.copy(copy),revision=revision,requestId=Http:GenerateGUID(false)}
  self.globalPending[id]=intent
  local result=self:write("Save",intent,self.globalPending,id)
  assert(result.revision==intent.revision+1,"Could not confirm the Global revision.")
  self.globalPending[id]=nil
  local saved=State.copy(intent.document)
  saved.gameplay.sourceIdentity=result.document and result.document.gameplay.sourceIdentity
  revision=result.revision
  self.revisions[id],self.saved[id]=revision,saved
  copy.gameplay.sourceIdentity=saved.gameplay.sourceIdentity
  -- An acknowledged older intent must finish before sending the newer draft.
  if not State.equal(copy,saved) then return self:persist(envelope) end
 end
 local saved=self.authoringSaved[id]
 local previous=self.authoringPending[id]
 if not previous and State.equal(envelope.games,saved and saved.document.games or {})
  and State.equal(envelope.defaults,saved and saved.document.defaults) then return revision end
 assert(not self.authoringUnavailable[id],"Game configurations are unavailable. Reopen this world before editing games.")
 local expected=saved and saved.revision or 0
 local payload=previous or {id=id,worldRevision=revision,revision=expected,requestId=Http:GenerateGUID(false),document=envelope}
 self.authoringPending[id]=payload
 local result=self:write("SaveAuthoring",payload,self.authoringPending,id)
 assert(result.revision==payload.revision+1 and result.document and result.document.global.id==id,
  "Could not confirm the game configuration revision.")
 self.authoringSaved[id]=result
 self.authoringPending[id]=nil
 if previous then return self:persist(envelope) end
 return revision
end

function Library:isAutosaved(id)
 return self.revisions[id]~=nil or self.autosaveWorlds[id]==true
end

function Library:autosave()
 if not self.gameContexts or self.destroyed then return end
 local id=self.gameContexts:global().id
 self.saveGeneration=(self.saveGeneration or 0)+1
 if not self:isAutosaved(id) then return end
 local ticket=self.saveGeneration
 task.delay(.5,function()
  if not self.destroyed and ticket==self.saveGeneration and self.gameContexts:global().id==id then self:flush() end
 end)
end

function Library:flush(callback,explicit)
 if self.destroyed then return end
 if callback and self.flushAction then return end
 if callback then self.flushAction={callback=callback,explicit=explicit} end
 if self.writing then
  if not callback then self.rerun=true end
  return
 end
 local current=self.gameContexts and self.gameContexts:global()
 if not explicit and not (current and self:isAutosaved(current.id)) then
  self.flushAction=nil
  if callback then callback(true) end
  return
 end
 self.writing=true
 task.spawn(function()
  local ok,result=pcall(function()
   local revision,generation,startedAction
   repeat
    self.rerun=false
    local action=self.flushAction
    startedAction=action
    local override=action and type(action.explicit)=="table" and action.explicit or nil
    if override and not self:current(override.epoch) then return nil end
    local envelope=self.gameContexts:envelope()
    if override then envelope.global.id,envelope.global.name=override.id,override.name end
    local source=self.gameContexts:global()
    generation=self.saveGeneration
    local saved=self.saved[envelope.global.id]
    if not State.equal(saved,envelope.global) or self:hasUnsavedGames() or self.globalPending[envelope.global.id]
     or self.authoringPending[envelope.global.id] then self:saveNotice("Saving…") end
    -- Recover an older game write against its original Global revision before advancing Global.
    local pending=self.authoringPending[envelope.global.id]
    if pending then self:persist(State.copy(pending.document)) end
    revision=self:persist(envelope)
    if self.gameContexts:global()==source and (not override or self:current(override.epoch)) then
     self.gameContexts:commitIdentity(envelope.global)
    end
   until not self.rerun and startedAction==self.flushAction and (generation==self.saveGeneration or not self.flushAction)
   return revision
  end)
  self.writing=false
  local action=self.flushAction
  self.flushAction=nil
  if self.destroyed then return end
  if ok and result==nil then return end
  if ok then self:saveNotice("Saved — Revision "..result)
  else
   result=tostring(result):gsub("^.-:%d+:%s*","")
   self:saveNotice("Save failed · "..result,true)
  end
  if action then action.callback(ok,result) end
 end)
end

function Library:saveWorld(play)
 if not self.frame.Visible then return end
 if self.busy or self.flushAction then
  if self.flushAction and self.flushAction.explicit and self:current(self.flushAction.explicit.epoch) then
   self.status.Text="Saving… Waiting for confirmation."
  else
   self.status.Text="Another world operation is in progress. Try Save again when it finishes."
  end
  return
 end
 self.id:ReleaseFocus();self.name:ReleaseFocus()
 local id,name=self.id.Text,self.name.Text
 local gameId=self.gameContexts and self.gameContexts.active
 if self.copyMode and (id=="" or id==self.document.id or (self.revisions[id] or 0)>0) then
  self.status.Text="Enter an unused World ID to save a copy."
  return
 end
 local epoch=self.epoch
 self.busy=true
 self.status.Text=if self.writing then "Saving… Waiting for the current save to finish." else "Saving…"
 if not play then self.save.Text="Saving…" end
 self:flush(function(ok,result)
  if not self:current(epoch) then return end
  self.busy=false
  if not ok then
   self.save.Text="Save"
   self.status.Text="Save failed · "..result
   return
  end
  self.copyMode=false
  self.status.Text="Saved — Revision "..result
  if not play then
   self.save.Text="Save again"
   if self.onStatus then self.onStatus("World saved successfully · Revision "..result) end
   return
  end
  self:run(function(token)
   local sidecar=self.authoringSaved[id]
   local response=self:call("SandboxPlay",{id=id,revision=result,gameId=gameId,gameRevision=if gameId and sidecar then sidecar.revision else nil})
   if not self:current(token) then return end
   if response.launch then self:hide();self.onPlay()
   elseif response.teleporting then self.status.Text="Traveling to your private battlefield…" end
  end)
 end,{id=id,name=name,epoch=epoch})
end
function Library:hide() self:cancelDelete();if self.picker.Visible then self.search:ReleaseFocus() end;self.picker.Visible=false;self.frame.Visible=false;self.backdrop.Visible=false;self.epoch+=1;self.busy=false end
function Library:destroy() self.destroyed=true;self:hide();Skin.release(self.pickerStyle);self.backdrop:Destroy();self.frame:Destroy() end
return Library
