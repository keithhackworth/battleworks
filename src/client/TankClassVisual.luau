-- Chassis art in the renderer's existing local frames. Forward is negative Z.
local Progression=require(script.Parent.ProgressionVisual)
local Visual = {}
local rgb = Color3.fromRGB
local v = Vector3.new
local cf = CFrame.new
local function pose(x,y,z,pitch,yaw,roll)
 return cf(x,y,z)*CFrame.Angles(math.rad(pitch or 0),math.rad(yaw or 0),math.rad(roll or 0))
end

Visual.Palettes = {
 Bunny={rgb(25,144,62),rgb(151,219,48),rgb(221,246,49),rgb(255,241,143)},
 Raptor={rgb(28,80,200),rgb(44,127,244),rgb(104,213,250),rgb(108,241,255)},
 Rhino={rgb(245,116,16),rgb(255,157,31),rgb(255,211,27),rgb(255,239,170)},
 Mantis={rgb(113,37,174),rgb(185,58,230),rgb(89,207,231),rgb(249,105,255)},
 Scorpion={rgb(175,24,41),rgb(238,51,54),rgb(90,104,128),rgb(255,99,80)},
}
Visual.LegacyMobility = {
 Bunny={wheelX=3.30,wheelRadius=1.23,width=1.55,trackX=3.30,radius=.98,straight=5.9,wheels=4,shoes=24},
 Raptor={wheelX=3.54,wheelRadius=1.42,width=1.78,trackX=3.52,radius=1.10,straight=6.2,wheels=4,shoes=26},
 Rhino={wheelX=3.65,wheelRadius=1.53,width=1.89,trackX=3.71,radius=1.18,straight=6.4,wheels=5,shoes=28},
 Mantis={wheelX=3.68,wheelRadius=1.59,width=1.93,trackX=3.75,radius=1.24,straight=6.5,wheels=4,shoes=28},
 Scorpion={wheelX=3.77,wheelRadius=1.65,width=2.02,trackX=3.79,radius=1.28,straight=6.6,wheels=4,shoes=28},
}

Visual.Mobility = {
 Bunny={wheelX=2.08,wheelRadius=.95,width=1.02,trackX=2.02,radius=.71,straight=3.53,wheels=4,shoes=20},
 Raptor={wheelX=2.59,wheelRadius=1.13,width=1.22,trackX=2.46,radius=.83,straight=4.35,wheels=4,shoes=22},
 Rhino={wheelX=3.07,wheelRadius=1.39,width=1.55,trackX=2.99,radius=1.02,straight=5.28,wheels=5,shoes=26},
 Mantis={wheelX=3.49,wheelRadius=1.53,width=1.67,trackX=3.41,radius=1.16,straight=5.87,wheels=5,shoes=28},
 Scorpion=Visual.LegacyMobility.Scorpion,
}
Visual.Designs=Progression.Designs

