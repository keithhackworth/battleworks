local Shared=game.ReplicatedStorage.Shared
local Contexts=require(Shared.WorldEditorContexts)
local Config=require(Shared.WorldGameConfig)
local State=require(Shared.WorldEditorState)
local Http=game:GetService("HttpService")
local UIS=game:GetService("UserInputService")
local Skin=require(script.Parent.WorldEditorSkin)
local Games={}
Games.__index=Games

local labels={position="Position",rotation="Rotation",scale="Uniform scale",stretch="Dimensions",
 name="Name",tint="Asset color",transparent="Transparency",shape="Shape",["shape.color"]="Color",
 solid="Collision",destructible="Destructible",hp="Max HP",durability="Destruction settings",
 ["durability.initialHealth"]="Starting HP",["durability.sources"]="Damage sources",
 ["durability.behavior"]="Destruction behavior",regenerates="Regeneration",regenerationDelay="Regeneration delay",
 ["stretch.x"]="Local width",["stretch.y"]="Local height",["stretch.z"]="Local depth",
 contactEffects="Contact effects",motion="Motion",spin="Rotation motion",sound="Sound",
 traction="Traction",attachment="Attachment",heading="Heading",elevation="Elevation",team="Team",
 group="Group",capacity="Capacity",modeId="Game scope",objectId="Target asset",properties="Marker properties"}

local function label(path)
 if labels[path] then return labels[path] end
 local root,part=path:match("^(%w+)%.(%w+)$")
 if not part then return "Property" end
 local spaced=part:gsub("(%l)(%u)","%1 %2")
 return (labels[root] or "Marker").." · "..spaced:sub(1,1):upper()..spaced:sub(2):lower()
end

function Games.new(editor)
 local self=setmetatable({editor=editor,globalState=editor.state,games={},workspaces={},serial=0},Games)
 self:attachGlobalHistory()
 return self
end

function Games:attachGlobalHistory()
 self.globalState.historyCodec={
  encode=function(document) return {document=State.copy(document),defaults=State.copy(self.defaults)} end,
  decode=function(value) self.defaults=State.copy(value.defaults);return State.copy(value.document) end,
 }
end

function Games:editDefaults(edit)
 local before=self.globalState:snapshot()
 local defaults=State.copy(self.defaults) or {}
 edit(defaults)
 self.defaults=defaults
 self.globalState:record(before)
 self.editor:refresh()
end

function Games:reset(document)
 self.globalState=self.editor.state
 self:attachGlobalHistory()
 self:watch(self.globalState)
 self.games=document and State.copy(document.games) or {}
 self.defaults=document and State.copy(document.defaults)
 self.active=nil
 self.workspaces={}
 self:display()
end

function Games:watch(state)
 state.onChange=function() self.editor.library:autosave() end
end

function Games:requestSwitch(id)
 if id==self.active then return end
 local focused=UIS:GetFocusedTextBox()
 if focused then focused:ReleaseFocus() end
 self.editor:cancel()
 self.editor.library:flush(function(ok) if ok then self:switch(id) end end)
end

function Games:global()
 return self.globalState.document
end

function Games:nextId(prefix)
 self.serial+=1
 return prefix..Http:GenerateGUID(false):gsub("-",""):sub(1,20).."_"..self.serial
end

function Games:update(game)
 local workspace=self.workspaces[game.id]
 if workspace then workspace.game=game end
 for index,existing in self.games do if existing.id==game.id then self.games[index]=game;return end end
 table.insert(self.games,game)
end

function Games:collect()
 local workspace=self.workspaces[self.active]
 if workspace then self:update(Contexts.capture(self:global(),workspace.game,workspace.state.document)) end
end

function Games:envelope()
 self:collect()
 return {authoringVersion=1,global=State.copy(self:global()),defaults=State.copy(self.defaults),games=State.copy(self.games)}
end

function Games:commitIdentity(global)
 local current=self:global()
 current.id,current.name=global.id,global.name
 current.gameplay.sourceIdentity=global.gameplay.sourceIdentity
 local draft=self.editor.state.document
 draft.id,draft.name=global.id,global.name
 draft.gameplay.sourceIdentity=global.gameplay.sourceIdentity
end

function Games:current()
 local workspace=self.workspaces[self.active]
 return workspace and workspace.game
end

