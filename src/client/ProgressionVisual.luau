-- Closed cross sections describe continuous bodywork independently of mounts.
-- Section coordinates are world-height relative to the vehicle's ground plane.
local Surface=require(script.Parent.ArmorSurface)
local Visual={}
local v=Vector3.new
local cf=CFrame.new
local rgb=Color3.fromRGB
local dark=rgb(34,40,52)
local metal=rgb(101,111,126)

-- Each section defines z, floor, outer width, shoulder height, and crown.
local function loft(detail,name,sections,anchor,origin,color)
 local points,faces={},{}
 for _,s in sections do
  local z,b,x,y,crown,roof=table.unpack(s)
  for _,p in {{-x*.73,b},{-x,y},{-crown,roof},{crown,roof},{x,y},{x*.73,b}} do
   table.insert(points,v(p[1],p[2]-origin,z))
  end
 end
 table.insert(faces,{1,2,3,4,5,6})
 for offset=0,#points-12,6 do
  for i=1,6 do
   local a,b=offset+i,offset+i%6+1
   table.insert(faces,{b,a,a+6,b+6})
  end
 end
 local n=#points
 table.insert(faces,{n,n-1,n-2,n-3,n-4,n-5})
 return Surface.build(detail,name,points,faces,color,anchor)
end

-- Front-to-rear silhouettes were drawn separately. The roof profile is also
-- the structural shape of each turret housing around the common gun anchor.
local designs={
 Bunny={
  body={{-2.67,.66,.83,.86,.55,1.05},{-1.58,.59,1.39,1.17,.88,1.55},
   {.36,.57,1.53,1.66,.92,2.07},{1.57,.58,1.48,1.43,1.00,1.89},{2.38,.64,1.10,1.20,.75,1.46}},
  turret={{-.60,2.19,.72,2.56,.54,2.94},{.13,2.16,1.15,2.69,.78,3.27},
   {.90,2.18,1.12,2.64,.76,3.23},{1.23,2.32,.72,2.64,.52,2.93}},
  turretDatum=2.72,scanner={1.03,1.62,1.42},
 },
 Raptor={
  body={{-3.37,.63,.75,1.00,.49,1.12},{-2.50,.64,1.63,1.18,.82,1.52},
   {-.74,.68,2.07,1.49,1.10,2.10},{.40,.72,2.03,1.88,1.22,2.29},
   {2.10,.73,2.12,1.96,1.11,2.10},{3.12,.83,1.42,1.72,.92,1.92}},
  turret={{-.72,2.53,.82,2.77,.56,3.33},{.12,2.49,1.30,2.97,.84,3.47},
   {1.44,2.54,1.58,3.13,.75,3.52},{1.82,2.68,1.41,3.21,.67,3.47}},
  turretDatum=3.02,scanner={1.38,2.01,1.81},
 },
 Rhino={
  body={{-3.90,.63,1.61,1.05,1.23,1.34},{-3.10,.75,2.13,1.67,1.54,1.93},
   {-1.38,.72,2.48,2.17,1.53,2.58},{1.60,.73,2.53,2.17,1.62,2.66},
   {3.56,.81,2.22,1.80,1.43,2.23}},
  turret={{-.80,2.74,1.35,3.06,1.08,3.82},{.10,2.70,1.79,3.20,1.33,4.16},
   {1.55,2.74,1.79,3.25,1.34,4.17},{2.02,2.95,1.32,3.34,1.08,3.87}},
  turretDatum=3.38,scanner={1.52,2.28,2.32},
 },
 Mantis={
  body={{-4.37,.55,.35,.90,.21,1.19},{-3.49,.58,1.54,1.13,.70,1.75},
   {-2.00,.68,2.42,1.78,1.10,2.40},{-.32,.70,2.69,2.33,1.28,2.76},
   {1.71,.72,2.60,2.25,1.45,2.57},{3.95,.89,2.01,1.95,1.24,2.26}},
  turret={{-.91,2.82,.82,3.30,.57,3.81},{.18,2.77,1.65,3.47,.74,4.35},
   {1.29,2.90,1.94,3.53,1.02,4.34},{2.15,3.15,1.29,3.58,.64,3.98}},
  turretDatum=3.55,scanner={1.67,2.44,2.46},
 },
}
Visual.Designs=designs

