local Hardware=require(script.Parent.BWChassis)
local Limits={}
Limits.categories=table.freeze({
 {id="drivetrain",rule="busDrivetrainMaximum",label="Drivetrain"},
 {id="turret",rule="busTurretMaximum",label="Turret"},
 {id="weapon",rule="busWeaponMaximum",label="Weapon"},
 {id="scanners",rule="busScannersMaximum",label="Scanners"},
 {id="retaliatorMesh",rule="busMeshMaximum",label="Retaliator Mesh"},
})

function Limits.maximums(rules)
 local result={}
 for _,category in Limits.categories do
  local maximum=rules and rules[category.rule]
  if maximum and maximum<100 then result[category.id]=maximum end
 end
 return result
end

local function forDevice(id)
 return if id:match("^sensor%d+$") then "scanners" else id
end

local function totals(hardware)
 local combined={}
 for id,device in hardware.devices do
  local category=forDevice(id)
  combined[category]=(combined[category] or 0)+device.allocation
 end
 return combined
end

function Limits.validate(hardware,rules)
 local maximums=Limits.maximums(rules)
 if not next(maximums) then return true end
 local combined=totals(hardware)
 for _,category in Limits.categories do
  local maximum=maximums[category.id]
  if maximum and (combined[category.id] or 0)>maximum+1e-8 then
   return false,string.format("Arena bus limit: %s may use at most %g%%. Adjust Bus Configuration in Motor Pool.",category.label,maximum)
  end
 end
 return true
end

-- Stock test tanks have no Motor Pool draft. Reduce only capped devices.
function Limits.fitStock(hardware,rules)
 local maximums=Limits.maximums(rules)
 if not next(maximums) then return hardware end
 local fitted=Hardware.copy(hardware)
 local combined=totals(hardware)
 if fitted.allocations then
  for category,limit in maximums do
   local current=fitted.allocations[category]
   if current and current>limit then fitted.allocations[category]=limit end
  end
 end
 for id,device in fitted.devices do
  local category=forDevice(id)
  local limit=maximums[category]
  if limit and combined[category]>limit then device.allocation*=limit/combined[category] end
 end
 return fitted
end

return Limits
