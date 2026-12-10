-- All animation is cosmetic. Anchored parts never participate in combat or physics.
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local TerrainEffects = require(script.Parent.TerrainEffects)
local TankTrails = require(script.Parent.TankTrails)
local Paint = require(game.ReplicatedStorage.Shared.TankPaint)
local RattlerVisual = require(script.Parent.RattlerVisual)
local BarrelAnimation = require(script.Parent.BarrelAnimation)
local ScannerVisual = require(script.Parent.ScannerVisual)
local DamageVisual = require(script.Parent.DamageVisual)
local CombatVisual = require(script.Parent.TankCombatVisual)
local ScorpionVisual = require(script.Parent.ScorpionVisual)
local ClassVisual = require(script.Parent.TankClassVisual)
local Simulation = require(game.ReplicatedStorage.Shared.TankSimulation)
local Components = require(game.ReplicatedStorage.Shared.VehicleComponents)
local Renderer = {}
Renderer.__index = Renderer
local BARREL_DIAMETER = 1.6
local MUZZLE_DIAMETER = 1.8
local function part(parent, name, size, color, className)
	local p = Instance.new(className or "Part")
	p.Name = name; p.Size = size; p.Color = color; p.Anchored = true
	p.CanCollide = false; p.CanTouch = false; p.CanQuery = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
-- Repeat paint colors across both assemblies, with trim reserved for hardware accents.
local paintRoles={WheelGreenHub="secondary",WheelYellowHub="trim"}


