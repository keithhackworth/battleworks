local Skin=require(script.Parent.WorldEditorSkin)
local Rows={}
Rows.columns={{"World name",0,.48,"name"},{"World ID",.48,.34,"id"},{"Revision",.82,.18,"revision"}}

function Rows.search(worlds,query,key,ascending,allowed)
 local matches={}
 query=query:lower()
 for _,world in worlds do
  if (world.name:lower():find(query,1,true) or world.id:lower():find(query,1,true)
   or (world.arenaId and world.arenaId:lower():find(query,1,true))) and (not allowed or allowed(world)) then
   table.insert(matches,world)
  end
 end
 table.sort(matches,function(a,b)
  local x,y=a[key],b[key]
  if key=="revision" then x,y=x or -1,y or -1 else x,y=x:lower(),y:lower() end
  if x==y then return a.id<b.id end
  if ascending==false then return x>y end
  return x<y
 end)
 return matches
end

function Rows.fill(row,world)
 for _,column in Rows.columns do
  local label=Instance.new("TextLabel")
  label.Text=tostring(world[column[4]] or "—")
  label.Position=UDim2.new(column[2],5,0,0)
  label.Size=UDim2.new(column[3],-10,1,0)
  label.BackgroundTransparency=1
  label.TextColor3=Skin.ink
  label.Font=Skin.font
  label.TextSize=13
  label.TextXAlignment=Enum.TextXAlignment.Left
  label.TextTruncate=Enum.TextTruncate.AtEnd
  label.Parent=row
 end
end

function Rows.hierarchy(worlds,query,catalog,allowed)
 local matches={}
 query=query:lower()
 for _,world in worlds do
  local match=world.name:lower():find(query,1,true)~=nil
  if not match then
   for _,game in catalog[world.id] or {} do
    if game.name:lower():find(query,1,true) then match=true;break end
   end
  end
  if match and allowed(world) then table.insert(matches,world) end
 end
 table.sort(matches,function(a,b)
  local x,y=a.name:lower(),b.name:lower()
  return if x==y then a.id<b.id else x<y
 end)
 return matches
end

return Rows
