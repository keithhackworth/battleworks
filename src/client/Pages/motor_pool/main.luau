local View = require(script.Parent.Parent.Parent.shell.ShellView)

return {
 layout = "standard",
 mount = function(context)
  local network = game.ReplicatedStorage:FindFirstChild("TankNetwork")
  local remote = network and network:FindFirstChild("GarageConfiguration")
  local view = View.new({parent=context.content}, "Motor Pool", "View and rename your assigned tanks.")
  context.scope:add(function() view:destroy() end)
  local function request(...)
   if not remote then return {ok=false, message="Motor Pool is unavailable."} end
   local ok, result=pcall(remote.InvokeServer,remote,...)
   return if ok and type(result)=="table" then result else {ok=false,message="Motor Pool is unavailable."}
  end
  local result=request("ReadMotorPool")
  if not result.ok or #result.tanks==0 then
   view:paragraph("RosterStatus", result.message or "No tanks assigned. Visit a blue configuration bay in Training Grounds.")
  else
   for _,tank in ipairs(result.tanks) do
    local caption=view:paragraph("TankDetails",tank.model.." / "..(tank.weapon or "Unarmed"))
    local name=Instance.new("TextBox")
    view.order+=1;name.LayoutOrder=view.order
    name.Name="OwnedTankName";name.Text=tank.name;name.ClearTextOnFocus=false
    name.Size=UDim2.new(1,-4,0,34);name.Font=Enum.Font.GothamMedium;name.TextSize=16
    name.TextColor3=Color3.fromRGB(235,240,225);name.BackgroundColor3=Color3.fromRGB(32,47,52);name.Parent=view.content
    local saving=false
    view:button("RenameOwnedTank","Save tank name",function()
     if saving then return end
     saving=true
     local response=request("RenameTank",tank.id,name.Text)
     saving=false
     if not view.frame.Parent then return end
     if response.ok then
      for _,saved in ipairs(response.tanks) do if saved.id==tank.id then name.Text=saved.name;break end end
      caption.Text="Name saved."
     else caption.Text=response.message end
    end)
   end
  end
  view:enter()
 end,
 unmount = function() end,
}
