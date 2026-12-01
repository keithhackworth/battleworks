local Transport=require(script.Parent.ArenaTransport)
local Roblox={}

function Roblox.new(gameRef,players)
 local memory=gameRef:GetService("MemoryStoreService")
 local teleport=gameRef:GetService("TeleportService")
 local http=gameRef:GetService("HttpService")
 local directory=memory:GetHashMap("BattleWorksArenaDirectory_v1")
 local blobs=memory:GetHashMap("BattleWorksArenaSnapshots_v1")
 local pending={}
 local send
 send=function(player,route,attempt)
  local options=Instance.new("TeleportOptions")
  if route.access then options.ReservedServerAccessCode=route.access
  elseif route.job then options.ServerInstanceId=route.job
  else options.ForcePublicServer=true end
  local hint=table.clone(route.hint or {})
  hint.arenaTravelRequest=http:GenerateGUID(false)
  options:SetTeleportData(hint)
  local request={player=player,route=route,attempt=attempt,id=hint.arenaTravelRequest}
  pending[player.UserId]=request
  teleport:TeleportAsync(route.place,{player},options)
 end
 teleport.TeleportInitFailed:Connect(function(player,_,message,_,options)
  local request=pending[player.UserId]
  local hint=options and options:GetTeleportData()
  if not request or type(hint)~="table" or hint.arenaTravelRequest~=request.id then return end
  if request.attempt>=3 then
   pending[player.UserId]=nil
   player:SetAttribute("ArenaTravelStatus","Travel failed. Retry from Battle Arena.")
   return
  end
  task.delay(request.attempt,function()
   if pending[player.UserId]~=request or player.Parent~=players then return end
   local route=request.route
   if route.fallback and request.attempt==2 then route={place=route.place,hint={arenaReturn=true}} end
   local success=pcall(send,player,route,request.attempt+1)
   if not success then player:SetAttribute("ArenaTravelStatus","Travel failed. Retry from Battle Arena.") end
  end)
 end)
 players.PlayerRemoving:Connect(function(player) pending[player.UserId]=nil end)
 local adapter={}
 function adapter:get(key) return directory:GetAsync(key) end
 function adapter:update(key,ttl,fn) return directory:UpdateAsync(key,fn,ttl) end
 local snapshots={}
 function snapshots:put(id,value)
  local encoded=http:JSONEncode(value)
  local count=math.ceil(#encoded/18000)
  assert(count<=200,"Arena snapshot exceeds transport capacity")
  for i=1,count do blobs:SetAsync(id..":"..i,encoded:sub((i-1)*18000+1,i*18000),86400) end
  blobs:SetAsync(id,count,86400)
 end
 function snapshots:get(id)
  local count=assert(blobs:GetAsync(id),"Match snapshot expired")
  local pieces={}
  for i=1,count do pieces[i]=assert(blobs:GetAsync(id..":"..i),"Missing match snapshot part") end
  return http:JSONDecode(table.concat(pieces))
 end
 function snapshots:remove(id)
  local count=blobs:GetAsync(id)
  blobs:RemoveAsync(id)
  for i=1,count or 0 do blobs:RemoveAsync(id..":"..i) end
 end
 return Transport.new({directory=adapter,snapshots=snapshots,clock=os.time,
  id=function()return "a_"..http:GenerateGUID(false) end,
  allocate=function(place)return teleport:ReserveServerAsync(place)end,
  teleport=function(player,route)
   assert(player.Parent==players,"Player is no longer connected")
   player:SetAttribute("ArenaTravelStatus","Traveling to the Arena…")
   send(player,route,1)
  end,
  wait=task.wait,
 })
end

return Roblox