function Games:switch(id)
 if id==self.active then return end
 local editor=self.editor
 local focus=UIS:GetFocusedTextBox()
 if focus then focus:ReleaseFocus() end
 editor:cancel()
 self:collect()
 local previous=editor.state
 local previousGame=self.active
 if id then
  local game=assert(Contexts.find({games=self.games},id),"Game configuration is unavailable")
  local workspace=self.workspaces[id]
  if not workspace then
   workspace={state=State.new(Contexts.resolve(self:global(),game)),game=game}
   workspace.state.saved={}
   self:watch(workspace.state)
   self.workspaces[id]=workspace
   workspace.state.historyCodec={
    encode=function(doc) return Contexts.capture(self:global(),workspace.game,doc) end,
    decode=function(snapshot) self:update(State.copy(snapshot));return Contexts.resolve(self:global(),workspace.game) end,
   }
   workspace.state.allocateId=function()return self:nextId("asset_")end
  end
  local globalVersion=self.globalState.historyVersion or 0
  if workspace.globalVersion and workspace.globalVersion~=globalVersion then
   workspace.state.pins={}
   for _,history in {workspace.state.past,workspace.state.future} do
    for _,step in history do step.pins={} end
   end
  end
  workspace.globalVersion=globalVersion
  workspace.state.document=Contexts.resolve(self:global(),workspace.game)
  editor.state=workspace.state
 else editor.state=self.globalState end
 self.active=id
 if previousGame then previous.document=nil end
 editor.state.grid,editor.state.snap=previous.grid,previous.snap
 for entity in editor.state.selection do if not editor.state:find(entity) then editor.state.selection[entity]=nil end end
 if not next(editor.state.selection) then
  for entity in previous.selection do if editor.state:find(entity) then editor.state.selection[entity]=true end end
 end
 if id and editor.mode=="Terrain" then editor:setMode("Select") end
 self:display()
 editor:refresh()
end

function Games:display()
 local view=self.editor.view
 local game=self:current()
 view.activeGame=self.active~=nil
 view:setZoneGame(game and Config.makeMode(game,self.defaults))
 view.authoringContext.Text=if game then game.name else "Global"
 view.authoringContext.Visible=true
end

function Games:edit(game,objects)
 local editor=self.editor
 local state=self.workspaces[game.id].state
 local before=state:snapshot()
 local document=Contexts.resolve(self:global(),game)
 if objects then
  objects(document)
  game=Contexts.capture(self:global(),game,document)
  document=Contexts.resolve(self:global(),game)
 end
 self:update(game)
 state.document=document
 for id in state.selection do if not state:find(id) then state.selection[id]=nil end end
 state:record(before)
 self:display()
 editor:refresh()
end

function Games:selection(entry)
 local view=self.editor.view
 local workspace=self.workspaces[self.active]
 view.restoreInheritance.Visible=false
 view.objectActions.Text="Object actions"
 if not workspace or not entry then return end
 local inherited=self.globalState:find(entry.id)
 local overridden=inherited and not State.equal(entry,inherited)
 if inherited and not overridden then
  for _,row in workspace.game.overrides or {} do if row.id==entry.id then overridden=true;break end end
 end
 if overridden then
  view.objectActions.Text="Overridden · Actions"
  view.restoreInheritance.Visible=true
 else
  view.objectActions.Text=if inherited then "Inherited · Actions" else "Game only · Actions"
 end
end

function Games:restoreMenu(entry)
 self:collect()
 local game=self:current()
 if not game or not entry then return end
 local target
 for _,row in game.overrides do if row.id==entry.id then target=row;break end end
 if not target then return end
 local dialog=self.editor.view.arenaDialog
 if not dialog:hide() then return end
 dialog:clear();dialog.status.Text="";dialog.frame.Visible=true
 dialog.title.Text="RESTORE GLOBAL VALUES"
 local function restore(path)
  local edit=State.copy(game)
  Contexts.restoreProperty(edit,entry.id,path)
  self:edit(edit)
  dialog:hide()
 end
 for _,item in target.properties do dialog:action(label(item.path),function() restore(item.path) end) end
 if #target.properties>1 then dialog:action("Restore all properties",function() restore() end) end
end