function Renderer.new(id, tankType, weaponId, inspection, components)
	local self = setmetatable({ recoil = 0, bounce = 0, bounceVelocity = 0, movement = 0, bounceClock = 0 }, Renderer)
	self.tankType = tankType or "Boomer"
 self.inspection=inspection~=nil
 self.components=inspection and inspection.components or components or Components.forWeapon(self.tankType,weaponId)
 self.weapon=self.components.Weapon; self.weaponId=self.components.Installed.Weapon
 self.gatling=self.weapon.Visual.Kind=="Gatling"
 self.jackhammer=self.components.Recoil.Kind=="Jackhammer"
 self.inertial=self.components.Mobility.Motion=="Inertial" or self.jackhammer
 self.shotState={}; Components.bind(self.shotState,self.components)
 self.visualClass=(inspection and inspection.visualClass) or self.components.Chassis.VisualClass or "Bunny"
 self.progressionHull=self.components.Chassis.WeaponPivotHeight~=nil
 local mobility=if self.progressionHull then ClassVisual.Mobility else ClassVisual.LegacyMobility
 self.mobility=mobility[self.visualClass]
 self.scannerMount=if self.progressionHull then ClassVisual.Designs[self.visualClass].scanner else nil
 self.scorpionBenchmark=self.visualClass=="Scorpion" and inspection and inspection.scorpionBenchmark
 self.model = Instance.new("Model"); self.model.Name = "Tank_" .. id; self.model.Parent = if inspection then inspection.parent else workspace
 self.model:SetAttribute("TankType",self.tankType)
 self.model:SetAttribute("TankClass",self.visualClass)
 local primary,secondary,trim=table.unpack(ClassVisual.Palettes[self.visualClass])
	local rubber = Color3.fromRGB(43, 49, 60)
	local steel = Color3.fromRGB(122, 132, 150)
	self.details = {}
	self.paintParts = {}
	local function detail(name, size, color, anchor, offset, shape)
		local wedge = shape=="WedgePart"
		local mesh=typeof(shape)=="Instance"
  local p
  if mesh then
   p=shape:Clone()
   p.Name=name; p.Size=size; p.Color=color; p.Anchored=true
   p.CanCollide=false; p.CanTouch=false; p.CanQuery=false
   p.Material=Enum.Material.SmoothPlastic; p.Parent=self.model
  else
   p=part(self.model,name,size,color,if wedge then "WedgePart" else nil)
   if shape and not wedge then p.Shape=shape end
  end
		table.insert(self.details, { part = p, anchor = anchor, offset = offset })
		local stem=name:gsub("Face[YZ]$",""):gsub("Edge[XYZ]$",""):gsub("Corner$","")
  local role
  if anchor~="barrel" and anchor~="rotor" then
   role=paintRoles[stem] or (if color==primary then "primary" elseif color==secondary then "secondary" elseif color==trim then "trim" else nil)
  end
		if role then table.insert(self.paintParts,{part=p,role=role,factory=color}) end
		return p
	end
	-- A solid rounded box: flat faces, twelve round edges and eight corner caps.
	-- All pieces share one anchor, so they move as a single cosmetic surface.
	local function rounded(name, size, radius, color, anchor, offset)
		local core = size - Vector3.one * (2 * radius)
		local face = detail(name, Vector3.new(core.X, core.Y, size.Z), color, anchor, offset)
		detail(name .. "FaceY", Vector3.new(size.X, core.Y, core.Z), color, anchor, offset)
		detail(name .. "FaceZ", Vector3.new(core.X, size.Y, core.Z), color, anchor, offset)
		for _, u in {-1, 1} do for _, v in {-1, 1} do
			detail(name .. "EdgeX", Vector3.new(core.X, radius*2, radius*2), color, anchor,
				offset * CFrame.new(0, u*core.Y/2, v*core.Z/2), Enum.PartType.Cylinder)
			detail(name .. "EdgeY", Vector3.new(core.Y, radius*2, radius*2), color, anchor,
				offset * CFrame.new(u*core.X/2, 0, v*core.Z/2) * CFrame.Angles(0, 0, math.pi/2), Enum.PartType.Cylinder)
			detail(name .. "EdgeZ", Vector3.new(core.Z, radius*2, radius*2), color, anchor,
				offset * CFrame.new(u*core.X/2, v*core.Y/2, 0) * CFrame.Angles(0, math.pi/2, 0), Enum.PartType.Cylinder)
			for _, w in {-1, 1} do
				detail(name .. "Corner", Vector3.one * radius*2, color, anchor,
					offset * CFrame.new(u*core.X/2, v*core.Y/2, w*core.Z/2), Enum.PartType.Ball)
			end
		end end
		face:SetAttribute("ArmorSize",size)
		return face
	end
 local colors={body=primary,deck=secondary,trim=trim,steel=steel,dark=rubber}
 if self.scorpionBenchmark then ScorpionVisual.build(self,detail,colors)
 else ClassVisual.build(self,detail,rounded,colors) end
 if self.gatling then
  RattlerVisual.build(self,detail,{deck=Color3.fromRGB(91,102,117),steel=steel,dark=rubber})
 else
		self.cannon = detail("Cannon", Vector3.new(6, BARREL_DIAMETER, BARREL_DIAMETER), steel, "barrel", CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi/2, 0), Enum.PartType.Cylinder)
		detail("Mantlet", Vector3.new(1, 2.1, 2.1), Color3.fromRGB(91,102,117), "barrel", CFrame.new(0, 0, -2) * CFrame.Angles(0, math.pi/2, 0), Enum.PartType.Cylinder)
		detail("BarrelCollar", Vector3.new(0.75, 1.95, 1.95), steel, "barrel", CFrame.new(0, 0, -2.65) * CFrame.Angles(0, math.pi/2, 0), Enum.PartType.Cylinder)
		for _, z in {-3.05, -6.85} do
			detail("BarrelBand", Vector3.new(0.16, MUZZLE_DIAMETER, MUZZLE_DIAMETER), rubber, "barrel", CFrame.new(0, 0, z) * CFrame.Angles(0, math.pi/2, 0), Enum.PartType.Cylinder)
		end
		detail("MuzzleBore", Vector3.new(0.025, 1.3, 1.3), Color3.fromRGB(16, 20, 24), "barrel", CFrame.new(0, 0, -7.015) * CFrame.Angles(0, math.pi/2, 0), Enum.PartType.Cylinder)
		-- Reusable parts swell along the barrel, then open the muzzle in a cartoon cough.
		self.barrelBulge = part(self.model, "BarrelBulge", Vector3.new(BARREL_DIAMETER, BARREL_DIAMETER, 2), steel)
		self.barrelBulge.Shape = Enum.PartType.Ball; self.barrelBulge.Transparency = 1
		self.muzzleSwell = part(self.model, "MuzzleSwell", Vector3.new(0.22, MUZZLE_DIAMETER, MUZZLE_DIAMETER), steel)
		self.muzzleSwell.Shape = Enum.PartType.Cylinder; self.muzzleSwell.Transparency = 1
		self.coughBore = part(self.model, "CoughBore", Vector3.new(0.03, 1.3, 1.3), rubber)
		self.coughBore.Shape = Enum.PartType.Cylinder; self.coughBore.Transparency = 1
	end
 self.treads={}
 if self.components.Mobility.Kind=="Wheeled" then
  if self.scorpionBenchmark then ScorpionVisual.wheels(self,detail,colors)
  else RattlerVisual.buildWheels(self,detail,colors) end
 else
  local m=self.mobility
  local center=m.radius+.09
  local diameter=m.radius*2
  self.left=part(self.model,"LeftTrack",Vector3.new(m.width,diameter-.15,m.straight),rubber)
  self.right=part(self.model,"RightTrack",self.left.Size,rubber)
  for _,side in {-1,1} do
   for _,z in {-m.straight/2,m.straight/2} do
    detail("TrackEnd",Vector3.new(m.width,diameter-.10,diameter-.10),rubber,"base",CFrame.new(side*m.trackX,center,z),Enum.PartType.Cylinder)
   end
   for i=1,m.wheels do
    local z=((i-1)/(m.wheels-1)-.5)*m.straight
    local x=m.trackX+m.width/2
    detail("RoadWheel",Vector3.new(.18,diameter*.78,diameter*.78),steel,"base",CFrame.new(side*x,center,z),Enum.PartType.Cylinder)
    detail("WheelGreenHub",Vector3.new(.22,diameter*.56,diameter*.56),secondary,"base",CFrame.new(side*(x+.05),center,z),Enum.PartType.Cylinder)
    detail("Axle",Vector3.new(.22,.41,.41),steel,"base",CFrame.new(side*(x+.09),center,z),Enum.PartType.Cylinder)
   end
   local spacing=(2*m.straight+2*math.pi*m.radius)/m.shoes
   for index=1,m.shoes do
    local p=part(self.model,"TrackShoe",Vector3.new(m.width+.10,.18,spacing*.88),Color3.fromRGB(72,82,100))
    local pad
    if self.scorpionBenchmark or self.progressionHull then
     p.Color=Color3.fromRGB(47,51,59)
     pad=part(self.model,"TrackShoeCleat",Vector3.new(m.width*.76,.035,spacing*.37),Color3.fromRGB(76,81,89))
     pad.CastShadow=false
    end
    table.insert(self.treads,{part=p,pad=pad,side=side,index=index})
   end
  end
 end
	ScannerVisual.build(self,detail)
	if not self.inspection then CombatVisual.attach(self) end
	return self
