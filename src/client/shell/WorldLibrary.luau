-- Private saved-world UI. All network waits are cancellable from this screen.
local State=require(game.ReplicatedStorage.Shared.WorldEditorState)
local Skin=require(script.Parent.WorldEditorSkin)
local Library={};Library.__index=Library
local function make(class,parent,props)
 local node=Instance.new(class);for k,v in props do node[k]=v end;node.Parent=parent;return node
end
local function button(parent,text,x,y,width)
 return make("TextButton",parent,{Text=text,Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(width,32),BackgroundColor3=Color3.fromRGB(61,71,45),TextColor3=Color3.fromRGB(241,222,174),TextSize=14,Font=Enum.Font.GothamMedium,Selectable=false,BorderSizePixel=0})
end
function Library.new(parent,request,onLoad,onPlay)
 local self=setmetatable({request=request,onLoad=onLoad,onPlay=onPlay,revisions={},saved={},epoch=0},Library)
 self.frame=make("Frame",parent,{Name="MyWorlds",Position=UDim2.fromScale(.1,.12),Size=UDim2.fromScale(.8,.76),BackgroundColor3=Color3.fromRGB(33,39,25),Visible=false,Active=true,ZIndex=20})
 local title=make("TextLabel",self.frame,{Text="MY WORLDS  /  private saves",Position=UDim2.fromOffset(20,12),Size=UDim2.new(1,-40,0,32),BackgroundTransparency=1,TextColor3=Color3.fromRGB(244,178,78),TextSize=20,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left})
 local function field(name,y)
  return make("TextBox",self.frame,{Name=name,PlaceholderText=name,Text="",ClearTextOnFocus=false,Position=UDim2.fromOffset(20,y),Size=UDim2.new(1,-40,0,32),TextColor3=Color3.fromRGB(241,222,174),BackgroundColor3=Color3.fromRGB(61,71,45),Font=Enum.Font.Gotham,TextSize=14})
 end
 self.name=field("World name",56);self.id=field("World ID (change for a new save)",96)
 self.save=button(self.frame,"Save",20,140,90)
 self.play=button(self.frame,"Save & Play",120,140,150);self.play.BackgroundColor3=Color3.fromRGB(121,89,37)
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
 picker.Size=UDim2.fromScale(1,1);picker.Visible=false
 self.picker=picker
 local header=Skin.header(picker,"OPEN WORLD  /  MY WORLDS")
 header.Position=UDim2.fromOffset(10,8);header.Size=UDim2.new(1,-20,0,28)
 self.search=make("TextBox",picker,{Name="SearchWorlds",Text="",PlaceholderText="Search by name or world ID",ClearTextOnFocus=false,
  Position=UDim2.fromOffset(12,45),Size=UDim2.new(1,-116,0,30),Font=Skin.font})
 self.pickerStatus=make("TextLabel",picker,{Name="PickerStatus",Text="",Position=UDim2.new(0,12,1,-85),
  Size=UDim2.new(1,-24,0,38),BackgroundTransparency=1,TextColor3=Skin.ink,TextWrapped=true,TextSize=12,
  TextXAlignment=Enum.TextXAlignment.Left,Font=Skin.font})
 local style={on=function(_,signal,callback) signal:Connect(callback) end}
 self.pickerStyle=style
 Skin.field(style,self.search)
 local refresh=button(picker,"Refresh",0,45,88);refresh.Position=UDim2.new(1,-96,0,44)
 local columns=make("Frame",picker,{BackgroundTransparency=1,Position=UDim2.fromOffset(12,83),Size=UDim2.new(1,-24,0,26)})
 local function column(caption,x,width,key)
  local control=button(columns,caption,0,0,0)
  control.Position=UDim2.new(x,1,0,0);control.Size=UDim2.new(width,-2,1,0)
  Skin.button(style,control)
  control.Activated:Connect(function()
   self.ascending=if self.sortKey==key then not self.ascending else true
   self.sortKey=key
   self:renderPicker()
  end)
 end
 column("World name",0,.48,"name");column("World ID",.48,.34,"id");column("Revision",.82,.18,"revision")
 self.pickerList=make("ScrollingFrame",picker,{Name="WorldResults",Position=UDim2.fromOffset(12,112),Size=UDim2.new(1,-24,1,-202),
  BackgroundColor3=Skin.recess,BorderSizePixel=0,CanvasSize=UDim2.fromOffset(0,0),AutomaticCanvasSize=Enum.AutomaticSize.Y,
  ScrollingDirection=Enum.ScrollingDirection.Y,ScrollBarThickness=4})
 make("UIListLayout",self.pickerList,{SortOrder=Enum.SortOrder.LayoutOrder})
 local cancel=button(picker,"Cancel",0,0,72);cancel.Position=UDim2.new(1,-84,1,-40)
 self.pickerOpen=button(picker,"Open",0,0,72);self.pickerOpen.Position=UDim2.new(1,-164,1,-40)
 self.pickerDelete=button(picker,"Delete",12,0,112);self.pickerDelete.Position=UDim2.new(0,12,1,-40)
 for _,control in {refresh,cancel,self.pickerOpen,self.pickerDelete} do Skin.button(style,control) end
 self.pickerOpen.Activated:Connect(function() self:openSelected() end)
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
   self.selectedWorld=nil
   self:fetch(epoch)
  end)
 end)
end
function Library:selectWorld(world)
 if self.selectedWorld~=world then self:cancelDelete() end
 self.selectedWorld=world
 for item,row in pairs(self.pickerRows or {}) do
  row.BackgroundColor3=if item==world then Skin.active else Skin.recess
 end
 self.pickerOpen.Interactable=world~=nil
 self.pickerDelete.Interactable=world~=nil
 Skin.refresh(self.pickerOpen);Skin.refresh(self.pickerDelete)
