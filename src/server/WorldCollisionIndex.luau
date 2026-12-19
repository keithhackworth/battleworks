-- One object BVH above each placement's primitive BVH. Geometry and bodies
-- retain their authoritative identities and poses in WorldObjects.
local Tree=require(game.ReplicatedStorage.Shared.SpatialAABB)
local Index={};Index.__index=Index
local huge=math.huge
local DynamicPadding=2
local fields={"staticIndexBuilds","staticIndexInvalidations","dynamicIndexUpdates","indexMaintenanceSeconds"}
function Index.new()
 return setmetatable({objects={},primitives={},maintenance={},count=0},Index)
end
local function bounds(leaf)
 local primitive=leaf.value
 local geometry,body=primitive.geometry,primitive.body
 local p,e=geometry.position,geometry.extents
 local minX,maxX,minZ,maxZ=p.X-e.X,p.X+e.X,p.Z-e.Z,p.Z+e.Z
 if body then
  local p=body.state.position
  local radius=body.halfX+body.halfZ
  minX,maxX=math.min(minX,if body.kinematic then body.kinematicMinX else p.X-radius),
   math.max(maxX,if body.kinematic then body.kinematicMaxX else p.X+radius)
  minZ,maxZ=math.min(minZ,if body.kinematic then body.kinematicMinZ else p.Z-radius),
   math.max(maxZ,if body.kinematic then body.kinematicMaxZ else p.Z+radius)
 end
 Tree.set(leaf,minX,maxX,minZ,maxZ)
end
local function create(record)
 local leaves,byGeometry={},{}
 for i,geometry in record.geometries do
  local leaf=Tree.leaf({geometry=geometry,record=record,order=i})
  leaves[i]=leaf;byGeometry[geometry]=leaf
 end
 for _,body in record.bodies do
  local leaf=byGeometry[body.surface]
  assert(leaf and not leaf.value.body,"Collision body requires its own authoritative geometry")
  leaf.value.body=body
 end
 for _,leaf in leaves do bounds(leaf) end
 local object={leaves=leaves,tree=Tree.build(leaves)}
 object.leaf=Tree.leaf(object)
 return object
end
local function objectBounds(object)
 local root=object.tree
 local leaf=object.leaf
 local padding=if object.static then 0 else DynamicPadding
 if root and object.live then Tree.set(leaf,root.minX-padding,root.maxX+padding,root.minZ-padding,root.maxZ+padding)
 else Tree.set(leaf,huge,-huge,huge,-huge) end
end
function Index:record(field,started)
 local m=self.maintenance
 m[field]=(m[field] or 0)+1
 m.indexMaintenanceSeconds=(m.indexMaintenanceSeconds or 0)+(os.clock()-started)
end
function Index:build(records,isLive)
 local started=os.clock()
 local static,dynamic={},{}
 for _,record in records do
  if not record.solid or #record.geometries==0 then continue end
  local object=create(record)
  record.spatial=object
  object.live=isLive(record)
  object.static=not record.motion and object.live
  if object.live then
   self.count+=#record.bodies
   objectBounds(object)
   table.insert(if object.static then static else dynamic,object.leaf)
  end
 end
 self.static=Tree.build(static)
 self.dynamic=Tree.build(dynamic)
 self:record("staticIndexBuilds",started)
end
function Index:update(record,live,moved)
 local object=record.spatial
 if not object and (not live or #record.geometries==0) then return end
 if object and object.live==live and (not moved or not live) then return end
 local started=os.clock()
 if not object then object=create(record);record.spatial=object end
 if live~=object.live then
  self.count+=(if live then 1 else -1)*#record.bodies
 end
 local wasLive=object.live
 object.live=live
 if live and (moved or not wasLive) then
  for _,leaf in object.leaves do bounds(leaf) end
  Tree.refitAll(object.tree)
 end
 if object.static then
  objectBounds(object);Tree.refit(object.leaf.parent)
  self:record("staticIndexInvalidations",started)
 else
  if wasLive and not live then
   self.dynamic=Tree.remove(self.dynamic,object.leaf)
  elseif live then
   local leaf,root=object.leaf,object.tree
   if not wasLive or root.minX<leaf.minX or root.maxX>leaf.maxX or root.minZ<leaf.minZ or root.maxZ>leaf.maxZ then
    if wasLive then self.dynamic=Tree.remove(self.dynamic,leaf) end
    objectBounds(object)
    self.dynamic=Tree.insert(self.dynamic,leaf)
   end
  end
  self:record("dynamicIndexUpdates",started)
 end
end
function Index:remove(record)
 local object=record.spatial
 if not object then return end
 local started=os.clock()
 if object.live then self.count-=#record.bodies end
 if object.static then
  self.static=Tree.remove(self.static,object.leaf)
  self:record("staticIndexInvalidations",started)
 elseif object.live then
  self.dynamic=Tree.remove(self.dynamic,object.leaf)
  self:record("dynamicIndexUpdates",started)
 end
 record.spatial=nil
end
function Index:drain(stats)
 if stats then
  for _,name in fields do stats[name]=(stats[name] or 0)+(self.maintenance[name] or 0) end
 end
 table.clear(self.maintenance)
end
function Index:query(minX,maxX,minZ,maxZ,stats)
 local started=if stats then os.clock() else 0
 if stats then
  stats.indexQueries=(stats.indexQueries or 0)+1
  stats.indexNodesVisited=stats.indexNodesVisited or 0
  stats.objectBoundsTested=stats.objectBoundsTested or 0
  stats.primitiveBoundsTested=stats.primitiveBoundsTested or 0
 end
 local objects,primitives=self.objects,self.primitives
 table.clear(objects);table.clear(primitives)
 Tree.query(self.static,minX,maxX,minZ,maxZ,objects,stats,"objectBoundsTested")
 Tree.query(self.dynamic,minX,maxX,minZ,maxZ,objects,stats,"objectBoundsTested")
 for _,object in objects do
  Tree.query(object.tree,minX,maxX,minZ,maxZ,primitives,stats,"primitiveBoundsTested")
 end
 if stats then stats.indexQuerySeconds=(stats.indexQuerySeconds or 0)+(os.clock()-started) end
 return primitives
end
return Index