end
function Renderer:setPaint(paint)
 local key=paint and (paint.primary..paint.secondary..paint.trim)
 if self.paintKey==key then return end
 self.paintKey=key
 local colors={}
 if paint then for _,role in Paint.Roles do colors[role]=Paint.color(paint[role]) end end
 for _,record in self.paintParts do
  local part=record.part
  local color=colors[record.role] or record.factory
  if self.death and self.death.colors[part] then self.death.colors[part]=color else part.Color=color end
 end
end
function Renderer:fire(rock,windup)
	if self.gatling then self.recoil=self.weapon.Visual.Recoil; RattlerVisual.jolt(self,rock); return end
	self.recoil = self.weapon.Visual.Recoil
	self.shotAge = if self.weapon.Visual.Swelling then 0 else nil
	self.shotWindup = windup
end
function Renderer:resetPose(state)
	TankTrails.reset(self)
	self.position = state.position; self.yaw = state.yaw
 self.trackPhase=0; self.trackTurn=0
	self.turretYaw, self.turretPitch = Simulation.turretAngles(state)
	self.recoil = 0; self.shotAge = nil
	self.terrainEffectAge=0; self.lastSurface=nil
	self.landingSerial=state.landingSerial or 0
	self.rockSerial=state.flightShotSerial or 0; self.visualRollKick=0; self.rockHold=0
	self.bodyPitch = state.bodyPitch or 0; self.bodyRoll = state.bodyRoll or 0
	self.trackPitch=state.groundPitch or 0;self.trackRoll=state.groundRoll or 0
	self.bounce = state.bounce or 0; self.bounceVelocity = 0; self.movement = 0; self.bounceClock = 0
	if not self.gatling then
		self.cannon.Size = Vector3.new(6, BARREL_DIAMETER, BARREL_DIAMETER)
		self.barrelBulge.Transparency = 1; self.muzzleSwell.Transparency = 1; self.coughBore.Transparency = 1
	end
