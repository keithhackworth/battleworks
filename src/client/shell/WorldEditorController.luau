local Durability=require(game.ReplicatedStorage.Shared.AssetDurability)
local ContactEffects=require(game.ReplicatedStorage.Shared.AssetContactEffects)
local Shapes=require(game.ReplicatedStorage.Shared.WorldShapes)
local Markers=require(game.ReplicatedStorage.Shared.GameplayMarkers)
local Shared=game.ReplicatedStorage.Shared
local State=require(Shared.WorldEditorState)
local Document=require(Shared.WorldEditorDocument)
local Authoring=require(Shared.WorldAuthoring)
local Math=require(Shared.WorldEditorMath)
local Geometry=require(Shared.WorldObjectGeometry)
local Snap=require(Shared.WorldEditorSnap)
local Visual=require(Shared.AssetGeometry)
local Placement=require(Shared.ModelPlacement)
local AssetPlacement=require(Shared.WorldEditorPlacement)
local Motion=require(Shared.WorldMotion)
local Audio=require(Shared.WorldSound)
local Catalog=require(Shared.CatalogData)
local Attachment=require(Shared.AssetAttachment)
local Tunnel=require(Shared.WorldTunnel)
local Heightfield=require(Shared.WorldHeightfield)
local Materials=require(Shared.TerrainMaterials)
local View=require(script.Parent.WorldEditorView)
local Scene=require(script.Parent.WorldEditorScene)
local UIS=game:GetService("UserInputService")
local Run=game:GetService("RunService")
local Http=game:GetService("HttpService")
local Actions=game:GetService("ContextActionService")
local Controller={};Controller.__index=Controller
local function arenaTrace(...)
 if Run:IsStudio() then print("[BattleWorks Arena/client]",...) end
end
local zoneSizeFields={sizeX=1,sizeY=2,sizeZ=3}
local zoneScaleFields={scaleX=1,scaleY=2,scaleZ=3}
local function zoneSizeLimits(entry,axis)
 local field=Markers.types[entry.kind].fields[Markers.zoneDimensions[axis]]
 return field.min,field.max
end
local function scaleZone(entry,size,factor)
 local lowest,highest=0,math.huge
 for axis=1,3 do
  local minimum,maximum=zoneSizeLimits(entry,axis)
  lowest=math.max(lowest,minimum/size[axis]);highest=math.min(highest,maximum/size[axis])
 end
 factor=math.clamp(factor,lowest,highest)
 for axis,key in Markers.zoneDimensions do entry.properties[key]=size[axis]*factor end
end

local tools={
 Select={},
 Move={fit="Move"},
 Rotate={},
 Resize={fit="Stretch"},
 Scale={fit="Scale"},
 Assets={},
 Terrain={},
 Audio={},
 Motion={},
 Physics={},
 StartZones={},
}
local function freshDraft()
 local draft=Document.editorFresh()
 draft.id="world_"..Http:GenerateGUID(false):gsub("-","")
 return draft
