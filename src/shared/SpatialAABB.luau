-- Numeric XZ BVH. Each payload occupies exactly one leaf, including large
-- objects. Callers own leaf bounds and supply a reusable query buffer.
local Tree={}
local function bounds(node)
 local a,b=node.left,node.right
 node.height=math.max(a.height,b.height)+1
 node.minX,node.maxX=math.min(a.minX,b.minX),math.max(a.maxX,b.maxX)
 node.minZ,node.maxZ=math.min(a.minZ,b.minZ),math.max(a.maxZ,b.maxZ)
end
function Tree.leaf(value)
 return {value=value,height=0,minX=math.huge,maxX=-math.huge,minZ=math.huge,maxZ=-math.huge}
end
function Tree.set(node,minX,maxX,minZ,maxZ)
 node.minX,node.maxX,node.minZ,node.maxZ=minX,maxX,minZ,maxZ
end
local function branch(a,b)
 local node={left=a,right=b}
 a.parent=node;b.parent=node
 bounds(node)
 return node
end
local function lessX(a,b) return a.minX+a.maxX<b.minX+b.maxX end
local function lessZ(a,b) return a.minZ+a.maxZ<b.minZ+b.maxZ end
function Tree.build(leaves)
 local n=#leaves
 if n<=1 then return leaves[1] end
 local minX,maxX,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
 for _,node in leaves do
  minX,maxX=math.min(minX,node.minX),math.max(maxX,node.maxX)
  minZ,maxZ=math.min(minZ,node.minZ),math.max(maxZ,node.maxZ)
 end
 table.sort(leaves,if maxX-minX>=maxZ-minZ then lessX else lessZ)
 local half=math.floor(n/2)
 return branch(Tree.build(table.move(leaves,1,half,1,table.create(half))),
  Tree.build(table.move(leaves,half+1,n,1,table.create(n-half))))
end
function Tree.refit(node)
 while node do bounds(node);node=node.parent end
end
function Tree.refitAll(node)
 if not node or not node.left then return end
 Tree.refitAll(node.left);Tree.refitAll(node.right);bounds(node)
end
local function growth(node,leaf)
 return math.max(node.maxX,leaf.maxX)-math.min(node.minX,leaf.minX)
  +math.max(node.maxZ,leaf.maxZ)-math.min(node.minZ,leaf.minZ)
  -(node.maxX-node.minX+node.maxZ-node.minZ)
end
function Tree.insert(root,leaf)
 if not root then return leaf end
 local sibling=root
 while sibling.left do
  local a,b=sibling.left,sibling.right
  local leftCost,rightCost=growth(a,leaf),growth(b,leaf)
  sibling=if leftCost<rightCost or (leftCost==rightCost and a.height<=b.height) then a else b
 end
 local parent=sibling.parent
 local joined=branch(sibling,leaf)
 if not parent then return joined end
 if parent.left==sibling then parent.left=joined else parent.right=joined end
 joined.parent=parent;Tree.refit(parent)
 return root
end
function Tree.remove(root,leaf)
 local parent=leaf.parent
 if not parent then return nil end
 local sibling=if parent.left==leaf then parent.right else parent.left
 local above=parent.parent
 sibling.parent=above;leaf.parent=nil
 if not above then return sibling end
 if above.left==parent then above.left=sibling else above.right=sibling end
 Tree.refit(above)
 return root
end
function Tree.query(node,minX,maxX,minZ,maxZ,out,stats,boundsField)
 if not node then return end
 if stats then
  if node.left then stats.indexNodesVisited+=1 else stats[boundsField]+=1 end
 end
 if node.minX>node.maxX or node.maxX<minX or node.minX>maxX or node.maxZ<minZ or node.minZ>maxZ then return end
 if node.left then
  Tree.query(node.left,minX,maxX,minZ,maxZ,out,stats,boundsField)
  Tree.query(node.right,minX,maxX,minZ,maxZ,out,stats,boundsField)
 else
  table.insert(out,node.value)
 end
end
return Tree
