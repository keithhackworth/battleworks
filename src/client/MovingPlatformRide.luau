-- Compensate for anchored platform transforms before native character physics.
-- The local client already owns the character assembly and its movement input.
local Ride={}
Ride.__index=Ride
local FootTolerance=.35

function Ride.new(world)
 local query=RaycastParams.new()
 query.FilterType=Enum.RaycastFilterType.Exclude
 query.RespectCanCollide=true
 return setmetatable({world=world,query=query},Ride)
end

function Ride:step(character)
 if self.character~=character then
  self.character=character
  self.platform=nil
  self.query.FilterDescendantsInstances=if character then {character} else {}
 end
 if not character then return end
 local root=character:FindFirstChild("HumanoidRootPart")
 local humanoid=character:FindFirstChildOfClass("Humanoid")
 if not root or not humanoid or root.Anchored or humanoid.Health<=0 or humanoid.Sit or humanoid.Jump
  or humanoid:GetState()==Enum.HumanoidStateType.Jumping then
  self.platform=nil
  return
 end
 local clearance=root.Size.Y/2+humanoid.HipHeight
 if humanoid.RigType==Enum.HumanoidRigType.R6 then
  local leg=character:FindFirstChild("Left Leg")
  if leg then clearance+=leg.Size.Y end
 end
 local below=Vector3.new(0,-(clearance+FootTolerance),0)
 local old=self.platform
 self.platform=nil
 if old and old.Parent and old.CanCollide and old:GetAttribute("CharacterMovingPlatform") then
  local frame=old.CFrame
  if frame~=self.frame then
   local feet=root.Position-Vector3.new(0,clearance,0)
   local delta=frame:PointToWorldSpace(self.frame:PointToObjectSpace(feet))-feet
   local projected=root.Position+delta
   if delta.Magnitude<=clearance+2 then
    local hit=self.world:Raycast(projected,below,self.query)
    if hit and hit.Instance==old and hit.Normal.Y>.5 and math.abs(hit.Distance-clearance)<=FootTolerance then
     root.CFrame+=delta
     self.platform=old;self.frame=frame
     return
    end
   end
  end
 end
 if humanoid.FloorMaterial==Enum.Material.Air then return end
 local hit=self.world:Raycast(root.Position,below,self.query)
 if hit and hit.Normal.Y>.5 and math.abs(hit.Distance-clearance)<=FootTolerance
  and hit.Instance:GetAttribute("CharacterMovingPlatform") then
  self.platform=hit.Instance;self.frame=hit.Instance.CFrame
 end
end
return Ride