end
function Controller.new(context)
 if not context.editorAssets and context.getEditorAssets then context.editorAssets=context.getEditorAssets() end
 local view=View.new(context)
 local self=setmetatable({context=context,view=view,frame=view.frame,buttons=view.buttons,state=State.new(freshDraft()),catalog=Document.catalog({}),mode="Select",runtime={},yaw=.55,pitch=1,distance=210,focus=Vector3.zero},Controller)
 self.state.snap=false;self.assetScales={};self.cameraSensitivity=1;self.recentAssets={}
 self.placementSettings={mode="Single",alignment="Upright",spacing=0,tolerance=Snap.Radius}
 self.placementProperties={}
 self.toolWorkspaces={}
 self.catalogWorkspace={expanded={},browse={},search={},recent={}}
 self.brush={traction={},speed={},operation="Raise",sculpt="Raise",radius=26,strength=24,falloff=.65,elevation=0,depth=4}
 self.gameContexts=require(script.Parent.WorldEditorGameContexts).new(self)
 self.library=require(script.Parent.WorldLibrary).new(view.frame,context.worldRequest,function(document,authoring)
  self:replaceDocument(document,authoring)
  return self.state.document
 end,function() if self.active then
  local draft=self.gameContexts:global()
  if context.playWorld then context.playWorld(draft,self.library.revisions[draft.id],true) else context.join() end
 end end)
 self.library.gameContexts=self.gameContexts
 self.library.catalogState=function() return self.scene~=nil,self.catalogError end
 self.gameContexts:watch(self.state)
 view.library=self.library
 view.arenaDialog=require(script.Parent.ArenaEditorDialog).new(view.frame,context.worldRequest)
 self.gameEditor=require(script.Parent.WorldGameEditor).new(self.gameContexts)
 view.arenaDialog.onTestJoin=context.playArenaTest
 view.arenaDialog.canCycleTestTank=function()
  return context.gameplay and context.gameplay.canCycleTestTank and context.gameplay:canCycleTestTank()
 end
 arenaTrace("current WorldEditorController constructed","Games visible",view.gamesMenu.Visible,"world transport",context.worldRequest~=nil)
 self.library.onStatus=function(message) view:message(message) end
 self.library.onSavedWorldChanged=function() self:updateDeleteWorldAction() end
 self.library.onResumeDeletion=function(id) self:deleteSavedWorld(id) end
 self.library.onSaveStatus=function(message,failed)
  self:updateDeleteWorldAction()
  view.saveStatus.Text=if failed then "Save failed" else message
  if view.arenaDialog.ruleSaveStatus then view.arenaDialog.ruleSaveStatus.Text=view.saveStatus.Text end
  view.saveStatus.TextColor3=if failed then Color3.fromRGB(255,135,125)
   elseif message:find("Saved",1,true)==1 then Color3.fromRGB(173,221,151) else Color3.fromRGB(214,215,188)
  if failed then view:message(message,true) end
 end
 view.flushWorld=function(proceed,onFailure)
  local focused=UIS:GetFocusedTextBox()
  if focused then focused:ReleaseFocus() end
  self:cancel()
  self.library:flush(function(ok)
   if not self.active then return end
   if ok then proceed() elseif onFailure then onFailure() end
  end)
 end
 local function action(event,fn) view:on(event,function(...) if self.active then fn(...) end end) end
 action(view.authoringContext.Activated,function() self:cancel();self.gameContexts:menu() end)
 action(view.gameMenu.Activated,function() self:cancel();self.gameContexts:gameMenu() end)
 action(view.restoreInheritance.Activated,function() self.gameContexts:restoreMenu(self:selected()) end)
 action(view.gameReadiness.Activated,function() self.gameEditor:open("Readiness") end)
 action(view.gameObjectRules.Activated,function()
  local selected=self:selected()
  if selected then self.gameEditor:open("Selection",selected.id) end
 end)
 for kind,control in view.shapeButtons do
  action(control.Activated,function()
   if kind=="Finish" then self:finishShape();return end
   self:cancel()
   self.drawingShape={kind=if kind=="PaintRectangle" then "Rectangle" else kind,paint=kind=="PaintRectangle",points={}}
   self.view:showShapeColor(Color3.fromRGB(table.unpack(self.drawColor)))
   self.view:message(if kind=="Polygon" then "Click outline corners, then click Finish." else "Drag from one corner to the opposite corner, or click two opposite corners.")
  end)
 end
 self.drawColor={118,126,82}
 action(view.shapeColor.Activated,function()
  local entry=self:selected()
  local color=if not self.drawingShape and entry and entry.shape then entry.shape.color else self.drawColor
  view:openShapeColor(Color3.fromRGB(table.unpack(color)))
 end)
 view.applyShapeColor=function(hex)
  if not self.active then return end
  self.drawColor={tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16)}
  view:showShapeColor(Color3.fromRGB(table.unpack(self.drawColor)))
  local entry=self:selected()
  if not self.drawingShape and entry and entry.shape then
   self:perform(function() entry.shape.color=table.clone(self.drawColor) end,"Shape color updated.")
  end
 end
 action(view.worldProfile.Activated,function() self.gameEditor:openGlobal() end)
 action(view.gameRules.Activated,function() self:cancel();self.gameEditor:open() end)
 action(view.arenaGames.Activated,function() self:cancel();view.arenaDialog:openGames() end)
 function view.requestHome() self:confirmLeave(context.home) end

 action(view.focusSelected.Activated,function() self:focusSelected() end)
 action(view.terrainVisibility.Activated,function()
  self.terrainHidden=not self.terrainHidden
  self:refresh()
 end)
 action(view.scaleVisibility.Activated,function()
  view.tankScaleCard.Visible=not view.tankScaleCard.Visible
  view.scaleVisibility.Text=if view.tankScaleCard.Visible then "Hide Tank Scale" else "Show Tank Scale"
 end)
 for material, choice in view.groundMaterialChoices do
  action(choice.Activated,function()
   if self.state.document.settings.ground.material==material then return end
   self:perform(function()
    self.state.document.settings.ground.material=material
   end,"Default terrain updated.")
  end)
 end
 action(view.groundColor.FocusLost,function()
  local red,green,blue=view.groundColor.Text:match("^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$")
  self:perform(function()
   assert(red and green and blue,"Enter three RGB values separated by commas.")
   self.state.document.settings.ground.color={tonumber(red),tonumber(green),tonumber(blue)}
  end,"Ground color updated.")
 end)
 for mode,control in view.fitButtons do
  action(control.Activated,function() self:setEdgeSnap(mode~="Move" or not self.edgeSnap) end)
 end
 for mode,button in view.tools do action(button.Activated,function()
  self:setMode(mode)
 end) end
 local tankWidth,tankLength=Scene.buildTankScale(view.tankScaleViewport)
 view.tankScaleSize.Text=string.format("%g × %g studs",tankWidth,tankLength)
 self.traversability=true
 view:setControlSelected(view.traversability,true)
 view.traversalLegend.Visible=true
 action(view.traversability.Activated,function()
  self.traversability=not self.traversability
  view:setControlSelected(view.traversability,self.traversability)
  view.traversalLegend.Visible=self.traversability
  self:refresh()
 end)
 for operation,control in view.terrainTools do
  action(control.Activated,function()
   self:finishTerrain(false)
   self.brush.sculpt=operation
   self.brush.operation=if operation=="No Change" then self.brush.material or "None" else operation
   self:setMode("Terrain")
  end)
 end
 for operation,control in view.surfaceTools do
  action(control.Activated,function()
   self:finishTerrain(false);self.brush.operation=operation
   if operation=="Carve Ravine" then self.brush.sculpt=operation
   elseif table.find(Heightfield.Paint,operation) then self.brush.material=operation end
   self:setMode("Terrain")
   if operation=="None" or operation=="Clear" then return end
   if operation=="Tunnel" then self:refreshTunnel();view:message("Click or tap two portals to build a straight tunnel.")
   elseif operation=="Water" then view:message("Click a channel or basin to route water downhill. Set fill depth in the inspector.")
   elseif operation=="Carve Ravine" then view:message("Drag to cut a channel. Radius sets width and depth sets the bed below your stroke's start.")
   else view:message("Drag to paint "..operation..". Radius sets the width.") end
  end)
 end
 self.worldPaintColor=0xFFFFFF
 self.brush.paintRadius=1
 action(view.worldPaint.Activated,function()
  self:finishTerrain(false)
  self.brush.operation="WorldPaint"
  self:setMode("Terrain")
 end)
 action(view.worldPaintColor.Activated,function()
  self:finishTerrain(false)
  local color=self.worldPaintColor
  view:openShapeColor(Color3.fromRGB(math.floor(color/65536),math.floor(color/256)%256,color%256),function(hex)
   self.worldPaintColor=tonumber(hex,16) or self.worldPaintColor
   self.brush.operation="WorldPaint"
   self:setMode("Terrain")
  end,"World Paint Color")
 end)
 action(view.eraseWorldPaint.Activated,function()
  self:finishTerrain(false)
  self.brush.operation="EraseWorldPaint"
  self:setMode("Terrain")
 end)
 action(view.tunnelNew.Activated,function()
  self.tunnelIndex=nil;self.tunnelStart=nil;self:refreshTunnel()
  view:message("Click or tap two portal positions.")
 end)
 action(view.tunnelNext.Activated,function()
  local list=self.state.document.settings.tunnels
  if list and #list>0 then
   self.tunnelStart=nil;self.tunnelIndex=(self.tunnelIndex or 0)%#list+1;self:refreshTunnel()
   view:message("Selected tunnel "..self.tunnelIndex.." of "..#list..".")
  end
 end)
 action(view.tunnelDelete.Activated,function()
  local index=self.tunnelIndex
  if not index then return end
  self.tunnelIndex=nil
  self:perform(function()
   local settings=self.state.document.settings
   local list=State.copy(settings.tunnels);table.remove(list,index)
   settings.tunnels=if #list>0 then list else nil
  end,"Tunnel removed.")
 end)
 for key,field in view.tunnelFields do action(field.FocusLost,function()
  local settings=self.state.document.settings
  local index=self.tunnelIndex
  local value=tonumber(field.Text)
  if not value then self:refreshTunnel();return end
  if index and settings.tunnels and settings.tunnels[index] then
   self:perform(function()
    local list=State.copy(settings.tunnels)
    local tunnel=list[index]
    if key=="start" then tunnel.a[2]=value elseif key=="finish" then tunnel.b[2]=value else tunnel[key]=value end
    settings.tunnels=list
   end,"Tunnel updated.")
  elseif key=="diameter" and value>=12 and value<=48 then self.tunnelDiameter=value
  elseif key=="traction" and value>=0 and value<=100 then self.tunnelTraction=value end
  self:refreshTunnel()
 end) end
 action(view.brushTraction.FocusLost,function()
  local kind=self.brush.operation
  if not Materials.TunableTraction[kind] then return end
  local raw=view.brushTraction.Text
  local percent=tonumber(raw)
  if not raw:match("^%s*$") and (not percent or percent~=percent or percent<0 or percent>100) then
   self:refreshTraction();view:message("Enter a brush traction from 0 to 100%, or clear it to paint using the material fallback.",true);return
  end
  self.brush.traction[kind]=percent
  self:refreshTraction()
  view:message(if percent~=nil then string.format("Next %s stroke: %.4g%% traction.",kind,percent) else "Next stroke uses material fallback traction.")
 end)
 action(view.paintEntireWorld.Activated,function()
  if self.mode~="Terrain" or not table.find(Heightfield.Paint,self.brush.operation) then return end
  self.brush.paintEntireWorld=not self.brush.paintEntireWorld
  self:refreshTraction()
  view:message(if self.brush.paintEntireWorld then "Click the terrain to paint the entire world "..self.brush.operation..". Escape cancels."
   else "Drag to paint "..self.brush.operation..".")
 end)
 action(view.useWorldTraction.Activated,function()
  self.brush.traction[self.brush.operation]=nil
  self:refreshTraction()
 end)
 for kind, control in view.worldTraction do action(control.FocusLost,function()
  local raw=control.Text
  local default=Materials.defaultTraction(kind)
  local percent=if raw:match("^%s*$") then default else tonumber(raw)
  if not percent or percent~=percent or percent<0 or percent>100 then
   self:refreshTraction();view:message("Enter traction from 0 to 100% of pavement, or clear it to restore the default.",true);return
  end
  self:perform(function()
   local settings=self.state.document.settings
   if not settings.terrain and percent==default then return end
   local field=if settings.terrain then table.clone(settings.terrain) else Heightfield.new(settings.width,settings.depth)
   local values=table.clone(field.traction or {})
   values[kind]=if percent==default then nil else percent
   field.traction=if next(values) then values else nil
   settings.terrain=field
  end,string.format("%s traction set to %.4g%% of pavement.",kind,percent))
 end) end
 local function editSpeed(control,apply)
  local raw=control.Text
  local value=tonumber(raw)
  if not raw:match("^%s*$") and (not value or not (value>=0 and value<=Heightfield.MaxSpeedPercent)) then
   self:refreshTraction()
   view:message("Enter a max speed from 0 to 200%, or clear the field to inherit.",true)
   return
  end
  apply(value)
 end
 for material,control in view.worldSpeed do
  action(control.FocusLost,function()
   editSpeed(control,function(value)
    self:perform(function()
     local settings=self.state.document.settings
     if not settings.terrain and value==nil then return end
     local terrain=if settings.terrain then table.clone(settings.terrain) else Heightfield.new(settings.width,settings.depth)
     local defaults=table.clone(terrain.speed or {})
     defaults[material]=value
     terrain.speed=if next(defaults) then defaults else nil
     settings.terrain=terrain
    end,material.." max speed updated.")
   end)
  end)
 end
 action(view.brushSpeed.FocusLost,function()
  local material=self.brush.operation
  if not table.find(Heightfield.Paint,material) then return end
  editSpeed(view.brushSpeed,function(value)
   self.brush.speed[material]=value
   self:refreshTraction()
  end)
 end)
 view.changePaintRadius=function(radius)
  self.brush.paintRadius=radius
  view.brushFields.paintRadius.Text=tostring(radius)
 end
 local bounds={radius={1,160},paintRadius={1,Heightfield.MaxPaintRadius},strength={.5,96},falloff={0,1},elevation={Heightfield.MinHeight,Heightfield.MaxHeight},depth={.25,32}}
 for key,field in view.brushFields do
  action(field.FocusLost,function()
   local value=tonumber(field.Text);local range=bounds[key]
   if value and value>=range[1] and value<=range[2] then self.brush[key]=value
   else view:message(string.format("Enter a value from %g to %g.",range[1],range[2]),true) end
   field.Text=tostring(self.brush[key])
   if key=="paintRadius" then view.setPaintRadiusSlider((self.brush.paintRadius-1)/(Heightfield.MaxPaintRadius-1)) end
  end)
 end
 for axis,button in view.rotationAxes do action(button.Activated,function() self.rotationAxis=axis;self:setMode("Rotate") end) end
 view.toggleTransformSpace=function()
  if self.mode=="Move" then self.localMove=not self.localMove
  elseif self.mode=="Rotate" then self.worldRotate=not self.worldRotate end
  self:setMode(self.mode)
 end
 action(view.undo.Activated,function() self:history(false) end);action(view.redo.Activated,function() self:history(true) end)
 action(view.newWorld.Activated,function()
  local function create()
   if #self.gameContexts.games>0 then
    local draft=freshDraft()
    self:replaceDocument(draft)
    self.library.autosaveWorlds[draft.id]=true
    return
   end
   if self:perform(function()
    self.state.document=freshDraft()
    self.state.selection={};self.state.pins={}
   end,"New world. Undo restores the previous draft.") then
    self.library.autosaveWorlds[self.state.document.id]=true
    self:frameWorld()
   end
  end
  if #self.gameContexts.games>0 then
   view:confirmExit(function() view.flushWorld(create) end,"Start a new world? This replaces the current draft and its in-session game edits.","New World")
  else view.flushWorld(create) end
 end)
 action(view.deleteWorld.Activated,function() self:deleteSavedWorld() end)
 action(view.openWorld.Activated,function()
  self:cancel()
  local function open() self.library:open(self.gameContexts:global(),"open") end
  if self.library:isAutosaved(self.gameContexts:global().id) then
   view.flushWorld(open,function()
    view:confirmExit(open,"Save failed. Opening a world will replace these unsaved edits. Use Save As first to keep a separate copy.","Open World")
   end)
  elseif self.library:hasUnsavedGames() then
   view:confirmExit(open,"Opening another world replaces the current draft. Save its game edits first if you want to keep them.","Open World")
  else open() end
 end)
 action(view.openPlayground.Activated,function()
  view.flushWorld(function() self.library:open(self.gameContexts:global(),"playground") end)
 end)
 action(view.saveWorld.Activated,function()
  local focused=UIS:GetFocusedTextBox()
  if focused then focused:ReleaseFocus() end
  self:cancel()
  self.library:open(self.gameContexts:global(),"save")
 end)
 action(view.saveAs.Activated,function() self:cancel();self.library:open(self.gameContexts:global(),"copy") end)
 for axis,field in view.dimensions do action(field.FocusLost,function()
  local value=tonumber(field.Text)
  local current=self.state.document.settings[axis]
  if value==current then return end
  local function resize()
   if self:perform(function()
    assert(value and value%1==0 and value>=25 and value<=2000,"Use a whole number from 25 to 2000 studs.")
    local settings=self.state.document.settings
    local width,depth=settings.width,settings.depth
    settings[axis]=value
    if settings.terrain then
     settings.terrain=Heightfield.resize(settings.terrain,width,depth,settings.width,settings.depth)
    end
   end,"World resized. Undo restores the previous size and terrain.") then self:frameWorld() end
  end
  if value and value>=25 and value<current and not self.gameContexts.active and #self.gameContexts.games>0 then
   view:confirmExit(resize,"Reduce Global world bounds? Inherited games use the new bounds and may need adjustments.","Resize Global")
  else resize() end
 end) end
 action(view.cameraSensitivity.FocusLost,function()
  local value=tonumber(view.cameraSensitivity.Text)
  if value and value>=.2 and value<=3 then self.cameraSensitivity=value
  else view:message("Camera sensitivity must be between 0.2 and 3.",true) end
  view.cameraSensitivity.Text=tostring(self.cameraSensitivity)
 end)
 action(view.duplicate.Activated,function() self:duplicateSelection() end)
 action(view.soundVisibility.Activated,function()
  self:cancel()
  self.soundBlocksHidden=not self.soundBlocksHidden
  local entry=self:selected()
  if self.soundBlocksHidden and entry and entry.sound then self.state.selection={} end
  self:refresh()
 end)
 action(view.repeatPlacement.Activated,function()
  local current=table.find(AssetPlacement.modes,self.placementSettings.mode)
  self:setPlacementMode(AssetPlacement.modes[current%#AssetPlacement.modes+1])
 end)
 action(view.autoSnapRepeat.Activated,function() self:setPlacementMode("Auto-Snap Repeat") end)
 view.onPlacementChanged=function(key,value)
  local item=self.placing or self:selectedCatalogAsset()
  if not item then return end
  if key=="yawOffset" then
   self.placementYawOffset=value
  elseif key=="alignment" or key=="spacing" or key=="tolerance" then
   self.placementSettings[key]=value
  else
   self:placementPropertiesFor(item)[key]=value
  end
  self.placementCache=nil
 end
 view.previewShapeTransparency=function(value)
  local entry=self:selected()
  local record=entry and entry.shape and self.scene and self.scene.models[entry.id]
  if not record then return end
  for _,part in record.model:GetDescendants() do
   if part:IsA("BasePart") then part.Transparency=value end
  end
 end
 view.commitShapeTransparency=function(value)
  local entry=self:selected()
  if entry and entry.shape and (entry.shape.transparency or 0)~=value then
   self:perform(function() entry.shape.transparency=value end,"Shape transparency updated.")
  end
 end
 view.onPlacementCancelled=function() self:cancelPlacementStage() end
 view.onPlacementColor=function()
  local item=self.placing or self:selectedCatalogAsset()
  if not item or not Document.canTint(item) then return end
  local properties=self:placementPropertiesFor(item)
  self.view:openShapeColor(Color3.fromRGB(table.unpack(properties.tint or item.color or {255,255,255})),function(hex)
   local rgb=tonumber(hex,16)
   if not rgb then return end
   properties.tint={math.floor(rgb/65536),math.floor(rgb/256)%256,rgb%256}
   self.placementCache=nil
  end,"Placement Color")
 end
 action(view.recentAssets.Activated,function()
  self.catalogWorkspace.showRecent=not self.catalogWorkspace.showRecent;self:browse()
 end)
 action(view.copyScale.Activated,function()
  local entry=self:selected();if not entry or entry.slot or entry.kind then return end
  self.copiedScale=entry.scale;view:message("Copied uniform scale. Select another object to apply it.")
 end)
 action(view.pasteScale.Activated,function()
  local entry=self:selected();if not entry or entry.slot or entry.kind or not self.copiedScale then return end
  if self:perform(function() entry.scale=self.copiedScale end,"Applied copied scale.") then self:rememberAssetScale(entry.asset,entry.scale) end
 end)
 action(view.delete.Activated,function() self:deleteSelection() end)
 action(view.deleteCommand.Activated,function() self:deleteSelection() end)
 self.markerKind="LegacyStart"
 for _,choice in view.markerChoices do
  local kind=choice.kind
  choice.variant(if kind==self.markerKind then "Selection" else "Secondary")
  action(choice.button.Activated,function()
   self:cancel()
   self.markerKind=kind
   for _,entry in view.markerChoices do entry.variant(if entry.kind==kind then "Selection" else "Secondary") end
   view.startPlacement.Text=if kind=="LegacyStart" then "Place Next Start Zone" else "Place "..Markers.types[kind].label
  end)
 end
 action(view.markerVisibility.Activated,function()
  self.markersHidden=not self.markersHidden
  self:refresh()
 end)
 action(view.zoneVisibility.Activated,function()
  local document=self.state.document
  self.hiddenZonesByWorld=self.hiddenZonesByWorld or {}
  local hidden=self.hiddenZonesByWorld[document.id] or {}
  self.hiddenZonesByWorld[document.id]=hidden
  local entries={}
  for _,marker in Markers.list(document) do
   if marker.kind=="ScoringZone" or marker.kind=="ObjectiveZone" or marker.kind=="OccupancyZone" or marker.kind=="ConfigurationZone" then
    table.insert(entries,{id=marker.id,label=marker.name or (Markers.types[marker.kind].label.." · "..marker.id)})
   end
  end
  view:showZoneVisibility(entries,hidden,function(changed,hide)
   self:cancel()
   self.markersHidden=false
   for _,entry in changed do hidden[entry.id]=if hide then true else nil end
   local selected=self:selected()
   if selected and hidden[selected.id] then self.state.selection={} end
   self:refresh()
  end)
 end)
 action(view.configureSpecificTank.Activated,function()
  local marker=self:selected()
  if not marker or marker.kind~="SpecificTankStart" or self.closeSpecificTank then return end
  local document=self.state.document
  self.closeSpecificTank=require(script.Parent.SpecificTankEditor).open(self.frame,Markers.get(marker,"tank"),function(draft)
   if self.state.document~=document or self:selected()~=marker then return false end
   return self:perform(function()Markers.set(marker,"tank",draft)end,"Specific Tank Start updated.")
  end,function()self.closeSpecificTank=nil end)
 end)
 for key,record in view.markerFields do
  if key=="verticalMode" then
   action(record.field.Activated,function()
    local entry=self:selected()
    if not Markers.isArenaZone(entry) then return end
    self:perform(function()
     Markers.set(entry,key,if Markers.terrainRelative(entry) then "Absolute" else "TerrainRelative")
    end,"Zone vertical positioning updated.")
   end)
   continue
  end
  action(record.field.FocusLost,function()
   local entry=self:selected()
   local definition=entry and Markers.types[entry.kind]
   if not definition or not definition.fields[key] or record.field.Text==tostring(Markers.get(entry,key) or "") then return end
   self:perform(function() Markers.set(entry,key,record.field.Text) end,"Marker updated.")
  end)
 end
 local function editObjective(remove)
  local entry=self:selected()
  if not entry or not entry.asset or entry.sound then return end
  self:perform(function()
   local gameplay=self.state.document.gameplay
   gameplay.objectives=gameplay.objectives or {}
   local existing
   for index,objective in gameplay.objectives do
    if objective.objectId==entry.id then existing=index;break end
   end
   if remove then
    if existing then table.remove(gameplay.objectives,existing) end
    return
   end
   local previous=existing and gameplay.objectives[existing]
   local fields=view.objectiveFields
   local properties=if previous and previous.properties then table.clone(previous.properties) else {}
   local group=fields.group.field.Text
   assert(group=="" or (#group<=40 and group:match("^[A-Za-z][A-Za-z0-9_-]*$")),"Use a group ID of up to 40 letters, numbers, hyphens or underscores")
   properties.group=if group~="" then group else nil
   local objective={objectId=entry.id,id=fields.id.field.Text,
    team=if fields.team.field.Text~="" then fields.team.field.Text else nil,
    modeId=if fields.modeId.field.Text~="" then fields.modeId.field.Text else nil,
    properties=properties}
   gameplay.objectives[existing or #gameplay.objectives+1]=objective
  end,if remove then "Asset objective removed." else "Asset objective saved.")
 end
 action(view.saveObjective.Activated,function() editObjective(false) end)
 action(view.removeObjective.Activated,function() editObjective(true) end)
 local function placeStart()
  if self.markerKind~="LegacyStart" then
   self:armMarkerPlacement(self.markerKind)
   return
  end
  if #self.state.document.spawns>=5 then view:message("All five starts are placed. Select a marked area to move or delete it.");return end
  if self.mode~="StartZones" then self:setMode("StartZones") end
  self:cancel();self.markersHidden=false;self.placingStart=true;self:refresh();view:message("Click terrain or a solid asset top to place the next numbered starting area. Each area holds three tanks; keep centers 40 studs apart. Esc cancels.")
 end
 action(view.startPlacement.Activated,placeStart)
 action(view.assetSelect.Activated,function()
  local item=self:selectedCatalogAsset()
  if item and item.available then self:choose(item);self.paletteDrag=nil end
 end)
 view:on(view.search:GetPropertyChangedSignal("Text"),function() if self.active and self.mode=="Assets" then self:browse() end end)
 view:on(view.assetScroll:GetPropertyChangedSignal("CanvasPosition"),function()
  if self.mode=="Assets" and not self.renderingCatalog and self.catalogView then
   self.catalogView.scroll=view.assetScroll.CanvasPosition
  end
 end)
 action(view.snap.Activated,function() self.state.snap=not self.state.snap;self:updateGrid() end)
 action(view.grid.FocusLost,function()
  local value=tonumber(view.grid.Text)
  if not value or value~=value or value<.1 or value>50 then view.grid.Text=tostring(self.state.grid);view:message("Grid size must be between 0.1 and 50 studs.",true);return end
  self.state.grid=value;self:updateGrid()
 end)
 action(view.frameWorld.Activated,function() self:frameWorld() end)
 action(view.edgeSnap.Activated,function() self:setEdgeSnap(not self.edgeSnap) end)

 action(view.pinA.Activated,function()self:pinHere("A")end)
 action(view.pinB.Activated,function()self:pinHere("B")end)
 action(view.releasePin.Activated,function()
  local entry=self:selected();if not entry then return end
  self:perform(function()self:clearContacts(entry.id) end,"Released endpoint pins.")
 end)
 for key,field in view.fields do action(field.FocusLost,function()
  local entry=self:selected()
  if not entry or field.Text==view.displayedFields[key] then return end
  local n=tonumber(field.Text)
  local changed=self:perform(function()
   assert(n and n==n and math.abs(n)<math.huge,"Enter a finite number")
   if Markers.isArenaZone(entry) then
    local dimensions=Markers.scoringZoneSize(entry)
    local size={dimensions.X,dimensions.Y,dimensions.Z}
    local axis=zoneSizeFields[key] or zoneScaleFields[key]
    if axis then
     Markers.set(entry,Markers.zoneDimensions[axis],if zoneScaleFields[key] then size[axis]*n else n)
    elseif key=="scale" then
     assert(n>0,"Enter a positive scale factor")
     scaleZone(entry,size,n)
    elseif key=="y" then Markers.set(entry,"elevation",n)
    elseif key=="yaw" then entry.heading=n%360
    elseif key=="x" or key=="z" then entry.position[if key=="x" then 1 else 3]=n end
    return
   end
   if entry.slot or entry.kind then
    assert(key=="x" or key=="z" or key=="yaw","Starting areas stay on the ground; edit X, Z or yaw")
    if key=="yaw" then entry.heading=n else entry.position[if key=="x" then 1 else 3]=n end
    return
   end
   if key~="hp" then self:clearContacts(entry.id) end
   local axis=({sizeX=1,sizeY=2,sizeZ=3,scaleX=1,scaleY=2,scaleZ=3})[key]
   if axis then
    entry.stretch=entry.stretch or {1,1,1}
    entry.stretch[axis]=if key:sub(1,4)=="size" then n/(entry.bounds[axis]*entry.scale) else n
   elseif key=="x" then entry.position[1]=n elseif key=="y" then entry.position[2]=n elseif key=="z" then entry.position[3]=n elseif key=="pitch" then entry.rotation[1]=n elseif key=="yaw" then entry.rotation[2]=n elseif key=="roll" then entry.rotation[3]=n elseif key=="scale" then entry.scale=n else entry.hp=n end
   if axis or key=="scale" then self:checkResizeSize(entry) end
  end,"Updated "..key)
  if changed and key=="scale" and entry.asset then self:rememberAssetScale(entry.asset,entry.scale) end
 end) end
 action(view.motionDraw.Activated,function() self:toggleMotionDraw() end)
 local modes={activation=Audio.Modes,playback=Audio.Playback,rollOff=Audio.RollOff,filter=Audio.Filters,origin=Audio.Origins}
 for key,values in modes do action(view.soundButtons[key].Activated,function()
  local entry=self:selected()
  if not entry or not entry.sound then return end
  self:editSound(entry.id,function(sound)
   local index=table.find(values,sound[key] or Audio.Default[key]) or 1
   sound[key]=values[index%#values+1]
  end,"Sound Block updated.")
 end) end
 for key,row in view.soundFields do action(row.field.FocusLost,function()
  local entry=self:selected();local value=tonumber(row.field.Text)
  if not entry or not entry.sound then return end
  if not value then self:refresh();return end
  self:editSound(entry.id,function(sound) sound[key]=value end,"Sound Block updated.")
 end) end
 for control,path in {[view.addSoundBlock]=Audio.Asset,[view.addPaintAudio]=Audio.PaintAsset} do
  action(control.Activated,function()
   local item=self.catalog.byPath[path]
   if item then self:choose(item) end
  end)
 end
 action(view.selectRelatedSound.Activated,function()
  local id=view.relatedSoundId
  if id and self.state:find(id) then self.state:select(id);self:refresh() end
 end)
 action(view.nextRelatedSound.Activated,function()
  self.audioRelationshipIndex=(self.audioRelationshipIndex or 1)+1
  self:refreshSound(self:selected())
 end)
 action(view.soundButtons.effect.Activated,function() self:openSoundPicker("effect") end)
 action(view.soundButtons.targets.Activated,function() self:openSoundPicker("targets") end)
 action(view.sfxClose.Activated,function() self:closeSoundPicker() end)
 action(view.soundBackdrop.Activated,function() self:closeSoundPicker() end)
 action(view.sfxSearch:GetPropertyChangedSignal("Text"),function() if self.soundPicker then self:showSoundPicker() end end)
 action(view.soundButtons.preview.Activated,function()
  local entry=self:selected()
  if self.soundPreview then self:stopSoundPreview()
  elseif entry and entry.sound then self:playSoundPreview(self.sfxByKey[entry.sound.effect],entry.sound) end
 end)
 action(view.soundButtons.attach.Activated,function() self:toggleAttachment() end)
 action(view.soundButtons.follow.Activated,function()
  self:cancel();self.followSoundSurface=not self.followSoundSurface
  self:refresh()
  self.view:message(if self.followSoundSurface then "Use Move to drag the Sound Block along a collision surface." else "Sound Blocks can move freely.")
 end)
 action(view.soundButtons.paint.Activated,function()
  if self.gesture and self.gesture.kind=="PaintSoundTrail" then self:finishGesture(false);return end
  local entry=self:selected()
  if not entry or not entry.sound then return end
  local wasArmed=self.paintSoundId==entry.id
  self:setMode("Audio")
  if not wasArmed then self.paintSoundId=entry.id end
  self:refresh()
  if self.paintSoundId then self.view:message("Drag over the track to paint. Lift to move the camera, then drag again. Finish Painting saves the trail.") end
 end)
 action(view.finishPaint.Activated,function()
  if self.gesture and self.gesture.kind=="PaintSoundTrail" then self:finishGesture(false) end
 end)
 action(view.paintBucket.Activated,function()
  if self.gesture then return end
  local entry=self:selected()
  if not self.paintSoundItem and (not entry or entry.asset~=Audio.PaintAsset) then return end
  local enabled=not self.paintBucketEnabled
  if not self.paintSoundItem then self:setMode("Audio");self.paintSoundId=entry.id end
  self.paintBucketEnabled=enabled
  self:refresh()
  self.view:message(if enabled then "Click a drivable collision surface to fill its connected area." else "Drag over the collision surface to paint.")
 end)
 action(view.spinToggle.Activated,function()
  local entry=self:motionEntry()
  if entry then self:perform(function()
   if entry.spin then entry.spin=nil else entry.spin={axis={0,1,0},speed=30,pause=0,space="local"} end
  end,"Rotation updated.") end
 end)
 action(view.spinSpace.Activated,function()
  local entry=self:motionEntry()
  if entry and entry.spin then self:perform(function()
   entry.spin.space=if entry.spin.space=="local" then "world" else "local"
  end,"Rotation axis space updated.") end
 end)
 action(view.spinMode.Activated,function()
  local entry=self:motionEntry()
  if entry and entry.spin then self:perform(function()
   entry.spin.swing=if entry.spin.swing then nil else 90
  end,"Rotation mode updated.") end
 end)
 for key,row in view.spinFields do action(row.field.FocusLost,function()
  local entry=self:motionEntry()
  local value=tonumber(row.field.Text)
  if not entry or not entry.spin or not value then self:refresh();return end
  self:perform(function()
   local axis=({x=1,y=2,z=3})[key]
   if axis then entry.spin.axis[axis]=value else entry.spin[key]=value end
  end,"Rotation updated.")
 end) end
 action(view.motionPreview.Activated,function() self:toggleMotionPreview() end)
 action(view.motionRemove.Activated,function()
  local entry=self:selected()
  if entry and entry.motion then
   self:cancel()
   self:perform(function() entry.motion=nil end,"Removed motion path.")
  end
 end)
 action(view.motionPoint.Activated,function()
  if not self.motionDraft or not self.motionPoint then return end
  table.remove(self.motionDraft.points,self.motionPoint);self.motionPoint=nil
  self:drawMotion()
 end)
 for axis,row in view.waypointFields do
  action(row.field.FocusLost,function()
   local entry=self:motionEntry()
   local motion,index=self.motionDraft,self.motionPoint
   local coordinate=tonumber(row.field.Text)
   if entry and motion and index and coordinate and coordinate>=-2000 and coordinate<=2000 then
    local points=motion.points
    local closed=Motion.closed(points)
    local offset=coordinate-entry.position[axis]
    points[index][axis]=offset
    if closed and (index==1 or index==#points) then points[1][axis]=offset;points[#points][axis]=offset end
   end
   self:drawMotion()
  end)
 end
 for _,key in {"face","enabled"} do
  local button=if key=="face" then view.motionFace else view.motionEnable
  action(button.Activated,function() self:updateMotionProperty(key) end)
 end
 for key,row in view.motionFields do
  action(row.field.FocusLost,function() self:updateMotionProperty(key,tonumber(row.field.Text)) end)
 end
 action(view.solid.Activated,function() local o=self:selected();if o and not o.slot and not o.sound then self:perform(function() o.solid=not o.solid end,"Collision updated.") end end)
 action(view.durabilityToggle.Activated,function()
  view.durabilityExpanded=not view.durabilityExpanded
  if not view.durabilityExpanded then self.durabilityPreviewId,self.durabilityPreviewState=nil,nil end
  self:refresh()
 end)
 action(view.durabilityPreview.Activated,function()
  local entry=self:selected()
  if not entry or not entry.destructible then return end
  if self.durabilityPreviewId~=entry.id then
   self.durabilityPreviewId,self.durabilityPreviewState=entry.id,"Damaged"
  elseif self.durabilityPreviewState=="Damaged" then self.durabilityPreviewState="Destroyed"
  else self.durabilityPreviewId,self.durabilityPreviewState=nil,nil end
  self:refresh()
 end)
 action(view.damageSources.Activated,function()
  view.damageSourcesExpanded=not view.damageSourcesExpanded
  self:refresh()
 end)
 local function setDamageSources(source)
  local entry=self:selected()
  if not entry or not entry.destructible then return end
  self:perform(function()
   local settings=entry.durability or {}
   if source then
    local chosen=table.clone(settings.sources or Durability.sources)
    local index=table.find(chosen,source)
    if index then table.remove(chosen,index) else table.insert(chosen,source) end
    settings.sources=chosen
   else settings.sources=nil end
   entry.durability=if next(settings) then settings else nil
  end,"Damage sources updated.")
 end
 action(view.damageSourceDefaults.Activated,function() setDamageSources(nil) end)
 for source,choice in view.damageSourceChoices do
  action(choice.Activated,function() setDamageSources(source) end)
 end
 action(view.destructionBehavior.Activated,function() view.behaviorExpanded=not view.behaviorExpanded;self:refresh() end)
 for kind,choice in view.behaviorChoices do
  action(choice.Activated,function()
   local entry=self:selected()
   if not entry or not entry.destructible then return end
   view.behaviorExpanded=false
   view.pendingReplacementId=nil
   if kind=="Replace" and not (entry.durability and entry.durability.replacement) then
    view.pendingReplacementId=entry.id
    self:refresh();return
   end
   self:perform(function()
    local settings=entry.durability or {}
    settings.behavior=if kind=="Remove" then nil else kind
    if kind~="Replace" then settings.replacement=nil end
    entry.durability=if next(settings) then settings else nil
   end,"Destruction behavior updated.")
  end)
 end
 action(view.startingHealthToggle.Activated,function()
  local entry=self:selected()
  if not entry or not entry.destructible then return end
  if entry.durability and entry.durability.initialHealth then
   view.startingHealthId=nil
   self:perform(function()
    entry.durability.initialHealth=nil
    if not next(entry.durability) then entry.durability=nil end
   end,"Starting health uses Max HP.")
  else
   view.startingHealthId=if view.startingHealthId==entry.id then nil else entry.id
   self:refresh()
  end
 end)
 for key,row in view.durabilityFields do
  action(row.field.FocusLost,function()
   local entry=self:selected()
   if not entry or not entry.destructible or not row.field.Visible then return end
   local text=row.field.Text:match("^%s*(.-)%s*$")
   local value
   if text~="" then
    if key=="linked" then
     value={}
     for token in text:gmatch("[^,%s]+") do table.insert(value,token) end
    elseif key=="bunnyHealth" or key=="objective" then
     if text=="true" then value=true elseif text=="false" then value=false end
    elseif key=="initialHealth" or key=="resistance" or key=="visibilityRange" or key=="restoreHealth" then
     value=tonumber(text)
    else value=text end
    if value==nil then self:refresh();view:message("Enter a valid destruction setting.",true);return end
   end
   self:perform(function()
    entry.durability=entry.durability or {}
    entry.durability[key]=if key=="initialHealth" and value==entry.hp then nil else value
    if key=="replacement" then entry.durability.behavior=if value then "Replace" else nil end
    if not next(entry.durability) then entry.durability=nil end
   end,"Destruction settings updated.")
  end)
 end
 action(view.regenerates.Activated,function()
  local entry=self:selected()
  if entry and entry.destructible then
   self:perform(function() entry.regenerates=entry.regenerates==false end,"Regeneration updated.")
  end
 end)
 action(view.instanceName.FocusLost,function()
  local entry=self:selected()
  if not entry or not (entry.asset or entry.kind) then return end
  local name=view.instanceName.Text:match("^%s*(.-)%s*$")
  if #name>100 or name:find("%c") then
   view.instanceName.Text=entry.name or ""
   view:message("Use an instance name of up to 100 characters.",true)
   return
  end
  name=if name=="" then nil else name
  if entry.name~=name then self:perform(function() entry.name=name end,"Instance name updated.") end
 end)
 action(view.assetTint.Activated,function()
  local entry=self:selected()
  local game=self.gameContexts.active
  if not game or not entry or not Document.canTint(self.catalog.byPath[entry.asset]) then return end
  local record=self.scene and self.scene.models[entry.id]
  local first=record and Visual.parts(record.model)[1]
  local color=if entry.tint then Color3.fromRGB(table.unpack(entry.tint)) else (first and first.Color or Color3.new(1,1,1))
  view:openShapeColor(color,function(hex)
   if self.gameContexts.active~=game or self:selected()~=entry then return end
   local tint={tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16)}
   self:perform(function() entry.tint=tint end,"Game asset color updated.")
  end)
 end)
 action(view.blockColor.Activated,function()
  local entry=self:selected()
  if entry and Document.canSetTransparency(self.catalog.byPath[entry.asset]) then
   self:perform(function() entry.transparent=if entry.transparent then nil else true end,"Block color updated.")
  end
 end)
 action(view.contactToggle.Activated,function()
  local entry=self:selected()
  if entry and (entry.kind=="ScoringZone" or Document.canSetContactEffects(self.catalog.byPath[entry.asset])) then
   self:perform(function()
    if entry.contactEffects then entry.contactEffects=nil else entry.contactEffects={} end
   end,"Contact Effects updated.")
  end
 end)
 for key,row in view.contactButtons do
  action(row.control.Activated,function()
   local entry=self:selected()
   if not entry or not entry.contactEffects then return end
   if key=="sound" then self:openSoundPicker("contact");return end
   local config=ContactEffects.validate(entry.contactEffects)
   local values=ContactEffects.options[key]
   local value=if values then values[(table.find(values,config[key]) or 0)%#values+1] else not config[key]
   self:setContactEffect(entry,key,value)
  end)
 end
 for key,row in view.contactFields do
  action(row.field.FocusLost,function()
   local entry=self:selected()
   if not entry or not entry.contactEffects then return end
   local raw=row.field.Text:match("^%s*(.-)%s*$")
   local value
   if key=="teams" then
    value={}
    for team in raw:gmatch("[^,%s]+") do table.insert(value,team) end
   elseif key=="scoreTeam" then value=if raw=="" then nil else raw
   else
    value=tonumber(raw)
    if not value then self:refresh();view:message("Enter a number for "..row.label.Text..".",true);return end
   end
   self:setContactEffect(entry,key,value)
  end)
 end
 action(view.assetTraction.FocusLost,function()
  local entry=self:selected()
  if not entry or not Document.canSetAssetTraction(self.catalog.byPath[entry.asset]) then return end
  local raw=view.assetTraction.Text
  local value=tonumber(raw)
  if not raw:match("^%s*$") and not (value and value>=0 and value<=100) then
   self:refresh();self.view:message("Enter asset traction from 0 to 100%, or clear it to use the material default.",true);return
  end
  self:perform(function() entry.traction=value end,"Asset traction updated. It applies when the asset is solid.")
 end)
 action(view.regenerationDelay.FocusLost,function()
  local entry=self:selected()
  if not entry or not entry.destructible or entry.regenerates==false then return end
  local delay=tonumber(view.regenerationDelay.Text)
  if not delay or not (delay>=0 and delay<=Document.MaxRegenerationDelay) then
   self:refresh();self.view:message("Enter a regeneration delay from 0 to 3600 seconds.",true);return
  end
  self:perform(function() entry.regenerationDelay=delay end,"Regeneration delay updated.")
 end)
 action(view.destructible.Activated,function() local o=self:selected();if o and not o.slot and not o.sound then self:perform(function() o.destructible=not o.destructible end,"Destructibility updated.") end end)
 action(view.export.Activated,function()
  self:cancel();view.name.Text=self.state.document.name;view.worldId.Text=self.state.document.id
  view:setJsonOpen(true);self:export()
 end)
 action(view.importMenu.Activated,function()
  self:cancel();view.name.Text=self.state.document.name;view.worldId.Text=self.state.document.id
  view.json.Text="";view:setJsonOpen(true);view.json:CaptureFocus()
 end)
 action(view.generate.Activated,function() self:export() end)
 action(view.import.Activated,function() self:import() end)
 action(view.worlds.Activated,function()
  self:cancel()
  local focused=game:GetService("UserInputService"):GetFocusedTextBox()
  if focused then focused:ReleaseFocus() end
  view.arenaDialog:openTest(State.copy(self.gameContexts:global()),function() self.library:open(self.gameContexts:global(),"test") end,function(dialog)
   local document=self.gameContexts:global()
   local saved=self.library.saved[document.id]
   local revision=self.library.revisions[document.id]
   if not revision or not saved or not State.equal(document,saved) then
    dialog.status.Text="Save the current world revision before inviting players."
    return
   end
   dialog:send("ArenaPrivateCreate",{editor=true,world={kind="Saved",id=document.id,revision=revision}},function()
    dialog:hide()
    require(script.Parent.Parent.UI.WorldEditorAccess).openPrivateLobby()
   end)
  end,self.gameEditor:testInput(),function(dialog,quickFormat)
   local gameId=self.gameContexts.active
   local world=self.gameContexts:global()
   local explicit=not self.library:isAutosaved(world.id)
   local function reportError(message)
    if quickFormat then view:message(message,true) else dialog.status.Text=message end
   end
   if self.library.flushAction then reportError("A save is already in progress. Try again when it finishes.");return end
   if quickFormat then
    local gui=game:GetService("GuiService")
    local selected=gui.SelectedObject
    if selected and selected:IsDescendantOf(dialog.frame) then gui.SelectedObject=nil end
    dialog.frame.Visible=false
    view:message("Saving the game…")
   end
   local epoch=dialog.epoch
   dialog.busy=true
   dialog.status.Text="Saving the game…"
   self.library:flush(function(ok,reason)
    if dialog.epoch~=epoch then return end
    dialog.busy=false
    if not ok then reportError(tostring(reason));return end
    if self.gameContexts.active~=gameId or self.gameContexts:global().id~=world.id then return end
    local saved=self.library.authoringSaved[world.id]
    if not saved then reportError("Save the game configuration before playing.");return end
    local authored=State.copy(saved.document)
    authored.global=State.copy(self.library.saved[world.id])
    for index=#authored.games,1,-1 do
     if authored.games[index].id~=gameId then table.remove(authored.games,index) end
    end
    local testInput={authoring=authored,gameId=gameId,worldRevision=self.library.revisions[world.id],gameRevision=saved.revision}
    if quickFormat then dialog:startQuickTest(testInput,quickFormat,reportError)
    else dialog:openAuthoredTest(authored.global,testInput) end
   end,explicit)
  end)
 end)
 return self
end
function Controller:checkResizeSize(entry)
 local item=self.catalog.byPath[entry.asset]
 if entry.stretch and item.resizeAxes and self.scene then
  Placement.checkResizeSize(self.scene:template(item),entry.scale,entry.stretch)
 end
end
function Controller:loadSounds()
 self.sfx={};self.sfxByKey={}
 local value=Shared.Parent and Shared.Parent:FindFirstChild("BattleWorksSfxCatalog")
 if not value then return end
 local ok,items=pcall(Catalog.decode,value,Http)
 if not ok or type(items)~="table" then return end
 for _,item in items do
  if type(item)=="table" and type(item.name)=="string" and type(item.category)=="string" and type(item.key)=="string" and type(item.assetId)=="string" and item.assetId:match("^[1-9]%d*$") then
   table.insert(self.sfx,item);self.sfxByKey[item.key]=item
  end
 end
 table.sort(self.sfx,function(a,b)
  if a.category==b.category then return a.name<b.name end
  return a.category<b.category
 end)
end
function Controller:stopSoundPreview()
 if self.soundPreview then self.soundPreview:Destroy();self.soundPreview=nil end
 self.soundPreviewId=nil
 self.view.soundButtons.preview.Text="Preview Sound"
end
function Controller:playSoundPreview(item,settings)
 self:stopSoundPreview()
 if not item then self.view:message("Choose an available sound first.");return end
 if string.find(string.lower(item.moderation or ""),"reject",1,true) then self.view:message("Roblox has rejected this sound.");return end
 local preview=Instance.new("Sound")
 preview.SoundId="rbxassetid://"..item.assetId
 preview.Volume=settings.volume;preview.PlaybackSpeed=settings.speed
 preview.Parent=game:GetService("SoundService")
 self.soundPreview=preview;self.view.soundButtons.preview.Text="Stop Preview"
 local entry=self:selected();self.soundPreviewId=entry and entry.id
 preview.Ended:Connect(function() if self.soundPreview==preview then self:stopSoundPreview() end end)
 preview:Play()
 task.delay(8,function()
  if self.soundPreview==preview and not preview.IsLoaded then
   self:stopSoundPreview();self.view:message("Sound unavailable. Check Roblox moderation and experience audio permissions.")
  end
 end)
end
function Controller:editSound(id,edit,message)
 local g=self.gesture
 if g and g.kind=="PaintSoundTrail" and g.id==id and not self:finishGesture(false) then return false end
 return self:perform(function()
  local entry=self.state:find(id)
  assert(entry and entry.sound,"Select an audio asset first.")
  edit(entry.sound)
 end,message)
end
function Controller:setContactEffect(entry,key,value)
 local draft=table.clone(entry.contactEffects)
 draft[key]=value
 local ok,reason=pcall(ContactEffects.validate,draft)
 if not ok then
  self:refresh()
  self.view:message(tostring(reason):gsub("^.-:%d+:%s*",""),true)
  return
 end
 self:perform(function()entry.contactEffects=draft end,"Contact Effects updated.")
end
function Controller:openSoundPicker(mode)
 local entry=self:selected()
 if not entry or (if mode=="contact" then not entry.contactEffects else not entry.sound) then return end
 self:stopCamera()
 self.soundPicker={mode=mode,id=entry.id}
 self.view.sfxPicker.Visible=true;self.view.soundBackdrop.Visible=true
 self.view.sfxSearch.Text=""
 self:showSoundPicker()
end
function Controller:closeSoundPicker()
 self.soundPicker=nil;self.view.sfxPicker.Visible=false;self.view.soundBackdrop.Visible=false
 self.view:soundChoices({},function()end)
 self:stopSoundPreview()
end
function Controller:showSoundPicker()
 local picker=self.soundPicker
 local entry=picker and self.state:find(picker.id)
 if not entry then return end
 local search=self.view.sfxSearch.Text:lower()
 local rows={}
 local function matches(text) return text:lower():find(search,1,true)~=nil end
 if picker.mode=="effect" or picker.mode=="contact" then
  self.view.sfxTitle.Text=if #self.sfx==0 then "No sounds imported yet" else "Sound Effects"
  if matches("None") then table.insert(rows,{key="",name="None"}) end
  for _,item in self.sfx do
   local name=item.category.."  /  "..item.name
   if matches(name) then table.insert(rows,{key=item.key,name=name,assetId=item.assetId,moderation=item.moderation}) end
  end
  self.view:soundChoices(rows,function(item)
   self:closeSoundPicker()
   if picker.mode=="contact" and entry.contactEffects then self:setContactEffect(entry,"sound",item.key)
   else self:editSound(picker.id,function(sound) sound.effect=item.key end,"Sound effect selected.") end
  end,function(item)
   if self.soundPreview and self.soundPreview.SoundId=="rbxassetid://"..item.assetId then self:stopSoundPreview()
   else self:playSoundPreview(item,entry.sound or Audio.Default) end
  end)
 else
  self.view.sfxTitle.Text="Trigger Assets"
  for _,asset in self.state.document.objects do
   if asset~=entry and (not entry.attachment or entry.attachment.parent~=asset.id) then
    local name=asset.id.."  /  "..asset.asset
    if matches(name) then
     local checked=table.find(entry.sound.targets or {},asset.id)
     table.insert(rows,{id=asset.id,name=(if checked then "[On] " else "[Off] ")..name})
    end
   end
  end
  self.view:soundChoices(rows,function(item)
   self:editSound(picker.id,function(sound)
    local targets=sound.targets or {};sound.targets=targets
    local i=table.find(targets,item.id)
    if i then table.remove(targets,i)
    else assert(#targets<32,"Select up to 32 trigger assets");table.insert(targets,item.id) end
   end,"Trigger assets updated.")
   self:showSoundPicker()
  end)
 end
end
function Controller:refreshSound(entry)
 if self.soundPreview and (not entry or entry.id~=self.soundPreviewId) then self:stopSoundPreview() end
 local sound=entry and entry.sound
 local view=self.view
 local block, trail=self.catalog.byPath[Audio.Asset],self.catalog.byPath[Audio.PaintAsset]
 view.addSoundBlock.Interactable=block~=nil and block.available==true
 view.addPaintAudio.Interactable=trail~=nil and trail.available==true
 if self.mode=="Audio" and not sound then
  local relationships={}
  if entry and not entry.slot and not entry.kind then
   for _,asset in self.state.document.objects do
    if asset.sound then
     local attached=asset.attachment and asset.attachment.parent==entry.id
     local triggered=table.find(asset.sound.targets or {},entry.id)~=nil
     if attached or triggered then
      table.insert(relationships,{id=asset.id,label=if attached and triggered then "Attached and triggered" elseif attached then "Attached" else "Trigger target"})
     end
    end
   end
  end
  if self.audioRelationshipTarget~=(entry and entry.id) then self.audioRelationshipIndex=1 end
  self.audioRelationshipTarget=entry and entry.id
  local count=#relationships
  local index=if count>0 then ((self.audioRelationshipIndex or 1)-1)%count+1 else 1
  self.audioRelationshipIndex=index
  local related=relationships[index]
  view.nextRelatedSound.Visible=count>1
  view:setAudioRelationships(if related then string.format("%s: %s (%d/%d)",related.label,related.id,index,count)
   elseif entry then "No audio relationships." else "Select a world object or add audio.",related and related.id)
 end
 local buttons=view.soundButtons
 for _,button in buttons do button.Visible=sound~=nil end
 for key,row in self.view.soundFields do
  local visible=sound~=nil and (key~="interval" or sound.playback=="Repeat")
  row.label.Visible=visible;row.field.Visible=visible
  if visible and UIS:GetFocusedTextBox()~=row.field then row.field.Text=tostring(sound[key]) end
 end
 if not sound then return end
 local item=self.sfxByKey and self.sfxByKey[sound.effect]
 buttons.effect.Text=if item then item.category.." / "..item.name elseif sound.effect~="" then "Unavailable sound • Choose Effect" else "Choose Sound Effect"
 buttons.activation.Text="Activation: "..({Always="Always Active",Entry="On Entry",Exit="On Exit",Occupied="While Occupied"})[sound.activation]
 buttons.playback.Text="Playback: "..({Once="Once per activation",Loop="Loop while active",Repeat="Repeat while active"})[sound.playback]
 buttons.rollOff.Text="RollOff: "..sound.rollOff
 buttons.filter.Text="Trigger: "..({Tanks="Tanks only",Moving="Moving assets only",Both="Tanks and moving assets",Specific="Specific placed assets",Terrain="Terrain contact"})[sound.filter or "Tanks"]
 buttons.origin.Text=if sound.origin=="Trigger" then "Sound origin: Triggering object" else "Sound origin: Sound Block"
 buttons.targets.Visible=sound.filter=="Specific"
 buttons.targets.Text="Select Trigger Assets ("..#(sound.targets or {})..")"
 buttons.follow.Text=if self.followSoundSurface then "Follow collision: On" else "Follow collision: Off"
 buttons.follow.Visible=entry.asset==Audio.Asset
 buttons.paint.Visible=entry.asset==Audio.PaintAsset
 buttons.paint.Text=if self.gesture and self.gesture.kind=="PaintSoundTrail" then "Finish Painting" elseif self.paintSoundId==entry.id then "Cancel Sound Trail" elseif sound.trail then "Repaint Sound Trail" else "Paint Sound Trail"
 buttons.attach.Text=if entry.attachment then "Detach from "..entry.attachment.parent else "Snap & Lock to Asset"
end
function Controller:reconcileAttachments(before)
 local prior={}
 for _,entry in before.objects do prior[entry.id]=entry end
 for _,entry in self.state.document.objects do
  if entry.attachment then
   local old=prior[entry.id]
   local parent=self.state:find(entry.attachment.parent)
   if not parent then entry.attachment=nil
   elseif (old and State.equal(old.attachment,entry.attachment) and
    (not State.equal(old.position,entry.position) or not State.equal(old.rotation,entry.rotation))) or
    (not old and prior[parent.id]) then
    entry.attachment=Attachment.relative(parent,entry)
   end
  end
 end
 Document.resolveAttachments(self.state.document)
end
function Controller:lockAttachment(entry,parent)
 if not parent or parent.slot or parent.sound or parent==entry then self.view:message("Select a placed asset to attach to.");return end
 self:perform(function() entry.attachment=Attachment.relative(parent,entry) end,"Sound Block attached to "..parent.id..".")
end
function Controller:toggleAttachment()
 local entry=self:selected()
 if not entry or not entry.sound then return end
 if entry.attachment then
  local pose
  local preview=self.motionPreview
  local record=self.scene and self.scene.models[entry.id]
  if preview and record and preview.children[entry.id] then
   local rest=preview.children[entry.id].pivot
   pose=record.model:GetPivot()*rest:ToObjectSpace(Attachment.frame(entry.position,entry.rotation))
  end
  self:perform(function()
   if pose then Attachment.setPose(entry,pose) end
   entry.attachment=nil
  end,"Sound Block detached.")
  return
 end
 local pin=self.state.pins[entry.id]
 local target=pin and ((pin.second and pin.second.targetId) or pin.targetId)
 if target and self.state:find(target) then self:lockAttachment(entry,self.state:find(target));return end
 self:cancel();self.attaching=entry.id
 self.view:message("Click or tap the parent asset. The Sound Block keeps its current offset.")
end
function Controller:deleteSavedWorld(resumeId)
 local world=self.gameContexts:global()
 if (not resumeId and not self.library.revisions[world.id]) or self.library.writing then return end
 self:cancel()
 task.spawn(function()
  local ok,preview=pcall(self.library.call,self.library,"DeletePreview",{id=resumeId or world.id})
  if not self.active or self.gameContexts:global()~=world then return end
  if not ok then self.view:message(tostring(preview),true);return end
  self.view:confirmExit(function()
   if self.gameContexts:global()~=world then return end
   preview.confirmed=true
   self.library.saveGeneration=(self.library.saveGeneration or 0)+1
   task.spawn(function()
    local success,result=pcall(self.library.call,self.library,"Delete",preview)
    if not success then
     if self.active then self.view:message(tostring(result),true) end
     return
    end
    local id=preview.id
    for _,records in {self.library.revisions,self.library.saved,self.library.authoringSaved,
     self.library.authoringPending,self.library.globalPending,self.library.autosaveWorlds} do records[id]=nil end
    if world.id==id and self.gameContexts:global()==world then
     local draft=self.gameContexts:envelope()
     draft.global.id="world_"..Http:GenerateGUID(false):gsub("-","")
     draft.global.gameplay.sourceIdentity=nil
     self:replaceDocument(draft.global,draft)
     self.view:message("World deleted. The current draft can be saved as a new world.")
    elseif self.active then self.view:message("World deleted.") end
   end)
  end,string.format("Are you really sure? Delete “%s” and its %d named games?",preview.name,preview.games),"Delete World")
 end)
end

function Controller:replaceDocument(document,authoring,importBaseline)
 self:cancel()
 local previous=self.state:snapshot()
 local preserveHistory=not self.gameContexts.active and #self.gameContexts.games==0 and not authoring
 document=Document.numberStarts(State.copy(document))
 local candidate
 local ok,reason=pcall(function()
  candidate=Scene.new(self.view.viewport,self.context.editorAssets,document)
  candidate:sync(document,self.catalog)
 end)
 if not ok then
  if candidate then candidate:destroy() end
  if self.scene then self.view.viewport.CurrentCamera=self.scene.camera end
  error(reason,0)
 end
 if self.scene then self.scene:destroy() end
 self.scene=candidate;self.state=State.new(document);self.state.snap=false
 self.gameContexts:reset(authoring)
 if importBaseline then self.state.saved=State.copy(importBaseline) end
 if preserveHistory then self.state:record(previous,importBaseline~=nil) end
 self.view.name.Text=document.name;self.view.worldId.Text=document.id
 self:frameWorld();self:refresh();self:updateGrid();self:setMode(self.mode)
end
function Controller:import()
 local view=self.view
 local games=self.gameContexts
 if games.active then view:message("Switch to Global to import a world.",true);return end
 local world=games:global()
 local id=world.id
 local intoSaved=self.library.revisions[id]~=nil
 local json=view.json.Text
 local ok,document,authoring=pcall(function()
  assert(#json<=260000,"Import exceeds 260 KB")
  local decoded=Http:JSONDecode(json)
  local envelope=if decoded.authoringVersion then Authoring.load(decoded) else nil
  local draft=Document.export(if envelope then envelope.global else decoded,self.catalog)
  local function checkAssets(objects)
   for _,entry in objects do
    local item=self.catalog.byPath[entry.asset]
    assert(item and item.available,"Imported asset unavailable: "..entry.asset)
   end
  end
  checkAssets(draft.objects)
  if envelope then
   for _,game in envelope.games do checkAssets(game.additions and game.additions.objects or {}) end
  end
  return draft,envelope
 end)
 if not ok then view:message("Import blocked: "..tostring(document):gsub("^.-:%d+:%s*",""),true);return end

 local function apply()
  if not self.active or games.active or games:global()~=world or world.id~=id or view.json.Text~=json then return end
  if intoSaved and not view.overlay.Visible then return end
  local succeeded,reason=pcall(function()
   if intoSaved then
    local baseline=self.library.saved[id]
    assert(baseline and self.library.revisions[id]~=nil,"Reopen the saved world before importing into it.")
    assert(not authoring or not self.library.authoringUnavailable[id],"Reopen the world before replacing its game configurations.")
    document.id=id
    document.gameplay.sourceIdentity=baseline.gameplay.sourceIdentity
    local sequence=math.max(world.gameplay.nextInstance or 0,document.gameplay.nextInstance or 0)
    document.gameplay.nextInstance=if sequence>0 then sequence else nil
    if not authoring and (#games.games>0 or games.defaults) then authoring=games:envelope() end
    if authoring then authoring.global=document end
    self:replaceDocument(document,authoring,baseline)
    self.library.saveGeneration=(self.library.saveGeneration or 0)+1
   else
    self:replaceDocument(document,authoring)
    self.library.revisions[document.id]=nil
    self.library.saved[document.id]=nil
    self.state.saved=nil
   end
   view:setJsonOpen(false)
  end)
  if not succeeded then view:message("Import blocked: "..tostring(reason):gsub("^.-:%d+:%s*",""),true);return end
  view:message(if intoSaved then "Imported into "..world.name..". Use File → Save to update the saved world."
   else "Imported backup. Use My Worlds / Save to make it durable; use Save As for a separate copy.")
 end
 if intoSaved then
  local changes=if authoring then "world and game configurations" else "Global world data"
  view:confirmExit(function() view.flushWorld(apply) end,
   string.format("Replace %s in “%s”? Save to apply the import to this world.",changes,world.name),"Import into World")
 elseif #games.games>0 then
  view:confirmExit(function() view.flushWorld(apply) end,
   "Import replaces the world draft and its in-session game configurations.","Import World")
 else
  view.flushWorld(apply)
 end
end
function Controller:loadCatalog()
 local context=self.context
 if not context.editorAssets and context.getEditorAssets then context.editorAssets=context.getEditorAssets() end
 if not context.editorAssets then return false end
 local data=context.editorAssets:FindFirstChild("Catalog")
 if not data or data.Value=="" or not context.editorAssets:FindFirstChild("Templates") then return false end
 local ok,items=pcall(Catalog.decode,data,Http,"pending")
 if not ok then return false,tostring(items) end
 if not items then return false end
 self.catalog=Document.catalog(items)
 return true
end
function Controller:selected()
 for id in self.state.selection do return self.state:find(id) end
end
function Controller:markingBrush()
 return self.brush.operation=="WorldPaint" or self.brush.operation=="EraseWorldPaint"
end

function Controller:refreshTraction()
 local kind=self.brush.operation
 local visible=self.mode=="Terrain" and Materials.TunableTraction[kind]==true
 local view=self.view
 local marking=self:markingBrush()
 view.worldPaintColor.Text=string.format("Paint Color #%06X",self.worldPaintColor)
 view:setControlSelected(view.worldPaint,kind=="WorldPaint")
 view:setControlSelected(view.eraseWorldPaint,kind=="EraseWorldPaint")
 view.paintRadiusSlider.Visible=marking
 view.brushFields.paintRadius.Visible=marking
 view.brushLabels.paintRadius.Visible=marking
 for _,key in {"radius","strength","falloff"} do
  view.brushFields[key].Visible=not marking
  view.brushLabels[key].Visible=not marking
 end
 local field=self.state.document.settings.terrain
 local values=field and field.traction or {}
 for material, control in view.worldTraction do
  if UIS:GetFocusedTextBox()~=control then control.Text=tostring(values[material] or Materials.defaultTraction(material)) end
 end
 local defaults=field and field.speed or {}
 for material,control in view.worldSpeed do
  if UIS:GetFocusedTextBox()~=control then control.Text=if defaults[material]~=nil then tostring(defaults[material]) else "" end
 end
 local speedVisible=self.mode=="Terrain" and table.find(Heightfield.Paint,kind)~=nil
 view.brushSpeed.Visible=speedVisible
 view.brushSpeedLabel.Visible=speedVisible
 if speedVisible and UIS:GetFocusedTextBox()~=view.brushSpeed then
  view.brushSpeed.Text=if self.brush.speed[kind]~=nil then tostring(self.brush.speed[kind]) else ""
 end
 view.paintEntireWorld.Visible=self.mode=="Terrain" and table.find(Heightfield.Paint,kind)~=nil
 view.paintEntireWorld.Text=if self.brush.paintEntireWorld then "[x] Paint entire world" else "[ ] Paint entire world"
 view:setControlSelected(view.paintEntireWorld,self.brush.paintEntireWorld==true)
 view.tractionLabel.Visible=visible
 view.brushTraction.Visible=visible
 view.brushTractionLabel.Visible=visible
 view.useWorldTraction.Visible=visible
 if visible then
  view.tractionLabel.Text=string.format("World default: %.4g%%",values[kind] or Materials.defaultTraction(kind))
  if UIS:GetFocusedTextBox()~=view.brushTraction then
   local brush=self.brush.traction[kind]
   view.brushTraction.Text=if brush==nil then "" else tostring(brush)
  end
 end
end
function Controller:motionEntry()
 local entry=self:selected()
 local item=entry and self.catalog.byPath[entry.asset]
 return if item and not item.zone then entry else nil
end
function Controller:drawMotion()
 local entry=self:motionEntry()
 local m=self.motionDraft or (entry and entry.motion)
 local view=self.view
 view.motionDraw.Visible=entry~=nil
 view.motionDraw.Text=if self.motionDraft then "Finish Motion Path" elseif m then "Edit Motion Path" else "Draw Motion Path"
 local spin=entry and entry.spin
 view.spinToggle.Visible=entry~=nil and not self.motionDraft
 view.spinToggle.Text=if spin then "Remove rotation" else "Add automatic rotation"
 view.spinSpace.Visible=spin~=nil and not self.motionDraft
 view.spinSpace.Text=if spin and spin.space=="local" then "Axis space: Local" else "Axis space: World"
 view.spinMode.Visible=view.spinSpace.Visible
 view.spinMode.Text=if spin and spin.swing then "Rotation mode: Swing" else "Rotation mode: Continuous"
 view.spinFields.pause.label.Text=if spin and spin.swing then "Pause at each end (seconds)" else "Pause after each turn (seconds)"
 for key,row in view.spinFields do
  row.label.Visible=spin~=nil and not self.motionDraft and (key~="swing" or spin.swing~=nil);row.field.Visible=row.label.Visible
  local axis=({x=1,y=2,z=3})[key]
  if row.field.Visible and UIS:GetFocusedTextBox()~=row.field then row.field.Text=tostring(if axis then spin.axis[axis] else spin[key]) end
 end
 local parent=entry and entry.attachment and self.state:find(entry.attachment.parent)
 view.motionPreview.Visible=(m~=nil or spin~=nil or (parent and (parent.motion or parent.spin)~=nil)) and not self.motionDraft
 view.motionPreview.Text=if self.motionPreview then "Stop Preview" else "Preview Motion"
 view.motionRemove.Visible=entry~=nil and entry.motion~=nil and not self.motionDraft
 local point=self.motionDraft and self.motionPoint and self.motionDraft.points[self.motionPoint]
 view.motionPoint.Visible=point~=nil
 for axis,row in view.waypointFields do
  row.field.Visible=point~=nil;row.label.Visible=point~=nil
  if point and UIS:GetFocusedTextBox()~=row.field then row.field.Text=tostring(entry.position[axis]+point[axis]) end
 end
 view.motionFace.Visible=m~=nil;view.motionEnable.Visible=m~=nil
 if m then
  view.motionFace.Text=if m.face then "Face direction of travel" else "Maintain orientation"
  view.motionEnable.Text=if m.enabled then "Motion enabled" else "Motion disabled"
 end
 for key,row in view.motionFields do
  row.label.Visible=m~=nil;row.field.Visible=m~=nil
  if m and UIS:GetFocusedTextBox()~=row.field then row.field.Text=tostring(m[key]) end
 end
 if not self.scene then return end
 local points={}
 local closed=m and Motion.closed(m.points)
 if entry and m then
  local origin=Vector3.new(table.unpack(entry.position))+Vector3.new(0,.75,0)
  for i,p in m.points do points[i]=origin+Vector3.new(table.unpack(p)) end
  if closed then points[#points]=points[1] end
 end
 self.scene:drawMotion(points,closed,self.motionPoint)
end
function Controller:toggleMotionDraw()
 local entry=self:motionEntry()
 if not entry then return end
 if self.motionDraft then
  local motion=self.motionDraft
  if Motion.closed(motion.points) then motion.points[#motion.points]=State.copy(motion.points[1]) end
  local settings=self.state.document.settings
  local ok,reason=pcall(Motion.validate,motion,entry.position,settings.width,settings.depth)
  if not ok then self.view:message(tostring(reason));return end
  self.motionDraft=nil;self.motionPoint=nil
  self:perform(function() entry.motion=motion end,"Motion path saved to the draft.")
  return
 end
 self:cancel()
 self.motionDraft=if entry.motion then State.copy(entry.motion) else {points={},speed=12,pause=0,face=false,enabled=true}
 self:drawMotion()
 self.view:message("Click or tap to add waypoints. Drag a marker to move it. Close a loop within 5 studs of the first point. Escape cancels.")
end
function Controller:updateMotionProperty(key,value)
 local entry=self:motionEntry()
 local m=self.motionDraft or (entry and entry.motion)
 if not m then return end
 if key=="face" or key=="enabled" then value=not m[key]
 elseif not value or value~=value or value<(if key=="speed" then 1 else 0) or value>(if key=="speed" then 60 else 10) then self:drawMotion();return end
 if self.motionDraft then m[key]=value;self:drawMotion()
 else self:stopMotionPreview();self:perform(function() m[key]=value end,"Motion settings updated.") end
end
function Controller:motionOffset(entry,point)
 local x,z=self.state:snapValue(point.X),self.state:snapValue(point.Z)
 local settings=self.state.document.settings
 local y=if settings.terrain then Heightfield.sample(settings.terrain,settings.width,settings.depth,x,z) else point.Y
 return {x-entry.position[1],y-entry.position[2],z-entry.position[3]}
end
function Controller:motionInput(input,point,mouse)
 local m=self.motionDraft
 local entry=self:motionEntry()
 if not m or not entry then return end
 local origin=Vector3.new(table.unpack(entry.position))
 local scene=self.scene
 local pixel=mouse-self.view.viewport.AbsolutePosition
 local closest,distance=nil,13
 for i,p in m.points do
  local projected=Math.project(scene.camera.CFrame,self.view.viewport.AbsoluteSize,origin+Vector3.new(table.unpack(p))+Vector3.new(0,.75,0),scene.camera.FieldOfView)
  if projected and (projected-pixel).Magnitude<distance then closest=i;distance=(projected-pixel).Magnitude end
 end
 if closest then
  self.motionPoint=closest
  local closed=Motion.closed(m.points)
  self.motionDrag={input=input,index=closest,pixel=mouse,closed=closed,canClose=closest==1 and #m.points>=3 and #m.points<Motion.MaxPoints and not closed}
 elseif point and #m.points<Motion.MaxPoints then
  local i=#m.points+1
  m.points[i]=self:motionOffset(entry,point)
  self.motionPoint=i
 end
 self:drawMotion()
end
function Controller:moveMotionPoint(mouse)
 local drag,m,entry=self.motionDrag,self.motionDraft,self:motionEntry()
 if not drag or not m or not entry or (mouse-drag.pixel).Magnitude<3 then return end
 drag.moved=true
 local point=self:pointer(mouse,true)
 if not point then return end
 local values=self:motionOffset(entry,point)
 m.points[drag.index]=values
 if drag.closed and (drag.index==1 or drag.index==#m.points) then
  m.points[1]=State.copy(values);m.points[#m.points]=State.copy(values)
 end
 self:drawMotion()
end
local function motionPreview(entry,model)
 local r=entry.rotation
 local orientation=CFrame.Angles(math.rad(r[1]),math.rad(r[2]),math.rad(r[3]))
 return {entry=entry,model=model,pivot=model:GetPivot(),
  path=entry.motion and entry.motion.enabled and Motion.compile(entry.motion),
  spin=entry.spin and Motion.compileSpin(entry.spin,orientation),center=Visual.measure(model).Position}
end
local function previewPose(preview,time)
 if not preview.path and not preview.spin then return preview.pivot end
 local offset,yaw=Vector3.zero,nil
 if preview.path then offset,yaw=Motion.sample(preview.path,time) end
 local origin=Vector3.new(table.unpack(preview.entry.position))
 local angle=if yaw then yaw-math.rad(preview.entry.rotation[2]) else 0
 local spinAngle=if preview.spin then Motion.spinAngle(preview.spin,time) else 0
 return Motion.frame(origin,offset,angle,preview.spin,spinAngle,preview.center)*preview.pivot
end
function Controller:toggleMotionPreview()
 if self.motionPreview then self:stopMotionPreview();self:drawMotion();return end
 local entry=self:motionEntry()
 if entry and entry.attachment then
  local parent=self.state:find(entry.attachment.parent)
  if parent and (parent.motion or parent.spin) then entry=parent end
 end
 local record=entry and (entry.motion or entry.spin) and self.scene.models[entry.id]
 if not record then return end
 self.motionPreview=motionPreview(entry,record.model)
 self.motionPreview.time=0;self.motionPreview.children={}
 for _,child in self.state.document.objects do
  if child.attachment and child.attachment.parent==entry.id then
   local model=self.scene.models[child.id].model
   self.motionPreview.children[child.id]=motionPreview(child,model)
  end
 end
 self:drawMotion()
end
function Controller:stopMotionPreview()
 local preview=self.motionPreview
 if not preview then return end
 self.motionPreview=nil
 if preview.model.Parent then preview.model:PivotTo(preview.pivot) end
 for _,child in preview.children do if child.model.Parent then child.model:PivotTo(child.pivot) end end
end
function Controller:refreshTunnel()
 local enabled=self.mode=="Terrain" and self.brush.operation=="Tunnel"
 local list=self.state.document.settings.tunnels
 local tunnel=list and self.tunnelIndex and list[self.tunnelIndex]
 if not tunnel then self.tunnelIndex=nil end
 local view=self.view
 local operation=self.brush.operation
 local flatten=operation=="Flatten"
 local depth=operation=="Water" or operation=="Carve Ravine"
 view.brushFields.elevation.Visible=flatten;view.brushLabels.elevation.Visible=flatten
 view.brushFields.depth.Visible=depth;view.brushLabels.depth.Visible=depth
 view.tunnelNew.Visible=enabled;view.tunnelNext.Visible=enabled and list~=nil;view.tunnelDelete.Visible=enabled and tunnel~=nil
 view:setTunnelControlsVisible(enabled)
 for key,field in view.tunnelFields do
  local visible=enabled and (tunnel~=nil or key=="diameter" or key=="traction")
  field.Visible=visible;view.tunnelLabels[key].Visible=visible
  if visible and UIS:GetFocusedTextBox()~=field then
   field.Text=tostring(if tunnel then (if key=="start" then tunnel.a[2] elseif key=="finish" then tunnel.b[2] else tunnel[key])
    elseif key=="diameter" then self.tunnelDiameter or 18 else self.tunnelTraction or 100)
  end
 end
 if enabled and self.scene then
  local points={}
  if tunnel then points={Vector3.new(table.unpack(tunnel.a)),Vector3.new(table.unpack(tunnel.b))}
  elseif self.tunnelStart then points={self.tunnelStart} end
  self.scene:drawMotion(points,false,nil)
 end
end
function Controller:tunnelClick(point)
 if not point then return end
 if not self.tunnelStart then
  self.tunnelIndex=nil;self.tunnelStart=point;self:refreshTunnel()
  self.view:message("Choose the second portal. You can adjust both elevations after placement.")
  return
 end
 local start=self.tunnelStart
 local function portal(p) return {p.X,p.Y,p.Z} end
 local tunnel={a=portal(start),b=portal(point),diameter=self.tunnelDiameter or 18,traction=self.tunnelTraction or 100}
 local ok=self:perform(function()
  local settings=self.state.document.settings
  settings.terrain=settings.terrain or Heightfield.new(settings.width,settings.depth)
  local list=State.copy(settings.tunnels or {})
  table.insert(list,tunnel);settings.tunnels=list
 end,"Tunnel created.")
 if ok then
  local settings=self.state.document.settings
  self.tunnelIndex=#settings.tunnels
  if Tunnel.cover(settings,tunnel)<0 then
   self.view:message("Tunnel created. The lining is exposed at the midpoint. Raise the hill or lower both portals for more cover.")
  end
 else
  self.tunnelStart=start
 end
 self:refreshTunnel()
end
function Controller:updateDeleteWorldAction()
 local worldId=self.gameContexts:global().id
 self.view.deleteWorld.Visible=self.view.gamesMenu.Visible and (self.library.revisions[worldId] or 0)>0
  and not require(Shared.WorldSettings).isSystemWorld(worldId)
end

function Controller:refresh()
 self:updateDeleteWorldAction()
 self.view.finishPaint.Visible=self.gesture~=nil and self.gesture.kind=="PaintSoundTrail" and self.gesture.lastStamp~=nil
 local audio=self:selected()
 local swatch=if not self.drawingShape and audio and audio.shape then audio.shape.color else self.drawColor
 self.view:showShapeColor(Color3.fromRGB(table.unpack(swatch)))
 self.view.paintBucket.Visible=not self.gesture and (self.paintSoundItem~=nil or (audio~=nil and audio.asset==Audio.PaintAsset))
 self.view.paintBucket.Text=if self.paintBucketEnabled then "Paint Bucket: On" else "Paint Bucket"
 self:refreshTraction()
 for axis,field in self.view.dimensions do
  if UIS:GetFocusedTextBox()~=field then field.Text=tostring(self.state.document.settings[axis]) end
 end
 self.view:setStartCount(#self.state.document.spawns)
 local ground=self.state.document.settings.ground
 self.view:setGroundMaterial(ground.material)
 if UIS:GetFocusedTextBox()~=self.view.groundColor then
  self.view.groundColor.Text=string.format("%d, %d, %d",table.unpack(ground.color))
 end
 self.view.markerVisibility.Text=if self.markersHidden then "Show Gameplay Markers" else "Hide Gameplay Markers"
 self.view.terrainVisibility.Text=if self.terrainHidden then "Show Terrain" else "Hide Terrain"
 self.view.soundVisibility.Text=if self.soundBlocksHidden then "Show Audio" else "Hide Audio"
 if self.scene then
  self.scene.traversability=self.traversability
  self.scene.markersHidden=self.markersHidden
  self.scene.hiddenZones=(self.hiddenZonesByWorld or {})[self.state.document.id]
  self.scene.terrainHidden=self.terrainHidden
  self.scene.soundBlocksHidden=self.soundBlocksHidden
  self.scene:sync(self.state.document,self.catalog)
 end
 local selected=self:selected();self.view:selection(selected,selected and self.catalog.byPath[selected.asset]);self:refreshSound(selected)
 if selected and selected.shape then self.view.setShapeTransparency(selected.shape.transparency or 0) end
 self.gameContexts:display();self.gameContexts:selection(selected)
 self.gameEditor:refresh(selected)
 self.view.assetTint.Visible=self.gameContexts.active~=nil and selected~=nil and Document.canTint(self.catalog.byPath[selected.asset])
 if not selected or selected.id~=self.durabilityPreviewId then self.durabilityPreviewId=nil end
 if self.scene then self.scene:previewDestruction(self.durabilityPreviewId,self.durabilityPreviewState,self.catalog) end
 self.view.durabilityPreview.Text=if not self.durabilityPreviewId then "Preview damaged" elseif self.durabilityPreviewState=="Damaged" then "Preview destroyed" else "Restore preview"
 for key,record in self.view.markerFields do
  local definition=selected and Markers.types[selected.kind]
  if UIS:GetFocusedTextBox()~=record.field then
   record.field.Text=if key=="verticalMode" and Markers.isArenaZone(selected) then (if Markers.terrainRelative(selected) then "Terrain Relative" else "Absolute")
    elseif definition and definition.fields[key] then tostring(Markers.get(selected,key) or "") else ""
  end
 end
 local objective
 if selected and selected.asset then
  for _,entry in self.state.document.gameplay.objectives or {} do
   if entry.objectId==selected.id then objective=entry;break end
  end
 end
 if self.objectiveSelection~=(selected and selected.id) or self.view.assetObjective~=objective then
  self.objectiveSelection=selected and selected.id
  self.view.assetObjective=objective
  for key,record in self.view.objectiveFields do record.field.Text=if objective then (if key=="group" then objective.properties and objective.properties.group else objective[key]) or "" else "" end
 end
 self.view:presentSelection(selected)
 if self.scene then self.scene:selection(selected and selected.id,self.distance) end
 self:updateGrid()
 self:updateSnap()
 self:drawMotion()
 self:refreshTunnel()
 self.view:setHistory(#self.state.past,#self.state.future)
end
local function copyPose(entry,pose)
 entry.position=State.copy(pose.position);entry.rotation=State.copy(pose.rotation);entry.scale=pose.scale
 entry.stretch=State.copy(pose.stretch)
end
function Controller:updateSnap()
 local entry=self:selected();local pin=entry and self.state.pins[entry.id]
 local side=if pin then pin.side else (self.snapPreview and self.snapPreview.side) or self.snapSide or 0
 self.view.edgeSnap.Text=if self.edgeSnap then "Edge Snap: On" else "Edge Snap: Off"
 self.view:setControlSelected(self.view.edgeSnap,self.edgeSnap==true)
 for mode,button in self.view.fitButtons do
  self.view:setControlSelected(button,self.edgeSnap==true and self.fitMode==mode)
 end
 local profile=entry and self:snapProfile(entry)
 local geometry=if profile and profile.snap then "Authored snap geometry" else "Derived snap edges"
 self.view.snapReadout.Text=string.format("%s\nContacts: %d",geometry,if pin then (if pin.second then 2 else 1) else 0)
 self.view.pinStatus.Text=if self.fitMode=="Move" then "Drag a handle or edge dot to move the entire asset to a target." elseif self.fitMode=="Stretch" then "Drag a handle on an enabled resize axis. The opposite side stays fixed." else "Drag A–D or an edge dot onto a target dot or line. Click a source dot to pin that edge."
 if self.scene then self.scene:setSnap(self.edgeSnap,self.state.pins,side);self.scene:selection(entry and entry.id,self.distance) end
end
function Controller:pinHere(endpoint)
 local entry=self:selected();if not entry then self.view:message("Select an object first.");return end
 if self.state.pins[entry.id] then self.view:message("Release the existing pin before choosing a different fixed end.");return end
 local item=self.catalog.byPath[entry.asset]
 if item.zone then self.view:message("Water/mud regions stay on the ground and cannot be pinned.");return end
 local ends,box=Snap.ends(entry,self.snapSide,item.collider)
 if not ends[endpoint] then self.view:message("This asset has no snap edges.");return end
 self.edgeSnap=true
 self:perform(function()
  self.state.pins[entry.id]=Snap.pin(endpoint,{point={ends[endpoint].X,ends[endpoint].Y,ends[endpoint].Z},normal={box.up.X,box.up.Y,box.up.Z},kind="position"},self.snapSide)
 end,"Pinned end "..endpoint.." at its current position. Drag the other end onto a platform or ground.")
end
function Controller:reconcilePins(before)
 local previous={};for _,entry in before.objects do previous[entry.id]=entry end
 for id,pin in self.state.pins do
  local entry=self.state:find(id)
  if not entry then self.state.pins[id]=nil
  elseif pin.second then
   local old=previous[id]
   if old then
    assert(entry.scale==old.scale,"Both endpoints are fitted. Release pins before resizing")
    for i=1,3 do assert((entry.stretch and entry.stretch[i] or 1)==(old.stretch and old.stretch[i] or 1),"Both endpoints are fitted. Release pins before resizing") end
    for i=1,3 do assert(entry.position[i]==old.position[i] and entry.rotation[i]==old.rotation[i],"Both endpoints are fitted. Release pins before transforming") end
   end
  else Snap.anchor(entry,pin,self:snapProfile(entry)) end
 end
end
function Controller:clearContacts(id)
 self.state.pins[id]=nil
 for other,pin in self.state.pins do
  if pin.targetId==id then
   self.state.pins[other]=if pin.second and pin.second.targetId~=id then pin.second else nil
  elseif pin.second and pin.second.targetId==id then
   pin.second=nil
  end
 end
end
function Controller:snapProfile(entry)
 local item=self.catalog.byPath[entry.asset]
 return item and item.collider
end
function Controller:perform(fn,message)
 self:cancel()
 local before=self.state:snapshot();local past,future=table.clone(self.state.past),table.clone(self.state.future)
 local ok,err=pcall(function()
  fn()
  if self.gameContexts.active then assert(State.equal(before.document.settings,self.state.document.settings),"Edit world settings in Global.") end
  self:reconcilePins(before.document);self:reconcileAttachments(before.document);Document.export(self.state.document,self.catalog)
 end)
 if not ok then self.state:restore(before);self.state.past=past;self.state.future=future
 elseif self.state.past[#self.state.past]==past[#past] then self.state:record(before) end
 self:refresh();self.view:message(if ok then message else tostring(err),not ok)
 return ok
end
function Controller:deleteSelection(confirmed)
 if not self:selected() then self.view:message("Select an object or starting zone first.");return end
 self:cancel()
 if not confirmed and not self.gameContexts.active and #self.gameContexts.games>0 then
  self.view:confirmExit(function()self:deleteSelection(true)end,
   "Delete from Global? This removes the selection from inherited games and may leave missing references.","Delete from Global")
  return
 end
 self:perform(function() self.state:delete() end,if self.gameContexts.active then "Removed from this game. Undo restores it." else "Deleted selection. Undo restores it.")
end
function Controller:history(redo,confirmed)
 self:cancel()
 if not confirmed and not self.gameContexts.active and #self.gameContexts.games>0 then
  local history=if redo then self.state.future else self.state.past
  local snapshot=history[#history]
  local targetDocument=snapshot and (snapshot.document or (snapshot.scoped and snapshot.scoped.document))
  if targetDocument then
   local target=State.new(targetDocument)
   local destructive=false
   local world=self.state.document
   for _,list in {world.objects,world.spawns,Markers.list(world)} do
    for _,entry in list do if not target:find(entry.id) then destructive=true;break end end
    if destructive then break end
   end
   local old,new=world.settings,targetDocument.settings
   if destructive or new.width<old.width or new.depth<old.depth then
    self.view:confirmExit(function()self:history(redo,true)end,"This Global history step removes content inherited by games.","Apply History")
    return
   end
  end
 end
 local changed=if redo then self.state:redo() else self.state:undo()
 if changed and not self.gameContexts.active then self.view.name.Text=self.state.document.name end
 self:refresh();self.view:message(if changed then (if redo then "Redone." else "Undone.") else "No more history.")
end
function Controller:selectedCatalogAsset()
 local path=self.catalogView and self.catalogView.selected
 return path and self.catalog.byPath[path]
end
function Controller:browse()
 local view=self.view
 local workspace=self.catalogWorkspace
 local query=view.search.Text
 local current=if query~="" then workspace.search elseif workspace.showRecent then workspace.recent else workspace.browse
 if current==workspace.search and current.query~=query then current.query=query;current.scroll=nil end
 self.catalogView=current
 local entries={}
 local function addAsset(item,depth)
  table.insert(entries,{item=item,path=item.model,depth=depth})
 end
 if query~="" then
  local _,matches=Document.tree(self.catalog,"",query)
  for _,item in matches do addAsset(item,0) end
 elseif workspace.showRecent then
  for _,path in self.recentAssets do
   local item=self.catalog.byPath[path]
   if Document.isPlaceable(item) then addAsset(item,0) end
  end
 else
  local function appendFolder(prefix,depth)
   local dirs,items=Document.tree(self.catalog,prefix,"")
   for _,name in dirs do
    local path=prefix..name.."/"
    local open=workspace.expanded[path]==true
    table.insert(entries,{path=path,name=name,open=open,depth=depth})
    if open then appendFolder(path,depth+1) end
   end
   for _,item in items do addAsset(item,depth) end
  end
  appendFolder("",0)
 end
 view.recentAssets.Text=if workspace.showRecent then "Show Folders" else "Recent Assets"
 view:setControlSelected(view.recentAssets,workspace.showRecent==true)
 self.renderingCatalog=true
 view:paletteEntries(entries,current.selected,function(path)
  workspace.expanded[path]=not workspace.expanded[path]
  self:browse()
 end,function(item)
  current.selected=item.model
  view:highlightCatalogAsset(item.model)
  view:showCatalogAsset(item,self.context.editorAssets)
  self:showPlacementSettings()
 end,function(item)
  if item.available then
   self.catalogDrag={item=item,position=self:mousePosition()}
  end
 end)
 view.assetScroll.CanvasPosition=current.scroll or Vector2.zero
 self.renderingCatalog=false
 view:showCatalogAsset(self:selectedCatalogAsset(),self.context.editorAssets)
 self:showPlacementSettings()
end
function Controller:choose(item)
 if self.placementSettings.mode=="Auto-Snap Repeat" then
  self.placementSettings.mode="Single"
  self.view.repeatPlacement.Text="Mode · Single"
  self.view:setControlSelected(self.view.repeatPlacement,false)
 end
 if not item.available then
  self.view:message(item.model..": "..(item.loadError or "Native model is unavailable."))
  return
 end
 if item.model==Audio.PaintAsset then
  self:setMode("Audio")
  self.paintSoundItem=item;self.soundBlocksHidden=false;self.state.selection={}
  self:refresh()
  self.view:message("Drag to paint the track, or choose Paint Bucket to fill a connected surface.")
  return
 end
 if self.mode=="Terrain" then self:setMode("Select") end
 self:cancel();self.placing=item;self.paletteDrag=self:mousePosition()
 if Audio.isAsset(item.model) then self.soundBlocksHidden=false end
 self.state.selection={};self:refresh();self:showPlacementSettings()
 self.view:message(item.model.." • "..(item.collisionWarning or "Drag onto ground or click ground to place. Esc cancels."))
end
function Controller:duplicateSelection()
 local entry=self:selected()
 local sound=entry and entry.sound
 local follow=sound and entry.asset==Audio.Asset and self.followSoundSurface
 local message=if follow then "Duplicated in place. Drag the copy along the collision surface." else "Duplicated selection."
 if self:perform(function() self.state:duplicate(follow) end,message) and sound and self.mode~="Move" then
  self:setMode("Move");self.view:message(message)
 end
end
function Controller:updateGrid()
 self.placementCache=nil
 self.view.snap.Text="Grid snap: "..(if self.state.snap then "ON" else "OFF")
 self.view:setControlSelected(self.view.snap,self.state.snap==true)
 local settings=self.state.document.settings
 local selected=self:selected()
 self.view.hint.Text=string.format("%s  •  %d × %d  •  %s  •  Grid %s  •  RMB orbit / MMB pan / F focus",
  self.mode,settings.width,settings.depth,selected and (selected.asset or selected.id) or "No selection",
  if self.state.snap then tostring(self.state.grid) else "off")
 if self.scene then self.scene:grid(self.state.snap,self.state.grid) end
end
function Controller:setEdgeSnap(enabled)
 if not tools[self.mode].fit then
  if not enabled then return end
  self:setMode("Move")
 end
 self:cancel()
 self.fitMode=tools[self.mode].fit
 self.edgeSnap=enabled
 self:updateSnap()
 self.view:applyContext()
 self.view:message(if enabled then self.view.pinStatus.Text else "Edge snapping is off.")
end
function Controller:setMode(mode)
 if mode=="Terrain" and self.gameContexts.active then self.view:message("Switch to Global to edit the terrain.");return end
 local nextTool=assert(tools[mode],"Unknown World Editor tool")
 if tools[self.mode].fit then self.toolWorkspaces[self.mode]={edgeSnap=self.edgeSnap} end
 local workspace=self.toolWorkspaces[mode]
 local anchor=if self.mode=="Terrain" and mode=="Terrain" and self.brush.operation=="WorldPaint" then self.paintLineAnchor else nil
 self:cancel()
 self.paintLineAnchor=anchor
 self.mode=mode
 self.fitMode=nextTool.fit
 self.edgeSnap=nextTool.fit~=nil and workspace~=nil and workspace.edgeSnap==true
 self.view:showTerrainPreferences(self.brush)
 self.view:setEditorMode(mode)
 if mode=="Assets" and self.active then self:browse() end
 self:refreshTraction()
 self:refreshTunnel()
 if self.scene then
  self.scene.localMove=self.localMove
  self.scene.worldRotate=self.worldRotate
  self.scene:setMode(mode,self.rotationAxis or "Yaw")
  local selected=self:selected();self.scene:selection(selected and selected.id,self.distance)
 end
 self.view.transformSpace.Text="Axes: "..(if mode=="Move" then (if self.localMove then "Local" else "World") else (if self.worldRotate then "World" else "Local"))
 for axis,button in self.view.rotationAxes do self.view:setControlSelected(button,axis==(self.rotationAxis or "Yaw")) end
 self:updateGrid()
 self:updateSnap()
 self:refreshSound(self:selected())
 self.view:message(if mode=="Terrain" and self.brush.operation=="None" then
   (if self.brush.sculpt=="No Change" then "Choose a terrain material to paint without changing elevation."
    else "Terrain editing is idle. Choose a material or terrain operation.")
  elseif mode=="Terrain" and self.brush.operation==self.brush.material then
   "Drag to paint "..self.brush.material.." without changing elevation."
  elseif mode=="Terrain" and self.brush.operation=="WorldPaint" then "Drag to paint terrain, or click then Shift-click for a straight line."
  elseif mode=="Terrain" and self.brush.operation=="EraseWorldPaint" then "Drag to remove painted color. The ground and its material stay in place."
  elseif mode=="Terrain" and self.brush.operation=="Clear" then "Drag to clear material, water, and local traction under the brush."
  elseif mode=="Terrain" then self.brush.operation.." Terrain · hold and drag on the ground. Escape cancels the stroke." elseif mode=="Move" then "Move • red X / blue Z slides; green Y raises or lowers." elseif mode=="Rotate" then "Rotate • choose a local axis, then drag the ring." elseif mode=="Select" then "Select an object or navigate the scene." elseif mode=="Resize" then "Resize • drag an enabled local axis. Dimensions also appear in the inspector. Red is width, green is height, and blue is length." elseif mode=="Scale" then "Scale • use the diagonal handle for uniform scale or the axis handles where available." else mode)
end
function Controller:updateCamera()
 local scene=self.scene
 if not scene then return end
 self.pitch=Math.cameraPitch(self.pitch,self.focus.Y,self.distance)
 local offset=Vector3.new(math.sin(self.yaw)*math.cos(self.pitch),math.sin(self.pitch),math.cos(self.yaw)*math.cos(self.pitch))*self.distance
 scene.camera.CFrame=CFrame.lookAt(self.focus+offset,self.focus)
 scene:updateTankScale(self.view,offset,self.distance)
end
function Controller:frameWorld() self.focus=Vector3.zero;self.distance=math.max(self.state.document.settings.width,self.state.document.settings.depth)*.95;self.pitch=1;self.yaw=.55 end
function Controller:focusSelected()
 local selected=self:selected()
 if not selected then self:frameWorld();return end
 self.focus=Vector3.new(table.unpack(selected.position))
 local record=self.scene and (self.scene.models[selected.id] or self.scene.spawnModels[selected.id])
 local size
 if record then local pose,bounds=record.model:GetBoundingBox();size=bounds;if selected.kind then self.focus=pose.Position end end
 self.distance=if size then math.clamp(size.Magnitude*1.8,20,1600) else 48
end
function Controller:zoom(delta)
 if self:gestureBlocksCamera() or self.terrainStroke or self.paused or self.windowUnfocused then return end
 local point=self:pointer()
 local nextDistance=math.clamp(self.distance*math.exp(-delta*.12*self.cameraSensitivity),20,2200)
 if point then self.focus+=(point-self.focus)*(1-nextDistance/self.distance) end
 self.distance=nextDistance
end
function Controller:mousePosition()
 local origin=game:GetService("GuiService"):GetInsetArea(Enum.ScreenInsets.None).Min
 return Math.guiPoint(UIS:GetMouseLocation(),origin)
end
function Controller:pointer(mouse,motion)
 mouse=mouse or self:mousePosition()
 if not self.scene then return nil,nil,nil,mouse end
 local origin,direction=Math.ray(self.scene.camera.CFrame,self.view.viewport.AbsoluteSize,mouse-self.view.viewport.AbsolutePosition,self.scene.camera.FieldOfView)
 local settings=self.state.document.settings
 local movingMarker=self.gesture and self.gesture.kind=="StartMove" and self.gesture.surface
 local followsTerrain=movingMarker or self.mode=="Terrain" or motion or self.placing or self.placingStart or self.placingMarker or self.drawingShape
 local point=if followsTerrain and settings.terrain then Heightfield.pick(settings.terrain,settings.width,settings.depth,origin,direction) else Math.ground(origin,direction)
 if self.drawingShape and self.drawingShape.paint then
  -- Reuse fitted world surfaces and ignore editor-only markers when painting.
  local support,onAsset=self.scene:markerSupport(origin,direction,point,function(value)return value end)
  self.drawingShape.overAsset=onAsset
  if onAsset then point=support end
 elseif self.placingStart or self.placingMarker then
  local support,onAsset=self.scene:markerSupport(origin,direction,point,function(value)return self.state:snapValue(value) end)
  self.placementElevation=support and support.Y or nil
  self.markerSupportBlocked=onAsset and not support
  if onAsset then point=support end
 end
 if followsTerrain and point and (math.abs(point.X)>settings.width/2 or math.abs(point.Z)>settings.depth/2) then point=nil end
 return point,origin,direction,mouse
end
function Controller:beginZoneTransform(entry,kind,origin,direction,touch)
 local record=self.scene.spawnModels[entry.id]
 if not record then return end
 local center=Markers.scoringZoneCenter(entry,record.height)
 local size=Markers.scoringZoneSize(entry)
 local frame={position={center.X,center.Y,center.Z},rotation=Markers.zoneRotation(entry),bounds={size.X,size.Y,size.Z},scale=1}
 local localMove=self.mode=="Move" and self.localMove and kind~="Move"
 local world=self.mode=="Rotate" and self.worldRotate
 local handle=self.scene.anchors[kind]
 local pivot=if handle and (Math.resizeAxis(kind) or localMove) then handle.CFrame.Position else center
 local start=Math.dragPoint(kind,frame,origin,direction,self.scene.camera.CFrame,pivot,world,localMove)
 if not start then return end
 self.gesture={kind="ZoneTransform",handle=kind,id=entry.id,base=State.copy(entry),before=self.state:snapshot(),
  frame=frame,pivot=pivot,start=start,localMove=localMove,world=world,touch=touch}
end

function Controller:transformZone(entry,g,origin,direction)
 local frame,kind=g.frame,g.handle
 local point=Math.dragPoint(kind,frame,origin,direction,self.scene.camera.CFrame,g.pivot,g.world,g.localMove)
 if not point then return end
 local nextPose=Math.transform(frame,kind,g.start,point,self.state.snap,self.state.grid,g.pivot,g.world,g.localMove)
 local center=nextPose.position
 local axis=Math.resizeAxis(kind)
 if axis then
  local minimum,maximum=zoneSizeLimits(entry,axis)
  local initial=frame.bounds[axis]
  local dimension=math.clamp(initial*nextPose.stretch[axis],minimum,maximum)
  local direction=({Geometry.axes(frame.rotation)})[axis]
  local shift=direction*((dimension-initial)/2)
  center={frame.position[1]+shift.X,frame.position[2]+shift.Y,frame.position[3]+shift.Z}
  entry.properties[Markers.zoneDimensions[axis]]=if dimension==initial then g.base.properties[Markers.zoneDimensions[axis]] else dimension
 elseif kind=="Scale" then
  if math.abs(nextPose.scale-1)<1e-8 then
   for _,key in Markers.zoneDimensions do entry.properties[key]=g.base.properties[key] end
  else scaleZone(entry,frame.bounds,nextPose.scale) end
 elseif kind:sub(1,6)=="Rotate" then
  local rotation=nextPose.rotation
  entry.properties.pitch=if rotation[1]~=frame.rotation[1] then rotation[1] else g.base.properties.pitch
  entry.heading=if rotation[2]~=frame.rotation[2] then (-rotation[2])%360 else g.base.heading
  entry.properties.roll=if rotation[3]~=frame.rotation[3] then rotation[3] else g.base.properties.roll
  return
 end
 local settings=self.state.document.settings
 entry.position[1]=math.clamp(center[1],-settings.width/2,settings.width/2)
 entry.position[3]=math.clamp(center[3],-settings.depth/2,settings.depth/2)
 local height=Markers.scoringZoneSize(entry).Y
 if Markers.terrainRelative(entry) then
  -- Horizontal moves follow terrain; only vertical movement or vertical resizing changes offset.
  local shift=center[2]-frame.position[2]-(height-frame.bounds[2])/2
  entry.properties.bottomOffset=math.clamp((g.base.properties.bottomOffset or 0)+shift,-1000,1000)
  return
 end
 if height==frame.bounds[2] and entry.position[1]==g.base.position[1]
  and entry.position[3]==g.base.position[3] and center[2]==frame.position[2] then
  entry.properties.elevation=g.base.properties.elevation
 else
  entry.properties.elevation=math.clamp(center[2]-height/2-(entry.properties.bottomOffset or 0),-2000,2000)
 end
end

function Controller:resizeRaceMarker(entry,gesture,origin,direction)
 local point=Math.dragPoint(gesture.handle,gesture.frame,origin,direction,self.scene.camera.CFrame,gesture.pivot)
 if not point then return end
 local change=(point-gesture.start):Dot(gesture.axis)
 if math.abs(change)<.00001 and not gesture.changed then return end
 gesture.changed=true
 local field=Markers.types[entry.kind].fields[gesture.field]
 local size=self.state:snapValue(gesture.size+change*(if gesture.field=="height" then 1 else 2))
 Markers.set(entry,gesture.field,math.clamp(size,field.min,field.max))
end

function Controller:rotateMarker(entry,gesture,origin,direction)
 local point=Math.ground(origin,direction,gesture.pivot.Y)
 if not point then return end
 local offset=point-gesture.pivot
 if offset.Magnitude<.5 then return end
 local previous=(gesture.lastPoint or gesture.start)-gesture.pivot
 local delta=math.atan2(previous.X*offset.Z-previous.Z*offset.X,previous.X*offset.X+previous.Z*offset.Z)
 gesture.lastPoint=point
 gesture.rotation=(gesture.rotation or 0)+math.deg(delta)
 local angle=if self.state.snap then math.round(gesture.rotation/15)*15 else gesture.rotation
 entry.heading=(gesture.base.heading+angle)%360
end
function Controller:moveSurfaceMarker(entry,gesture,terrain,origin,direction)
 local base,grab=gesture.base.position,gesture.start
 local function coordinates(point)
  local x=if gesture.axis=="MoveZ" then base[1] else self.state:snapValue(point.X+base[1]-grab.X)
  local z=if gesture.axis=="MoveX" then base[3] else self.state:snapValue(point.Z+base[3]-grab.Z)
  return x,z
 end
 local support,onAsset=self.scene:markerSupport(origin,direction,terrain,nil,coordinates)
 if onAsset and not support then
  self.view:message("No fitted support at the snapped point. Move farther onto the asset or turn off grid snapping.",true)
  return
 end
 local point=support or terrain
 if not point then return end
 local x,z
 if support then x,z=support.X,support.Z else x,z=coordinates(point) end
 local settings=self.state.document.settings
 if math.abs(x)>settings.width/2 or math.abs(z)>settings.depth/2 then return end
 entry.position={x,0,z}
 if entry.slot then entry.elevation=support and support.Y or nil
 else entry.properties.elevation=support and support.Y or nil end
end
function Controller:paintTerrain(point,dt)
 local stroke=self.terrainStroke
 local settings=self.state.document.settings
 local field=settings.terrain or stroke.field
 local brush=self.brush
 local previous=stroke.previous or point
 local dirty={}
 if self:markingBrush() then
  local limited
  dirty,limited=Heightfield.markLine(field,settings.width,settings.depth,previous,point,brush.paintRadius,
   if brush.operation=="WorldPaint" then self.worldPaintColor else nil)
  if limited then self.view:message("World paint limit reached. Erase some paint to add more.",true) end
 else
  local spacing=math.max(2,brush.radius*.4)
  local stamps=math.clamp(math.ceil((point-previous).Magnitude/spacing),1,24)
  local code=if brush.operation=="Clear" then 0 else table.find(Heightfield.Paint,brush.operation)
  for i=1,stamps do
   local center=previous+(point-previous)*(i/stamps)
   local updates
   if code then updates=Heightfield.paint(field,settings.width,settings.depth,center,brush.radius,code,stroke.traction,stroke.speed)
   else
    local carve=brush.operation=="Carve Ravine"
    updates=Heightfield.brush(field,settings.width,settings.depth,center,if carve then "Carve" else brush.operation,
     brush.radius,brush.strength,1 - brush.falloff,if carve then stroke.elevation else brush.elevation,dt/stamps,stroke.remainder)
   end
   for id,chunk in updates do dirty[id]=chunk end
  end
 end
 if next(dirty) then
  settings.terrain=field
  self.scene:syncTerrain(settings,dirty)
 end
 stroke.previous=point
 stroke.lastPoint=point
end

function Controller:paintStraightLine(point)
 local anchor=self.paintLineAnchor
 if not anchor then return false end
 local ok=self:perform(function()
  local settings=self.state.document.settings
  local terrain=if settings.terrain then State.copy(settings.terrain) else Heightfield.new(settings.width,settings.depth)
  local _,limited=Heightfield.markLine(terrain,settings.width,settings.depth,anchor,point,self.brush.paintRadius,self.worldPaintColor)
  assert(not limited,"This line would exceed the world paint limit. Erase some paint or use a smaller brush.")
  settings.terrain=terrain
 end,"Painted a straight line. Shift-click again to continue from its endpoint.")
 self.paintLineAnchor=if ok then point else anchor
 return true
end

function Controller:finishTerrain(cancel)
 local stroke=self.terrainStroke
 if not stroke then return end
 self.terrainStroke=nil
 if cancel then self.state:restore(stroke.before)
 else
  self.state:record(stroke.before)
  if self.brush.operation=="WorldPaint" and stroke.lastPoint then self.paintLineAnchor=stroke.lastPoint end
 end
 self:refresh()
end
function Controller:rememberAssetScale(path,value)
 self.assetScales[path]=value
 local properties=self.placementProperties[path]
 if properties then properties.scale=value end
end

function Controller:placementPropertiesFor(item)
 local properties=self.placementProperties[item.model]
 if not properties then
  properties={pitch=0,yaw=0,roll=0,scale=self.assetScales[item.model] or item.defaultScale or 1,
   width=1,height=1,length=1,transparent=false}
  self.placementProperties[item.model]=properties
 end
 return properties
end

function Controller:showPlacementSettings()
 local item=self.placing or self:selectedCatalogAsset()
 if self.placementSettings.mode=="Auto-Snap Repeat" then
  self.view:showPlacementSettings(self.placing,{yawOffset=self.placementYawOffset or 0},self.placementSettings)
 else
  self.view:showPlacementSettings(item,item and self:placementPropertiesFor(item),self.placementSettings)
 end
end

function Controller:setPlacementMode(mode)
 if mode=="Auto-Snap Repeat" then
  local anchor=self:selected()
  local item=anchor and self.catalog.byPath[anchor.asset]
  self:cancel()
  if not item or not Document.isPlaceable(item) or not item.available or item.zone or anchor.shape or anchor.sound then
   self.view:message("Select an existing asset to start Auto-Snap Repeat.",true)
   return
  end
  if self.mode~="Assets" then self:setMode("Assets") end
  self.placementSource=anchor.id
  self.placementYawOffset=0
  self.placing=item
 elseif self.placementSource then
  self:cancel()
 else
  self:cancelPlacementStage()
 end
 self.placementSettings.mode=mode
 -- Preserve the boolean used by callers of the original Repeat control.
 self.repeatPlacement=mode=="Repeat"
 self.view.repeatPlacement.Text="Mode · "..mode
 self.view:setControlSelected(self.view.repeatPlacement,mode~="Single")
 local item=self:selectedCatalogAsset()
 if item and not self.placing then self:choose(item) end
 self:showPlacementSettings()
 if self.placementSource then self.view:message("Click toward either end of the selected anchor to lock the next asset.") end
end

function Controller:cancelPlacementStage()
 if not self.placementAnchor and not self.placementPivot then return false end
 self.placementAnchor=nil;self.placementPivot=nil;self.placementCache=nil
 if self.scene then self.scene:clearGhost();self.scene:snapFeedback(nil) end
 self.view:message("Placement cancelled. Click to start again.")
 return true
end

function Controller:candidate(point,ignoreSlope)
 local item=self.placing
 local properties=self:placementPropertiesFor(item)
 local stretch={properties.width,properties.height,properties.length}
 local entry={id="placement_preview",type=item.id,asset=item.model,position={0,0,0},
  rotation={properties.pitch,properties.yaw,properties.roll},scale=properties.scale,
  solid=State.defaultSolid(item),destructible=item.destructible or false,hp=item.hp or 100,
  bounds=State.copy(item.size),tint=State.copy(properties.tint),
  transparent=if properties.transparent then true else nil,
  stretch=if stretch[1]~=1 or stretch[2]~=1 or stretch[3]~=1 then stretch else nil,
  sound=if Audio.isAsset(item.model) then State.copy(Audio.Default) else nil}
 local pointAtGrid=Vector3.new(self.state:snapValue(point.X),0,self.state:snapValue(point.Z))
 local alignment=if item.zone or ignoreSlope then "Level" else self.placementSettings.alignment
 return AssetPlacement.terrainPose(entry,pointAtGrid,self.state.document.settings,alignment)
end

function Controller:placementTarget(point,origin,direction)
 if UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift) then return nil end
 if not origin or not direction or self.placing.zone then return nil end
 local tolerance=self.placementSettings.tolerance
 local boxes,aim=self.scene:placementTargets(point,origin,direction,tolerance)
 return AssetPlacement.nearestTarget(boxes,aim,tolerance)
end

function Controller:placementPlan(point)
 local settings=self.placementSettings
 if self.placementSource then
  if not self.placementPivot then return {} end
  local source=self.state:find(self.placementSource)
  local entry={id="placement_preview",type=source.type,asset=source.asset,
   position=source.position,rotation=source.rotation,scale=source.scale,bounds=source.bounds,stretch=source.stretch,
   tint=source.tint,transparent=source.transparent,solid=State.defaultSolid(self.placing),destructible=source.destructible,hp=source.hp}
  return {AssetPlacement.pivot(entry,self.placementPivot,point,self.placementYawOffset)}
 end
 local entry=self:candidate(point,self.placementAnchor~=nil)
 if not self.placementAnchor then return {entry} end
 return AssetPlacement.line(entry,self.placementAnchor.point,point,self.state.document.settings,
  if self.placing.zone then {alignment="Level",spacing=settings.spacing} else settings,
  512-#self.state.document.objects,self.placementAnchor.snapped)
end

function Controller:checkPlacement(entries)
 assert(#entries>0,"Extend the line far enough to fit a whole asset.")
 assert(#entries+#self.state.document.objects<=512,"Object limit: 512")
 local first=entries[1]
 if first.stretch and self.placing.resizeAxes then
  Placement.checkResizeSize(self.scene:template(self.placing),first.scale,first.stretch)
 end
 for _,entry in entries do Document.checkEntry(self.state.document,self.catalog,entry) end
end

function Controller:placeAsset(point,origin,direction)
 local item=self.placing
 local mode=if self.repeatPlacement then "Repeat" else self.placementSettings.mode
 if not self.placementAnchor and mode=="Continuous Line" then
  local target=self:placementTarget(point,origin,direction)
  local entry=self:candidate(point)
  self.placementAnchor={point=if target then target.point else Vector3.new(entry.position[1],point.Y,entry.position[3]),snapped=target~=nil}
  self.placementCache=nil
  self.view:message("Move to preview the line, then click to place. Right-click cancels.")
  return
 end
 if mode=="Auto-Snap Repeat" and not self.placementPivot then
  local source=self.placementSource and self.state:find(self.placementSource)
  if not source then self.view:message("Select an existing asset to start Auto-Snap Repeat.",true);return end
  self.placementPivot=AssetPlacement.lock(source,point)
  self.placementCache=nil
  if not self.placementPivot then self.view:message("Click toward one end of the anchor.",true) end
  return
 end
 local entries,problem=self:placementPlan(point)
 local valid,reason=pcall(self.checkPlacement,self,entries)
 if problem or not valid then self.view:message(problem or tostring(reason),true);return end
 local anchor,pivot,source,yawOffset=self.placementAnchor,self.placementPivot,self.placementSource,self.placementYawOffset
 local placedId
 local committed=self:perform(function()
  for _,entry in entries do placedId=self.state:add(item,nil,nil,nil,true,entry) end
 end,if #entries==1 then "Placed "..item.name else string.format("Placed %d assets",#entries))
 if not committed or mode~="Single" then self.placing=item end
 if not committed then
  self.placementAnchor,self.placementPivot,self.placementSource,self.placementYawOffset=anchor,pivot,source,yawOffset
  return
 end
 if source then
  self.placementSource=placedId
  self.placementYawOffset=0
  self:showPlacementSettings()
 end
 local previous=table.find(self.recentAssets,item.model)
 if previous then table.remove(self.recentAssets,previous) end
 table.insert(self.recentAssets,1,item.model)
 if #self.recentAssets>12 then table.remove(self.recentAssets) end
 if self.mode=="Assets" and self.catalogWorkspace.showRecent then self:browse() end
end

function Controller:finishShape()
 local drawing=self.drawingShape
 if not drawing then return end
 local valid,shape,x,z=pcall(function()
  assert(#drawing.points>=(if drawing.kind=="Polygon" then 3 else 2),"Place more outline points first.")
  if drawing.kind~="Polygon" then
   local first,last=drawing.points[1],drawing.points[2]
   assert(math.abs(first[1]-last[1])>=.1 and math.abs(first[2]-last[2])>=.1,
    "Choose opposite corners with both width and depth. Turn off Grid Snap for a narrower shape.")
  end
  local draft,cx,cz=Shapes.draft(drawing.kind,drawing.points,table.clone(self.drawColor),if drawing.paint then .1 else .25)
  Shapes.compile(draft)
  return draft,cx,cz
 end)
 if not valid then
  if drawing.kind~="Polygon" and #drawing.points==2 then
   table.remove(drawing.points)
   if self.scene then self.scene:shapeOutline(drawing.points,drawing.height) end
  end
  self.view:message(tostring(shape),true)
  return
 end
 self:perform(function()
  local id=self.state:add(Shapes.item,{x,0,z},Shapes.compile(shape),1,true)
  local entry=self.state:find(id)
  entry.shape=shape
  if drawing.paint and drawing.terrain then entry.shape.followTerrain=true end
  entry.position={x,drawing.height+(if drawing.paint then .07 else 0),z}
  entry.stretch={1,1,1}
  if drawing.paint then entry.solid=false end
 end,if drawing.paint then "Painted rectangle placed. Tanks can drive over it." else "Shape created. Resize or move it with the editor tools.")
end

function Controller:beginShapePointer(point,input,mouse)
 local drawing=self.drawingShape
 if not point then
  self.view:message("Choose a spot on the ground or a flat solid track surface.",true)
  return
 end
 if drawing.kind~="Polygon" and #drawing.points==0 then
  drawing.pointer={input=input,mouse=mouse}
 end
 self:place(point)
end

function Controller:endShapePointer(input)
 local drawing=self.drawingShape
 local drag=drawing and drawing.pointer
 if not drag or (input~=drag.input and input.UserInputType~=Enum.UserInputType.MouseButton1) then return end
 drawing.pointer=nil
 local point,_,_,mouse=self:pointer(self:inputPoint(input))
 if not self.view:isModal() and point and self.view:isScene(mouse) and (mouse-drag.mouse).Magnitude>5 then
  self:place(point)
 end
 return true
end

function Controller:armMarkerPlacement(kind,properties)
 self:cancel()
 if self.mode~="StartZones" then self:setMode("StartZones") end
 self.markersHidden=false
 self.markerKind,self.placingMarker,self.markerPlacementProperties=kind,kind,properties
 for _,entry in self.view.markerChoices do entry.variant(if entry.kind==kind then "Selection" else "Secondary") end
 self.view.startPlacement.Text="Place "..Markers.types[kind].label
 self:refresh()
 self.view:message("Click terrain or a solid asset top to place "..Markers.types[kind].label..".")
end

function Controller:locateGameSetupEntity(id)
 local entry=self.state:find(id)
 if not entry then return end
 self.markersHidden=false
 local hidden=self.hiddenZonesByWorld and self.hiddenZonesByWorld[self.state.document.id]
 if hidden then hidden[id]=nil end
 self.state:select(id)
 self:setMode(if entry.kind then "StartZones" else "Move")
 self.view:showInspector()
 self:refresh()
 self:focusSelected()
end

function Controller:place(point,origin,direction)
 if self.drawingShape and point then
  local drawing=self.drawingShape
  if #drawing.points>=Shapes.maxVertices or (drawing.kind~="Polygon" and #drawing.points>=2) then self:finishShape();return end
  if not drawing.height then drawing.terrain=drawing.paint and not drawing.overAsset end
  drawing.height=drawing.height or point.Y
  table.insert(drawing.points,if drawing.paint then {point.X,point.Z} else {self.state:snapValue(point.X),self.state:snapValue(point.Z)})
  if self.scene then self.scene:shapeOutline(drawing.points,drawing.height) end
  if drawing.kind~="Polygon" and #drawing.points==2 then self:finishShape() end
  return
 end
 if self.placingMarker and point then
  local kind,elevation,properties=self.placingMarker,self.placementElevation,self.markerPlacementProperties
  self:perform(function()
   local id=self.state:addMarker(kind,point,elevation)
   local marker=self.state:find(id)
   for key,value in properties or {} do Markers.set(marker,key,value) end
  end,"Marker placed. Drag to move or edit its heading and properties.")
  return
 end
 if self.placingStart and point then
  local elevation=self.placementElevation
  self:perform(function()self.state:addStart(point,elevation)end,"Starting area placed. Drag it to move; set yaw to change facing.")
  return
 end
 if not self.placing or not point then return end
 self:placeAsset(point,origin,direction)
end
function Controller:cancel()
 self.paintLineAnchor=nil
 self.drawingShape=nil
 if self.scene then self.scene:shapeOutline(nil) end
 self.brush.paintEntireWorld=false
 self.paintSoundId=nil
 self.paintSoundItem=nil
 self.paintBucketEnabled=nil
 self.tunnelStart=nil
 self.attaching=nil
 self.motionDraft=nil;self.motionPoint=nil;self.motionDrag=nil;self:stopMotionPreview()
 if self.scene then self:drawMotion() end
 self:finishTerrain(true)
 if self.gesture then
  self.state:restore(self.gesture.before);self.gesture=nil
  if self.scene then self.scene.draggingSnap=false;self.scene:sync(self.state.document,self.catalog) end
 end
 self.placementPivot=nil;self.placementAnchor=nil;self.placementCache=nil;self.placementPoint=nil
 self.placementSource=nil;self.placementYawOffset=nil
 self.placing=nil;self.placingStart=nil;self.placingMarker=nil;self.markerPlacementProperties=nil;self.placementElevation=nil;self.markerSupportBlocked=nil;self.paletteDrag=nil;self.catalogDrag=nil;self.catalogDrop=nil;self:stopCamera()
 self.snapPreview=nil
 if self.scene then self.scene:snapFeedback(nil);self.scene:clearEdgeTargets();self.scene:setSnap(self.edgeSnap,self.state.pins,self.snapSide) end
 if self.scene then self.scene:clearGhost();self.scene:startPreview(nil) end
 if self.scene then self.scene:brushFootprint(nil) end
end
function Controller:finishGesture(cancel)
 local g=self.gesture;if not g then return end
 self.gesture=nil
 if g.kind=="PaintSoundTrail" then
  self.paintSoundId=nil
  self.paintSoundItem=nil
  self.paintBucketEnabled=nil
  if not g.lastStamp then cancel=true end
 end
 if self.scene then self.scene.draggingSnap=false;self.scene:clearEdgeTargets() end
 local ok,err=pcall(function()
  local preview=self.snapPreview
  if not cancel and g.kind=="SoundSurfaceMove" and not g.surfaceMoved then
   self.state:restore(g.before)
   return
  end
  if not cancel and g.clickPin and not g.moved then
   self.state:restore(g.before)
   self.state.pins[g.id]=g.clickPin
   return
  end
  if g.kind=="Snap" then assert(preview and preview.valid,"No valid snap target; previous pose restored") end
  if preview and preview.valid then
   local pin=if g.kind=="Snap" then State.copy(g.pin) else self.state.pins[g.id]
   if g.kind=="Snap" then self.state.pins[g.id]=pin end
   if pin then pin.second=Snap.pin(preview.endpoint,preview.target,pin.side,g.edgeIndex,g.edgeFraction)
   else self.state.pins[g.id]=Snap.pin(preview.endpoint,preview.target,preview.side,g.edgeIndex,g.edgeFraction) end
  end
  self:reconcileAttachments(g.before.document)
  Document.export(self.state.document,self.catalog)
 end)
 if cancel or not ok then self.state:restore(g.before) else
  self.state:record(g.before)
  local entry=self.state:find(g.id)
  if entry and entry.asset and entry.scale~=g.base.scale then self:rememberAssetScale(entry.asset,entry.scale) end
 end
 self.snapPreview=nil;if self.scene then self.scene:snapFeedback(nil) end
 self:refresh();self.view:message(if cancel then "Transform canceled." elseif not ok then tostring(err) elseif g.kind=="PaintSoundTrail" then "Sound trail painted." else "Transform applied.")
 return ok and not cancel
end
local function stampSound(g,entry,hit)
 if not g.lastStamp then
  local delta=hit-(g.brushFrame.Position-g.brushFrame.UpVector*(g.brushSize.Y*.5))
  g.brushFrame=CFrame.new(delta)*g.brushFrame
  entry.position={g.base.position[1]+delta.X,g.base.position[2]+delta.Y,g.base.position[3]+delta.Z}
  entry.sound.trail={}
 end
 local trail=entry.sound.trail
 local p=g.brushFrame:PointToObjectSpace(hit+g.brushFrame.UpVector*(g.brushSize.Y*.5))
 local function coordinate(n,dimension) return math.round(n/dimension*10000)/10000 end
 local offset={coordinate(p.X,g.brushSize.X),coordinate(p.Y,g.brushSize.Y),coordinate(p.Z,g.brushSize.Z)}
 if #trail>=Audio.MaxTrailPoints or math.max(math.abs(offset[1]),math.abs(offset[2]),math.abs(offset[3]))>Audio.MaxTrailOffset then return false end
 table.insert(trail,offset);g.lastStamp=hit;g.previousHit=hit
 return true
end
function Controller:paintSoundTrail(g,entry,pixel,overScene)
 if not overScene then g.previousPixel=nil;g.previousHit=nil;return end
 local scene,viewport=self.scene,self.view.viewport
 local previous=g.previousPixel or pixel
 local samples=math.clamp(math.ceil((pixel-previous).Magnitude/4),1,32)
 local spacing=math.min(g.brushSize.X,g.brushSize.Z)*.3
 for i=1,samples do
  local at=previous+(pixel-previous)*(i/samples)
  local origin,direction=Math.ray(scene.camera.CFrame,viewport.AbsoluteSize,at,scene.camera.FieldOfView)
  local hit=scene:soundSurface(origin,direction)
  if not hit then g.previousHit=nil;continue end
  if g.previousHit and g.lastStamp and (hit-g.lastStamp).Magnitude<spacing then continue end
  if not stampSound(g,entry,hit) then
   self.view:message("Sound section limit reached. Finish Painting to keep this section.");break
  end
 end
 g.previousPixel=pixel
end
function Controller:gestureBlocksCamera()
 local g=self.gesture
 return g and (g.kind~="PaintSoundTrail" or g.penDown)
end
function Controller:liftPaintPointer()
 local g=self.gesture
 if not g or g.kind~="PaintSoundTrail" then return false end
 g.penDown=false;g.previousPixel=nil;g.previousHit=nil
 self:refresh()
 self.view:message("Painting paused. Pan or zoom, then drag again. Choose Finish Painting or press Enter when done.")
 return true
end
function Controller:beginSnap(endpoint,entry,choice,pixel)
 local pin=self.state.pins[entry.id]
 if self.catalog.byPath[entry.asset].zone then self.view:message("Ground regions cannot be fitted.");return end
 local side=if pin then pin.side or 0 else self.snapSide or 0
 local opposite=Snap.opposite(endpoint)
 local item=self.catalog.byPath[entry.asset]
 if self.fitMode=="Stretch" and not Document.canResize(item,Snap.axis(entry,endpoint),entry) then
  self.view:message("This local axis cannot be stretched. Select Scale to fit uniformly.");return
 end
 local ends,box=Snap.ends(entry,side,item.collider)
 if not ends[endpoint] or not ends[opposite] then self.view:message("This asset has no snap edges.");return end
 local fixed
 if self.fitMode~="Move" then
  fixed=if pin and pin.endpoint==opposite then State.copy(pin) elseif pin and pin.second and pin.second.endpoint==opposite then State.copy(pin.second) else Snap.pin(opposite,{point={ends[opposite].X,ends[opposite].Y,ends[opposite].Z},normal={box.up.X,box.up.Y,box.up.Z},kind="position"},side)
  fixed.second=nil
 end
 self.edgeSnap=true
 local picked=if choice then choice.point else ends[endpoint]
 local edgeIndex=choice and choice.edge.index
 local fraction=choice and choice.fraction
 local normal=if choice then choice.edge.normal else box.up
 local clickPin=if edgeIndex then Snap.pin(endpoint,{point={picked.X,picked.Y,picked.Z},normal={normal.X,normal.Y,normal.Z},kind="position"},side,edgeIndex,fraction) else nil
 self.gesture={kind="Snap",endpoint=endpoint,id=entry.id,before=self.state:snapshot(),base=State.copy(entry),pin=fixed,side=side,startPoint=picked,
  edgeIndex=edgeIndex,edgeFraction=fraction,clickPin=clickPin,startPixel=pixel}
 self.scene.draggingSnap=true
 self.state.pins[entry.id]=State.copy(fixed)
 self.snapPreview=nil;self:updateSnap()
 self.view:message(if fixed then "Drag this end while the opposite end stays fixed. Release to hold the fit. Esc cancels." else "Drag this contact to move the entire asset. Release to pin it. Esc cancels.")
end
local function demoOwnsCursor()
 local player=game:GetService("Players").LocalPlayer
 return player and player:GetAttribute("BattleWorksUIDemoOpen")==true
end
local function releaseEditorCursor()
 if UIS.MouseBehavior~=Enum.MouseBehavior.Default then UIS.MouseBehavior=Enum.MouseBehavior.Default end
 if not UIS.MouseIconEnabled then UIS.MouseIconEnabled=true end
end
function Controller:stopCamera()
 if self.cameraDrag then releaseEditorCursor() end
 self.cameraDrag=nil;self.cameraDelta=Vector2.zero
end
function Controller:inputPoint(input)
 if input.UserInputType~=Enum.UserInputType.Touch then return self:mousePosition() end
 local p=input.Position
 if not p then return self:mousePosition() end
 return Math.guiPoint(Vector2.new(p.X,p.Y),game:GetService("GuiService"):GetInsetArea(Enum.ScreenInsets.None).Min)
end

function Controller:viewportOwnsInput(input)
 local player=game:GetService("Players").LocalPlayer
 local playerGui=player and player.PlayerGui
 if not playerGui or not playerGui.GetGuiObjectsAtPosition then return false end
 local p=self:inputPoint(input)
 local hits=playerGui:GetGuiObjectsAtPosition(p.X,p.Y)
 local first=hits[1]
 return first~=nil and self.view:isScene(p) and (first==self.view.viewport or first:IsDescendantOf(self.view.viewport)),first and first.Name
end

function Controller:beginCamera(input,point)
 if demoOwnsCursor() then return false end
 if self.cameraDrag and self.cameraDrag.button==input.UserInputType then return true end
 if not self.active or not self.scene or self.terrainStroke or self.paused or UIS:GetFocusedTextBox() or self.view:isModal() or not self.view:isScene(point or self:mousePosition()) then return false end
 local button=input.UserInputType
 if button~=Enum.UserInputType.MouseButton2 and button~=Enum.UserInputType.MouseButton3 then return false end
 if button==Enum.UserInputType.MouseButton2 then
  if self.placementCancelInput==input then return true end
  if self:cancelPlacementStage() then self.placementCancelInput=input;return true end
 end
 if self:gestureBlocksCamera() then return false end
 self:stopCamera()
 self.cameraDrag={button=button}
 self.cameraDelta=Vector2.zero
 UIS.MouseBehavior=Enum.MouseBehavior.LockCurrentPosition;UIS.MouseIconEnabled=false
 return true
end
function Controller:cameraAction(_,state,input)
 if state==Enum.UserInputState.End or state==Enum.UserInputState.Cancel then
  if self.placementCancelInput==input then self.placementCancelInput=nil;return Enum.ContextActionResult.Sink end
  if self.cameraDrag and self.cameraDrag.button==input.UserInputType then self:stopCamera();return Enum.ContextActionResult.Sink end
 elseif state==Enum.UserInputState.Begin then
  if self:beginCamera(input) then return Enum.ContextActionResult.Sink end
 elseif self.cameraDrag and self.cameraDrag.button==input.UserInputType then return Enum.ContextActionResult.Sink end
 return Enum.ContextActionResult.Pass
end
function Controller:traceClick(input,result,id,handle)
 if not Run:IsStudio() then return end
 local kind=input.UserInputType
 if kind~=Enum.UserInputType.MouseButton1 and kind~=Enum.UserInputType.MouseButton2
  and kind~=Enum.UserInputType.MouseButton3 and kind~=Enum.UserInputType.Touch then return end
 local entry=id and self.state:find(id)
 local target=if entry then string.format("%s [%s]",entry.name or entry.asset or entry.kind or "Tank start",id)
  elseif id then tostring(id) else ""
 local point=self:inputPoint(input)
 print(string.format("[World Editor click] %s / %s / %s at %.0f, %.0f%s%s",
  self.mode,tostring(kind),result,point.X,point.Y,
  if target~="" then " / "..target else "",if handle then " / handle "..tostring(handle) else ""))
end

function Controller:begin(input,processed,viewportPoint)
 local blocked=if self.paused then "paused" elseif UIS:GetFocusedTextBox() then "text field has focus"
  elseif self.view:isModal() then "editor dialog is open" else nil
 if blocked then self:traceClick(input,"Blocked: "..blocked);return end
 if input.UserInputType==Enum.UserInputType.MouseButton2 or input.UserInputType==Enum.UserInputType.MouseButton3 then
  local started=not processed and self:beginCamera(input,viewportPoint)
  self:traceClick(input,if started then "Camera drag" else "Camera drag blocked")
  return
 end
 if self.cameraDrag then self:traceClick(input,"Camera drag already active");return end
 local touch=input.UserInputType==Enum.UserInputType.Touch
 local mousePoint=viewportPoint or (if touch then self:inputPoint(input) else nil)
 local point,origin,direction,mouse=self:pointer(mousePoint,self.motionDraft~=nil)
 if not origin or not direction or not self.view:isScene(mouse) then self:traceClick(input,"Outside editable viewport");return end
 if (self.placingStart or self.placingMarker) and self.markerSupportBlocked and (touch or input.UserInputType==Enum.UserInputType.MouseButton1) then
  self:traceClick(input,"Placement blocked: no fitted support")
  self.view:message("No fitted support at the snapped point. Try nearer the center of the asset or turn off grid snapping.",true)
  return
 end
 if processed and not touch then return end
 if input.UserInputType~=Enum.UserInputType.MouseButton1 and not touch then return end
 if self.attaching then
  local id=self.scene:pick(origin,direction,mouse-self.view.viewport.AbsolutePosition,self.view.viewport.AbsoluteSize)
  self:traceClick(input,"Attachment target",id)
  local child=self.state:find(self.attaching)
  if child and id then self:lockAttachment(child,self.state:find(id)) end
  return
 end
 if self.motionDraft then self:traceClick(input,"Motion tool");if not self.motionDrag then self:motionInput(input,point,mouse) end;return end
 self:stopMotionPreview()
 if self.mode=="Terrain" then self:traceClick(input,self.brush.operation) end
 if self.mode=="Terrain" and self.brush.operation=="Tunnel" then self:tunnelClick(point);return end
 if self.mode=="Terrain" and self.brush.paintEntireWorld then
  local material=self.brush.operation
  local code=table.find(Heightfield.Paint,material)
  if point and code and not self.terrainStroke then
   self:perform(function()
    local settings=self.state.document.settings
    local width,depth=settings.width,settings.depth
    local field=settings.terrain or Heightfield.new(width,depth)
    local radius=Vector2.new(width,depth).Magnitude/2
    local dirty=Heightfield.paint(field,width,depth,Vector3.zero,radius,code,self.brush.traction[material],self.brush.speed[material])
    settings.terrain=field
    self.scene:syncTerrain(settings,dirty)
   end,"Painted the entire world "..material..". Undo restores the previous surface.")
  end
  return
 end
 if self.drawingShape then
  self:traceClick(input,"Drawing shape")
  self:beginShapePointer(point,input,mouse)
  return
 end
 if touch and self.mode=="Terrain" and self:markingBrush() and point and not self.terrainStroke then
  local settings=self.state.document.settings
  self.terrainStroke={before=self.state:snapshot(),field=settings.terrain or Heightfield.new(settings.width,settings.depth),
   elapsed=0,remainder={},touch=input}
  self:paintTerrain(point,.05)
  return
 end
 local touchHandle
 if touch then
  if self.gesture or self.terrainStroke then return end
  if self.placing or self.placingStart or self.placingMarker then
   self:traceClick(input,"Placement");self:place(point,origin,direction);return
  end
  if self.mode=="Terrain" then return end
  local pixel=mouse-self.view.viewport.AbsolutePosition
  local id,handle=self.scene:pick(origin,direction,pixel,self.view.viewport.AbsoluteSize)
  local selected=self:selected()
  if handle and not handle:match("^Snap") and selected and (Markers.isArenaZone(selected) or Document.isPrimitive(self.catalog.byPath[selected.asset])) then
   touchHandle=handle
  else
   self:traceClick(input,if id then "Picked" else "No object",id)
   if id then self.state:select(id);self:refresh() end
   return
  end
 end
 if self.mode=="Terrain" then
  if point and not self.terrainStroke and self.brush.operation~="None" then
   if self.brush.operation=="WorldPaint" and (UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift))
    and self:paintStraightLine(point) then return end
   local settings=self.state.document.settings
   if self.brush.operation=="Clear" and not settings.terrain then return end
   if self.brush.operation=="Water" then
    self:perform(function()
     settings.terrain=settings.terrain or Heightfield.new(settings.width,settings.depth)
     local dirty=Heightfield.fillWater(settings.terrain,settings.width,settings.depth,point,self.brush.depth)
     self.scene:syncTerrain(settings,dirty)
    end,"Water routed downhill and into connected low ground.")
    return
   end
   self.terrainStroke={before=self.state:snapshot(),field=settings.terrain or Heightfield.new(settings.width,settings.depth),remainder={},elapsed=0,elevation=point.Y-self.brush.depth,traction=self.brush.traction[self.brush.operation],speed=self.brush.speed[self.brush.operation]}
   self:paintTerrain(point,.05)
  end
  return
 end
 if self.placing or self.placingStart or self.placingMarker or self.drawingShape then self:traceClick(input,"Placement");self:place(point,origin,direction);return end
 local pixel=mouse-self.view.viewport.AbsolutePosition
 local painting=self.gesture
 if painting and painting.kind=="PaintSoundTrail" then
  painting.penDown=true
  self:paintSoundTrail(painting,self.state:find(painting.id),pixel,true)
  self.scene:sync(self.state.document,self.catalog,painting)
  return
 end
 local beforePaint
 if self.paintSoundItem then
  local hit=self.scene:soundSurface(origin,direction)
  if not hit then self.view:message("Start the stroke over a collision surface.");return end
  if #self.state.document.objects>=512 then self.view:message("Object limit: 512");return end
  beforePaint=self.state:snapshot()
  local item=self.paintSoundItem
  local id=self.state:add(item,{hit.X,0,hit.Z},item.size,self.assetScales[item.model],true)
  self.paintSoundId=id
  self.scene:sync(self.state.document,self.catalog)
 end
 if self.paintSoundId then
  local entry=self:selected()
  local record=entry and entry.id==self.paintSoundId and self.scene.models[entry.id]
  local brush=record and record.model:FindFirstChild("Geometry")
  if brush then
   local before=beforePaint or self.state:snapshot()
   self:clearContacts(entry.id)
   self.gesture={kind="PaintSoundTrail",id=entry.id,before=before,base=State.copy(entry),
    brushFrame=brush.CFrame,brushSize=brush.Size,penDown=true}
   if self.paintBucketEnabled then
    local points,reason=self.scene:fillSoundSurface(origin,direction,brush.Size)
    if points then
     for _,point in points do
      if not stampSound(self.gesture,entry,point) then reason="Fill exceeds one audio section at this brush size.";break end
     end
    end
    if self:finishGesture(reason~=nil) then self.view:message("Filled the connected collision surface.")
    elseif reason then self.view:message(reason) end
    return
   end
   self:paintSoundTrail(self.gesture,entry,pixel,true)
   self:refresh()
   self.view:message("Lift the pointer to move the camera. Choose Finish Painting or press Enter when done.")
   return
  end
 end
 local id,handle,choice,grabPoint
 if touchHandle then handle=touchHandle
 else id,handle,choice,grabPoint=self.scene:pick(origin,direction,pixel,self.view.viewport.AbsoluteSize) end
 self:traceClick(input,if id or handle then "Picked" else "No object",id,handle)
 if id then self.state:select(id);self:refresh() end
 if self.mode=="Select" then
  if not id then self.state.selection={};self:refresh() end
  return
 end
 local entry=self:selected()
 if Markers.isArenaZone(entry) then
  local kind
  if self.mode=="Move" then kind=handle or (id and "Move")
  elseif self.mode=="Rotate" and handle then kind=handle:gsub("%d+$","")
  elseif self.mode=="Resize" or self.mode=="Scale" then kind=handle end
  if kind then self:beginZoneTransform(entry,kind,origin,direction,if touch then input else nil);return end
 end
 if entry and (entry.slot or entry.kind) then
  local index=self.mode=="Resize" and handle and Math.resizeAxis(handle)
  local field=index and Markers.raceResizeField(entry,index)
  if field then
   local pivot=self.scene.anchors[handle].CFrame.Position
   local frame={position=entry.position,rotation={0,-entry.heading,0}}
   local start=Math.dragPoint(handle,frame,origin,direction,self.scene.camera.CFrame,pivot)
   if start then
    local basis=CFrame.Angles(0,-math.rad(entry.heading),0)
    local axes={basis.RightVector,basis.UpVector,-basis.LookVector}
    local size=Markers.checkpointSize(entry)
    self.gesture={kind="RaceMarkerResize",handle=handle,field=field,frame=frame,axis=axes[index],
     size=({size.X,size.Y,size.Z})[index],id=entry.id,before=self.state:snapshot(),base=State.copy(entry),start=start,pivot=pivot}
   end
   return
  end
  if self.mode=="Move" and handle=="MoveY" and Markers.canMoveGateVertically(entry) then
   local record=self.scene.spawnModels[entry.id]
   local pivot=self.scene.anchors.MoveY.CFrame.Position
   local frame={position={entry.position[1],record.height,entry.position[3]},rotation={0,-entry.heading,0}}
   local start=Math.dragPoint(handle,frame,origin,direction,self.scene.camera.CFrame,pivot)
   if start then
    self.gesture={kind="RaceMarkerMoveY",frame=frame,id=entry.id,before=self.state:snapshot(),
     base=State.copy(entry),start=start,pivot=pivot}
   end
   return
  end
  if self.mode=="Rotate" and handle=="Rotate" then
   local record=self.scene.spawnModels[entry.id]
   if not record then return end
   local pivot=Visual.measure(record.model).Position
   local start=Math.ground(origin,direction,pivot.Y)
   if start then
    self.gesture={kind="MarkerRotate",id=entry.id,before=self.state:snapshot(),base=State.copy(entry),start=start,pivot=pivot}
   else self.view:message("Orbit the camera slightly to face the rotation ring, then drag again.") end
   return
  end
  local start=Math.ground(origin,direction)
  if (id or handle) and start and (self.mode=="Move" or self.mode=="StartZones") then
   self.gesture={kind="StartMove",id=entry.id,before=self.state:snapshot(),base=State.copy(entry),
    start=grabPoint or start,axis=handle,surface=true}
  end
  return
 end
 if entry and handle and handle:match("^Snap[ABCD]$") then self:beginSnap(handle:sub(-1),entry,choice,pixel);return end
 if entry and (handle or (id and self.mode=="Move")) then
  local kind=handle or "Move"
  local before=self.state:snapshot()
  if entry.asset==Audio.Asset and self.followSoundSurface and (kind=="Move" or kind=="MoveX" or kind=="MoveZ") then
   self:clearContacts(entry.id)
   self.gesture={before=before,base=State.copy(entry),id=entry.id,kind="SoundSurfaceMove",startPixel=pixel}
   return
  end
  local primitive=Document.isPrimitive(self.catalog.byPath[entry.asset])
  local localMove=primitive and self.localMove and self.mode=="Move"
  local world=primitive and self.worldRotate and self.mode=="Rotate"
  local pivot=if Math.resizeAxis(kind) or (localMove and handle) then self.scene.anchors[kind].CFrame.Position
   elseif entry.shape and (kind:sub(1,6)=="Rotate" or kind=="Scale") then Snap.box(entry).position
   elseif kind:sub(1,6)=="Rotate" or ((entry.sound or primitive) and kind=="Scale") then Visual.measure(self.scene.models[entry.id].model).Position
   elseif entry.sound and kind=="Move" then grabPoint else nil
  local start=Math.dragPoint(kind,entry,origin,direction,self.scene.camera.CFrame,pivot,world,localMove)
  if not start then self.view:message("Orbit the camera slightly to face this rotation ring, then drag again.");return end
  self:clearContacts(entry.id)
  self.gesture={before=before,base=State.copy(entry),id=entry.id,start=start,kind=kind,pivot=pivot,world=world,localMove=localMove,primitive=primitive,touch=if touch then input else nil}
  if Math.resizeAxis(kind) then
   self.gesture.viewportSize=self.view.viewport.AbsoluteSize
   self.gesture.viewportPosition=self.view.viewport.AbsolutePosition
  end
 elseif not id and not handle then self.state.selection={};self:refresh() end
end
function Controller:key(input,processed)
 if input.KeyCode==Enum.KeyCode.Escape and self.soundPicker then self:stopCamera();releaseEditorCursor();self:closeSoundPicker();return end
 if input.KeyCode==Enum.KeyCode.Escape then
  self:stopCamera();releaseEditorCursor()
  if self.view:dismissPresentation() then return end
 end
 if self.paused or processed or UIS:GetFocusedTextBox() or self.view:isModal() then return end
 if self.gesture and input.KeyCode~=Enum.KeyCode.Escape then
  if self.gesture.kind=="PaintSoundTrail" then
   if input.KeyCode==Enum.KeyCode.Return or input.KeyCode==Enum.KeyCode.KeypadEnter then self:finishGesture(false) end
  end
  return
 end
 local control=UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl) or UIS:IsKeyDown(Enum.KeyCode.LeftMeta) or UIS:IsKeyDown(Enum.KeyCode.RightMeta)
 local shift=UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift)
 if input.KeyCode==Enum.KeyCode.Escape then self:cancel();self:refresh()
 elseif control and input.KeyCode==Enum.KeyCode.Z then self:history(shift)
 elseif control and input.KeyCode==Enum.KeyCode.Y then self:history(true)
 elseif self.placing and (input.KeyCode==Enum.KeyCode.LeftBracket or input.KeyCode==Enum.KeyCode.RightBracket) then
  local delta=if input.KeyCode==Enum.KeyCode.RightBracket then 15 else -15
  if self.placementSource then self.placementYawOffset=(self.placementYawOffset+delta)%360
  else
   local properties=self:placementPropertiesFor(self.placing)
   properties.yaw=(properties.yaw+delta)%360
  end
  self.placementCache=nil
  self:showPlacementSettings()
 elseif control and input.KeyCode==Enum.KeyCode.D then self:duplicateSelection()
 elseif input.KeyCode==Enum.KeyCode.Delete or input.KeyCode==Enum.KeyCode.Backspace then self:deleteSelection()
 elseif input.KeyCode==Enum.KeyCode.One then self:setMode("Move") elseif input.KeyCode==Enum.KeyCode.Two then self:setMode("Rotate")
 elseif input.KeyCode==Enum.KeyCode.Three then self:setMode("Scale")
 elseif input.KeyCode==Enum.KeyCode.Four then self:setEdgeSnap(not self.edgeSnap)
 elseif input.KeyCode==Enum.KeyCode.G then self.state.snap=not self.state.snap;self:updateGrid()
 elseif input.KeyCode==Enum.KeyCode.F then self:focusSelected()
 elseif input.KeyCode==Enum.KeyCode.Home then self:frameWorld() end
end
function Controller:step(dt)
 if demoOwnsCursor() or self.view:isModal() then self:stopCamera();return end
 if self.cameraDrag and not UIS:IsMouseButtonPressed(self.cameraDrag.button) then self:stopCamera() end
 if not self.cameraDrag then releaseEditorCursor() end
 local scene=self.scene;if not scene then return end
 local preview=self.motionPreview
 if preview then
  preview.time+=dt
  local pose=previewPose(preview,preview.time)
  preview.model:PivotTo(pose)
  for _,child in preview.children do
   child.model:PivotTo(Attachment.follow(pose,preview.pivot,previewPose(child,preview.time)))
  end
 end
 local touch=(self.terrainStroke and self.terrainStroke.touch) or (self.gesture and self.gesture.touch)
 local mouse=if touch then self:inputPoint(touch) else self:mousePosition()
 local pixel=mouse-self.view.viewport.AbsolutePosition
 local overScene=self.view:isScene(mouse)
 local drawing=self.drawingShape
 if drawing and drawing.kind=="Rectangle" and #drawing.points==1 then
  local input=drawing.pointer and drawing.pointer.input
  local drawMouse=if input and input.UserInputType==Enum.UserInputType.Touch then self:inputPoint(input) else mouse
  local point=self.view:isScene(drawMouse) and self:pointer(drawMouse)
  local first=drawing.points[1]
  local x=point and (if drawing.paint then point.X else self.state:snapValue(point.X))
  local z=point and (if drawing.paint then point.Z else self.state:snapValue(point.Z))
  if drawing.previewX~=x or drawing.previewZ~=z then
   drawing.previewX,drawing.previewZ=x,z
   scene:shapeOutline(if x and z then {first,{x,first[2]},{x,z},{first[1],z},first} else {first},drawing.height)
  end
 end
 scene.sourcePixel=if overScene then pixel else nil
 local gesture=self.gesture
 if gesture and gesture.kind=="PaintSoundTrail" and gesture.penDown and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
  self:liftPaintPointer()
 end
 if gesture and Math.resizeAxis(gesture.kind) then
  if gesture.viewportSize~=self.view.viewport.AbsoluteSize or gesture.viewportPosition~=self.view.viewport.AbsolutePosition then
   self:finishGesture(true)
   return
  end
  if not overScene then gesture.leftViewport=true end
  if not gesture.touch and gesture.leftViewport and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
   -- Studio can swallow the mouse-up when the cursor leaves its window.
   self:finishGesture(false)
   return
  end
  if not overScene then return end
 end
 if self.cameraDrag then
  UIS.MouseBehavior=Enum.MouseBehavior.LockCurrentPosition
  local delta=self.cameraDelta*self.cameraSensitivity;self.cameraDelta=Vector2.zero
  if self.cameraDrag.button==Enum.UserInputType.MouseButton3 then
   self.focus+=Math.cameraPan(scene.camera.CFrame,self.view.viewport.AbsoluteSize,delta,self.distance,scene.camera.FieldOfView)
   self.focus=Vector3.new(self.focus.X,math.max(0,self.focus.Y),self.focus.Z)
  else self.yaw-=delta.X*.006;self.pitch+=delta.Y*.004 end
 end
 if not self.paused and not self.windowUnfocused and not self.closeSpecificTank and not UIS:GetFocusedTextBox()
  and not self:gestureBlocksCamera() and not self.terrainStroke then
  -- Navigation uses held keys because Roblox can process the key-down event first.
  local forward=(if UIS:IsKeyDown(Enum.KeyCode.W) then 1 else 0)-(if UIS:IsKeyDown(Enum.KeyCode.S) then 1 else 0)
  local right=(if UIS:IsKeyDown(Enum.KeyCode.D) then 1 else 0)-(if UIS:IsKeyDown(Enum.KeyCode.A) then 1 else 0)
  if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl) or UIS:IsKeyDown(Enum.KeyCode.LeftMeta) or UIS:IsKeyDown(Enum.KeyCode.RightMeta) then forward=0;right=0 end
  local vertical=(if UIS:IsKeyDown(Enum.KeyCode.E) then 1 else 0)-(if UIS:IsKeyDown(Enum.KeyCode.Q) then 1 else 0)
  local boost=if UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift) then 2.5 else 1
  local travel=self.distance*math.min(dt,.1)*.6*boost
  self.focus+=(Vector3.new(-math.sin(self.yaw),0,-math.cos(self.yaw))*forward+Vector3.new(math.cos(self.yaw),0,-math.sin(self.yaw))*right+Vector3.new(0,vertical,0))*travel
  self.focus=Vector3.new(self.focus.X,math.max(0,self.focus.Y),self.focus.Z)
 end
 self:updateCamera()
 if next(scene.soundMarkers) then scene:updateSoundMarkers() end
 if next(scene.markerBadges) then scene:updateMarkerLabels() end
 local point,origin,direction=self:pointer(mouse)
 if self.mode=="Terrain" then
  local brushPoint=if not self.cameraDrag and not self.paused and self.view:isScene(mouse) then point else nil
  if self.brush.operation=="Tunnel" then
   scene:brushFootprint(nil)
   if self.tunnelStart then scene:drawMotion(if brushPoint then {self.tunnelStart,brushPoint} else {self.tunnelStart},false,nil) end
   return
  end
  scene:brushFootprint(if self.brush.operation=="None" or self.brush.paintEntireWorld then nil else brushPoint,if self:markingBrush() then self.brush.paintRadius else self.brush.radius)
  local stroke=self.terrainStroke
  if stroke and brushPoint then
   if self:markingBrush() and brushPoint==stroke.previous then return end
   stroke.elapsed+=math.min(dt,.1)
   if stroke.elapsed>=.05 then self:paintTerrain(brushPoint,stroke.elapsed);stroke.elapsed=0 end
  elseif stroke then stroke.previous=nil;stroke.elapsed=0 end
  return
 end
 if self.placingMarker and point and self.view:isScene(mouse) then
  local marker=Markers.new(self.placingMarker,"preview",self.state:snapValue(point.X),self.state:snapValue(point.Z))
  for key,value in self.markerPlacementProperties or {} do Markers.set(marker,key,value) end
  marker.properties.elevation=self.placementElevation
  scene:startPreview(marker,true)
 elseif self.placingStart and point and self.view:isScene(mouse) then
  local used={};for _,p in self.state.document.spawns do used[p.slot]=true end
  local slot=1;while used[slot] do slot+=1 end
  local spawn={id="start_"..slot,slot=slot,position={self.state:snapValue(point.X),0,self.state:snapValue(point.Z)},heading=0,elevation=self.placementElevation}
  local draft=State.copy(self.state.document);table.insert(draft.spawns,spawn)
  local valid,reason=pcall(Document.export,draft,self.catalog)
  scene:startPreview(spawn,valid);self.view:message(if valid then "Click to place player "..slot.." starting area • three tanks" else tostring(reason))
 else scene:startPreview(nil) end
 if self.gesture then
  local g=self.gesture;local entry=self.state:find(g.id)
  self.snapPreview=nil
  if g.kind=="StartMove" then
   if g.surface and overScene and origin and direction then
    self:moveSurfaceMarker(entry,g,point,origin,direction)
   elseif not g.surface and point then
    entry.position={if g.axis=="MoveZ" then g.base.position[1] else self.state:snapValue(g.base.position[1]+point.X-g.start.X),0,
     if g.axis=="MoveX" then g.base.position[3] else self.state:snapValue(g.base.position[3]+point.Z-g.start.Z)}
   end
  elseif g.kind=="RaceMarkerMoveY" then
   if overScene and origin and direction then
    local point=Math.dragPoint("MoveY",g.frame,origin,direction,scene.camera.CFrame,g.pivot)
    if point then
     local delta=point.Y-g.start.Y
     local field=Markers.types[entry.kind].fields.elevation
     local elevation=math.clamp(self.state:snapValue(g.frame.position[2]+delta),field.min,field.max)
     entry.properties.elevation=if math.abs(delta)<.001 then g.base.properties.elevation else elevation
    end
   end
  elseif g.kind=="ZoneTransform" then
   if overScene and origin and direction then self:transformZone(entry,g,origin,direction) end
  elseif g.kind=="RaceMarkerResize" then
   if overScene and origin and direction then self:resizeRaceMarker(entry,g,origin,direction) end
  elseif g.kind=="MarkerRotate" then
   if overScene then self:rotateMarker(entry,g,origin,direction) end
  elseif g.kind=="PaintSoundTrail" then
   if g.penDown then self:paintSoundTrail(g,entry,pixel,overScene) end
  elseif g.kind=="SoundSurfaceMove" then
   if overScene and origin and direction and (g.surfaceMoved or (pixel-g.startPixel).Magnitude>4) then
    local hit=scene:soundSurface(origin,direction)
    if hit then
     local candidate=table.clone(entry)
     candidate.position={hit.X,hit.Y,hit.Z}
     local valid,reason=pcall(Document.checkEntry,self.state.document,self.catalog,candidate)
     if valid then entry.position=candidate.position;g.surfaceMoved=true end
     self.view:message(if valid then "Following collision surface." else tostring(reason))
    else self.view:message("Move the pointer over a collision surface to continue.") end
   end
  elseif g.kind=="Snap" then
   copyPose(entry,g.base)
   if not g.startPixel or (pixel-g.startPixel).Magnitude>4 then g.moved=true end
   local aiming=(not g.clickPin or g.moved) and origin and direction and self.view:isScene(mouse)
   if not aiming then scene:clearEdgeTargets() end
   local target=if aiming then scene:snapTarget(origin,direction,g.id,g.target,pixel) else nil
   if not target and aiming then
    -- Away from surfaces, drag in a screen-facing plane through the grabbed end.
    local n=scene.camera.CFrame.LookVector
    local d=direction.X*n.X+direction.Y*n.Y+direction.Z*n.Z
    local offset=g.startPoint-origin
    local t=if math.abs(d)>.00001 then (offset.X*n.X+offset.Y*n.Y+offset.Z*n.Z)/d else -1
    if t>0 then
     local p=origin+direction*t
     target={point={p.X,p.Y,p.Z},normal={0,1,0},kind="position"}
    end
   end
   g.target=target
   if target then
    local ok,pose=pcall(function()
     if g.pin then
      local fitted=Snap.fit(g.base,g.endpoint,target,g.pin,self.fitMode,self:snapProfile(entry),g.edgeIndex,g.edgeFraction)
      fitted.asset=entry.asset
      self:checkResizeSize(fitted)
      return fitted
     end
     return Snap.anchor(State.copy(g.base),Snap.pin(g.endpoint,target,g.side,g.edgeIndex,g.edgeFraction),self:snapProfile(entry))
    end)
    if ok then copyPose(entry,pose) end
    local valid,reason=pcall(Document.checkEntry,self.state.document,self.catalog,entry)
    self.snapPreview={endpoint=g.endpoint,target=target,valid=ok and valid,side=g.side}
    self.view:message(if not ok then tostring(pose) elseif not valid then tostring(reason) else "Release to hold this side • "..target.kind.." • "..(self.fitMode or "Scale"))
   end
  else
   local drag=Math.dragPoint(g.kind,g.base,origin,direction,scene.camera.CFrame,g.pivot,g.world,g.localMove)
   if drag then
    local transform=Math.transform(g.base,g.kind,g.start,drag,self.state.snap,self.state.grid,g.pivot,g.world,g.localMove,g.primitive)
    if Math.resizeAxis(g.kind) or (g.kind=="Scale" and transform.stretch) then
     local candidate=table.clone(entry)
     copyPose(candidate,transform)
     local valid,err=pcall(function()
      self:checkResizeSize(candidate)
      Document.checkEntry(self.state.document,self.catalog,candidate)
     end)
     if not valid then self.view:message(tostring(err));return end
    end
    copyPose(entry,transform)
   end
  end
  scene:sync(self.state.document,self.catalog,g)
  scene:snapFeedback(self.snapPreview and self.snapPreview.target,not self.snapPreview or self.snapPreview.valid)
 end
 if self.placing then
  if point and overScene and not self.cameraDrag then
   local old=self.placementPoint
   if not old or (old-point).Magnitude>.005 then self.placementPoint=point end
  end
  local cursor=self.placementPoint
  if cursor and (not self.placementSource or self.placementPivot) and self.placementCache~=cursor then
   self.placementCache=cursor
   local entries,problem=self:placementPlan(cursor)
   local ok,reason=pcall(self.checkPlacement,self,entries)
   local visual,visualError=scene:placementGhosts(entries,self.placing,ok and not problem,self.placementSource~=nil)
   local pivot=self.placementPivot
   local anchor=self.placementAnchor
   local locked=if pivot then pivot.point elseif anchor and anchor.snapped then anchor.point else nil
   scene:snapFeedback(locked and {point={locked.X,locked.Y,locked.Z}},ok and not problem)
   local hint=if pivot then "Click to place at the locked pivot. Right-click cancels."
    elseif anchor then string.format("%d assets · Click to place line. Right-click cancels.",#entries)
    elseif self.placementSettings.mode=="Continuous Line" then "Click to start the line. Shift bypasses snapping."
    else "Click to place. Use [ and ] to rotate."
   self.view:message(problem or (if not visual then tostring(visualError) elseif not ok then tostring(reason) else hint),problem~=nil or not ok or not visual)
  end
 end
 local selected=self:selected();self:updateSnap()
 if self.gesture and selected then
  local valid=if self.gesture.kind=="RaceMarkerResize" or self.gesture.kind=="RaceMarkerMoveY" or self.gesture.kind=="ZoneTransform" then true else pcall(Document.checkEntry,self.state.document,self.catalog,selected)
  for _,p in scene.wire do p.Color=if valid then Color3.fromRGB(255,209,91) else Color3.fromRGB(245,90,75) end
 end
end
function Controller:export()
 local document=State.copy(self.gameContexts:global())
 document.id=self.view.worldId.Text;document.name=self.view.name.Text
 local ok,result=pcall(function() return Http:JSONEncode(Document.export(document,self.catalog)) end)
 if not ok then self.view.json.Text="Export blocked: "..tostring(result);return end
 self.gameContexts:global().id=document.id;self.gameContexts:global().name=document.name
 self.view.json.Text=result;self.view.json:CaptureFocus();self.view.json.SelectionStart=1;self.view.json.CursorPosition=(utf8.len(result) or #result)+1
 self.view:message("JSON export is optional. Use My Worlds / Save & Play to save and launch directly in the game.")
end
function Controller:refreshArenaPermissions()
 local request=self.context.worldRequest
 local check={}
 self.arenaPermissionCheck=check
 self.view:setArenaDeveloper(false)
 if not request then arenaTrace("permissions unavailable: no world transport");return end
 local function refresh(attempt)
  if not self.active or self.arenaPermissionCheck~=check then return end
  arenaTrace("requesting ArenaPermissions","attempt",attempt)
  local ok,response=pcall(request,"ArenaPermissions")
  if not self.active or self.arenaPermissionCheck~=check then return end
  local valid=ok and type(response)=="table" and response.ok==true and type(response.developer)=="boolean"
  local developer=valid and response.developer==true
  local detail=if valid then "decision received" elseif ok and type(response)=="table" then response.message or "missing developer capability"
   elseif ok then "missing response" else tostring(response)
  arenaTrace("permissions response","valid",valid,"developer",developer,"detail",detail)
  self.view:setArenaDeveloper(developer)
  self:updateDeleteWorldAction()
  arenaTrace("current menu rendered","Games visible",self.view.gamesMenu.Visible,"editor visible",self.frame.Visible)
  if not valid and attempt<3 then task.delay(attempt,function() refresh(attempt+1) end) end
 end
 task.spawn(function() refresh(1) end)
end

function Controller:enter(playtest)
 assert(self.context.session.mode=="Menu","Leave battle before editing")
 self.context.gameplay:setActive(false)
 self:loadSounds()
 releaseEditorCursor()
 -- A Menu acknowledgement means the battlefield has already been left, even
 -- when the player used its menu button instead of the test HUD's Return action.
 local dialog=self.view.arenaDialog
 if playtest then
  local focused=UIS:GetFocusedTextBox()
  if focused then
   local chat=game:GetService("TextChatService")
   local bar=chat and chat.FindFirstChildOfClass and chat:FindFirstChildOfClass("ChatInputBarConfiguration")
   if not bar or bar.TextBox~=focused then focused:ReleaseFocus() end
  end
 end
 self.view:resetPresentation()
 self.library:hide()
 self:closeSoundPicker()
 if dialog.testing or dialog.hud or (playtest and dialog.frame.Visible) then
  dialog:hide(true)
 end
 local replacing=playtest and playtest.document
  and not (self.gameContexts:global().id==playtest.document.id and self.library.revisions[playtest.document.id]==playtest.revision)
 local retainCamera=playtest and (playtest.arenaTest or playtest.document) and not replacing and self.focus~=nil
 if replacing then
  local draft=Document.numberStarts(State.copy(playtest.document))
  self.state=State.new(draft);self.state.snap=false
  self.gameContexts:reset()
  self.library.revisions[draft.id]=playtest.revision
  self.library.saved[draft.id]=State.copy(playtest.document)
 end
 self.active=true;self.gameContexts:display();self.paused=false;self.windowUnfocused=false;self.frame.Visible=true;self.view:setJsonOpen(false)
 self.view:layout()
 self.catalogError=nil
 self:refreshArenaPermissions()
 game:GetService("GuiService").SelectedObject=nil
 local function openScene()
  local loaded,reason=self:loadCatalog()
  if not loaded then
   if reason then
    self.catalogError="Catalog could not be read: "..reason
    self.view:message(self.catalogError,true)
   end
   return false
  end
  self.scene=Scene.new(self.view.viewport,self.context.editorAssets,self.state.document)
  if not retainCamera then self:frameWorld() end
  self:updateCamera();self:refresh();self:updateGrid();self:setMode(self.mode)
  if playtest and playtest.openPlayground and self.state.document.id~="playground" then
   self.library:open(self.gameContexts:global(),"playground")
  end
  return true
 end
 if not self.context.editorAssets and self.context.worldRequest then
  local request={}
  self.catalogRequest=request
  task.spawn(function()
   local ok,response=pcall(self.context.worldRequest,"EditorAssets")
   if self.catalogRequest~=request or not self.active then return end
   local result=if ok and type(response)=="table" then response else nil
   if not (result and result.ok) then
    self.catalogError=(result and result.message) or "Asset library unavailable. Reopen the editor to retry."
    self.view:message(self.catalogError,true)
   end
  end)
 end
 local function connect(event,fn) table.insert(self.runtime,event:Connect(fn)) end
 Actions:BindActionAtPriority("BattleWorksEditorCamera",function(...)return self:cameraAction(...)end,false,3000,Enum.UserInputType.MouseButton2,Enum.UserInputType.MouseButton3)
 -- Viewport-local delivery also works when UI marks the global event processed.
 local handled=setmetatable({},{__mode="k"})
 local function beginPointer(input,processed,viewportLocal)
  if not self.active or not self.scene or handled[input] then return end
  local kind=input.UserInputType
  local mouse=kind==Enum.UserInputType.MouseButton1 or kind==Enum.UserInputType.MouseButton2 or kind==Enum.UserInputType.MouseButton3
  if processed and mouse and not viewportLocal then
   local ownsInput,guiName=self:viewportOwnsInput(input)
   if not ownsInput then
    self:traceClick(input,if guiName then "UI hit: "..guiName else "Input handled before reaching the viewport")
    return
   end
  end
  handled[input]=true
  self:begin(input,processed and not mouse,if mouse then self:inputPoint(input) else nil)
 end
 connect(self.view.viewport.InputBegan,function(input)
  if self.closeSpecificTank then return end
  if demoOwnsCursor() then return end
  if input.UserInputType==Enum.UserInputType.MouseButton1 then beginPointer(input,false,true)
  else self:beginCamera(input,self:inputPoint(input)) end
 end)
 connect(UIS.InputBegan,function(input,processed)
  if self.closeSpecificTank then return end
  if demoOwnsCursor() then return end
  if input.UserInputType==Enum.UserInputType.Keyboard then self:key(input,processed) else beginPointer(input,processed) end
 end)
 connect(UIS.InputEnded,function(input)
  handled[input]=nil
  if self.placementCancelInput==input then self.placementCancelInput=nil end
  if self.terrainStroke and self.terrainStroke.touch==input then self:finishTerrain(false);return end
  if self.gesture and self.gesture.touch==input then self:finishGesture(false);return end
  if self:endShapePointer(input) then return end
  if self.motionDrag and (self.motionDrag.input==input or input.UserInputType==Enum.UserInputType.MouseButton1) then
   local drag=self.motionDrag;self.motionDrag=nil
   if drag.canClose and not drag.moved and self.motionDraft then
    local points=self.motionDraft.points
    table.insert(points,State.copy(points[1]));self.motionPoint=#points
    self:drawMotion()
   end
   return
  end
  if self.cameraDrag and self.cameraDrag.button==input.UserInputType then self:stopCamera() end
  if input.UserInputType==Enum.UserInputType.MouseButton1 then
   self.catalogDrag=nil
   if self:liftPaintPointer() then return end
   if self.cameraDrag then self.paletteDrag=nil;return end
   if self.paused then self:cancel();return end
   if self.paletteDrag then
    local point,origin,direction,mouse=self:pointer()
    local start,catalogDrop=self.paletteDrag,self.catalogDrop
    self.paletteDrag=nil;self.catalogDrop=nil
    if point and (mouse-start).Magnitude>6 and self.view:isScene(mouse) then
     self:place(point,origin,direction)
    elseif catalogDrop then
     self:cancel()
     self:refresh()
    end
   elseif self.terrainStroke then self:finishTerrain(false)
   elseif self.gesture then self:finishGesture(false) end
  end
 end)
 connect(UIS.InputChanged,function(input)
  if demoOwnsCursor() then return end
  if self.catalogDrag and input.UserInputType==Enum.UserInputType.MouseMovement then
   local drag=self.catalogDrag
   local mouse=self:mousePosition()
   if (mouse-drag.position).Magnitude>6 and self.view:isScene(mouse) then
    self:choose(drag.item)
    if self.placing then self.paletteDrag=drag.position;self.catalogDrop=true end
   end
  end
  if self.motionDrag and (input==self.motionDrag.input or input.UserInputType==Enum.UserInputType.MouseMovement) then
   local pointer=if input.UserInputType==Enum.UserInputType.Touch then Math.guiPoint(Vector2.new(input.Position.X,input.Position.Y),game:GetService("GuiService"):GetInsetArea(Enum.ScreenInsets.None).Min) else self:mousePosition()
   self:moveMotionPoint(pointer)
  end
  if self.cameraDrag and input.UserInputType==Enum.UserInputType.MouseMovement then
   self.cameraDelta+=Vector2.new(input.Delta.X,input.Delta.Y)
  end
  if input.UserInputType==Enum.UserInputType.MouseWheel and not UIS:GetFocusedTextBox() and not self.view:isModal() and self.view:isScene(self:mousePosition()) then self:zoom(input.Position.Z) end
 end)
 connect(UIS.WindowFocusReleased,function()
  self.windowUnfocused=true;self:stopCamera()
  if not self:liftPaintPointer() then self:cancel();self:refresh() end
 end)
 connect(UIS.WindowFocused,function() self.windowUnfocused=false end)
 connect(UIS.TextBoxFocused,function() self:stopCamera() end)
 local gui=game:GetService("GuiService")
 connect(gui.MenuOpened,function() self.paused=true;self:cancel() end)
 connect(gui.MenuClosed,function() self.paused=false end)
 local retryIn,loadingTime=0,0
 connect(Run.RenderStepped,function(dt)
  if self.scene then self:step(dt);return end
  if self.catalogError then return end
  if loadingTime<60 and loadingTime+dt>=60 then
   self.view:message("Still waiting for the asset library. Check the server output for catalog errors.")
  end
  loadingTime+=dt
  retryIn-=dt
  if retryIn>0 then return end
  retryIn=.25
  if openScene() then self.view:message("Asset library ready.") end
 end)
 -- Bind viewport controls before restoring the scene so a preview refresh
 -- cannot leave a visible editor without its input handlers.
 if not openScene() and not self.catalogError then self.view:message("Loading the asset library…") end
end
function Controller:confirmLeave(proceed)
 local dialog=self.view.arenaDialog
 local workspace=dialog.modeWorkspace
 if workspace and (workspace:dirty() or dialog.busy) then
  workspace:confirm(function() dialog:hide(true);self:confirmLeave(proceed) end)
  return
 end
 local focused=UIS:GetFocusedTextBox()
 if focused then focused:ReleaseFocus() end
 self:cancel()
 local document=self.gameContexts:global()
 local saved=self.library.saved[document.id] or self.gameContexts.globalState.saved
 if self.library:isAutosaved(document.id) then
  self.library:flush(function(ok)
   if ok then proceed()
   elseif self.active then self.view:confirmExit(proceed,"Save failed. You can leave and keep this draft for this session.","Leave Editor") end
  end)
 elseif not State.equal(document,saved) or self.library:hasUnsavedGames() then
  self.view:confirmExit(proceed)
 else proceed() end
end
function Controller:exit()
 local gui=game:GetService("GuiService")
 local testFrame=self.view.arenaDialog.frame
 local function ownsFocus(control)
  return control and (control:IsDescendantOf(self.frame) or control:IsDescendantOf(testFrame))
 end
 local focused=UIS:GetFocusedTextBox()
 if ownsFocus(focused) then focused:ReleaseFocus() end
 if ownsFocus(gui.SelectedObject) then gui.SelectedObject=nil end
 if self.closeSpecificTank then self.closeSpecificTank() end
 self.arenaPermissionCheck=nil
 self.catalogRequest=nil
 if not self.view.arenaDialog.testing then self.view.arenaDialog:hide(true) end
 self.view:resetPresentation()
 self:closeSoundPicker()
 self.library:hide()
 self.view:closeZoneGuide(false);self:cancel();self.active=false;self.frame.Visible=false
 Actions:UnbindAction("BattleWorksEditorCamera")
 for _,connection in self.runtime do connection:Disconnect() end;self.runtime={}
 if self.scene then self.scene:destroy();self.scene=nil end
end
function Controller:moveFocus() game:GetService("GuiService").SelectedObject=self.view.fileMenu end
function Controller:activateSelected() self:confirmLeave(self.context.home) end
function Controller:destroy() self.view.arenaDialog:hide(true);self:exit();self.library:destroy();self.view:destroy() end
return Controller
