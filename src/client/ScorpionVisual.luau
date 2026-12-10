-- Scorpion's folded armor is drawn from section profiles in studs, forward -Z.
-- The center tub, swept cheek armor and turret all have separate silhouettes.
local Surface=require(script.Parent.ArmorSurface)
local Scorpion={}
local v=Vector3.new
local cf=CFrame.new
local rgb=Color3.fromRGB
local steel=rgb(58,66,82)
local black=rgb(24,28,37)
local rubber=rgb(31,33,39)
local light=rgb(255,92,78)

local function loft(detail,name,sections,color,anchor)
 local points,faces={},{}
 for _,s in sections do
  local z,base,outer,ridge,foot,edge,peak=table.unpack(s)
  for _,p in {{-foot,base},{-outer,edge},{-ridge,peak},{ridge,peak},{outer,edge},{foot,base}} do
   table.insert(points,v(p[1],p[2],z))
  end
 end
 table.insert(faces,{1,2,3,4,5,6})
 for section=1,#sections-1 do
  local offset=(section-1)*6
  for i=1,6 do
   local a,b=offset+i,offset+i%6+1
   table.insert(faces,{b,a,a+6,b+6})
  end
 end
 local last=#points-6
 table.insert(faces,{last+6,last+5,last+4,last+3,last+2,last+1})
 return Surface.build(detail,name,points,faces,color,anchor)
end

