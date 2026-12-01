local TrainingGrounds = require(script.Parent.Parent.Parent.UI.TrainingGrounds)
local ShellView = require(script.Parent.Parent.Parent.shell.ShellView)

return {
 layout = "standard",
 playground = true,
 mount = function(context)
  local view,closed,loading
  context.scope:add(function()
   closed=true
   if view then view:destroy() end
  end)
  local function show(message)
   if view then view:destroy() end
   view=ShellView.new({parent=context.content},"Training Grounds",message)
   return view
  end
  local function enter(tankId)
   local ok,message=TrainingGrounds.enter(tankId)
   assert(ok,message)
   if view then view:exit() end
   TrainingGrounds.setReturnRoute(context.params and context.params.returnRoute)
   context.scope:add(function()
    TrainingGrounds.setReturnRoute(nil)
    TrainingGrounds.leave()
   end)
  end
  if context.params and context.params.tankId then enter(context.params.tankId);return end
  local network=game.ReplicatedStorage:FindFirstChild("TankNetwork")
  local garage=network and network:FindFirstChild("GarageConfiguration")
  local function loadRoster()
   if loading then return end
   loading=true
   local ok,result=pcall(garage.InvokeServer,garage,"ReadMotorPool")
   loading=false
   if closed then return end
   if not ok or not result or not result.ok then
    local retry=show(if ok and result then result.message or "Motor Pool is unavailable." else "Motor Pool is unavailable.")
    retry:button("RetryTrainingGrounds","Retry",loadRoster)
    retry:enter()
   elseif result.tanks and #result.tanks>1 then
    local picker=show("Choose a tank to deploy.")
    for _,tank in ipairs(result.tanks) do
     picker:button("DeployOwnedTank",tank.name.." / "..tank.model,function() enter(tank.id) end)
    end
    picker:enter()
   else
    enter()
   end
  end
  if garage then loadRoster() else enter() end
 end,
 unmount = function() end,
}
