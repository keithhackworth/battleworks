-- Reuse numeric CFrame fixtures. No native viewport pixels/input dispatch claims.
local oldIndex=mt.__index
mt.__index=function(f,key)
 if key=="VectorToWorldSpace" then return function(self,v)return rotate(self.m,v)end end
 if key=="ToObjectSpace" then return function(self,other)
  return CFrame.fromMatrix(self:PointToObjectSpace(other.Position),self:VectorToObjectSpace(other.RightVector),
   self:VectorToObjectSpace(other.UpVector),self:VectorToObjectSpace(other.LookVector)*-1)
 end end
 if key=="VectorToObjectSpace" or key=="PointToObjectSpace" then return function(self,v)
  if key=="PointToObjectSpace" then v=v-self.p end
  local m=self.m
  return Vector3.new(m[1]*v.X+m[4]*v.Y+m[7]*v.Z,m[2]*v.X+m[5]*v.Y+m[8]*v.Z,m[3]*v.X+m[6]*v.Y+m[9]*v.Z)
 end end
 return oldIndex(f,key)
end
local State=require("WorldEditorState")
local Document=require("WorldEditorDocument")
local baseFactory=Instance.new
local runtimeInstances={}
local function isGui(class) return class=="Frame" or class=="TextButton" or class=="TextLabel" or class=="TextBox" or class=="ScrollingFrame" or class=="ViewportFrame" end
Instance.new=function(class)
 local p=baseFactory(class);p.children={};p.scale=1;p.pivot=CFrame.new();p.baseSize=Vector3.new(4,12,4)
 if class=="Camera" then p.CFrame=CFrame.new() end
 function p:IsA(kind) return kind==class or (kind=="BasePart" and class=="Part") or (kind=="GuiObject" and isGui(class)) or (kind=="LuaSourceContainer" and class=="Script") end
 function p:GetChildren() local out={};for _,child in self.children do if not child.destroyed and child.Parent==self then table.insert(out,child)end end;return out end
 function p:FindFirstChild(name)for _,child in self:GetChildren()do if child.Name==name then return child end end end
 function p:GetDescendants()local out={};local function visit(parent)for _,child in parent:GetChildren()do table.insert(out,child);visit(child)end end;visit(self);return out end
 function p:Destroy()self.Destroying:Fire();for _,child in self:GetChildren()do child:Destroy()end;self.destroyed=true;self.Parent=nil end
 function p:GetScale()return self.scale end
 function p:ScaleTo(n)self.scale=n end
 function p:GetPivot()return self.pivot end
 function p:PivotTo(cf)self.pivot=cf end
 function p:GetBoundingBox()return self.pivot*CFrame.new(3*self.scale,6*self.scale,-2*self.scale),self.baseSize*self.scale end
 function p:Clone()
  local copy=Instance.new(class);copy.Name=self.Name;copy.scale=self.scale;copy.baseSize=self.baseSize
  for _,child in self:GetChildren()do local cloned=child:Clone();cloned.Parent=copy end
  return copy
 end
 function p:CaptureFocus()UIS.focusedTextBox=self end
 function p:ReleaseFocus()if UIS.focusedTextBox==self then UIS.focusedTextBox=nil end end
 function p:IsDescendantOf(ancestor)
  local parent=self.Parent
  while parent do
   if parent==ancestor then return true end
   parent=parent.Parent
  end
  return false
 end
 setmetatable(p,{__newindex=function(self,key,value)rawset(self,key,value);if key=="Parent" and value then table.insert(value.children,self)end end})
 table.insert(runtimeInstances,p);return p
end
local function node(class,name,parent)local p=Instance.new(class);p.Name=name;p.Parent=parent;return p end
local source=Instance.new("Folder");source.Name="BattleWorksAssets"
-- Match Rojo's Folder-bundle mount: logical Trees/Oak is physically below assets/.
local bundle=node("Folder","assets",source)
local trees=node("Folder","Trees",bundle)
local bundleIndex=node("StringValue","__BattleWorksAssetIndex",source);bundleIndex.Value="source-index"
local oak=node("Model","Oak",trees);local sourcePart=node("Part","Trunk",oak);sourcePart.Anchored=false
local sourceScript=node("Script","MustNotExecute",oak)
local storage=Instance.new("Folder");source.Parent=storage
local a={id="asset.oak",name="Oak",model="Trees/Oak",defaultScale=1,solid=true,destructible=true,hp=150,collider={widthFraction=.3,depthFraction=.3,heightFraction=.5}}
local missing=State.copy(a);missing.id="asset.absent";missing.model="Trees/Missing"
local published,lastExport,importedDocument
local guidSequence=0
local http={JSONDecode=function(_,raw)
 if raw=="source-index" then return {version=1,paths={["Trees/Oak"]="assets/Trees/Oak"}} end
 if raw=="hidden_assets" then return {"Trees/Missing"} end
 if raw=="reference_envelope" then
  local global=State.copy(importedDocument)
  global.id="reference_import"
  return {authoringVersion=1,global=global,games={
   {id="combat_reference",name="Combat reference",definition={formats={"one_vs_one"}}},
   {id="route_reference",name="Route reference"},
  }}
 end
 if raw=="backup_json" then return State.copy(importedDocument) end
 if raw=="malformed_json" then error("Invalid JSON") end
 return State.copy(if raw=="catalog" then published else {a,missing})
end,JSONEncode=function(_,value)
 if value.schemaVersion then lastExport=State.copy(value);return "{\"schemaVersion\":2}" end
 published=State.copy(value);return "catalog"
end,GenerateGUID=function()guidSequence+=1;return string.format("11111111-1111-1111-1111-%012d",guidSequence) end}
local replicated=Instance.new("Folder")
local indexService=game.GetService
game.GetService=function(self,name)if name=="HttpService" then return http end;return indexService(self,name)end
local config=node("Folder","BattleWorksStudio",storage)
local metadata=node("StringValue","EditorAssetCatalog",config);metadata.Value="source"
local hidden=node("StringValue","HiddenEditorAssets",config);hidden.Value="hidden_assets"
local library=require("EditorAssetCatalog").publish(storage,replicated,metadata,http)
game.GetService=indexService
check(library.Parent==replicated and library:GetAttribute("Ready"),"catalog published once as a replicated library")
check(published[1].available and not published[2].available and published[1].size[2]==12,"only actual native templates are available; dimensions measured from source")
check(published[2].hidden and not published[1].hidden,"server publishes configured visibility alongside existing catalog entries")
check(oak.Parent==trees and trees.Parent==bundle,"bundle geometry stays in its original source hierarchy while templates are published")
local template=library:FindFirstChild("Templates"):FindFirstChild("Trees"):FindFirstChild("Oak")
check(template and not template:FindFirstChild("MustNotExecute") and not template:FindFirstChild("Trunk").CanCollide and not template:FindFirstChild("Trunk").CanQuery,"published templates strip executable content and all physical participation")
check(not sourcePart.Anchored and not sourceScript.destroyed,"source gameplay templates are unchanged")
do
 local catalog=require("EditorAssetCatalog")
 local service=game.GetService
 local oldCreator,oldType=game.CreatorId,game.CreatorType
 game.CreatorId=42;game.CreatorType={Name="User"}
 local remote=node("Model","Cloud bridge")
 local visual=node("Part","Deck",remote);visual.ClassName="Part";visual.Anchored=false
 local scriptChild=node("Script","Removed",remote);scriptChild.ClassName="Script"
 local calls=0
 local pinned=remote:Clone()
 game.GetService=function(self,name)
  if name=="InsertService" then return {
   LoadAsset=function(_,id)check(id==12345,"load uses the trusted catalog ID");calls+=1;return remote end,
   LoadAssetVersion=function(_,id)check(id==54321,"verified cloud model load pins its audited asset version");return pinned end,
  } end
  return service(self,name)
 end
 local cloudItem={model="Forest/CloudBridge",cloudModel={assetId="12345",creatorId="99",creatorType="User"}}
 check(not pcall(catalog.loadCloudModel,source,cloudItem) and calls==0,"cloud asset checks owner before loading")
 cloudItem.cloudModel.creatorId="42"
 local loaded=catalog.loadCloudModel(source,cloudItem)
 check(loaded.Name=="CloudBridge" and loaded.Parent.Name=="Forest" and loaded.Parent.Parent==source,"cloud model mounts at the same canonical path as native models")
 check(visual.Anchored and not visual.CanCollide and not visual.CanQuery and scriptChild.destroyed,"cloud geometry is inert and scripts are stripped before mounting")
 local scratch=Instance.new("Folder")
 check(catalog.loadCloudModel(scratch,cloudItem,"54321")==pinned and calls==1,"pin avoids latest-version loading")
 scratch:Destroy()
 game.GetService=service;game.CreatorId=oldCreator;game.CreatorType=oldType
end
do
 local catalog=require("EditorAssetCatalog").open(storage,metadata,http)
 local item=catalog.byPath["Trees/Oak"]
 check(catalog.prepared[item.model]==nil and catalog.probes==0,"opening metadata does no model preparation")
 item.collider={fit="faces",sourceSize=published[1].size,faces={}}
 item.checkNativeProfile=true
 item.nativeCollision={version=require("NativeCollisionAlignment").version,status="corrected",axes={-1,2,-3}}
 check(catalog:prepare(item)==oak and catalog:prepare(item)==oak and catalog.probes==0,
  "prepared collision is read directly and reused for the same native model")
 check(catalog.prepared["Trees/Missing"]==nil,"preparing an active asset leaves unused catalog entries untouched")
end
local oldService=game.GetService
local stepping=signal()
local cameraBindings={}
local actions={BindActionAtPriority=function(_,name,callback,_,priority,...)cameraBindings[name]={callback=callback,priority=priority,inputs={...}}end,UnbindAction=function(_,name)cameraBindings[name]=nil end}
UIS.MouseBehavior=Enum.MouseBehavior.Default;UIS.MouseIconEnabled=true
local run={RenderStepped=stepping,IsStudio=function()return true end}
game.GetService=function(self,name)if name=="HttpService"then return http elseif name=="RunService"then return run elseif name=="ContextActionService"then return actions end;return oldService(self,name)end
local mouse=Vector2.new(400,200)
UIS.GetMouseLocation=function()return mouse end;UIS.IsKeyDown=function()return false end
UIS.IsMouseButtonPressed=function()return true end
local worldBefore=#workspace:GetChildren();local cameraBefore=workspace.CurrentCamera
local menu=0
local gameplayActive=true
local controller=require("WorldEditorController").new({parent=Instance.new("Frame"),editorAssets=library,session={mode="Menu"},
 gameplay={setActive=function(_,enabled)gameplayActive=enabled end},home=function()menu+=1 end})
controller:enter();controller.view.isScene=function()return true end
check(controller.scene.world.Parent==controller.view.viewport and workspace.CurrentCamera==cameraBefore,"editor uses an isolated WorldModel and camera")
check(not controller.state.snap,"grid is optional and off by default")
do
 local view=controller.view
 local original=view.frame.AbsoluteSize
 local tools=view.tools
 local rail={tools.Select,tools.Assets,tools.Move,tools.Rotate,tools.Resize,tools.Scale,
  tools.Terrain,tools.Audio,tools.Motion,tools.Physics,tools.StartZones}
 for _,size in ipairs({Vector2.new(1440,820),Vector2.new(900,480),Vector2.new(390,670)}) do
  view.frame.AbsoluteSize=size;view:layout()
  check(view.viewport.Size.X.Offset>0 and view.viewport.Size.Y.Offset>0,"usable viewport at desktop and compact sizes")
  for index,control in ipairs(rail) do
   local rowStart=rail[index-(index-1)%3]
   check(control.Parent==view.left and control.Position.Y.Offset==rowStart.Position.Y.Offset
    and (control==rowStart or control.Position.X.Offset>rail[index-1].Position.X.Offset),"ordered three-column tool row")
  end
  check(view.undo.Parent.Name=="CommonCommands" and view.deleteCommand.Parent==view.undo.Parent,"history and editing commands share the fixed strip")
  local registry=require("UIAssets")
  local icons=registry.get("editor/icons.png")
  local metal=registry.get("footlockers/olive/panels/01.png")
  local footer=view.frame:FindFirstChild("EditorFooter")
  check(footer.Size.X.Offset==size.X and footer:FindFirstChild("Metal"):FindFirstChild("WeatheredOlive").Image==metal.image,
   "registered metal artwork spans the footer across viewport sizes")
  for _,control in ipairs(rail) do
   local graphic
   for _, child in control:GetChildren() do if child:IsA("ImageLabel") then graphic=child;break end end
   check(graphic and graphic.Image==icons.image and control:FindFirstChild("Caption"),"primary buttons have graphical atlas icons and separate labels")
  end
  check(view.fileMenu.Position.X.Offset+view.fileMenu.Size.X.Offset < view.worlds.Position.X.Offset
   and view.worlds.Position.X.Offset+view.worlds.Size.X.Offset==size.X-5,"compact File and right-aligned Test")
  check(view.undo:FindFirstChild("Icon_undo") and view.redo:FindFirstChild("Icon_redo")
   and view.duplicate:FindFirstChild("Icon_duplicate") and view.deleteCommand:FindFirstChild("Icon_delete"),"common commands have atlas icons")
  check(view.dimensions.width.Parent.Parent.Name=="WorldSettings","dimensions stay in the settings dialog")
  controller:setMode("Rotate")
  local rotateOptions=view.rotationAxes.Pitch.Parent
  check(rotateOptions.Visible and not rotateOptions.ScrollingEnabled and rotateOptions.Size.Y.Offset>=93,
   "Rotate fits all three axis choices without scrolling when space is available")
  local viewportSize,viewportPosition=view.viewport.Size,view.viewport.Position
  view.fileMenu.Activated:Fire()
  check(view:isModal() and view.importMenu.Parent==view.export.Parent and view.export.Parent.Name=="FileDropdown",
   "File dropdown overlays the viewport and owns both JSON commands")
  view:dismissPresentation()
  for _,mode in {"Move","Resize","Scale","Audio","Terrain","Select"} do
   controller:setMode(mode)
   check(view.viewport.Size.X.Offset==viewportSize.X.Offset and view.viewport.Size.Y.Offset==viewportSize.Y.Offset
    and view.viewport.Position.X.Offset==viewportPosition.X.Offset and view.viewport.Position.Y.Offset==viewportPosition.Y.Offset,
    "switching contexts leaves viewport bounds unchanged")
  end
 end
 view.frame.AbsoluteSize=original;view:layout()
 check(controller.mode=="Select","editor starts in Select / Navigate")
 local defaultMaterial=controller.state.document.settings.ground.material
 local settings=view.groundMaterial.Parent
 view.toolbar:FindFirstChild("World").Activated:Fire()
 view.groundMaterial.Activated:Fire()
 local choices=view.groundMaterialChoices
 check(choices.Ice.Parent.Visible and controller.state.document.settings.ground.material==defaultMaterial,
  "opening the terrain picker shows choices without changing the world")
 choices.Ice.Activated:Fire()
 check(not choices.Ice.Parent.Visible and controller.state.document.settings.ground.material=="Ice"
  and view.groundMaterial.Text=="Default terrain: Ice","choosing a terrain updates the world directly")
 check(settings:FindFirstChild("SnowTractionLabel").Text=="Snow traction default (% of pavement)","traction uses default wording")
 controller:history(false)
 check(controller.state.document.settings.ground.material==defaultMaterial,"changing default terrain is undoable")
 view:dismissPresentation()
end
local item=controller.catalog.byPath["Trees/Oak"]
do
 local explicit=table.clone(item)
 explicit.solid=false
 explicit.collider=table.clone(item.collider)
 explicit.collider.explicitCollision=true
 check(Document.canSetAssetTraction(explicit) and not Document.canSetAssetTraction({id="builtin.decoration",collider={}}),"explicit collision assets qualify for traction and the decorative sphere is excluded")
 local point=Vector3.new(10.25,0,-30.75)
 controller:choose(explicit)
 check(controller:candidate(point).solid,"explicit collision overrides a stale non-solid catalog default in the preview")
 local draft=State.new(State.copy(controller.state.document))
 local id=draft:add(explicit,{point.X,0,point.Z})
 check(draft:find(id).solid,"placing an explicit collision asset makes it solid")
 explicit.collider.explicitCollision=nil
 check(controller:candidate(point).solid,"ordinary catalog assets with colliders also preview as solid")
end
controller:choose(item);controller:place(Vector3.new(10.25,0,-30.75))
controller:choose(item);controller:place(Vector3.new(25.5,0,-30.25))
local first,second=controller.state.document.objects[1],controller.state.document.objects[2]
do
 local original=item.collider.explicitCollision
 item.collider.explicitCollision=true
 controller:refresh()
 check(controller.view.assetTraction.Visible,"selected collision asset exposes the traction field")
 controller.view.assetTraction.Text="0";controller.view.assetTraction.FocusLost:Fire()
 check(second.traction==0,"traction field accepts zero")
 controller.view.assetTraction.Text="";controller.view.assetTraction.FocusLost:Fire()
 check(second.traction==nil,"clearing traction restores the material default")
 item.collider.explicitCollision=original
 controller:refresh()
end
check(first.id~=second.id and first.asset=="Trees/Oak" and first.position[1]==10.25,"palette placement creates independent unique instances with free coordinates")
check(controller.scene.models[first.id].model~=controller.scene.models[second.id].model,"repeated asset placement clones independent native models")
local body=controller.scene.models[first.id].model:FindFirstChild("Trunk")
check(not body.CanCollide and body.CanQuery and body.Parent.Parent==controller.scene.root,"selectable editor geometry never enters Workspace collision")
local box,size=controller.scene.models[first.id].model:GetBoundingBox()
check(math.abs(box.Position.X-first.position[1])<1e-6 and math.abs(box.Position.Y-size.Y/2)<1e-6,"editor uses the production placement helper's exact grounding")
-- Imported rock/building surfaces below the outer top face are valid snap
-- targets. Builtin ramps/platforms continue to use their established face math.
do
 local scene=controller.scene;local savedRaycast=scene.world.Raycast
 local hitPoint=Vector3.new(first.position[1],1,first.position[3])
 for _,normal in {Vector3.new(0,1,0),Vector3.new(0,0,1)}do
  scene.world.Raycast=function()return {Instance=body,Position=hitPoint,Normal=normal}end
  local target=scene:snapTarget(Vector3.new(0,60,0),Vector3.new(0,-1,0),second.id)
  check(target and target.kind=="surface" and target.point[2]==1 and target.normal[3]==normal.Z,"imported irregular rock and building sides snap at the actual native query surface")
 end
 local record=scene.models[first.id];local originalAsset=record.entry.asset
 record.entry.asset="Builtin/BW_block"
 local target=scene:snapTarget(Vector3.new(0,60,0),Vector3.new(0,-1,0),second.id)
 check(not target,"builtin snapping does not change to side-surface behavior")
 record.entry.asset=originalAsset;scene.world.Raycast=savedRaycast
end
do
 local scene=controller.scene
 local record=scene.models[first.id]
 local previousItem,previousRaycast=record.item,scene.world.Raycast
 record.item={collider={fit="faces",faces={
  {{-.5,-.25,-.5},{-.5,-.25,.5},{.5,-.25,-.5}},
  {{.5,-.25,-.5},{-.5,-.25,.5},{.5,-.25,.5}},
 }}}
 scene.world.Raycast=function()return nil end
 local x,z=first.position[1],first.position[3]
 local target=scene:snapTarget(Vector3.new(x+1.9,40,z),Vector3.new(0,-1,0),second.id)
 check(target and target.targetId==first.id and target.kind=="edge" and math.abs(target.point[2]-3)<1e-5,"private viewport snaps to collision deck without a visible-mesh ray hit")
 local nearby=scene:nearbySnap(first,Vector3.new(x+1.9,3,z))
 check(nearby and nearby.kind=="edge","body magnets use the same imported collision edges")
 record.item=previousItem;scene.world.Raycast=previousRaycast
end
-- A geometry-based query double: unlike an unconditional mocked hit, a wrong
-- camera ray really misses. Use a nonzero Roblox top-bar inset and viewport offset.
local Math=require("WorldEditorMath")
local oldFullRect=GuiService.fullRect
GuiService.fullRect={Min=Vector2.new(0,-58),Max=Vector2.new(1280,662)}
controller.view.viewport.AbsolutePosition=Vector2.new(80,40)
controller.view.viewport.AbsoluteSize=Vector2.new(900,500)
controller.scene.camera.CFrame=CFrame.lookAt(box.Position+Vector3.new(0,60,100),box.Position)
local function intersect(frame,bounds,origin,direction)
 local o=frame:PointToObjectSpace(origin);local d=frame:VectorToObjectSpace(direction)
 local near,far=0,5000
 for _,axis in {"X","Y","Z"} do
  local half=bounds[axis]/2
  if math.abs(d[axis])<1e-8 then if math.abs(o[axis])>half then return nil end
  else
   local a,b=(-half-o[axis])/d[axis],(half-o[axis])/d[axis]
   near=math.max(near,math.min(a,b));far=math.min(far,math.max(a,b))
   if near>far then return nil end
  end
 end
 return near
end
controller.scene.world.Raycast=function(_,origin,delta,params)
 if params.FilterDescendantsInstances[1]~=controller.scene.root then return nil end
 local closest,best=nil,math.huge
 for _,record in controller.scene.models do
  local frame,bounds=record.model:GetBoundingBox()
  local distance=intersect(frame,bounds,origin,delta.Unit)
  if distance and distance<best then best=distance;closest=record.model:FindFirstChild("Trunk") end
 end
 if closest then return {Instance=closest,Distance=best,Position=origin+delta.Unit*best} end
end
local pixel=Math.project(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,box.Position,controller.scene.camera.FieldOfView)
mouse=controller.view.viewport.AbsolutePosition+pixel-GuiService.fullRect.Min
controller.state.selection={};controller:refresh();controller.scene:selection(nil,controller.distance)
local rawOrigin,rawDirection=Math.ray(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,mouse-controller.view.viewport.AbsolutePosition,controller.scene.camera.FieldOfView)
check(controller.scene:pick(rawOrigin,rawDirection)==nil,"regression fixture reproduces the uncorrected top-bar-offset miss")
local _,pickOrigin,pickDirection,guiMouse=controller:pointer()
check(guiMouse.Y==mouse.Y-58 and controller.scene:pick(pickOrigin,pickDirection)==first.id,"real pointer conversion selects the rendered object with a nonzero GUI inset")
do
 local raycast=controller.scene.world.Raycast
 local part=controller.scene.models[first.id].model:FindFirstChild("Trunk")
 local shape=part.Shape
 local frame,size=part.CFrame,part.Size
 part.CFrame,part.Size=controller.scene.models[first.id].model:GetBoundingBox()
 part.Shape=Enum.PartType.Block
 controller.scene.world.Raycast=function() return nil end
 local click={UserInputType=Enum.UserInputType.MouseButton1,KeyCode=Enum.KeyCode.Unknown,Position=Vector3.new(10,10,0)}
 controller:setMode("Select")
 controller.view.viewport.InputBegan:Fire(click)
 check(controller:selected() and controller:selected().id==first.id,
  "desktop click uses the rendered pointer and selects a rectangular part after a native query miss")
 controller.scene.world.Raycast=raycast
 part.Shape=shape
 part.CFrame,part.Size=frame,size
end
local nativeClick={UserInputType=Enum.UserInputType.MouseButton1,KeyCode=Enum.KeyCode.Unknown}
controller:setMode("Move")
controller:begin(nativeClick,false)
check(controller:selected().id==first.id and controller.gesture.kind=="Move","clicking a placed object's rendered position reselects it and starts movement")
controller:finishGesture(true)
controller.scene:selection(first.id,controller.distance)
local anchor=controller.scene.anchors.MoveX
local anchorPixel=Math.project(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,anchor.CFrame.Position,controller.scene.camera.FieldOfView)
mouse=controller.view.viewport.AbsolutePosition+anchorPixel+Vector2.new(5,0)-GuiService.fullRect.Min
controller:begin(nativeClick,false)
check(controller:selected().id==first.id and controller.gesture and controller.gesture.kind=="MoveX","click near a visible axis anchor retains selection and starts handle drag")
controller:finishGesture(true)
for _,mode in {"Rotate","Scale"} do
 controller:setMode(mode);controller.scene:selection(first.id,controller.distance)
 local p=if mode=="Scale" then controller.scene.anchors.Scale else controller.scene.anchors.Rotate1
 local at=Math.project(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,p.CFrame.Position,controller.scene.camera.FieldOfView)
 mouse=controller.view.viewport.AbsolutePosition+at-GuiService.fullRect.Min
 controller:begin(nativeClick,false)
 check(controller.gesture and controller.gesture.kind==mode and controller:selected().id==first.id,"rendered "..mode.." anchor remains attached to selection")
 controller:finishGesture(true)
