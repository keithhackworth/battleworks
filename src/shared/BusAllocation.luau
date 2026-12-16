-- Edit normalized percentages while retaining the authoritative hardware format.
local Allocation = {}
local epsilon = 1e-8
local function donorMinimum(device)
 return math.max(device.minimum or 0, device.reserved or 0)
end

function Allocation.total(devices, bus)
 local total = 0
 for _, device in devices do
  if device.bus == bus then total += device.allocation end
 end
 return total
end

function Allocation.adjust(devices, id, requested)
 local target = devices[id]
 requested = math.clamp(requested, target.minimum or 0, target.maximum or 100)
 if requested <= target.allocation then
  target.allocation = requested
  return
 end
 local unused = math.max(0, 100 - Allocation.total(devices, target.bus))
 local remainder = math.max(0, requested - target.allocation - unused)
 local donors = {}
 for name, device in devices do
  if name ~= id and device.bus == target.bus and device.allocation > donorMinimum(device) then
   table.insert(donors, device)
  end
 end
 while remainder > epsilon and #donors > 0 do
  local share = remainder / #donors
  for index = #donors, 1, -1 do
   local device = donors[index]
   local minimum = donorMinimum(device)
   local reduction = math.min(share, device.allocation - minimum)
   device.allocation -= reduction
   remainder -= reduction
   if device.allocation <= minimum + epsilon then table.remove(donors, index) end
  end
 end
 target.allocation = math.max(target.allocation, requested - math.max(0, remainder))
end

local scannerAllocations=setmetatable({},{__mode="k"})

function Allocation.toggleScanner(draft,devices,id,enabled,default)
 local device=devices[id]
 if not device then return false,"No scanner is installed at this angle." end
 local previous=scannerAllocations[draft]
 if not previous then previous={};scannerAllocations[draft]=previous end
 if enabled then
  local amount=math.min(previous[id] or default,device.maximum or 100,100-Allocation.total(devices,device.bus))
  if amount<=epsilon then return false,"The scanner bus has no available allocation." end
  device.allocation=amount
 else
  previous[id]=device.allocation
  device.allocation=0
 end
 return true
end

function Allocation.assign(devices, id, destination, busCount)
 if destination < 1 or destination > busCount or destination % 1 ~= 0 then return false end
 local device = devices[id]
 if destination == device.bus then return true end
 if Allocation.total(devices, destination) + device.allocation > 100 + epsilon then return false end
 device.bus = destination
 return true
end

function Allocation.categoryDevices(draft, meshMinimum)
 local devices = {}
 for name, amount in draft.allocations do
  devices[name] = {
   bus = 1, allocation = amount,
   -- An operational Mesh reserves its threshold during redistribution. The
   -- operator can explicitly reduce its slider to deactivate it.
   reserved = if name == "retaliatorMesh" and amount >= meshMinimum then meshMinimum else 0,
  }
 end
 return devices
end

function Allocation.editorDevices(draft,config,meshMinimum)
 if not config.wiring then return Allocation.categoryDevices(draft,meshMinimum) end
 local devices={}
 for id,device in config.devices do
  devices[id]={bus=device.bus,allocation=device.allocation,
   reserved=if id=="retaliatorMesh" and device.allocation>=meshMinimum then meshMinimum else 0}
 end
 return devices
end

return Allocation