function Games:menu()
 self:collect()
 local view=self.editor.view
 if not view.arenaDialog:hide() then return end
 local choices={}
 local function add(text,action) table.insert(choices,{text=text,action=action}) end
 add(if self.active then "Global" else "Global ✓",function() self:requestSwitch(nil) end)
 if self.editor.library.authoringUnavailable[self:global().id] then
  add("Reopen this world to retry loading game configurations.")
 else
  table.insert(choices,{divider=true,text=""})
  add("+ New Game",function() self:details(nil) end)
  if #self.games>0 then table.insert(choices,{divider=true,text=""}) end
  local games=table.clone(self.games)
  table.sort(games,function(a,b)return a.name:lower()<b.name:lower() end)
  for _,game in games do
   add(game.name..(if game.id==self.active then " ✓" else ""),function() self:requestSwitch(game.id) end)
  end
 end
 view:showAuthoringChoices(choices)
end

function Games:gameMenu()
 self:collect()
 local view=self.editor.view
 if not view.arenaDialog:hide() then return end
 local game=self:current()
 local choices={}
 if game then
  table.insert(choices,{text="Game Rules",action=function() self.editor.gameEditor:open() end})
  table.insert(choices,{text="Manage This Game",action=function() self:details(self:current()) end})
  if #(game.exclusions or {})>0 then table.insert(choices,{text="Excluded objects",action=function() self:excludedMenu() end}) end
 elseif view.gamesMenu.Visible and view.arenaDialog.request then
  table.insert(choices,{text="Import legacy Arena setup",action=function() self:legacyMigration() end})
 else
  table.insert(choices,{text="Select a named game to edit its rules."})
 end
 view:showAuthoringChoices(choices,"Game")
end

function Games:legacyMigration()
 local editor=self.editor
 local dialog=editor.view.arenaDialog
 local library=editor.library
 local world=self:global()
 if not library:isAutosaved(world.id) then editor.view:message("Save the world before importing legacy Arena setup.");return end
 dialog:clear();dialog.frame.Visible=true;dialog.title.Text="IMPORT LEGACY ARENA SETUP"
 local epoch=dialog.epoch
 library:flush(function(ok,revision)
  if dialog.epoch~=epoch or not dialog.frame.Visible or self:global()~=world then return end
  if not ok then dialog.status.Text=tostring(revision);return end
  local saved=library.saved[world.id]
  dialog:send("ArenaLegacyGameMigration",{worldId=world.id,worldRevision=revision,sourceIdentity=saved.gameplay.sourceIdentity},function(reply)
   local migration=reply.migration
   for _,issue in migration.needsReview do dialog:label(issue) end
   local copies={}
   for _,game in migration.games do
    local collision=false
    for _,existing in self.games do
     if existing.id==game.id or existing.name:lower()==game.name:lower() then collision=true;break end
    end
    if collision then dialog:label(game.name.." · already present or name in use")
    else table.insert(copies,game);dialog:label(game.name) end
   end
   if not migration.world then dialog:label("No legacy setup was saved for this world.");return end
   local defaults=self.defaults and self.defaults.world or {}
   for key,value in migration.world do
    if defaults[key]~=nil and defaults[key]~=value then dialog:label("The current Global policy or thumbnail takes precedence.") break end
   end
   if migration.description and world.description~="" and world.description~=migration.description then
    dialog:label("The current Global description takes precedence.")
   end
   dialog:label("Import creates world-local drafts. Existing publications keep their pinned rules.")
   dialog:action("Import Global metadata and listed games",function()
    local before=self.globalState:snapshot()
    if world.description=="" and migration.description then world.description=migration.description end
    self.defaults=self.defaults or {}
    self.defaults.world=self.defaults.world or {}
    for key,value in migration.world do if self.defaults.world[key]==nil then self.defaults.world[key]=value end end
    for _,game in copies do self:update(game) end
    self.globalState:record(before)
    library:autosave()
    dialog:hide()
    editor:refresh()
   end)
  end)
 end)
end

