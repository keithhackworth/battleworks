local RunService=game:GetService("RunService")

return function(network,action,payload)
 local remote=network:FindFirstChild("PlayerWorlds")
 if not remote and (action=="ArenaPermissions" or action=="EditorAssets") then
  -- The World Editor can open before the server finishes initializing saved worlds.
  if RunService:IsStudio() then print("[BattleWorks Arena/client] waiting for PlayerWorlds registration") end
  remote=network:WaitForChild("PlayerWorlds",15)
  if RunService:IsStudio() then print("[BattleWorks Arena/client] PlayerWorlds available",remote~=nil) end
 end
 assert(remote,"Saved worlds are unavailable in this build")
 return remote:InvokeServer(action,payload)
end