end
function Library:renderPicker()
 for _,row in self.pickerList:GetChildren() do if row:IsA("GuiObject") then row:Destroy() end end
 self.pickerRows={}
 self.lastClick=nil
 local query=self.search.Text:lower()
 local worlds={}
 for _,world in ipairs(self.worlds or {}) do
  if world.name:lower():find(query,1,true) or world.id:lower():find(query,1,true) then table.insert(worlds,world) end
 end
 local key=self.sortKey or "name"
 table.sort(worlds,function(a,b)
  local x,y=a[key],b[key]
  if type(x)=="string" then x,y=x:lower(),y:lower() end
  if x==y then return a.id<b.id end
  if self.ascending==false then return x>y end
  return x<y
 end)
 local selected
 local id=self.selectedWorld and self.selectedWorld.id
 for index,world in ipairs(worlds) do
  local row=button(self.pickerList,"",0,0,0)
  row.Name="SavedWorldRow";row.Size=UDim2.new(1,-5,0,30);row.LayoutOrder=index
  self.pickerRows[world]=row
  if world.id==id then selected=world end
  for _,field in {{world.name,0,.48},{world.id,.48,.34},{tostring(world.revision),.82,.18}} do
   make("TextLabel",row,{Text=field[1],Position=UDim2.new(field[2],5,0,0),Size=UDim2.new(field[3],-10,1,0),
    BackgroundTransparency=1,TextColor3=Skin.ink,Font=Skin.font,TextSize=13,
    TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd})
  end
  row.Activated:Connect(function()
   if self.busy then return end
   local now=os.clock()
   local double=self.selectedWorld==world and self.lastClick and now-self.lastClick<=.35
   self:selectWorld(world)
   self.lastClick=now
   if double then self:openSelected() end
  end)
 end
 self:selectWorld(selected)
 if not self.busy then
  local prompt=if #worlds==0 then (if query=="" then "No saved worlds." else "No worlds match your search.")
   else string.format("%d saved worlds shown. Opening replaces the current draft.",#worlds)
  self.pickerStatus.Text=(self.pickerStorage or "")..prompt
 end
end
function Library:loadWorld(world,epoch)
 local saved=self:call("Load",world.id)
 if not self:current(epoch) then return end
 self.document=self.onLoad(saved.document)
 self.revisions[world.id]=saved.revision
 self.saved[world.id]=State.copy(self.document)
 self.copyMode=false
 self.name.Text=saved.document.name;self.id.Text=saved.document.id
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
 self.epoch+=1;self.busy=false;self.document=document
 self.name.Text=document.name;self.id.Text=if mode=="copy" then "" else document.id;self.frame.Visible=true
 self.copyMode=mode=="copy"
 self.picker.Visible=mode=="open"
 for _,control in ipairs(self.legacy) do if control:IsA("GuiObject") then control.Visible=mode~="open" end end
 if self.picker.Visible then
  self.busy=true
  self.selectedWorld=nil;self.worlds=nil;self.pickerStorage=nil;self.search.Text=""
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
   local saved=self:call("Playground")
   if not self:current(epoch) then return end
   self.document=self.onLoad(saved.document)
   self.revisions[saved.document.id]=saved.revision
   self.saved[saved.document.id]=State.copy(self.document)
   self.name.Text=saved.document.name;self.id.Text=saved.document.id
   self:hide()
  end)
 elseif mode=="save" then self:saveWorld(false)
 elseif mode=="test" then self:saveWorld(true)
 elseif self.copyMode then self.status.Text="Enter a new World ID and select Save."
 else self:run(function(epoch) self:fetch(epoch) end) end
end
function Library:saveWorld(play)
 self:run(function(epoch)
  -- Serialize a copy before yielding; edits made later cannot alter this save.
  local copy=State.copy(self.document)
  if play then require(game.ReplicatedStorage.Shared.WorldSettings).ready(copy) end
  copy.id=self.id.Text;copy.name=self.name.Text
  if self.copyMode then assert(copy.id~="" and copy.id~=self.document.id,"Enter a different World ID to save a copy.") end
  local revision=if self.copyMode then 0 else self.revisions[copy.id] or 0
  local unchanged=revision>0 and State.equal(copy,self.saved[copy.id])
  if unchanged then
   self.status.Text="No changes • revision "..revision
  else
   local saved=self:call("Save",{document=copy,revision=revision})
   if not self:current(epoch) then return end
   revision=saved.revision
   self.revisions[copy.id]=revision
   self.saved[copy.id]=copy
   self.status.Text=(if saved.temporary then "STUDIO SESSION ONLY • " elseif saved.storage=="Http" then "Saved to world service • " else "Saved to your account • ").."revision "..revision
  end
  if self.onStatus then self.onStatus(self.status.Text) end
  self.copyMode=false
  self.document.id=copy.id;self.document.name=copy.name
  if play then
   self.status.Text..=" • launching your world…"
   local result=self:call("Play",{id=copy.id,revision=revision})
   if not self:current(epoch) then return end
   if result.launch then self:hide();self.onPlay()
   elseif result.teleporting then self.status.Text="Traveling to your private battlefield… If travel fails, your draft and save remain available here." end
  end
 end)
end
function Library:hide() self:cancelDelete();if self.picker.Visible then self.search:ReleaseFocus() end;self.picker.Visible=false;self.frame.Visible=false;self.epoch+=1;self.busy=false end
function Library:destroy() self:hide();Skin.release(self.pickerStyle);self.frame:Destroy() end
return Library