function Games:details(game)
 local dialog=self.editor.view.arenaDialog
 dialog:clear();dialog.frame.Visible=true;dialog.status.Text="";dialog.title.Text=if game then "MANAGE GAME" else "NEW GAME"
 dialog.editingGameDetails=true
 dialog.close.Text="Cancel"
 local style={on=function(_,signal,callback) return signal:Connect(callback) end}
 local function field(label,placeholder,value)
  local caption=dialog:label(label)
  caption.Font=Enum.Font.GothamBold
  local input=dialog:input(placeholder,value,function() end,false)
  input.TextEditable=true
  input.TextXAlignment=Enum.TextXAlignment.Left
  local padding=Instance.new("UIPadding")
  padding.PaddingLeft=UDim.new(0,8)
  padding.PaddingRight=UDim.new(0,8)
  padding.Parent=input
  Skin.field(style,input)
  return input
 end
 local name=field("Game name (required)","Game name",game and game.name)
 local category=field("Listing label (optional)","Example: Racing",game and game.category)
 local help=dialog:label("Shown next to the game name in the World Editor and Arena listings. Leave blank to omit it.")
 help.TextColor3=Skin.muted
 local primary=dialog:action(if game then "Apply" else "Create game",function()
  local title=name.Text:match("^%s*(.-)%s*$")
  local group=category.Text:match("^%s*(.-)%s*$")
  if title=="" or #title>100 or title:lower()=="global" or title:find("%c") then
   dialog.status.Text="Enter a game name up to 100 characters other than Global."
   name:CaptureFocus()
   return
  end
  if #group>64 or group:find("%c") then
   dialog.status.Text="Enter a listing label up to 64 characters, or leave it blank."
   category:CaptureFocus()
   return
  end
  for _,other in self.games do
   if (not game or other.id~=game.id) and other.name:lower()==title:lower() then dialog.status.Text="A game already has that name.";return end
  end
  if game then
   local edited=State.copy(game)
   edited.name,edited.category=title,if group~="" then group else nil
   self:edit(edited)
  else
   if #self.games>=64 then dialog.status.Text="This world already has 64 games.";return end
   local id=self:nextId("game_")
   self:update({id=id,name=title,category=if group~="" then group else nil})
   self.editor.gameEditor.newTypeGame=id
   self:requestSwitch(id)
   self.editor.library:autosave()
  end
  dialog:hide()
 end)
 Skin.button(style,primary,{gold=true,size=14})
 primary.Destroying:Connect(function() Skin.release(style) end)
 primary.Size=UDim2.new(1,-8,0,38)
 if game then
  dialog:action("Duplicate game",function()
   if #self.games>=64 then dialog.status.Text="This world already has 64 games.";return end
   local used={}
   for _,other in self.games do used[other.name:lower()]=true end
   local suffix=" copy"
   local number=2
   while used[(game.name:sub(1,100-#suffix)..suffix):lower()] do suffix=" copy "..number;number+=1 end
   local id=self:nextId("game_")
   self:update(Contexts.duplicate(game,id,game.name:sub(1,100-#suffix)..suffix,function()return self:nextId("asset_")end))
   dialog:hide();self:requestSwitch(id);self.editor.library:autosave()
  end)
  dialog:action("Delete game…",function()
   dialog:hide()
   self.editor.view:confirmExit(function()
    self.editor.library:flush(function(ok)
     if not ok then return end
     self:switch(nil)
     local _,index=Contexts.find({games=self.games},game.id)
     if index then table.remove(self.games,index) end
     self.workspaces[game.id]=nil
     self.editor.library:autosave()
     self.editor:refresh()
    end)
   end,"Delete “"..game.name.."” and its game-only edits? This cannot be undone.","Delete Game")
  end)
 end
end

function Games:excludedMenu()
 local dialog=self.editor.view.arenaDialog
 dialog:clear();dialog.frame.Visible=true;dialog.status.Text="";dialog.title.Text="EXCLUDED OBJECTS"
 local game=self:current()
 for _,id in game.exclusions or {} do
  local entry=self.globalState:find(id)
  if not entry then
   for _,objective in self:global().gameplay.objectives or {} do if objective.id==id then entry=objective;break end end
  end
  if entry then
   local item=self.editor.catalog.byPath[entry.asset]
   local name=entry.name or (item and item.name) or entry.kind or (entry.slot and ("Start "..entry.slot)) or "Asset objective"
   dialog:action("Restore "..name,function()
    local edited=State.copy(game)
    table.remove(edited.exclusions,table.find(edited.exclusions,id))
    self:edit(edited);self:excludedMenu()
   end)
  else
   dialog:action("Clear deleted Global object",function()
    local edited=State.copy(game)
    table.remove(edited.exclusions,table.find(edited.exclusions,id))
    Contexts.restoreProperty(edited,id)
    self:edit(edited);self:excludedMenu()
   end)
  end
 end
 if #(game.exclusions or {})==0 then dialog:label("No excluded objects.") end
 dialog:action("Back",function() self:menu() end)
end

return Games
