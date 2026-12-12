-- Cosmetic palette shared by the bay, replicated tank state and shell visuals.
local Paint = {}
Paint.Roles = table.freeze({"primary", "secondary", "trim"})
Paint.Default = table.freeze({primary="344E60",secondary="79968A",trim="FFBD59"})
Paint.Swatches = table.freeze({"344E60","79968A","FFBD59","A8393D","394D2F","D8C8A2","51466A","E4E6EA"})

function Paint.hex(value)
 if type(value)~="string" or #value>7 then return nil end
 local hex=value:match("^#?(%x%x%x%x%x%x)$")
 return hex and hex:upper()
end

function Paint.normalize(value)
 if type(value)~="table" then return nil end
 local result={}
 for _,role in Paint.Roles do
  local hex=Paint.hex(value[role])
  if not hex then return nil end
  result[role]=hex
 end
 return result
end

function Paint.color(hex)
 return Color3.fromRGB(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16))
end

function Paint.effective(appearance, fleet)
 if appearance and appearance.inheritFleet==false then return appearance.colorOverrides or Paint.Default end
 if appearance and appearance.colorOverrides and appearance.inheritFleet~=true then return appearance.colorOverrides end
 return fleet
end

return Paint
