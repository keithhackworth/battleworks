-- One sanitized template library for local editors. No editor mutations/remotes
-- are accepted by the battle server, and ServerStorage originals remain intact.
local Paths=require(game.ReplicatedStorage.Shared.AssetPaths)
local Catalog={};Catalog.__index=Catalog
local Data=require(game.ReplicatedStorage.Shared.CatalogData)
local Placement=require(game.ReplicatedStorage.Shared.ModelPlacement)
local Visual=require(game.ReplicatedStorage.Shared.AssetGeometry)
local Fit=require(script.Parent.MeshCollisionFit)
local Alignment=require(script.Parent.NativeCollisionAlignment)
local cloudClasses={
 Model=true,Folder=true,MeshPart=true,Part=true,WedgePart=true,CornerWedgePart=true,
 SurfaceAppearance=true,Decal=true,Texture=true,SpecialMesh=true,
}
local function sanitizeCloud(container)
 for _,child in container:GetChildren() do
  if not cloudClasses[child.ClassName] or (child:IsA("BasePart") and Visual.isSnapNode(child.Name)) then child:Destroy()
  else
   assert(not Visual.isCollisionNode(child.Name),"Cloud model contains collision-only render geometry")
   if child:IsA("BasePart") then child.Anchored=true;child.CanCollide=false;child.CanTouch=false;child.CanQuery=false end
   sanitizeCloud(child)
  end
 end
end
local function subfolder(root,segments)
 local folder=root
 for i=1,#segments-1 do
  local nextFolder=folder:FindFirstChild(segments[i])
  if not nextFolder then
   nextFolder=Instance.new("Folder");nextFolder.Name=segments[i];nextFolder.Parent=folder
  end
  assert(nextFolder:IsA("Folder"),"Asset path conflicts with a model")
  folder=nextFolder
 end
 return folder