function Visual.build(self,detail,rounded,colors)
 local class=self.visualClass
 local body,deck,trim,dark,steel=colors.body,colors.deck,colors.trim,colors.dark,colors.steel
 local light=Visual.Palettes[class][4]
 if self.progressionHull then
  Progression.build(self,detail,rounded,colors,light)
  return
 end
 local sides={-1,1}
 local tracked=self.components.Mobility.Kind=="Tracked"
 local function plate(name,x,y,z,w,h,l,color,anchor,pitch,yaw,roll,shape)
  return detail(name,v(w,h,l),color,anchor,pose(x,y,z,pitch,yaw,roll),shape)
 end
 local function lamp(name,x,y,z,w,h,l,anchor,pitch,yaw)
  local p=plate(name,x,y,z,w,h,l,light,anchor,pitch,yaw)
  p.Material=Enum.Material.Neon; p.CastShadow=false
 end
 local function facet(name,x,y,z,w,h,l,color,anchor,yaw)
  return plate(name,x,y,z,w,h,l,color,anchor,0,yaw,0,"WedgePart")
 end

 if class=="Bunny" then
  self.chassis=rounded("Chassis",v(5.25,1.13,6.7),.38,body,"body",cf(0,-.15,.1))
  local hood=pose(0,.36,-1.3,-18)
  rounded("SlopingHood",v(4.42,.64,4.65),.29,deck,"body",hood)
  detail("HoodOutline",v(2.88,.12,3.45),trim,"body",hood*cf(0,.35,0))
  for _,z in {-.89,.76} do detail("HoodInset",v(2.31,.09,1.2),dark,"body",hood*cf(0,.43,z)) end
  plate("NoseBumper",0,-.53,-3.66,3.25,.37,.43,dark,"body")
  plate("RaisedTurretSeat",0,.68,.82,3.43,1,2.56,body,"body",0,0,0,Enum.PartType.Ball)
  self.turret=rounded("Turret",v(4.32,1.72,3.72),.64,body,"turret",cf(0,.20,.25))
  plate("Hatch",0,1.1,.47,1.07,.22,.92,steel,"turret")
  plate("TurretCrown",0,1.03,-.58,2.56,.16,1.26,deck,"turret")
  plate("TurretAccent",0,1.13,-.78,1.04,.08,.56,trim,"turret")
  for _,side in sides do
   for _,z in (if tracked then {0} else {-2.65,2.65}) do
    plate("MoldedFender",side*3.14,.51,z,1.94,.69,if tracked then 7.3 else 2.79,body,"body",0,0,0,Enum.PartType.Ball)
   end
   for index=0,1 do lamp("MarkerLight",side*1.68,.58+index*.14,-2.2+index*.43,.40,.115,.22,"body",-18) end
  end
 else
  local wide=class=="Rhino"
  local stealth=class=="Scorpion"
  local futuristic=class=="Mantis"
  local width=if wide then 7.5 elseif stealth then 7.3 elseif futuristic then 6.65 else 6.12
  local length=if stealth then 8.75 elseif wide or futuristic then 8.22 else 7.48
  self.chassis=plate("Chassis",0,-.18,.2,width,1.19,length,body,"body")
  plate("BellySkid",0,-.72,-.1,width*.7,.39,length*.9,dark,"body")
  plate("Deck",0,.63,.6,width*.81,.54,length*.74,deck,"body")
  facet("SlopedNose",0,.12,-length*.40,width*(if wide then .74 else .52),1.12,length*.33,deck,"body",0)
  plate("CoolingInset",0,.73,-1.85,if wide then 2.9 else 2.17,.12,1.35,dark,"body",16)
  for i=1,3 do plate("CoolingFin",(i-2)*.49,.83,-1.85,.19,.08,1.08,steel,"body",16) end
  plate("TurretSeat",0,1.07,.52,.27,3.6,3.6,dark,"body",0,0,90,Enum.PartType.Cylinder)
  self.turret=plate("Turret",0,.24,.64,if wide then 4.85 elseif stealth then 4.7 else 3.75,1.52,3.35,body,"turret")
  plate("TurretRoof",0,1.02,.80,if stealth then 3.25 else 2.6,.23,2.36,deck,"turret")
  plate("Hatch",0,1.24,1.15,1.40,.23,1.11,steel,"turret")
  for _,side in sides do
   local x=width*.41
   facet("ForwardShoulder",side*x,.38,-2.78,if wide then 2.36 else 2.05,1.32,if stealth then 3.6 else 2.9,deck,"body",side*(if wide then 6 else 19))
   plate("RearFender",side*(x+.36),.63,2.80,1.85,.51,2.62,body,"body",0,side*(if wide then 0 else -12))
   plate("FenderEdge",side*(x+.45),.90,2.78,1.18,.12,2.2,trim,"body",0,side*(if wide then 0 else -12))
   if wide then
    plate("CrashRail",side*1.48,-.22,-4.32,.61,1.48,.62,steel,"body",15)
    plate("CrashRailCap",side*1.48,.16,-4.66,.46,.69,.14,dark,"body",15)
    plate("BoltOnTurretPlate",side*2.36,.37,.91,.42,1.23,1.76,steel,"turret",0,0,side*-11)
    for i=0,1 do lamp("UtilityHeadlight",side*(2.12+i*.46),.77,-3.42,.29,.26,.15,"body",16) end
   else
    local chin=if stealth then 2.58 elseif futuristic then 2.05 else 1.68
    plate("LowerCheek",side*chin,-.24,-3.64,if stealth then 1.84 else 1.23,.37,1.68,body,"body",22,side*23)
    plate("UpperCheek",side*(x+.02),.66,-2.75,if stealth then 1.87 else 1.31,.31,1.95,if stealth then dark else body,"body",13,side*22,side*-12)
    lamp("SweptHeadlight",side*(x+.08),.85,-3.13,if stealth then 1.12 else .84,.115,.30,"body",16,side*22)
    facet("TurretCheek",side*1.74,.23,.25,if stealth then 1.5 else 1.12,1.31,2.81,if stealth then dark else deck,"turret",side*18)
    lamp("TurretMarker",side*2.04,.63,.39,.47,.08,.78,"turret",0,side*17)
    facet("StabilizerFairing",side*(if stealth then 1.58 else 1.34),1.13,1.86,if stealth then .58 else .34,if stealth then 1.04 elseif futuristic then .78 else .47,1.75,trim,"turret",side*11)
    if futuristic or stealth then
     -- A second, recessed layer leaves a dark seam between armor faces.
     plate("SideArmorCarrier",side*(x+.61),.23,.45,.37,.99,3.02,dark,"body",0,side*-8)
     plate("FloatingSidePanel",side*(x+.75),.40,.36,.28,.65,2.25,body,"body",0,side*-8,side*18)
     if tracked then
      for index=1,3 do
       local z=(index-2)*1.48+.42
       plate("TrackArmorBacking",side*(self.mobility.trackX+self.mobility.width*.51),1.64,z,.19,1.22,1.26,dark,"base",0,0,side*13)
       facet("TrackArmorFacet",side*(self.mobility.trackX+self.mobility.width*.56),1.68,z,.16,1.04,1.13,if stealth then body else deck,"base",if side==1 then 0 else 180)
      end
     end
    end
   end
  end
  if wide then
   plate("CrossBumper",0,-.53,-4.32,4.4,.54,.52,dark,"body")
  elseif futuristic then
   facet("Keel",0,-.02,-4.15,1.31,1.02,1.31,dark,"body",180)
   lamp("KeelLight",0,-.22,-4.76,.20,.63,.09,"body")
  elseif stealth then
   facet("CentralGlacis",0,.51,-3.48,2.31,1.09,2.95,dark,"body",0)
   plate("NoseSplitter",0,-.45,-4.52,3.00,.35,.59,body,"body")
   lamp("SplitterLight",0,-.44,-4.83,1.63,.11,.08,"body")
  end
 end
end
return Visual