end
function Renderer:update(state, dt)
	local alpha = 1 - math.exp(-18 * dt)
	local previousPosition=self.position
	self.position = if self.position then self.position:Lerp(state.position, alpha) else state.position
	local landed=(state.landingSerial or 0)>(self.landingSerial or 0)
	if self.inertial and previousPosition then
		local y=if landed then state.position.Y else previousPosition.Y+(state.position.Y-previousPosition.Y)*(1-math.exp(-60*dt))
		self.position=Vector3.new(self.position.X,y,self.position.Z)
	end
	local function smoothAngle(current, target)
		if not current then return target end
		return current + math.atan2(math.sin(target - current), math.cos(target - current)) * alpha
	end
	local previousYaw=self.yaw
 self.yaw = smoothAngle(previousYaw, state.yaw)
	local actualYaw,actualPitch = Simulation.turretAngles(state)
	self.turretYaw = smoothAngle(self.turretYaw, actualYaw)
	self.turretPitch = smoothAngle(self.turretPitch, actualPitch or 0)
	self.recoil *= math.exp(-12 * dt)
	if self.shotAge then self.shotAge += math.max(dt, 0) end
	local swelling = BarrelAnimation.sample(self.shotAge,self.shotWindup,self.weapon.FireWindup)
	if not swelling.active or state.health <= 0 then self.shotAge = nil; swelling = BarrelAnimation.sample(nil) end
	if not self.gatling then
		self.cannon.Size = Vector3.new(6, BARREL_DIAMETER*swelling.barrelScale, BARREL_DIAMETER*swelling.barrelScale)
	end
	-- Suspension is server-owned because the tilted barrel now controls shots.
	local suspensionAlpha=if self.inertial then 1-math.exp(-50*dt) else alpha
	self.bounce += ((state.bounce or 0)-self.bounce)*suspensionAlpha
	self.bodyPitch = (self.bodyPitch or 0)+((state.bodyPitch or 0)-(self.bodyPitch or 0))*suspensionAlpha
	self.bodyRoll = (self.bodyRoll or 0)+((state.bodyRoll or 0)-(self.bodyRoll or 0))*suspensionAlpha
	local base = CFrame.new(self.position) * CFrame.Angles(0, self.yaw, 0)
	local body = base * CFrame.new(0, 2.1+self.bounce, 0) * CFrame.Angles(self.bodyPitch, 0, self.bodyRoll)
	local turret = CFrame.new(self.position + Vector3.new(0, self.components.Turret.MuzzleHeight+self.bounce, 0)) * CFrame.Angles(0, self.yaw, 0) * CFrame.Angles(self.bodyPitch, 0, self.bodyRoll) * CFrame.Angles(0, self.turretYaw-self.yaw, 0)
	if self.components.Mobility.Motion=="Inertial" or self.jackhammer then
		local pivotHeight=self.components.Turret.MuzzleHeight+self.bounce
		local roll=if self.jackhammer then RattlerVisual.rock(self,state,dt) else self.bodyRoll
		-- One common pose for wheels, hull and turret, rocking about the weapon
		-- mount so presentation cannot move the authoritative muzzle origin.
		base=base*CFrame.new(0,pivotHeight,0)*CFrame.Angles(self.bodyPitch,0,roll)*CFrame.new(0,-pivotHeight,0)
		body=base*CFrame.new(0,2.1+self.bounce,0)
		turret=base*CFrame.new(0,pivotHeight,0)*CFrame.Angles(0,self.turretYaw-self.yaw,0)
	end
	local tracks=base
	if self.left then
		if self.components.Mobility.Motion~="Inertial" and not self.jackhammer then
			self.trackPitch=(self.trackPitch or 0)+((state.groundPitch or 0)-(self.trackPitch or 0))*suspensionAlpha
			self.trackRoll=(self.trackRoll or 0)+((state.groundRoll or 0)-(self.trackRoll or 0))*suspensionAlpha
			tracks=base*CFrame.Angles(self.trackPitch,0,self.trackRoll)
		end
		self.left.CFrame = tracks * CFrame.new(-self.mobility.trackX,self.mobility.radius+.09,0)
		self.right.CFrame = tracks * CFrame.new(self.mobility.trackX,self.mobility.radius+.09,0)
	end
	local barrel = turret * CFrame.Angles(self.turretPitch, 0, 0) * CFrame.new(0, 0, self.recoil * 0.8)
 if self.weapon.Trajectory then
  local pose=self.shotState
  pose.position=self.position; pose.yaw=self.yaw; pose.turretYaw=self.turretYaw; pose.turretPitch=self.turretPitch
  pose.bodyPitch=self.bodyPitch; pose.bodyRoll=self.bodyRoll; pose.bounce=self.bounce; pose.groundPlaneY=state.groundPlaneY
  pose.groundHeight=state.groundHeight;pose.lift=state.lift;pose.verticalSpeed=state.verticalSpeed
  local pivot,direction=Simulation.shotPose(pose)
  barrel=CFrame.lookAt(pivot,pivot+direction,turret.UpVector)*CFrame.new(0,0,self.recoil*0.8)
 end
	self.muzzleFrame = barrel*CFrame.new(0,0,-self.weapon.MuzzleOffset)
	local spin=if self.gatling then RattlerVisual.spin(self,state,dt) else 0
	local anchors = { body = body, base = tracks, turret = turret, barrel = barrel, rotor = barrel*CFrame.Angles(0,0,spin) }
	if self.wheels then RattlerVisual.wheelFrames(self,state,dt,base,anchors) end
	for _, item in self.details do item.part.CFrame = anchors[item.anchor] * item.offset end
	if not self.gatling then
		self.barrelBulge.Size = Vector3.new(swelling.bulge, swelling.bulge, 2.6)
		self.barrelBulge.CFrame = barrel * CFrame.new(0, 0, swelling.z)
		local mouth = MUZZLE_DIAMETER + swelling.flare*1.8
		self.muzzleSwell.Size = Vector3.new(0.3, mouth, mouth)
		self.muzzleSwell.CFrame = barrel * CFrame.new(0, 0, -6.95) * CFrame.Angles(0, math.pi/2, 0)
		self.coughBore.Size = Vector3.new(0.035, mouth*0.72, mouth*0.72)
		self.coughBore.CFrame = barrel * CFrame.new(0, 0, -7.12) * CFrame.Angles(0, math.pi/2, 0)
	end
	local radius, straight = self.mobility.radius,self.mobility.straight
	local arc = math.pi * radius
	local perimeter = 2 * straight + 2 * arc
 if self.left then
  self.trackPhase=((self.trackPhase or 0)-state.speed*dt)%perimeter
  self.trackTurn=((self.trackTurn or 0)-(self.yaw-(previousYaw or self.yaw))*self.mobility.trackX)%perimeter
 end
 for _, tread in self.treads do
		local t = ((tread.index-1)*perimeter/self.mobility.shoes + self.trackPhase+tread.side*self.trackTurn) % perimeter
		local y, z, angle
		if t < straight then
			y, z, angle = radius, -straight/2+t, 0
		elseif t < straight+arc then
			local a = (t-straight)/radius
			y, z, angle = radius*math.cos(a), straight/2+radius*math.sin(a), a
		elseif t < 2*straight+arc then
			y, z, angle = -radius, straight/2-(t-straight-arc), math.pi
		else
			local a = (t-2*straight-arc)/radius
			y, z, angle = -radius*math.cos(a), -straight/2-radius*math.sin(a), math.pi+a
		end
		tread.part.CFrame = tracks * CFrame.new(tread.side*self.mobility.trackX, self.mobility.radius+(if self.scorpionBenchmark or self.progressionHull then .115 else .09)+y, z) * CFrame.Angles(angle, 0, 0)
  if tread.pad then tread.pad.CFrame=tread.part.CFrame*CFrame.new(0,.095,0) end
	end
	for _, p in self.model:GetChildren() do
		if p:IsA("BasePart") or p:IsA("Part") then p.Transparency = if state.health <= 0 then 0.35 else 0 end
	end
	if not self.gatling then
		self.barrelBulge.Transparency = if swelling.active then 1-swelling.opacity else 1
		self.muzzleSwell.Transparency = if swelling.active then 1-swelling.flare else 1
		self.coughBore.Transparency = if swelling.active then 1-swelling.flare else 1
	end
	if landed and self.jackhammer and state.health>0 then
		RattlerVisual.landing(state.position,part)
	end
	self.landingSerial=state.landingSerial or 0
	if self.inspection then return end
	DamageVisual.update(self,state,dt,part,anchors)
	CombatVisual.update(self,state,part,anchors,dt)
	DamageVisual.poseMarks(self)
	ScannerVisual.update(self,state,dt)
	TerrainEffects.update(self,state,dt)
	TankTrails.update(self,state,dt)