-- An outer face and an indented back are supplied by the same perimeter.
local function skin(detail,name,outline,side,thickness,color,anchor)
 local points,faces={},{}
 for _,p in outline do table.insert(points,v(p[1]*side,p[2],p[3])) end
 local normal=(points[2]-points[1]):Cross(points[3]-points[1])
 local reverse=if anchor=="base" then normal.X*side<0 else normal.Y<0
 if reverse then
  for i=1,math.floor(#points/2) do
   local j=#points+1-i
   points[i],points[j]=points[j],points[i]
  end
 end
 local front,back={},{}
 local count=#outline
 for i=1,count do
  front[i]=i; back[i]=count*2+1-i
  local p=points[i]
  points[count+i]=if anchor=="base" then p-v(thickness*side,0,0) else p-v(0,thickness,0)
 end
 table.insert(faces,front)
 table.insert(faces,back)
 for i=1,count do
  local j=i%count+1
  table.insert(faces,{j,i,i+count,j+count})
 end
 return Surface.build(detail,name..side,points,faces,color,anchor)
end

function Scorpion.build(self,detail,colors)
 local red,bright=colors.body,colors.deck
 local tracked=self.components.Mobility.Kind=="Tracked"
 self.chassis=loft(detail,"ScorpionTub",{
  {-4.63,-1.05,1.27,.65,1.02,-.73,-.59},
  {-2.60,-1.05,1.62,1.10,1.32,-.34,.25},
  {-1.35,-1.03,1.73,1.28,1.48,-.05,.66},
  {-.20,-.98,2.15,1.62,1.73,.37,.90},
  {2.25,-1.02,2.32,1.62,1.85,.54,.98},
  {4.33,-.89,2.05,1.37,1.60,.22,.64},
 },black,"body")
 -- The central glacis climbs out of the narrow splitter into the raised ring.
 loft(detail,"CentralGlacis",{
  {-4.77,-.72,1.30,.61,1.14,-.61,-.49},
  {-3.08,-.33,1.62,.94,1.42,-.22,.09},
  {-1.20,.33,1.56,.96,1.39,.48,.72},
  {-.33,.73,1.18,.93,1.09,.86,.98},
 },red,"body")
 loft(detail,"ScorpionPowerDeck",{
  {.45,.56,1.82,1.12,1.62,.71,1.02},
  {2.65,.57,2.17,1.29,1.92,.75,1.03},
  {4.31,.20,1.90,1.16,1.58,.43,.76},
 },bright,"body")
 self.turret=loft(detail,"ScorpionTurret",{
  {-1.53,-.50,1.20,.85,.87,.24,.63},
  {-.35,-.64,1.98,1.22,1.38,.48,.95},
  {1.44,-.54,2.27,1.36,1.59,.39,.83},
  {2.56,-.15,1.48,.94,1.39,.23,.60},
 },bright,"turret")
 local hatch=detail("ScorpionHatch",v(2.35,.12,1.3),red,"turret",cf(0,.97,.56))
 hatch.Material=Enum.Material.SmoothPlastic
 for _,side in {-1,1} do
  skin(detail,"ScorpionTurretCheek",{
   {1.38,.50,-.94},{2.26,.44,-.18},{2.67,.57,1.66},{2.04,.78,2.43},{1.35,.88,1.39},
  },side,.27,red,"turret")
  skin(detail,"ScorpionTailFairing",{
   {1.36,.74,.73},{1.98,.59,1.35},{2.39,.55,2.39},{1.62,1.41,2.52},{1.35,1.28,2.20},
  },side,.20,bright,"turret")
  skin(detail,"ScorpionCheekInset",{
   {1.72,.61,-.40},{2.24,.53,.35},{2.51,.60,1.45},{2.00,.74,1.27},
  },side,.05,colors.trim,"turret")
  -- A deliberately open wheel arch. The wheeled cheek sits inside the
  -- steering envelope. The track variant bridges above the moving belt.
  local id=if tracked then "Track" else "Wheel"
  local x=if tracked then 4.74 else 3.30
  local y=if tracked then .84 else 1.62
  skin(detail,id.."ScorpionShoulder",{
   {1.22,.82,-.40},{2.57,1.36,-.99},{x,y,-2.10},{x-.28,y-.12,-3.56},{2.59,.06,-4.53},{1.73,.22,-3.64},
  },side,.26,steel,"body")
  skin(detail,id.."ScorpionBrow",{
   {1.65,.34,-3.59},{2.50,.21,-4.56},{3.22,.39,-4.26},{x-.30,y+.02,-3.40},{2.64,1.17,-1.74},
  },side,.14,colors.trim,"body")
  skin(detail,id.."ScorpionRearShoulder",{
   {1.79,1.01,1.14},{2.86,1.50,1.26},{x,y,2.30},{x-.16,y-.13,3.81},{2.54,.66,4.50},{1.76,.78,4.06},
  },side,.19,bright,"body")
  local headlight=detail("ScorpionHeadlight",v(.77,.055,.24),light,"body",
   cf(side*2.49,.37,-4.15)*CFrame.Angles(math.rad(-25),side*.25,0))
  headlight.Material=Enum.Material.Neon;headlight.CastShadow=false
  local marker=detail("ScorpionRearMarker",v(.68,.055,.32),light,"body",cf(side*2.24,.88,3.80))
  marker.Material=Enum.Material.Neon;marker.CastShadow=false
  if tracked then
   local armorX=self.mobility.trackX+self.mobility.width/2+.16
   -- Side skirts ride the ground-aligned track frame alongside the shoes.
   skin(detail,"TrackArmorBacking",{
    {armorX,2.39,-2.81},{armorX+.02,2.43,3.02},{armorX+.04,1.79,3.62},
    {armorX+.07,.83,2.86},{armorX+.07,.83,-2.02},{armorX+.04,1.48,-2.90},
   },side,.09,steel,"base")
   for i=1,4 do
    local z=(i-2.5)*1.28+.27
    local rail=armorX+.13
    skin(detail,"TrackArmorRed"..i,{
     {rail,.86,z-.53},{rail,2.14,z+.18},{rail,.86,z+.54},
    },side,.03,red,"base")
    skin(detail,"TrackArmorDark"..i,{
     {rail+.035,.99,z-.32},{rail+.035,1.84,z+.15},{rail+.035,.99,z+.35},
    },side,.02,black,"base")
   end
  end
 end
end

function Scorpion.wheels(self,detail,colors)
 self.wheels={};self.wheelSpin=0;self.steeringAngle=0
 local m=self.mobility
 local r,half=m.wheelRadius,m.width/2
 for _,side in {-1,1} do for _,axle in {-1,1} do
  local key="wheel"..side.."_"..axle
  table.insert(self.wheels,{key=key,side=side,axle=axle})
  local function disc(name,w,radius,x,color)
   detail(name,v(w,radius*2,radius*2),color,key,cf(side*x,0,0),Enum.PartType.Cylinder)
  end
  disc("ChunkyTire",m.width-.32,r-.085,0,rubber)
  disc("TireShoulder",m.width,r-.23,0,rubber)
  disc("RimWell",.055,r*.59,half+.012,black)
  disc("RecessedHub",.035,r*.41,half+.038,steel)
  disc("AxleCap",.048,r*.17,half+.049,black)
  for i=1,16 do
   local angle=(i-1)*math.pi/8
   local rim=r*.505
   detail("RimLip",v(.093,.13,rim*.397),colors.body,key,
    cf(side*(half+.049),math.cos(angle)*rim,math.sin(angle)*rim)*CFrame.Angles(angle,0,0))
  end
  for i=1,14 do
   local angle=(i-1)*math.pi/7
   for row in {-1,1} do
    local a=angle+row*.08
    detail("TireTread",v(.78,.09,.47),rgb(47,50,58),key,
     cf(row*.42,math.cos(a)*(r-.070),math.sin(a)*(r-.070))*CFrame.Angles(a,row*.13,0))
   end
  end
 end end
end
return Scorpion
