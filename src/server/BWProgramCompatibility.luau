-- Compatibility is evaluated against an assembly and an actual bus, independently of syntax.
local Shared = game.ReplicatedStorage.Shared
local Parser = require(Shared.BWParser)
local Commands = require(Shared.BWCommands)
local Expression = require(Shared.BWExpression)
local Hardware = require(Shared.BWChassis)
local Validator = {}
local stockSources = {}
for _, personality in require(script.Parent.PlaygroundPrograms) do stockSources[personality.source] = true end
local stockPrograms = setmetatable({}, {__mode="k"})

function Validator.parse(source)
 local program, syntax, ast = Parser.parse(source)
 if program and stockSources[source] then stockPrograms[program] = true end
 return program, syntax, ast
end

local queryDevices = {
 get_weapon_speed="weapon", get_weapon_type="weapon", is_weapon_ready="weapon",
 get_turret_direction="turret", get_drivetrain_type="drivetrain",
}
-- Only damage events currently have a production emitter.
local supportedEvents = {OnDamageTaken=true}
local events = {
 OnDamageTaken="mesh", OnTankDetected="scanner", OnWallDetected="scanner", OnCliffDetected="scanner",
 OnWeaponReady="weapon",
}

function Validator.validate(program, vehicle, bus)
 local issues, seen = {}, {}
 local function issue(code, requirement, line)
  local key = code..":"..requirement
  if seen[key] then return end
  seen[key] = true
  table.insert(issues,{code=code, requirement=requirement, line=line})
 end
 local valid = Hardware.validate(bus)
 if not valid or not vehicle or not vehicle.Resolved or bus.tier~=vehicle.Computer.Tier then
  issue("invalid_configuration","resolved assembly and valid bus")
  return {ok=false, issues=issues}
 end
 local function device(name, powered, line)
  local angle = tonumber(name:match("^sensor(%d+)$"))
  local installed = if angle then Hardware.scannerAt(bus,vehicle,angle) ~= nil
   elseif name=="drivetrain" then vehicle.Drivetrain~=nil
   elseif name=="turret" then vehicle.Turret~=nil
   elseif name=="weapon" then vehicle.Weapon~=nil
   elseif name=="retaliatorMesh" then bus.devices[name]~=nil else false
  if not installed or not bus.devices[name] then issue("missing_device",name,line)
  elseif powered and Hardware.effective(bus,name,vehicle)<=0 then issue("unpowered_device",name,line) end
 end
 local stock = stockPrograms[program] == true
 local function command(name, value, known, line)
  if name=="Scanner" then
   if known and type(value)=="number" then device("sensor"..value,true,line)
   elseif stock and not known then
    -- Stock personalities select among the eight physical scanner directions.
    for _, angle in Hardware.Angles do device("sensor"..angle,true,line) end
   else issue("unverifiable_requirement","dynamic scanner selection",line) end
  elseif name=="abort_command" or name=="clear_queue" then
   if known and type(value)=="string" then device(value,false,line)
   elseif stock and not known then
    -- Their queue helpers use a device reported by an issued stock command.
    -- The parsed commands already check each device they can submit to.
   else issue("unverifiable_requirement","dynamic queue device",line) end
  elseif name=="fire" then device("weapon",true,line)
  elseif name=="aim_at" or name:sub(1,6)=="turret" then device("turret",true,line)
  elseif Commands.moves[name] or Commands.steering[name] or name=="stop" or name=="turn_left" or name=="turn_right" then
   device("drivetrain",name~="stop",line)
   if (Commands.steering[name] or Commands.turns[name]) and not vehicle.Capabilities.Steer then
    issue("missing_capability","steering",line)
   end
  elseif queryDevices[name] then device(queryDevices[name],false,line) end
 end
 local visited = {}
 local function walk(node)
  if type(node)~="table" or visited[node] then return end
  visited[node]=true
  if node.kind=="call" and node.args and not node.userFunction then
   local arg=node.args[1]
   local known,value
   if arg then
    local ok, constant, literal=pcall(Expression.constant,arg.expression)
    if ok then known,value=constant,literal end
   end
   if known and node.name=="Scanner" and type(value)=="number" then
    value=if arg.key=="position" then value*45 else value%360
   end
   command(node.name,value,known,node.line)
  elseif type(node.op)=="string" and node.op:sub(1,1)~="$" then
   command(node.op,node.value,true,node.line)
  end
  for _,child in pairs(node) do walk(child) end
 end
 for id in pairs(program.streams or {[1]=program}) do
  if id>Hardware.Tiers[bus.tier].threads then issue("thread_capacity","thread "..id) end
 end
 for name, handler in pairs(program.eventHandlers or {}) do
  if not supportedEvents[name] then issue("unverifiable_requirement",name.." event dispatch",handler.line) end
  local capability=events[name]
  if capability=="mesh" then
   if not Hardware.retaliatorOperational(bus) then issue("missing_capability","powered Retaliator Mesh",handler.line) end
  elseif capability=="scanner" then
   local powered=false
   for angle in pairs(vehicle.Sensors) do
    if Hardware.effective(bus,"sensor"..angle,vehicle)>0 then powered=true;break end
   end
   if not powered then issue("missing_capability","powered scanner for "..name,handler.line) end
  elseif capability=="weapon" then device("weapon",true,handler.line)
  end
 end
 walk(program)
 table.sort(issues,function(a,b)
  return a.code..a.requirement < b.code..b.requirement
 end)
 return {ok=#issues==0,issues=issues}
end

-- Library feedback can report uncertainty without relaxing deployment checks.
function Validator.inspect(source,vehicle,bus)
 local program, syntax=Validator.parse(source)
 if not program then
  local message=if type(syntax)=="table" then syntax.message else tostring(syntax)
  return {status="Incompatible",issues={{severity="error",message=message,line=type(syntax)=="table" and syntax.line or nil}}}
 end
 if not vehicle or not bus then return {status="Select a tank",issues={}} end
 local result=Validator.validate(program,vehicle,bus)
 local status,issues="Compatible",{}
 local available=vehicle.Computer.threads
 local highest,used=1,0
 for id,stream in program.streams or {[1]=program} do
  highest=math.max(highest,id)
  if #stream>0 then used+=1 end
 end
 local function add(severity,message,line)
  table.insert(issues,{severity=severity,message=message,line=line})
  if severity=="error" then status="Incompatible"
  elseif status=="Compatible" then status="Compatible with warnings" end
 end
 for _,issue in result.issues do
  local code=issue.code
  if code=="thread_capacity" then
   if highest>available and not issues.threadCapacity then
    local stream=program.streams[highest]
    add("error",string.format("BW code requires %d threads. This tank has %d.",highest,available),stream[1] and stream[1].line)
    issues.threadCapacity=true
   end
  elseif code=="unverifiable_requirement" then add("warning","Cannot verify "..issue.requirement.." before execution.",issue.line)
  elseif code=="missing_device" then add("error","Install device "..issue.requirement..".",issue.line)
  elseif code=="unpowered_device" then add("error","Allocate bus power to "..issue.requirement..".",issue.line)
  elseif code=="missing_capability" then add("error","This tank requires "..issue.requirement..".",issue.line)
  else add("error","Check the tank assembly and bus configuration.",issue.line) end
 end
 issues.threadCapacity=nil
 if used<available then add("warning",string.format("BW code uses %d threads. This tank has %d.",used,available)) end
 return {status=status,issues=issues}
end

return Validator
