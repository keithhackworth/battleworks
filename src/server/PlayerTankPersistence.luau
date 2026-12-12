-- Server-owned player tank data. Runtime tanks and world storage have separate lifecycles.
local Shared = game.ReplicatedStorage.Shared
local Paint = require(Shared.TankPaint)
local Components = require(Shared.VehicleComponents)
local Hardware = require(Shared.BWChassis)
local Compatibility = require(script.Parent.BWProgramCompatibility)
local Progression = require(script.Parent.PlayerProgression)
local Persistence = {}
Persistence.__index = Persistence

local VERSION = 2
local migrations = {
	[0] = function(record)
		record.appearanceDefaults = record.paint
		record.paint = nil
		record.schemaVersion = 1
	end,
 [1] = function(record)
  record.progression=Progression.initial(record)
  record.schemaVersion=2
 end,
}

local function copy(value)
	if type(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = copy(child) end
	return result
end

local function decode(raw, playerId)
	if raw == nil then
		return {schemaVersion = VERSION, playerId = playerId, revision = 0, progression=Progression.initial({})}
	end
	assert(type(raw) == "table" and raw.playerId == playerId, "Invalid player tank record")
	local record = table.clone(raw)
	while record.schemaVersion ~= VERSION do
		local migrate = migrations[record.schemaVersion]
		assert(migrate, "Unsupported player tank schema")
		migrate(record)
	end
	local revision = record.revision
	assert(type(revision) == "number" and revision >= 0 and revision < 9007199254740991
		and revision % 1 == 0, "Invalid player tank revision")
	if record.appearanceDefaults ~= nil then
		record.appearanceDefaults = assert(Paint.normalize(record.appearanceDefaults), "Invalid player appearance defaults")
	end
	return record
end

local function equalPaint(a, b)
	return a ~= nil and a.primary == b.primary and a.secondary == b.secondary and a.trim == b.trim
end

function Persistence.new(adapter, newTransactionId)
	return setmetatable({adapter = adapter, newTransactionId = newTransactionId}, Persistence)
end

function Persistence.roblox(studio)
	local dataStore
	local uncached
	local function store()
		if not dataStore then
			dataStore = game:GetService("DataStoreService"):GetDataStore(
				if studio then "BattleWorksStudioTankProfiles" else "BattleWorksTankProfiles")
		end
		return dataStore
	end
	return Persistence.new({
		read = function(_, key)
			if not uncached then
				uncached = Instance.new("DataStoreGetOptions")
				uncached.UseCache = false
			end
			return store():GetAsync(key, uncached)
		end,
		update = function(_, key, transform) return store():UpdateAsync(key, transform) end,
	}, function() return game:GetService("HttpService"):GenerateGUID(false) end)
end

function Persistence.memory(seed)
	local records = copy(seed or {})
	return {
		read = function(_, key) return copy(records[key]) end,
		update = function(_, key, transform)
			local nextRecord = transform(copy(records[key]))
			if nextRecord == nil then return nil end
			records[key] = copy(nextRecord)
			return copy(nextRecord)
		end,
	}
end

local function read(adapter, key, playerId)
	local ok, raw = pcall(adapter.read, adapter, key)
	if not ok then return nil end
	local valid, record = pcall(decode, raw, playerId)
	if not valid then return nil end
	return record, raw ~= nil
end

function Persistence:load(userId)
	local playerId = tostring(userId)
	local key = "player:" .. playerId
	local record, exists = read(self.adapter, key, playerId)
	if not record then return nil, "load_failed" end
	return {key = key, record = record, exists = exists}
end

local function commit(self, session, kind, value, matches, apply, confirmed)
	local pending = session.pending
	if pending and (pending.kind ~= kind or not matches(pending.value, value)) then return nil, "retry_previous" end
	if not pending then
		local ok, id = pcall(self.newTransactionId)
		if not ok or type(id) ~= "string" or id == "" then return nil, "save_failed" end
		pending = {id = id, kind = kind, value = value}
		session.pending = pending
	end
	session.saving = true
	local base = session.record
	local conflict = false
	local ok, committed = pcall(self.adapter.update, self.adapter, session.key, function(raw)
		local current = decode(raw, base.playerId)
		conflict = (raw ~= nil) ~= session.exists or current.revision ~= base.revision
		if current.lastMutation == pending.id or conflict then return nil end
		current.revision += 1
		current.lastMutation = pending.id
		apply(current, pending.value, pending.id)
		return current
	end)
	if not ok or not committed then
		-- A write can commit before transport fails. Confirm with an uncached read.
		local current, exists = read(self.adapter, session.key, base.playerId)
		if current and (current.lastMutation == pending.id or (confirmed and confirmed(current, pending.id))) then
			committed = current
		else
			session.saving = false
			if current then
				conflict = exists ~= session.exists or current.revision ~= base.revision
				session.pending = nil
			end
			if conflict then
				session.stale = true
				return nil, "reload_required"
			end
			return nil, if current then "save_failed" else "save_unconfirmed"
		end
	end
	session.record = committed
	session.exists = true
	session.pending = nil
	session.saving = false
	return committed
end

function Persistence:saveAppearance(session, value)
	if not session or session.stale then return nil, "reload_required" end
	if session.saving then return nil, "busy" end
	local palette = Paint.normalize(value)
	if not palette then return nil, "invalid_palette" end
	if equalPaint(session.record.appearanceDefaults, palette) and not session.pending then
		session.saving = true
		local current, exists = read(self.adapter, session.key, session.record.playerId)
		session.saving = false
		if not current then return nil, "save_unconfirmed" end
		if exists ~= session.exists or current.revision ~= session.record.revision then
			session.stale = true
			return nil, "reload_required"
		end
		return current
	end
	return commit(self, session, "appearance", palette, equalPaint, function(record, colors)
		record.appearanceDefaults = colors
	end)
end

local function equal(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for key, child in pairs(a) do if not equal(child, b[key]) then return false end end
	for key in pairs(b) do if a[key] == nil then return false end end
	return true
end

-- Independent library mutations share the profile's optimistic transaction.
function Persistence:writeProgram(session, change)
 if not session or session.stale then return nil,"reload_required" end
 if session.saving then return nil,"busy" end
 local library=session.record.programLibrary or {}
 local old=change.id and library[change.id]
 if change.id and (not old or old.revision~=change.revision) then return nil,"program_changed" end
 local source=change.source
 if not change.delete then
  if type(change.name)~="string" or #change.name==0 or #change.name>128 or type(source)~="string"
   or #source>require(Shared.BWConfig).MaxSourceBytes or not utf8.len(source) then return nil,"invalid_program" end
  local count,bytes=0,#source
  for id,program in library do if id~=change.id then count+=1;bytes+=#program.source end end
  if count>=64 or bytes>1048576 then return nil,"library_full" end
 end
 local id
 local saved,reason=commit(self,session,"program",change,equal,function(record,value,transaction)
  id=value.id or "program-"..transaction
  local programs=table.clone(record.programLibrary or {})
  if value.delete then programs[id]=nil
  else
   assert(value.id or not programs[id],"Program identity conflict")
   programs[id]={name=value.name,source=value.source,revision=(value.revision or 0)+1}
  end
  record.programLibrary=programs
 end)
 if saved and not id then id=change.id or "program-"..saved.lastMutation end
 return saved,reason,id
end

-- Read the profile before checking the uncached journal. The revision fence
-- keeps a stale worker from paying again after another worker clears a receipt.
function Persistence:applySettlement(session, id, award, policy, issuedAt)
 local previous=session.record.progression.receipts[id]
 if previous then return previous end
 local saved,reason=commit(self,session,"settlement",{id=id},equal,function(record)
  local progress=copy(record.progression)
  local count=0
  for _ in progress.receipts do count+=1 end
  assert(count<64,"Pending settlement limit")
  progress.cooldowns=progress.cooldowns or {}
  local last=progress.cooldowns[award.bucket]
  local receipt={id=id,credits=0,xp=0,status="Ineligible",reason="The activity reward interval has not elapsed."}
  if not award.minimumInterval or award.minimumInterval==0 or not last or issuedAt-last>=award.minimumInterval then
   local rank=progress.rank
   receipt={id=id,credits=award.credits,xp=award.xp,status="Settled",unlocked=Progression.apply(progress,award,policy)}
   if rank~=progress.rank then receipt.rank=progress.rank end
   if award.minimumInterval and award.minimumInterval>0 then
    for bucket,time in progress.cooldowns do
     if issuedAt-time>=30*24*60*60 then progress.cooldowns[bucket]=nil end
    end
    local buckets=0
    for _ in progress.cooldowns do buckets+=1 end
    assert(last or buckets<128,"Settlement activity limit")
    progress.cooldowns[award.bucket]=issuedAt
   end
  end
  progress.receipts[id]=receipt
  table.insert(progress.recent,receipt)
  if #progress.recent>12 then table.remove(progress.recent,1) end
  record.progression=progress
 end)
 return saved and saved.progression.receipts[id],reason
end

function Persistence:clearSettlement(user,id)
 local session=self:load(user)
 if not session then return false end
 if not session.record.progression.receipts[id] then return true end
 return commit(self,session,"settlementReceipt",{id=id},equal,function(record)
  local progress=table.clone(record.progression)
  progress.receipts=table.clone(progress.receipts)
  progress.receipts[id]=nil
  record.progression=progress
 end)~=nil
end

function Persistence:writePackage(session,revision,id,package)
 if not session or session.stale or session.record.revision~=revision then return nil,"reload_required" end
 if session.saving then return nil,"busy" end
 local library=session.record.tankPackages or {}
 if id and not library[id] then return nil,"package_changed" end
 if not id then
  local count=0
  for _ in library do count+=1 end
  if count>=64 then return nil,"package_limit" end
 end
 local assignedId
 local saved,reason=commit(self,session,"package",{id=id,package=package},equal,function(record,value,transaction)
  assignedId=value.id or "package-"..transaction
  local packages=table.clone(record.tankPackages or {})
  if value.package then
   local old=packages[assignedId]
   assert(value.id or not old,"Package identity conflict")
   local replacement=copy(value.package)
   replacement.revision=(old and old.revision or 0)+1
   packages[assignedId]=replacement
  else packages[assignedId]=nil end
  record.tankPackages=packages
 end)
 if saved and not assignedId then assignedId=id or "package-"..saved.lastMutation end
 return saved,reason,assignedId
end

function Persistence:saveOwnedConfiguration(session, tankId, bus, paint)
	if not session or session.stale then return nil, "reload_required" end
	if session.saving then return nil, "busy" end
	if not (session.record.tanks and session.record.tanks[tankId]) then return nil, "invalid_tank" end
	return commit(self, session, "owned_configuration", {tankId = tankId, bus = bus, paint = paint}, equal, function(record, value)
		local tanks = table.clone(record.tanks)
		local tank = table.clone(tanks[value.tankId])
		tank.configuration = table.clone(tank.configuration)
		tank.configuration.bus = value.bus
		tank.appearance = table.clone(tank.appearance or {})
		if value.paint then
			tank.appearance.colorOverrides = value.paint
			tank.appearance.inheritFleet = false
		end
		tank.revision += 1
		tanks[value.tankId] = tank
		record.tanks = tanks
	end)
end

-- The caller validates the full draft and holds the affected equipment leases.
function Persistence:saveLoadout(session, plan)
 if not session or session.stale then return nil,"reload_required" end
 if session.saving then return nil,"busy" end
 if session.record.revision~=plan.record.revision then return nil,"reload_required" end
 if plan.resolved.programError then return nil,"program_incompatible" end
 local value={tanks={},programId=plan.programId}
 for id in plan.changed do value.tanks[id]=plan.record.tanks[id] end
 if value.programId then value.program=plan.record.programLibrary[value.programId] end
 return commit(self,session,"loadout",value,equal,function(record,update)
  local tanks=table.clone(record.tanks)
  for id,tank in update.tanks do tanks[id]=tank end
  record.tanks=tanks
  if update.programId then
   local library=table.clone(record.programLibrary or {})
   library[update.programId]=update.program
   record.programLibrary=library
  end
 end)
end

-- The bay must authorize the operator and source before calling this server-only grant.
-- Every installed slot is issued a distinct physical instance, even for identical sensors.
function Persistence:grantStarter(session, kind, weapon, draft, details)
	if not session or session.stale then return nil, "reload_required" end
	if session.saving then return nil, "busy" end
	if session.record.starterAssignment then return nil, "already_assigned" end
	local assembly = Components.zoneAssembly({Chassis = "chassis.bunny", Turret = "turret.standard",
		Sensor = "sensor.standard", Sensors = Components.BunnyScannerMounts, Computer = "computer.Bunny", Bus = "bus.standard"}, kind, weapon)
	if not assembly or (type(draft) == "table" and type(draft.allocations) == "table"
		and draft.allocations.retaliatorMesh ~= nil) then return nil, "invalid_starter" end
	local vehicle = Components.resolve(assembly)
	local bus = Hardware.fromCategories(draft, vehicle, "Bunny")
	if not bus then return nil, "invalid_starter" end
	details = details or {}
	local name = details.name or kind
	local source, paint = details.source, details.paint
	if type(name) ~= "string" or #name == 0 or #name > 128 then return nil, "invalid_name" end
	if paint ~= nil then
		paint = Paint.normalize(paint)
		if not paint then return nil, "invalid_palette" end
	end
	local assignProgram = true
	if source ~= nil and source ~= "" then
		local program, syntax = Compatibility.parse(source)
		if not program then return nil, "program_syntax", syntax end
		local result = Compatibility.validate(program, vehicle, bus)
		if not result.ok then
			if not details.stockProgram then return nil, "program_incompatible", result.issues end
			assignProgram = false
		end
	else source = nil end
	local value = {kind = kind, name = name, installed = vehicle.Installed, bus = Hardware.categoryDraft(bus),
		source = source, assignProgram = assignProgram, paint = paint}

	return commit(self, session, "starter", value, equal, function(record, starter, id)
		assert(not record.starterAssignment, "Starter assignment already consumed")
		local tankId = "tank-" .. id
		local inventory = table.clone(record.equipmentInventory or {})
		local tanks = table.clone(record.tanks or {})
		local equipment = {}
		for slot, catalogId in pairs(starter.installed) do
			if slot == "Sensor" then continue end -- The resolved template expands into the physical sensor slots.
			local itemId = "equipment-" .. id .. "-" .. slot
			assert(not inventory[itemId], "Equipment instance already exists")
			inventory[itemId] = {catalogId = catalogId}
			equipment[slot] = itemId
		end
		assert(not tanks[tankId], "Owned tank already exists")
		local programId
		if starter.source then
			local programs = table.clone(record.programLibrary or {})
			programId = "program-" .. id
			assert(not programs[programId], "Owned program already exists")
			programs[programId] = {name = "Starter program", source = starter.source, revision = 1}
			record.programLibrary = programs
		end
		tanks[tankId] = {
			name = starter.name, model = starter.kind, revision = 1,
			hardware = {equipmentBySlot = equipment}, configuration = {bus = starter.bus},
			software = {programId = if starter.assignProgram then programId else nil}, appearance = {colorOverrides = starter.paint},
		}
		record.tanks = tanks
		record.equipmentInventory = inventory
		record.starterAssignment = {tankId = tankId, transactionId = id}
	end, function(record, id)
		return record.starterAssignment and record.starterAssignment.transactionId == id
	end)
end

function Persistence:renameTank(session, tankId, name)
	if not session or session.stale then return nil, "reload_required" end
	if session.saving then return nil, "busy" end
	if type(tankId) ~= "string" or not (session.record.tanks and session.record.tanks[tankId])
		or type(name) ~= "string" or #name == 0 or #name > 128 then return nil, "invalid_tank" end
	return commit(self, session, "rename", {tankId=tankId,name=name}, function(a,b)
		return a.tankId==b.tankId and a.name==b.name
	end, function(record, value)
		local tanks=table.clone(record.tanks)
		local tank=table.clone(tanks[value.tankId])
		tank.name=value.name
		tank.revision+=1
		tanks[value.tankId]=tank
		record.tanks=tanks
	end)
end

return Persistence