end
controller:setMode("Move")
controller.state.selection={};controller.scene:selection(nil,controller.distance)
mouse=controller.view.viewport.AbsolutePosition+pixel-GuiService.fullRect.Min
controller:begin(nativeClick,false)
check(controller:selected().id==first.id,"object remains reselectable after canceling multiple handle gestures")
controller:finishGesture(true)
GuiService.fullRect=oldFullRect
local point=Vector3.new(10.25,0,-30.75)
controller.pointer=function()return point,point+Vector3.new(0,40,0),Vector3.new(0,-1,0),mouse end
controller.scene.world.Raycast=function()return {Instance=body}end
check(controller.scene:pick(Vector3.new(0,40,0),Vector3.new(0,-1,0))==first.id,"private world ray picking resolves the placed object's unique identity")
local picked=first.id
controller.scene.pick=function()return picked end
local click={UserInputType=Enum.UserInputType.MouseButton1,KeyCode=Enum.KeyCode.Unknown}
controller:choose(item);mouse=Vector2.new(470,240);point=Vector3.new(40,0,-40);controller:step(1/60)
local ghost=controller.scene.ghostModel
check(ghost and ghost:FindFirstChild("Trunk").Transparency==.6 and not ghost:FindFirstChild("Trunk").CanQuery,"palette drag shows a translucent non-selectable native placement preview")
UIS.InputEnded:Fire(click)
check(#controller.state.document.objects==3 and not controller.placing and not controller.scene.ghostModel,"releasing a palette drag places one unique object and clears its preview")
point=Vector3.new(10.25,0,-30.75)
controller:begin(click,true)
check(controller.gesture==nil,"processed CoreGui input never starts an editor transform")
controller:begin(click,false)
local history=#controller.state.past
for i=1,10 do point=Vector3.new(10.25+i*.2,0,-30.75);controller:step(1/60)end
check(#controller.state.past==history,"continuous object dragging creates no per-frame undo entries")
controller:finishGesture(false)
check(#controller.state.past==history+1 and math.abs(controller.state:find(first.id).position[1]-12.25)<1e-6,"one drag commits one reversible transaction")
controller:history(false);check(controller.state:find(first.id).position[1]==10.25,"undo drag")
controller:history(true);check(controller.state:find(first.id).position[1]==12.25,"redo drag")
point=Vector3.new(12.25,0,-30.75);controller:begin(click,false);point=Vector3.new(999,0,999);controller:step(1/60);controller:finishGesture(false)
check(controller.state:find(first.id).position[1]==12.25,"out-of-bounds transformation is rejected atomically")
controller.state:select(first.id);controller:refresh()
local hp=controller.view.fields.hp;hp.Text="225";hp.FocusLost:Fire()
check(controller.state:find(first.id).hp==225,"property inspector edits actual BattleWorks durability")
hp.Text="-1";hp.FocusLost:Fire()
check(controller.state:find(first.id).hp==225,"invalid property edit rolls back without corrupting state")
controller.view.duplicate.Activated:Fire();check(#controller.state.document.objects==4,"duplicate UI action")
controller.view.delete.Activated:Fire();check(#controller.state.document.objects==3,"delete UI action")
controller:history(false);check(#controller.state.document.objects==4,"delete undo")
controller:setMode("Rotate");check(controller.scene.anchors.Rotate1 and controller.scene.anchors.Rotate16,"rotation ring has visible 3D anchors")
controller:setMode("Scale");check(controller.scene.anchors.Scale~=nil,"uniform scale has a 3D anchor")
check(controller.view.tools.Stretch==nil,"toolbar exposes only supported transform tools")
do
 local policy=controller.catalog.byPath[first.asset]
 local old=policy.resizeAxes
 policy.resizeAxes={true,false,true}
 controller.state:select(first.id);controller.view.tools.Resize.Activated:Fire();controller:refresh()
 local handles=controller.scene.anchors
 check(handles.ResizeX.CanQuery and not handles.ResizeY.CanQuery and handles.ResizeZ.CanQuery,"resize tool only exposes enabled handles")
 check(controller.view.fields.sizeX.TextEditable and not controller.view.fields.sizeY.TextEditable and controller.view.fields.sizeZ.TextEditable,"dimension inspector follows the same axis policy")
 policy.resizeAxes=old
 controller:setMode("Scale")
end
-- Height-only and tilt-only edits must invalidate the actual scene pose cache.
controller.state:select(first.id);controller:refresh()
controller.view.fields.y.Text="6";controller.view.fields.y.FocusLost:Fire()
check(controller.state:find(first.id).position[2]==6 and controller.scene.models[first.id].y==6,"height inspector updates authoritative document and scene even without horizontal changes")
controller.pointer=getmetatable(controller).pointer
controller.scene.pick=getmetatable(controller.scene).pick
controller:setMode("Move");controller:step(1/60)
local yAnchor=controller.scene.anchors.MoveY
local yPixel=Math.project(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,yAnchor.CFrame.Position,controller.scene.camera.FieldOfView)
mouse=controller.view.viewport.AbsolutePosition+yPixel-GuiService.fullRect.Min
controller:begin(click,false)
check(controller.gesture and controller.gesture.kind=="MoveY","green vertical anchor can be selected on an elevated object")
mouse-=Vector2.new(0,40);controller:step(1/60);controller:finishGesture(false)
local raised=controller.state:find(first.id).position[2]
check(raised>6 and controller.state:find(first.id).position[1]==12.25,"vertical drag raises selection without changing its X/Z position")
controller.view.rotationAxes.Pitch.Activated:Fire();controller:step(1/60)
local ring=controller.scene.anchors.RotatePitch1
local ringPixel=Math.project(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,ring.CFrame.Position,controller.scene.camera.FieldOfView)
local targetPixel=Math.project(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,controller.scene.anchors.RotatePitch3.CFrame.Position,controller.scene.camera.FieldOfView)
mouse=controller.view.viewport.AbsolutePosition+ringPixel-GuiService.fullRect.Min
controller:begin(click,false)
check(controller.gesture and controller.gesture.kind=="RotatePitch","Tilt X button presents a separately pickable pitch ring")
mouse=controller.view.viewport.AbsolutePosition+targetPixel-GuiService.fullRect.Min
controller:step(1/60);controller:finishGesture(false)
local tilted=controller.state:find(first.id).rotation[1]
check(tilted>1 and controller.scene.models[first.id].pitch==tilted,"pitch ring applies a 3D tilt and refreshes native placement")
controller:history(false);check(controller.state:find(first.id).rotation[1]==0 and controller.state:find(first.id).position[2]==raised,"undo tilt preserves raised height")
controller:history(true);check(controller.state:find(first.id).rotation[1]==tilted,"redo restores tilted transform")
-- Exercise actual buttons, ring geometry, projection, picking and drags at
-- exactly 90deg yaw; previously local X/Z rings collapsed onto the same axis.
local Geometry=require("WorldObjectGeometry")
local savedRotation=State.copy(controller.state:find(first.id).rotation)
for _,axis in {"Pitch","Roll","Yaw"} do
 controller:perform(function()controller.state:find(first.id).rotation={0,90,0}end,"Yaw regression setup")
 controller.view.rotationAxes[axis].Activated:Fire()
 local base={rotation={0,90,0}}
 local expectedRight,expectedUp,expectedBack=Geometry.axes(base.rotation)
 local normal=if axis=="Pitch" then expectedRight elseif axis=="Roll" then expectedBack else expectedUp
 local record=controller.scene.models[first.id];local center=record.model:GetBoundingBox().Position
 -- Switching axes updates visible anchor positions immediately, before a tick.
 local prefix=if axis=="Pitch" then "RotatePitch" elseif axis=="Roll" then "RotateRoll" else "Rotate"
 local a=controller.scene.anchors[prefix.."1"].CFrame.Position
 local b=controller.scene.anchors[prefix.."3"].CFrame.Position
 local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
 check(math.abs(dot(a-center,normal))<1e-5 and (a-center).Magnitude>1,"axis button immediately places its ring in rotated local plane")
 local initialPixel=Math.project(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,a,controller.scene.camera.FieldOfView)
 local finalPixel=Math.project(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,b,controller.scene.camera.FieldOfView)
 mouse=controller.view.viewport.AbsolutePosition+initialPixel-GuiService.fullRect.Min
 controller:begin(click,false)
 check(controller.gesture and controller.gesture.kind==prefix,"yaw=90 ring picks correct local axis from its rendered position")
 mouse=controller.view.viewport.AbsolutePosition+finalPixel-GuiService.fullRect.Min
 controller:step(1/60);controller:finishGesture(false)
 local rotation=State.copy(controller.state:find(first.id).rotation)
 local r,u,bk=Geometry.axes(rotation)
 local invariant=if axis=="Pitch" then r elseif axis=="Roll" then bk else u
 check((invariant-normal).Magnitude<1e-5 and (r-expectedRight).Magnitude+(u-expectedUp).Magnitude+(bk-expectedBack).Magnitude>.1,"ring turns about selected local axis instead of yaw or another component")
 controller:history(false)
 check(controller.state:find(first.id).rotation[2]==90,"undo restores original yaw=90 orientation")
 controller:history(true)
 local restoredRight,restoredUp,restoredBack=Geometry.axes(controller.state:find(first.id).rotation)
 check((restoredRight-r).Magnitude+(restoredUp-u).Magnitude+(restoredBack-bk).Magnitude<1e-5,"redo restores composed local-axis orientation")
end
controller:perform(function()controller.state:find(first.id).rotation=savedRotation end,"Restore test pose")
controller.view.fields.roll.Text="-10";controller.view.fields.roll.FocusLost:Fire()
check(controller.state:find(first.id).rotation[3]==-10 and controller.scene.models[first.id].roll==-10,"roll inspector updates third rotation axis")
controller.view.rotationAxes.Roll.Activated:Fire()
check(controller.scene.anchors.RotateRoll1~=nil and controller.view.tools.Stretch==nil,"Tilt Z has its own ring while removed stretch tool remains absent")
controller.view.worldId.Text="bad id";controller:export()
check(controller.state.document.id:match("^world_") and controller.view.json.Text:find("blocked",1,true),"invalid export metadata cannot poison future editing")
controller.view.worldId.Text="oak_test";controller:export()
check(lastExport.schemaVersion==2 and lastExport.objects[1].asset=="Trees/Oak" and lastExport.objects[1].hp==225,"export UI emits existing authoring schema and original hierarchical asset/influences")
importedDocument=State.copy(controller.state.document);importedDocument.id="backup_world";importedDocument.name="Backup world";importedDocument.settings.width=260;importedDocument.objects[1].position[2]=12
local previousScene=controller.scene
controller.view.json.Text="backup_json";controller.view.import.Activated:Fire()
check(controller.state.document.id=="backup_world" and controller.state.document.objects[1].position[2]==12,"JSON backup restores current draft and raised transforms")
check(previousScene.world.destroyed and controller.scene.floor.Size.X==260 and controller.view.viewport.CurrentCamera==controller.scene.camera,"import rebuilds private scene and dimensions without leaking prior scene")
check(controller.state.document.objects[1].asset=="Trees/Oak" and controller.state.document.objects[1].rotation[3]==-10,"import preserves hierarchical identity and tilt")
local currentState=controller.state
controller.view.json.Text="malformed_json";controller.view.import.Activated:Fire()
check(controller.state==currentState and controller.view.status.Text:find("Import blocked",1,true),"malformed backup leaves current world intact")
controller.view.json.Text="reference_envelope";controller.view.import.Activated:Fire()
check(controller.state.document.id=="reference_import" and #controller.gameContexts.games==2,"JSON Import preserves named games in the authoring envelope")
controller.gameContexts:switch("route_reference")
check(controller.gameContexts:current().name=="Route reference","an imported named game opens in its editor context")
controller:replaceDocument(importedDocument)
controller:perform(function() controller.state.document.description="Edited after import" end,"Edited backup")
controller.view.back.Activated:Fire()
local leaveDialog=controller.view.frame:FindFirstChild("LeaveEditorModal")
check(menu==0 and leaveDialog.Visible,"unsaved changes prompt before leaving")
leaveDialog:FindFirstChild("LeaveEditor"):FindFirstChild("Leave").Activated:Fire()
check(menu==1,"confirmed navigation returns to the main menu")
local countBefore=#controller.state.document.objects;local private=controller.scene.world
controller:exit();UIS.InputBegan:Fire({UserInputType=Enum.UserInputType.Keyboard,KeyCode=Enum.KeyCode.Delete},false);stepping:Fire(1/60)
check(private.destroyed and controller.scene==nil and #controller.runtime==0 and #controller.state.document.objects==countBefore,"exit removes geometry, disconnects all runtime input and preserves the local draft")
check(#workspace:GetChildren()==worldBefore and workspace.CurrentCamera==cameraBefore,"editing never changes the active battle or workspace camera")
controller:enter();check(#controller.state.document.objects==countBefore,"returning to editor restores session draft")
-- Exercise actual save/open UI and cancellation with controllable task scheduling.
local savedSpawn=task.spawn;local tasks={};local calls={};local savedEntry
local joinCount=0;controller.context.join=function()joinCount+=1 end
controller.library.request=function(action,payload)
 table.insert(calls,{action=action,payload=State.copy(payload)})
 if action=="List" then return {ok=true,temporary=true,worlds=if savedEntry then {{id=savedEntry.document.id,name=savedEntry.document.name,revision=savedEntry.revision}} else {}} end
 if action=="Save" then
  savedEntry={document=State.copy(payload.document),revision=payload.revision+1}
  return {ok=true,temporary=true,document=State.copy(savedEntry.document),revision=savedEntry.revision}
 end
 if action=="Load" then return {ok=true,document=State.copy(savedEntry.document),revision=savedEntry.revision} end
 if action=="DeletePreview" then return {ok=true,id=savedEntry.document.id,name=savedEntry.document.name,revision=savedEntry.revision,games=0,gameRevision=0} end
 if action=="Delete" then assert(payload.confirmed and payload.revision==savedEntry.revision);savedEntry=nil;return {ok=true,deleted=true} end
 if action=="SandboxPlay" then return {ok=true,launch=true} end
 error("Unexpected world action")
end
controller.view.openWorld.Activated:Fire()
check(controller.library.picker.Visible and controller.library.pickerStatus.Text:find("STUDIO",1,true),"world picker identifies temporary Studio saves")
controller.library:hide()
do
 local originalId=controller.state.document.id
 local send=controller.library.request
 local pending
 controller.library.request=function(action,payload)
  if action=="Save" and not pending then
   pending=State.copy(payload)
   error("Save acknowledgement lost",0)
  end
  if action=="Save" then
   check(payload.document.id==pending.document.id and payload.requestId==pending.requestId,
    "reopening Save As retains the copy ID and receipt on retry")
  end
  return send(action,payload)
 end
 controller.library:open(controller.state.document,"copy")
 controller.library.name.Text=""
 controller.library.save.Activated:Fire()
 check(controller.state.document.id==originalId,"an unacknowledged copy keeps the original draft identity")
 controller.library:hide()
 controller.library:open(controller.state.document,"copy")
 controller.library.name.Text=""
 controller.library.save.Activated:Fire()
 controller.library.request=send
 check(savedEntry and savedEntry.document.objects[1].asset=="Trees/Oak"
  and savedEntry.document.id:match("^world_") and savedEntry.document.id~=originalId
  and controller.state.document.id==savedEntry.document.id and savedEntry.document.name=="Backup world",
  "Save As creates a separate ID with no filename or name entry and commits it after success")
end
local originalRequest=controller.library.request
local attemptedList=0
controller.library.request=function(action,payload)
 if action=="List" then
  attemptedList+=1
  if attemptedList==1 then return {ok=false,message="Please wait a moment and try again."} end
 end
 return originalRequest(action,payload)
end
local previousWait=task.wait
task.wait=function() end
controller.view.openWorld.Activated:Fire()
task.wait=previousWait
controller.library.request=originalRequest
local picker=controller.library
check(attemptedList==2 and #picker.worlds==1,"Open World automatically retries a busy service and shows saved worlds")
picker.search.Text="no match";picker.search:GetPropertyChangedSignal("Text"):Fire()
check(picker.pickerStatus.Text:find("No worlds match",1,true),"search filters the picker and disables Open with no match")
picker.search.Text="backup";picker.search:GetPropertyChangedSignal("Text"):Fire()
local row
for _,node in picker.pickerList:GetChildren() do if node.Name=="SavedWorldRow" then row=node end end
controller.state.document.objects={}
local open
for _,node in row:GetChildren() do if node:IsA("TextButton") and node.Text=="Open" then open=node end end
open.Activated:Fire()
check(#controller.state.document.objects==countBefore and controller.state.document.id==savedEntry.document.id and not picker.frame.Visible,
 "Open restores the saved world and closes the picker")
check(#controller.state.document.spawns==0,"sandbox fixture has no authored starts")
local beforeSandbox=#calls
controller.view.worlds.Activated:Fire()
check(controller.view.arenaDialog.frame.Visible and joinCount==0 and #calls==beforeSandbox,
 "opening Test does not require an Arena options request")
local sandboxControl
for _,control in controller.view.arenaDialog.list:GetChildren() do
 if control.Text=="Save & Play Sandbox" then sandboxControl=control;break end
end
local normalSaveRequest=controller.library.request
controller.state.document.name="Pending sandbox edit"
controller.library.request=function(action,payload)
 if action=="Save" then return {ok=false,message="Save unavailable"} end
 return normalSaveRequest(action,payload)
end
sandboxControl.Activated:Fire()
check(joinCount==0 and #calls==beforeSandbox and controller.library.frame.Visible
 and controller.library.status.Text=="Save failed · Save unavailable","failed save prevents sandbox launch and retains pending edits")
controller.library.request=normalSaveRequest
controller.library.play.Activated:Fire()
check(joinCount==1 and not controller.library.frame.Visible and calls[#calls-1].action=="Save"
 and calls[#calls].action=="SandboxPlay" and calls[#calls].payload.revision==savedEntry.revision
 and savedEntry.document.name=="Pending sandbox edit" and #savedEntry.document.spawns==0,
 "sandbox saves pending edits and requests the exact acknowledged revision without starts")
controller.library:open(controller.state.document)
local playCalls=#calls
controller.library.play.Activated:Fire()
check(joinCount==2 and #calls==playCalls+1 and calls[#calls].action=="SandboxPlay" and calls[#calls].payload.revision==savedEntry.revision,"unchanged Save & Play launches the existing revision without saving")
do
 local id,revision=savedEntry.document.id,savedEntry.revision
 local existingGames={{id="existing_game",name="Existing game"}}
 controller.gameContexts.games=existingGames
 controller.library.authoringSaved[id]={revision=1,document={games=State.copy(existingGames)}}
 local current=controller.state.document
 local view=controller.view
 local dialog=view.frame:FindFirstChild("LeaveEditorModal"):FindFirstChild("LeaveEditor")
 view:setJsonOpen(true)
 view.json.Text="backup_json"
 view.import.Activated:Fire()
 check(dialog:FindFirstChild("Leave").Text=="Import into World","saved-world import asks before replacing the open draft")
 dialog:FindFirstChild("Stay").Activated:Fire()
 check(controller.state.document==current and view.overlay.Visible,"cancel keeps the draft and pasted JSON open")
 view.import.Activated:Fire()
 local beforeImport=#calls
 dialog:FindFirstChild("Leave").Activated:Fire()
 check(#calls==beforeImport and controller.state.document.id==id and controller.library.revisions[id]==revision
  and controller.state.document.name=="Backup world","import stages JSON under the opened world ID and revision without saving")
 check(State.equal(controller.gameContexts.games,existingGames),"a Global-only import keeps the open world's named games")
 view.saveWorld.Activated:Fire()
 check(calls[#calls].action=="Save" and calls[#calls].payload.revision==revision
  and savedEntry.document.id==id and savedEntry.revision==revision+1,"Save updates the imported world in place")
 controller.gameContexts.games={}
 controller.library.authoringSaved[id]=nil
 controller.library:hide()
end
controller.library:open(controller.state.document)
controller.library:hide()
controller.view:setArenaDeveloper(true)
controller.view.deleteWorld.Activated:Fire()
check(calls[#calls].action=="DeletePreview" and savedEntry~=nil,"delete requires explicit confirmation")
for _,node in controller.view.frame:GetDescendants() do
 if node.Name=="Leave" and node.Text=="Delete World" then node.Activated:Fire();break end
end
check(calls[#calls].action=="Delete" and not savedEntry and #controller.state.document.objects==countBefore,"delete removes the saved entry and detaches the editor draft")
controller.view:setArenaDeveloper(false)
-- A late save acknowledgment after leaving cannot trigger Play or overwrite metadata.
local detachedWorldId=controller.state.document.id
task.spawn=function(fn)table.insert(tasks,fn)end
controller.library:open(controller.state.document);table.remove(tasks,1)()
controller.library.name.Text="Cancelled name"
controller.library.play.Activated:Fire();controller:exit();local beforeCalls=#calls
table.remove(tasks,1)()
check(joinCount==2 and #calls==beforeCalls and controller.state.document.id==detachedWorldId,"leaving while a save waits never launches a battle or applies a stale UI result")
task.spawn=savedSpawn;controller:enter()
controller.library.request=function()return {ok=false,message="Storage unavailable"}end
controller.library:open(controller.state.document)
check(controller.library.status.Text:find("Storage unavailable",1,true) and not controller.library.busy,"service errors leave library usable with clear feedback")
-- Camera capture uses movement deltas, including a locked cursor and a
-- viewport-owned event whose global counterpart was marked processed.
controller.library:hide();controller.view.overlay.Visible=false
controller:frameWorld();controller:step(1/60)
local cameraAction=cameraBindings.BattleWorksEditorCamera
check(cameraAction and cameraAction.priority==3000,"editor installs a scoped camera action above default camera priority")
local savedPointer=controller.pointer
controller.pointer=function()return nil,Vector3.new(0,2,0),Vector3.new(0,.1,-1).Unit,mouse end
do
 local isKeyDown=UIS.IsKeyDown
 local start=controller.focus
 local forward=Vector3.new(-math.sin(controller.yaw),0,-math.cos(controller.yaw))
 local right=Vector3.new(math.cos(controller.yaw),0,-math.sin(controller.yaw))
 for key,direction in {[Enum.KeyCode.W]=forward,[Enum.KeyCode.S]=forward*-1,[Enum.KeyCode.D]=right,[Enum.KeyCode.A]=right*-1} do
  controller.focus=start
  UIS.IsKeyDown=function(_,code)return code==key end
  UIS.InputBegan:Fire({UserInputType=Enum.UserInputType.Keyboard,KeyCode=key},true)
  controller:step(1/60)
  check((controller.focus-start):Dot(direction)>0,"a native-processed movement key pans in its expected direction")
 end
 controller.focus=start
 local text=Instance.new("TextBox")
 text:CaptureFocus()
 controller:step(1/60)
 check((controller.focus-start).Magnitude<1e-6,"held movement keys respect text focus")
 text:ReleaseFocus()
 text:Destroy()
 UIS.IsKeyDown=isKeyDown
 controller:step(1/60)
 check((controller.focus-start).Magnitude<1e-6,"releasing a movement key stops panning")
end
local rightClick={UserInputType=Enum.UserInputType.MouseButton2,KeyCode=Enum.KeyCode.Unknown}
check(not gameplayActive,"entering the editor explicitly suspends gameplay")
UIS.MouseBehavior=Enum.MouseBehavior.LockCenter;UIS.MouseIconEnabled=false
controller:step(0)
check(UIS.MouseBehavior==Enum.MouseBehavior.Default and UIS.MouseIconEnabled,"an idle editor clears stale turret capture")
controller:begin(rightClick,true)
check(not controller.cameraDrag,"processed global right click alone cannot claim unrelated UI input")
controller.view.viewport.InputBegan:Fire(rightClick)
check(controller.cameraDrag and UIS.MouseBehavior==Enum.MouseBehavior.LockCurrentPosition and not UIS.MouseIconEnabled,"viewport-owned right click captures camera without requiring terrain ray hit")
UIS.InputBegan:Fire({UserInputType=Enum.UserInputType.Keyboard,KeyCode=Enum.KeyCode.Escape},true)
check(not controller.cameraDrag and UIS.MouseBehavior==Enum.MouseBehavior.Default and UIS.MouseIconEnabled,"processed Escape still releases capture")
controller.view.viewport.InputBegan:Fire(rightClick)
local yawBefore=controller.yaw;local absoluteMouse=mouse
local historyBefore=#controller.state.past;local objectsBefore=#controller.state.document.objects
UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Delta=Vector3.new(80,-600,0)})
controller:step(1/60)
check(mouse==absoluteMouse and controller.yaw~=yawBefore,"locked cursor still orbits using raw relative movement")
check(controller.scene.camera.CFrame.Position.Y>=1.49 and controller.scene.camera.CFrame.Position.Y<1.51 and controller.pitch<.02,"right drag reaches eye level without moving below floor")
check(workspace.CurrentCamera==cameraBefore and #controller.state.past==historyBefore and #controller.state.document.objects==objectsBefore,"camera changes neither gameplay camera nor world document/history")
local beforeYaw=controller.yaw
controller:step(1/60);check(controller.yaw==beforeYaw,"one movement delta is consumed once rather than repeated every frame")
UIS.IsKeyDown=function(_,key)return key==Enum.KeyCode.LeftShift end
local beforeFocus=controller.focus
UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Delta=Vector3.new(40,20,0)})
controller:step(1/60)
check((controller.focus-beforeFocus).Magnitude<1e-6 and controller.yaw~=beforeYaw,"right drag still orbits at eye level while Shift is held")
UIS.IsKeyDown=function()return false end
local beforeHeight=controller.focus.Y
controller.placing=controller.catalog.byPath["Trees/Oak"]
local armedItem=controller.placing
UIS.IsKeyDown=function(_,key)return key==Enum.KeyCode.E end
controller:step(1/60)
UIS.IsKeyDown=function()return false end
check(controller.focus.Y>beforeHeight,"E raises viewpoint while camera is captured")
UIS.IsKeyDown=function(_,key)return key==Enum.KeyCode.Q end
controller:step(1/60)
UIS.IsKeyDown=function()return false end
check(controller.cameraDrag~=nil and controller.focus.Y<=beforeHeight+.01,"Q lowers viewpoint while dragging instead of canceling camera")
check(controller.placing==armedItem,"camera navigation preserves an armed asset without placing it")
controller.placing=nil
check(cameraAction.callback("BattleWorksEditorCamera",Enum.UserInputState.End,rightClick)==Enum.ContextActionResult.Sink and not controller.cameraDrag,"camera action owns release and clears capture")
check(UIS.MouseBehavior==Enum.MouseBehavior.Default and UIS.MouseIconEnabled,"right-button release restores cursor and mouse behavior")
local middle={UserInputType=Enum.UserInputType.MouseButton3,KeyCode=Enum.KeyCode.Unknown}
check(cameraAction.callback("BattleWorksEditorCamera",Enum.UserInputState.Begin,middle)==Enum.ContextActionResult.Sink,"middle-button pan captured by editor action")
beforeFocus=controller.focus
UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Delta=Vector3.new(30,0,0)})
controller:step(1/60)
check((controller.focus-beforeFocus).Magnitude>1,"middle drag pans without relying on a ground-plane intersection")
UIS.InputEnded:Fire(middle)
check(not controller.cameraDrag and UIS.MouseBehavior==Enum.MouseBehavior.Default,"global mouse release also safely unlocks camera")
controller:beginCamera(middle)
controller:beginCamera(rightClick)
check(controller.cameraDrag.button==Enum.UserInputType.MouseButton2,"right drag replaces middle capture even if its release was missed")
UIS.IsMouseButtonPressed=function()return false end
controller:step(1/60)
check(not controller.cameraDrag and UIS.MouseBehavior==Enum.MouseBehavior.Default,"button polling recovers from a missed release")
UIS.IsMouseButtonPressed=function()return true end
controller.view.isScene=function()return false end
check(cameraAction.callback("BattleWorksEditorCamera",Enum.UserInputState.Begin,rightClick)==Enum.ContextActionResult.Pass and not controller.cameraDrag,"palette/panel clicks are not captured by camera action")
controller.view.isScene=function()return true end
controller.view.overlay.Visible=true
check(not controller:beginCamera(rightClick),"JSON modal blocks camera capture")
controller.view.overlay.Visible=false
UIS.focusedTextBox=controller.view.name
check(not controller:beginCamera(rightClick),"text entry blocks camera capture")
UIS.focusedTextBox=nil
controller:beginCamera(rightClick);GuiService.MenuOpened:Fire()
check(not controller.cameraDrag and controller.paused and UIS.MouseIconEnabled,"Roblox menu releases cursor capture")
local distanceBefore=controller.distance
UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseWheel,Position=Vector3.new(0,0,1)})
check(controller.distance==distanceBefore,"wheel does not zoom behind Roblox menu")
GuiService.MenuClosed:Fire();controller:beginCamera(rightClick);UIS.WindowFocusReleased:Fire()
check(not controller.cameraDrag and UIS.MouseBehavior==Enum.MouseBehavior.Default,"focus loss cancels camera capture")
controller:beginCamera(rightClick);UIS.TextBoxFocused:Fire()
check(not controller.cameraDrag,"focusing text input releases camera capture")
controller:beginCamera(rightClick);cameraAction.callback("BattleWorksEditorCamera",Enum.UserInputState.Cancel,rightClick)
check(not controller.cameraDrag,"cancelled input restores camera state")
local originalPick=controller.scene.pick
controller.scene.pick=function()return first.id end
controller.state.selection={}
controller:begin({UserInputType=Enum.UserInputType.MouseButton1,KeyCode=Enum.KeyCode.Unknown},false)
check(controller:selected() and controller:selected().id==first.id,"eye-level object selection works even when ray has no floor intersection")
controller.scene.pick=originalPick
UIS.MouseBehavior=Enum.MouseBehavior.LockCenter;UIS.MouseIconEnabled=false
controller:beginCamera(rightClick);controller:stopCamera()
check(UIS.MouseBehavior==Enum.MouseBehavior.Default and UIS.MouseIconEnabled,"editor camera release never restores a stale gameplay mouse lock")
UIS.MouseBehavior=Enum.MouseBehavior.Default;UIS.MouseIconEnabled=true
do
 controller.pointer=savedPointer;controller:beginCamera(rightClick)
 local focusGui=game:GetService("GuiService")
 local pendingField=node("TextBox","PendingEditorField",controller.view.frame)
 pendingField:CaptureFocus()
 focusGui.SelectedObject=controller.view.fileMenu
 local resetPresentation=controller.view.resetPresentation
 controller.view.resetPresentation=function(view)
  check(not UIS:GetFocusedTextBox() and not focusGui.SelectedObject,"editor releases native keyboard focus before playtest tears down controls")
  pendingField:Destroy()
  view.resetPresentation=resetPresentation
  resetPresentation(view)
 end
 controller:exit()
end
check(not cameraBindings.BattleWorksEditorCamera and not controller.cameraDrag and UIS.MouseBehavior==Enum.MouseBehavior.Default,"editor exit unbinds camera action and restores mouse state")
local exitedYaw=controller.yaw
UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Delta=Vector3.new(100,100,0)})
check(controller.yaw==exitedYaw,"late mouse events cannot move an exited editor")
do
 local dialog=controller.view.arenaDialog
 local hud=Instance.new("ScreenGui")
 dialog.testing="returned_test";dialog.hud=hud;dialog.frame.Parent=hud;dialog.frame.Visible=true
 controller.focus=Vector3.new(9,12,-8);controller.distance=125;controller.yaw=1.1;controller.pitch=.65
 UIS.MouseBehavior=Enum.MouseBehavior.LockCenter;UIS.MouseIconEnabled=false
 controller:enter({arenaTest=true})
 check(cameraBindings.BattleWorksEditorCamera~=nil,"re-entry creates one fresh camera binding")
 check(not dialog.testing and not dialog.hud and not controller.view:isModal(),"return by battle menu clears the test HUD and releases editor input")
 check(UIS.MouseBehavior==Enum.MouseBehavior.Default and UIS.MouseIconEnabled,"return clears the battlefield mouse lock")
 check((controller.focus-Vector3.new(9,12,-8)).Magnitude<.001 and controller.distance==125 and controller.yaw==1.1 and controller.pitch==.65,
  "test return preserves the editor camera pose")
 check(controller.view.viewport.CurrentCamera==controller.scene.camera and (controller.scene.camera.CFrame.Position-controller.focus).Magnitude>124,
  "the recreated viewport camera is positioned before the first input frame")
 local saved=controller.gameContexts:global()
 controller:exit()
 controller.library.frame.Visible=true
 UIS.focusedTextBox=controller.library.name
 dialog.frame.Visible=true
 controller:enter({document=saved})
 check(not UIS:GetFocusedTextBox() and not controller.view:isModal(),"Sandbox return clears stale text focus and launch dialogs")
 controller:beginCamera(rightClick)
 check(controller.cameraDrag~=nil,"Sandbox return accepts camera input again")
 controller:stopCamera()
 controller:setMode("Select")
 controller.state.selection={}
 local pick=controller.scene.pick
 controller.scene.pick=function() return first.id end
 local click={UserInputType=Enum.UserInputType.MouseButton1,KeyCode=Enum.KeyCode.Unknown}
 local playerGui=game:GetService("Players").LocalPlayer.PlayerGui
 local previousHitTest=playerGui.GetGuiObjectsAtPosition
 playerGui.GetGuiObjectsAtPosition=function() return {controller.view.toolbar,controller.view.viewport} end
 UIS.InputBegan:Fire(click,true)
 check(not controller:selected(),"an overlay still owns a processed click above the viewport")
 playerGui.GetGuiObjectsAtPosition=function() return {controller.view.viewport} end
 UIS.InputBegan:Fire(click,true)
 check(controller:selected() and controller:selected().id==first.id,"one native-processed click selects after Sandbox return even without viewport delivery")
 playerGui.GetGuiObjectsAtPosition=previousHitTest
 controller.scene.pick=pick
end
-- Exercise production snapping transactions, including cancel and refit.
local Snap=require("WorldEditorSnap")
controller.state.document.spawns={} -- Snap scenarios use their own unobstructed draft.
controller.scene.camera.CFrame=CFrame.lookAt(Vector3.new(0,60,100),Vector3.zero)
controller.state:select(first.id);controller.snapSide=0;controller:setMode("Scale");controller.view.fitButtons.Scale.Activated:Fire();controller:refresh()
local selected=controller:selected()
check(controller.scene.snapEnds.A.CanQuery and controller.scene.snapEnds.B.CanQuery,"snap endpoints are pickable only in private editor scene")
check(controller.mode=="Scale" and controller.scene.snapEnds.C.CanQuery and controller.scene.snapEnds.D.CanQuery,"Scale exposes four snap handles without leaving the tool")
controller:setMode("Move")
check(not controller.scene.snapEnds.A.CanQuery and not controller.scene.snapEnds.C.CanQuery,"side handles cannot steal Move drags")
do
 local view=controller.view
 local originalSize=view.frame.AbsoluteSize
 local moveSnap=view.fitButtons.Move
 local undoCount=#controller.state.past
 for _,size in {Vector2.new(1440,820),Vector2.new(390,670)} do
  view.frame.AbsoluteSize=size;view:layout()
  check(moveSnap.Visible and moveSnap.Interactable,"Move to Snap is available on desktop and compact layouts")
  moveSnap.Activated:Fire()
  check(controller.edgeSnap and controller.scene.snapEnds.A.CanQuery,"Move to Snap enables edge fitting")
  moveSnap.Activated:Fire()
  check(not controller.edgeSnap and not controller.scene.snapEnds.A.CanQuery,"clicking Move to Snap again restores free movement")
 end
 check(#controller.state.past==undoCount and controller:selected().id==selected.id,"toggling Move to Snap preserves history and selection")
 view.frame.AbsoluteSize=originalSize;view:layout()
end
controller:setMode("Resize");controller.view.fitButtons.Stretch.Activated:Fire()
check(controller.fitMode=="Stretch" and controller.mode=="Resize","Resize enables its own snap fit")
local grid, snap, clipboard = controller.state.grid, controller.state.snap, controller.copiedScale
controller:setMode("Select")
check(not controller.edgeSnap and controller:selected().id==selected.id,"Select keeps the object without presenting fit handles")
controller:setMode("Resize")
check(controller.edgeSnap and controller.fitMode=="Stretch","returning restores Resize edge snapping")
check(controller.state.grid==grid and controller.state.snap==snap and controller.copiedScale==clipboard,"tool restoration leaves shared preferences and clipboard alone")
controller:beginSnap("C",selected)
check(not controller.gesture and controller.fitMode=="Stretch","unsupported axes do not silently scale the asset")

do
 local policy=controller.catalog.byPath[selected.asset]
 local oldCollider,oldAxes=policy.collider,policy.resizeAxes
 policy.collider=table.clone(oldCollider);policy.collider.explicitCollision=true
 policy.resizeAxes={true,true,true}
 controller.fitMode="Stretch";controller:beginSnap("C",selected)
 check(controller.gesture and controller.fitMode=="Stretch","an imported collision asset keeps the requested stretch mode")
 controller:finishGesture(true);selected=controller:selected()
 policy.resizeAxes=nil
 controller:beginSnap("C",selected)
 check(not controller.gesture and controller.fitMode=="Stretch","an incompatible collision asset does not silently switch to uniform scaling")
 policy.collider=oldCollider;policy.resizeAxes=oldAxes;controller:setMode("Scale");controller.view.fitButtons.Scale.Activated:Fire()
end
local endpointPixel=Math.project(controller.scene.camera.CFrame,controller.view.viewport.AbsoluteSize,controller.scene.snapEnds.A.CFrame.Position,controller.scene.camera.FieldOfView)
local _,snapHandle=controller.scene:pick(Vector3.new(0,60,100),Vector3.new(0,-1,0),endpointPixel,controller.view.viewport.AbsoluteSize)
check(snapHandle=="SnapA","endpoint pixel picking takes priority over model body")
do
 local scene=controller.scene;local savedRaycast=scene.world.Raycast;local savedPointer=controller.pointer
 local savedCamera=scene.camera.CFrame
 local center=scene.models[first.id].model:GetBoundingBox().Position
 scene.camera.CFrame=CFrame.lookAt(center+Vector3.new(0,12,18),center)
 local occluder=scene.models[second.id].model:FindFirstChild("Trunk")
 local bodyQueries=0
 scene.world.Raycast=function(_,_,_,params)
  if params.FilterDescendantsInstances[1]==scene.root then bodyQueries+=1;return {Instance=occluder}end
 end
 for _,endpoint in {"A","B","C","D"}do
  for _,offset in {Vector2.zero,Vector2.new(0,-23)}do
   controller.state:select(first.id);controller:refresh()
   local pixel=Math.project(scene.camera.CFrame,controller.view.viewport.AbsoluteSize,scene.snapEnds[endpoint].CFrame.Position,scene.camera.FieldOfView)+offset
   controller.pointer=function()return Vector3.zero,Vector3.new(0,60,100),Vector3.new(0,-1,0),controller.view.viewport.AbsolutePosition+pixel end
   controller:begin(nativeClick,false)
   check(controller:selected().id==first.id and controller.gesture and controller.gesture.id==first.id and controller.gesture.endpoint==endpoint,"buried snap sphere and its offset label start the selected object's correct endpoint drag: "..endpoint.." "..offset.Y.." got "..tostring(controller.gesture and controller.gesture.endpoint))
   controller:finishGesture(true)
  end
 end
 check(bodyQueries==0,"selected snap handle and label clicks never fall through to overlapping object selection")
 local id=scene:pick(Vector3.new(0,60,100),Vector3.new(0,-1,0),Vector2.new(2,2),controller.view.viewport.AbsoluteSize)
 check(id==second.id,"clicking away from handles still selects another overlapping object normally")
 controller:setMode("Move")
 local pixel=Math.project(scene.camera.CFrame,controller.view.viewport.AbsoluteSize,scene.snapEnds.A.CFrame.Position,scene.camera.FieldOfView)+Vector2.new(0,-23)
 id=scene:pick(Vector3.new(0,60,100),Vector3.new(0,-1,0),pixel,controller.view.viewport.AbsoluteSize)
 check(id==second.id,"hidden snap labels cannot steal clicks outside Snap mode")
 scene.camera.CFrame=savedCamera;scene.world.Raycast=savedRaycast;controller.pointer=savedPointer;controller:setMode("Scale");controller.view.fitButtons.Scale.Activated:Fire();selected=controller:selected()
end
controller:pinHere("A")
local pinned=State.copy(controller.state.pins[first.id])
check(pinned and pinned.side==0,"pin action records selected corner contact")
controller:pinHere("B")
check(controller.state.pins[first.id].endpoint=="A","choosing another fixed end cannot silently break existing pin")
local previousPose=State.copy(selected)
controller:beginSnap("B",selected)
local target={point={35,10,-25},normal={0,1,0},kind="edge",targetId=second.id}
local fitted=Snap.fit(selected,"B",target,pinned)
selected.position=fitted.position;selected.rotation=fitted.rotation;selected.scale=fitted.scale
controller.snapPreview={endpoint="B",target=target,valid=true,side=0}
controller:finishGesture(false)
check(controller.state.pins[first.id].second~=nil,"fitting commits both endpoint contacts")
local ends=Snap.ends(controller:selected(),0)
check((ends.A-Vector3.new(table.unpack(pinned.point))).Magnitude<1e-5 and (ends.B-Vector3.new(table.unpack(target.point))).Magnitude<1e-5,"controller fit preserves fixed contact and reaches target")
controller:history(false)
check(not controller.state.pins[first.id].second and controller:selected().scale==previousPose.scale,"undo restores pose and single pin together")
controller:history(true)
check(controller.state.pins[first.id].second~=nil,"redo restores fitted endpoints")
controller:beginSnap("B",controller:selected());controller:finishGesture(true)
check(controller.state.pins[first.id].second~=nil,"cancel refit restores previous second contact")
controller:beginSnap("B",controller:selected());controller:finishGesture(false)
check(controller.state.pins[first.id].second~=nil,"missing snap target rolls back refit")
local contactsBeforeRelease=State.copy(controller.state.pins[first.id]);local pastBeforeRelease=#controller.state.past
controller:perform(function()controller.state.pins[first.id]=nil end,"Released")
check(controller.state.pins[first.id]==nil,"release unlocks transforms")
check(#controller.state.past==pastBeforeRelease,"releasing contacts does not consume an undo step")
controller.state.pins[first.id]=contactsBeforeRelease
local oldPointer=controller.pointer;local oldTarget=controller.scene.snapTarget
controller.pointer=function()return Vector3.zero,Vector3.new(0,60,0),Vector3.new(0,-1,0),Vector2.zero end
controller.view.isScene=function()return true end
controller.scene.snapTarget=function()return target end
controller:beginSnap("B",controller:selected());controller:step(.016)
check(controller.snapPreview and controller.snapPreview.valid,"production drag step computes a valid fit preview")
controller:finishGesture(false)
check(controller.state.pins[first.id].second~=nil,"production drag preview commits")
controller:beginSnap("B",controller:selected())
controller.scene.snapTarget=function()return {point={10000,0,0},kind="ground"} end
controller:step(.016)
check(controller.snapPreview and not controller.snapPreview.valid,"invalid world-boundary fit displays rejection")
controller:finishGesture(false)
check(controller.state.pins[first.id].second~=nil,"invalid fit leaves previous contacts intact")
do
 local before=State.copy(controller:selected())
 local contacts=State.copy(controller.state.pins[first.id])
 local profile=controller:snapProfile(before)
 controller:setMode("Move");controller.view.fitButtons.Move.Activated:Fire()
 check(controller.fitMode=="Move" and controller.mode=="Move","Move enables translation-only snapping")
 local start=Snap.contact(before,"B",contacts.side,profile)
 local destination=start+Vector3.new(1,0,0)
 controller.scene.snapTarget=function()return {point={destination.X,destination.Y,destination.Z},kind="edge"} end
 controller:beginSnap("B",controller:selected());controller:step(.016)
 check(controller.snapPreview and controller.snapPreview.valid and not controller.gesture.pin,"Move previews a translation without an opposite anchor")
 controller:finishGesture(true)
 check(State.equal(controller:selected(),before) and State.equal(controller.state.pins[first.id],contacts),"canceling a snap move restores the pose and both pins")
 controller:beginSnap("B",controller:selected());controller:step(.016);controller:finishGesture(false)
 local moved=controller:selected()
 local pin=controller.state.pins[first.id]
 check(pin and not pin.second and (Snap.contact(moved,"B",pin.side,profile)-destination).Magnitude<1e-5,"Move lands the grabbed contact exactly on the target and pins it")
 check(moved.scale==before.scale and State.equal(moved.stretch,before.stretch) and State.equal(moved.rotation,before.rotation),"snap movement preserves scale, stretch and rotation")
 controller:history(false)
 check(State.equal(controller:selected(),before) and State.equal(controller.state.pins[first.id],contacts),"undo restores the pose and previous pins")
 controller:setMode("Scale");controller.view.fitButtons.Scale.Activated:Fire()
 check(controller.fitMode=="Scale" and controller.mode=="Scale","Scale enables proportional snapping")
end
controller.pointer=oldPointer;controller.scene.snapTarget=oldTarget
local fixedBefore=State.copy(controller.state.pins[first.id])
controller:beginSnap(fixedBefore.endpoint,controller:selected())
check(controller.gesture and controller.gesture.pin.endpoint~=fixedBefore.endpoint,"previously fixed end can be grabbed; opposite end becomes pivot")
controller:finishGesture(true)
check(controller.state.pins[first.id].endpoint==fixedBefore.endpoint,"cancel endpoint swap restores previous contacts")
local savedPick=controller.scene.pick
controller.scene.pick=function()return nil,"MoveX" end
controller.pointer=function()return Vector3.zero,Vector3.new(0,60,0),Vector3.new(0,-1,0),Vector2.zero end
controller:begin({UserInputType=Enum.UserInputType.MouseButton1},false)
check(controller.gesture and controller.gesture.kind=="MoveX" and not controller.gesture.pin and not controller.state.pins[first.id],"Move mode releases contacts instead of blocking movement")
controller:finishGesture(true)
check(controller.state.pins[first.id].second~=nil,"cancel whole-piece movement restores both contacts")
controller:begin({UserInputType=Enum.UserInputType.MouseButton1},false)
local moveX=controller:selected().position[1]
controller.edgeSnap=false
controller.pointer=function()return Vector3.new(3,0,0),Vector3.new(3,60,0),Vector3.new(0,-1,0),Vector2.zero end
controller:step(.016);controller:finishGesture(false)
check(math.abs(controller:selected().position[1]-moveX-3)<1e-5 and not controller.state.pins[first.id],"whole-piece move commits normally after fitting")
controller:history(false)
check(controller.state.pins[first.id].second~=nil,"undo movement restores fitted pose and contacts")
do
 local button={UserInputType=Enum.UserInputType.MouseButton1}
 for _,handle in {"Rotate1","Scale","ResizeZ"} do
  local mode=if handle=="Rotate1" then "Rotate" elseif handle=="Scale" then "Scale" else "Resize"
  controller:setMode(mode)
  controller.scene.pick=function()return nil,handle end
  controller.pointer=function()return Vector3.zero,Vector3.new(3,60,0),Vector3.new(0,-1,-.1).Unit,Vector2.zero end
  controller:begin(button,false)
  check(controller.gesture and not controller.state.pins[first.id],"starting "..mode.." releases both contacts")
  controller:finishGesture(true)
  check(controller.state.pins[first.id].second~=nil,"cancel restores contacts after "..mode)
 end
 local oldYaw=controller:selected().rotation[2]
 controller.view.fields.yaw.Text=tostring(oldYaw+10)
 controller.view.fields.yaw.FocusLost:Fire()
 check(not controller.state.pins[first.id] and controller:selected().rotation[2]==oldYaw+10,"inspector rotation detaches the piece")
 controller:history(false)
 controller.state.pins[second.id]={endpoint="A",point={0,0,0},targetId=first.id}
 controller.view.releasePin.Activated:Fire()
 check(not controller.state.pins[first.id] and not controller.state.pins[second.id],"clearing contacts also removes a neighboring piece's reference to the selected object")
 controller:history(false)
 controller.state.pins[second.id]=nil
end
do
 controller:setMode("Resize")
 controller.scene.pick=function()return nil,"ResizeZ" end
 controller.pointer=function()return Vector3.zero,Vector3.new(3,60,0),Vector3.new(0,-1,-.1).Unit,Vector2.zero end
 controller:begin({UserInputType=Enum.UserInputType.MouseButton1},false)
 check(controller.gesture and controller.gesture.kind=="ResizeZ","resize starts before the pointer leaves")
 local oldScene,oldButton=controller.view.isScene,UIS.IsMouseButtonPressed
 controller.view.isScene=function()return false end
 UIS.IsMouseButtonPressed=function()return true end
 controller.pointer=function()error("outside pointer should not be projected into the world")end
 local distance,focus=controller.distance,controller.focus
 controller:step(1/60)
 controller:zoom(100)
 controller:key({KeyCode=Enum.KeyCode.F},false)
 check(controller.gesture and controller.distance==distance and controller.focus==focus,"outside resize holds the last preview and blocks camera zoom and focus")
 UIS.IsMouseButtonPressed=function()return false end
 controller:step(1/60)
 check(not controller.gesture and controller.distance==distance,"mouse release outside ends the resize without moving the camera")
 controller.view.isScene=oldScene;UIS.IsMouseButtonPressed=oldButton
 controller.pointer=oldPointer
end
controller:setMode("Scale");controller.view.fitButtons.Scale.Activated:Fire();controller:beginSnap("C",controller:selected())
check(controller.gesture.pin.endpoint=="D","side handle chooses its own opposite side as pivot")
controller:finishGesture(true)
controller.scene.pick=savedPick;controller.pointer=oldPointer
-- Ground-only, numbered areas use the actual editor placement and history path.
controller.state=State.new(require("WorldEditorDocument").editorFresh());controller:refresh()
check(#controller.state.document.spawns==0,"new editor draft requires designer-placed starting areas")
check(controller.view.placeStart.Parent==controller.view.left,"starting-zone placement is discoverable in the tool rail")
do
 local heightfield=require("WorldHeightfield")
 local settings=controller.state.document.settings
 local terrain=heightfield.new(settings.width,settings.depth)
 settings.terrain=terrain
 local spawn={id="start_1",slot=1,position={0,0,0},heading=0}
 controller.scene:startPreview(spawn,true)
 local preview=controller.scene.startGhost
 local low=controller.scene.startGhostPosition.Y
 for i in ipairs(terrain.heights) do terrain.heights[i]=20*heightfield.Unit end
 controller.scene:startPreview(spawn,true)
 check(controller.scene.startGhost==preview and controller.scene.startGhostPosition.Y-low==20,
  "start previews move vertically with sampled terrain without recreating the marker")
 controller.scene:startPreview(nil)
 settings.terrain=nil
end
for i,p in {Vector3.new(-60,0,-60),Vector3.new(0,0,-60),Vector3.new(60,0,-60),Vector3.new(-60,0,60),Vector3.new(60,0,60)} do
 controller.view.placeStart.Activated:Fire();controller.view.startPlacement.Activated:Fire();controller:place(p)
 local spawn=controller.state.document.spawns[i]
 check(spawn and spawn.slot==i and controller.scene.spawnModels[spawn.id]~=nil,"placing starting areas creates numbered, selectable caution markings")
end
controller.view.startPlacement.Activated:Fire();check(not controller.placingStart,"sixth starting area cannot be armed")
local spawn=controller.state.document.spawns[3];controller.state:select(spawn.id);controller:refresh()
check(controller.view.selected.Text:find("PLAYER 3",1,true)~=nil,"selection identifies exact player starting slot")
controller.view.fields.x.Text="65";controller.view.fields.x.FocusLost:Fire()
check(controller.state:find(spawn.id).position[1]==65,"starting area supports ground position editing")
controller.view.delete.Activated:Fire();check(#controller.state.document.spawns==4,"starting areas can be deleted")
controller:history(false);check(#controller.state.document.spawns==5,"undo restores numbered starting area")
do
 local view=controller.view
 view.dimensions.width.Text="300";view.dimensions.width.FocusLost:Fire()
 check(controller.state.document.settings.width==300 and controller.scene.floor.Size.X==300,"width updates both the draft and viewport")
 view.dimensions.width.Text="25";view.dimensions.width.FocusLost:Fire()
 check(controller.state.document.settings.width==300 and #controller.state.document.spawns==5,"shrinking across starts is rejected without losing data")
 controller:history(false)
 check(controller.scene.floor.Size.X==230,"undo restores the floor dimensions")
 view.newWorld.Activated:Fire()
 check(#controller.state.document.spawns==0 and controller.state.document.id:find("^world_"),"New World clears the draft with a unique save ID")
 controller:history(false)
 check(#controller.state.document.spawns==5,"New World is undoable")
 view.saveAs.Activated:Fire()
 check(controller.library.frame.Visible and controller.library.copyMode and controller.library.id==nil,"Save As opens the existing library in copy mode")
 controller.library:hide()
 check(not view.palette.Visible,"the catalog starts hidden outside Assets")
 view.assets.Activated:Fire()
 check(view.palette.Visible and not view:isModal(),"Assets opens an integrated workspace")
 view.assetScroll:FindFirstChild("Trees/").Activated:Fire()
 local treeRow=view.assetRows["Trees/Oak"]
 local selectedBefore=controller:selected()
 treeRow.Activated:Fire()
 check(view.previewedAsset.model=="Trees/Oak" and controller:selected()==selectedBefore and not controller.placing,
  "catalog selection previews the asset without affecting world selection or placement")
 local browseState=controller.catalogWorkspace.browse
 browseState.scroll=Vector2.new(0,4)
 view.search.Text="Oak";view.search:GetPropertyChangedSignal("Text"):Fire()
 check(controller.catalogView==controller.catalogWorkspace.search,"search opens a separate catalog state")
 view.assetRows["Trees/Oak"].Activated:Fire()
 view.tools.Move.Activated:Fire()
 check(not view.previewedAsset and not view.palette.Visible,"inactive Assets releases the 3D preview")
 for _=1,3 do
  view.assets.Activated:Fire()
  check(#view.thumbnails==1,"Assets keeps one active preview")
  view.tools.Move.Activated:Fire()
  check(#view.thumbnails==0,"leaving Assets releases its preview")
 end
 view.assets.Activated:Fire()
 view.search.Text="";view.search:GetPropertyChangedSignal("Text"):Fire()
 check(controller.catalogView==browseState and controller.catalogWorkspace.expanded["Trees/"] and view.previewedAsset.model=="Trees/Oak"
  and view.assetScroll.CanvasPosition.Y==4,"clearing search restores expanded folders, selection and scroll across tool switches")
 view.assetSelect.Activated:Fire()
 check(view.palette.Visible and controller.placing.model=="Trees/Oak","Place Asset explicitly arms placement with the catalog still accessible")
 controller:key({KeyCode=Enum.KeyCode.Escape},false)
 check(not controller.placing and view.previewedAsset.model=="Trees/Oak","Escape disarms placement and retains catalog selection")
 local beforeDrag=controller.state:snapshot()
 local previousPointer,previousMouse=controller.pointer,controller.mousePosition
 local pointer=Vector2.zero
 controller.mousePosition=function() return pointer end
 controller.pointer=function() return Vector3.new(12,0,70),nil,nil,pointer end
 local click={UserInputType=Enum.UserInputType.MouseButton1,KeyCode=Enum.KeyCode.Unknown}
 view.assetRows["Trees/Oak"].InputBegan:Fire(click)
 pointer=Vector2.new(40,30)
 UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement})
 UIS.InputEnded:Fire(click)
 check(#controller.state.document.objects==#beforeDrag.document.objects+1,"deliberate catalog drag places one asset")
 controller:history(false)
 controller.pointer,controller.mousePosition=previousPointer,previousMouse
 controller:choose(controller.catalog.byPath["Trees/Oak"]);controller:place(Vector3.new(0,0,70))
 view.fields.scale.Text="1.5";view.fields.scale.FocusLost:Fire()
 view.repeatPlacement.Activated:Fire()
 controller:choose(controller.catalog.byPath["Trees/Oak"])
 check(controller:candidate(Vector3.new(68,0,0)).scale==1.5,"new placement inherits the last edited scale of the asset")
 controller:place(Vector3.new(68,0,0))
 check(controller.placing~=nil and controller:selected().scale==1.5,"repeat placement remains armed and uses the preview scale")
 local placementFocus=controller.focus
 local isKeyDown=UIS.IsKeyDown
 UIS.IsKeyDown=function(_,key)return key==Enum.KeyCode.W end
 controller:step(1/60)
 UIS.IsKeyDown=isKeyDown
 check((controller.focus-placementFocus).Magnitude>0 and controller.placing~=nil,"WASD pans without disarming Repeat or requiring mouse capture")
 controller:cancel()
 controller:focusSelected()
 check(controller.focus.X==68,"F focus targets the selected asset")
 controller:frameWorld()
 check(controller.focus==Vector3.zero,"frame world restores the scene-centered camera")
 local item=controller.catalog.byPath["Trees/Oak"]
 local priorPlacement=controller.state:snapshot()
 local priorPast,priorFuture=table.clone(controller.state.past),table.clone(controller.state.future)
 controller.state.document.spawns={}
 controller:setPlacementMode("Continuous Line")
 controller:choose(item)
 view.onPlacementChanged("yaw",15)
 view.onPlacementChanged("spacing",2)
 local beforeLine=controller.state:snapshot()
 controller:place(Vector3.new(-80,0,-70))
 check(controller.placementAnchor~=nil and #controller.state.document.objects==#beforeLine.document.objects,
  "the first line click holds a private start without adding objects")
 local plan=controller:placementPlan(Vector3.new(70,0,-70))
 check(#plan>1,"the line preview contains repeated transformed assets")
 controller:place(Vector3.new(70,0,-70))
 check(#controller.state.document.objects==#beforeLine.document.objects+#plan and controller.placing==item,
  "committing the line places the exact preview and keeps placement armed: "..tostring(view.statusMessage))
 local latest=controller.state.document.objects[#controller.state.document.objects]
 check(latest.rotation[2]==plan[#plan].rotation[2] and latest.scale==1.5 and latest.id~="placement_preview",
  "each piece saves its rotation and retained scale with an independent ID")
 controller:history(false)
 check(#controller.state.document.objects==#beforeLine.document.objects,"one Undo removes the complete line")
 controller:history(true)
 check(#controller.state.document.objects==#beforeLine.document.objects+#plan,"one Redo restores the complete line")
 controller:history(false)

 controller.state.selection={}
 view.autoSnapRepeat.Activated:Fire()
 check(not controller.placing and view.statusMessage:find("Select an existing asset",1,true),"auto-snap requires a selection")
 controller:setPlacementMode("Single")
 controller:choose(item)
 controller:place(Vector3.new(-65,0,-70))
 local original=controller:selected()
 controller:perform(function()
  original.rotation={0,25,0}
  original.tint={45,70,95}
  original.solid=false
 end,"Configured the anchor.")
 local saved=State.copy(original)
 local unrelatedSearch=controller.placementTarget
 controller.placementTarget=function() error("Auto-Snap Repeat must use only the selected anchor") end
 view.autoSnapRepeat.Activated:Fire()
 check(controller.placementSource==original.id and controller:selected().id==original.id,"the selected model remains highlighted as the anchor")
 local count=#controller.state.document.objects
 controller:place(Vector3.new(-65,0,-45))
 check(controller.placementPivot~=nil and #controller.state.document.objects==count,"the first click locks a ghost without a write")
 local firstPlan=controller:placementPlan(Vector3.new(-50,0,-45))
 local secondPlan=controller:placementPlan(Vector3.new(-65,0,-40))
 check(firstPlan[1].rotation[2]~=secondPlan[1].rotation[2],"the locked preview rotates toward the pointer")
 local rightClick={UserInputType=Enum.UserInputType.MouseButton2}
 controller:beginCamera(rightClick,controller.view.viewport.AbsolutePosition+Vector2.new(50,50))
 check(not controller.cameraDrag and not controller.placementPivot and controller.placementSource==original.id
  and #controller.state.document.objects==count,"right-click retains the highlighted anchor without a mutation")
 controller.placementCancelInput=nil
 controller:place(Vector3.new(-65,0,-45))
 controller:place(Vector3.new(-50,0,-45))
 local chained=controller:selected()
 check(#controller.state.document.objects==count+1 and controller.placementSource==chained.id and chained.id~=original.id,
  "committing advances the anchor to the new independent asset")
 check(chained.solid and not controller.state:find(original.id).solid,"new auto-snap placements default to solid and preserve the anchor collision setting")
 check(State.equal(controller.state:find(original.id),saved) and chained.scale==saved.scale and State.equal(chained.tint,saved.tint),
  "the existing rotated anchor stays fixed and supplies the copied scale and appearance")
 controller.placementTarget=unrelatedSearch
 controller:history(false)
 controller.placementSettings.mode="Single"
 controller.repeatPlacement=false
 controller.state:restore(priorPlacement)
 controller.state.past,controller.state.future=priorPast,priorFuture
 controller:refresh()

end
do
 local view=controller.view
 local selected=controller:selected()
 check(view.regenerates.Visible and view.regenerationDelay.Text=="5" and view.regenerationDelay.TextEditable,"destructible assets show regeneration enabled with a five-second default")
 view.regenerationDelay.Text="12.5";view.regenerationDelay.FocusLost:Fire()
 view.regenerates.Activated:Fire()
 check(selected.regenerates==false and selected.regenerationDelay==12.5 and not view.regenerationDelay.TextEditable,"checkbox preserves a custom delay when disabled")
 view.regenerates.Activated:Fire()
 check(selected.regenerates and view.regenerationDelay.Text=="12.5","re-enabling restores the custom delay")
 check(view.contactToggle.Visible and selected.contactEffects==nil,"legacy objects show Contact Effects off by default")
 view.contactToggle.Activated:Fire()
 view.contactButtons.damage.control.Activated:Fire()
 view.contactButtons.force.control.Activated:Fire()
 view.contactFields.amount.field.Text="25";view.contactFields.amount.field.FocusLost:Fire()
 check(selected.contactEffects.damage=="Fixed" and selected.contactEffects.force=="Amplified" and selected.contactEffects.amount==25,
  "the inspector edits damage and force independently")
 view.contactButtons.checkpointReset.control.Activated:Fire()
 check(selected.contactEffects.checkpointReset and selected.contactEffects.damage=="Fixed","checkpoint consequences preserve authored damage")
 view.contactToggle.Activated:Fire()
 check(selected.contactEffects==nil and selected.solid,"clearing Contact Effects preserves the asset collision setting")

 view.spinToggle.Activated:Fire()
 check(selected.spin and selected.spin.space=="local" and view.spinFields.pause.field.Visible,"the asset inspector exposes rotation without a path")
 view.spinFields.x.field.Text="1";view.spinFields.x.field.FocusLost:Fire()
 view.spinFields.pause.field.Text="3";view.spinFields.pause.field.FocusLost:Fire()
 check(selected.spin.axis[1]==1 and selected.spin.axis[2]==1 and selected.spin.pause==3,"rotation settings combine axes and set a per-turn pause")
 view.spinSpace.Activated:Fire()
 check(selected.spin.space=="world","axis selector can restore world-space spin")
 view.spinSpace.Activated:Fire()
 view.spinMode.Activated:Fire()
 check(selected.spin.swing==90 and view.spinFields.swing.field.Visible,"selecting Swing opens the angle field with a ninety-degree default")
 view.spinFields.swing.field.Text="55";view.spinFields.swing.field.FocusLost:Fire()
 check(selected.spin.swing==55,"swing angle is saved on the placement")
 view.motionPreview.Activated:Fire();check(controller.motionPreview and controller.motionPreview.spin,"rotation-only assets can be previewed")
 view.motionPreview.Activated:Fire()
 view.motionDraw.Activated:Fire()
 check(controller.motionDraft~=nil,"motion action opens an editable path draft")
 local pointer=Vector2.new(-1000,-1000)
 for _,point in {Vector3.new(62,0,0),Vector3.new(82,0,0),Vector3.new(82,0,20),Vector3.new(63,0,0)} do
  controller:motionInput({},point,pointer)
 end
 check(#controller.scene.motionMarkers==4 and #controller.scene.motionLines==3,"waypoints and connected path render in the scene")
 controller.motionPoint=2;controller:drawMotion()
 view.waypointFields[2].field.Text="12";view.waypointFields[2].field.FocusLost:Fire()
 check(controller.motionDraft.points[2][2]==12-selected.position[2],"the waypoint inspector supports vertical motion without moving the other points")
 view.waypointFields[2].field.Text="0";view.waypointFields[2].field.FocusLost:Fire()
 view.motionDraw.Activated:Fire()
 check(selected.motion and State.equal(selected.motion.points[1],selected.motion.points[4]),"finishing a closed path snaps its endpoint to the start")
 view.motionPreview.Activated:Fire()
 check(controller.motionPreview~=nil,"preview animates the selected native model")
 view.motionPreview.Activated:Fire()
 check(controller.motionPreview==nil and selected.motion.enabled,"stopping preview leaves authored motion enabled")
 view.motionRemove.Activated:Fire()
 check(selected.motion==nil,"removing a path clears the saved placement configuration")
 controller:history(false)
 check(controller:selected().motion~=nil,"removing a path is undoable")
end
do
 local loads=0
 local playground=State.copy(controller.state.document)
 controller.state.selection={}
 playground.id="playground";playground.name="Saved Playground"
 controller.library.request=function(action)
  check(action=="Playground","direct Playground editing uses the existing world loader")
  loads+=1;return {ok=true,document=State.copy(playground),revision=7}
 end
 controller:exit()
 controller:enter({openPlayground=true})
 check(loads==1 and controller.state.document.id=="playground" and not controller.library.frame.Visible,
  "Edit Playground loads the saved world into the viewport")
 controller.state.document.name="Unsaved Playground edit"
 controller:exit()
 controller:enter({openPlayground=true})
 check(loads==1 and controller.state.document.name=="Unsaved Playground edit","reopening Edit Playground keeps the in-session draft")
end
do
 local audio=require("WorldSound")
 local builtin=node("Folder","Builtin",library:FindFirstChild("Templates"))
 local template=node("Model","BW_sound_block",builtin)
 local part=node("Part","Geometry",template)
 part.Shape=Enum.PartType.Block;part.Transparency=.6;part.Size=Vector3.new(8,4,8);part.CFrame=CFrame.new()
 local meta={id="builtin.sound_block",name="Sound Block",model=audio.Asset,size={8,4,8},solid=false,stretchable=true,available=true}
 table.insert(controller.catalog.items,meta)
 controller.catalog.byType[meta.id]=meta;controller.catalog.byPath[meta.model]=meta
 controller:setMode("Move")
 local parent=controller.state.document.objects[1]
 controller:choose(meta);controller:place(Vector3.new(10,0,32))
 local block=controller:selected()
 local view=controller.view
 check(block and block.sound and not block.solid and controller.scene.models[block.id].badge,"sound placement defaults to an editor-only marked volume")
 local volume=controller.scene.models[block.id].model:FindFirstChild("Geometry")
 check(volume.Transparency==.5 and volume.CanQuery,"Sound Blocks render and can be selected as translucent volumes")
 view.soundVisibility.Activated:Fire()
 check(volume.LocalTransparencyModifier==1 and not volume.CanQuery and not controller:selected(),"hiding Sound Blocks also disables picking")
 view.soundVisibility.Activated:Fire()
 check(volume.LocalTransparencyModifier==0 and volume.CanQuery,"showing Sound Blocks restores picking")
 controller.state:select(block.id);controller:refresh()
 view.soundButtons.follow.Activated:Fire()
 view.duplicate.Activated:Fire()
 local duplicate=controller:selected()
 check(duplicate.id~=block.id and State.equal(duplicate.position,block.position) and State.equal(duplicate.sound,block.sound),
  "duplicating with collision following on preserves the starting contact and sound settings")
 controller:history(false);controller.state:select(block.id);controller:refresh()
 block=controller:selected()
 view.solid.Activated:Fire()
 check(not block.solid,"the Sound Block inspector never enables physical collision")
 check(Document.canResize(meta,1) and Document.canResize(meta,2) and Document.canResize(meta,3),"sound triggers expose all three native resize dimensions")
 view.soundButtons.activation.Activated:Fire()
 for _=1,3 do view.soundButtons.filter.Activated:Fire() end
 view.soundButtons.origin.Activated:Fire()
 check(block.sound.activation=="Entry" and block.sound.filter=="Specific" and block.sound.origin=="Trigger","the inspector stores trigger activation, filters and source")
 view.soundButtons.targets.Activated:Fire()
 check(view.sfxPicker.Visible and view.sfxTitle.Text=="Trigger Assets","specific filters open a placed-ID picker")
 view.sfxClose.Activated:Fire()
 controller:lockAttachment(block,parent)
 check(block.attachment and block.attachment.parent==parent.id and view.soundButtons.attach.Text:find(parent.id,1,true),"locking stores the parent ID and displays it in the inspector")
 local pose=State.copy(block.position)
 view.soundButtons.attach.Activated:Fire()
 check(not block.attachment and State.equal(block.position,pose),"detach preserves the world pose")
end
do
 local before=controller.state:snapshot()
 local painting={kind="PaintSoundTrail",before=before,penDown=true,lastStamp=Vector3.zero,previousPixel=Vector2.zero,previousHit=Vector3.zero}
 controller.gesture=painting
 check(controller:gestureBlocksCamera(),"the pointer controls the brush while pressed")
 check(controller:liftPaintPointer() and controller.gesture==painting and painting.lastStamp==Vector3.zero,
  "lifting retains the same audio trigger and its existing stamps")
 check(not controller:gestureBlocksCamera() and painting.previousPixel==nil and painting.previousHit==nil and controller.view.finishPaint.Visible,
  "between strokes the camera is movable, the next stroke starts disconnected, and Finish Painting is visible")
 controller:cancel();controller:refresh()
 check(not controller.view.finishPaint.Visible,"cancel closes the entire pending paint session")
end
do
 local dialog=controller.view.arenaDialog
 local requests={}
 dialog.request=function(action,payload)
  table.insert(requests,{action=action,payload=payload})
  if action=="ArenaGames" then
   return {ok=true,drafts={},worlds={{arenaId="test_world",name="Training Map"},{id="unlinked",name="Saved Draft",revision=2}},publications={},implementations={{
    key="fixture",version=1,executable=false,formatLimits={perTeam=6,total=12},formats={one_vs_one={teams={first=1,second=1}},two_vs_two={teams={first=2,second=2}},three_vs_three={teams={first=3,second=3}}},
    goalHandlers={DestructionPoints={name="Tank destruction scoring",parameters={}},
     ReachScore={name="Reach a score",parameters={target={label="Target score",default=10}}}},
    rules={duration={kind="integer",default=120,min=30,max=900,privateOverride=true,worldOverride=true},
     weapons={kind="boolean",default=true},manual={kind="boolean",default=true},respawn={kind="boolean",default=true,privateOverride=true},
     environmentKills={kind="boolean",default=false},environmentPoints={kind="integer",default=1,min=0,max=100},
     environmentLastAttacker={kind="boolean",default=false},environmentCreditWindow={kind="decimal",default=8,min=0,max=60},
     respawnDelay={kind="integer",default=3,min=0,max=60,worldOverride=true}},
   }}}
  end
  if action=="ArenaSaveMode" then
   local mode=table.clone(payload.mode);mode.id="fixture_mode"
   return {ok=true,draft={revision=1,value=mode}}
  end
  if action=="ArenaPublishMode" then return {ok=true,publication={active=true,revision=2,draftRevision=1}} end
  if action=="ArenaWorld" then
   return {ok=true,world={source={id="fixture",revision=1},revision=0,formats={"one_vs_one"},
    metadata={enabled=false,formats={},modeRules={}},
    modes={{id="fixture_mode",name="Fixture",policy="AnyCompatibleWorld",formats={},rules={},
     objectives={{id="tower",name="North Tower",capability="Destructible",cardinality="One"}},
     targets={north={id="north",name="North Tower",capability="Destructible"},
      south={id="south",name="South Tower",capability="Destructible"}}}}}}

  end
  return {ok=false,message="Test validation feedback"}
 end
 local function control(caption)
  for _,child in dialog.list:GetChildren() do
   if child.Text==caption then return child end
  end
 end
 dialog:openGames()
 check(dialog.frame.Visible and controller.view:isModal(),"Game Mode Manager blocks viewport interactions")
 control("New Fixture (v1)").Activated:Fire()
 local manager=dialog.modeWorkspace
 local function typeInto(field,value)
  field.Text=value
  field:GetPropertyChangedSignal("Text"):Fire()
 end
 local function category(name) manager.railButtons[name].Activated:Fire() end
 check(manager.identity.Text=="Untitled game mode" and manager.rows.description.frame:FindFirstChild("description").MultiLine,
  "a new draft has a persistent header and multiline metadata")
 check(not manager.rows.id,"a new mode does not expose an internal identifier")
 typeInto(manager.rows.name.frame:FindFirstChild("name"),"Fixture Match")
 typeInto(manager.rows.thumbnail.frame:FindFirstChild("thumbnail"),"12345")
 check(manager.scroll:FindFirstChild("ThumbnailPreview").Image=="rbxassetid://12345","valid thumbnail IDs update the preview")
 category("Teams & Players")
 local formats=manager.rows.formats.frame
 check(formats:FindFirstChild("one_vs_one").Position.X.Scale<formats:FindFirstChild("two_vs_two").Position.X.Scale
  and formats:FindFirstChild("two_vs_two").Position.X.Scale<formats:FindFirstChild("three_vs_three").Position.X.Scale,"formats are ordered left to right")
 check(formats:FindFirstChild("one_vs_one"):GetAttribute("Checked"),"new drafts default to 1v1")
 local capacities=manager.scroll:FindFirstChild("CustomFormat")
 typeInto(capacities:FindFirstChild("First"),"1")
 typeInto(capacities:FindFirstChild("Second"),"3")
 category("Combat & Equipment")
 category("Teams & Players")
 capacities=manager.scroll:FindFirstChild("CustomFormat")
 check(capacities:FindFirstChild("Second").Text=="3","pending custom capacities survive switching categories")
 capacities:FindFirstChild("Add").Activated:Fire()
 local custom=manager.scroll:FindFirstChild("teams_1_3")
 check(manager.mode.formats[2].teamSizes[2]==3 and custom and custom:GetAttribute("Checked"),
  "added custom formats appear selected")
 custom.Activated:Fire()
 check(#manager.mode.formats==1 and not manager.scroll:FindFirstChild("teams_1_3"),
  "deselecting a custom format removes it from the draft")
 category("Combat & Equipment")
 check(manager.rows.weapons.frame:FindFirstChild("Default"):GetAttribute("Checked"),"weapons use an actual toggle indicator")
 category("Goals")
 check(manager.scroll:FindFirstChild("AddGoal") and not manager.rows.environmentKills and not manager.scroll:FindFirstChild("GoalName"),
  "a new goal list starts empty with only the add action")
 manager.scroll:FindFirstChild("AddGoal").Activated:Fire()
 check(not manager.scroll:FindFirstChild("ChooseGoal_DestructionPoints"),"scoring stays out of the goal picker")
 manager.scroll:FindFirstChild("ChooseGoal_ReachScore").Activated:Fire()
 local row=manager.scroll:FindFirstChild("GoalListRow")
 check(row and row:FindFirstChild("EditGoal") and row:FindFirstChild("DeleteGoal"),"goals have list-row edit and delete actions")
 typeInto(manager.scroll:FindFirstChild("GoalDescription"),"Destroy opposing tanks.")
 check(row:FindFirstChild("GoalSummary").Text:find("Destroy opposing tanks.",1,true),"custom objective text updates its summary")
 manager.scroll:FindFirstChild("AddGoal").Activated:Fire()
 manager.scroll:FindFirstChild("ChooseGoal_ReachScore").Activated:Fire()
 row=manager.scroll:FindFirstChild("GoalListRow")
 row:FindFirstChild("MoveGoalDown").Activated:Fire()
 check(manager.mode.goals[2].description=="Destroy opposing tanks.","down arrow reorders the goal draft")
 row=manager.scroll:FindFirstChild("GoalListRow")
 row:FindFirstChild("DeleteGoal").Activated:Fire()
 check(#manager.mode.goals==1 and manager.mode.goals[1].kind=="ReachScore","delete removes the selected row's goal")
 manager.scroll:FindFirstChild("GoalListRow"):FindFirstChild("EditGoal").Activated:Fire()
 manager.scroll:FindFirstChild("DestructionScoring"):FindFirstChild("Toggle").Activated:Fire()
 check(manager.mode.goals[2].kind=="DestructionPoints","the separate scoring rule enables the existing scoring handler")
 check(manager.rows.environmentKills and not manager.rows.environmentPoints,"disabled environmental settings are initially hidden")
 manager.rows.environmentKills.frame:FindFirstChild("Default").Activated:Fire()
 check(manager.rows.environmentPoints and not manager.rows.environmentCreditWindow,"enabling environmental kills exposes scoring but keeps fallback settings conditional")
 manager.rows.environmentLastAttacker.frame:FindFirstChild("Default").Activated:Fire()
 check(manager.rows.environmentCreditWindow,"last-attacker attribution exposes its window")
 category("Match Rules")
 local duration=manager.rows.duration.frame
 check(duration:FindFirstChild("HostOverride") and duration:FindFirstChild("WorldOverride"),"override permissions share the setting row")
 typeInto(duration:FindFirstChild("Default"),"29")
 manager.validate.Activated:Fire()
 check(manager.rows.duration.error and manager.railButtons["Match Rules"].Text:find("!",1,true),"invalid value marks its row and category")
 typeInto(manager.rows.duration.frame:FindFirstChild("Default"),"150")
 category("Respawning")
 manager.rows.respawn.frame:FindFirstChild("Default").Activated:Fire()
 check(not manager.rows.respawnDelay,"irrelevant dependent values are hidden")
 manager.rows.respawn.frame:FindFirstChild("HostOverride").Activated:Fire()
 check(manager.rows.respawnDelay and manager.mode.rules.respawn==false,"override permission exposes the dependent rule without changing its default")
 category("World Selection")
 check(not manager.scroll:FindFirstChild("ChooseAssignedWorlds"),"automatic policy hides assignment controls")
 manager.rows.selection.frame.Parent:FindFirstChild("PolicyRow"):FindFirstChild("AssignedWorldsOnly").Activated:Fire()
 local choose=manager.scroll:FindFirstChild("ChooseAssignedWorlds")
 choose.Activated:Fire()
 local picker=manager.worldPicker
 local results=picker:FindFirstChild("WorldResults")
 typeInto(picker:FindFirstChild("SearchWorlds"),"unlinked")
 local unlinked=results:FindFirstChild("AssignedWorldRow")
 check(unlinked and unlinked:GetAttribute("NeedsArenaSetup"),"saved worlds without Arena configuration remain visible")
 unlinked.Activated:Fire()
 check(#manager.mode.selection.worldIds==0 and picker:FindFirstChild("PickerStatus").Text:find("Create and publish a game",1,true),"unconfigured worlds show the exact setup action")
 typeInto(picker:FindFirstChild("SearchWorlds"),"test_world")
 local row=results:FindFirstChild("AssignedWorldRow")
 check(row~=nil,"assigned picker searches by world ID")
 row.Activated:Fire()
 check(row:GetAttribute("Assigned") and #manager.mode.selection.worldIds==0,"assignment is staged until confirmed")
 picker:FindFirstChild("Cancel").Activated:Fire()
 check(not manager.worldPicker and #manager.mode.selection.worldIds==0,"cancel preserves the draft")
 choose.Activated:Fire()
 picker=manager.worldPicker
 typeInto(picker:FindFirstChild("SearchWorlds"),"test_world")
 picker:FindFirstChild("WorldResults"):FindFirstChild("AssignedWorldRow").Activated:Fire()
 picker:FindFirstChild("UseSelectedWorlds").Activated:Fire()
 check(manager.mode.selection.worldIds[1]=="test_world","picker applies the stable Arena world ID")
 local summary=manager.scroll:FindFirstChild("AssignedWorldSummary")
 check(summary and summary.Text=="Training Map" and summary.LayoutOrder>manager.scroll:FindFirstChild("ChooseAssignedWorlds").LayoutOrder,
  "selected worlds are listed below the picker button")
 for _,size in {Vector2.new(1000,670),Vector2.new(640,380),Vector2.new(390,600)} do
  manager.root.AbsoluteSize=size;manager:layout()
  for name in manager.railButtons do
   category(name)
   check(manager.scroll.Size.Y.Scale*size.Y+manager.scroll.Size.Y.Offset>60 and manager.publish.Parent==manager.actions
    and manager.scroll.ScrollingDirection==Enum.ScrollingDirection.Y,"category and pinned actions fit supported layouts")
  end
 end
 category("World Selection")
 manager.validate.Activated:Fire()
 check(requests[#requests].payload.mode.selection.worldIds[1]=="test_world" and requests[#requests].payload.mode.rules.duration==150
  and manager.notice.Text=="Test validation feedback","validation receives pending edits across categories and shows server feedback")
 check(not manager.publish.Interactable,"a dirty draft cannot publish")
 manager.save.Activated:Fire()
 check(manager.revision==1 and not manager:dirty() and manager.publish.Interactable,"saving the complete draft enables the pinned publish action")
 manager.publish.Activated:Fire()
 check(requests[#requests].payload.revision==1 and manager.publish.Text=="Update Publication","publishing uses the saved revision and updates the permanent footer")
 category("General")
 local name=manager.rows.name.frame:FindFirstChild("name")
 check(not manager.rows.id and manager.mode.id=="fixture_mode","the saved draft adopts its server-generated identity")
 typeInto(name,"Pending rename")
 check(controller.view:dismissPresentation() and dialog.frame.Visible and manager.actions:FindFirstChild("DiscardChanges"),"Escape asks before discarding unsaved manager edits")
 manager.actions:FindFirstChild("DiscardChanges").Activated:Fire()
 check(not dialog.frame.Visible,"confirming discard dismisses the manager")
 check(controller.view.arenaWorld==nil,"Global World Settings has no standalone Arena editor")
 check(controller.view.worldProfile and not controller.view.gameRules.Visible,"Global exposes the world profile without game rules")
 dialog:hide()
end

do
 controller:setMode("StartZones")
 local view=controller.view
 view.markerTypes.TeamSpawn.Activated:Fire()
 check(view.startPlacement.Text=="Place Team spawn" and view.markerTypes.RaceStart.Text=="Race start · Required","marker types are directly selectable")
 local markerList=view.markerList
 local race=view.markerSections.race
 check(view.markerSections.general.entries.Visible and not race.entries.Visible,"Global opens General-purpose")
 view:setZoneGame({id="menu_test",rules={raceEnabled=true}})
 check(race.entries.Visible and not view.markerSections.general.entries.Visible,"racing game opens its section")
 local duplicate=view.markerSections.bridges.entries:FindFirstChild("MarkerType_TeamSpawn")
 duplicate.Activated:Fire()
 check(controller.markerKind=="TeamSpawn" and view.startPlacement.Text=="Place Team spawn",
  "a repeated zone uses the same placement action")
 local selected=controller.markerKind
 local selection=controller.state.selection
 race.instructions.Activated:Fire()
 check(view:isModal() and view.zoneGuide.content:GetChildren()[1]:IsA("ScrollingFrame"),"setup opens in a scrolling modal")
 view:dismissPresentation()
 check(not view:isModal() and controller.markerKind==selected and controller.state.selection==selection and race.entries.Visible,"closing instructions preserves the placement choice and section")
 view:setZoneGame(nil)
 local placePosition=view.startPlacement.Position
 markerList.CanvasPosition=Vector2.new(0,140)
 check(markerList:IsA("ScrollingFrame") and view.startPlacement.Parent==view.left and view.startPlacement.Visible
  and view.startPlacement.Position==placePosition,"the marker list scrolls independently of the pinned placement action")
 view:message("Instance name updated.")
 for _,example in {{"ObjectiveZone","destination target"},{"ScoringZone","Zone entry scoring"},{"OccupancyZone","Zone occupancy"},{"ConfigurationZone","Training Grounds"}} do
  local choice=view.markerTypes[example[1]]
  choice.MouseEnter:Fire()
  check(view.status.Text:find(example[2],1,true)~=nil,"the hovered zone explains its purpose in the status bar")
  choice.MouseLeave:Fire()
  check(view.status.Text=="Instance name updated.","leaving a marker restores the status message")
 end
 view.markerTypes.ScoringZone.SelectionGained:Fire()
 check(view.status.Text:find("Zone entry scoring",1,true)~=nil,"gamepad focus previews the same marker description")
 view:message("A newer status.",true)
 view.markerTypes.ScoringZone.SelectionLost:Fire()
 check(view.status.Text=="A newer status.","leaving the preview reveals the latest status")
 controller:setMode("Assets")
 check(not view.startPlacement.Visible,"the pinned marker action is hidden outside marker context")
 controller:setMode("StartZones")

 view.startPlacement.Activated:Fire()
 controller:place(Vector3.new(0,0,0))
 local marker=controller:selected()
 check(marker and marker.kind=="TeamSpawn" and controller.scene.markerBadges[marker.id],"placing a spawn selects and labels the new marker")
 local id=marker.id
 local field=view.markerFields.team.field
 check(field.Visible,"the selected marker inspector shows its registered team field")
 field.Text="bravo";field.FocusLost:Fire()
 check(controller.state:find(id).team=="bravo","editing the inspector updates the document")
 controller:history(false)
 check(controller.state:find(id).team=="alpha","marker property changes use world undo")
 view.markerVisibility.Activated:Fire()
 check(not controller.scene.spawnModels[id] and not controller.scene.markerBadges[id],"hiding markers clears their scene and label")
 view.markerVisibility.Activated:Fire()
 check(controller.scene.spawnModels[id]~=nil,"showing markers restores the saved placement")
 view.markerTypes.SpecificTankStart.Activated:Fire()
 view.startPlacement.Activated:Fire()
 controller:place(Vector3.new(-20,0,20))
 local specificId=controller:selected().id
 check(view.configureSpecificTank.Visible,"the authored start has its own tank configuration action")
 view.configureSpecificTank.Activated:Fire()
 local panel=assert(view.frame:FindFirstChild("SpecificTankConfiguration"))
 local function action(name)
  for _,object in panel:GetDescendants() do
   if object.Name==name and object:IsA("TextButton") then object.Activated:Fire();return end
  end
  error("Missing tank configuration action "..name)
 end
 action("Mobility")
 action("Apply")
 check(controller.state:find(specificId).properties.tank.assembly.Mobility=="mobility.wheels","Apply updates the marker's tank")
 controller:history(false)
 check(controller.state:find(specificId).properties.tank.assembly.Mobility=="mobility.tracks","undo restores its previous configuration")
 controller:history(true)
 check(controller.state:find(specificId).properties.tank.assembly.Mobility=="mobility.wheels","redo restores the authored edit")

 view.markerTypes.ScoringZone.Activated:Fire()
 view.startPlacement.Activated:Fire()
 controller:place(Vector3.new(20,0,20))
 local zoneId=controller:selected().id
 view.zoneVisibility.Activated:Fire()
 local zoneMenu=view.zoneVisibility.Parent.Parent:FindFirstChild("ZonesDropdown")
 zoneMenu:FindFirstChild("ZoneMarker").Activated:Fire()
 check(not controller.scene.spawnModels[zoneId] and controller.scene.spawnModels[id] and controller.state:find(zoneId),
  "hiding a zone removes its viewport geometry without removing the spawn or authored zone")
 zoneMenu:FindFirstChild("AllZones").Activated:Fire()
 check(controller.scene.spawnModels[zoneId]~=nil,"select all restores the zone")
 for _,child in zoneMenu.Parent:GetChildren() do
  if child:IsA("TextButton") then child.Activated:Fire();break end
 end
 do
  local scene=controller.scene
  local Markers=require("GameplayMarkers")
  for _,kind in {"ScoringZone","OccupancyZone","ObjectiveZone"} do
   local zone=if kind=="ScoringZone" then zoneId else controller.state:addMarker(kind,Vector3.new(20,0,25))
   controller.state:select(zone)
   controller:setMode("Resize");controller:refresh()
   check(scene.anchors.ResizeX.CanQuery and scene.anchors.ResizeY.CanQuery and scene.anchors.ResizeZ.CanQuery,
    kind.." exposes all three Resize handles")
   for key,value in {sizeX=30,sizeY=8,sizeZ=14} do
    check(view.fields[key].Visible and view.fields[key].TextEditable,"zone dimension field is enabled")
    view.fields[key].Text=tostring(value);view.fields[key].FocusLost:Fire()
   end
   if kind=="ScoringZone" then
    local anchor=scene.anchors.ResizeX.CFrame.Position
    local previousCamera=scene.camera.CFrame
    scene.camera.CFrame=CFrame.lookAt(anchor+Vector3.new(0,10,36),anchor)
    local function aim(point)
     local pixel=Math.project(scene.camera.CFrame,view.viewport.AbsoluteSize,point,scene.camera.FieldOfView)
     mouse=view.viewport.AbsolutePosition+pixel-GuiService.fullRect.Min
    end
    aim(anchor);controller:begin(click,false)
    check(controller.gesture and controller.gesture.kind=="ZoneTransform","clicking a scoring-zone Resize handle starts a drag")
    local updateCamera=controller.updateCamera
    controller.updateCamera=function() end
    aim(anchor+Vector3.new(4,0,0));controller:step(1/60)
    controller.updateCamera=updateCamera
    check(controller:finishGesture(false) and controller.state:find(zone).properties.width>33,
     "dragging the handle resizes the scoring zone")
    controller:history(false)
    scene.camera.CFrame=previousCamera
   end
   controller:setMode("Scale");controller:refresh()
   check(scene.anchors.Scale.CanQuery and scene.anchors.ScaleX.CanQuery and scene.anchors.ScaleY.CanQuery
    and scene.anchors.ScaleZ.CanQuery,kind.." exposes uniform and per-axis Scale")
   view.fields.scale.Text="2";view.fields.scale.FocusLost:Fire()
   view.fields.scaleZ.Text=".5";view.fields.scaleZ.FocusLost:Fire()
   local entry=controller.state:find(zone)
   check((Markers.scoringZoneSize(entry)-Vector3.new(60,16,14)).Magnitude<.001,"zone scaling updates its effective size")
   controller:setMode("Rotate");controller:refresh()
   view.rotationAxes.Pitch.Activated:Fire();controller:refresh()
   check(scene.anchors.RotatePitch1.CanQuery and view.markerFields.pitch.field.Visible,"zone supports X-axis rotation")
   view.markerFields.pitch.field.Text="25";view.markerFields.pitch.field.FocusLost:Fire()
   view.markerFields.roll.field.Text="15";view.markerFields.roll.field.FocusLost:Fire()
   view.fields.yaw.Text="45";view.fields.yaw.FocusLost:Fire()
   controller:setMode("Move");controller:refresh()
   check(scene.anchors.MoveX.CanQuery and scene.anchors.MoveY.CanQuery and scene.anchors.MoveZ.CanQuery
    and view.markerFields.elevation.field.Visible,"tilted zone supports three Move axes")
   local pose=scene.camera.CFrame
   local pivot=scene.anchors.MoveY.CFrame.Position
   scene.camera.CFrame=CFrame.lookAt(pivot+Vector3.new(25,12,36),pivot)
   local origin=scene.camera.CFrame.Position
   controller:beginZoneTransform(controller.state:find(zone),"MoveY",origin,(pivot-origin).Unit)
   local target=pivot+Vector3.new(0,7,0)
   controller:transformZone(controller.state:find(zone),assert(controller.gesture),origin,(target-origin).Unit)
   check(controller:finishGesture(false),"zone Y drag commits")
   scene.camera.CFrame=pose
   entry=controller.state:find(zone)
   check(entry.properties.elevation and entry.properties.pitch==25 and entry.properties.roll==15 and entry.heading==45,
    "zone movement preserves tilt and heading")
   controller:history(false)
   check(controller.state:find(zone).properties.elevation==nil,"zone movement is undoable")
   controller:history(true)
   check(controller.state:find(zone).properties.elevation~=nil,"zone movement is redoable")
   local exported=require("WorldEditorDocument").export(controller.state.document,controller.catalog)
   for _,saved in Markers.list(exported) do
    if saved.id==zone then
     check(saved.properties.pitch==25 and saved.properties.roll==15 and saved.properties.width==60,"export preserves the zone transform")
    end
   end
  end
  controller.state:select(zoneId)
  controller:setMode("Select");controller:refresh()
  local modeField=view.markerFields.verticalMode.field
  check(modeField.Visible and modeField.Text=="Absolute","legacy zones default to Absolute")
  modeField.Activated:Fire()
  check(Markers.terrainRelative(controller:selected()) and modeField.Text=="Terrain Relative"
   and view.markerFields.bottomOffset.field.Visible and not view.markerFields.elevation.field.Visible,"terrain-relative positioning exposes the terrain offset")
  local zoneRecord=scene.spawnModels[zoneId]
  check(zoneRecord.model:FindFirstChild("TerrainZoneBoundary")~=nil and not zoneRecord.model:FindFirstChild("ArenaZoneVolume"),
   "relative zone draws warped boundary geometry instead of a rectangular volume")
  check(view.contactToggle.Visible and view.contactToggle.Parent==modeField.Parent,"scoring-zone Contact Effects use the normal inspector controls")
  view.contactToggle.Activated:Fire()
  local originalSize=view.frame.AbsoluteSize
  for _,size in {Vector2.new(1440,820),Vector2.new(844,390),Vector2.new(390,670)} do
   view.frame.AbsoluteSize=size;view:layout()
   check(modeField.Visible and view.contactButtons.damage.control.Visible and modeField.Parent.ScrollingEnabled~=false
    and modeField.Parent.Size.Y.Offset>0,"relative zone settings and Contact Effects remain in the scrollable inspector")
  end
  view.frame.AbsoluteSize=originalSize;view:layout()
  for _=1,4 do view.contactButtons.damage.control.Activated:Fire() end
  check(controller:selected().contactEffects.damage=="Destroy","scoring zone configures the existing Destroy contact effect")
  controller:history(false)
  check(controller:selected().contactEffects.damage=="Continuous","contact effects undo through the same history")
  controller:history(true)
  check(controller:selected().contactEffects.damage=="Destroy","contact effects redo")
  local settings=controller.state.document.settings
  local H=require("WorldHeightfield")
  local terrain=settings.terrain or H.new(settings.width,settings.depth)
  local oldTerrain=settings.terrain
  settings.terrain=terrain
  local oldModel=scene.spawnModels[zoneId].model
  local oldSignature=scene.spawnModels[zoneId].terrainSignature
  local x,z=H.cell(terrain,settings.width,settings.depth,controller:selected().position[1],controller:selected().position[3])
  local index=H.index(terrain,x,z);local old=terrain.heights[index]
  terrain.heights[index]=old+16
  scene:syncTerrain(settings,{[1]={math.floor(x/H.Chunk),math.floor(z/H.Chunk)}})
  check(scene.spawnModels[zoneId].model==oldModel and scene.spawnModels[zoneId].terrainSignature~=oldSignature,
   "scoring zone preview refreshes in place when its terrain changes")
  terrain.heights[index]=old;settings.terrain=oldTerrain
  controller:refresh()
  view.contactToggle.Activated:Fire()
  modeField.Activated:Fire()
  check(not Markers.terrainRelative(controller:selected()) and controller:selected().contactEffects==nil,"absolute mode and optional effects can be restored")
  controller:setMode("StartZones")
 end
 local scene=controller.scene
 local record={entry={position={0,0,0},rotation={0,0,0},bounds={30,8,30},scale=1,solid=true},
  item={collider={widthFraction=1,heightFraction=1,depthFraction=1}}}
 local fitted=scene.markerSupport({document=controller.state.document,models={record}},Vector3.new(0,40,0),
  Vector3.new(0,-1,0),Vector3.zero,function(x)return x end)
 check(fitted and fitted.Y==8,"the placement ray picks the fitted asset top")
 local model={}
 record.model=model
 local world={Raycast=function()return {Instance={Parent=model},Position=Vector3.new(2,20,0)} end}
 local sceneData={document=controller.state.document,models={record},world=world}
 local visible,onAsset=scene.markerSupport(sceneData,Vector3.new(0,40,0),Vector3.new(0,-1,0),
  Vector3.zero,function(x)return x end)
 check(onAsset and visible.X==2 and visible.Y==8,"a click on tall visual geometry resolves the fitted top at the clicked coordinates")
 local absent,blocked=scene.markerSupport(sceneData,Vector3.new(0,40,0),Vector3.new(0,-1,0),
  Vector3.zero,function()return 20 end)
 check(not absent and blocked,"a click without support at the snapped point blocks terrain fallback")
 do
  local Geometry=require("WorldObjectGeometry")
  record.entry.rotation={0,0,2}
  local box=Geometry.from(record.entry.position,record.entry.rotation,record.entry.bounds,1)
  local group=require("GameplayMarkers").new("TeamSpawnGroup","slope_preview",0,0)
  group.properties.elevation=Geometry.support(box,0,0,math.huge)
  local height,normal=scene.groupSupport(sceneData,group,group.properties.elevation)
  check(math.abs(height-group.properties.elevation)<.001 and (normal-box.up).Magnitude<.001,"group placement follows the fitted surface normal")
  local originalGroupSupport=scene.groupSupport
  scene.groupSupport=function() return height,normal end
  scene:startPreview(group,true)
  local area=scene.startGhost:FindFirstChild("MarkerArea")
  check(area and (area.CFrame.UpVector-normal).Magnitude<.001,"group overlay tilts onto the selected deck")
  scene:startPreview(nil)
  scene.groupSupport=originalGroupSupport
  record.entry.rotation={0,0,0}
 end
 view.markerTypes.RaceStart.Activated:Fire()
 view.startPlacement.Activated:Fire()
 controller.placementElevation=fitted.Y
 controller:place(fitted)
 check(controller:selected().kind=="RaceStart" and controller:selected().properties.elevation==8,"the start marker saves the picked elevation")
 local raceMarker=controller:selected().id
 local width=view.markerFields.width.field
 controller:setMode("Resize")
 check(width.Visible and not view.fields.sizeX.Visible,"Resize shows the race start Gate width")
 check(scene.anchors.ResizeX.CanQuery and not scene.anchors.ResizeY.CanQuery and not scene.anchors.ResizeZ.CanQuery,
  "race start has one pickable width anchor")
 local startEntry=controller:selected()
 local pivot=scene.anchors.ResizeX.CFrame.Position
 local cameraPose=scene.camera.CFrame
 scene.camera.CFrame=CFrame.lookAt(pivot+Vector3.new(0,10,35),pivot)
 local resize={kind="RaceMarkerResize",handle="ResizeX",field="width",frame={position=startEntry.position,rotation={0,0,0}},
  axis=Vector3.new(1,0,0),size=16,id=raceMarker,before=controller.state:snapshot(),base=require("WorldEditorState").copy(startEntry),
  start=pivot,pivot=pivot}
 local target=pivot+Vector3.new(6,0,0)
 local from=scene.camera.CFrame.Position
 local snapped=controller.state.snap
 controller.state.snap=false
 controller:resizeRaceMarker(startEntry,resize,from,(target-from).Unit)
 controller.state.snap=snapped
 controller.gesture=resize
 check(controller:finishGesture(false) and math.abs(controller:selected().properties.width-28)<.001,
  "dragging the width anchor resizes the gate while leaving it centered")
 controller:history(false)
 scene.camera.CFrame=cameraPose

 width.Text="42";width.FocusLost:Fire()
 check(controller.state:find(raceMarker).properties.width==42,"race start width saves via marker editing")
 controller:history(false)
 check(controller.state:find(raceMarker).properties.width==16,"race start resize supports undo")
 do
  controller:setMode("StartZones")
  controller:refresh()
  local spacing=view.markerFields.spacing.field
  check(not view.markerFields.capacity.field.Visible and spacing.Visible,"the race line derives grid capacity from width")
  width.Text="32";width.FocusLost:Fire()
  spacing.Text="20";spacing.FocusLost:Fire()
  check(controller:selected().properties.width==32 and controller:selected().properties.spacing==20,
   "the inspector saves the grid width and spacing")
  local facing=0
  for _,part in scene.spawnModels[raceMarker].model:GetChildren() do if part.Name=="Facing" then facing+=1 end end
  check(facing==2,"the zone shows both side-by-side starting positions")
  controller:setMode("Resize")
 end
 local finish=controller.state:addMarker("RaceFinish",Vector3.new(35,0,0))
 controller.state:select(finish);controller:refresh()
 check(width.Visible and view.markerFields.depth.field.Visible,"Resize shows finish gate dimensions")
 check(scene.anchors.ResizeX.CanQuery and scene.anchors.ResizeY.CanQuery and scene.anchors.ResizeZ.CanQuery,
  "finish marker has pickable width, height, and depth anchors")
 width.Text="48";width.FocusLost:Fire()
 check(controller.state:find(finish).properties.width==48,"race finish width saves via marker editing")
 local checkpoint=controller.state:addMarker("RaceCheckpoint",Vector3.new(35,0,0))
 controller.state:select(checkpoint);controller:setMode("Move");controller:refresh()
 local moveAnchor=scene.anchors.MoveY
 check(moveAnchor.CanQuery,"checkpoint exposes the vertical Move handle")
 local movePivot=moveAnchor.CFrame.Position
 local originalCamera=scene.camera.CFrame
 scene.camera.CFrame=CFrame.lookAt(movePivot+Vector3.new(0,10,40),movePivot)
 local function aimAt(point)
  local pixel=Math.project(scene.camera.CFrame,view.viewport.AbsoluteSize,point,scene.camera.FieldOfView)
  mouse=view.viewport.AbsolutePosition+pixel-GuiService.fullRect.Min
 end
 aimAt(movePivot)
 controller:begin(click,false)
 check(controller.gesture and controller.gesture.kind=="RaceMarkerMoveY","vertical handle begins checkpoint elevation drag")
 aimAt(movePivot-Vector3.new(0,5,0))
 controller:step(1/60)
 check(controller:finishGesture(false),"vertical move commits the checkpoint")
 local moved=controller.state:find(checkpoint)
 check(moved.properties.elevation and moved.properties.elevation<0 and moved.position[1]==35 and moved.position[3]==0,
  "vertical move sinks the gate without moving its X/Z location")
 controller:history(false)
 check(controller.state:find(checkpoint).properties.elevation==nil,"undo restores the terrain-relative gate")
 scene.camera.CFrame=originalCamera
 controller.state:select(finish);controller:refresh()
 check(moveAnchor.CanQuery,"finish gate also exposes the vertical Move handle")
 controller.state:select(raceMarker);controller:refresh()
 check(not moveAnchor.CanQuery,"race start keeps its support-fitted movement")
 local savedSupport=scene.markerSupport
 local State=require("WorldEditorState")
 local groundMarker=controller.state:find(id)
 local gesture={kind="StartMove",id=id,base=State.copy(groundMarker),before=controller.state:snapshot(),start=Vector3.zero,surface=true}
 scene.markerSupport=function(_,...) return savedSupport(sceneData,...) end
 controller:moveSurfaceMarker(groundMarker,gesture,Vector3.zero,Vector3.new(0,40,0),Vector3.new(0,-1,0))
 check(groundMarker.properties.elevation==8,"dragging a team spawn onto an asset saves its fitted height")
 scene.markerSupport=function()return nil,true end
 controller:moveSurfaceMarker(groundMarker,gesture,Vector3.zero,Vector3.new(0,40,0),Vector3.new(0,-1,0))
 check(groundMarker.properties.elevation==8,"unsupported drag keeps the last valid elevation")
 scene.markerSupport=savedSupport
 controller.gesture=gesture;controller:finishGesture(true)
 check(controller.state:find(id).properties.elevation==nil,"cancel restores the original terrain placement")
 controller.rotationAxis="Pitch"
 controller:setMode("Rotate")
 local raceStart=controller:selected()
 check(scene.rotationAxis=="Yaw" and scene.anchors.Rotate1.CanQuery,"selected marker uses the heading ring even after asset pitch mode")
 local pivot=Vector3.new(0,8,0)
 local turn={kind="MarkerRotate",id=raceStart.id,before=controller.state:snapshot(),base=State.copy(raceStart),
  start=pivot+Vector3.new(10,0,0),pivot=pivot}
 controller:rotateMarker(raceStart,turn,pivot+Vector3.new(0,10,10),Vector3.new(0,-1,0))
 check(math.abs(raceStart.heading-90)<.01 and raceStart.properties.elevation==8,"dragging the ring changes heading and preserves elevation")
 for _,degrees in {120,150,180,210,240,270,300,330,360,390} do
  local angle=math.rad(degrees)
  local pointer=pivot+Vector3.new(math.cos(angle)*10,10,math.sin(angle)*10)
  controller:rotateMarker(raceStart,turn,pointer,Vector3.new(0,-1,0))
  check(math.abs((raceStart.heading-degrees+180)%360-180)<.01,"continuous marker rotation passes "..degrees.." degrees without reversing")
 end
 controller.gesture=turn;controller:finishGesture(false)
 controller:history(false)
 check(controller:selected().heading==0,"marker rotation can be undone")
 controller.rotationAxis="Yaw"
end

(function()
 local view=controller.view
 controller:setMode("Assets")
 check(view.shapeTools.Visible,"shape controls are visible in Assets")
 view.shapeButtons.Rectangle.Activated:Fire()
 view.shapeColor.Activated:Fire()
 check(view:isModal(),"shape color picker blocks viewport tools")
 local hexField,done
 for _,instance in view.frame:GetDescendants() do
  if instance.Name=="ShapeColorPreview" then hexField=instance end
  if instance.Name=="Done" and instance.Parent.Name=="ShapePickerControls" then done=instance end
 end
 hexField.Text="#11E795"
 done.Activated:Fire()
 check(not view:isModal(),"confirming the shape color closes the picker")
 view.shapeColor.Activated:Fire()
 check(hexField.Text:upper()=="#11E795","reopening the picker restores the chosen drawing color")
 done.Activated:Fire()
 controller:place(Vector3.new(20,12,20))
 controller:place(Vector3.new(50,12,50))
 local entry=controller:selected()
 check(entry and entry.shape and entry.shape.color[2]==231 and entry.position[2]==12,"drawn rectangle uses the selected arbitrary color and first point elevation")
 local shapeId=entry.id
 view.shapeColor.Activated:Fire()
 hexField.Text="#113399"
 done.Activated:Fire()
 check(controller.state:find(shapeId).shape.color[2]==51,"picker recolors the selected drawn asset")
 controller:history(false)
 check(controller.state:find(shapeId).shape.color[2]==231,"shape recoloring is undoable")
 controller:setMode("Resize")
 check(view.fields.sizeX.TextEditable and view.fields.sizeY.TextEditable and view.fields.sizeZ.TextEditable,"drawn rectangle exposes the three local dimensions")
 view.fields.sizeX.Text="42"
 view.fields.sizeX.FocusLost:Fire()
 view.fields.sizeY.Text="2"
 view.fields.sizeY.FocusLost:Fire()
 local resized=controller.state:find(shapeId)
 local visual=controller.scene.models[shapeId].model:FindFirstChild("ShapeFace")
 check(math.abs(resized.stretch[1]*30-42)<.001 and (visual.Size-Vector3.new(42,2,30)).Magnitude<.001,"rectangle redraws at the edited width and thickness")
 controller:history(false)
 check(controller.state:find(shapeId).stretch[2]==1,"rectangle resize is undoable")
 controller:setMode("Assets")
 view.shapeButtons.Circle.Activated:Fire()
 controller:place(Vector3.new(60,0,55))
 controller:place(Vector3.new(72,0,67))
 local circleId=controller:selected().id
 controller:setMode("Resize")
 check(controller.scene.anchors.ResizeX.CanQuery and controller.scene.anchors.ResizeY.CanQuery and controller.scene.anchors.ResizeZ.CanQuery,
  "circle exposes all three resize handles")
 view.fields.sizeX.Text="20";view.fields.sizeX.FocusLost:Fire()
 view.fields.sizeY.Text="15";view.fields.sizeY.FocusLost:Fire()
 view.fields.sizeZ.Text="8";view.fields.sizeZ.FocusLost:Fire()
 controller:setMode("Scale")
 check(view.fields.scaleX.Visible and controller.scene.anchors.ScaleX.CanQuery and controller.scene.anchors.Scale.CanQuery,
  "scale exposes both uniform and independent handles and numeric factors")
 local scene=controller.scene
 local oldPick,oldPointer,oldScene=scene.pick,controller.pointer,view.isScene
 local anchor=scene.anchors.ScaleX.CFrame.Position
 local shift=0
 view.isScene=function() return true end
 scene.pick=function() return nil,"ScaleX" end
 controller.pointer=function()
  return anchor,anchor+Vector3.new(shift,0,20),Vector3.new(0,0,-1),Vector2.new(200,180)
 end
 local finger={KeyCode="Unknown",UserInputType=Enum.UserInputType.Touch,Position=Vector3.new(200,180,0)}
 local beforeTouch=controller:selected().stretch[1]
 controller:begin(finger,false)
 check(controller.gesture and controller.gesture.touch==finger,"touch captures the selected primitive's scale handle")
 shift=2
 controller:step(1/60)
 UIS.InputEnded:Fire(finger)
 scene.pick,controller.pointer,view.isScene=oldPick,oldPointer,oldScene
 check(not controller.gesture and controller:selected().stretch[1]>beforeTouch,"touch drag commits from the same axis handle")
 view.fields.scale.Text="2";view.fields.scale.FocusLost:Fire()
 view.fields.scaleZ.Text="0.5";view.fields.scaleZ.FocusLost:Fire()
 controller:history(false);controller:history(true)
 check(controller.state:find(circleId).stretch[3]==.5 and controller.state:find(circleId).scale==2,"undo and redo preserve independent and uniform scales")
 controller:duplicateSelection()
 check(controller:selected().id~=circleId and controller:selected().stretch[3]==.5,"duplicate retains the transformed circle")
 controller:deleteSelection()
 controller.state.selection={[circleId]=true}
 controller:deleteSelection()
 controller:setMode("Assets")
 local stripeStart=controller.state:addMarker("RaceStart",Vector3.new(0,0,-39))
 controller:refresh()
 view.shapeButtons.PaintRectangle.Activated:Fire()
 local realSupport=controller.scene.markerSupport
 local sampled
 controller.scene.markerSupport=function(_,_,_,_,snap)
  sampled=snap(2.75)
  return Vector3.new(0,8,-39),true
 end
 local support=controller:pointer(view.viewport.AbsolutePosition+view.viewport.AbsoluteSize*.5)
 controller.scene.markerSupport=realSupport
 check(support and support.Y==8 and sampled==2.75,"paint targets fitted track height with unsnapped coordinates")
 local input={UserInputType=Enum.UserInputType.MouseButton1}
 local first,last=Vector3.new(-30,0,-40),Vector3.new(30,0,-38.5)
 local pointer,inputPoint,sceneCheck=controller.pointer,controller.inputPoint,view.isScene
 controller:beginShapePointer(first,input,Vector2.zero)
 controller.pointer=function() return last,nil,nil,Vector2.new(80,10) end
 controller.inputPoint=function() return Vector2.new(80,10) end
 view.isScene=function() return true end
 check(controller:endShapePointer(input),"releasing a dragged rectangle commits the shape")
 controller.pointer,controller.inputPoint,view.isScene=pointer,inputPoint,sceneCheck
 local stripe=controller:selected()
 check(stripe and stripe.shape and not stripe.solid and stripe.bounds[1]==60 and stripe.bounds[3]==1.5,
  "paint rectangles keep narrow widths and use drive-over collision settings")
 check(controller.state:find(stripeStart) and controller.scene.spawnModels[stripeStart],
  "paint and a race start can be placed at the same location")
 local exported=Document.export(controller.state.document,controller.catalog)
 local exportedStripe
 for _,object in exported.objects do if object.id==stripe.id then exportedStripe=object;break end end
 check(exportedStripe and not exportedStripe.solid,"an overlapping stripe stays non-solid when exported")
 local stripeId=stripe.id
 controller:setMode("Resize")
 check(controller:selected().id==stripeId and view.fields.sizeX.TextEditable,"paint rectangles remain selected and resizable")
 controller:history(false)
 check(not controller.state:find(stripeId),"undo removes the last placed paint rectangle")
 controller:setMode("Select")
 check(not view.shapeTools.Visible,"shape controls are hidden outside Assets")
 controller:setMode("Terrain")
 view.worldSpeed.Grass.Text="35";view.worldSpeed.Grass.FocusLost:Fire()
 check(controller.state.document.settings.terrain.speed.Grass==35,"World Settings saves terrain speed defaults")
 view.surfaceTools.Pavement.Activated:Fire()
 check(view.brushSpeed.Visible,"physical terrain paint shows a separate patch speed")
 view.brushSpeed.Text="120";view.brushSpeed.FocusLost:Fire()
 check(controller.brush.speed.Pavement==120,"terrain brush accepts boosts above 100%")
 local colorShield=view.frame:FindFirstChild("ShapeColorPicker")
 local pickerBody=colorShield:FindFirstChild("ShapeColorControls")
 local pickerPanel=hexField.Parent
 local hue=pickerPanel:FindFirstChild("ShapeHue")
 local plane=pickerPanel:FindFirstChild("ShapeSaturationValue")
 pickerBody.AbsolutePosition=Vector2.new(20,20);pickerBody.AbsoluteSize=Vector2.new(220,210)
 hue.AbsolutePosition=Vector2.new(30,145);hue.AbsoluteSize=Vector2.new(180,18)
 plane.AbsolutePosition=Vector2.new(30,50);plane.AbsoluteSize=Vector2.new(180,99)
 view.worldPaintColor.Activated:Fire()
 local oldColorInset=GuiService.fullRect
 GuiService.fullRect={Min=Vector2.new(0,-20),Max=Vector2.new(1920,1060)}
 local hueInput={KeyCode=Enum.KeyCode.Unknown or "Unknown",UserInputType=Enum.UserInputType.MouseButton1,Position=Vector3.new(90,170,0)}
 hue.InputBegan:Fire(hueInput);colorShield.InputBegan:Fire(hueInput);UIS.InputEnded:Fire(hueInput)
 local touch={KeyCode=Enum.KeyCode.Unknown or "Unknown",UserInputType=Enum.UserInputType.Touch,Position=Vector3.new(170,95,0)}
 plane.InputBegan:Fire(touch);colorShield.InputBegan:Fire(touch)
 touch.Position=Vector3.new(200,85,0)
 UIS.InputChanged:Fire(touch);UIS.InputEnded:Fire(touch)
 local chosen=tonumber(hexField.Text:sub(2),16)
 check(view:isModal() and chosen~=0xFFFFFF and controller.worldPaintColor==0xFFFFFF,"graphical drag previews color and keeps the committed brush and modal open")
 done.Activated:Fire()
 check(controller.worldPaintColor==chosen and not view:isModal(),"Done commits the graphical selection")
 view.worldPaintColor.Activated:Fire()
 plane.InputBegan:Fire(touch);UIS.InputEnded:Fire(touch)
 check(view:dismissPresentation() and controller.worldPaintColor==chosen,"Cancel restores the confirmed terrain color")
 view.worldPaintColor.Activated:Fire()
 colorShield.InputBegan:Fire({UserInputType=Enum.UserInputType.MouseButton1,Position=Vector3.new(300,90,0)})
 check(not view:isModal() and controller.worldPaintColor==chosen,"outside clicks cancel without committing")
 GuiService.fullRect=oldColorInset
 view.worldPaintColor.Activated:Fire()
 hexField.Text="#ABC123";hexField.FocusLost:Fire();done.Activated:Fire()
 check(controller.brush.operation=="WorldPaint" and view.brushFields.paintRadius.Visible,"terrain color picker activates the paint brush")
 check(view.worldPaintColor.Text:find("#ABC123",1,true)~=nil,"the selected color is visible in the terrain inspector")
 view.eraseWorldPaint.Activated:Fire()
 view.worldPaint.Activated:Fire()
 check(controller.brush.operation=="WorldPaint" and controller.worldPaintColor==0xABC123,"returning from erase preserves the chosen color")
 local terrain=require("WorldHeightfield")
 local settings=controller.state.document.settings
 controller.terrainStroke={before=controller.state:snapshot(),field=settings.terrain or terrain.new(settings.width,settings.depth)}
 controller:paintTerrain(Vector3.new(0,0,0),.05)
 controller:paintTerrain(Vector3.new(8,0,0),.05)
 controller:finishTerrain(false)
 check(controller.state.document.settings.terrain.markings["2:0"]==0xABC123,"custom paint fills intervening cells in a single stroke")
 local oldPointer,oldIsScene,oldKeys=controller.pointer,view.isScene,UIS.IsKeyDown
 view.isScene=function() return true end
 controller.pointer=function() return Vector3.new(28,12,0),Vector3.new(28,30,0),Vector3.new(0,-1,0),Vector2.zero end
 UIS.IsKeyDown=function(_,key) return key==Enum.KeyCode.LeftShift end
 controller.brush.paintRadius=3
 controller:begin({UserInputType=Enum.UserInputType.MouseButton1},false)
 controller.pointer,view.isScene,UIS.IsKeyDown=oldPointer,oldIsScene,oldKeys
 local marks=controller.state.document.settings.terrain.markings
 check(marks["8:1"]==0xABC123 and marks["13:0"]==0xABC123,"Shift-click draws the full line using the current brush radius")
 check(controller.terrainStroke==nil and controller.paintLineAnchor.X==28,"Shift-click completes a single stroke and chains from its endpoint")
 controller:history(false)
 check(controller.state.document.settings.terrain.markings["8:1"]==nil and controller.state.document.settings.terrain.markings["2:0"]==0xABC123,
  "one Undo removes the straight line and preserves the preceding paint")
 controller.brush.paintRadius=1

 view.eraseWorldPaint.Activated:Fire()
 settings=controller.state.document.settings
 controller.terrainStroke={before=controller.state:snapshot(),field=settings.terrain}
 controller:paintTerrain(Vector3.new(4,0,0),.05)
 controller:finishTerrain(false)
 check(controller.state.document.settings.terrain.markings["2:0"]==nil,"paint eraser clears the selected cell")
 controller:history(false)
 check(controller.state.document.settings.terrain.markings["2:0"]==0xABC123,"undo restores the erased custom color")
 controller:history(false)
 view.worldPaint.Activated:Fire()
 view.brushFields.paintRadius.Text="30";view.brushFields.paintRadius.FocusLost:Fire()
 check(controller.brush.paintRadius==30,"numeric input sets an intermediate radius")
 local sliderTrack
 for _,descendant in view.paintRadiusSlider:GetDescendants() do
  if descendant:IsA("TextButton") and descendant.Text=="" then sliderTrack=descendant;break end
 end
 sliderTrack.AbsolutePosition=Vector2.zero;sliderTrack.AbsoluteSize=Vector2.new(180,30)
 local pointerInput={UserInputType=Enum.UserInputType.MouseButton1,KeyCode="Unknown",Position=Vector3.new(180,15,0)}
 sliderTrack.InputBegan:Fire(pointerInput);UIS.InputEnded:Fire(pointerInput)
 check(controller.brush.paintRadius==100 and view.brushFields.paintRadius.Text=="100","shared slider reaches the 100-stud maximum")
 local originalSize=view.frame.AbsoluteSize
 for _,size in {Vector2.new(1440,820),Vector2.new(390,670)} do
  view.frame.AbsoluteSize=size;view:layout()
  check(view.brushPanel.Visible and view.brushPanel.ScrollingEnabled~=false and view.paintRadiusSlider.Visible and view.brushFields.paintRadius.Visible,
   "paint controls stay in a scrollable panel at desktop and compact sizes")
 end
 view.frame.AbsoluteSize=originalSize;view:layout()
 controller.scene:brushFootprint(Vector3.zero,controller.brush.paintRadius)
 local rim=controller.scene.brushLines[1]
 local rimPoint=rim.CFrame.Position
 check(rim.Transparency==0 and math.abs(Vector2.new(rimPoint.X,rimPoint.Z).Magnitude-100)<.2,"preview outline matches the 100-stud radius")
 settings=controller.state.document.settings
 local historyCount=#controller.state.past
 controller.terrainStroke={before=controller.state:snapshot(),field=settings.terrain}
 controller:paintTerrain(Vector3.zero,.05)
 controller:paintTerrain(Vector3.new(2,0,0),.05)
 controller:finishTerrain(false)
 check(#controller.state.past==historyCount+1 and controller.state.document.settings.terrain.markings["50:0"]==0xABC123,
  "large continuous brush uses one history entry and covers both stamps")
 controller:history(false)
 check(not (controller.state.document.settings.terrain.markings or {})["50:0"],"undo removes the entire large stroke")
 controller:history(true)
 check(controller.state.document.settings.terrain.markings["50:0"]==0xABC123,"redo restores the entire large stroke")
 controller:history(false)
 view.brushFields.paintRadius.Text="1";view.brushFields.paintRadius.FocusLost:Fire()
 controller:setMode("Select")

end)()
do
 local view=controller.view
 local document=Document.editorFresh()
 document.id="layered_bridges"
 controller:replaceDocument(document)
 controller:setMode("Assets")
 local function rectangle(name,x0,x1)
  view.shapeButtons.Rectangle.Activated:Fire()
  controller:place(Vector3.new(x0,12,-20))
  controller:place(Vector3.new(x1,12,20))
  local entry=controller:selected()
  controller:perform(function() entry.name=name end,"Named platform.")
  return entry.id
 end
 rectangle("Left platform",-45,-15)
 local bridge=rectangle("Bridge",-15,15)
 rectangle("Right platform",15,45)
 controller.state:select(bridge)
 local baseColor=State.copy(controller:selected().shape.color)
 local function dialogButton(text)
  for _,panel in {view.authoringDropdown,view.gameDropdown,view.arenaDialog.list} do
   for _,node in panel:GetDescendants() do
    if node:IsA("TextButton") and node.Text==text then return node end
   end
  end
  error("Missing context action "..text)
 end
 local function game(name,category)
  view.authoringContext.Activated:Fire()
  dialogButton("+ New Game").Activated:Fire()
  local modal=view.arenaDialog
  local outside=modal.frame:FindFirstChild("CancelOutside")
  check(modal.panel.Active and modal.panel.ZIndex>outside.ZIndex,"New Game controls are above the backdrop")
  outside.Activated:Fire()
  check(modal.frame.Visible and modal.close.Text=="Cancel","clicking the backdrop leaves New Game open")
  for _,node in view.arenaDialog.list:GetChildren() do
   if node:IsA("TextBox") then node.Text=if node.PlaceholderText=="Game name" then name else category end
  end
  dialogButton("Create game").Activated:Fire()
  return controller.gameContexts.active
 end
 local function context(caption)
  view.authoringContext.Activated:Fire()
  dialogButton(caption).Activated:Fire()
 end
 local focus,distance=controller.focus,controller.distance
 local a=game("Game A","Bridges")
 check(view.authoringContext.Text=="Game A" and controller:selected().id==bridge and controller.focus==focus and controller.distance==distance,
  "switching contexts preserves the selection and camera")
 view.applyShapeColor("1248A0")
 local colorA=State.copy(controller:selected().shape.color)
 check(view.objectActions.Text:find("Overridden",1,true),"inspector identifies game overrides")
 local b=game("Game B","Racing")
 check(controller:selected().id==bridge and State.equal(controller:selected().shape.color,baseColor),"new sibling inherits Global")
 view.deleteCommand.Activated:Fire()
 check(not controller.state:find(bridge),"game deletion excludes the inherited bridge locally")
 context("Global")
 check(controller.state:find(bridge) and State.equal(controller.state:find(bridge).shape.color,baseColor),"Global retains the bridge and its color")
 controller.state:select(bridge)
 controller:setMode("Resize")
 view.fields.sizeX.Text="38"
 view.fields.sizeX.FocusLost:Fire()
 context("Game A")
 local resized=controller.state:find(bridge)
 check(resized and math.abs(resized.bounds[1]*resized.stretch[1]-38)<.001 and State.equal(resized.shape.color,colorA),
  "the game inherits Global dimensions and keeps its color")
 controller:history(false)
 check(State.equal(controller.state:find(bridge).shape.color,baseColor) and controller.state:find(bridge).stretch[1]>1,
  "game undo after changing Global undoes only game color")
 controller:history(true)
 check(State.equal(controller.state:find(bridge).shape.color,colorA),"game redo restores only the game override")
 view.restoreInheritance.Activated:Fire()
 dialogButton("Color").Activated:Fire()
 check(State.equal(controller.state:find(bridge).shape.color,baseColor),"restore individual Color returns to Global")
 controller:history(false)
 check(State.equal(controller.state:find(bridge).shape.color,colorA),"undo restores the override")
 context("Game B")
 check(not controller.state:find(bridge),"sibling excluded bridge stays absent after Global changes")
 view.gameMenu.Activated:Fire()
 dialogButton("Excluded objects").Activated:Fire()
 dialogButton("Restore Bridge").Activated:Fire()
 view.arenaDialog:hide()
 check(State.equal(controller.state:find(bridge),controller.gameContexts.globalState:find(bridge)),"restored bridge has current inherited properties")
 controller:setMode("Assets")
 local localRamp=rectangle("Game B ramp",55,75)
 check(view.objectActions.Text:find("Game only",1,true) and not controller.gameContexts.globalState:find(localRamp),
  "a game-local addition never enters Global")
 view.gameMenu.Activated:Fire()
 dialogButton("Manage This Game").Activated:Fire()
 dialogButton("Duplicate game").Activated:Fire()
 check(view.authoringContext.Text=="Game B copy" and not controller.state:find(localRamp)
  and #controller.state.document.objects==4,"duplicate allocates distinct IDs for game-local additions")
 view.gameMenu.Activated:Fire()
 dialogButton("Manage This Game").Activated:Fire()
 for _,node in view.arenaDialog.list:GetChildren() do
  if node:IsA("TextBox") and node.PlaceholderText=="Game name" then node.Text="Spare Course" end
 end
 dialogButton("Apply").Activated:Fire()
 check(view.authoringContext.Text=="Spare Course","rename updates the context label")
 view.gameMenu.Activated:Fire()
 dialogButton("Manage This Game").Activated:Fire()
 dialogButton("Delete game…").Activated:Fire()
 for _,node in view.frame:GetDescendants() do
  if node.Name=="Leave" and node.Text=="Delete Game" then node.Activated:Fire();break end
 end
 check(not controller.gameContexts.active and #controller.gameContexts.games==2,"confirmed game deletion returns to Global without affecting siblings")
 controller.state:select(bridge)
 view.deleteCommand.Activated:Fire()
 check(controller.state:find(bridge)~=nil,"Global deletion waits for confirmation with games present")
 view:dismissPresentation()
 local library=controller.library
 local previous=library.request
 local savedGlobal,savedGames
 library.request=function(action,payload)
  if action=="Save" then
   savedGlobal=State.copy(payload.document);return {ok=true,revision=1,document=savedGlobal}
  elseif action=="SaveAuthoring" then
   check(payload.worldRevision==1 and payload.revision==0,"game save follows acknowledged Global revision")
   savedGames=State.copy(payload.document);return {ok=true,revision=1,document=savedGames}
  elseif action=="LoadEditing" then
   return {ok=true,document=savedGlobal,revision=1,authoring={revision=1,document=savedGames}}
  end
  return previous(action,payload)
 end
 library:open(controller.gameContexts:global(),"save")
 check(savedGames and #savedGames.games==2 and savedGames.games[1].id==a and savedGames.games[2].id==b
   and #savedGames.games[1].overrides==1 and #savedGames.games[1].overrides[1].properties==1
   and savedGames.games[1].overrides[1].properties[1].path=="shape.color",
  "save writes only the bridge color override alongside the Global world")
 library:hide()
 controller:replaceDocument(Document.editorFresh())
 library:open(controller.gameContexts:global())
 library.editingAuthoring=true
 library:run(function(epoch) library:loadWorld({id=document.id},epoch) end)
 library:hide()
 library.request=previous
 context("Game A")
 check(State.equal(controller.state:find(bridge).shape.color,colorA) and controller.state:find(bridge).stretch[1]>1,
  "reopen restores the saved override and inherited dimensions")
 context("Game B")
 check(State.equal(controller.state:find(bridge),controller.gameContexts.globalState:find(bridge)),
  "reopen restores the sibling bridge and its inheritance")
 local timers={}
 local originalDelay=task.delay
 task.delay=function(seconds,callback)
  if seconds==.5 then table.insert(timers,callback) else originalDelay(seconds,callback) end
 end
 local function drain()
  local batch=timers;timers={}
  for _,callback in batch do callback() end
 end
 local edits={}
 local gameRevision=1
 local globalRevision=1
 local loseGame,loseGlobal=false,false
 local gameReceipt,globalReceipt
 library.request=function(action,payload)
  table.insert(edits,{action=action,payload=State.copy(payload)})
  if action=="Save" then
   if globalReceipt and globalReceipt.revision==payload.revision then
    check(globalReceipt.requestId==payload.requestId,"Global retries the original write intent")
    return {ok=true,revision=globalRevision,document=savedGlobal}
   end
   check(payload.revision==globalRevision,"Global writes are serialized at the acknowledged revision")
   globalRevision+=1;savedGlobal=State.copy(payload.document)
   if loseGlobal then loseGlobal=false;globalReceipt=State.copy(payload);error("Global acknowledgement lost",0) end
   return {ok=true,revision=globalRevision,document=savedGlobal}
  elseif action=="SaveAuthoring" then
   if gameReceipt and gameReceipt.revision==payload.revision then
    check(gameReceipt.requestId==payload.requestId,"the game retry retains its receipt")
    return {ok=true,revision=gameRevision,document=savedGames}
   end
   check(payload.worldRevision==globalRevision and payload.revision==gameRevision,"games save against independently acknowledged revisions")
   gameRevision+=1;savedGames=State.copy(payload.document)
   if loseGame then loseGame=false;gameReceipt=State.copy(payload);error("Game acknowledgement lost",0) end
   return {ok=true,revision=gameRevision,document=savedGames}
  end
  error("Unexpected autosave action: "..action)
 end
 controller.state:select(bridge)
 controller:perform(function() controller:selected().name="Bridge edit one" end,"Renamed")
 controller:perform(function() controller:selected().name="Bridge edit two" end,"Renamed")
 check(#edits==0,"rapid authoring changes wait for the debounce")
 drain()
 check(#edits==1 and edits[1].action=="SaveAuthoring"
  and edits[1].payload.document.games[2].overrides[1].properties[1].value=="Bridge edit two","one game write contains the last debounced edit")
 controller:history(false)
 drain()
 check(savedGames.games[2].overrides[1].properties[1].value=="Bridge edit one","undo remains scoped after autosave")
 controller:history(true)
 drain()
 check(savedGames.games[2].overrides[1].properties[1].value=="Bridge edit two","redo persists the latest scoped values")
 controller:perform(function() controller:selected().name="Flush before switching" end,"Renamed")
 local beforeSwitch=#edits
 controller.gameContexts:requestSwitch(a)
 check(controller.gameContexts.active==a and #edits==beforeSwitch+1
  and savedGames.games[2].overrides[1].properties[1].value=="Flush before switching",
  "switch waits for the prior game's pending changes")
 drain()
 controller.gameContexts:switch(nil)
 controller.state:select(bridge)
 controller:perform(function() controller:selected().name="New Global bridge name" end,"Renamed")
 loseGlobal=true
 drain()
 check(view.saveStatus.Text:find("Save failed",1,true) and library.revisions[document.id]==1,"unconfirmed Global write does not advance client revision")
 library:flush()
 check(library.revisions[document.id]==2 and view.saveStatus.Text=="Saved — Revision 2","retry confirms a committed Global without a duplicate revision")
 -- Make both scopes dirty in one queued snapshot, as can happen when reopening a
 -- legacy draft or after a prior failed flush.
 controller:perform(function() controller:selected().hp=225 end,"Global max HP")
 controller.gameContexts:switch(a)
 controller.state:select(bridge)
 controller:perform(function() controller:selected().name="Game A pending" end,"Renamed")
 loseGame=true
 local beforeFailure=#edits
 drain()
 check(#edits==beforeFailure+2 and edits[beforeFailure+1].action=="Save"
  and edits[#edits].action=="SaveAuthoring" and view.saveStatus.Text:find("Save failed",1,true),
  "partial save confirms Global while retaining the unacknowledged game write")
 local beforeRetry=#edits
 library:flush()
 check(#edits==beforeRetry+1 and edits[#edits].action=="SaveAuthoring"
  and not library:hasUnsavedGames(),"retry sends only the unacknowledged game configuration")
 local beforeExplicit=#edits
 library:open(controller.gameContexts:global(),"save")
 check(#edits==beforeExplicit and library.status.Text=="Saved — Revision 3","explicit Save acknowledges even an unchanged revision")
 check(library.save.Text=="Save again" and view.status.Text:find("World saved successfully",1,true)~=nil,
  "explicit Save confirms success in the dialog and editor")
 library.backdrop.Activated:Fire()
 check(not library.frame.Visible and controller.state:find(bridge)~=nil,"outside click cancels the dismissible save dialog without editing the scene")
 controller.state:select(bridge)
 controller:perform(function() controller:selected().name="First in-flight edit" end,"Renamed")
 local normal=library.request
 local stopOnce=true
 library.request=function(action,payload)
  if action=="SaveAuthoring" and stopOnce then stopOnce=false;coroutine.yield() end
  return normal(action,payload)
 end
 local worker=coroutine.create(function() library:flush() end)
 check(coroutine.resume(worker) and library.writing,"test pauses the transport during an actual write")
 controller:perform(function() controller:selected().name="Newest in-flight edit" end,"Renamed")
 controller.gameContexts:requestSwitch(b)
 check(controller.gameContexts.active==a,"context stays put while a write is in flight")
 library:open(controller.gameContexts:global(),"save")
 check(library.status.Text:find("Another world operation is in progress",1,true)~=nil,
  "Save explains why it cannot start during a pending context switch")
 library:hide()
 local completed,detail=coroutine.resume(worker)
 check(completed and controller.gameContexts.active==b and not library.writing
  and savedGames.games[1].overrides[1].properties[1].value=="Newest in-flight edit",
  "queued switch drains the newest edit to the original game before switching: "..tostring(detail))
 controller.state:select(bridge)
 controller:setMode("Physics")
 controller:refresh()
 check(view.instanceNameLabel.Text=="Name" and view.fieldLabels.hp.Text=="Max HP","inspector uses plain Name and Max HP labels")
 if not controller:selected().destructible then view.destructible.Activated:Fire() end
 if not view.durabilityExpanded then view.durabilityToggle.Activated:Fire() end
 check(not view.durabilityFields.initialHealth.field.Visible,"starting health is hidden by default")
 view.startingHealthToggle.Activated:Fire()
 view.durabilityFields.initialHealth.field.Text="40"
 view.durabilityFields.initialHealth.field.FocusLost:Fire(false)
 check(controller:selected().durability.initialHealth==40,"focus loss commits the optional starting health")
 view.destructionBehavior.Activated:Fire()
 view.behaviorChoices.DisableSupport.Activated:Fire()
 check(controller:selected().durability.behavior=="DisableSupport" and not view.durabilityFields.replacement.field.Visible,
  "descriptive behavior dropdown commits the choice and hides irrelevant settings")
 view.damageSources.Activated:Fire()
 check(view.damageSourceChoices.Projectile.Text:find("Weapon projectiles",1,true)~=nil,"damage source dropdown uses descriptive names")
 local corrected=library.request
 library.request=function(action,payload)
  if action=="SaveAuthoring" then return {ok=false,message="Invalid game edit",writeAttempted=false} end
  return corrected(action,payload)
 end
 drain()
 check(not library.authoringPending[document.id] and library:hasUnsavedGames(),"definitive validation failure leaves edits pending without locking an invalid request")
 library.request=corrected
 library:flush()
 check(not library:hasUnsavedGames(),"retry saves the editable draft after a rejected request")
 local gameplay=controller.gameEditor
 gameplay.schema=require("ArenaDefinitions").new():describe()[1]
 local platform=controller.state.document.objects[1]
 local platformId=platform.id
 controller:perform(function() platform.destructible=false end,"Unprotected platform")
 drain()
 controller.state:select(platformId)
 controller:refresh()
 check(view.gameRules.Visible and view.gameObjectRules.Visible and view.gameReadiness.Visible,"active game exposes contextual gameplay and setup controls")
 view.gameObjectRules.Activated:Fire()
 dialogButton("Add Asset condition").Activated:Fire()
 check(controller.state:find(platformId).destructible and not controller.gameContexts.globalState:find(platformId).destructible,
  "adding an asset objective enables destructibility in the game scope")
 local goal=controller.gameContexts:current().definition.goals[2]
 check(goal and controller.gameContexts:current().bindings[goal.objectives[1]][1]==platformId,"contextual creation binds the selected asset")
 view.arenaDialog:hide()
 controller:history(false)
 check(not controller.state:find(platformId).destructible and #((controller.gameContexts:current().definition or {}).goals or {})==0,
  "one undo restores both the asset and the rule")
 controller:history(true)
 check(controller.state:find(platformId).destructible and #controller.gameContexts:current().definition.goals==2,
  "one redo reapplies the binding and the asset change")
 drain()
 check(savedGames.games[2].bindings[goal.objectives[1]][1]==platformId and #savedGames.games[2].overrides>0,
  "autosave sends the rule binding and game-local asset properties together")
 gameplay:open("Objectives")
 dialogButton("Add objective").Activated:Fire()
 dialogButton("Zone entry scoring").Activated:Fire()
 local scoring=controller.gameContexts:current().definition.goals[3]
 local editDialog=view.arenaDialog
 local function objectiveControl(class,name)
  for _,node in editDialog.list:GetDescendants() do
   if node:IsA(class) and (node.Name==name or node.Text==name or node.PlaceholderText==name) then return node end
  end
 end
 local nameField=objectiveControl("TextBox","Objective name")
 local nameRow=nameField.Parent.Parent
 check(editDialog.ruleDetailActions and editDialog.ruleSaveStatus and not editDialog.ruleNav,
  "objective details use the shared autosave footer and a full-width detail pane")
 check(nameRow:FindFirstChild("SettingLabel") and nameRow:FindFirstChild("SettingHelp") and nameField:FindFirstChild("UICorner")
  and nameField.Parent.Position.Y.Offset==0,"the objective name uses one horizontal label, inline help, and a bordered input")
 local finish=objectiveControl("TextButton","Can finish the match")
 check(finish.Text=="" and finish:GetAttribute("Checked")==false,"objective finish uses the graphical switch")
 finish.Activated:Fire()
 check(controller.gameContexts:current().definition.goals[3].endsMatch and controller.gameContexts:current().definition.goals[3].parameters.completeGoal,
  "the objective switch preserves finish-policy behavior")
 objectiveControl("TextButton","Can finish the match").Activated:Fire()
 dialogButton("Advanced objective settings").Activated:Fire()
 check(objectiveControl("TextLabel","PREREQUISITES") and objectiveControl("TextButton","After "..goal.name),
  "advanced settings group prerequisites and use the same switches")
 local zone
 controller:perform(function()
  local destination=controller.state:addMarker("ObjectiveZone",Vector3.new(75,0,0))
  controller.state:find(destination).name="zone1"
  zone=controller.state:addMarker("ScoringZone",Vector3.new(80,0,0))
  controller.state:find(zone).name="zone2"
 end,"Created zones")
 local targetsButton
 for _,node in editDialog.list:GetDescendants() do
  if node:IsA("TextButton") and node.Text:find("Targets 1 ·",1,true)==1 then targetsButton=node;break end
 end
 targetsButton.Activated:Fire()
 check(objectiveControl("TextBox","Search by name") and editDialog.ruleDetailActions,"the target picker uses compact search and fixed footer actions")
 local targetSearch=objectiveControl("TextBox","Search by name")
 targetSearch.Text="zone1"
 targetSearch:GetPropertyChangedSignal("Text"):Fire()
 check(objectiveControl("TextLabel","“zone1” uses the Objective zone marker type. Choose Scoring zone in Gameplay Markers to place a compatible target."),
  "target search explains why a named destination cannot be used for entry scoring")
 targetSearch.Text=" ZONE2 "
 targetSearch:GetPropertyChangedSignal("Text"):Fire()
 check(objectiveControl("TextButton","□  zone2").Parent.Visible,
  "target search finds the named scoring zone despite casing and outer spaces")
 for _,action in editDialog.ruleDetailActions:GetChildren() do
  if action.Text=="Cancel" then action.Activated:Fire();break end
 end
 check(objectiveControl("TextLabel","PREREQUISITES") and not (controller.gameContexts:current().bindings or {})[scoring.objectives[1]],
  "cancel returns to advanced settings without changing target bindings")
 local missing=#gameplay.readiness.missing
 check(missing>0 and #gameplay.readiness.invalid==0,"readiness reports an unbound scoring zone without a modal error")
 do
  view.arenaDialog:hide()
  view.gameReadiness.Activated:Fire()
  check(dialogButton("Choose targets · Zone entry scoring")~=nil,
   "readiness links to the existing named scoring target picker")
  gameplay:readinessIssue({code="overlap",entity=zone,other=platformId})
  dialogButton("Select zone2").Activated:Fire()
  check(not view.arenaDialog.frame.Visible and controller:selected().id==zone and view.markerFields.width.field.Visible,
   "the named issue selects the zone and shows its inspector fields")
  view.gameReadiness.Activated:Fire()
  dialogButton("Add Zone · Team spawn").Activated:Fire()
  local assigned=controller.markerPlacementProperties.team
  check(not view.arenaDialog.frame.Visible and controller.mode=="StartZones" and controller.placingMarker=="TeamSpawn"
   and (assigned=="alpha" or assigned=="bravo"),"Add Zone arms the existing placement tool for the missing team")
  controller:place(Vector3.new(45,0,30))
  local placement=controller:selected()
  check(placement.kind=="TeamSpawn" and placement.team==assigned and #gameplay.readiness.missing==missing-1,
   "placing the preconfigured start resolves the named team's deployment issue")
  controller:history(false)
  check(not controller.state:find(placement.id) and #gameplay.readiness.missing==missing,
   "undo restores the missing position and removes the preconfigured start")
 end
 view.arenaDialog:hide()
 controller.state:select(zone)
 controller:refresh()
 view.gameObjectRules.Activated:Fire()
 dialogButton("Use in an existing rule").Activated:Fire()
 dialogButton("Zone entry scoring").Activated:Fire()
 check(controller.gameContexts:current().bindings[scoring.objectives[1]][1]==zone and #gameplay.readiness.missing<missing,
  "marker panel binds the existing scoring rule and updates readiness before saving")
 view.arenaDialog:hide()
 controller:history(false)
 check(#gameplay.readiness.missing==missing,"undo restores the missing requirement immediately")
 controller:history(true)
 check(#gameplay.readiness.missing<missing,"redo clears the missing requirement immediately")
 gameplay:goal(scoring.id)
 for _,control in view.arenaDialog.ruleDetailActions:GetChildren() do
  if control:IsA("TextButton") and control.Text=="Delete" then control.Activated:Fire();break end
 end
 view.arenaDialog.objectiveDelete:close()
 check(#controller.gameContexts:current().definition.goals==3,"cancelling objective deletion keeps the game intact")
 for _,control in view.arenaDialog.ruleDetailActions:GetChildren() do
  if control:IsA("TextButton") and control.Text=="Delete" then control.Activated:Fire();break end
 end
 for _,control in view.arenaDialog.objectiveDelete.root:GetDescendants() do
  if control:IsA("TextButton") and control.Text=="Delete" then control.Activated:Fire();break end
 end
 check(#controller.gameContexts:current().definition.goals==2 and controller.state:find(zone),"delete removes the objective and keeps its marker")
 drain()
 check(#require("WorldAuthoring").load(savedGames).games[2].definition.goals==2,"saved game reopens without the deleted objective")
 controller:history(false)
 check(controller.gameContexts:current().definition.goals[3].id==scoring.id,"undo restores the deleted objective")
 controller:history(true)
 check(#controller.gameContexts:current().definition.goals==2,"redo removes the objective again")
 controller:history(false)
 view.arenaDialog:hide()
 drain()

 local function verifyGameSettings()
 do
  local dialog=view.arenaDialog
  local request=dialog.request
  local preview
  dialog.request=function(action,payload)
   if action=="ArenaTestOptions" then
    preview=payload
    return {ok=true,modes={{name="Course",formats={individual_2_2={eligible=true}}}},participants={}}
   end
   if action~="ArenaAutonomousLibrary" then return request(action,payload) end
   if payload.program then return {ok=true,program={name="Course driver",source="forward(2)"}} end
   if payload.packages then check(payload.packages[1]=="race_package","program eligibility uses the picked package") end
   if payload.stockRules then check(payload.packages==nil,"stock program eligibility uses game rules without packages") end
   return {ok=true,packages={{id="race_package",name="Race package",class="Raptor"},
    {id="collection",name="Owned tanks",collection=true,classes={"Raptor","Rhino"}}},
    programs={{id="course_program",name="Course driver",compatible=true}}}
  end
  dialog:hide()
  gameplay:open("Controls")
  local enable
  for _,node in dialog.list:GetDescendants() do
   if node.Name=="Enable autonomous opponents" then enable=node;break end
  end
  check(enable,"Controls exposes the Autonomous Opponents switch")
  enable.Activated:Fire()
  dialogButton("Choose BW programs · 0 selected").Activated:Fire()
  dialogButton("Add · Course driver").Activated:Fire()
  drain()
  check(savedGames.games[2].autonomous.policy=="Stock" and #savedGames.games[2].autonomous.packages==0
   and savedGames.games[2].autonomous.programs[1]=="course_program","new configurations select BW programs without choosing any packages")
  for _,button in dialog.ruleDetailActions:GetChildren() do
   if button:IsA("TextButton") then button.Activated:Fire();break end
  end
  dialogButton("Random tanks  ▾").Activated:Fire()
  dialogButton("Fixed Class").Activated:Fire()
  dialogButton("Bunny  ▾").Activated:Fire()
  dialogButton("Raptor").Activated:Fire()
  dialogButton("Choose tank packages · 0 selected").Activated:Fire()
  check(dialogButton("Add · Owned tanks · Package · Raptor, Rhino")~=nil,"collections containing eligible owned tanks appear in the picker")
  dialogButton("Add · Race package · Raptor").Activated:Fire()
  local function back()
   for _,button in dialog.ruleDetailActions:GetChildren() do
    if button:IsA("TextButton") then button.Activated:Fire();return end
   end
   error("Missing picker back action")
  end
  back()
  dialogButton("Choose BW programs · 1 selected").Activated:Fire()
  dialogButton("Inspect Course driver").Activated:Fire()
  check(dialog.title.Text=="Course driver","program inspection stays in the Game Rules dialog")
  back()
  check(dialogButton("Remove · Course driver")~=nil,"selected program remains selected when the tank policy changes")
  drain()
  local config=savedGames.games[2].autonomous
  check(config.enabled and config.class=="Raptor" and config.packages[1]=="race_package"
   and config.programs[1]=="course_program" and savedGames.games[1].autonomous==nil,
   "opponent selections autosave only for the active game")
  dialog:hide()
  view.worlds.Activated:Fire()
  dialogButton("Save & Play This Game").Activated:Fire()
  drain()
  check(preview and #preview.authoring.games==1 and State.equal(preview.authoring.games[1].autonomous,config)
   and State.equal(preview.authoring.global,library.saved[document.id]),
   "Save & Play sends the acknowledged game and Global revisions into the Arena preview")
  dialog:hide()
  gameplay:open("Controls")
  dialogButton("Fixed Class  ▾").Activated:Fire()
  dialogButton("Random tanks").Activated:Fire()
  drain()
  check(savedGames.games[2].autonomous.policy=="Stock","random tanks policy autosaves")
  local hasPackagePicker=false
  for _,node in dialog.list:GetDescendants() do
   if node:IsA("TextButton") and node.Text:find("Choose tank packages",1,true) then hasPackagePicker=true;break end
  end
  check(not hasPackagePicker,"random tanks hides package selection")
  dialogButton("Choose BW programs · 1 selected").Activated:Fire()
  back()
  dialogButton("Random tanks  ▾").Activated:Fire()
  dialogButton("Fixed Class").Activated:Fire()
  drain()
  dialog:hide()
  dialog.request=request
 end
 local currentGame=controller.gameContexts.active
 controller.gameContexts:requestSwitch(nil)
 view.worldProfile.Activated:Fire()
 check(view.arenaDialog.title.Text=="WORLD SETTINGS / GLOBAL" and not view.gameRules.Visible,"Global opens world identity and policy settings")
 for _,control in view.arenaDialog.list:GetDescendants() do
  if control.Name=="Allow private competition" then control.Activated:Fire();break end
 end
 drain()
 check(savedGames.defaults.world.privateCompetition==false,"Global private policy autosaves with the authoring envelope")
 view.arenaDialog:hide()
 controller:history(false)
 check(not controller.gameContexts.defaults or not controller.gameContexts.defaults.world,"undo restores the prior Global policy")
 controller.gameContexts:requestSwitch(currentGame)
 check(view.gameRules.Visible,"selecting a named game exposes the Game Rules button")
 view.gameRules.Activated:Fire()
 local teamsPanel=dialogButton("Add custom teams").Parent
 local racersPanel=dialogButton("Add individual racing").Parent
 check(not teamsPanel.Visible and not racersPanel.Visible,"preset formats do not require extra capacity fields")
 dialogButton("Custom team sizes…").Activated:Fire()
 check(teamsPanel.Visible and not racersPanel.Visible,"team setup shows only per-team capacity")
 dialogButton("Individual racing (no teams)…").Activated:Fire()
 check(not teamsPanel.Visible and racersPanel.Visible,"individual racing shows only total racer limits")
 dialogButton("Individual racing (no teams)…").Activated:Fire()
 dialogButton("□  2v2").Activated:Fire()
 drain()
 check(#savedGames.games[2].definition.formats==2 and savedGames.games[2].definition.formats[2]=="two_vs_two"
  and not (savedGames.games[1].definition or {}).formats,"formats autosave in the selected game only")
 do
  dialogButton("✓  2v2").Activated:Fire()
  dialogButton("✓  1v1").Activated:Fire()
  check(dialogButton("Use No Teams only").Parent.Visible,"removing the last team format reveals the individual replacement")
  dialogButton("Use No Teams only").Activated:Fire()
  drain()
  local definition=savedGames.games[2].definition
  check(#definition.formats==1 and #definition.formats[1].teamSizes==0
   and definition.formats[1].minPlayers==1 and definition.formats[1].maxPlayers==2
   and definition.rules.raceEnabled,"the individual-only action enables racing and autosaves without team presets")
  view.arenaDialog:hide()
  controller:history(false)
  local restored=controller.gameContexts:current().definition
  check(#restored.formats==1 and restored.formats[1]=="one_vs_one" and not restored.rules.raceEnabled,
   "undo restores the last team format and prior racing setting")
  controller:history(false)
  drain()
 end
 view.arenaDialog:hide()
 local sections=require("WorldGameRuleSections")
 local seen={}
 local ruleCount=0
 for _,section in sections.list do
  for _,scope in if section.scoped then sections.scopes else {""} do
   for _,key in sections.keys(section,scope) do
    local id=key..scope
    local spec=gameplay.schema.rules[id]
    check(not seen[id] and spec~=nil and sections.control(key,spec)~=nil,"sections enumerate registered rules and controls exactly once")
    check(#sections.help[key]>25 and #sections.helpText(key,spec,scope)>65,"each rule has contextual help")
    seen[id]=true;ruleCount+=1
   end
  end
 end
 local expected=0
 for id in gameplay.schema.rules do
  expected+=1
  check(seen[id],"registered rule is excluded from Game Rules: "..id)
 end
 check(ruleCount==81 and ruleCount==expected,"the Game Rules inventory matches all 81 schema rules")
 for kind,handler in gameplay.schema.goalHandlers do
  for key,spec in handler.parameters do
   check(#sections.goalHelp[kind][key]>25 and #sections.objectiveHelp(kind,key,spec)>65,"each objective parameter has contextual help")
  end
 end
 local function setting(class,text,fragment)
  for _,node in view.arenaDialog.list:GetDescendants() do
   if not node:IsA(class) then continue end
   local value=if class=="TextBox" then node.PlaceholderText else node.Text
   if value and (value==text or (fragment and value:find(text,1,true))) then return node end
  end
 end
 local function ruleControl(name)
  for _,node in view.arenaDialog.list:GetDescendants() do
   if node:IsA("TextButton") and node.Name==name then return node end
  end
 end
 gameplay:open("Match")
 local modal=view.arenaDialog
 modal.frame:FindFirstChild("CancelOutside").Activated:Fire()
 check(modal.frame.Visible,"Game Rules stays open when the backdrop receives a click")
 check(setting("TextBox","Spawn protection (s)")~=nil,"spawn protection can be edited with respawn enabled")
 local minuteInput=setting("TextBox","Minutes (min)")
 local secondsInput=setting("TextBox","Seconds (s)")
 check(minuteInput.Text=="5" and secondsInput.Text=="0","the duration pair splits the inherited seconds value")
 secondsInput.Text="37";secondsInput.FocusLost:Fire();drain()
 check(controller.gameContexts:current().definition.rules.duration==337,"editing seconds retains the inherited minute component")
 ruleControl("Reset_duration").Activated:Fire()
 check(controller.gameContexts:current().definition.rules.duration==nil,"either duration input shares a single override reset")
 ruleControl("respawn").Activated:Fire()
 drain()
 check(not setting("TextBox","Spawn protection (s)") and setting("TextLabel","Editing disabled while respawn is off",true),
  "respawn off leaves the first deployment value visible and disables editing")
 ruleControl("respawn").Activated:Fire()
 drain()
 check(setting("TextBox","Spawn protection (s)")~=nil,"reenabling respawn restores editing")
 ruleControl("Reset_respawn").Activated:Fire()
 local delay=setting("TextBox","Respawn delay (s)")
 delay.Text="9";delay.FocusLost:Fire();drain()
 local respawnRules=controller.gameContexts:current().definition.rules
 check(respawnRules.respawnDelay==9 and respawnRules.spawnProtection==nil,"paired timing controls write independently")
 ruleControl("Reset_respawnDelay").Activated:Fire()
 check(controller.gameContexts:current().definition.rules.respawnDelay==nil,"paired timing reset removes just the edited key")
 gameplay.contexts.defaults={rules={busDrivetrainMaximum=40}}
 gameplay:change(function(game,definition)
  definition.rules.busDrivetrainMaximum=0
  definition.rules.environmentPoints=12
  definition.rules.projectileTanksTeamB="None"
  game.teamNames={alpha="Crossers",bravo="Defenders"}
 end)
 gameplay:open("Equipment")
 check(setting("TextButton","▾ Bus limits · 1 active override",true)~=nil,"the bus section opens with an active count")
 setting("TextButton","▾ Bus limits",true).Activated:Fire()
 check(setting("TextBox","Drivetrain cap (%)")==nil,"collapsed bus controls are not rendered")
 check(view.arenaDialog.ruleNav and #view.arenaDialog.ruleNav:GetChildren()==7,"six categories stay in their own navigation pane")
 setting("TextButton","▸ Bus limits",true).Activated:Fire()
 local drive=setting("TextBox","Drivetrain cap (%)")
 check(drive.Text=="0" and ruleControl("Reset_busDrivetrainMaximum")~=nil,"zero is an explicit override")
 for _,node in view.arenaDialog.list:GetDescendants() do
  local caption=node.Parent and node.Parent:FindFirstChild("SettingLabel")
  if node.Name=="SettingHelp" and caption and caption.Text=="Drivetrain cap" then
   check(node.Position.X.Offset>=caption.Size.X.Offset+4,"help icon has its own space after the label")
   node.Parent.AbsoluteSize=Vector2.new(95,24)
   node.Parent:GetPropertyChangedSignal("AbsoluteSize"):Fire()
   check(caption.TextWrapped and node.Position.X.Offset+node.Size.X.Offset<=95,
    "narrow rows wrap the caption and keep help inside the row")
   node.MouseEnter:Fire()
   check(view.arenaDialog.ruleHelp.Visible and view.arenaDialog.ruleHelp.Text:find("allocated to the drivetrain",1,true),"hover describes the runtime behavior")
   node.MouseLeave:Fire()
   check(not view.arenaDialog.ruleHelp.Visible,"unpinning allows help to hide on hover exit")
   node.Activated:Fire()
   check(view.arenaDialog.ruleHelp.Visible,"click pins the same help")
   node.Activated:Fire()
   break
  end
 end
 drive.Text="101";drive.FocusLost:Fire()
 check(drive.Text=="0" and setting("TextLabel","from 0 to 100",true).Visible,"percentage validation is inline")
 ruleControl("Reset_busDrivetrainMaximum").Activated:Fire()
 check(setting("TextBox","Drivetrain cap (%)").Text=="40" and setting("TextLabel","Inherited from Global"),
  "reset removes the override and shows the Global value while keeping the section expanded")
 view.arenaDialog:hide()
 controller:history(false)
 check(controller.gameContexts:current().definition.rules.busDrivetrainMaximum==0,"scoped undo restores an explicitly zero cap")
 controller:history(true)
 check(controller.gameContexts:current().definition.rules.busDrivetrainMaximum==nil,"redo restores inheritance")
 gameplay:open("Equipment")
 check(setting("TextBox","Drivetrain cap (%)")~=nil,"section state survives reopening the game")
 ruleControl("WeaponPolicy_Any").Activated:Fire()
 check(controller.gameContexts:current().definition.rules.equipment==nil,"selecting the effective weapon policy makes no edit")
 local cannon=ruleControl("WeaponPolicy_CannonOnly")
 check(cannon.Text:find("Cough cannon",1,true),"equipment choices use catalog display names")
 cannon.Activated:Fire()
 drain()
 check(controller.gameContexts:current().definition.rules.equipment=="CannonOnly" and savedGames.games[2].definition.rules.equipment=="CannonOnly","weapon policy commits through autosave")
 local search=view.arenaDialog.ruleToolbar:FindFirstChild("GameRuleSearch")
 search.Text="environmental destruction"
 search:GetPropertyChangedSignal("Text"):Fire()
 check(setting("TextButton","▾ Environmental kill credit",true) and ruleControl("Reset_environmentPoints").Text:find("Dormant",1,true),
  "search reveals cross-tab dormant overrides by human-readable label")
 ruleControl("Reset_environmentPoints").Activated:Fire()
 check(controller.gameContexts:current().definition.rules.environmentPoints==nil,"a dormant override can be reset")
 search.Text="";search:GetPropertyChangedSignal("Text"):Fire()
 gameplay:page("Combat")
 local teamA=ruleControl("projectileTanksTeamA")
 local teamB=ruleControl("projectileTanksTeamB")
 check(teamA and teamB and teamB.Text:find("Damage no targets",1,true) and setting("TextLabel","Crossers"),
  "the target matrix shows named scopes and individual effective policies")
 teamA.Activated:Fire()
 for _,node in teamA.Parent:GetDescendants() do
  if node:IsA("TextButton") and node.Text=="Opposing tanks" and node.Parent.Visible then node.Activated:Fire();break end
 end
 drain()
 local draft=controller.gameContexts:current().definition.rules
 check(draft.projectileTanksTeamA=="Opponents" and draft.projectileTanksTeamB=="None" and draft.projectileTanks==nil,
  "changing one matrix cell leaves the sibling and shared policy alone")
 ruleControl("Reset_projectileTanksTeamA").Activated:Fire()
 draft=controller.gameContexts:current().definition.rules
 check(draft.projectileTanksTeamA==nil and draft.projectileTanksTeamB=="None","cell reset restores inheritance independently")
 local matrixRow=ruleControl("projectileTanksTeamA")
 while matrixRow and matrixRow.Name~="RuleColumns" do matrixRow=matrixRow.Parent end
 check(matrixRow~=nil,"scoped cells use the shared responsive row")
 for _,width in {360,780} do
  matrixRow.AbsoluteSize=Vector2.new(width,40)
  matrixRow:GetPropertyChangedSignal("AbsoluteSize"):Fire()
  check(matrixRow:FindFirstChild("UIListLayout").FillDirection==(if width==360 then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal),
   "target cells reflow together on narrow panes")
 end
 local panel=view.arenaDialog.panel
 local nav=view.arenaDialog.ruleNav
 for _,width in {640,1240} do
  panel.AbsoluteSize=Vector2.new(width,680)
  panel:GetPropertyChangedSignal("AbsoluteSize"):Fire()
  check(nav.Size.X.Offset<width*.25 and view.arenaDialog.list.Position.X.Offset>nav.Size.X.Offset,
   "the stationary navigation and scroll pane remain distinct at both widths")
 end
 local scroll=view.arenaDialog.list
 scroll.CanvasPosition=Vector2.new(0,120)
 setting("TextButton","▾ Projectile targeting",true).Activated:Fire()
 check(scroll.CanvasPosition.Y==120,"collapsing a section preserves the current scroll position")
 setting("TextButton","▸ Projectile targeting",true).Activated:Fire()
 for _,control in view.arenaDialog.ruleToolbar:GetChildren() do
  if control.Name=="GameRuleModified" then control.Activated:Fire() end
 end
 check(ruleControl("projectileTanksTeamB")~=nil and setting("TextBox","Drivetrain cap (%)")==nil,
  "only-overridden filters inherited rows without hiding saved team overrides")
 for _,control in view.arenaDialog.ruleToolbar:GetChildren() do
  if control.Text=="Collapse all" then control.Activated:Fire() end
 end
 check(ruleControl("projectileTanksTeamB")==nil,"collapse all closes filtered sections")
 view.arenaDialog.ruleReset.Activated:Fire()
 draft=controller.gameContexts:current().definition.rules
 check(draft.projectileTanksTeamB==nil and draft.equipment=="CannonOnly",
  "category reset clears the current category while preserving a separate category's override")
 for _,control in view.arenaDialog.ruleToolbar:GetChildren() do
  if control.Text=="Undo" then control.Activated:Fire() end
 end
 check(controller.gameContexts:current().definition.rules.projectileTanksTeamB=="None","modal undo restores the category reset")
 view.arenaDialog:hide()
 drain()

 end
 verifyGameSettings()

 library.request=previous
 task.delay=originalDelay

end
controller:destroy()
check(cameraBindings.BattleWorksEditorCamera==nil,"destroy removes camera binding")
do
 local replicatedLibrary
 local delayed=require("WorldEditorController").new({parent=Instance.new("Frame"),
  getEditorAssets=function()return replicatedLibrary end,session={mode="Menu"},
  gameplay={setActive=function()end},home=function()end})
 delayed:enter()
 check(not delayed.scene and delayed.view.status.Text:find("Loading",1,true),"early entry shows the loading state")
 replicatedLibrary=library
 local data=library:FindFirstChild("Catalog")
 local raw=data.Value
 data.Value=require("CatalogData").Prefix.."1"
 stepping:Fire(.25)
 check(not delayed.scene,"the editor waits for the complete replicated catalog")
 local draft=delayed.state.document
 local openRequests=0
 delayed.library.request=function(action)
  if action=="List" then return {ok=true,worlds={{id=importedDocument.id,name=importedDocument.name,revision=1}}} end
  if action=="Load" then
   openRequests+=1
   return {ok=true,document=State.copy(importedDocument),revision=1}
  end
  return {ok=false}
 end
 local function startOpen()
  delayed.view.openWorld.Activated:Fire()
  delayed.library:selectWorld(delayed.library.worlds[1])
  local thread=coroutine.create(function() delayed.library:openSelected() end)
  assert(coroutine.resume(thread))
  return thread
 end
 local wait=task.wait
 task.wait=function() coroutine.yield() end
 local canceled=startOpen()
 check(delayed.library.busy and delayed.library.pickerStatus.Text:find("Waiting for the asset library",1,true)
  and delayed.state.document==draft,"early Open waits without replacing the draft")
 delayed.library:hide()
 assert(coroutine.resume(canceled))
 check(delayed.state.document==draft,"canceling during catalog loading discards the pending open")
 local pending=startOpen()
 local chunk=node("StringValue","Chunk0001",data);chunk.Value=raw
 stepping:Fire(.25)
 check(delayed.scene and delayed.catalog.byPath["Trees/Oak"].available,"the open editor builds its scene and palette when the catalog arrives")
 assert(coroutine.resume(pending))
 task.wait=wait
 check(openRequests==2 and not delayed.library.frame.Visible and delayed.state.document.id==importedDocument.id
  and delayed.scene.models[importedDocument.objects[1].id]~=nil,"the queued open resumes once with native scenery after replication")
 delayed:destroy()
 chunk:Destroy();data.Value=raw
end
do
 local config=Instance.new("Configuration")
 local developer={UserId=11941550154}
 local savedWorlds={isPresent=function(player) return player==developer end}
 local dispatch=require("ArenaEditorService").connect(savedWorlds,config,true)
 local queue={}
 local remote={InvokeServer=function(_,action,payload) return dispatch(developer,action,payload) end}
 local replicated=remote
 local waits=0
 local network={
  FindFirstChild=function() return replicated end,
  WaitForChild=function(_,name,timeout)
   check(name=="PlayerWorlds" and timeout>3.5,"permission transport waits past the reported startup delay")
   waits+=1
   if waits>1 then replicated=remote end
   return replicated
  end,
 }
 local invokeWorld=require("WorldRequest")
 local editor=require("WorldEditorController").new({parent=Instance.new("Frame"),editorAssets=library,
  integratedEditor=true,session={mode="Menu"},gameplay={setActive=function()end},home=function()end,
  worldRequest=function(action,payload)
   if action~="ArenaPermissions" then return {ok=false} end
   return invokeWorld(network,action,payload)
  end})
 local games=editor.view.gamesMenu
 check(not games.Visible,"current integrated World Editor hides Games before authorization")
 editor:enter()
 check(not games.Visible,"an initially absent allowlist keeps Games hidden")
 editor:exit()
 local ids=node("StringValue","ArenaDeveloperUserIds",config)
 ids.Value="invalid, 11941550154 11941550154"
 replicated=nil
 local delay=task.delay
 task.delay=function(_,callback) table.insert(queue,callback) end
 editor:enter()
 check(waits==1 and #queue==1 and not games.Visible,"transient transport failure schedules a retry and remains fail closed")
 queue[1]()
 task.delay=delay
 check(waits==2 and games.Visible,"the exact configured UserId grants access on retry in the current editor")
 games.Activated:Fire()
 check(editor.view.arenaGames.Parent.Name=="GamesDropdown" and editor.view.arenaGames.Parent.Visible,
  "authorized Games button opens the real Game Mode Manager menu")
 editor:exit()
 savedWorlds.testHost=101
 editor:enter()
 check(not games.Visible,"a developer who is a Team Test guest cannot access admin UI")
 editor:exit()
 savedWorlds.testHost=nil
 ids.Value="11941550155"
 editor:enter()
 check(not games.Visible,"a revoked UserId loses the Games menu when the editor reopens")
 editor:destroy()
end
(function()
 local Shapes=require("WorldShapes")
 local Markers=require("GameplayMarkers")
 local Adapter=require("PlayerWorldDocument")
 local Terrain=require("PlaygroundTerrain")
 local state=State.new(Document.fresh())
 local rgb={17,231,149}
 local outline={{-20,-20},{20,-20},{20,-5},{-5,-5},{-5,20},{-20,20}}
 local shape,x,z=Shapes.draft("Polygon",outline,rgb,.25)
 local bounds,faces=Shapes.compile(shape)
 check(#faces==4 and bounds[1]==40 and bounds[2]==.25 and bounds[3]==40,"concave authored shape compiles to fitted triangles")
 local crossing=Shapes.draft("Polygon",{{-20,-20},{20,20},{-20,20},{20,-20}},rgb,.25)
 check(not pcall(Shapes.compile,crossing),"crossed polygon outline rejected")
 local id=state:add(Shapes.item,{x,8,z},bounds,1)
 local entry=state:find(id)
 entry.shape=shape;entry.position={x,8,z};entry.rotation={0,33,0}
 local label=state:find(state:addMarker("GroundLabel",Vector3.new(80,0,0)))
 Markers.set(label,"text","Vehicle inspection")
 local zone=state:find(state:addMarker("ConfigurationZone",Vector3.new(-80,0,0)))
 Markers.set(zone,"zoneWidth",40);Markers.set(zone,"zoneDepth",12);zone.heading=90
 local input=Document.export(state.document,Document.catalog({}))
 local saved,specs,settings=Adapter.validate(input,{},nil)
 check(saved.objects[1].shape.color[2]==231 and specs[1].interaction.solid and #specs[1].interaction.faces==4,
  "world load preserves exact arbitrary RGB, rotation and the solid face profile")
 check(specs[1].rotation.Y==33 and settings.groundLabels[1].text=="Vehicle inspection","world load preserves shape heading and authored ground label")
 local pad=settings.configurationZones[1]
 check(Terrain.configurationZone(settings,Vector3.new(pad.x,pad.y,15))==pad
  and not Terrain.configurationZone(settings,Vector3.new(pad.x+15,pad.y,0))
  and not Terrain.configurationZone(settings,Vector3.new(pad.x,pad.y+20,0)),"garage zone honors authored yaw and vertical separation")
 input.objects[1].solid=false
 local _,ghost=Adapter.validate(input,{},nil)
 check(not ghost[1].interaction.solid,"shape can be saved without tank collision")
 local rectangle=Shapes.draft("Rectangle",{{-20,-10},{20,10}},rgb,.25)
 input.objects[1].shape=rectangle
 input.objects[1].stretch={1.5,8,.5}
 local resizedWorld,resizedSpecs=Adapter.validate(input,{},nil)
 check(resizedWorld.objects[1].stretch[1]==1.5 and resizedSpecs[1].stretch[2]*resizedSpecs[1].bounds[2]==2,
  "world validation preserves rectangle stretch for runtime placement")
 input.objects[1].shape=shape
 local _,polygon=Adapter.validate(input,{},nil)
 check(polygon[1].stretch[3]==.5 and #polygon[1].interaction.faces==4,"concave polygon stretch keeps its fitted profile")
 local Math=require("WorldEditorMath")
 local Geometry=require("WorldObjectGeometry")
 local primitive=state:find(id)
 primitive.rotation={21,37,13}
 for _,kind in {"RotatePitch","Rotate","RotateRoll"} do
  local u,v=Math.rotationBasis(primitive,kind,true)
  primitive.rotation=Math.transform(primitive,kind,u,v,false,1,Vector3.zero,true).rotation
 end
 local axis=Geometry.axes(primitive.rotation)
 local moved=Math.transform(primitive,"MoveX",Vector3.zero,axis*5,false,1,nil,false,true)
 check((Vector3.new(table.unpack(moved.position))-Vector3.new(table.unpack(primitive.position))-axis*5).Magnitude<.001,
  "world-axis rotations compose with local translation")
 local resized=Math.transform(primitive,"ScaleX",Vector3.zero,axis*10,false,1,nil,false,false,true)
 check(math.abs(resized.stretch[1]-1.25)<.001 and resized.stretch[2]==1 and resized.stretch[3]==1,
  "axis scale projects onto the rotated local dimension")
 local uniform=Math.transform(primitive,"Scale",axis,axis*2,false,1,Vector3.zero)
 check(math.abs(uniform.scale-2)<.001 and not uniform.stretch,"uniform scale doubles all dimensions")
 local circle=Shapes.draft("Circle",{{-5,-5},{5,5}},rgb,1)
 input.objects[1].shape=circle
 input.objects[1].rotation=primitive.rotation
 for _,factors in {{1,20,1},{4,.5,4},{5,6,1}} do
  input.objects[1].stretch=factors
  local _,specs=Adapter.validate(input,{},nil)
  local fit=specs[1].interaction
  check(#fit.faces==22 and #fit.walls==70 and specs[1].stretch[2]==factors[2],"tall, flat and elongated circular prisms keep the same fitted outline")
 end

end)()
Instance.new=baseFactory;game.GetService=oldService
print(string.format("In-game editor production catalog/scene/controller passed: %d assertions",count))