end
function Renderer:destroy() self.model:Destroy() end
-- Exaggerated cosmetic burst readable from the normal battlefield camera; no Explosion/force or damage is involved.
function Renderer.shot(origin, direction, tankType, weaponId)
	if Components.forWeapon(tankType or "Boomer",weaponId).Weapon.Visual.Kind=="Gatling" then RattlerVisual.shot(origin,direction,part); return end
	direction = direction or Vector3.new(0, 0, -1)
	local frame = CFrame.lookAt(origin, origin + direction)
	local center = origin - direction*0.2
	local flash = part(workspace, "MuzzleFlash", Vector3.new(3.2, 3.2, 3.2), Color3.fromRGB(255, 240, 150))
	flash.Shape = Enum.PartType.Ball; flash.Material = Enum.Material.Neon; flash.Position = center; flash.CastShadow = false
	TweenService:Create(flash, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.05), { Size = Vector3.new(5.5,5.5,5.5), Transparency = 1 }):Play()
	Debris:AddItem(flash, 0.35)
	for index = 1, 12 do
		local angle = (index-1)*math.pi/6
		local radial = frame.RightVector*math.cos(angle) + frame.UpVector*math.sin(angle)
		local spark = part(workspace, "MuzzleSpark", Vector3.new(0.55,0.55,2.2),
			if index%2 == 0 then Color3.fromRGB(255,176,32) else Color3.fromRGB(255,238,137))
		spark.Material = Enum.Material.Neon; spark.CastShadow = false
		spark.CFrame = CFrame.lookAt(center+radial*1.1, center+radial*2.1)
		local endpoint = center + radial*(if index%2 == 0 then 4.2 else 5.5) + direction*0.15
		TweenService:Create(spark, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.04), {
			CFrame = CFrame.lookAt(endpoint, endpoint+radial), Size = Vector3.new(0.18,0.18,0.75), Transparency = 1,
		}):Play()
		Debris:AddItem(spark, 0.42)
	end
end
return Renderer