function Visual.build(self,detail,rounded,colors,light)
 local class=self.visualClass
 local d=designs[class]
 local m=self.mobility
 local tracked=self.components.Mobility.Kind=="Tracked"
 local function bodyPart(name,x,y,z,size,color,pitch,yaw,shape)
  return detail(name,size,color,"body",cf(x,y-2.1,z)*CFrame.Angles(pitch or 0,yaw or 0,0),shape)
 end
 local function glow(name,x,y,z,size,pitch,yaw,tint)
  local lamp=bodyPart(name,x,y,z,size,tint or light,pitch,yaw)
  lamp.Material=Enum.Material.Neon;lamp.CastShadow=false
 end
 self.chassis=loft(detail,class.."Hull",d.body,"body",2.1,colors.body)
 local ringRadius=({Bunny=.68,Raptor=.95,Rhino=1.25,Mantis=1.16})[class]
 local ringTop=self.components.Turret.MuzzleHeight-.42
 local ringBase=d.body[math.ceil(#d.body/2)][6]-.11
 if ringTop>ringBase then
  -- Cylinder axis is local X.
  detail("TurretBearing",v(ringTop-ringBase,ringRadius*2,ringRadius*2),dark,"body",
   cf(0,(ringTop+ringBase)/2-2.1,.22)*CFrame.Angles(0,0,math.pi/2),Enum.PartType.Cylinder)
 end
 if class=="Bunny" then
  self.turret=rounded("Turret",v(2.12,1.12,1.78),.34,colors.deck,"turret",cf(0,.04,.40))
  local hood=cf(0,1.44-2.1,-1.24)*CFrame.Angles(-.30,0,0)
  rounded("SlopingHood",v(1.78,.28,1.98),.13,colors.deck,"body",hood)
  detail("HoodInset",v(.87,.06,.63),dark,"body",hood*cf(0,.18,-.22))
  detail("TurretCrown",v(.79,.10,.64),colors.trim,"turret",cf(0,.63,.39))
  detail("TurretAccent",v(.48,.085,.22),colors.trim,"turret",cf(0,.68,.43))
 else
  self.turret=loft(detail,class.."Turret",d.turret,"turret",d.turretDatum,colors.deck)
  detail("TurretCrown",v(if class=="Rhino" then 1.47 else 1.02,.18,.9),colors.trim,"turret",
   cf(0,if class=="Raptor" then .50 else .81,.83))
 end
 for _,side in {-1,1} do
  if tracked then
   -- High belt cowl bridges each end of the hull and follows the hull pose.
   -- Its skirt is outboard of the animated belt and ground-aligned below.
   local x=m.trackX
   local edge=m.radius*2+.37
   local length=m.straight+1.22
   bodyPart("TrackBridge",side*x,edge,0,v(m.width+.16,.19,length),colors.body)
   local skirt=if class=="Mantis" then 1.04 elseif class=="Rhino" then .75 else .42
   detail("TrackArmorSkirt",v(.14,skirt,m.straight*.88),colors.deck,"base",
    cf(side*(x+m.width/2+.12),edge-.12-skirt/2,.15))
   if class=="Mantis" or class=="Rhino" then
    for i=1,3 do
     detail("TrackArmorInsert",v(.06,skirt*.63,.66),colors.trim,"base",
      cf(side*(x+m.width/2+.21),edge-.12-skirt/2,(i-2)*1.02+.15)*CFrame.Angles(side*.32,0,0))
    end
   end
  else
   local fenderTop=m.wheelRadius*2+.20
   for _,axle in {-1,1} do
    local z=axle*self.components.Mobility.Wheelbase/2
    local length=if class=="Bunny" then 1.18 elseif class=="Rhino" then 1.52 else 1.35
    if class=="Bunny" then
     rounded("MoldedFender",v(m.width+.20,.26,length),.11,colors.trim,"body",cf(side*m.wheelX,fenderTop-2.1,z))
    else
     bodyPart("WheelShoulder",side*m.wheelX,fenderTop,z,v(m.width+.32,.26,length),colors.trim,0,side*-.12)
    end
   end
  end
  if class=="Bunny" then
   glow("MarkerLight",side*.81,1.25,-1.88,v(.28,.08,.24),-.28)
  elseif class=="Raptor" then
   glow("SweepLight",side*1.10,1.37,-2.44,v(.63,.09,.22),-.22,side*.42)
   bodyPart("RearAirChannel",side*1.34,2.09,2.10,v(.54,.11,1.16),dark,0,side*.14)
  elseif class=="Rhino" then
   bodyPart("CrashRail",side*1.15,1.13,-3.70,v(.48,.97,.58),colors.trim,-.19)
   for i=0,1 do glow("UtilityHeadlight",side*(1.32+i*.37),1.62,-3.34,v(.25,.19,.20),-.17) end
   detail("TurretArmorRail",v(.18,.53,1.02),metal,"turret",cf(side*1.59,.01,.89))
  else
   glow("BladeLight",side*1.23,1.78,-2.79,v(.76,.08,.22),-.34,side*.47)
   bodyPart("EnergyInset",side*1.22,2.53,-1.06,v(.61,.10,1.0),dark,-.13,side*.25)
   glow("EnergyStrip",side*1.20,2.59,-1.06,v(.19,.035,.74),-.13,side*.25,rgb(95,226,248))
   detail("TurretRail",v(.32,.34,1.62),colors.trim,"turret",
    cf(side*1.25,.55,1.40)*CFrame.Angles(-.18,side*-.21,side*.19))
  end
 end
 if class=="Rhino" then
  bodyPart("CrossBumper",0,.96,-3.94,v(3.55,.37,.42),dark)
 elseif class=="Raptor" or class=="Mantis" then
  glow("Keel",0,if class=="Mantis" then 1.04 else 1.20,if class=="Mantis" then -4.34 else -3.34,
   v(if class=="Mantis" then .18 else .65,.27,.07))
 end
end
return Visual