end
function Catalog.loadCloudModel(source,item,versionId)
 local ref=item.cloudModel
 assert(source and Paths.valid(item.model) and item.model:sub(1,8)~="Builtin/","Invalid cloud asset path")
 local assetId,creatorId=tonumber(ref.assetId),tonumber(ref.creatorId)
 assert(assetId and assetId%1==0 and assetId>0 and assetId<=9007199254740991 and
  creatorId and creatorId%1==0 and creatorId>0 and (ref.creatorType=="User" or ref.creatorType=="Group"),"Invalid cloud model identity")
 if game.CreatorId and game.CreatorId~=0 then
  assert(game.CreatorId==creatorId and game.CreatorType.Name==ref.creatorType,"Roblox model owner differs from the experience creator")
 end
 -- InsertService applies Roblox's owned/shared model permissions. Only trusted
 -- server catalog entries reach this path. Keep the fetched tree off-world.
 local service=game:GetService("InsertService")
 local model=if versionId then service:LoadAssetVersion(assert(tonumber(versionId))) else service:LoadAsset(assetId)
 assert(model,"Roblox returned no model")
 local ok,result=pcall(function()
  assert(model:IsA("Model"),"Roblox asset must be a Model")
  sanitizeCloud(model)
  local _,size=Visual.measure(model)
  if item.collider and not item.checkNativeProfile then Visual.checkFaceProfile(size,item.collider) end
  local segments=string.split(item.model,"/")
  local folder=subfolder(source,segments)
  assert(not folder:FindFirstChild(segments[#segments]),"Cloud model path already exists")
  model.Name=segments[#segments];model.Parent=folder
  return model
 end)
 if not ok then model:Destroy();error(result,0) end
 return result
end
function Catalog.open(storage,metadata,http)
 local started=os.clock()
 local entries=Data.decode(metadata,http)
 local byPath,hidden={},{}
 local visibility=metadata.Parent and metadata.Parent:FindFirstChild("HiddenEditorAssets")
 if visibility and visibility:IsA("StringValue") then
  for _,assetPath in http:JSONDecode(visibility.Value) do hidden[assetPath]=true end
 end
 for _,item in entries do
  byPath[item.model]=item
  if hidden[item.model] then item.hidden=true end
 end
 return setmetatable({entries=entries,byPath=byPath,source=storage:FindFirstChild("BattleWorksAssets"),http=http,
  pending={},prepared={},timing={metadata=os.clock()-started,load=0,bounds=0,alignment=0,sampling=0},probes=0,models=0},Catalog)
end

function Catalog:measure(phase,callback,...)
 local start=os.clock()
 local ok,a,b,c=pcall(callback,...)
 self.timing[phase]+=os.clock()-start
 if not ok then error(a,0) end
 return a,b,c
end

function Catalog:prepareModel(item)
 local result=item.nativeCollision
 assert(not result or result.version==Alignment.version,"Regenerate editor catalog for this collision verification version")
 local model=Paths.resolve(self.source,item.model)
 if not model and item.cloudModel then
  model=self:measure("load",Catalog.loadCloudModel,self.source,item,result and result.nativeVersion)
 end
 assert(model,"Native asset unavailable")
 for _,node in model:GetDescendants() do
  assert(not Visual.isCollisionNode(node.Name),"Import the visual-only GLB")
 end
 local _,size=self:measure("bounds",Visual.measure,model)
 assert(size.X>0 and size.Y>0 and size.Z>0,"Empty native bounds")
 item.size={size.X,size.Y,size.Z}
 if item.checkNativeProfile and item.collider and item.collider.fit=="faces" then
  if result then
   if not result.axes then item.collisionWarning=result.details end
  else
   self.probes+=1
   local copy=assert(model:Clone(),"Unclonable asset")
   -- A probe enters Workspace temporarily. Only geometry may enter with it.
   local ok,axes,details=pcall(function()
    sanitizeCloud(copy)
    return self:measure("alignment",Alignment.inspect,copy,item.collider)
   end)
   copy:Destroy()
   if not ok then error(axes,0) end
   if axes then item.collider=Alignment.apply(item.collider,axes)
   else item.collisionWarning=details end
  end
 end
 if item.collider and item.collider.fit=="mesh" then
  item.collider.boxes=self:measure("sampling",Fit.profile,model)
 elseif item.collider then
  local aligned,reason=pcall(Visual.checkFaceProfile,size,item.collider)
  if not aligned then
   if item.collider.explicitCollision or item.collider.snap or result then error(reason,0) end
   item.collisionWarning=tostring(reason)
   item.collider={widthFraction=1,heightFraction=1,depthFraction=1,fit="mesh",boxes=self:measure("sampling",Fit.profile,model)}
  end
 end
 if item.collisionWarning and not result then warn("BattleWorks "..item.model..": "..item.collisionWarning) end
 item.stretchable=Placement.stretchPart(model)~=nil and not item.zone
 item.resizeAxes=Placement.resizeAxes(model,item.resizeAxes)
 return model
end

function Catalog:prepare(item)
 local name=item.model
 local pending=self.pending[name]
 if pending then pending.Event:Wait();return self.prepared[name] end
 if self.prepared[name] then return self.prepared[name] end
 local event=Instance.new("BindableEvent")
 self.pending[name]=event
 local ok,model=pcall(self.prepareModel,self,item)
 item.available=ok
 item.loadError=if ok then nil else tostring(model)
 if ok then self.prepared[name]=model;self.models+=1 end
 self.pending[name]=nil
 event:Fire();event:Destroy()
 return self.prepared[name]
end

function Catalog:report(stage)
 local t=self.timing
 print(string.format("[BattleWorks startup/server] %s catalog ms metadata=%.1f cloud=%.1f bounds=%.1f alignment=%.1f sampling=%.1f models=%d probes=%d",
  stage,t.metadata*1000,t.load*1000,t.bounds*1000,t.alignment*1000,t.sampling*1000,self.models,self.probes))
end

function Catalog:publishTemplates(replicated)
 local existing=replicated:FindFirstChild("BattleWorksEditorAssets")
 if existing then return existing end
 if self.publishing then return self.publishing.Event:Wait() end
 local event=Instance.new("BindableEvent")
 self.publishing=event
 local started=os.clock()
 local root=Instance.new("Folder");root.Name="BattleWorksEditorAssets"
 local templates=Instance.new("Folder");templates.Name="Templates";templates.Parent=root
 local ok,reason=pcall(function()
  local slice=os.clock()
  for _,item in self.entries do
   local model=self:prepare(item)
   if model then
    local copy
    local copied,problem=pcall(function()
     copy=assert(model:Clone(),"Unclonable asset")
     for _,node in copy:GetDescendants() do
      assert(not Visual.isCollisionNode(node.Name),"Import the visual-only GLB")
      if node:IsA("LuaSourceContainer") or node:IsA("Sound") or node:IsA("ParticleEmitter") or node:IsA("Trail") or node:IsA("Beam") or (node:IsA("BasePart") and Visual.isSnapNode(node.Name)) then node:Destroy()
      elseif node:IsA("BasePart") then node.Anchored=true;node.CanCollide=false;node.CanTouch=false;node.CanQuery=false end
     end
     local segments=string.split(item.model,"/")
     copy.Name=segments[#segments];copy.Parent=subfolder(templates,segments)
    end)
    if not copied then
     if copy then copy:Destroy() end
     item.available=false;item.loadError=tostring(problem)
    end
   end
   if os.clock()-slice>=.008 then task.wait();slice=os.clock() end
  end
  local data=Instance.new("StringValue");data.Name="Catalog";Data.write(data,self.entries,self.http);data.Parent=root
  root:SetAttribute("Ready",true);root.Parent=replicated
 end)
 self.publishing=nil
 if not ok then root:Destroy();event:Fire(nil,reason);event:Destroy();return nil,reason end
 event:Fire(root);event:Destroy()
 print(string.format("[BattleWorks startup/server] editor templates ready in %.1f ms",1000*(os.clock()-started)))
 self:report("editor")
 return root
end

function Catalog.publish(storage,replicated,metadata,http)
 local root,reason=Catalog.open(storage,metadata,http):publishTemplates(replicated)
 assert(root,reason)
 return root
end

-- Explicit Studio operation. Probe the latest cloud version and record its ID
-- so prepared results and runtime geometry always refer to the same model.
function Catalog.audit(storage,metadata,http,prefix)
 assert(game:GetService("RunService"):IsStudio(),"Native collision audit requires Studio")
 local catalog=Catalog.open(storage,metadata,http)
 local scratch=Instance.new("Folder")
 for _,item in catalog.entries do
  if not item.collisionFingerprint or (prefix and item.model:sub(1,#prefix)~=prefix) then continue end
  local nativeVersion,model
  local ok,axes,details,status=pcall(function()
   if item.cloudModel then
    nativeVersion=game:GetService("InsertService"):GetLatestAssetVersionAsync(tonumber(item.cloudModel.assetId))
    assert(nativeVersion and nativeVersion>0,"Native model version unavailable")
    model=Catalog.loadCloudModel(scratch,item,nativeVersion)
   else
    model=assert(Paths.resolve(catalog.source,item.model),"Native model unavailable"):Clone()
    sanitizeCloud(model)
   end
   local profile=item.collider
   local prior=item.nativeCollision and item.nativeCollision.axes
   if prior then
    local inverse={}
    for i,axis in prior do inverse[math.abs(axis)]=math.sign(axis)*i end
    profile=Alignment.apply(profile,inverse)
   end
   return Alignment.inspect(model,profile)
  end)
  if model then model:Destroy() end
  local record={asset=item.model,version=Alignment.version,fingerprint=item.collisionFingerprint,
   nativeVersion=nativeVersion and string.format("%.0f",nativeVersion),axes=if ok then axes else nil,
   details=if ok then details else tostring(axes),status=if ok then status else "probe-failed"}
  print("[BattleWorks collision audit] "..http:JSONEncode(record))
  task.wait()
 end
 scratch:Destroy()
 print("[BattleWorks collision audit] complete")
end
return Catalog
